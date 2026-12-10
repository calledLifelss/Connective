//go:build windows

package main

// smokeCheckDaemon is a no-op on Windows: the daemon's IPC socket path
// is length-limited (~108 bytes) and the install root under Program
// Files can exceed it, so a daemon smoke run would false-fail valid
// trees. Windows keeps the explicit --launch health path; production
// parity is tracked as future work, not a silent pass disguised as a
// check.
func smokeCheckDaemon(root, version string) error { return nil }
