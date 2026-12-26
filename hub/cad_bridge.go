package main

import (
	"os"
	"path/filepath"
	"runtime"
)

// CADBridge abstracts Windows CAD auto-discovery, launching, and Force-Takeover drawing injection
// so the Hub server & Hermes Agent are 100% unit-testable cross-platform.
type CADBridge interface {
	ScanInstalledCADs() []CADInstallation
	AddCustomCADPath(path string) error
	LaunchCAD(exePath string) (string, error)
	DispatchCommand(hwnd uint64, cmd string) CADExecResult
	ScanDrawing(hwnd uint64) CADScanSummary
	ForceTakeoverScript(hwnd uint64, lispBody string) CADExecResult
	OpenExternalURL(url string) error
	LaunchStudio() (string, error)
}

func defaultDataDir() string {
	if app := os.Getenv("GEEKLAB_DATA_DIR"); app != "" {
		return app
	}
	if runtime.GOOS == "windows" {
		if app := os.Getenv("APPDATA"); app != "" {
			return filepath.Join(app, "GeekLabHVAC")
		}
	}
	home, _ := os.UserHomeDir()
	if home == "" {
		home = os.TempDir()
	}
	return filepath.Join(home, ".geeklab_hvac")
}

// resolveBundleContentsDir locates HVACPro.bundle/Contents relative to executable, working dir, or %APPDATA%.
func resolveBundleContentsDir() string {
	candidates := []string{}
	if exe, err := os.Executable(); err == nil {
		dir := filepath.Dir(exe)
		candidates = append(candidates,
			filepath.Join(dir, "HVACPro.bundle", "Contents"),
			filepath.Join(dir, "..", "HVACPro.bundle", "Contents"),
			filepath.Join(dir, ".."),
			dir,
		)
	}
	if wd, err := os.Getwd(); err == nil {
		candidates = append(candidates,
			filepath.Join(wd, "HVACPro.bundle", "Contents"),
			filepath.Join(wd, "..", "GeekLab暖通社_CAD智能设计辅助插件", "HVACPro.bundle", "Contents"),
		)
	}
	if app := os.Getenv("APPDATA"); app != "" {
		candidates = append(candidates,
			filepath.Join(app, "Autodesk", "ApplicationPlugins", "HVACPro.bundle", "Contents"),
			filepath.Join(app, "HVACPro", "HVACPro.bundle", "Contents"),
		)
	}
	if local := os.Getenv("LOCALAPPDATA"); local != "" {
		candidates = append(candidates,
			filepath.Join(local, "GeekLabHVAC", "HVACPro.bundle", "Contents"),
		)
	}
	for _, c := range candidates {
		if c == "" {
			continue
		}
		if _, err := os.Stat(filepath.Join(c, "HVACPro.lsp")); err == nil {
			return c
		}
		if _, err := os.Stat(filepath.Join(c, "library", "block_catalog.json")); err == nil {
			return c
		}
	}
	return ""
}
