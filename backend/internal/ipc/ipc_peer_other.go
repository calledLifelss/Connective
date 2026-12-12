//go:build !linux

package ipc

import "net"

// peerUID is unavailable off Linux (Windows AF_UNIX has no stdlib
// peer-credential query; macOS uses LOCAL_PEERCRED with a different
// API). The socket file's 0600 mode in the 0700 data dir remains the
// gate there.
func peerUID(nc net.Conn) (int, bool) { return 0, false }
