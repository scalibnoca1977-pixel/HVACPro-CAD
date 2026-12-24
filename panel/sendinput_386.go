//go:build windows && 386

package main

import "unsafe"

// kbdInput matches Windows x86 INPUT struct (28 bytes exact).
type kbdInput struct {
	Type        uint32
	WVk         uint16
	WScan       uint16
	DwFlags     uint32
	Time        uint32
	DwExtraInfo uintptr
	_padUnion   [8]byte
}

func init() {
	var _ struct{} = [1]struct{}{}[unsafe.Sizeof(kbdInput{})-28]
}
