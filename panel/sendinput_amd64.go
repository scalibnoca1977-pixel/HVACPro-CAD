//go:build windows && amd64

package main

import "unsafe"

// kbdInput matches Windows x64 INPUT struct (40 bytes exact).
type kbdInput struct {
	Type        uint32
	_pad0       uint32
	WVk         uint16
	WScan       uint16
	DwFlags     uint32
	Time        uint32
	_pad1       uint32
	DwExtraInfo uintptr
	_padUnion   [8]byte
}

func init() {
	var _ struct{} = [1]struct{}{}[unsafe.Sizeof(kbdInput{})-40]
}
