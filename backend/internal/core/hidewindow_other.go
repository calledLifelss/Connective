//go:build !windows

package core

import "os/exec"

func applyHideWindow(cmd *exec.Cmd) {}
