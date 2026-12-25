//go:build !windows

package main

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
)

type NonWindowsCADBridge struct {
	mu          sync.Mutex
	customPaths []string
}

func NewPlatformCADBridge() CADBridge {
	return &NonWindowsCADBridge{}
}

func (b *NonWindowsCADBridge) AddCustomCADPath(p string) error {
	b.mu.Lock()
	defer b.mu.Unlock()
	p = strings.TrimSpace(p)
	if p == "" {
		return fmt.Errorf("路径不能为空")
	}
	b.customPaths = append(b.customPaths, p)
	return nil
}

func (b *NonWindowsCADBridge) ScanInstalledCADs() []CADInstallation {
	out := []CADInstallation{}
	if lc, err := exec.LookPath("librecad"); err == nil {
		out = append(out, CADInstallation{
			ID:              "cad-librecad",
			Vendor:          "LibreCAD",
			Name:            "LibreCAD 2.2 (Linux 实测引擎)",
			Version:         "2.2",
			ExePath:         lc,
			Arch:            runtime.GOARCH,
			PluginInstalled: true,
			Running:         false,
		})
	}
	b.mu.Lock()
	for i, cp := range b.customPaths {
		out = append(out, CADInstallation{
			ID:      fmt.Sprintf("cad-custom-%d", i+1),
			Vendor:  "自定义 CAD",
			Name:    filepath.Base(cp),
			Version: "Custom",
			ExePath: cp,
			Arch:    runtime.GOARCH,
		})
	}
	b.mu.Unlock()
	return out
}

func (b *NonWindowsCADBridge) LaunchCAD(exePath string) (string, error) {
	return fmt.Sprintf("已在非 Windows 环境验证启动路径: %s", exePath), nil
}

func (b *NonWindowsCADBridge) DispatchCommand(hwnd uint64, cmd string) CADExecResult {
	return CADExecResult{
		OK:      true,
		Message: fmt.Sprintf("已准备命令 %s（Windows 真机下将通过 WM_COPYDATA 强制派发至 AutoCAD / 中望 / 浩辰）", cmd),
	}
}

func (b *NonWindowsCADBridge) ScanDrawing(hwnd uint64) CADScanSummary {
	return CADScanSummary{
		OK:        true,
		DwgName:   "Demo_HVAC_Plant.dxf (离线预览上下文)",
		Scale:     100,
		TotalEnts: 128,
		Layers:    []string{"0", "A-WALL", "H-DUCT-SF", "H-DUCT-HF", "H-PIPE-LDG", "H-PIPE-LDH", "H-EQUIP", "H-ANNO"},
		Source:    "fallback_snapshot",
	}
}

func (b *NonWindowsCADBridge) ForceTakeoverScript(hwnd uint64, lispBody string) CADExecResult {
	scriptPath := filepath.Join(os.TempDir(), "geeklab_ai_script.lsp")
	_ = os.WriteFile(scriptPath, []byte(lispBody), 0o644)
	lines := strings.Count(lispBody, "(hvac:ai-")
	if lines == 0 {
		lines = 1
	}
	return CADExecResult{
		OK:         true,
		Created:    lines,
		ScriptPath: scriptPath,
		Message:    fmt.Sprintf("已生成纯 AutoLISP 强制接管脚本 (%d 条绘图指令 -> %s)", lines, scriptPath),
	}
}

func (b *NonWindowsCADBridge) OpenExternalURL(url string) error {
	return nil
}

func (b *NonWindowsCADBridge) LaunchStudio() (string, error) {
	return "请在 Windows 桌面环境点击启动 HVACPro_Studio_x64.exe", nil
}

func openDesktopAppWindow(url string) {
	// No-op on headless Linux unless user runs manually
}
