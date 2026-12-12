//go:build !windows

package main

import (
	"fmt"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"
)

// runCore replaces the helper with the core binary (exact argv, no shell),
// so signals and exit codes propagate and no extra process lingers.
func runCore(args []string) error {
	// --pidfile <path> (before "--") receives this process's PID. The
	// daemon's tracked child is the sudo wrapper, not the core: sudo
	// forks instead of exec'ing on most builds, so signalling the
	// tracked PID (or asking the helper to stop-core it — its cmdline
	// is `sudo ...`, which the PID-reuse guard rightly refuses) could
	// leave the real, root-owned core orphaned holding the TUN.
	// Exec preserves the PID, so writing it here names the core for
	// the daemon's whole session. Mode 0644: the daemon (unprivileged
	// user) must read a root-written file; it carries only a PID.
	var pidfile string
	rest := args
	for i := 0; i+1 < len(rest); i++ {
		if rest[i] == "--pidfile" {
			pidfile = rest[i+1]
			rest = append(append([]string{}, rest[:i]...), rest[i+2:]...)
			break
		}
	}
	args = rest
	dash := -1
	for i, a := range args {
		if a == "--" {
			dash = i
			break
		}
	}
	argv := args
	if dash >= 0 {
		argv = args[dash+1:]
	}
	if len(argv) == 0 {
		return fmt.Errorf("run-core: no core binary given")
	}
	// This helper runs elevated: only an absolute path to a sing-box
	// binary may be exec'd — never a PATH-resolved lookalike. (The
	// daemon passes the resolved, trust-checked core path; a direct
	// invoker gets no PATH games from a root process.)
	if !filepath.IsAbs(argv[0]) || !strings.Contains(filepath.Base(argv[0]), "sing-box") {
		return fmt.Errorf("run-core: refusing non-sing-box or relative core path %q", argv[0])
	}
	bin, err := exec.LookPath(argv[0])
	if err != nil {
		return fmt.Errorf("run-core: %w", err)
	}
	if pidfile != "" {
		if err := os.WriteFile(pidfile, []byte(strconv.Itoa(os.Getpid())), 0o644); err != nil {
			// Non-fatal to the session, but the daemon then cannot
			// stop-core precisely; say so loudly.
			fmt.Fprintf(os.Stderr, "run-core: write pidfile %s: %v\n", pidfile, err)
		}
	}
	armDeathSig()
	// Close the PR_SET_PDEATHSIG race: if the parent (sudo/daemon)
	// already died between fork and the prctl, the death signal
	// will never fire and the core would orphan. A reparent to init
	// (PID 1) at this instant means exactly that — refuse to exec.
	if os.Getppid() == 1 {
		return fmt.Errorf("run-core: parent died during startup, refusing to orphan the core")
	}
	return syscall.Exec(bin, argv, os.Environ())
}

// killswitch manages table inet connective. ON: default-reject egress
// with narrow allows (loopback, LAN, established, TUN device, explicit
// VPN server endpoints). OFF: delete the table (absent = success).
func killswitch(on bool, args []string) error {
	nft, err := exec.LookPath("nft")
	if err != nil {
		return fmt.Errorf("killswitch: nft not found: %w", err)
	}
	if !on {
		out, err := exec.Command(nft, "delete", "table", "inet", "connective").CombinedOutput()
		if err != nil && !strings.Contains(string(out), "No such file") {
			return fmt.Errorf("killswitch off: %s: %w", strings.TrimSpace(string(out)), err)
		}
		return nil
	}
	var tun string
	var allows []string
	for i := 0; i < len(args); i++ {
		switch args[i] {
		case "--tun":
			if i+1 >= len(args) {
				return fmt.Errorf("killswitch-on: --tun needs a value")
			}
			i++
			tun = args[i]
		case "--allow":
			if i+1 >= len(args) {
				return fmt.Errorf("killswitch-on: --allow needs ip:port")
			}
			i++
			allows = append(allows, args[i])
		case "--state":
			// Accepted for CLI parity with Windows (which snapshots
			// the previous firewall policy there). nftables needs no
			// snapshot: OFF deletes the whole table.
			if i+1 >= len(args) {
				return fmt.Errorf("killswitch-on: --state needs a value")
			}
			i++
		default:
			return fmt.Errorf("killswitch-on: unknown flag %q", args[i])
		}
	}
	if tun == "" {
		return fmt.Errorf("killswitch-on: --tun is required")
	}
	// The tun name is interpolated into a root-executed nft script:
	// interface names are alphanumerics plus _ . - and under 16 bytes.
	if len(tun) >= 16 {
		return fmt.Errorf("killswitch-on: bad --tun %q (too long)", tun)
	}
	for _, r := range tun {
		if (r < 'a' || r > 'z') && (r < 'A' || r > 'Z') && (r < '0' || r > '9') && r != '_' && r != '.' && r != '-' {
			return fmt.Errorf("killswitch-on: bad --tun %q (invalid character)", tun)
		}
	}
	var rules []string
	for _, a := range allows {
		ip, port, ok := splitIPPort(a)
		if !ok {
			return fmt.Errorf("killswitch-on: bad --allow %q (want ip:port)", a)
		}
		// Hardening: these strings are interpolated into an nft script.
		// Only a parseable IP and a numeric port may pass (the daemon
		// formats them itself, but the helper runs elevated).
		parsed := net.ParseIP(ip)
		if parsed == nil {
			return fmt.Errorf("killswitch-on: bad --allow %q (invalid ip)", a)
		}
		pnum, err := strconv.Atoi(port)
		if err != nil || pnum < 1 || pnum > 65535 {
			return fmt.Errorf("killswitch-on: bad --allow %q (invalid port)", a)
		}
		// Family-specific match: `ip daddr` rejects IPv6 addresses and
		// vice versa, so an IPv6-only endpoint would otherwise get no
		// allow rule and be blocked by its own kill switch.
		family := "ip"
		if parsed.To4() == nil {
			family = "ip6"
		}
		// Server-endpoint allows accept every state: the tunnel's own
		// TCP connection is `established` after its handshake, and a
		// `ct state new`-only rule would kill it. Scoping to the
		// resolved server ip:port (never a blanket established accept)
		// is what keeps pre-existing direct flows from leaking around
		// the kill switch for the whole session.
		rules = append(rules, fmt.Sprintf(
			"add rule inet connective output %s daddr %s tcp dport %d accept", family, parsed.String(), pnum))
		rules = append(rules, fmt.Sprintf(
			"add rule inet connective output %s daddr %s udp dport %d accept", family, parsed.String(), pnum))
	}
	// NOTE: no blanket `ct state established,related accept` here. That
	// rule kept every flow established BEFORE the tunnel came up
	// egressing directly on the physical interface indefinitely, while
	// the UI claimed lockdown. Established traffic that must survive
	// is covered by construction: TUN-device egress (oifname rule),
	// the server-endpoint allows above, loopback and LAN destinations.
	rules = append(rules,
		"add rule inet connective output oifname \"lo\" accept",
		// LAN + link-local + CGNAT (Tailscale overlay range) + multicast:
		// direct egress to these never reaches the public internet, and
		// blocking them silently kills LAN services / overlay VPNs.
		"add rule inet connective output ip daddr { 127.0.0.0/8, 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 169.254.0.0/16, 100.64.0.0/10, 224.0.0.0/4 } accept",
		"add rule inet connective output ip6 daddr { ::1, fe80::/10, fc00::/7, ff00::/8 } accept",
		fmt.Sprintf("add rule inet connective output oifname \"%s\" accept", tun),
		"add rule inet connective output udp dport 67 accept",  // DHCPv4 stays alive
		"add rule inet connective output udp dport 546 accept", // DHCPv6 client
		"add rule inet connective output reject",
	)
	// Forwarded traffic (containers/VMs NATed through this host)
	// traverses the forward hook, NOT output — an output-only
	// lockdown let it egress directly on the physical interface.
	// Reject forward traffic that touches neither side of the TUN;
	// tun↔bridge flows (into the tunnel and container replies)
	// pass. The table is rebuilt (delete+create) inside the same
	// single nft transaction, so the previous lockdown stays in
	// force until the new one commits — no fail-open window.
	rules = append(rules,
		fmt.Sprintf("add rule inet connective forward iifname != \"%s\" oifname != \"%s\" reject", tun, tun),
	)
	// Atomic apply: one `nft -f` file is one transaction. On re-apply
	// (table exists) delete+recreate inside that single transaction.
	tableExists := exec.Command(nft, "list", "table", "inet", "connective").Run() == nil
	var script []string
	if tableExists {
		script = append(script, "delete table inet connective")
	}
	script = append(script,
		"add table inet connective",
		"add chain inet connective output { type filter hook output priority 0; policy accept; }",
		"add chain inet connective forward { type filter hook forward priority 0; policy accept; }",
	)
	script = append(script, rules...)
	cmd := exec.Command(nft, "-f", "-")
	cmd.Stdin = strings.NewReader(strings.Join(script, "\n") + "\n")
	if out, err := cmd.CombinedOutput(); err != nil {
		return fmt.Errorf("killswitch on: %s: %w", strings.TrimSpace(string(out)), err)
	}
	return nil
}

// tunCleanup deletes a stale TUN device (missing device = success).
// SAFETY: only Connective's own device may ever be deleted. Any other
// name — including another VPN's TUN — is refused so a caller bug can
// never destroy foreign networking state.
func tunCleanup(args []string) error {
	var name string
	for i := 0; i < len(args); i++ {
		if args[i] == "--if" && i+1 < len(args) {
			name = args[i+1]
			i++
		}
	}
	if name == "" {
		return fmt.Errorf("tun-cleanup: --if is required")
	}
	if name != "connective0" {
		return fmt.Errorf("tun-cleanup: refusing to touch foreign interface %q (only connective0 is managed)", name)
	}
	ip, err := exec.LookPath("ip")
	if err != nil {
		return fmt.Errorf("tun-cleanup: ip not found: %w", err)
	}
	out, err := exec.Command(ip, "link", "del", name).CombinedOutput()
	if err != nil && !strings.Contains(string(out), "Cannot find device") {
		return fmt.Errorf("tun-cleanup: %s: %w", strings.TrimSpace(string(out)), err)
	}
	return nil
}

// stopCore terminates an elevated core the unprivileged daemon cannot
// signal itself (root-owned child: daemon signals fail with EPERM and
// core.Manager.Stop would otherwise wait forever). Already-gone PID =
// success. SAFETY: only a process that still looks like our sing-box
// core may be killed — PID reuse must never let us shoot an innocent
// process, so the cmdline is verified first.
func stopCore(args []string) error {
	var pidStr string
	for i := 0; i < len(args); i++ {
		if args[i] == "--pid" && i+1 < len(args) {
			pidStr = args[i+1]
			i++
		}
	}
	if pidStr == "" {
		return fmt.Errorf("stop-core: --pid is required")
	}
	var pid int
	if _, err := fmt.Sscanf(pidStr, "%d", &pid); err != nil || pid <= 1 || fmt.Sprint(pid) != pidStr {
		return fmt.Errorf("stop-core: bad --pid %q", pidStr)
	}
	if pid == os.Getpid() {
		return fmt.Errorf("stop-core: refusing to kill the helper itself")
	}
	if gone(pid) {
		return nil
	}
	if !looksLikeCore(pid) {
		return fmt.Errorf("stop-core: pid %d does not look like a connective core, refusing", pid)
	}
	proc, err := os.FindProcess(pid)
	if err != nil {
		return fmt.Errorf("stop-core: %w", err)
	}
	_ = proc.Signal(syscall.SIGTERM)
	if waitGone(pid, 5*time.Second) {
		return nil
	}
	_ = proc.Signal(syscall.SIGKILL)
	if waitGone(pid, 3*time.Second) {
		return nil
	}
	return fmt.Errorf("stop-core: pid %d would not die", pid)
}

// looksLikeCore verifies pid is still our sing-box core before we may
// signal it (PID-reuse guard): argv[0]'s basename must be a sing-box
// binary and the arguments must carry a `-c` config flag. A substring
// test was not enough — `vim .../core.json` or `grep sing-box` in a
// reused PID would previously qualify for a root SIGKILL.
func looksLikeCore(pid int) bool {
	raw, err := os.ReadFile(fmt.Sprintf("/proc/%d/cmdline", pid))
	if err != nil {
		return false
	}
	fields := strings.FieldsFunc(string(raw), func(r rune) bool { return r == 0 })
	// FieldsFunc drops empty trailing field; also handle NUL-joined raw.
	if len(fields) == 0 {
		fields = strings.Split(string(raw), "\x00")
	}
	if len(fields) == 0 || !strings.Contains(filepath.Base(fields[0]), "sing-box") {
		return false
	}
	for _, f := range fields[1:] {
		if f == "-c" || strings.HasPrefix(f, "-c=") {
			return true
		}
	}
	return false
}
