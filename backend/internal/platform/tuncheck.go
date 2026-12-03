package platform

import (
	"fmt"
	"strings"
)

// OwnTunName is Connective's TUN device. Everything else tunnel-like is
// treated as foreign.
const OwnTunName = "connective0"

// sysClassNetDir is the Linux sysfs network-interface directory. It lives
// in the shared file so the sysfs test also compiles on other platforms;
// only the Linux detection implementation reads it. It is a variable so
// tests can point detection at a fake tree.
var sysClassNetDir = "/sys/class/net"

// foreignTunWarning formats the advisory warning shown when another
// tunnel is up. It must stay stable: support reports and the Flutter
// friendlyError() mapping rely on the "Another VPN/TUN" prefix.
func foreignTunWarning(names []string) string {
	return fmt.Sprintf("Another VPN/TUN interface is active (%s). "+
		"Connective will continue and its TUN connection may coexist with the other tunnel, "+
		"but routing or connectivity can be affected. Disconnect the other VPN if problems occur.",
		strings.Join(names, ", "))
}

// ForeignTunWarning returns the advisory warning for foreign tunnel
// interfaces. Callers log it and continue: a foreign TUN never blocks a
// connect.
func ForeignTunWarning(names []string) string {
	return foreignTunWarning(names)
}

// isVirtualNoise reports interfaces that are never VPN tunnels:
// container/bridge plumbing that must not block a connect.
func isVirtualNoise(lower string) bool {
	for _, p := range []string{"lo", "docker", "veth", "virbr", "br-", "lxcbr", "mpqemubr"} {
		if strings.HasPrefix(lower, p) {
			return true
		}
	}
	return false
}

// looksLikeTunnelName is the name-heuristic layer. It catches common VPN
// device names; the tun_flags sysfs check below catches TUN/TAP devices
// regardless of name.
func looksLikeTunnelName(lower string) bool {
	return strings.HasPrefix(lower, "tun") ||
		strings.HasPrefix(lower, "tap") ||
		strings.HasPrefix(lower, "utun") ||
		strings.HasPrefix(lower, "wg") ||
		strings.HasPrefix(lower, "tailscale") ||
		strings.HasPrefix(lower, "nordlynx") ||
		strings.HasPrefix(lower, "proton") ||
		strings.Contains(lower, "tun")
}
