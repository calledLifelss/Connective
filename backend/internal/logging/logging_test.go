package logging

import (
	"strings"
	"testing"
)

func TestRedact(t *testing.T) {
	msg := Redact(`connecting uuid=11111111-2222-4333-8444-555555555555 as user`)
	if strings.Contains(msg, "11111111") {
		t.Errorf("uuid leaked: %q", msg)
	}
	if !strings.Contains(msg, "uuid=***") {
		t.Errorf("marker lost: %q", msg)
	}
	clean := Redact("core started, tun initialized")
	if clean != "core started, tun initialized" {
		t.Errorf("clean message altered: %q", clean)
	}
}

func TestSinceAdvancesAcrossRingTrim(t *testing.T) {
	l := New(DEBUG, 3)
	l.Info("a")
	l.Info("b")
	l.Info("c")
	got, cur := l.Since(0)
	if len(got) != 3 || cur != 3 {
		t.Fatalf("first drain = %d entries cursor %d, want 3/3", len(got), cur)
	}
	// Two more lines evict two; the cursor must still yield exactly the
	// two new lines (this stalled forever with an index-based cursor).
	l.Info("d")
	l.Info("e")
	got, cur = l.Since(cur)
	if len(got) != 2 || got[0].Message != "d" || got[1].Message != "e" || cur != 5 {
		t.Fatalf("post-trim drain = %+v cursor %d, want d,e cursor 5", got, cur)
	}
	if got, _ := l.Since(cur); len(got) != 0 {
		t.Fatalf("drain after cursor returned %d duplicate entries", len(got))
	}
	// A cursor that predates the retained window returns what is left.
	if got, _ := l.Since(0); len(got) != 3 || got[2].Message != "e" {
		t.Fatalf("stale cursor = %+v, want the retained c,d,e", got)
	}
}

func TestLevelsAndBuffer(t *testing.T) {
	l := New(INFO, 3)
	l.Debug("hidden")
	l.Info("one")
	l.Warn("two")
	l.Error("three")
	l.Error("four")
	got := l.Recent(0, DEBUG)
	if len(got) != 3 {
		t.Fatalf("ring should hold 3, got %d", len(got))
	}
	if got[0].Message != "two" || got[2].Message != "four" {
		t.Fatalf("wrong eviction order: %+v", got)
	}
	filtered := l.Recent(0, WARN)
	if len(filtered) != 3 {
		t.Fatalf("expected 3 >= WARN, got %d", len(filtered))
	}
	l.Clear()
	if len(l.Recent(0, DEBUG)) != 0 {
		t.Errorf("clear failed")
	}
}
