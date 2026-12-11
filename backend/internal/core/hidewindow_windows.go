//go:build windows

package core

import (
	"os/exec"
	"syscall"
)

func applyHideWindow(cmd *exec.Cmd) {
	if cmd.SysProcAttr == nil {
		cmd.SysProcAttr = &syscall.SysProcAttr{}
	}
	cmd.SysProcAttr.HideWindow = true
	// CREATE_NO_WINDOW is the load-bearing flag: HideWindow alone only
	// sets SW_HIDE in STARTUPINFO, and a console-subsystem child
	// (sing-box) still gets a visible console window (observed live
	// in the guest VM, proxy-only mode). Not exported by stdlib
	// syscall on Windows, hence the literal.
	cmd.SysProcAttr.CreationFlags |= 0x08000000 // CREATE_NO_WINDOW
}
