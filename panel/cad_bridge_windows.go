//go:build windows

package main

import (
	"fmt"
	"strings"
	"sync"
	"syscall"
	"time"
	"unicode/utf16"
	"unsafe"
)

var (
	modUser32   = syscall.NewLazyDLL("user32.dll")
	modGdi32    = syscall.NewLazyDLL("gdi32.dll")
	modKernel32 = syscall.NewLazyDLL("kernel32.dll")
	modShell32  = syscall.NewLazyDLL("shell32.dll")

	procEnumWindows               = modUser32.NewProc("EnumWindows")
	procGetWindowTextW            = modUser32.NewProc("GetWindowTextW")
	procGetClassNameW             = modUser32.NewProc("GetClassNameW")
	procIsWindow                  = modUser32.NewProc("IsWindow")
	procIsWindowVisible           = modUser32.NewProc("IsWindowVisible")
	procIsIconic                  = modUser32.NewProc("IsIconic")
	procIsWindowUnicode           = modUser32.NewProc("IsWindowUnicode")
	procGetWindow                 = modUser32.NewProc("GetWindow")
	procGetWindowRect             = modUser32.NewProc("GetWindowRect")
	procGetForegroundWindow       = modUser32.NewProc("GetForegroundWindow")
	procSetForegroundWindow       = modUser32.NewProc("SetForegroundWindow")
	procShowWindow                = modUser32.NewProc("ShowWindow")
	procBringWindowToTop          = modUser32.NewProc("BringWindowToTop")
	procGetWindowThreadProcessId  = modUser32.NewProc("GetWindowThreadProcessId")
	procSendMessageTimeoutW       = modUser32.NewProc("SendMessageTimeoutW")
	procSendMessageTimeoutA       = modUser32.NewProc("SendMessageTimeoutA")
	procPostMessageW              = modUser32.NewProc("PostMessageW")
	procSendInput                 = modUser32.NewProc("SendInput")
	procFindWindowW               = modUser32.NewProc("FindWindowW")
	procMonitorFromWindow         = modUser32.NewProc("MonitorFromWindow")
	procGetMonitorInfoW           = modUser32.NewProc("GetMonitorInfoW")
	procSystemParametersInfoW     = modUser32.NewProc("SystemParametersInfoW")
	procSetProcessDpiAwarenessCtx = modUser32.NewProc("SetProcessDpiAwarenessContext")
	procSetProcessDPIAware        = modUser32.NewProc("SetProcessDPIAware")
	procGetDpiForWindow           = modUser32.NewProc("GetDpiForWindow")

	procCreateMutexW  = modKernel32.NewProc("CreateMutexW")
	procShellExecuteW = modShell32.NewProc("ShellExecuteW")
)

const (
	wmCopyData         = 0x004A
	wmAppShowPanel     = 0x8000 + 10
	wmAppCmdDone       = 0x8000 + 11
	smtoBlock          = 0x0001
	smtoAbortIfHung    = 0x0002
	gwOwner            = 4
	swRestore          = 9
	inputKeyboard      = 1
	keyeventfKeyup     = 0x0002
	keyeventfUnicode   = 0x0004
	vkEscape           = 0x1B
	vkReturn           = 0x0D
	monitorDefaultNear = 2
	spiGetWorkArea     = 0x0030
	errAlreadyExists   = 183
)

type winRect struct {
	Left, Top, Right, Bottom int32
}

type copyDataStruct struct {
	dwData uintptr
	cbData uint32
	lpData uintptr
}

type monitorInfo struct {
	cbSize    uint32
	rcMonitor winRect
	rcWork    winRect
	dwFlags   uint32
}

// CADWindow holds information about a detected running CAD host window.
type CADWindow struct {
	Hwnd  uintptr
	PID   uint32
	Title string
	Kind  string // "AutoCAD", "ZWCAD", "GstarCAD", "BricsCAD"
	Rect  Rect
}

// Static EnumWindows callback state — registered ONCE at startup so Go's finite
// syscall.NewCallback table (2000 slots) can NEVER be exhausted by periodic polling!
var (
	enumMu       sync.Mutex
	enumSelfHwnd uintptr
	enumResults  []CADWindow
	enumWinCB    uintptr
)

func init() {
	enumWinCB = syscall.NewCallback(enumCADWindowProc)
}

func enumCADWindowProc(hwnd uintptr, _ uintptr) uintptr {
	if hwnd == enumSelfHwnd {
		return 1
	}
	if !isWindowVisible(hwnd) {
		return 1
	}
	owner, _, _ := procGetWindow.Call(hwnd, gwOwner)
	if owner != 0 {
		return 1
	}
	cls := getClassName(hwnd)
	cl := strings.ToLower(cls)
	// Fast reject Windows shell / browser / explorer windows before reading titles
	if cl == "" || cl == "shell_traywnd" || cl == "progman" || cl == "workerw" ||
		cl == "cabinetwclass" || strings.Contains(cl, "chrome_widgetwin") ||
		strings.Contains(cl, "mozillawindowclass") || strings.Contains(cl, "applicationframewindow") ||
		cl == strings.ToLower(panelWindowClass) {
		return 1
	}
	title := getWindowText(hwnd)
	if title == "" {
		return 1
	}
	kind := classifyCADWindow(title, cls)
	if kind == "" {
		return 1
	}
	rc, ok := getWindowRect(hwnd)
	if !ok {
		return 1
	}
	if !isWindowIconic(hwnd) && (rc.Width() < 400 || rc.Height() < 300) {
		return 1
	}
	enumResults = append(enumResults, CADWindow{
		Hwnd:  hwnd,
		PID:   getWindowPID(hwnd),
		Title: title,
		Kind:  kind,
		Rect:  rc,
	})
	return 1
}

func getWindowText(hwnd uintptr) string {
	var buf [256]uint16
	n, _, _ := procGetWindowTextW.Call(hwnd, uintptr(unsafe.Pointer(&buf[0])), uintptr(len(buf)))
	if n == 0 {
		return ""
	}
	return syscall.UTF16ToString(buf[:n])
}

func getClassName(hwnd uintptr) string {
	var buf [128]uint16
	n, _, _ := procGetClassNameW.Call(hwnd, uintptr(unsafe.Pointer(&buf[0])), uintptr(len(buf)))
	if n == 0 {
		return ""
	}
	return syscall.UTF16ToString(buf[:n])
}

func getWindowRect(hwnd uintptr) (Rect, bool) {
	var wr winRect
	r, _, _ := procGetWindowRect.Call(hwnd, uintptr(unsafe.Pointer(&wr)))
	if r == 0 {
		return Rect{}, false
	}
	return Rect{Left: wr.Left, Top: wr.Top, Right: wr.Right, Bottom: wr.Bottom}, true
}

func getWindowPID(hwnd uintptr) uint32 {
	var pid uint32
	procGetWindowThreadProcessId.Call(hwnd, uintptr(unsafe.Pointer(&pid)))
	return pid
}

func isWindowValid(hwnd uintptr) bool {
	if hwnd == 0 {
		return false
	}
	r, _, _ := procIsWindow.Call(hwnd)
	return r != 0
}

func isWindowIconic(hwnd uintptr) bool {
	if hwnd == 0 {
		return false
	}
	r, _, _ := procIsIconic.Call(hwnd)
	return r != 0
}

func isWindowVisible(hwnd uintptr) bool {
	if hwnd == 0 {
		return false
	}
	r, _, _ := procIsWindowVisible.Call(hwnd)
	return r != 0
}

func classifyCADWindow(title, cls string) string {
	tl := strings.ToLower(title)
	cl := strings.ToLower(cls)
	// Ignore our own panel, browsers, or explorer folders mentioning CAD
	if strings.Contains(title, "GeekLab") || strings.Contains(title, "暖通设计院CAD插件") || strings.Contains(cl, "chrome_widgetwin") ||
		strings.Contains(cl, "cabinetwclass") || strings.Contains(cl, "mozillawindowclass") ||
		strings.Contains(cl, "applicationframewindow") {
		return ""
	}
	switch {
	case strings.Contains(tl, "autocad") || strings.HasPrefix(cl, "afxmdiframe"):
		if strings.Contains(tl, "autocad") || strings.Contains(tl, ".dwg") || strings.Contains(tl, "drawing") || strings.Contains(cl, "autocad") {
			return "AutoCAD"
		}
	case strings.Contains(tl, "zwcad") || strings.Contains(title, "中望CAD") || strings.Contains(cl, "zwcad"):
		return "ZWCAD"
	case strings.Contains(tl, "gstarcad") || strings.Contains(title, "浩辰CAD") || strings.Contains(cl, "gstarcad"):
		return "GstarCAD"
	case strings.Contains(tl, "bricscad") || strings.Contains(cl, "bricscad"):
		return "BricsCAD"
	}
	return ""
}

// FindCADWindows enumerates all visible top-level CAD host windows using the single static callback.
func FindCADWindows(selfHwnd uintptr) []CADWindow {
	enumMu.Lock()
	defer enumMu.Unlock()
	enumSelfHwnd = selfHwnd
	enumResults = enumResults[:0]
	procEnumWindows.Call(enumWinCB, 0)
	if len(enumResults) == 0 {
		return nil
	}
	out := make([]CADWindow, len(enumResults))
	copy(out, enumResults)
	return out
}

// GetWorkAreaForWindow returns the monitor work area rectangle for the given window.
func GetWorkAreaForWindow(hwnd uintptr) Rect {
	if hwnd != 0 {
		hmon, _, _ := procMonitorFromWindow.Call(hwnd, monitorDefaultNear)
		if hmon != 0 {
			var mi monitorInfo
			mi.cbSize = uint32(unsafe.Sizeof(mi))
			r, _, _ := procGetMonitorInfoW.Call(hmon, uintptr(unsafe.Pointer(&mi)))
			if r != 0 {
				return Rect{
					Left:   mi.rcWork.Left,
					Top:    mi.rcWork.Top,
					Right:  mi.rcWork.Right,
					Bottom: mi.rcWork.Bottom,
				}
			}
		}
	}
	var wr winRect
	procSystemParametersInfoW.Call(spiGetWorkArea, 0, uintptr(unsafe.Pointer(&wr)), 0)
	if wr.Right-wr.Left < 400 {
		return Rect{Left: 0, Top: 0, Right: 1920, Bottom: 1040}
	}
	return Rect{Left: wr.Left, Top: wr.Top, Right: wr.Right, Bottom: wr.Bottom}
}

func sendCommandViaCopyData(cadHwnd uintptr, cmd string) bool {
	payload := "\x03\x03" + strings.TrimSpace(cmd) + "\r"
	isUni, _, _ := procIsWindowUnicode.Call(cadHwnd)
	var result uintptr
	if isUni != 0 {
		u16 := utf16.Encode([]rune(payload + "\x00"))
		cds := copyDataStruct{
			dwData: 1,
			cbData: uint32(len(u16) * 2),
			lpData: uintptr(unsafe.Pointer(&u16[0])),
		}
		ok, _, _ := procSendMessageTimeoutW.Call(
			cadHwnd,
			wmCopyData,
			0,
			uintptr(unsafe.Pointer(&cds)),
			smtoAbortIfHung|smtoBlock,
			800,
			uintptr(unsafe.Pointer(&result)),
		)
		return ok != 0 && result != 0
	}
	ansi := append([]byte(payload), 0)
	cds := copyDataStruct{
		dwData: 1,
		cbData: uint32(len(ansi)),
		lpData: uintptr(unsafe.Pointer(&ansi[0])),
	}
	ok, _, _ := procSendMessageTimeoutA.Call(
		cadHwnd,
		wmCopyData,
		0,
		uintptr(unsafe.Pointer(&cds)),
		smtoAbortIfHung|smtoBlock,
		800,
		uintptr(unsafe.Pointer(&result)),
	)
	return ok != 0 && result != 0
}

func sendVK(vk uint16) {
	inputs := [2]kbdInput{
		{Type: inputKeyboard, WVk: vk, DwFlags: 0},
		{Type: inputKeyboard, WVk: vk, DwFlags: keyeventfKeyup},
	}
	procSendInput.Call(2, uintptr(unsafe.Pointer(&inputs[0])), unsafe.Sizeof(inputs[0]))
}

func sendUnicodeChar(ch uint16) {
	// KEYEVENTF_UNICODE bypasses Chinese IME (Sogou/Microsoft Pinyin) completely!
	inputs := [2]kbdInput{
		{Type: inputKeyboard, WVk: 0, WScan: ch, DwFlags: keyeventfUnicode},
		{Type: inputKeyboard, WVk: 0, WScan: ch, DwFlags: keyeventfUnicode | keyeventfKeyup},
	}
	procSendInput.Call(2, uintptr(unsafe.Pointer(&inputs[0])), unsafe.Sizeof(inputs[0]))
}

func sendCommandViaKeys(cadHwnd uintptr, cmd string) bool {
	if isWindowIconic(cadHwnd) {
		procShowWindow.Call(cadHwnd, swRestore)
	}
	procBringWindowToTop.Call(cadHwnd)
	procSetForegroundWindow.Call(cadHwnd)
	time.Sleep(45 * time.Millisecond)

	// Cancel any active CAD command (ESC x2)
	sendVK(vkEscape)
	time.Sleep(15 * time.Millisecond)
	sendVK(vkEscape)
	time.Sleep(25 * time.Millisecond)

	// Type pure ASCII command via KEYEVENTF_UNICODE (immune to Chinese IME)
	clean := strings.TrimSpace(cmd)
	for _, r := range clean {
		sendUnicodeChar(uint16(r))
	}
	time.Sleep(15 * time.Millisecond)
	sendVK(vkReturn)
	return true
}

// DispatchCADCommand sends a command to the target CAD window using WM_COPYDATA first
// (for AutoCAD / LT / BricsCAD) and automatically falls back to IME-proof SendInput.
// Safe to call from a background worker goroutine so the Win32 UI thread NEVER blocks.
func DispatchCADCommand(cad CADWindow, cmd string, sendMode string) (string, error) {
	if cad.Hwnd == 0 || !isWindowValid(cad.Hwnd) {
		return "", fmt.Errorf("未检测到运行中的 CAD 窗口，请先打开 AutoCAD / 中望CAD / 浩辰CAD")
	}
	if isWindowIconic(cad.Hwnd) {
		procShowWindow.Call(cad.Hwnd, swRestore)
	}
	if sendMode != SendKeystrokes {
		if sendCommandViaCopyData(cad.Hwnd, cmd) {
			procSetForegroundWindow.Call(cad.Hwnd)
			return "COPYDATA", nil
		}
	}
	sendCommandViaKeys(cad.Hwnd, cmd)
	return "KEYS", nil
}

// AcquireSingleInstanceMutex ensures only one side panel runs; if another instance exists,
// signals it to show & uncollapse and returns false.
func AcquireSingleInstanceMutex() (uintptr, bool) {
	namePtr, _ := syscall.UTF16PtrFromString("Global\\GeekLabHVAC_DockPanel_v4")
	h, _, callErr := procCreateMutexW.Call(0, 0, uintptr(unsafe.Pointer(namePtr)))
	if callErr == syscall.Errno(errAlreadyExists) {
		clsPtr, _ := syscall.UTF16PtrFromString(panelWindowClass)
		existing, _, _ := procFindWindowW.Call(uintptr(unsafe.Pointer(clsPtr)), 0)
		if existing != 0 {
			procPostMessageW.Call(existing, wmAppShowPanel, 0, 0)
		}
		return h, false
	}
	return h, true
}

func enableDPIAwareness() {
	// DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 = (DPI_AWARENESS_CONTEXT)-4
	if procSetProcessDpiAwarenessCtx.Find() == nil {
		ctx := ^uintptr(3) // -4
		r, _, _ := procSetProcessDpiAwarenessCtx.Call(ctx)
		if r != 0 {
			return
		}
	}
	if procSetProcessDPIAware.Find() == nil {
		procSetProcessDPIAware.Call()
	}
}

func getWindowDPIScale(hwnd uintptr) float64 {
	if hwnd != 0 && procGetDpiForWindow.Find() == nil {
		dpi, _, _ := procGetDpiForWindow.Call(hwnd)
		if dpi >= 96 && dpi <= 480 {
			return float64(dpi) / 96.0
		}
	}
	return 1.0
}

func launchExternalFile(path string) {
	verb, _ := syscall.UTF16PtrFromString("open")
	file, _ := syscall.UTF16PtrFromString(path)
	procShellExecuteW.Call(0, uintptr(unsafe.Pointer(verb)), uintptr(unsafe.Pointer(file)), 0, 0, 1)
}
