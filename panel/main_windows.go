//go:build windows

package main

import (
	"os"
	"strings"
)

func main() {
	enableDPIAwareness()

	cadAuto := true
	for _, arg := range os.Args[1:] {
		a := strings.ToLower(strings.TrimSpace(arg))
		if a == "--manual" || a == "-manual" {
			cadAuto = false
		}
	}

	mutex, ok := AcquireSingleInstanceMutex()
	if !ok {
		return
	}
	_ = mutex

	runPanelUI(cadAuto)
}
