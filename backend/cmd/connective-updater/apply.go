package main

import (
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"time"

	"connective/backend/internal/update"
)

// appNames are the processes that must be gone before activation
// (the updater itself is connective-updater and never matches).
func appNames() []string {
	if isWindows() {
		return []string{"connective.exe", "connectived.exe"}
	}
	return []string{"connective", "connectived"}
}

// requiredTreeFiles must exist in an assembled tree before it may be
// activated (guards against truncated/corrupt assemblies bricking the
// next start; content was hash-verified at download).
func requiredTreeFiles() []string {
	if isWindows() {
		return []string{"connective.exe", "connectived.exe", "connective-helper.exe", "connective-updater.exe", "sing-box.exe", "wintun.dll"}
	}
	return []string{"connective", "connectived", "connective-helper", "connective-updater", "sing-box"}
}

func runApply(fs *flag.FlagSet, args []string) error {
	root := fs.String("install-root", "", "versioned install root")
	version := fs.String("version", "", "target version (must be assembled)")
	staged := fs.String("staged-dir", "", "assembled versions/<ver> tree to promote (daemon staging)")
	launch := fs.String("launch", "", "new binary to launch after activation")
	health := fs.Duration("health-timeout", 60*time.Second, "new-version health deadline")
	resultFile := fs.String("result-file", "", "report path (JSON) for the next app boot")
	waitTO := fs.Duration("wait-timeout", 15*time.Minute, "how long to wait for the app to close")
	// Defined BEFORE parsing: a flag parse failure must still report
	// through result.json, otherwise the boot sees "pending with no
	// result" and silently clears it — the failure vanishes.
	fail := func(err error) error {
		if *resultFile != "" {
			_ = update.WriteResult(*resultFile, *version, false, err.Error(), "")
		}
		return err
	}
	if err := fs.Parse(args); err != nil {
		return fail(err)
	}
	if *root == "" || *version == "" {
		return fail(fmt.Errorf("install-root and version are required"))
	}
	in := &update.Installer{Root: *root, HealthTimeout: *health}

	// 1. The app must be closed: locked files (Windows) and the live
	// tree cannot be replaced underneath it.
	if err := waitExit(appNames(), *waitTO); err != nil {
		return fail(fmt.Errorf("app did not close for install: %w", err))
	}
	// 2. Promote the daemon-staged tree into the install root (the
	// daemon cannot write here itself). Already-in-place trees and
	// older contracts without a staged dir skip straight through.
	if *staged != "" {
		if err := update.PromoteStaged(*staged, *root, *version); err != nil {
			return fail(err)
		}
		// The copy is in place now: drop the daemon's staging copy so
		// successful updates do not accumulate full trees under the
		// data dir (nothing else ever cleaned it).
		defer os.RemoveAll(*staged)
	}
	// 2. Sanity: never activate a partial tree.
	if err := checkTree(*root, *version); err != nil {
		return fail(err)
	}
	// 3. Atomic activation (+ Windows pointer/shortcuts). Windows
	// current.txt flips FIRST (it is the authoritative pointer
	// there); symlink activation is best-effort on Windows (may
	// lack symlink privilege). A shortcut-rewrite failure after
	// activation must NOT poison the result: the update HAS
	// activated — report success and warn, or the next boot
	// announces failure for a working new version.
	if isWindows() {
		if err := update.WriteCurrentTxt(*root, *version); err != nil {
			return fail(err)
		}
	}
	prev, err := in.Activate(*version)
	if err != nil {
		return fail(err)
	}
	if isWindows() {
		if err := rewriteShortcuts(*root, *version); err != nil {
			fmt.Fprintf(os.Stderr, "warning: shortcut rewrite failed after activation: %v\n", err)
		}
	}
	fmt.Printf("activated %s (previous %s)\n", *version, prev)

	// 4. Health before reporting success: smoke-run the new tree's
	// daemon (see smoke_unix.go). A tree that cannot start rolls back
	// to the previous version HERE — after activation the broken build
	// may never boot far enough to roll itself back, and a success
	// result written before the check would announce "updated" for a
	// dead install.
	if err := smokeCheck(*root, *version); err != nil {
		if _, rerr := in.Rollback(); rerr != nil {
			return fail(fmt.Errorf("health check failed: %v (rollback also failed: %v)", err, rerr))
		}
		return fail(fmt.Errorf("health check failed, rolled back: %w", err))
	}
	// 5. Optional launch + health (tests/future). Production never
	// launches the GUI from this privileged process (no elevated GUI,
	// no display assumptions); the daemon smoke above is the gate.
	if *launch != "" {
		if err := launchAndCheck(in, *launch, *version); err != nil {
			return fail(err)
		}
	}
	if err := update.WriteResult(*resultFile, *version, true, "", prev); *resultFile != "" && err != nil {
		return fmt.Errorf("report result: %w", err)
	}
	return nil
}

// checkTree verifies the assembled version dir holds the required
// executables (present + executable on unix).
func checkTree(root, version string) error {
	dir, err := (&update.Installer{Root: root}).VersionDir(version)
	if err != nil {
		return err
	}
	for _, name := range requiredTreeFiles() {
		p := filepath.Join(dir, name)
		st, err := os.Stat(p)
		if err != nil || st.IsDir() {
			return fmt.Errorf("update: assembled %s missing %s", version, name)
		}
		if !isWindows() && st.Mode().Perm()&0o111 == 0 {
			return fmt.Errorf("update: assembled %s not executable: %s", version, name)
		}
	}
	return nil
}

func isWindows() bool { return runtime.GOOS == "windows" }
