package main

import (
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

// SharedUIState synchronizes theme, CAD link, DeepSeek status, and local bridge port
// between HVACDockPanel and HVACPro Studio in real time.
type SharedUIState struct {
	Theme           string `json:"theme"` // "dark" (Claude Charcoal) or "light" (Warm Paper)
	PanelBridgePort int    `json:"panel_bridge_port"`
	CADConnected    bool   `json:"cad_connected"`
	CADTitle        string `json:"cad_title"`
	DeepSeekReady   bool   `json:"deepseek_ready"`
	DeepSeekModel   string `json:"deepseek_model"`
	UpdatedAt       int64  `json:"updated_at"`
}

func sharedUIStatePath() string {
	base := os.Getenv("APPDATA")
	if base == "" {
		home, err := os.UserHomeDir()
		if err != nil {
			return ""
		}
		base = home
	}
	return filepath.Join(base, "GeekLabHVAC", "ui_state.json")
}

func SaveSharedUIState(path string, st SharedUIState) error {
	if path == "" {
		path = sharedUIStatePath()
	}
	if path == "" {
		return nil
	}
	st.UpdatedAt = time.Now().Unix()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	raw, err := json.MarshalIndent(st, "", "  ")
	if err != nil {
		return err
	}
	return os.WriteFile(path, raw, 0o644)
}

func LoadSharedUIState(path string) SharedUIState {
	if path == "" {
		path = sharedUIStatePath()
	}
	st := SharedUIState{Theme: ThemeDark, DeepSeekModel: DefaultDeepSeekModel}
	if path == "" {
		return st
	}
	raw, err := os.ReadFile(path)
	if err != nil {
		return st
	}
	_ = json.Unmarshal(raw, &st)
	if st.Theme != ThemeDark && st.Theme != ThemeLight {
		st.Theme = ThemeDark
	}
	return st
}

// PanelBridge provides a local 127.0.0.1 HTTP server for live Panel <-> Studio linkage.
type PanelBridge struct {
	mu            sync.RWMutex
	Port          int
	StatePath     string
	State         SharedUIState
	OnThemeChange func(theme string)
	OnCADCommand  func(cmd string) error
	OnInsertDXF   func(dxfBytes []byte, x, y, scale float64) (string, error)
	srv           *http.Server
}

func StartPanelBridge(statePath string, initial SharedUIState) (*PanelBridge, error) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return nil, err
	}
	port := ln.Addr().(*net.TCPAddr).Port
	initial.PanelBridgePort = port
	pb := &PanelBridge{
		Port:      port,
		StatePath: statePath,
		State:     initial,
	}
	_ = SaveSharedUIState(statePath, initial)

	mux := http.NewServeMux()
	withCORS := func(h http.HandlerFunc) http.HandlerFunc {
		return func(w http.ResponseWriter, r *http.Request) {
			w.Header().Set("Access-Control-Allow-Origin", "*")
			w.Header().Set("Access-Control-Allow-Headers", "Content-Type")
			w.Header().Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
			if r.Method == http.MethodOptions {
				w.WriteHeader(http.StatusNoContent)
				return
			}
			h(w, r)
		}
	}

	mux.HandleFunc("/api/state", withCORS(func(w http.ResponseWriter, r *http.Request) {
		pb.mu.RLock()
		cur := pb.State
		pb.mu.RUnlock()
		w.Header().Set("Content-Type", "application/json; charset=utf-8")
		_ = json.NewEncoder(w).Encode(cur)
	}))

	mux.HandleFunc("/api/theme", withCORS(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			http.Error(w, "POST only", http.StatusMethodNotAllowed)
			return
		}
		var req struct {
			Theme string `json:"theme"`
		}
		if json.NewDecoder(r.Body).Decode(&req) != nil {
			http.Error(w, "bad json", http.StatusBadRequest)
			return
		}
		th := strings.ToLower(strings.TrimSpace(req.Theme))
		if th != ThemeDark && th != ThemeLight {
			http.Error(w, "theme must be dark or light", http.StatusBadRequest)
			return
		}
		pb.UpdateState(func(s *SharedUIState) { s.Theme = th })
		if pb.OnThemeChange != nil {
			pb.OnThemeChange(th)
		}
		w.Header().Set("Content-Type", "application/json; charset=utf-8")
		_, _ = w.Write([]byte(fmt.Sprintf(`{"ok":true,"theme":"%s"}`, th)))
	}))

	mux.HandleFunc("/api/cad-command", withCORS(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			http.Error(w, "POST only", http.StatusMethodNotAllowed)
			return
		}
		var req struct {
			Command string `json:"command"`
		}
		if json.NewDecoder(r.Body).Decode(&req) != nil || strings.TrimSpace(req.Command) == "" {
			http.Error(w, "missing command", http.StatusBadRequest)
			return
		}
		if pb.OnCADCommand == nil {
			http.Error(w, "cad bridge not attached", http.StatusServiceUnavailable)
			return
		}
		if err := pb.OnCADCommand(strings.ToUpper(strings.TrimSpace(req.Command))); err != nil {
			w.Header().Set("Content-Type", "application/json; charset=utf-8")
			w.WriteHeader(http.StatusConflict)
			_ = json.NewEncoder(w).Encode(map[string]any{"ok": false, "error": err.Error()})
			return
		}
		w.Header().Set("Content-Type", "application/json; charset=utf-8")
		_ = json.NewEncoder(w).Encode(map[string]any{"ok": true})
	}))

	mux.HandleFunc("/api/cad-insert-dxf", withCORS(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			http.Error(w, "POST only", http.StatusMethodNotAllowed)
			return
		}
		raw, err := io.ReadAll(io.LimitReader(r.Body, 16<<20))
		if err != nil || len(raw) < 32 {
			http.Error(w, "invalid dxf body", http.StatusBadRequest)
			return
		}
		if pb.OnInsertDXF == nil {
			http.Error(w, "cad insert handler not attached", http.StatusServiceUnavailable)
			return
		}
		msg, err := pb.OnInsertDXF(raw, 0, 0, 1.0)
		w.Header().Set("Content-Type", "application/json; charset=utf-8")
		if err != nil {
			w.WriteHeader(http.StatusConflict)
			_ = json.NewEncoder(w).Encode(map[string]any{"ok": false, "error": err.Error()})
			return
		}
		_ = json.NewEncoder(w).Encode(map[string]any{"ok": true, "message": msg})
	}))

	pb.srv = &http.Server{Handler: mux}
	go func() { _ = pb.srv.Serve(ln) }()
	return pb, nil
}

func (pb *PanelBridge) UpdateState(fn func(s *SharedUIState)) {
	pb.mu.Lock()
	fn(&pb.State)
	pb.State.PanelBridgePort = pb.Port
	snap := pb.State
	pb.mu.Unlock()
	_ = SaveSharedUIState(pb.StatePath, snap)
}

func (pb *PanelBridge) Close() {
	if pb.srv != nil {
		_ = pb.srv.Close()
	}
}
