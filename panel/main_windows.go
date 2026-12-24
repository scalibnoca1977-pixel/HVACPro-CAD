//go:build windows

package main

import (
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"time"
)

func logPanelCrash(v any) {
	base := os.Getenv("APPDATA")
	if base == "" {
		return
	}
	dir := filepath.Join(base, "GeekLabHVAC")
	_ = os.MkdirAll(dir, 0o755)
	f, err := os.OpenFile(filepath.Join(dir, "panel.log"), os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0o644)
	if err != nil {
		return
	}
	defer f.Close()
	_, _ = fmt.Fprintf(f, "[%s] panic recovered: %v\n", time.Now().Format(time.RFC3339), v)
}

func main() {
	// CRITICAL: Win32 HWND creation, WndProc callbacks, and GetMessageW MUST stay pinned
	// to the exact same OS thread for the entire lifetime of the UI loop; otherwise Go's
	// scheduler migrates the goroutine across M threads and causes instant "Not Responding".
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	defer func() {
		if r := recover(); r != nil {
			logPanelCrash(r)
		}
	}()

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
