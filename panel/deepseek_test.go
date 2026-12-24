package main

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"
)

type mockCADExecutor struct {
	mu          sync.Mutex
	tmpDir      string
	indexPath   string
	dispatched  []string
	lastLispSrc string
}

func (m *mockCADExecutor) Dispatch(cmd string) error {
	m.mu.Lock()
	m.dispatched = append(m.dispatched, cmd)
	m.mu.Unlock()

	switch cmd {
	case "HVAISCAN":
		ctxJSON := `{
  "drawing": "ChillerPlant_B1.dwg",
  "scale": 100.0,
  "active_layer": "H-EQUIP",
  "total_entities": 294,
  "extents": [0.0, 0.0, 24000.0, 14000.0],
  "counts": {"LINE": 180, "POLY": 42, "CIRCLE_ARC": 28, "TEXT": 36, "INSERT": 8, "DIMENSION": 0, "OTHER": 0},
  "layers": [{"name": "0", "color": 7}, {"name": "H-EQUIP", "color": 3}, {"name": "H-PIPE-LDG", "color": 4}],
  "blocks": [{"name": "BLK_PUMP_END_200m3h", "count": 2}],
  "texts": [{"handle": "1A1", "layer": "H-ANNO", "x": 6000.0, "y": 7000.0, "text": "冷冻机房"}],
  "closed_regions": [{"handle": "1B2", "layer": "H-ROOM-AREA", "area_m2": 192.0, "bbox": [0.0, 0.0, 16000.0, 12000.0]}]
}`
		_ = os.WriteFile(filepath.Join(m.tmpDir, "geeklab_cad_ctx.json"), []byte(ctxJSON), 0o644)
		_ = os.WriteFile(filepath.Join(m.tmpDir, "geeklab_cad_ctx.done"), []byte("OK\n"), 0o644)
	case "HVAIRUN":
		raw, err := os.ReadFile(filepath.Join(m.tmpDir, "geeklab_ai_exec.lsp"))
		if err != nil {
			return err
		}
		m.mu.Lock()
		m.lastLispSrc = string(raw)
		m.mu.Unlock()
		// Count (hvac:ai-*) invocations to simulate real entity creation count
		created := strings.Count(string(raw), "(hvac:ai-")
		resJSON := fmt.Sprintf(`{"ok":true,"created_count":%d,"drawing":"ChillerPlant_B1.dwg","error":"","extents":[0,0,24000,14000],"handles":["2F1","2F2","2F3"],"log":["EXEC_OK"]}`, created)
		_ = os.WriteFile(filepath.Join(m.tmpDir, "geeklab_cad_result.json"), []byte(resJSON), 0o644)
		_ = os.WriteFile(filepath.Join(m.tmpDir, "geeklab_cad_result.done"), []byte("OK\n"), 0o644)
	}
	return nil
}

func (m *mockCADExecutor) TempDir() string           { return m.tmpDir }
func (m *mockCADExecutor) PollTimeout() time.Duration { return 3 * time.Second }
func (m *mockCADExecutor) LibraryIndexPath() string  { return m.indexPath }

func TestDeepSeekBidirectionalCADLoop(t *testing.T) {
	tmpDir := t.TempDir()
	// Create realistic sample block_index.csv matching v6.0 library
	idxPath := filepath.Join(tmpDir, "block_index.csv")
	csvData := "分类,图块名称,相对路径,说明\n" +
		"冷热源机房设备,离心/磁悬浮冷水机组 1400kW,blocks/plant/BLK_CH_CENT_275_1400kW.dxf,离心式冷水机组\n" +
		"冷热源机房设备,低噪方形横流冷却塔 500m3/h,blocks/plant/BLK_CT_SQ_335_500T.dxf,方形冷却塔\n" +
		"冷热源机房设备,卧式端吸离心水泵 200m3/h,blocks/plant/BLK_PUMP_END_301_200m3h.dxf,端吸离心泵\n"
	if err := os.WriteFile(idxPath, []byte(csvData), 0o644); err != nil {
		t.Fatal(err)
	}

	turn := 0
	var sawCADContext, sawCADResult bool
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer sk-deepseek-test-123456" {
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		var req struct {
			Model    string      `json:"model"`
			Messages []dsMessage `json:"messages"`
			Tools    []any       `json:"tools"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		if len(req.Tools) != 5 {
			t.Errorf("expected 5 CAD tools sent to DeepSeek API, got %d", len(req.Tools))
		}
		turn++
		w.Header().Set("Content-Type", "application/json")
		switch turn {
		case 1:
			// Turn 1: DeepSeek requests live CAD inspection + water flow calculation
			_, _ = w.Write([]byte(`{"choices":[{"message":{"role":"assistant","tool_calls":[
				{"id":"call_scan_1","type":"function","function":{"name":"inspect_cad_drawing","arguments":"{}"}},
				{"id":"call_calc_1","type":"function","function":{"name":"hvac_engineering_calc","arguments":"{\"calc_type\":\"water_flow\",\"cooling_kw\":1400,\"delta_t\":5}"}}
			]}}]}`))
		case 2:
			// Verify CAD context JSON was genuinely fed back to DeepSeek!
			for _, m := range req.Messages {
				if m.Role == "tool" && m.Name == "inspect_cad_drawing" && strings.Contains(m.Content, "ChillerPlant_B1.dwg") {
					sawCADContext = true
				}
			}
			// Turn 2: DeepSeek inserts a real centrifugal chiller & pumps, AND draws double-line pipes/ducts!
			_, _ = w.Write([]byte(`{"choices":[{"message":{"role":"assistant","tool_calls":[
				{"id":"call_blk_2","type":"function","function":{"name":"insert_hvac_block","arguments":"{\"blocks\":[{\"keyword\":\"离心冷水机组 1400kW\",\"x\":4000,\"y\":4000,\"label\":\"CH-1\"},{\"keyword\":\"卧式端吸离心水泵 200m3/h\",\"x\":9500,\"y\":4000,\"label\":\"CHWP-1\"}]}"}},
				{"id":"call_draw_2","type":"function","function":{"name":"draw_cad_elements","arguments":"{\"actions\":[{\"type\":\"room\",\"x1\":0,\"y1\":0,\"x2\":16000,\"y2\":12000,\"name\":\"制冷机房\"},{\"type\":\"pipe\",\"x1\":6000,\"y1\":4000,\"x2\":8800,\"y2\":4000,\"layer\":\"H-PIPE-LDG\",\"label\":\"DN200 CHWS\"},{\"type\":\"duct\",\"x1\":1000,\"y1\":9500,\"x2\":14000,\"y2\":9500,\"width\":800,\"layer\":\"H-DUCT-SF\",\"label\":\"SF 800x400\"}]}"}}
			]}}]}`))
		default:
			// Verify real CAD execution feedback (handles & created_count) was fed back to DeepSeek!
			for _, m := range req.Messages {
				if m.Role == "tool" && m.Name == "draw_cad_elements" && strings.Contains(m.Content, "\"created_count\":3") {
					sawCADResult = true
				}
			}
			_, _ = w.Write([]byte(`{"choices":[{"message":{"role":"assistant","content":"已读取 ChillerPlant_B1.dwg (192㎡)，并在制冷机房中完成 1400kW 离心冷机、DN200 冷冻水供管及 800x400 送风管绘制（全部支持单步 UNDO）。"}}]}`))
		}
	}))
	defer srv.Close()

	cfgPath := filepath.Join(tmpDir, "deepseek_config.json")
	sess := NewDeepSeekSession(cfgPath)
	// Test slash commands /key, /baseurl, /model
	if handled, _ := sess.HandleSlashCommand("/key sk-deepseek-test-123456", nil); !handled {
		t.Fatal("/key should be handled")
	}
	if handled, _ := sess.HandleSlashCommand("/baseurl "+srv.URL, nil); !handled {
		t.Fatal("/baseurl should be handled")
	}
	if handled, _ := sess.HandleSlashCommand("/model deepseek-chat", nil); !handled {
		t.Fatal("/model should be handled")
	}
	// Reload from disk to verify persistence!
	reloaded := LoadDeepSeekConfig(cfgPath)
	if reloaded.APIKey != "sk-deepseek-test-123456" || reloaded.BaseURL != srv.URL {
		t.Fatalf("config persistence failed: %+v", reloaded)
	}

	exec := &mockCADExecutor{tmpDir: tmpDir, indexPath: idxPath}
	reply, events, err := sess.RunDeepSeekCADAgent(context.Background(), "读取当前图纸并在制冷机房布置1400kW离心冷机、水泵及主干风水管", exec, nil)
	if err != nil {
		t.Fatalf("RunDeepSeekCADAgent failed: %v", err)
	}
	if !sawCADContext {
		t.Fatal("DeepSeek API never received live CAD drawing context JSON from HVAISCAN")
	}
	if !sawCADResult {
		t.Fatal("DeepSeek API never received CAD drawing execution feedback JSON from HVAIRUN")
	}
	if !strings.Contains(reply, "ChillerPlant_B1.dwg") {
		t.Fatalf("unexpected final reply: %q", reply)
	}
	if len(events) < 6 {
		t.Fatalf("expected >=6 terminal trace events, got %d", len(events))
	}
	if !strings.Contains(exec.lastLispSrc, "(hvac:ai-duct ") || !strings.Contains(exec.lastLispSrc, "(hvac:ai-pipe ") {
		t.Fatalf("generated AutoLISP script missing expected hvac:ai-* drawing calls:\n%s", exec.lastLispSrc)
	}
	// Verify reply file written for HVAIECHO
	echoBytes, err := os.ReadFile(filepath.Join(tmpDir, "geeklab_ai_reply.txt"))
	if err != nil || !strings.Contains(string(echoBytes), "1400kW") {
		t.Fatalf("missing HVAIECHO reply file: err=%v, content=%q", err, string(echoBytes))
	}
}

func TestDSDRAWTakeoverAndPanelBridge(t *testing.T) {
	tmpDir := t.TempDir()
	// 1. Test DSDRAW request polling
	reqPath := filepath.Join(tmpDir, "geeklab_ai_req.json")
	_ = os.WriteFile(reqPath, []byte(`{"prompt":"画两台500T冷却塔并连平衡管","drawing":"Roof.dwg"}`), 0o644)
	req := PollCADTakeoverRequest(tmpDir)
	if req == nil || req.Drawing != "Roof.dwg" || !strings.Contains(req.Prompt, "冷却塔") {
		t.Fatalf("PollCADTakeoverRequest failed: %+v", req)
	}
	// Must be consumed atomically so it never fires twice!
	if PollCADTakeoverRequest(tmpDir) != nil {
		t.Fatal("PollCADTakeoverRequest did not consume request file")
	}

	// 2. Test Live Panel <-> Studio Bridge (theme sync + direct DXF insert)
	statePath := filepath.Join(tmpDir, "ui_state.json")
	br, err := StartPanelBridge(statePath, SharedUIState{Theme: ThemeDark, CADConnected: true, DeepSeekReady: true})
	if err != nil {
		t.Fatalf("StartPanelBridge failed: %v", err)
	}
	defer br.Close()

	var themeChangedTo string
	var insertedBytes int
	br.OnThemeChange = func(th string) { themeChangedTo = th }
	br.OnInsertDXF = func(dxfBytes []byte, x, y, sc float64) (string, error) {
		insertedBytes = len(dxfBytes)
		return "已插入 1799 个图元", nil
	}

	baseURL := fmt.Sprintf("http://127.0.0.1:%d", br.Port)
	resp, err := http.Post(baseURL+"/api/theme", "application/json", strings.NewReader(`{"theme":"light"}`))
	if err != nil || resp.StatusCode != 200 {
		t.Fatalf("POST /api/theme failed: %v", err)
	}
	resp.Body.Close()
	if themeChangedTo != "light" {
		t.Fatalf("expected OnThemeChange(light), got %q", themeChangedTo)
	}
	if LoadSharedUIState(statePath).Theme != "light" {
		t.Fatal("shared ui_state.json was not updated to light")
	}

	fakeDXF := "0\nSECTION\n2\nHEADER\n9\n$ACADVER\n1\nAC1009\n0\nENDSEC\n0\nEOF\n"
	resp2, err := http.Post(baseURL+"/api/cad-insert-dxf", "application/dxf", bytes.NewBufferString(fakeDXF))
	if err != nil || resp2.StatusCode != 200 {
		t.Fatalf("POST /api/cad-insert-dxf failed: %v", err)
	}
	resp2.Body.Close()
	if insertedBytes != len(fakeDXF) {
		t.Fatalf("expected %d DXF bytes forwarded, got %d", len(fakeDXF), insertedBytes)
	}
}
