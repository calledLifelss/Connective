package routing

import "testing"

func TestStubModes(t *testing.T) {
	s := NewStub()
	for _, m := range []Mode{ModeGlobal, ModeRules, ModeIranDirect} {
		if err := s.Apply(m); err != nil {
			t.Fatalf("mode %q must apply: %v", m, err)
		}
		if s.Current() != m {
			t.Fatalf("current = %q, want %q", s.Current(), m)
		}
	}
	if err := s.Apply(Mode("nope")); err == nil {
		t.Fatal("unknown mode must be rejected")
	}
}
