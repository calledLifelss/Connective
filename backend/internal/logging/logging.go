// Package logging is Connective's structured log subsystem.
//
// Levels: DEBUG < INFO < WARN < ERROR. Secrets (uuid, password, tokens)
// must never reach logs or the UI: callers pass values through Redact or
// use the Logger's secret-aware formatting. The in-app log viewer reads
// from the ring buffer exposed here.
package logging

import (
	"fmt"
	"strings"
	"sync"
	"time"
)

// Level is a log severity.
type Level int

const (
	DEBUG Level = iota
	INFO
	WARN
	ERROR
)

func (l Level) String() string {
	switch l {
	case DEBUG:
		return "DEBUG"
	case INFO:
		return "INFO"
	case WARN:
		return "WARN"
	case ERROR:
		return "ERROR"
	default:
		return "UNKNOWN"
	}
}

// Entry is one log record.
type Entry struct {
	At      time.Time `json:"at"`
	Level   Level     `json:"level"`
	Message string    `json:"message"`
}

// sensitiveKeys are matched case-insensitively against message content for
// best-effort redaction of accidentally included secrets.
var sensitiveMarkers = []string{"uuid=", "password=", "passwd=", "token=", "pbk="}

// Redact replaces likely secret values in free text. It is a safety net,
// not a substitute for never logging secrets in the first place.
func Redact(msg string) string {
	for _, marker := range sensitiveMarkers {
		msg = redactMarker(msg, marker)
	}
	return msg
}

func redactMarker(msg, marker string) string {
	lower := strings.ToLower(msg)
	var out strings.Builder
	for {
		i := strings.Index(lower, marker)
		if i < 0 {
			out.WriteString(msg)
			break
		}
		out.WriteString(msg[:i+len(marker)])
		rest := msg[i+len(marker):]
		end := strings.IndexAny(rest, " \t\n\r\"',;")
		if end < 0 {
			out.WriteString("***")
			break
		}
		out.WriteString("***")
		msg, lower = rest[end:], strings.ToLower(rest[end:])
	}
	return out.String()
}

// Logger is a goroutine-safe leveled logger with a bounded ring buffer.
type Logger struct {
	mu      sync.Mutex
	level   Level
	entries []Entry
	max     int
	// total is the absolute number of entries appended since New/Clear.
	// Since uses it as a monotonic cursor: entries is a sliding window,
	// so a raw slice index would stop advancing once the ring trims.
	total int
	sink  func(Entry)
}

// New returns a Logger keeping at most max buffered entries.
func New(level Level, max int) *Logger {
	if max <= 0 {
		max = 2000
	}
	return &Logger{level: level, max: max}
}

// SetSink adds an extra output (e.g. file writer, IPC broadcaster).
func (l *Logger) SetSink(fn func(Entry)) {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.sink = fn
}

// appendLocked adds e to the ring, trimming from the front past max.
// Caller must hold l.mu.
func (l *Logger) appendLocked(e Entry) {
	l.entries = append(l.entries, e)
	l.total++
	if len(l.entries) > l.max {
		l.entries = l.entries[len(l.entries)-l.max:]
	}
}

func (l *Logger) log(level Level, format string, args ...any) {
	if level < l.level {
		return
	}
	e := Entry{At: time.Now(), Level: level, Message: Redact(fmt.Sprintf(format, args...))}
	l.mu.Lock()
	l.appendLocked(e)
	sink := l.sink
	l.mu.Unlock()
	if sink != nil {
		sink(e)
	}
}

// Seed loads pre-existing entries (e.g. the previous daemon run's
// persisted log file) into the ring in order, respecting the ring bound
// and the level floor. Seeded entries never reach the sink: they are
// history, delivered by pull (logs.get), not replayed as live events.
func (l *Logger) Seed(entries []Entry) {
	l.mu.Lock()
	defer l.mu.Unlock()
	for _, e := range entries {
		if e.Level < l.level {
			continue
		}
		e.Message = Redact(e.Message)
		l.appendLocked(e)
	}
}

// Debug, Info, Warn, Error emit at the respective levels.
func (l *Logger) Debug(f string, a ...any) { l.log(DEBUG, f, a...) }
func (l *Logger) Info(f string, a ...any)  { l.log(INFO, f, a...) }
func (l *Logger) Warn(f string, a ...any)  { l.log(WARN, f, a...) }
func (l *Logger) Error(f string, a ...any) { l.log(ERROR, f, a...) }

// Recent returns up to n newest entries at or above minLevel, newest last.
func (l *Logger) Recent(n int, minLevel Level) []Entry {
	l.mu.Lock()
	defer l.mu.Unlock()
	var out []Entry
	for _, e := range l.entries {
		if e.Level >= minLevel {
			out = append(out, e)
		}
	}
	if n > 0 && len(out) > n {
		out = out[len(out)-n:]
	}
	return out
}

// Clear drops buffered entries.
func (l *Logger) Clear() {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.entries = nil
	l.total = 0
}

// Since returns entries appended after cursor (a value previously
// returned as the second result) plus the new cursor. It powers the
// Android debug drain: Kotlin polls for fresh engine log lines and
// persists them to the session file.
//
// The cursor is an absolute append sequence, not an index into entries:
// entries is a bounded ring that drops from the front, so an index-based
// cursor would equal len(entries) forever once the ring is full and the
// drain would silently stop returning new lines. A cursor older than the
// retained window is clamped (worst case some lines are skipped), both
// acceptable for diagnostics.
func (l *Logger) Since(cursor int) ([]Entry, int) {
	l.mu.Lock()
	defer l.mu.Unlock()
	if cursor < 0 {
		cursor = 0
	}
	if cursor > l.total {
		cursor = l.total
	}
	// Absolute index of entries[0]; everything before it was dropped.
	base := l.total - len(l.entries)
	start := cursor - base
	if start < 0 {
		start = 0
	}
	if start > len(l.entries) {
		start = len(l.entries)
	}
	out := append([]Entry(nil), l.entries[start:]...)
	return out, l.total
}
