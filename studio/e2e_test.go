package main

import (
	"bytes"
	"encoding/json"
	"io"
	"math"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

func postJSON(t *testing.T, url string, payload interface{}) *http.Response {
	t.Helper()
	raw, err := json.Marshal(payload)
	if err != nil {
		t.Fatalf("marshal payload: %v", err)
	}
	resp, err := http.Post(url, "application/json", bytes.NewReader(raw))
	if err != nil {
		t.Fatalf("POST %s: %v", url, err)
	}
	return resp
}

func TestStudioHTTPIndexAndAppleHIGTokens(t *testing.T) {
	ts := httptest.NewServer(newStudioMux())
	defer ts.Close()

	resp, err := http.Get(ts.URL + "/")
	if err != nil {
		t.Fatalf("GET /: %v", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("GET / status=%d", resp.StatusCode)
	}
	bodyBytes, _ := io.ReadAll(resp.Body)
	html := string(bodyBytes)

	requiredTokens := []string{
		"GeekLab 暖通社",
		"apple-seg",
		"backdrop-filter",
		"--bg-grouped",
		"--bg-cell",
		"--accent-fill",
		"--accent-text",
		"--glass-highlight",
		"prefers-reduced-motion",
		"prefers-reduced-transparency",
		"prefers-contrast: more",
		"/api/state",
		"/api/process",
		"/api/export/dxf",
		"/api/insert-to-cad",
		"/api/ui-sync",
	}
	for _, tok := range requiredTokens {
		if !strings.Contains(html, tok) {
			t.Errorf("Studio index.html missing expected Apple HIG / API token %q", tok)
		}
	}
}

func TestStudioCitiesStaticJSON(t *testing.T) {
	ts := httptest.NewServer(newStudioMux())
	defer ts.Close()

	resp, err := http.Get(ts.URL + "/cities.json")
	if err != nil {
		t.Fatalf("GET /cities.json: %v", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("GET /cities.json status=%d", resp.StatusCode)
	}
	var cities []map[string]interface{}
	if err := json.NewDecoder(resp.Body).Decode(&cities); err != nil {
		t.Fatalf("decode cities.json: %v", err)
	}
	if len(cities) < 350 {
		t.Fatalf("expected >= 350 GB50736 cities, got %d", len(cities))
	}
	foundAlt := map[string]float64{}
	foundPatm := map[string]float64{}
	for _, c := range cities {
		if name, ok := c["city"].(string); ok {
			alt, _ := c["altitude_m"].(float64)
			patm, _ := c["patm_kpa"].(float64)
			foundAlt[name] = alt
			foundPatm[name] = patm
		}
	}
	for _, must := range []string{"北京", "上海", "广州", "哈尔滨", "拉萨"} {
		if _, ok := foundAlt[must]; !ok {
			t.Errorf("cities.json missing expected Chinese design city %q", must)
		}
	}
	if foundAlt["拉萨"] < 3500 {
		t.Errorf("Lhasa altitude_m expected >= 3500m, got %.1f", foundAlt["拉萨"])
	}
	if foundPatm["拉萨"] < 60 || foundPatm["拉萨"] > 70 {
		t.Errorf("Lhasa patm_kpa expected ~64.5 kPa, got %.2f", foundPatm["拉萨"])
	}
}

func TestStudioAll6PsychroStateModesRoundtrip(t *testing.T) {
	ts := httptest.NewServer(newStudioMux())
	defer ts.Close()

	for _, alt := range []float64{0.0, 3650.0} {
		// Base state: 26 C, 55% RH
		resp := postJSON(t, ts.URL+"/api/state", map[string]interface{}{
			"mode": "tdb_rh", "v1": 26.0, "v2": 55.0, "alt": alt, "label": "BASE",
		})
		if resp.StatusCode != http.StatusOK {
			t.Fatalf("alt=%.0f tdb_rh status=%d", alt, resp.StatusCode)
		}
		var base PsychroState
		if err := json.NewDecoder(resp.Body).Decode(&base); err != nil {
			t.Fatalf("decode base state: %v", err)
		}
		resp.Body.Close()

		cases := []struct {
			mode   string
			v1, v2 float64
		}{
			{"tdb_twb", base.Tdb, base.Twb},
			{"tdb_tdp", base.Tdb, base.Tdp},
			{"tdb_d", base.Tdb, base.D},
			{"tdb_h", base.Tdb, base.H},
			{"h_d", base.H, base.D},
		}
		for _, tc := range cases {
			r := postJSON(t, ts.URL+"/api/state", map[string]interface{}{
				"mode": tc.mode, "v1": tc.v1, "v2": tc.v2, "alt": alt, "label": tc.mode,
			})
			if r.StatusCode != http.StatusOK {
				t.Fatalf("alt=%.0f mode=%s status=%d", alt, tc.mode, r.StatusCode)
			}
			var got PsychroState
			if err := json.NewDecoder(r.Body).Decode(&got); err != nil {
				t.Fatalf("decode %s: %v", tc.mode, err)
			}
			r.Body.Close()

			if math.Abs(got.Tdb-base.Tdb) > 0.35 {
				t.Errorf("alt=%.0f mode=%s Tdb=%.3f want %.3f", alt, tc.mode, got.Tdb, base.Tdb)
			}
			if math.Abs(got.RH-base.RH) > 1.2 {
				t.Errorf("alt=%.0f mode=%s RH=%.2f want %.2f", alt, tc.mode, got.RH, base.RH)
			}
			if math.Abs(got.D-base.D) > 0.25 {
				t.Errorf("alt=%.0f mode=%s D=%.3f want %.3f", alt, tc.mode, got.D, base.D)
			}
			if math.Abs(got.H-base.H) > 0.6 {
				t.Errorf("alt=%.0f mode=%s H=%.3f want %.3f", alt, tc.mode, got.H, base.H)
			}
		}
	}
}

func TestStudioAll12ProcessesHTTP(t *testing.T) {
	ts := httptest.NewServer(newStudioMux())
	defer ts.Close()

	modes := []string{
		"sensible_heat", "sensible_cool", "cool_dehum_adp",
		"steam_humidify", "adiabatic_humidify", "mixing",
		"summer_1ret", "summer_2ret", "doas_fcu",
		"winter_heat_hum", "desiccant", "heat_recovery",
	}
	for _, m := range modes {
		resp := postJSON(t, ts.URL+"/api/process", map[string]interface{}{
			"process_type": m,
			"alt":          50.0,
			"t1":           33.5,
			"rh1":          65.0,
			"t2":           26.0,
			"rh2":          55.0,
			"q_total":      18000.0,
			"fa_ratio":     25.0,
			"dt_sup":       10.0,
			"t_target":     14.0,
			"rh_target":    90.0,
		})
		if resp.StatusCode != http.StatusOK {
			t.Fatalf("process %s status=%d", m, resp.StatusCode)
		}
		var res ProcessResult
		if err := json.NewDecoder(resp.Body).Decode(&res); err != nil {
			t.Fatalf("decode process %s: %v", m, err)
		}
		resp.Body.Close()

		if len(res.Points) < 2 {
			t.Errorf("process %s returned <2 points (%d)", m, len(res.Points))
		}
		if len(res.Segments) < 1 {
			t.Errorf("process %s returned <1 segments (%d)", m, len(res.Segments))
		}
		if len(res.Summary) == 0 {
			t.Errorf("process %s returned empty engineering summary", m)
		}
	}
}

func TestStudioAll10RefrigerantsCycleHTTP(t *testing.T) {
	ts := httptest.NewServer(newStudioMux())
	defer ts.Close()

	resp, err := http.Get(ts.URL + "/api/refrigerants")
	if err != nil {
		t.Fatalf("GET /api/refrigerants: %v", err)
	}
	var refs []RefrigerantSpec
	if err := json.NewDecoder(resp.Body).Decode(&refs); err != nil {
		t.Fatalf("decode refrigerants: %v", err)
	}
	resp.Body.Close()
	if len(refs) != 10 {
		t.Fatalf("expected 10 refrigerants, got %d", len(refs))
	}

	for _, ref := range refs {
		tEvap, tCond := 5.0, 45.0
		if ref.Code == "R744" {
			// Subcritical CO2 cycle below Tc=30.98 C
			tEvap, tCond = -10.0, 22.0
		}
		r := postJSON(t, ts.URL+"/api/cycle", map[string]interface{}{
			"code":      ref.Code,
			"t_evap":    tEvap,
			"t_cond":    tCond,
			"superheat": 5.0,
			"subcool":   4.0,
			"eta_isen":  0.78,
			"cap_kw":    120.0,
		})
		if r.StatusCode != http.StatusOK {
			t.Fatalf("cycle %s status=%d", ref.Code, r.StatusCode)
		}
		var cyc CycleResult
		if err := json.NewDecoder(r.Body).Decode(&cyc); err != nil {
			t.Fatalf("decode cycle %s: %v", ref.Code, err)
		}
		r.Body.Close()

		if len(cyc.Dome) < 35 {
			t.Errorf("%s dome too sparse: %d pts", ref.Code, len(cyc.Dome))
		}
		if len(cyc.Cycle) < 4 {
			t.Errorf("%s expected >=4 cycle points, got %d", ref.Code, len(cyc.Cycle))
		}
		if cyc.COPCool < 1.5 || cyc.COPCool > 12.0 {
			t.Errorf("%s unexpected COPCool=%.2f", ref.Code, cyc.COPCool)
		}
		if cyc.COPHeat <= cyc.COPCool {
			t.Errorf("%s COPHeat (%.2f) must exceed COPCool (%.2f)", ref.Code, cyc.COPHeat, cyc.COPCool)
		}
		if cyc.PRatio <= 1.1 {
			t.Errorf("%s pressure ratio too low: %.2f", ref.Code, cyc.PRatio)
		}
	}
}

func TestStudioHydraulicsAndThermalHTTP(t *testing.T) {
	ts := httptest.NewServer(newStudioMux())
	defer ts.Close()

	// 1. Rectangular & round ducts
	for _, req := range []map[string]interface{}{
		{"q": 5000, "shape": "RECT", "w": 800, "h": 400, "len": 25, "zeta": 3.5},
		{"q": 3600, "shape": "ROUND", "w": 450, "h": 450, "len": 15, "zeta": 2.0},
	} {
		resp := postJSON(t, ts.URL+"/api/duct", req)
		if resp.StatusCode != http.StatusOK {
			t.Fatalf("POST /api/duct status=%d", resp.StatusCode)
		}
		var out DuctCalcResult
		if err := json.NewDecoder(resp.Body).Decode(&out); err != nil {
			t.Fatalf("decode duct: %v", err)
		}
		resp.Body.Close()
		if out.V <= 0 || out.Rm <= 0 || out.DpTotal <= 0 || out.Thickness < 0.5 {
			t.Errorf("invalid duct result: %+v", out)
		}
	}

	// 2. Pipe balance (unbalanced network should flag gb50736_pass=false)
	resp := postJSON(t, ts.URL+"/api/pipe-balance", map[string]interface{}{
		"is_hot": false,
		"branches": []map[string]interface{}{
			{"name": "远端主环", "flow_m3h": 18.0, "dn": 65, "len_m": 120.0, "zeta": 12.0, "equip_kpa": 45.0},
			{"name": "近端支环", "flow_m3h": 12.0, "dn": 65, "len_m": 15.0, "zeta": 4.0, "equip_kpa": 20.0},
		},
	})
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("POST /api/pipe-balance status=%d", resp.StatusCode)
	}
	var pb map[string]interface{}
	if err := json.NewDecoder(resp.Body).Decode(&pb); err != nil {
		t.Fatalf("decode pipe-balance: %v", err)
	}
	resp.Body.Close()
	if pb["gb50736_pass"] != false {
		t.Errorf("expected unbalanced pipe network to fail 15%% GB50736 check, got %v", pb)
	}

	// 3. Thermal anti-condensation check: insulated (pass) vs uninsulated glass (fail)
	respPass := postJSON(t, ts.URL+"/api/thermal", map[string]interface{}{
		"ti": 20, "to": -12, "rhi": 55,
		"layers": []map[string]interface{}{
			{"name": "加气混凝土", "thick_mm": 200, "lambda": 0.22},
			{"name": "挤塑聚苯板XPS", "thick_mm": 70, "lambda": 0.030},
		},
	})
	var thPass map[string]interface{}
	_ = json.NewDecoder(respPass.Body).Decode(&thPass)
	respPass.Body.Close()
	if thPass["pass"] != true {
		t.Errorf("expected insulated wall to pass condensation check, got %v", thPass)
	}

	respFail := postJSON(t, ts.URL+"/api/thermal", map[string]interface{}{
		"ti": 22, "to": -15, "rhi": 65,
		"layers": []map[string]interface{}{
			{"name": "单层普通玻璃", "thick_mm": 6, "lambda": 0.76},
		},
	})
	var thFail map[string]interface{}
	_ = json.NewDecoder(respFail.Body).Decode(&thFail)
	respFail.Body.Close()
	if thFail["pass"] != false {
		t.Errorf("expected single-pane glass at -15C/65%%RH to trigger condensation warning, got %v", thFail)
	}
}

func TestStudioDXFExportHTTPAndLivePanelBridgeSync(t *testing.T) {
	// Isolate APPDATA/HOME for ui_state.json roundtrip testing
	tmpHome := t.TempDir()
	origAppData, hadAppData := os.LookupEnv("APPDATA")
	_ = os.Setenv("APPDATA", tmpHome)
	defer func() {
		if hadAppData {
			_ = os.Setenv("APPDATA", origAppData)
		} else {
			_ = os.Unsetenv("APPDATA")
		}
	}()

	ts := httptest.NewServer(newStudioMux())
	defer ts.Close()

	// 1. Export DXF in both gb_id and ashrae modes
	for _, coord := range []string{"gb_id", "ashrae"} {
		resp := postJSON(t, ts.URL+"/api/export/dxf", map[string]interface{}{
			"coord_mode":   coord,
			"alt":          500,
			"show_comfort": true,
			"show_dc":      true,
			"process_req": map[string]interface{}{
				"process_type": "summer_1ret",
				"t1":           33.5, "rh1": 65, "t2": 26, "rh2": 55, "q_total": 15000,
			},
		})
		if resp.StatusCode != http.StatusOK {
			t.Fatalf("export/dxf %s status=%d", coord, resp.StatusCode)
		}
		raw, _ := io.ReadAll(resp.Body)
		resp.Body.Close()
		txt := string(raw)
		if !strings.Contains(txt, "AC1009") || !strings.Contains(txt, "DASHED") || strings.Contains(txt, "LWPOLYLINE") {
			t.Fatalf("export/dxf %s failed strict R12 sanity check", coord)
		}
	}

	// 2. UI sync GET/POST + invalid theme 400 + live mock panel bridge forwarding
	var receivedTheme atomic.Value
	var receivedDXFBytes atomic.Int64
	mockBridge := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/api/theme":
			var p map[string]string
			_ = json.NewDecoder(r.Body).Decode(&p)
			receivedTheme.Store(p["theme"])
			writeJSON(w, map[string]interface{}{"ok": true})
		case "/api/cad-insert-dxf":
			b, _ := io.ReadAll(r.Body)
			receivedDXFBytes.Store(int64(len(b)))
			writeJSON(w, map[string]interface{}{"ok": true, "message": "mock CAD inserted"})
		default:
			http.NotFound(w, r)
		}
	}))
	defer mockBridge.Close()

	bridgePort := mockBridge.Listener.Addr().(*net.TCPAddr).Port
	stateDir := filepath.Join(tmpHome, "GeekLabHVAC")
	_ = os.MkdirAll(stateDir, 0o755)
	_ = os.WriteFile(filepath.Join(stateDir, "ui_state.json"), []byte(
		`{"theme":"dark","panel_bridge_port":`+jsonNumber(bridgePort)+`,"cad_connected":true}`,
	), 0o644)

	// Invalid theme should 400
	badResp := postJSON(t, ts.URL+"/api/ui-sync", map[string]string{"theme": "neon"})
	badResp.Body.Close()
	if badResp.StatusCode != http.StatusBadRequest {
		t.Fatalf("expected 400 for invalid theme, got %d", badResp.StatusCode)
	}

	// Valid theme update -> persisted AND forwarded to mock bridge
	okResp := postJSON(t, ts.URL+"/api/ui-sync", map[string]string{"theme": "light"})
	if okResp.StatusCode != http.StatusOK {
		t.Fatalf("POST /api/ui-sync status=%d", okResp.StatusCode)
	}
	var synced map[string]interface{}
	_ = json.NewDecoder(okResp.Body).Decode(&synced)
	okResp.Body.Close()
	if synced["theme"] != "light" {
		t.Fatalf("expected synced theme=light, got %v", synced["theme"])
	}

	// Wait briefly for async forward goroutine
	deadline := time.Now().Add(1500 * time.Millisecond)
	for time.Now().Before(deadline) {
		if v, ok := receivedTheme.Load().(string); ok && v == "light" {
			break
		}
		time.Sleep(25 * time.Millisecond)
	}
	if v, _ := receivedTheme.Load().(string); v != "light" {
		t.Errorf("expected panel bridge to receive forwarded theme 'light', got %q", v)
	}

	// 3. One-click insert-to-cad via live bridge -> mode=="live_cad"
	insResp := postJSON(t, ts.URL+"/api/insert-to-cad", map[string]interface{}{
		"coord_mode": "gb_id", "alt": 0, "show_comfort": true, "show_dc": false,
	})
	if insResp.StatusCode != http.StatusOK {
		t.Fatalf("POST /api/insert-to-cad status=%d", insResp.StatusCode)
	}
	var insOut map[string]interface{}
	_ = json.NewDecoder(insResp.Body).Decode(&insOut)
	insResp.Body.Close()
	if insOut["ok"] != true || insOut["mode"] != "live_cad" {
		t.Fatalf("expected live_cad bridge response, got %v", insOut)
	}
	if receivedDXFBytes.Load() < 5000 {
		t.Errorf("bridge received unexpectedly small DXF payload: %d bytes", receivedDXFBytes.Load())
	}

	// 4. Fallback saved_temp mode when bridge port is 0
	_ = os.WriteFile(filepath.Join(stateDir, "ui_state.json"), []byte(`{"theme":"light","panel_bridge_port":0}`), 0o644)
	insFallback := postJSON(t, ts.URL+"/api/insert-to-cad", map[string]interface{}{
		"coord_mode": "ashrae", "alt": 0, "show_comfort": true, "show_dc": true,
	})
	var fbOut map[string]interface{}
	_ = json.NewDecoder(insFallback.Body).Decode(&fbOut)
	insFallback.Body.Close()
	if fbOut["ok"] != true || fbOut["mode"] != "saved_temp" {
		t.Fatalf("expected saved_temp fallback, got %v", fbOut)
	}
	if pathStr, _ := fbOut["path"].(string); pathStr == "" {
		t.Fatalf("expected saved DXF path in fallback response")
	} else if st, err := os.Stat(pathStr); err != nil || st.Size() < 5000 {
		t.Errorf("fallback DXF file missing or too small: %v", err)
	}
}

func jsonNumber(n int) string {
	b, _ := json.Marshal(n)
	return string(b)
}
