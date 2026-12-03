package platform

import (
	"errors"
	"io"
	"testing"
)

func TestSessionAuthLifecycle(t *testing.T) {
	a := &SessionAuth{}
	if a.Has() {
		t.Fatal("fresh cache must be empty")
	}
	// Set with an empty password is rejected without touching sudo.
	if err := a.Set(""); !errors.Is(err, ErrBadPassword) {
		t.Fatalf("empty password: want ErrBadPassword, got %v", err)
	}
	if a.Has() {
		t.Fatal("rejected password must not be cached")
	}
}

func TestSessionAuthClearZeroes(t *testing.T) {
	a := &SessionAuth{}
	a.pw = []byte("hunter2")
	a.Clear()
	if a.Has() {
		t.Fatal("cleared cache must report empty")
	}
	if a.pw != nil {
		t.Fatal("cleared buffer must be dropped")
	}
}

func TestSessionAuthClearZeroesCapacity(t *testing.T) {
	// A previous longer password leaves bytes in spare capacity; Clear
	// must wipe the whole allocation, not only the current length.
	a := &SessionAuth{pw: make([]byte, 4, 32)}
	copy(a.pw, "hunt")
	buf := a.pw[:cap(a.pw)]
	a.Clear()
	for i, b := range buf {
		if b != 0 {
			t.Fatalf("byte %d still nonzero after Clear", i)
		}
	}
}

func TestSessionAuthStdinFormat(t *testing.T) {
	a := &SessionAuth{pw: []byte("s3cret")}
	raw, err := io.ReadAll(a.Stdin())
	if err != nil {
		t.Fatal(err)
	}
	if string(raw) != "s3cret\n" {
		t.Fatalf("sudo -S expects password + newline, got %q", raw)
	}
	// A fresh reader per call: sudo consumes stdin once per run.
	raw2, _ := io.ReadAll(a.Stdin())
	if string(raw2) != "s3cret\n" {
		t.Fatal("second Stdin call must return a fresh reader")
	}
}

func TestSudoArgs(t *testing.T) {
	got := SudoArgs("/opt/connective/connective-helper", []string{"tun-cleanup", "--if", "connective0"})
	want := []string{"-S", "-k", "-p", "", "/opt/connective/connective-helper", "tun-cleanup", "--if", "connective0"}
	if len(got) != len(want) {
		t.Fatalf("got %v, want %v", got, want)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("arg %d: got %q, want %q", i, got[i], want[i])
		}
	}
}

func TestBadPasswordOutput(t *testing.T) {
	for _, s := range []string{
		"Sorry, try again.\nsudo: no password was provided",
		"sudo: 3 incorrect password attempts",
		"sudo: authentication failure",
	} {
		if !BadPasswordOutput(s) {
			t.Fatalf("should detect bad password in %q", s)
		}
	}
	for _, s := range []string{
		"sudo: a password is required",
		"helper: unknown command",
		"",
	} {
		if BadPasswordOutput(s) {
			t.Fatalf("false positive on %q", s)
		}
	}
}

func TestHelperRunnerOverride(t *testing.T) {
	t.Setenv("CONNECTIVE_HELPER_RUNNER", "")
	if HelperRunnerOverride() != nil {
		t.Fatal("unset override must return nil")
	}
	t.Setenv("CONNECTIVE_HELPER_RUNNER", "sudo -n")
	r := HelperRunnerOverride()
	if len(r) != 2 || r[0] != "sudo" || r[1] != "-n" {
		t.Fatalf("got %v", r)
	}
}
