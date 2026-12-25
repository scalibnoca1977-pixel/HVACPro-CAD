//go:build windows

package main

import (
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"syscall"
	"time"
	"unsafe"
)

var (
	modUser32   = syscall.NewLazyDLL("user32.dll")
	modKernel32 = syscall.NewLazyDLL("kernel32.dll")
	modAdvapi32 = syscall.NewLazyDLL("advapi32.dll")
	modShell32  = syscall.NewLazyDLL("shell32.dll")

	procEnumWindows                = modUser32.NewProc("EnumWindows")
	procIsWindowVisible            = modUser32.NewProc("IsWindowVisible")
	procGetWindowTextW             = modUser32.NewProc("GetWindowTextW")
	procGetWindowThreadProcessId   = modUser32.NewProc("GetWindowThreadProcessId")
	procSendMessageTimeoutW        = modUser32.NewProc("SendMessageTimeoutW")
	procShowWindow                 = modUser32.NewProc("ShowWindow")
	procSetForegroundWindow        = modUser32.NewProc("SetForegroundWindow")
	procOpenProcess                = modKernel32.NewProc("OpenProcess")
	procCloseHandle                = modKernel32.NewProc("CloseHandle")
	procQueryFullProcessImageNameW = modKernel32.NewProc("QueryFullProcessImageNameW")
	procRegOpenKeyExW              = modAdvapi32.NewProc("RegOpenKeyExW")
	procRegEnumKeyExW              = modAdvapi32.NewProc("RegEnumKeyExW")
	procRegQueryValueExW           = modAdvapi32.NewProc("RegQueryValueExW")
	procRegCloseKey                = modAdvapi32.NewProc("RegCloseKey")
	procShellExecuteW              = modShell32.NewProc("ShellExecuteW")
)

const (
	wmCopyData               = 0x004A
	smtoAbortIfHung          = 0x0002
	swRestore                = 9
	processQueryLimitedInfo  = 0x1000
	hkeyLocalMachine         = uintptr(0x80000002)
	hkeyCurrentUser          = uintptr(0x80000001)
	keyRead                  = 0x20019
	keyWow6464Key            = 0x0100
)

type copyDataStruct struct {
	dwData uintptr
	cbData uint32
	lpData uintptr
}

type liveCADWin struct {
	HWND    uint64
	ExePath string
	ExeName string
	Title   string
}

var (
	enumMu     sync.Mutex
	enumResult []liveCADWin
	enumWinCB  = syscall.NewCallback(enumCADWindowProc)
)

func enumCADWindowProc(hwnd uintptr, lparam uintptr) uintptr {
	vis, _, _ := procIsWindowVisible.Call(hwnd)
	if vis == 0 {
		return 1
	}
	var pid uint32
	_, _, _ = procGetWindowThreadProcessId.Call(hwnd, uintptr(unsafe.Pointer(&pid)))
	if pid == 0 {
		return 1
	}
	exePath := queryProcessExePath(pid)
	if exePath == "" {
		return 1
	}
	base := strings.ToLower(filepath.Base(exePath))
	if !isCADExeName(base) {
		return 1
	}
	var titleBuf [512]uint16
	n, _, _ := procGetWindowTextW.Call(hwnd, uintptr(unsafe.Pointer(&titleBuf[0])), uintptr(len(titleBuf)))
	title := ""
	if n > 0 {
		title = syscall.UTF16ToString(titleBuf[:n])
	}
	if title == "" {
		return 1
	}
	enumResult = append(enumResult, liveCADWin{
		HWND:    uint64(hwnd),
		ExePath: exePath,
		ExeName: base,
		Title:   title,
	})
	return 1
}

func isCADExeName(base string) bool {
	switch base {
	case "acad.exe", "acadlt.exe", "zwcad.exe", "gcad.exe", "gstar_cad.exe", "bricscad.exe":
		return true
	}
	return false
}

func queryProcessExePath(pid uint32) string {
	h, _, _ := procOpenProcess.Call(processQueryLimitedInfo, 0, uintptr(pid))
	if h == 0 {
		return ""
	}
	defer procCloseHandle.Call(h)
	var buf [512]uint16
	sz := uint32(len(buf))
	r, _, _ := procQueryFullProcessImageNameW.Call(h, 0, uintptr(unsafe.Pointer(&buf[0])), uintptr(unsafe.Pointer(&sz)))
	if r == 0 || sz == 0 {
		return ""
	}
	return syscall.UTF16ToString(buf[:sz])
}

func enumerateLiveCADWindows() []liveCADWin {
	enumMu.Lock()
	defer enumMu.Unlock()
	enumResult = nil
	_, _, _ = procEnumWindows.Call(enumWinCB, 0)
	cp := make([]liveCADWin, len(enumResult))
	copy(cp, enumResult)
	return cp
}

func regReadString(root uintptr, subkey, valName string) string {
	sk, _ := syscall.UTF16PtrFromString(subkey)
	var hKey uintptr
	r, _, _ := procRegOpenKeyExW.Call(root, uintptr(unsafe.Pointer(sk)), 0, keyRead|keyWow6464Key, uintptr(unsafe.Pointer(&hKey)))
	if r != 0 {
		r, _, _ = procRegOpenKeyExW.Call(root, uintptr(unsafe.Pointer(sk)), 0, keyRead, uintptr(unsafe.Pointer(&hKey)))
		if r != 0 {
			return ""
		}
	}
	defer procRegCloseKey.Call(hKey)
	vn, _ := syscall.UTF16PtrFromString(valName)
	var typ uint32
	var buf [1024]uint16
	cb := uint32(len(buf) * 2)
	r, _, _ = procRegQueryValueExW.Call(hKey, uintptr(unsafe.Pointer(vn)), 0, uintptr(unsafe.Pointer(&typ)), uintptr(unsafe.Pointer(&buf[0])), uintptr(unsafe.Pointer(&cb)))
	if r != 0 || cb < 2 {
		return ""
	}
	return syscall.UTF16ToString(buf[:cb/2])
}

func regEnumSubkeys(root uintptr, subkey string) []string {
	sk, _ := syscall.UTF16PtrFromString(subkey)
	var hKey uintptr
	r, _, _ := procRegOpenKeyExW.Call(root, uintptr(unsafe.Pointer(sk)), 0, keyRead|keyWow6464Key, uintptr(unsafe.Pointer(&hKey)))
	if r != 0 {
		return nil
	}
	defer procRegCloseKey.Call(hKey)
	var out []string
	for idx := uint32(0); idx < 64; idx++ {
		var nameBuf [256]uint16
		nameLen := uint32(len(nameBuf))
		r, _, _ := procRegEnumKeyExW.Call(hKey, uintptr(idx), uintptr(unsafe.Pointer(&nameBuf[0])), uintptr(unsafe.Pointer(&nameLen)), 0, 0, 0, 0)
		if r != 0 {
			break
		}
		out = append(out, syscall.UTF16ToString(nameBuf[:nameLen]))
	}
	return out
}

type WindowsCADBridge struct {
	mu           sync.Mutex
	customPaths  []string
	customStore  string
}

func NewPlatformCADBridge() CADBridge {
	b := &WindowsCADBridge{
		customStore: filepath.Join(defaultDataDir(), "custom_cads.json"),
	}
	if raw, err := os.ReadFile(b.customStore); err == nil {
		_ = json.Unmarshal(raw, &b.customPaths)
	}
	return b
}

func (b *WindowsCADBridge) AddCustomCADPath(p string) error {
	p = strings.TrimSpace(strings.Trim(p, `"`))
	if p == "" {
		return fmt.Errorf("CAD 路径不能为空")
	}
	if _, err := os.Stat(p); err != nil {
		return fmt.Errorf("未找到可执行文件: %s", p)
	}
	b.mu.Lock()
	defer b.mu.Unlock()
	for _, x := range b.customPaths {
		if strings.EqualFold(x, p) {
			return nil
		}
	}
	b.customPaths = append(b.customPaths, p)
	_ = os.MkdirAll(filepath.Dir(b.customStore), 0o755)
	if raw, err := json.MarshalIndent(b.customPaths, "", "  "); err == nil {
		_ = os.WriteFile(b.customStore, raw, 0o644)
	}
	return nil
}

func (b *WindowsCADBridge) ScanInstalledCADs() []CADInstallation {
	seen := map[string]*CADInstallation{}
	bundleReady := false
	if app := os.Getenv("APPDATA"); app != "" {
		if _, err := os.Stat(filepath.Join(app, "Autodesk", "ApplicationPlugins", "HVACPro.bundle", "Contents", "HVACPro.lsp")); err == nil {
			bundleReady = true
		}
	}

	addCandidate := func(vendor, name, ver, exePath string) {
		exePath = filepath.Clean(strings.TrimSpace(exePath))
		if exePath == "" {
			return
		}
		if _, err := os.Stat(exePath); err != nil {
			return
		}
		key := strings.ToLower(exePath)
		if _, ok := seen[key]; ok {
			return
		}
		arch := "x64"
		if strings.Contains(key, "program files (x86)") {
			arch = "x86"
		}
		if name == "" {
			name = filepath.Base(filepath.Dir(exePath))
		}
		seen[key] = &CADInstallation{
			ID:              fmt.Sprintf("cad-%d", len(seen)+1),
			Vendor:          vendor,
			Name:            name,
			Version:         ver,
			ExePath:         exePath,
			Arch:            arch,
			PluginInstalled: bundleReady,
		}
	}

	// 1. Registry scan: Autodesk AutoCAD (all versions R16..R25+)
	for _, rel := range regEnumSubkeys(hkeyLocalMachine, `SOFTWARE\Autodesk\AutoCAD`) {
		relKey := `SOFTWARE\Autodesk\AutoCAD\` + rel
		for _, prod := range regEnumSubkeys(hkeyLocalMachine, relKey) {
			pk := relKey + `\` + prod
			loc := regReadString(hkeyLocalMachine, pk, "AcadLocation")
			pname := regReadString(hkeyLocalMachine, pk, "ProductName")
			if loc != "" {
				if _, err := os.Stat(filepath.Join(loc, "acad.exe")); err == nil {
					addCandidate("Autodesk", pname, rel, filepath.Join(loc, "acad.exe"))
				} else if _, err := os.Stat(filepath.Join(loc, "acadlt.exe")); err == nil {
					addCandidate("Autodesk LT", pname, rel, filepath.Join(loc, "acadlt.exe"))
				}
			}
		}
	}

	// 2. Registry scan: ZWCAD (中望), GstarCAD (浩辰), BricsCAD
	for _, spec := range []struct {
		vendor, regPath, exe string
	}{
		{"中望 ZWCAD", `SOFTWARE\ZWSOFT\ZWCAD`, "ZWCAD.exe"},
		{"浩辰 GstarCAD", `SOFTWARE\Gstarsoft\GstarCAD`, "gcad.exe"},
		{"BricsCAD", `SOFTWARE\Bricsys\BricsCAD`, "bricscad.exe"},
	} {
		for _, ver := range regEnumSubkeys(hkeyLocalMachine, spec.regPath) {
			vk := spec.regPath + `\` + ver
			for _, sub := range append([]string{""}, regEnumSubkeys(hkeyLocalMachine, vk)...) {
				k := vk
				if sub != "" {
					k = vk + `\` + sub
				}
				for _, valName := range []string{"Location", "InstallDir", "InstallPath", "Path"} {
					if loc := regReadString(hkeyLocalMachine, k, valName); loc != "" {
						addCandidate(spec.vendor, spec.vendor+" "+ver, ver, filepath.Join(loc, spec.exe))
					}
				}
			}
		}
	}

	// 3. Filesystem fallback scan across C:\ and D:\ common CAD install folders
	for _, drive := range []string{"C:", "D:", "E:"} {
		for _, root := range []string{
			filepath.Join(drive, `\Program Files\Autodesk`),
			filepath.Join(drive, `\Program Files\ZWSOFT`),
			filepath.Join(drive, `\Program Files\Gstarsoft`),
			filepath.Join(drive, `\Program Files\Bricsys`),
			filepath.Join(drive, `\Program Files (x86)\Autodesk`),
		} {
			entries, err := os.ReadDir(root)
			if err != nil {
				continue
			}
			for _, e := range entries {
				if !e.IsDir() {
					continue
				}
				sub := filepath.Join(root, e.Name())
				for _, pair := range []struct{ exe, vendor string }{
					{"acad.exe", "Autodesk"},
					{"acadlt.exe", "Autodesk LT"},
					{"ZWCAD.exe", "中望 ZWCAD"},
					{"gcad.exe", "浩辰 GstarCAD"},
					{"bricscad.exe", "BricsCAD"},
				} {
					cand := filepath.Join(sub, pair.exe)
					if _, err := os.Stat(cand); err == nil {
						addCandidate(pair.vendor, e.Name(), e.Name(), cand)
					}
				}
			}
		}
	}

	// 4. User custom CAD paths
	b.mu.Lock()
	customs := append([]string(nil), b.customPaths...)
	b.mu.Unlock()
	for _, cp := range customs {
		addCandidate("自定义 CAD", filepath.Base(filepath.Dir(cp)), "Custom", cp)
	}

	// 5. Merge live running CAD windows (also discovers portable CADs currently running!)
	liveWins := enumerateLiveCADWindows()
	for _, w := range liveWins {
		key := strings.ToLower(filepath.Clean(w.ExePath))
		if inst, ok := seen[key]; ok {
			inst.Running = true
			inst.HWND = w.HWND
			inst.WindowTitle = w.Title
		} else {
			seen[key] = &CADInstallation{
				ID:              fmt.Sprintf("cad-live-%d", len(seen)+1),
				Vendor:          "运行中 CAD",
				Name:            filepath.Base(filepath.Dir(w.ExePath)),
				Version:         w.ExeName,
				ExePath:         w.ExePath,
				Arch:            "x64",
				PluginInstalled: bundleReady,
				Running:         true,
				WindowTitle:     w.Title,
				HWND:            w.HWND,
			}
		}
	}

	out := make([]CADInstallation, 0, len(seen))
	for _, v := range seen {
		out = append(out, *v)
	}
	return out
}

func (b *WindowsCADBridge) LaunchCAD(exePath string) (string, error) {
	if _, err := os.Stat(exePath); err != nil {
		return "", fmt.Errorf("未找到 CAD 程序: %s", exePath)
	}
	// Prepare clean startup .scr loader so EVERY CAD version auto-loads GeekLab v7.0!
	bundleContents := resolveBundleContentsDir()
	var args []string
	if bundleContents != "" {
		lspPath := filepath.ToSlash(filepath.Join(bundleContents, "HVACPro.lsp"))
		scrPath := filepath.Join(os.TempDir(), "geeklab_v7_autoload.scr")
		scrContent := fmt.Sprintf("(if (null *hvac-version*) (load %q))\r\n", lspPath)
		if err := os.WriteFile(scrPath, []byte(scrContent), 0o644); err == nil {
			args = []string{"/b", scrPath}
		}
	}
	cmd := exec.Command(exePath, args...)
	if err := cmd.Start(); err != nil {
		return "", err
	}
	return fmt.Sprintf("已启动 %s 并自动挂载 GeekLab v7.0 插件 (PID=%d)", filepath.Base(exePath), cmd.Process.Pid), nil
}

func (b *WindowsCADBridge) resolveTargetWindow(hwnd uint64) (liveCADWin, bool) {
	wins := enumerateLiveCADWindows()
	if len(wins) == 0 {
		return liveCADWin{}, false
	}
	if hwnd != 0 {
		for _, w := range wins {
			if w.HWND == hwnd {
				return w, true
			}
		}
	}
	return wins[0], true
}

func sendWMCopyData(hwnd uintptr, commandText string) bool {
	u16, err := syscall.UTF16FromString(commandText)
	if err != nil {
		return false
	}
	cds := copyDataStruct{
		dwData: 1,
		cbData: uint32(len(u16) * 2),
		lpData: uintptr(unsafe.Pointer(&u16[0])),
	}
	var res uintptr
	r, _, _ := procSendMessageTimeoutW.Call(
		hwnd,
		wmCopyData,
		0,
		uintptr(unsafe.Pointer(&cds)),
		smtoAbortIfHung,
		1500,
		uintptr(unsafe.Pointer(&res)),
	)
	return r != 0
}

func (b *WindowsCADBridge) DispatchCommand(hwnd uint64, cmd string) CADExecResult {
	win, ok := b.resolveTargetWindow(hwnd)
	if !ok {
		return CADExecResult{OK: false, Message: "未检测到运行中的 CAD 窗口。请在顶部选择一个 CAD 一键启动，或打开您的 AutoCAD / 中望 / 浩辰。"}
	}
	_, _, _ = procShowWindow.Call(uintptr(win.HWND), swRestore)
	_, _, _ = procSetForegroundWindow.Call(uintptr(win.HWND))
	sent := sendWMCopyData(uintptr(win.HWND), "\x03\x03"+cmd+"\n")
	if !sent {
		return CADExecResult{OK: false, TargetCAD: win.Title, Message: "向 CAD 窗口发送命令超时，请确认 CAD 未停留在模态弹窗中。"}
	}
	return CADExecResult{OK: true, TargetCAD: win.Title, Message: fmt.Sprintf("已派发命令 %s 至 [%s]", cmd, win.Title)}
}

func (b *WindowsCADBridge) ScanDrawing(hwnd uint64) CADScanSummary {
	win, ok := b.resolveTargetWindow(hwnd)
	if !ok {
		return CADScanSummary{
			OK:        true,
			DwgName:   "未检测到运行中的 CAD (离线示范图纸)",
			Scale:     100,
			TotalEnts: 0,
			Layers:    []string{"0", "H-DUCT-SF", "H-DUCT-HF", "H-PIPE-LDG", "H-PIPE-LDH", "H-EQUIP", "H-ANNO"},
			Source:    "fallback_snapshot",
		}
	}
	ctxFile := filepath.Join(os.TempDir(), "geeklab_ai_context.json")
	_ = os.Remove(ctxFile)

	// Force-ensure HVACPro.lsp is loaded before running HVAISCAN
	payload := "\x03\x03"
	if bc := resolveBundleContentsDir(); bc != "" {
		lsp := filepath.ToSlash(filepath.Join(bc, "HVACPro.lsp"))
		payload += fmt.Sprintf("(if (null c:HVAISCAN) (load %q)) ", lsp)
	}
	payload += "HVAISCAN\n"
	_, _, _ = procShowWindow.Call(uintptr(win.HWND), swRestore)
	if !sendWMCopyData(uintptr(win.HWND), payload) {
		return CADScanSummary{OK: false, DwgName: win.Title, Source: "live_cad", Error: "向 CAD 发送 HVAISCAN 超时"}
	}

	deadline := time.Now().Add(8 * time.Second)
	for time.Now().Before(deadline) {
		if raw, err := os.ReadFile(ctxFile); err == nil && len(raw) > 10 {
			var parsed map[string]interface{}
			_ = json.Unmarshal(raw, &parsed)
			sum := CADScanSummary{
				OK:      true,
				DwgName: fmt.Sprint(parsed["dwg"]),
				Scale:   floatParam(parsed, "scale", 100),
				RawJSON: string(raw),
				Source:  "live_cad",
			}
			if sum.DwgName == "" || sum.DwgName == "<nil>" {
				sum.DwgName = win.Title
			}
			if n, ok := toFloatAny(parsed["total_entities"]); ok {
				sum.TotalEnts = int(n)
			}
			if lyrs, ok := parsed["layers"].([]interface{}); ok {
				for _, l := range lyrs {
					sum.Layers = append(sum.Layers, fmt.Sprint(l))
				}
			}
			return sum
		}
		time.Sleep(150 * time.Millisecond)
	}
	return CADScanSummary{OK: false, DwgName: win.Title, Source: "live_cad", Error: "等待 CAD 回传图纸扫描超时（请确认 CAD 命令行处于空闲状态）"}
}

func (b *WindowsCADBridge) ForceTakeoverScript(hwnd uint64, lispBody string) CADExecResult {
	scriptPath := filepath.Join(os.TempDir(), "geeklab_ai_script.lsp")
	resultPath := filepath.Join(os.TempDir(), "geeklab_ai_result.json")
	_ = os.Remove(resultPath)
	if err := os.WriteFile(scriptPath, []byte(lispBody), 0o644); err != nil {
		return CADExecResult{OK: false, Message: "写入绘图脚本失败: " + err.Error()}
	}

	win, ok := b.resolveTargetWindow(hwnd)
	if !ok {
		return CADExecResult{
			OK:         true,
			ScriptPath: scriptPath,
			Message:    "未检测到运行中的 CAD，已生成纯 AutoLISP 绘图脚本至临时目录；启动 CAD 后输入 HVAIRUN 即可一键落图。",
		}
	}

	_, _, _ = procShowWindow.Call(uintptr(win.HWND), swRestore)
	_, _, _ = procSetForegroundWindow.Call(uintptr(win.HWND))

	payload := "\x03\x03"
	if bc := resolveBundleContentsDir(); bc != "" {
		lsp := filepath.ToSlash(filepath.Join(bc, "HVACPro.lsp"))
		payload += fmt.Sprintf("(if (null c:HVAIRUN) (load %q)) ", lsp)
	}
	payload += "HVAIRUN\n"
	if !sendWMCopyData(uintptr(win.HWND), payload) {
		return CADExecResult{OK: false, TargetCAD: win.Title, ScriptPath: scriptPath, Message: "强制接管指令发送失败，请确认 CAD 未被对话框阻塞。"}
	}

	deadline := time.Now().Add(12 * time.Second)
	for time.Now().Before(deadline) {
		if raw, err := os.ReadFile(resultPath); err == nil && len(raw) > 5 {
			var r map[string]interface{}
			_ = json.Unmarshal(raw, &r)
			cnt := 0
			if v, ok := toFloatAny(r["created"]); ok {
				cnt = int(v)
			}
			var handles []string
			if hs, ok := r["handles"].([]interface{}); ok {
				for _, h := range hs {
					handles = append(handles, fmt.Sprint(h))
				}
			}
			return CADExecResult{
				OK:         true,
				Created:    cnt,
				Handles:    handles,
				TargetCAD:  win.Title,
				ScriptPath: scriptPath,
				Message:    fmt.Sprintf("已强制接管 [%s] 并成功落图 %d 个图元（支持一次 Ctrl+Z 完整撤销）", win.Title, cnt),
			}
		}
		time.Sleep(150 * time.Millisecond)
	}
	return CADExecResult{
		OK:         true,
		TargetCAD:  win.Title,
		ScriptPath: scriptPath,
		Message:    fmt.Sprintf("已向 [%s] 派发强制接管绘图指令（脚本已保存至 %s）", win.Title, scriptPath),
	}
}

func (b *WindowsCADBridge) OpenExternalURL(url string) error {
	verb, _ := syscall.UTF16PtrFromString("open")
	target, _ := syscall.UTF16PtrFromString(url)
	_, _, _ = procShellExecuteW.Call(0, uintptr(unsafe.Pointer(verb)), uintptr(unsafe.Pointer(target)), 0, 0, 1)
	return nil
}

func (b *WindowsCADBridge) LaunchStudio() (string, error) {
	bc := resolveBundleContentsDir()
	candidates := []string{}
	if bc != "" {
		candidates = append(candidates,
			filepath.Join(bc, "studio", "HVACPro_Studio_x64.exe"),
			filepath.Join(bc, "studio", "HVACPro_Studio_x86.exe"),
		)
	}
	if exe, err := os.Executable(); err == nil {
		d := filepath.Dir(exe)
		candidates = append(candidates,
			filepath.Join(d, "HVACPro_Studio_x64.exe"),
			filepath.Join(d, "HVACPro.bundle", "Contents", "studio", "HVACPro_Studio_x64.exe"),
		)
	}
	for _, p := range candidates {
		if _, err := os.Stat(p); err == nil {
			cmd := exec.Command(p)
			if err := cmd.Start(); err == nil {
				return "已启动联动式 Apple HIG 焓湿图与压焓图工作站", nil
			}
		}
	}
	return "", fmt.Errorf("未找到 HVACPro_Studio_x64.exe")
}

// openDesktopAppWindow launches GeekLab Hub in Microsoft Edge / Chrome --app frameless desktop window!
func openDesktopAppWindow(url string) {
	profileDir := filepath.Join(defaultDataDir(), "desktop_app_profile")
	_ = os.MkdirAll(profileDir, 0o755)
	browsers := []string{
		`C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe`,
		`C:\Program Files\Microsoft\Edge\Application\msedge.exe`,
		`C:\Program Files\Google\Chrome\Application\chrome.exe`,
		`C:\Program Files (x86)\Google\Chrome\Application\chrome.exe`,
	}
	for _, b := range browsers {
		if _, err := os.Stat(b); err == nil {
			cmd := exec.Command(b,
				"--app="+url,
				"--window-size=1420,880",
				"--user-data-dir="+profileDir,
				"--no-first-run",
				"--disable-extensions",
			)
			if cmd.Start() == nil {
				return
			}
		}
	}
	// Fallback to default browser
	verb, _ := syscall.UTF16PtrFromString("open")
	target, _ := syscall.UTF16PtrFromString(url)
	_, _, _ = procShellExecuteW.Call(0, uintptr(unsafe.Pointer(verb)), uintptr(unsafe.Pointer(target)), 0, 0, 1)
}
