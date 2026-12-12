package update

import (
	"archive/zip"
	"context"
	"os"
	"path/filepath"
	"runtime"
	"testing"
	"time"
)

func writeTree(t *testing.T, dir string, files map[string]string) {
	t.Helper()
	for name, content := range files {
		p := filepath.Join(dir, name)
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte(content), 0o755); err != nil {
			t.Fatal(err)
		}
	}
}

func TestFullAssembleActivate(t *testing.T) {
	root := t.TempDir()
	in := &Installer{Root: root}
	ctx := context.Background()

	// Full artifact: complete target tree zipped.
	stage := t.TempDir()
	fullZip, _ := writeZip(t, stage, map[string]string{
		"connective": "new-binary", "data/x": "1",
	})
	dir, err := in.Assemble(ctx, "0.2.1", fullZip, ArtifactFull, nil)
	if err != nil {
		t.Fatal(err)
	}
	if got, _ := os.ReadFile(filepath.Join(dir, "connective")); string(got) != "new-binary" {
		t.Fatal("assembled tree incomplete")
	}
	if in.Current() != "" {
		t.Fatal("current must be unset before activation")
	}
	prev, err := in.Activate("0.2.1")
	if err != nil {
		t.Fatal(err)
	}
	if prev != "" || in.Current() != "0.2.1" {
		t.Fatalf("activation wrong (prev=%q cur=%q)", prev, in.Current())
	}
}

func TestFullNestedTopFolderStripped(t *testing.T) {
	root := t.TempDir()
	in := &Installer{Root: root}
	ctx := context.Background()

	// Full artifacts built as `zip -r full.zip <version>/` carry one
	// top folder; assembly must land files at the tree root.
	// writeZip names its output payload.zip — reuse it directly.
	stage := t.TempDir()
	nested, _ := writeZip(t, stage, map[string]string{
		"0.9.9/connective": "bin",
		"0.9.9/data/x":     "1",
	})
	dir, err := in.Assemble(ctx, "0.9.9", nested, ArtifactFull, nil)
	if err != nil {
		t.Fatal(err)
	}
	if got, _ := os.ReadFile(filepath.Join(dir, "connective")); string(got) != "bin" {
		t.Fatalf("top folder not stripped: %q", got)
	}
	if got, _ := os.ReadFile(filepath.Join(dir, "data", "x")); string(got) != "1" {
		t.Fatalf("nested file wrong: %q", got)
	}
}

func TestDeltaAssembleOverCurrent(t *testing.T) {
	root := t.TempDir()
	in := &Installer{Root: root}
	ctx := context.Background()

	// Seed current 0.2.0 tree and activate.
	cur, _ := in.VersionDir("0.2.0")
	writeTree(t, cur, map[string]string{"connective": "v1", "keep": "k"})
	if _, err := in.Activate("0.2.0"); err != nil {
		t.Fatal(err)
	}
	// Delta changes one file.
	stage := t.TempDir()
	deltaZip, _ := writeZip(t, stage, map[string]string{"connective": "v2"})
	if _, err := in.Assemble(ctx, "0.2.1", deltaZip, ArtifactDelta, ZipOverlayApplier{}); err != nil {
		t.Fatal(err)
	}
	prev, err := in.Activate("0.2.1")
	if err != nil {
		t.Fatal(err)
	}
	if prev != "0.2.0" {
		t.Fatalf("rollback anchor wrong: %q", prev)
	}
	got, _ := os.ReadFile(filepath.Join(root, "current", "connective"))
	if string(got) != "v2" {
		t.Fatal("delta not applied through current link")
	}
	keep, _ := os.ReadFile(filepath.Join(root, "current", "keep"))
	if string(keep) != "k" {
		t.Fatal("delta must preserve untouched files")
	}
	// Rollback restores the previous tree.
	back, err := in.Rollback()
	if err != nil {
		t.Fatal(err)
	}
	if back != "0.2.0" || in.Current() != "0.2.0" {
		t.Fatalf("rollback wrong: %q/%q", back, in.Current())
	}
}

// Same-version reinstall must not anchor `previous` at the target
// itself (Rollback would become a no-op reporting success), and a
// rollback whose anchor equals current must refuse loudly. Successful
// distinct-version activations prune superseded final-release trees
// but keep current + anchor and any non-version directories.
func TestSameVersionActivateKeepsAnchorAndPrunes(t *testing.T) {
	root := t.TempDir()
	in := &Installer{Root: root}
	for _, v := range []string{"0.1.0", "0.2.0", "0.2.1"} {
		dir, _ := in.VersionDir(v)
		writeTree(t, dir, map[string]string{"connective": v})
	}
	// A manually-placed backup must survive pruning.
	backup := filepath.Join(root, "versions", "6.0-frontend-backup-20261205")
	writeTree(t, backup, map[string]string{"connective": "backup"})

	if _, err := in.Activate("0.1.0"); err != nil {
		t.Fatal(err)
	}
	if _, err := in.Activate("0.2.0"); err != nil {
		t.Fatal(err)
	}
	// Reinstalling the current version keeps the 0.1.0 anchor.
	prev, err := in.Activate("0.2.0")
	if err != nil {
		t.Fatal(err)
	}
	if prev != "0.1.0" {
		t.Fatalf("same-version reinstall prev = %q, want retained anchor 0.1.0", prev)
	}
	if got, _ := os.Readlink(filepath.Join(root, "previous")); filepath.Base(got) != "0.1.0" {
		t.Fatalf("previous anchor = %q, want versions/0.1.0", got)
	}
	// Rollback to the retained anchor still works.
	if back, err := in.Rollback(); err != nil || back != "0.1.0" {
		t.Fatalf("rollback to retained anchor = %q, %v", back, err)
	}
	// Advance twice: 0.1.0 becomes neither current nor anchor and is
	// pruned; the backup directory is untouched.
	if _, err := in.Activate("0.2.0"); err != nil {
		t.Fatal(err)
	}
	if _, err := in.Activate("0.2.1"); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(root, "versions", "0.1.0")); !os.IsNotExist(err) {
		t.Fatalf("superseded 0.1.0 tree must be pruned, stat err = %v", err)
	}
	if _, err := os.Stat(backup); err != nil {
		t.Fatalf("manual backup dir must survive pruning: %v", err)
	}
	// Anchor-equals-current refuses rollback instead of no-op success.
	_ = os.Remove(filepath.Join(root, "previous"))
	if err := os.Symlink(filepath.Join("versions", "0.2.1"), filepath.Join(root, "previous")); err != nil {
		t.Fatal(err)
	}
	if _, err := in.Rollback(); err == nil {
		t.Fatal("rollback with anchor == current must refuse")
	}
}

func TestDeltaZipSlipRejected(t *testing.T) {
	root := t.TempDir()
	in := &Installer{Root: root}
	cur, _ := in.VersionDir("0.2.0")
	writeTree(t, cur, map[string]string{"ok": "1"})
	if _, err := in.Activate("0.2.0"); err != nil {
		t.Fatal(err)
	}
	stage := t.TempDir()
	evil, _ := writeZip(t, stage, map[string]string{"../escape": "x"})
	if _, err := in.Assemble(context.Background(), "0.2.1", evil, ArtifactDelta, ZipOverlayApplier{}); err == nil {
		t.Fatal("zip-slip delta must be rejected")
	}
	if in.Current() != "0.2.0" {
		t.Fatal("failed assemble must leave current untouched")
	}
}

func TestHealthTimeout(t *testing.T) {
	in := &Installer{Root: t.TempDir(), HealthTimeout: 300 * time.Millisecond}
	if err := in.AwaitHealthy(context.Background(), func() bool { return false }); err == nil {
		t.Fatal("never-healthy must time out")
	}
	if err := in.AwaitHealthy(context.Background(), func() bool { return true }); err != nil {
		t.Fatalf("healthy must pass: %v", err)
	}
}

func TestUnsafeVersionRejected(t *testing.T) {
	in := &Installer{Root: t.TempDir()}
	for _, v := range []string{"../x", "a/b", "", "bogus"} {
		if _, err := in.VersionDir(v); err == nil {
			t.Errorf("version %q must be rejected", v)
		}
	}
}

// Windows installs may never get a `previous` symlink (no
// SeCreateSymbolicLinkPrivilege); previous.txt must carry the
// rollback anchor alone.
func TestRollbackViaPreviousTxtOnly(t *testing.T) {
	root := t.TempDir()
	in := &Installer{Root: root}
	for _, v := range []string{"0.2.0", "0.2.1"} {
		dir, _ := in.VersionDir(v)
		writeTree(t, dir, map[string]string{"connective": v})
	}
	if err := WriteCurrentTxt(root, "0.2.0"); err != nil {
		t.Fatal(err)
	}
	if _, err := in.Activate("0.2.1"); err != nil {
		t.Fatal(err)
	}
	if got := ReadPreviousTxt(root); got != "0.2.0" {
		t.Fatalf("previous.txt = %q, want 0.2.0", got)
	}
	// Simulate the privilege-less Windows shape: no symlinks at all,
	// pointers only.
	_ = os.Remove(filepath.Join(root, "current"))
	_ = os.Remove(filepath.Join(root, "previous"))
	if err := WriteCurrentTxt(root, "0.2.1"); err != nil {
		t.Fatal(err)
	}
	back, err := in.Rollback()
	if err != nil {
		t.Fatalf("rollback via previous.txt: %v", err)
	}
	if back != "0.2.0" {
		t.Fatalf("rollback = %q, want 0.2.0", back)
	}
	if runtime.GOOS == "windows" {
		if got := ReadCurrentTxt(root); got != "0.2.0" {
			t.Fatalf("current.txt after rollback = %q, want 0.2.0", got)
		}
	} else if got := in.Current(); got != "0.2.0" {
		t.Fatalf("current after rollback = %q, want 0.2.0", got)
	}
}

func TestPromoteStagedReplacesIncompleteDest(t *testing.T) {
	root := t.TempDir()
	stageRoot := t.TempDir()
	ver := "0.2.1"
	staged := filepath.Join(stageRoot, "versions", ver)
	files := map[string]string{}
	for _, name := range RequiredTreeFiles() {
		files[name] = "bin"
	}
	writeTree(t, staged, files)
	// Incomplete leftover at the destination (e.g. interrupted
	// earlier promote): must be discarded, not kept forever.
	in := &Installer{Root: root}
	dest, _ := in.VersionDir(ver)
	writeTree(t, dest, map[string]string{"connective": "truncated"})
	if err := PromoteStaged(staged, root, ver); err != nil {
		t.Fatal(err)
	}
	if !treeComplete(dest) {
		t.Fatal("promoted tree still incomplete after replacing leftover")
	}
	// And a complete destination is left untouched (idempotent).
	writeTree(t, dest, map[string]string{"connective": "local-marker"})
	if err := PromoteStaged(staged, root, ver); err != nil {
		t.Fatal(err)
	}
	got, _ := os.ReadFile(filepath.Join(dest, "connective"))
	if string(got) != "local-marker" {
		t.Fatalf("complete dest must be kept, connective = %q", got)
	}
}

func TestRollbackEmpty(t *testing.T) {
	in := &Installer{Root: t.TempDir()}
	if _, err := in.Rollback(); err == nil {
		t.Error("rollback with no previous must fail")
	}
}

// writeZipWithDirEntry mimics `zip -r full.zip <version>/`, which
// always emits an explicit top-folder entry ("0.9.9/"). That entry
// once defeated top-folder stripping and nested the tree a level.
func writeZipWithDirEntry(t *testing.T, dir, top string, files map[string]string) string {
	t.Helper()
	p := filepath.Join(dir, "full.zip")
	f, err := os.Create(p)
	if err != nil {
		t.Fatal(err)
	}
	zw := zip.NewWriter(f)
	if _, err := zw.Create(top + "/"); err != nil {
		t.Fatal(err)
	}
	for n, c := range files {
		w, err := zw.Create(top + "/" + n)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := w.Write([]byte(c)); err != nil {
			t.Fatal(err)
		}
	}
	if err := zw.Close(); err != nil {
		t.Fatal(err)
	}
	if err := f.Close(); err != nil {
		t.Fatal(err)
	}
	return p
}

func TestFullTopFolderDirEntryStripped(t *testing.T) {
	root := t.TempDir()
	in := &Installer{Root: root}
	nested := writeZipWithDirEntry(t, t.TempDir(), "0.9.9", map[string]string{
		"connective": "bin",
		"data/x":     "1",
	})
	dir, err := in.Assemble(context.Background(), "0.9.9", nested, ArtifactFull, nil)
	if err != nil {
		t.Fatal(err)
	}
	if got, _ := os.ReadFile(filepath.Join(dir, "connective")); string(got) != "bin" {
		t.Fatalf("top folder not stripped: %q", got)
	}
	if _, err := os.Stat(filepath.Join(dir, "0.9.9")); !os.IsNotExist(err) {
		t.Fatal("nested top folder must not survive stripping")
	}
}

// An existing-but-incomplete versions/<ver> dir (e.g. promoted before
// the updater-binary packaging fix, so connective-updater.exe is
// missing) must NOT short-circuit Assemble forever: presence alone is
// not completeness. Assemble discards it and rebuilds from the
// artifact. A complete existing tree still short-circuits.
func TestAssembleRebuildsIncompleteTree(t *testing.T) {
	root := t.TempDir()
	in := &Installer{Root: root}
	ctx := context.Background()

	// Poisoned leftover: some executables present, required ones missing.
	dir, err := in.VersionDir("0.2.1")
	if err != nil {
		t.Fatal(err)
	}
	writeTree(t, dir, map[string]string{"connective": "stale", "data/x": "1"})

	stage := t.TempDir()
	full := map[string]string{"data/x": "2"}
	for _, name := range RequiredTreeFiles() {
		full[name] = "fresh-" + name
	}
	fullZip, _ := writeZip(t, stage, full)

	got, err := in.Assemble(ctx, "0.2.1", fullZip, ArtifactFull, nil)
	if err != nil {
		t.Fatal(err)
	}
	for _, name := range RequiredTreeFiles() {
		b, err := os.ReadFile(filepath.Join(got, name))
		if err != nil || string(b) != "fresh-"+name {
			t.Fatalf("rebuilt tree missing/stale %s (err=%v val=%q)", name, err, b)
		}
	}

	// Complete tree now short-circuits: a bogus artifact path is never
	// opened, and the tree returns untouched.
	again, err := in.Assemble(ctx, "0.2.1", filepath.Join(stage, "nope.zip"), ArtifactFull, nil)
	if err != nil {
		t.Fatal(err)
	}
	if again != got {
		t.Fatalf("complete-tree retry = %q, want %q", again, got)
	}
}

func TestPromoteStaged(t *testing.T) {
	stage := t.TempDir()
	stagedVer := filepath.Join(stage, "versions", "0.9.9")
	writeTree(t, stagedVer, map[string]string{"connective": "bin", "data/x": "1"})
	root := t.TempDir()
	if err := PromoteStaged(stagedVer, root, "0.9.9"); err != nil {
		t.Fatal(err)
	}
	if got, _ := os.ReadFile(filepath.Join(root, "versions", "0.9.9", "connective")); string(got) != "bin" {
		t.Fatalf("promoted tree wrong: %q", got)
	}
	// Idempotent: second promotion keeps the tree.
	if err := PromoteStaged(stagedVer, root, "0.9.9"); err != nil {
		t.Fatal(err)
	}
	// Missing staged tree and bad versions fail honestly.
	if err := PromoteStaged(filepath.Join(stage, "nope"), root, "0.9.9"); err == nil {
		t.Error("missing staged tree must fail")
	}
	if err := PromoteStaged(stagedVer, root, "../evil"); err == nil {
		t.Error("unsafe version must fail")
	}
}
