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
	// CREATE_NO_WINDOW is the load-bearing flag: HideWindow alone only
	// sets SW_HIDE in STARTUPINFO, and a console-subsystem child
	// still gets a visible console window (observed live for
	// sing-box in the guest VM). Not exported by stdlib syscall on
	// Windows, hence the literal.
	cmd.SysProcAttr.CreationFlags |= 0x08000000 // CREATE_NO_WINDOW
}
