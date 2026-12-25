package main

import (
	"encoding/json"
	"os"
	"path/filepath"
)

const (
	DockLeft  = "left"
	DockRight = "right"
	DockFloat = "float"

	ThemeDark  = "dark"
	ThemeLight = "light"

	TabAI    = "ai"
	TabTools = "tools"

	SendAuto       = "auto"
	SendKeystrokes = "keys"
)

// Rect is a platform-independent screen rectangle.
type Rect struct {
	Left, Top, Right, Bottom int32
}

func (r Rect) Width() int32  { return r.Right - r.Left }
func (r Rect) Height() int32 { return r.Bottom - r.Top }

// PanelState persists user drag/dock/theme/collapse preferences between CAD sessions.
type PanelState struct {
	DockMode      string `json:"dock_mode"`      // "left", "right", "float"
	Theme         string `json:"theme"`          // "dark" (Apple HIG Dark), "light" (Apple HIG Light)
	ActiveTab     string `json:"active_tab"`     // "ai" (DeepSeek Terminal), "tools" (227 Commands)
	SendMode      string `json:"send_mode"`      // "auto", "keys"
	Pinned        bool   `json:"pinned"`         // Always on top even when switching away from CAD
	Collapsed     bool   `json:"collapsed"`      // Collapsed to thin side strip
	ShowFavorites bool   `json:"show_favorites"` // Show quick 12-button grid
	FloatX        int32  `json:"float_x"`
	FloatY        int32  `json:"float_y"`
	Width         int32  `json:"width"`
	Height        int32  `json:"height"`
}

func DefaultPanelState() PanelState {
	return PanelState{
		DockMode:      DockLeft,
		Theme:         ThemeDark,
		ActiveTab:     TabAI,
		SendMode:      SendAuto,
		Pinned:        false,
		Collapsed:     false,
		ShowFavorites: true,
		FloatX:        40,
		FloatY:        140,
		Width:         380,
		Height:        760,
	}
}

func ClampInt32(v, lo, hi int32) int32 {
	if hi < lo {
		return lo
	}
	if v < lo {
		return lo
	}
	if v > hi {
		return hi
	}
	return v
}

// ComputeDockedRect calculates the target panel window rectangle given the CAD window
// rectangle, the monitor work area, and user panel state.
func ComputeDockedRect(cad Rect, workArea Rect, st PanelState, dpiScale float64) Rect {
	if dpiScale < 1.0 {
		dpiScale = 1.0
	}
	s := func(px int32) int32 { return int32(float64(px)*dpiScale + 0.5) }

	w := st.Width
	if w < s(240) {
		w = s(380)
	}
	if w > s(680) {
		w = s(680)
	}
	if st.Collapsed {
		w = s(30)
	}

	h := st.Height
	if h < s(380) {
		h = s(680)
	}

	// If floating or no valid CAD rect, clamp floating position inside workArea.
	if st.DockMode == DockFloat || cad.Width() < 300 || cad.Height() < 260 {
		maxH := workArea.Height() - s(24)
		if maxH > s(300) && h > maxH {
			h = maxH
		}
		x := ClampInt32(st.FloatX, workArea.Left, workArea.Right-w)
		y := ClampInt32(st.FloatY, workArea.Top, workArea.Bottom-h)
		return Rect{Left: x, Top: y, Right: x + w, Bottom: y + h}
	}

	// Dock snugly inside the CAD drawing viewport area (below Ribbon/Menu, above Command/Status bar).
	topOffset := s(138)
	botOffset := s(54)
	dockTop := cad.Top + topOffset
	dockBot := cad.Bottom - botOffset
	if dockBot-dockTop < s(320) {
		dockTop = cad.Top + s(40)
		dockBot = cad.Bottom - s(28)
	}
	dockTop = ClampInt32(dockTop, workArea.Top, workArea.Bottom-s(300))
	dockBot = ClampInt32(dockBot, dockTop+s(300), workArea.Bottom)

	var x int32
	if st.DockMode == DockRight {
		x = cad.Right - w - s(10)
	} else {
		x = cad.Left + s(8)
	}
	x = ClampInt32(x, workArea.Left, workArea.Right-w)

	return Rect{
		Left:   x,
		Top:    dockTop,
		Right:  x + w,
		Bottom: dockBot,
	}
}

func stateFilePath() string {
	base := os.Getenv("APPDATA")
	if base == "" {
		home, err := os.UserHomeDir()
		if err != nil {
			return ""
		}
		base = home
	}
	return filepath.Join(base, "GeekLabHVAC", "panel_state.json")
}

func LoadPanelState(path string) PanelState {
	st := DefaultPanelState()
	if path == "" {
		path = stateFilePath()
	}
	if path == "" {
		return st
	}
	raw, err := os.ReadFile(path)
	if err != nil {
		return st
	}
	var parsed PanelState
	if err := json.Unmarshal(raw, &parsed); err != nil {
		return st
	}
	if parsed.DockMode != DockLeft && parsed.DockMode != DockRight && parsed.DockMode != DockFloat {
		parsed.DockMode = DockLeft
	}
	if parsed.Theme != ThemeDark && parsed.Theme != ThemeLight {
		parsed.Theme = ThemeDark
	}
	if parsed.ActiveTab != TabAI && parsed.ActiveTab != TabTools {
		parsed.ActiveTab = TabAI
	}
	if parsed.SendMode != SendAuto && parsed.SendMode != SendKeystrokes {
		parsed.SendMode = SendAuto
	}
	if parsed.Width < 240 || parsed.Width > 760 {
		parsed.Width = 380
	}
	if parsed.Height < 360 || parsed.Height > 1800 {
		parsed.Height = 720
	}
	return parsed
}

func SavePanelState(path string, st PanelState) error {
	if path == "" {
		path = stateFilePath()
	}
	if path == "" {
		return nil
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	raw, err := json.MarshalIndent(st, "", "  ")
	if err != nil {
		return err
	}
	return os.WriteFile(path, raw, 0o644)
}
