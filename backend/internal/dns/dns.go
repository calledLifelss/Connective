// Package dns owns DNS posture snapshots. sing-box applies the
// data plane (dns.servers/rules in the generated config — see
// internal/configgen); this package only snapshots resolver state
// so the daemon can prove it neither changed the system resolver
// on connect nor left modifications behind (the old phase-2
// Manager/Stub surface was deleted: nothing ever called it, and a
// VerifyNoLeak that always returned ErrNotImplemented claimed a
// check that did not run).
package dns

import (
	"crypto/sha256"
	"encoding/hex"
	"os"
)

// ResolvConfHash snapshots /etc/resolv.conf so the daemon can prove it
// neither changed the system resolver on connect nor left modifications
// behind on disconnect.
func ResolvConfHash() (string, error) {
	raw, err := os.ReadFile("/etc/resolv.conf")
	if err != nil {
		return "", err
	}
	sum := sha256.Sum256(raw)
	return hex.EncodeToString(sum[:]), nil
}

// HashBytes snapshots arbitrary resolver state (Windows).
func HashBytes(raw []byte) string {
	sum := sha256.Sum256(raw)
	return hex.EncodeToString(sum[:])
}
