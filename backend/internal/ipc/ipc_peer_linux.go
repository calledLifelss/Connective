//go:build linux

package ipc

import (
	"net"
	"syscall"
)

// peerUID returns the uid of the process on the other end of a unix
// socket connection via SO_PEERCRED. ok=false = unavailable (caller
// falls back to socket-file permissions: 0600 socket in a 0700 dir).
func peerUID(nc net.Conn) (int, bool) {
	uc, ok := nc.(*net.UnixConn)
	if !ok {
		return 0, false
	}
	raw, err := uc.SyscallConn()
	if err != nil {
		return 0, false
	}
	var ucred *syscall.Ucred
	if err := raw.Control(func(fd uintptr) {
		ucred, err = syscall.GetsockoptUcred(int(fd), syscall.SOL_SOCKET, syscall.SO_PEERCRED)
	}); err != nil || ucred == nil {
		return 0, false
	}
	return int(ucred.Uid), true
}
