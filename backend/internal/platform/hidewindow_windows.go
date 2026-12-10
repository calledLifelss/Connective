//go:build windows

package platform

import (
	"os/exec"
	"syscall"
)

// ApplyHideWindow sets CREATE_NO_WINDOW on cmd so console tools
// (powershell elevation wrappers, netsh, tasklist) don't flash a
// black console window on the user's desktop for every helper call.
// The child still inherits stdio pipes; only its console is hidden.
func ApplyHideWindow(cmd *exec.Cmd) {
	if cmd.SysProcAttr == nil {
		cmd.SysProcAttr = &syscall.SysProcAttr{}
	}
	cmd.SysProcAttr.HideWindow = true
}
