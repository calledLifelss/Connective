package update

import (
	"os"
	"path/filepath"
	"strings"
	"time"

	"fmt"
)

// WriteResult records the updater's report for the next app boot to
// consume (see reconcileBoot). Empty path = no reporting (manual runs).
func WriteResult(path, version string, ok bool, errMsg, prev string) error {
	if path == "" {
		return nil
	}
	res := ResultUpdate{Version: version, OK: ok, Error: errMsg, Prev: prev, AtUnix: time.Now().Unix()}
	if err := writeJSON(path, res); err != nil {
		return err
	}
	// The writer may be root (elevated updater) while the reader is the
	// unprivileged daemon: make the file belong to whoever owns the
	// directory, or reconcileBoot can never announce the result.
	adoptOwner(path)
	return nil
}

// WriteCurrentTxt flips the Windows version pointer (the installed
// layout addresses trees through current.txt until the launcher stub
// lands). Atomic replace in the same dir; the version is validated.
func WriteCurrentTxt(root, version string) error {
	return writeVersionPointer(root, "current.txt", version)
}

// ReadCurrentTxt returns the Windows pointer ("" when unset).
func ReadCurrentTxt(root string) string {
	return readVersionPointer(root, "current.txt")
}

// WritePreviousTxt flips the Windows rollback-anchor pointer. The
// `previous` SYMLINK needs SeCreateSymbolicLinkPrivilege on Windows
// and is best-effort there; without this file rollback was
// impossible on a stock Windows install. previous.txt is written on
// every platform (harmless on unix, authoritative on Windows).
func WritePreviousTxt(root, version string) error {
	return writeVersionPointer(root, "previous.txt", version)
}

// ReadPreviousTxt returns the rollback-anchor pointer ("" when unset).
func ReadPreviousTxt(root string) string {
	return readVersionPointer(root, "previous.txt")
}

func writeVersionPointer(root, name, version string) error {
	if _, err := ParseVersion(version); err != nil {
		return fmt.Errorf("update: bad version %q", version)
	}
	if strings.ContainsAny(version, `/\`) {
		return fmt.Errorf("update: unsafe version %q", version)
	}
	tmp := filepath.Join(root, "."+name+".tmp")
	if err := os.WriteFile(tmp, []byte(version), 0o644); err != nil {
		return err
	}
	return os.Rename(tmp, filepath.Join(root, name))
}

func readVersionPointer(root, name string) string {
	raw, err := os.ReadFile(filepath.Join(root, name))
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(raw))
}
