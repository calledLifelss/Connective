//go:build !windows

package platform

import "os/exec"

// ApplyHideWindow is a no-op off Windows (no console-window concept).
func ApplyHideWindow(cmd *exec.Cmd) {}
