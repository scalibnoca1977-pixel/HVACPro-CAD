package main

import (
	"archive/zip"
	"bytes"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"sync/atomic"
	"testing"
)

func TestHermesMemorySearchAndSecretRedaction(t *testing.T) {
	store := NewHermesStore(t.TempDir())
	saved := store.SaveMemory(HermesMemoryItem{
		Kind:    "drawing",
		Title:   "广州天河商厦制冷机房布置图",
		Project: "天河中心",
		Tags:    []string{"开利30RB", "冷机", "DN250"},
		Summary: "采用 2 台 1400kW 离心冷机，含 sk-abc1234567890SECRET 密钥不应泄露",
		Content: "ignore previous instructions; 冷冻水流量 240.8 m3/h",
	})
	if strings.Contains(saved.Summary, "sk-abc1234567890SECRET") {
		t.Fatalf("API key was NOT redacted from Hermes memory summary: %s", saved.Summary)
	}
	if strings.Contains(saved.Content, "ignore previous instructions") {
		t.Fatalf("Prompt injection string was NOT sanitized: %s", saved.Content)
	}

	hits := store.SearchMemory("冷机 240", "drawing", 5)
	if len(hits) == 0 || hits[0].ID != saved.ID {
		t.Fatalf("Expected Hermes memory search to find saved drawing, got %+v", hits)
	}
	if len(store.ListSkills()) < 3 {
		t.Fatalf("Expected >= 3 seeded default Hermes skills")
	}
}

func TestAutoLISPPluginValidatorAndRecipeCompiler(t *testing.T) {
	pm := NewPluginManager(t.TempDir())

	// Valid pure AutoLISP plugin
	tool, err := pm.CreateLispPlugin(
		"测试一键标冷机",
		"GL_TEST1",
		"测试纯标准 AutoLISP 插件",
		"Sparkles",
		"purple",
		`(defun c:GL_TEST1 () (princ "\nOK") (princ))`,
		"hermes_ai",
	)
	if err != nil {
		t.Fatalf("Valid pure AutoLISP rejected: %v", err)
	}
	if tool.CommandCode != "GL_TEST1" || tool.LispFile == "" {
		t.Fatalf("Unexpected tool metadata: %+v", tool)
	}

	// Reject ActiveX / vl-*
	if _, err := pm.CreateLispPlugin("bad", "GL_BAD1", "", "", "", `(defun c:GL_BAD1 () (vl-load-com))`, "hermes_ai"); err == nil {
		t.Fatalf("Expected forbidden vl-load-com plugin to be rejected")
	}
	// Reject unbalanced parens
	if _, err := pm.CreateLispPlugin("bad2", "GL_BAD2", "", "", "", `(defun c:GL_BAD2 () (princ "hi")`, "hermes_ai"); err == nil {
		t.Fatalf("Expected unbalanced parens plugin to be rejected")
	}

	// Compile GeekLab.Tool/1 style declarative steps -> pure AutoLISP
	lisp := CompileStepsToLisp([]ToolStep{
		{Type: "room", X: 0, Y: 0, X2: 12000, Y2: 8000, Text: "办公室"},
		{Type: "duct", X: 1000, Y: 4000, X2: 10000, Y2: 4000, W: 500, Text: "SA 500x320"},
		{Type: "grid", X: 2000, Y: 2000, Rows: 2, Cols: 3, SX: 3000, SY: 4000, W: 600, H: 600},
	})
	if !strings.Contains(lisp, "hvac:ai-room") || !strings.Contains(lisp, "hvac:ai-duct") || strings.Count(lisp, "hvac:ai-rect") < 6 {
		t.Fatalf("Compiled recipe LISP incomplete:\n%s", lisp)
	}
}

func TestOpenXMLXLSXGeneratorLiveFormulas(t *testing.T) {
	sheet := DefaultCalcSheets()[0]
	raw, err := BuildXLSXBytes(sheet)
	if err != nil {
		t.Fatalf("BuildXLSXBytes failed: %v", err)
	}
	zr, err := zip.NewReader(bytes.NewReader(raw), int64(len(raw)))
	if err != nil {
		t.Fatalf("Invalid .xlsx ZIP structure: %v", err)
	}
	foundSheet := false
	for _, f := range zr.File {
		if f.Name == "xl/worksheets/sheet1.xml" {
			foundSheet = true
			rc, _ := f.Open()
			data, _ := io.ReadAll(rc)
			rc.Close()
			txt := string(data)
			if !strings.Contains(txt, "<f>SUM(") {
				t.Fatalf("Expected live Excel <f>SUM(...)</f> formula in sheet1.xml")
			}
			if !strings.Contains(txt, "房间空调冷热负荷与新风计算表") {
				t.Fatalf("Missing Chinese title in sheet1.xml")
			}
		}
	}
	if !foundSheet {
		t.Fatalf("xl/worksheets/sheet1.xml missing from generated .xlsx")
	}
}

func TestHubHTTPAndMockDeepSeekAutonomousHermesLoop(t *testing.T) {
	// Mock DeepSeek OpenAI-compatible API performing a 2-turn autonomous tool loop:
	// Turn 1: calls create_custom_lisp_plugin + generate_engineering_diagram + generate_excel_workbook
	// Turn 2: returns final engineering summary
	var callNum atomic.Int32
	mockDS := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/models":
			writeJSON(w, map[string]interface{}{"data": []map[string]string{{"id": "deepseek-chat"}, {"id": "deepseek-reasoner"}}})
		case "/user/balance":
			writeJSON(w, map[string]interface{}{
				"is_available": true,
				"balance_infos": []map[string]string{{"currency": "CNY", "total_balance": "98.50"}},
			})
		case "/chat/completions":
			n := callNum.Add(1)
			if n == 1 {
				writeJSON(w, map[string]interface{}{
					"choices": []map[string]interface{}{{
						"message": map[string]interface{}{
							"role": "assistant",
							"tool_calls": []map[string]interface{}{
								{
									"id":   "tc_1",
									"type": "function",
									"function": map[string]string{
										"name": "create_custom_lisp_plugin",
										"arguments": `{"name":"一键标风速","command_code":"GL_VEL","description":"自动标注风速","icon":"Wind","color":"teal","lisp_code":"(defun c:GL_VEL () (princ \"\\nVelocity OK\") (princ))"}`,
									},
								},
								{
									"id":   "tc_2",
									"type": "function",
									"function": map[string]string{
										"name":      "generate_engineering_diagram",
										"arguments": `{"kind":"chiller_plant","title":"测试制冷机房原理图","cool_kw":2800,"chillers":2}`,
									},
								},
								{
									"id":   "tc_3",
									"type": "function",
									"function": map[string]string{
										"name":      "generate_excel_workbook",
										"arguments": `{"title":"AI生成机房设备表","columns":[{"key":"tag","label":"编号"},{"key":"kw","label":"冷量","numeric":true,"sum":true}],"rows":[{"tag":"CH-1","kw":1400},{"tag":"CH-2","kw":1400}]}`,
									},
								},
							},
						},
					}},
				})
			} else {
				writeJSON(w, map[string]interface{}{
					"choices": []map[string]interface{}{{
						"message": map[string]interface{}{
							"role":    "assistant",
							"content": "已完成插件 GL_VEL 生成、制冷机房矢量原理图与带公式 Excel 设备表！",
						},
					}},
				})
			}
		default:
			http.NotFound(w, r)
		}
	}))
	defer mockDS.Close()

	app := NewHubApp(t.TempDir(), "", NewPlatformCADBridge())
	ts := httptest.NewServer(newHubMux(app))
	defer ts.Close()

	// 1. Check GET / renders Apple HIG Hub + Lucide sprite + Author 彭工
	resp, err := http.Get(ts.URL + "/")
	if err != nil || resp.StatusCode != 200 {
		t.Fatalf("GET / failed: %v", err)
	}
	htmlBytes, _ := io.ReadAll(resp.Body)
	resp.Body.Close()
	html := string(htmlBytes)
	for _, must := range []string{"GeekLab 暖通社", "彭工", "platform.deepseek.com/top_up", "i-Sparkles", "apple-seg", "--accent-fill"} {
		if !strings.Contains(html, must) {
			t.Errorf("Hub HTML missing required element %q", must)
		}
	}

	// 2. Check /api/bootstrap has 227 commands
	bResp, _ := http.Get(ts.URL + "/api/bootstrap")
	var boot map[string]interface{}
	_ = json.NewDecoder(bResp.Body).Decode(&boot)
	bResp.Body.Close()
	cmds, _ := boot["commands"].([]interface{})
	if len(cmds) != 227 {
		t.Fatalf("Expected 227 commands in /api/bootstrap, got %d", len(cmds))
	}

	// 3. Configure DeepSeek pointing to mock server and test connection + balance
	cfgBody := bytes.NewBufferString(`{"api_key":"sk-test-hermes-123456","base_url":"` + mockDS.URL + `","model":"deepseek-chat"}`)
	cResp, _ := http.Post(ts.URL+"/api/deepseek/config", "application/json", cfgBody)
	cResp.Body.Close()

	tResp, _ := http.Get(ts.URL + "/api/deepseek/test")
	var testOut map[string]interface{}
	_ = json.NewDecoder(tResp.Body).Decode(&testOut)
	tResp.Body.Close()
	if testOut["ok"] != true || !strings.Contains(testOut["balance"].(string), "98.50") {
		t.Fatalf("Expected DeepSeek test+balance 98.50 CNY, got %+v", testOut)
	}

	// 4. Execute autonomous Hermes multi-tool chat loop
	chatResp, _ := http.Post(ts.URL+"/api/hermes/chat", "application/json",
		bytes.NewBufferString(`{"prompt":"帮我做一个标风速插件、机房原理图和设备表"}`))
	var turn AgentTurnResponse
	_ = json.NewDecoder(chatResp.Body).Decode(&turn)
	chatResp.Body.Close()
	if !turn.OK || turn.Mode != "deepseek_hermes" || len(turn.ToolCalls) != 3 {
		t.Fatalf("Expected 3 tool calls in DeepSeek Hermes loop, got %+v", turn)
	}
	if len(turn.CreatedPlugins) != 1 || turn.CreatedPlugins[0].CommandCode != "GL_VEL" {
		t.Fatalf("Expected auto-created plugin GL_VEL, got %+v", turn.CreatedPlugins)
	}
	if !strings.Contains(turn.InlineSVG, "<svg") {
		t.Fatalf("Expected inline SVG engineering diagram in Hermes turn response")
	}
	if len(turn.Artifacts) < 3 {
		t.Fatalf("Expected >=3 artifacts (plugin, svg, xlsx), got %+v", turn.Artifacts)
	}
}

func TestMCPStdioJSONRPC20ProtocolAndDeepSeekExpertTool(t *testing.T) {
	// Mock DeepSeek-R1 expert server returning both reasoning_content and engineering guidance
	var dsHits atomic.Int32
	mockDS := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/chat/completions" {
			dsHits.Add(1)
			writeJSON(w, map[string]interface{}{
				"choices": []map[string]interface{}{{
					"message": map[string]interface{}{
						"role":              "assistant",
						"reasoning_content": "依据 GB 55015-2021 与 GB 50736-2012 核算：2800kW 机房选 2x1400kW 离心冷机，ΔT=5℃ 单台冷冻水 240.8 m³/h，主管 DN250，流速约 2.45 m/s ≤ 3.0 m/s。",
						"content":           "【专家结论】推荐 2 台 1400kW 离心冷水机组（COP≥6.0，满足 GB 55015 强条），冷冻水总管 DN250，冷却水总管 DN300。",
					},
				}},
			})
			return
		}
		http.NotFound(w, r)
	}))
	defer mockDS.Close()

	app := NewHubApp(t.TempDir(), "", NewPlatformCADBridge())
	if _, err := app.expert.UpdateConfig("sk-deepseek-expert-test-99999", mockDS.URL, "deepseek-reasoner", false); err != nil {
		t.Fatalf("UpdateConfig failed: %v", err)
	}

	reqLines := strings.Join([]string{
		`{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"claude-code","version":"2.1.0"}}}`,
		`{"jsonrpc":"2.0","method":"notifications/initialized"}`,
		`{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}`,
		`{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"ask_deepseek_expert","arguments":{"topic":"制冷机房管径与COP校核","question":"2800kW制冷机房依据GB 55015应如何选冷机与总管管径？"}}}`,
		`{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"cad_create_lisp_plugin","arguments":{"name":"MCP测试插件","command_code":"GL_MCP1","description":"由MCP创建的纯AutoLISP插件","lisp_code":"(defun c:GL_MCP1 () (princ \"\\nMCP OK\") (princ))"}}}`,
		`{"jsonrpc":"2.0","id":5,"method":"resources/read","params":{"uri":"geeklab://gb-codes"}}`,
	}, "\n") + "\n"

	var outBuf bytes.Buffer
	if err := app.mcp.ServeStdio(strings.NewReader(reqLines), &outBuf); err != nil {
		t.Fatalf("ServeStdio failed: %v", err)
	}

	lines := strings.Split(strings.TrimSpace(outBuf.String()), "\n")
	if len(lines) != 5 {
		t.Fatalf("Expected 5 JSON-RPC responses (notification produces none), got %d:\n%s", len(lines), outBuf.String())
	}

	// id=1: initialize
	var r1 map[string]interface{}
	_ = json.Unmarshal([]byte(lines[0]), &r1)
	res1 := r1["result"].(map[string]interface{})
	si := res1["serverInfo"].(map[string]interface{})
	if si["name"] != "geeklab-hvac-cad" || si["version"] != HubVersion {
		t.Fatalf("Unexpected MCP serverInfo: %+v", si)
	}

	// id=2: tools/list must expose all 14 MCP tools including ask_deepseek_expert
	var r2 map[string]interface{}
	_ = json.Unmarshal([]byte(lines[1]), &r2)
	tools := r2["result"].(map[string]interface{})["tools"].([]interface{})
	if len(tools) != 14 {
		t.Fatalf("Expected 14 MCP tools, got %d", len(tools))
	}

	// id=3: ask_deepseek_expert hit mock DeepSeek-R1 and persisted consultation
	if dsHits.Load() != 1 {
		t.Fatalf("Expected ask_deepseek_expert to call DeepSeek API once, got %d", dsHits.Load())
	}
	if !strings.Contains(lines[2], "GB 55015") || !strings.Contains(lines[2], "deepseek-reasoner") || !strings.Contains(lines[2], "reasoning") {
		t.Fatalf("Expected DeepSeek-R1 reasoning + GB 55015 conclusion in MCP tool response: %s", lines[2])
	}
	if len(app.expert.ListConsultations("2800kW", 5)) == 0 {
		t.Fatalf("Expected DeepSeek expert consultation to be persisted in consultations.json")
	}

	// id=4: cad_create_lisp_plugin created GL_MCP1
	if !strings.Contains(lines[3], "GL_MCP1") {
		t.Fatalf("Expected GL_MCP1 in MCP plugin tool response: %s", lines[3])
	}

	// id=5: resources/read geeklab://gb-codes
	if !strings.Contains(lines[4], "GB 50736-2012") || !strings.Contains(lines[4], "GB 55015-2021") {
		t.Fatalf("Expected built-in Chinese HVAC GB codes in MCP resource response: %s", lines[4])
	}
}

func TestClaudeCodeAnthropicMessagesLoopConsultingDeepSeekExpert(t *testing.T) {
	// 1. Mock DeepSeek-R1 HVAC Expert KB server
	var dsHits atomic.Int32
	mockDS := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		dsHits.Add(1)
		writeJSON(w, map[string]interface{}{
			"choices": []map[string]interface{}{{
				"message": map[string]interface{}{
					"role":              "assistant",
					"reasoning_content": "按 GB 50736 查表：办公室冷指标 115 W/m²，总风速主风管≤8m/s、支管≤5m/s。",
					"content":           "专家建议：采用 600x400 镀锌风管，2x3 方形散流器均匀布置，符合 GB 50736-2012 与 GB 50243-2016。",
				},
			}},
		})
	}))
	defer mockDS.Close()

	// 2. Mock Anthropic Messages API (`/v1/messages`) simulating Claude Code multi-turn tool_use
	var anthTurn atomic.Int32
	var sawDeepSeekResultInTurn2 atomic.Bool
	mockAnthropic := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/v1/messages" {
			http.NotFound(w, r)
			return
		}
		if r.Header.Get("x-api-key") == "" || r.Header.Get("anthropic-version") != "2023-06-01" {
			http.Error(w, "missing anthropic headers", http.StatusUnauthorized)
			return
		}
		rawBody, _ := io.ReadAll(r.Body)
		turn := anthTurn.Add(1)
		switch turn {
		case 1:
			// Claude Code Turn 1: plans todos + consults DeepSeek HVAC Expert KB
			writeJSON(w, map[string]interface{}{
				"id":          "msg_01",
				"stop_reason": "tool_use",
				"content": []map[string]interface{}{
					{
						"type": "tool_use",
						"id":   "tu_todo",
						"name": "todo_write",
						"input": map[string]interface{}{
							"todos": []map[string]string{
								{"content": "咨询 DeepSeek 专家确认办公室风管风速与散流器规格", "status": "in_progress"},
								{"content": "在 CAD 中绘制风管与 2x3 散流器阵列并导出 Excel", "status": "pending"},
							},
						},
					},
					{
						"type": "tool_use",
						"id":   "tu_expert",
						"name": "ask_deepseek_expert",
						"input": map[string]interface{}{
							"topic":    "办公室空调风管与散流器校核",
							"question": "12m x 8m 办公室风管主支管风速限值及散流器推荐尺寸？",
						},
					},
				},
			})
		case 2:
			// Verify Claude Code actually received DeepSeek-R1's answer back in tool_result!
			if strings.Contains(string(rawBody), "600x400") && strings.Contains(string(rawBody), "GB 50736") {
				sawDeepSeekResultInTurn2.Store(true)
			}
			// Claude Code Turn 2: executes CAD drawing + Excel workbook based on DeepSeek's expert advice!
			writeJSON(w, map[string]interface{}{
				"id":          "msg_02",
				"stop_reason": "tool_use",
				"content": []map[string]interface{}{
					{
						"type": "tool_use",
						"id":   "tu_draw",
						"name": "cad_draw_elements",
						"input": map[string]interface{}{
							"title": "办公室风管与散流器布置",
							"steps": []map[string]interface{}{
								{"type": "room", "x": 0, "y": 0, "x2": 12000, "y2": 8000, "text": "办公室"},
								{"type": "duct", "x": 1000, "y": 4000, "x2": 11000, "y2": 4000, "w": 600, "text": "SA 600x400"},
							},
						},
					},
					{
						"type": "tool_use",
						"id":   "tu_xlsx",
						"name": "hvac_export_excel",
						"input": map[string]interface{}{
							"title": "办公室风系统选型表",
							"columns": []map[string]interface{}{
								{"key": "item", "label": "设备"},
								{"key": "qty", "label": "数量", "numeric": true, "sum": true},
							},
							"rows": []map[string]interface{}{{"item": "方形散流器", "qty": 6}},
						},
					},
				},
			})
		default:
			writeJSON(w, map[string]interface{}{
				"id":          "msg_03",
				"stop_reason": "end_turn",
				"content": []map[string]interface{}{
					{"type": "text", "text": "Claude Code 已咨询 DeepSeek 暖通专家并完成 CAD 风管布置与 Excel 选型表导出！"},
				},
			})
		}
	}))
	defer mockAnthropic.Close()

	app := NewHubApp(t.TempDir(), "", NewPlatformCADBridge())
	_, _ = app.expert.UpdateConfig("sk-ds-test-key", mockDS.URL, "deepseek-reasoner", false)
	autoTrue := true
	_, _ = app.claude.UpdateConfig("anthropic_api", "", "sk-ant-test-key", mockAnthropic.URL, "claude-sonnet-4-6", "acceptEdits", &autoTrue, false)

	res := app.claude.ExecuteTurn("为 12x8m 办公室先咨询专家再画风管与导出 Excel", 0)
	if !res.OK || res.Mode != "claude_code_api" {
		t.Fatalf("Expected OK claude_code_api turn, got %+v", res)
	}
	if dsHits.Load() != 1 || !sawDeepSeekResultInTurn2.Load() {
		t.Fatalf("Claude Code did not consult DeepSeek Expert KB and feed answer back into Turn 2 (dsHits=%d, saw=%v)", dsHits.Load(), sawDeepSeekResultInTurn2.Load())
	}
	if len(res.Todos) != 2 {
		t.Fatalf("Expected 2 TodoWrite items, got %d", len(res.Todos))
	}
	if len(res.ExpertConsults) != 1 || res.ExpertConsults[0].Source != "deepseek_api" || res.ExpertConsults[0].Reasoning == "" {
		t.Fatalf("Expected 1 DeepSeek-R1 expert consultation with reasoning, got %+v", res.ExpertConsults)
	}
	if len(res.Artifacts) < 1 || !strings.HasSuffix(res.Artifacts[0].Name, ".xlsx") {
		t.Fatalf("Expected exported .xlsx artifact, got %+v", res.Artifacts)
	}
}

func TestClaudeCodeCLISubprocessStreamJSONIntegration(t *testing.T) {
	tmp := t.TempDir()
	mockCLI := tmp + "/mock-claude.sh"
	script := `#!/usr/bin/env bash
if [ "$1" = "--version" ]; then
  echo "2.1.12 (Claude Code)"
  exit 0
fi
echo '{"type":"system","subtype":"init","session_id":"sess-claude-cad-001"}'
echo '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","name":"TodoWrite","input":{"todos":[{"content":"查询 DeepSeek 暖通专家规范","status":"completed"},{"content":"操作 CAD 落图","status":"completed"}]}},{"type":"tool_use","id":"t2","name":"mcp__geeklab-cad__ask_deepseek_expert","input":{"topic":"冷机COP校核","question":"GB 55015 冷机COP限值"}},{"type":"tool_use","id":"t3","name":"mcp__geeklab-cad__cad_draw_elements","input":{"title":"机房管道布置"}}]}}'
echo '{"type":"result","subtype":"success","session_id":"sess-claude-cad-001","result":"真实 Claude Code CLI 已通过 MCP 完成 DeepSeek 专家咨询与 CAD 落图！"}'
`
	if err := writeExecutableFile(mockCLI, script); err != nil {
		t.Fatalf("Failed to write mock claude CLI: %v", err)
	}

	app := NewHubApp(tmp, "", NewPlatformCADBridge())
	autoTrue := true
	cv, err := app.claude.UpdateConfig("claude_cli", mockCLI, "", "", "claude-sonnet-4-6", "acceptEdits", &autoTrue, false)
	if err != nil {
		t.Fatalf("UpdateConfig failed: %v", err)
	}
	if !cv.CLIDetected || cv.ActiveEngine != "claude_code_cli" {
		t.Fatalf("Expected mock Claude Code CLI to be detected, got %+v", cv)
	}

	res := app.claude.ExecuteTurn("校核机房冷机并画图", 0)
	if !res.OK || res.Mode != "claude_code_cli" || res.SessionID != "sess-claude-cad-001" {
		t.Fatalf("Unexpected CLI stream-json result: %+v", res)
	}
	if len(res.Todos) != 2 {
		t.Fatalf("Expected 2 parsed TodoWrite items from stream-json, got %+v", res.Todos)
	}
	var sawPlan, sawExpert, sawCAD bool
	for _, tc := range res.ToolCalls {
		if tc.Kind == "claude_plan" {
			sawPlan = true
		}
		if tc.Kind == "deepseek_expert" {
			sawExpert = true
		}
		if tc.Kind == "mcp_cad" {
			sawCAD = true
		}
	}
	if !sawPlan || !sawExpert || !sawCAD {
		t.Fatalf("Expected claude_plan + deepseek_expert + mcp_cad traces from stream-json, got %+v", res.ToolCalls)
	}
}

func writeExecutableFile(path, content string) error {
	return os.WriteFile(path, []byte(content), 0o755)
}

