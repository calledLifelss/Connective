//go:build windows

package firewall

import (
	"context"
	"fmt"
	"strings"

	"connective/backend/internal/platform"
)

// NetshManager enforces the kill switch through Windows Firewall. It runs
// wherever the process is already elevated (helper context, tests);
// the unprivileged daemon reaches it exclusively via the helper.
//
// It satisfies the shared Manager interface exactly (Enable/Disable/
// Enabled with no arguments); configuration travels in Allows and
// RestorePolicy so CLI parsing stays in the helper.
type NetshManager struct {
	Runner platform.Runner
	Allows []string
	// TunLocalIPs, when set, adds TUN-egress allow rules (traffic
	// sourced from these TUN addresses may leave toward any remote).
	// The helper resolves them from the live adapter at killswitch-on
	// time; empty means no TUN rules (proxy-only lockdown).
	TunLocalIPs []string
	// RestorePolicy overrides the snapshot on Disable (the helper
	// passes the persisted pre-lockdown value; legacy single-value
	// state files applied to all profiles).
	RestorePolicy string
	// RestorePolicies is the per-profile form (preferred): keys are
	// domain/private/public. Written by ReadPolicies snapshots.
	RestorePolicies map[string]string

	prevPolicy   string
	prevPolicies map[string]string
}

// profileNames are the netsh advfirewall profile selectors, in the
// order they appear in `show allprofiles` output.
var profileNames = []string{"domain", "private", "public"}

// Compile-time proof it satisfies the shared Manager interface.
var _ Manager = (*NetshManager)(nil)

func (m *NetshManager) runner() platform.Runner {
	if m.Runner != nil {
		return m.Runner
	}
	return platform.DefaultRunner
}

// Enable blocks all non-tunnel egress except owned allows, after
// snapshotting the previous per-profile policies for Disable.
func (m *NetshManager) Enable() error {
	ctx := context.Background()
	pols, err := ReadPolicies(m.runner())
	if err != nil {
		return err
	}
	m.prevPolicies = pols
	if p, ok := pols["domain"]; ok {
		m.prevPolicy = p
	}
	rules, err := BuildAllowRules(m.Allows)
	if err != nil {
		return err
	}
	tunRules, err := TunAllowRules(m.TunLocalIPs)
	if err != nil {
		return err
	}
	rules = append(rules, tunRules...)
	if err := DeleteOwned(m.runner()); err != nil {
		return err
	}
	for _, r := range rules {
		if err := addRule(m.runner(), r); err != nil {
			return err
		}
	}
	if out, err := m.runner().Run(ctx, "netsh", "advfirewall", "set", "allprofiles", "firewallpolicy", "blockinbound,blockoutbound"); err != nil {
		return fmt.Errorf("firewall: set policy: %s: %w", oneLine(out), err)
	}
	return nil
}

// Disable restores the snapshot policies FIRST (per profile, so a
// divergent pre-lockdown policy is not flattened), then deletes
// owned rules. Order matters: restoring egress before rule cleanup
// means a delete failure can never strand the machine under
// blockoutbound with half its rules gone.
func (m *NetshManager) Disable() error {
	restore := map[string]string{}
	switch {
	case len(m.RestorePolicies) > 0:
		restore = m.RestorePolicies
	case m.RestorePolicy != "":
		for _, p := range profileNames {
			restore[p] = m.RestorePolicy
		}
	case len(m.prevPolicies) > 0:
		restore = m.prevPolicies
	case m.prevPolicy != "":
		for _, p := range profileNames {
			restore[p] = m.prevPolicy
		}
	default:
		for _, p := range profileNames {
			restore[p] = DefaultOutbound
		}
	}
	ctx := context.Background()
	var firstErr error
	for _, p := range profileNames {
		pol := restore[p]
		if pol == "" {
			continue
		}
		if out, err := m.runner().Run(ctx, "netsh", "advfirewall", "set", p+"profile", "firewallpolicy", pol); err != nil && firstErr == nil {
			firstErr = fmt.Errorf("firewall: restore %s policy: %s: %w", p, oneLine(out), err)
		}
	}
	if err := DeleteOwned(m.runner()); err != nil && firstErr == nil {
		firstErr = err
	}
	return firstErr
}

// Enabled reports whether our lockdown is in force: block-outbound
// policy plus at least one owned rule present.
func (m NetshManager) Enabled() (bool, error) {
	ctx := context.Background()
	out, err := m.runner().Run(ctx, "netsh", "advfirewall", "show", "allprofiles")
	if err != nil {
		return false, err
	}
	blocked := false
	for _, line := range strings.Split(out, "\n") {
		if strings.Contains(line, "Firewall Policy") && strings.Contains(strings.ToLower(line), "blockoutbound") {
			blocked = true
		}
	}
	if !blocked {
		return false, nil
	}
	rules, err := m.runner().Run(ctx, "netsh", "advfirewall", "firewall", "show", "rule", "name=all")
	if err != nil {
		return false, err
	}
	return strings.Contains(rules, OwnedPrefix), nil
}

// parsePolicyValue extracts the comma-joined policy from a
// "Firewall Policy" line (whitespace-columnar or colon-separated).
func parsePolicyValue(line string) (string, bool) {
	rest := strings.TrimPrefix(line, "Firewall Policy")
	if i := strings.Index(rest, ":"); i >= 0 {
		rest = rest[i+1:]
	}
	p := strings.ReplaceAll(strings.TrimSpace(rest), " ", "")
	if p != "" && strings.Contains(p, ",") {
		return p, true
	}
	return "", false
}

// ReadPolicies returns the current per-profile firewall policies
// (domain/private/public). Section headers are matched
// case-insensitively ("Domain Profile Settings:" and localized
// equivalents share the leading profile token in most locales);
// output without recognizable sections degrades to the first
// policy applied to all profiles (the previous behavior).
func ReadPolicies(r platform.Runner) (map[string]string, error) {
	ctx := context.Background()
	out, err := r.Run(ctx, "netsh", "advfirewall", "show", "allprofiles")
	if err != nil {
		return nil, err
	}
	pols := map[string]string{}
	current := ""
	var fallback string
	for _, raw := range strings.Split(out, "\n") {
		line := strings.TrimSpace(raw)
		lower := strings.ToLower(line)
		matched := false
		for _, p := range profileNames {
			if strings.HasPrefix(lower, p) && strings.Contains(lower, "profile") {
				current = p
				matched = true
				break
			}
		}
		if matched {
			continue
		}
		if strings.HasPrefix(line, "Firewall Policy") {
			if v, ok := parsePolicyValue(line); ok {
				if fallback == "" {
					fallback = v
				}
				if current != "" {
					if _, exists := pols[current]; !exists {
						pols[current] = v
					}
				}
			}
		}
	}
	if len(pols) == 0 {
		if fallback == "" {
			return nil, fmt.Errorf("firewall: could not parse policy")
		}
		for _, p := range profileNames {
			pols[p] = fallback
		}
	}
	return pols, nil
}

// ReadPolicy returns the current (domain-profile) firewall policy.
// Kept for callers that need a single value; prefer ReadPolicies.
func ReadPolicy(r platform.Runner) (string, error) {
	pols, err := ReadPolicies(r)
	if err != nil {
		return "", err
	}
	if v, ok := pols["domain"]; ok {
		return v, nil
	}
	for _, p := range profileNames {
		if v, ok := pols[p]; ok {
			return v, nil
		}
	}
	return "", fmt.Errorf("firewall: could not parse policy")
}

// DeleteOwned removes only Connective-owned rules.
func DeleteOwned(r platform.Runner) error {
	ctx := context.Background()
	out, err := r.Run(ctx, "netsh", "advfirewall", "firewall", "show", "rule", "name=all")
	if err != nil {
		return err
	}
	var firstErr error
	for _, line := range strings.Split(out, "\n") {
		name := strings.TrimSpace(strings.TrimPrefix(line, "Rule Name:"))
		if line == name || !strings.HasPrefix(name, OwnedPrefix) {
			continue
		}
		if _, err := r.Run(ctx, "netsh", "advfirewall", "firewall", "delete", "rule", "name="+name); err != nil && firstErr == nil {
			firstErr = err
		}
	}
	return firstErr
}

func addRule(r platform.Runner, rule AllowRule) error {
	ctx := context.Background()
	// No embedded quotes around the name value: Go's Windows argv
	// escaping turns them into \" sequences that netsh's own parser
	// then mangles (observed live: profile-validation error on a
	// rule with no profile argument). A single argv element with a
	// space is quoted by exec itself and reaches netsh intact.
	args := []string{"advfirewall", "firewall", "add", "rule",
		"name=" + OwnedPrefix + rule.Name,
		"dir=out", "action=allow", "enable=yes",
		"remoteip=" + rule.Remote}
	if rule.Local != "" {
		args = append(args, "localip="+rule.Local)
	}
	if rule.Proto != "" {
		args = append(args, "protocol="+rule.Proto)
	}
	if rule.Port != "" {
		args = append(args, "remoteport="+rule.Port)
	}
	if out, err := r.Run(ctx, "netsh", args...); err != nil {
		return fmt.Errorf("firewall: allow %s: %s: %w", rule.Name, oneLine(out), err)
	}
	return nil
}

func oneLine(s string) string {
	s = strings.TrimSpace(s)
	if i := strings.Index(s, "\n"); i >= 0 {
		s = s[:i]
	}
	if len(s) > 300 {
		s = s[:300] + "…"
	}
	return s
}
