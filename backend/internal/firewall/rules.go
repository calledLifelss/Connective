package firewall

import (
	"fmt"
	"net"
	"strconv"
	"strings"
)

// OwnedPrefix owns every firewall object we create. Cleanup deletes by
// this prefix and never touches foreign rules.
const OwnedPrefix = "Connective "

// DefaultOutbound is the stock Windows policy we restore on disable.
const DefaultOutbound = "blockinbound,allowoutbound"

// LAN cidrs + loopback always allowed under lockdown (mirrors the
// Linux nftables model: established, lo, LAN, DHCP, TUN, endpoints).
// Keep this set in sync with helper_linux.go's output allows:
// 169.254.0.0/16 (link-local), 100.64.0.0/10 (CGNAT/overlay),
// 224.0.0.0/4 (multicast), fc00::/7 (ULA) and ff00::/8 (v6
// multicast) were missing here and silently broke those flows
// under the Windows kill switch while Linux allowed them.
// No "::1" entry: netsh advfirewall rejects loopback remoteip in
// every form (bare, /128, quoted, expanded — verified on Win10 VM),
// while other IPv6 forms (fe80::/10, fd00::/8) are accepted. Windows
// Firewall does not filter loopback traffic, so no rule is needed.
var lanCIDRs = []string{
	"127.0.0.0/8",
	"10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16",
	"169.254.0.0/16", "100.64.0.0/10", "224.0.0.0/4",
	"fe80::/10", "fc00::/7", "ff00::/8",
}

// AllowRule describes one owned allow rule (netsh argv form).
type AllowRule struct {
	Name   string
	Remote string // remoteip CIDR or address ("any" for TUN rules)
	Local  string // localip address, "" = any (TUN-egress rules only)
	Proto  string // "" = any, else TCP/UDP
	Port   string // remoteport, "" = any
}

// TunAllowRules builds the TUN-egress allow set: outbound traffic
// SOURCED from a TUN address may go anywhere (it is, by construction,
// heading into the tunnel, not out a physical interface). This is the
// Windows counterpart of the Linux helper's oif-connective0 allow and
// was missing entirely: with blockoutbound policy and remoteip-only
// allows, every TUN-bound packet to an internet destination was
// blocked, so kill switch + TUN could never carry traffic on Windows
// (the allow set proved only loopback/LAN/server endpoints).
func TunAllowRules(localIPs []string) ([]AllowRule, error) {
	var out []AllowRule
	for _, s := range localIPs {
		ip := net.ParseIP(strings.TrimSpace(s))
		if ip == nil {
			return nil, fmt.Errorf("firewall: bad TUN local ip %q", s)
		}
		v := ip.String()
		out = append(out, AllowRule{Name: "Allow TUN " + v, Remote: "any", Local: v})
	}
	return out, nil
}

// BuildAllowRules composes the owned allow set: LAN/loopback, DHCP,
// and each explicit VPN endpoint (TCP+UDP). Pure function — unit
// tested, shared by the helper and the Manager.
func BuildAllowRules(allows []string) ([]AllowRule, error) {
	var out []AllowRule
	for _, cidr := range lanCIDRs {
		out = append(out, AllowRule{Name: "Allow " + cidr, Remote: cidr})
	}
	out = append(out, AllowRule{Name: "Allow DHCP", Remote: "255.255.255.255", Proto: "UDP", Port: "67"})
	// DHCPv6 client (ff02::1 solicitation, UDP 546) — parity with Linux.
	out = append(out, AllowRule{Name: "Allow DHCPv6", Remote: "ff02::1", Proto: "UDP", Port: "546"})
	for _, a := range allows {
		ip, port, ok := SplitIPPort(a)
		if !ok {
			return nil, fmt.Errorf("firewall: bad allow %q (want ip:port)", a)
		}
		// Hardening: only a parseable IP and numeric port reach netsh
		// arguments (the daemon formats them, but this runs elevated).
		parsed := net.ParseIP(ip)
		if parsed == nil {
			return nil, fmt.Errorf("firewall: bad allow %q (invalid ip)", a)
		}
		pnum, err := strconv.Atoi(port)
		if err != nil || pnum < 1 || pnum > 65535 {
			return nil, fmt.Errorf("firewall: bad allow %q (invalid port)", a)
		}
		ip = parsed.String()
		for _, proto := range []string{"TCP", "UDP"} {
			out = append(out, AllowRule{
				Name:   "Allow " + ip + " " + port + "/" + proto,
				Remote: ip, Proto: proto, Port: port,
			})
		}
	}
	return out, nil
}

// SplitIPPort splits "ip:port".
func SplitIPPort(a string) (ip, port string, ok bool) {
	i := strings.LastIndex(a, ":")
	if i <= 0 || i == len(a)-1 {
		return "", "", false
	}
	return a[:i], a[i+1:], true
}
