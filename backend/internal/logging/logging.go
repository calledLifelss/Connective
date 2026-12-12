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
// best-effort redaction of accidentally included secrets. Mirrors the
// Kotlin DebugLog set plus bearer/authorization forms: the daemon's
// persisted log file is the long-lived copy, so it gets the full set.
var sensitiveMarkers = []string{
	"uuid=", "password=", "passwd=", "token=", "secret=", "pbk=",
	"private_key=", "privatekey=", "psk=", "apikey=", "api_key=",
	"bearer ", "authorization:",
}

// jsonSecretKeys are matched as `"key":` / `"key" :` in JSON-ish text.
var jsonSecretKeys = []string{
	`"uuid":`, `"password":`, `"passwd":`, `"token":`, `"secret":`,
	`"private_key":`, `"privatekey":`, `"psk":`, `"access_token":`,
	`"authorization":`,
}

// Redact replaces likely secret values in free text. It is a safety net,
// not a substitute for never logging secrets in the first place.
func Redact(msg string) string {
	// Bearer first: "Authorization: Bearer <t>" must lose the token
	// before the authorization: marker redacts up to the space.
	msg = redactMarker(msg, "bearer ")
	msg = redactUserinfo(msg)
	msg = redactJSONSecrets(msg)
	for _, marker := range sensitiveMarkers {
		if marker == "bearer " {
			continue
		}
		msg = redactMarker(msg, marker)
	}
	return msg
}

// redactUserinfo strips scheme://userinfo@ secrets (share links
// vless://<uuid>@host, trojan://pw@host, URLs with credentials).
func redactUserinfo(msg string) string {
	var out strings.Builder
	for {
		i := strings.Index(msg, "://")
		if i < 0 {
			out.WriteString(msg)
			break
		}
		rest := msg[i+3:]
		at := strings.Index(rest, "@")
		if at <= 0 {
			out.WriteString(msg[:i+3])
			msg = rest
			continue
		}
		// '@' must precede any path/space/quote (else it's not userinfo).
		if j := strings.IndexAny(rest, " \t\n\"'"); j >= 0 && j < at {
			out.WriteString(msg[:i+3])
			msg = rest
			continue
		}
		if j := strings.Index(rest, "/"); j >= 0 && j < at {
			out.WriteString(msg[:i+3])
			msg = rest
			continue
		}
		out.WriteString(msg[:i+3])
		out.WriteString("***@")
		msg = rest[at+1:]
	}
	return out.String()
}

// redactJSONSecrets masks `"key":"value"` secret pairs.
func redactJSONSecrets(msg string) string {
	for _, key := range jsonSecretKeys {
		msg = redactJSONKey(msg, key)
	}
	return msg
}

func redactJSONKey(msg, key string) string {
	lower := strings.ToLower(msg)
	var out strings.Builder
	for {
		i := strings.Index(lower, key)
		if i < 0 {
			out.WriteString(msg)
			break
		}
		end := i + len(key)
		out.WriteString(msg[:end])
		rest := msg[end:]
		// Skip spaces and the opening quote, then consume to the
		// closing quote (escape-aware enough for log text).
		j := 0
		for j < len(rest) && (rest[j] == ' ' || rest[j] == '\t') {
			j++
		}
		quoted := false
		if j < len(rest) && rest[j] == '"' {
			quoted = true
			j++
		}
		start := j
		for j < len(rest) {
			if rest[j] == '"' && (j == start || rest[j-1] != '\\') {
				break
			}
			j++
		}
		out.WriteString(rest[:start])
		out.WriteString("***")
		if quoted && j < len(rest) {
			out.WriteString("\"")
			j++
		}
		msg = rest[j:]
		lower = strings.ToLower(msg)
	}
	return out.String()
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
