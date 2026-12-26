package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// MCPServer implements the official Model Context Protocol (JSON-RPC 2.0 over stdio)
// so real Claude Code CLI (`claude --mcp-config ...` or `claude mcp add geeklab-cad`)
// can directly operate AutoCAD/ZWCAD/GstarCAD AND consult the DeepSeek HVAC Expert KB!
//
// Usage:
//   GeekLab_HVAC_Hub_x64.exe --mcp-server
type MCPServer struct {
	app *HubApp
}

type jsonRPCRequest struct {
	JSONRPC string          `json:"jsonrpc"`
	ID      json.RawMessage `json:"id,omitempty"`
	Method  string          `json:"method"`
	Params  json.RawMessage `json:"params,omitempty"`
}

type jsonRPCResponse struct {
	JSONRPC string          `json:"jsonrpc"`
	ID      json.RawMessage `json:"id,omitempty"`
	Result  interface{}     `json:"result,omitempty"`
	Error   *jsonRPCError   `json:"error,omitempty"`
}

type jsonRPCError struct {
	Code    int    `json:"code"`
	Message string `json:"message"`
}

type MCPToolDef struct {
	Name        string                 `json:"name"`
	Description string                 `json:"description"`
	InputSchema map[string]interface{} `json:"inputSchema"`
}

func NewMCPServer(app *HubApp) *MCPServer {
	return &MCPServer{app: app}
}

// ToolDefinitions returns all 14 standardized MCP tools exposed to Claude Code.
func (s *MCPServer) ToolDefinitions() []MCPToolDef {
	return []MCPToolDef{
		{
			Name:        "ask_deepseek_expert",
			Description: "【核心专家库】向 DeepSeek API（R1/V3 国家注册暖通工程师专家库）提问中国暖通规范（GB 50736 / GB 55015 / GB 50243 / GB 51251 / GB 50981）、冷热负荷指标、冷机/水泵/冷却塔/风管水力选型、防排烟校核、设备参数及疑难方案论证。在执行复杂暖通 CAD 落图或计算前，Claude Code 应优先向本专家库核实定量工程参数。",
			InputSchema: map[string]interface{}{
				"type": "object",
				"properties": map[string]interface{}{
					"topic":           map[string]string{"type": "string", "description": "咨询专题，如 制冷机房选型 / 防排烟校核 / 风管水力计算 / GB55015强条"},
					"question":        map[string]string{"type": "string", "description": "需要 DeepSeek 暖通专家解答的具体技术问题（含面积、冷量、建筑类型、气候区等已知条件）"},
					"drawing_context": map[string]string{"type": "string", "description": "可选：刚刚通过 cad_scan_drawing 读取到的当前 CAD 图纸摘要"},
					"model":           map[string]string{"type": "string", "description": "可选：deepseek-reasoner (R1深度计算) 或 deepseek-chat (V3快速问答)"},
				},
				"required": []string{"question"},
			},
		},
		{
			Name:        "query_hvac_gb_codes",
			Description: "离线快速检索本地内置的中国暖通空调国家标准强条速查库（GB 50736 / GB 55015 / GB 50243 / GB 51251 / GB 50981 / GB/T 50114）。",
			InputSchema: map[string]interface{}{
				"type": "object",
				"properties": map[string]interface{}{
					"query": map[string]string{"type": "string", "description": "规范号或关键词，如 防排烟 / 冷机COP / 镀锌风管板厚 / 抗震间距"},
				},
				"required": []string{"query"},
			},
		},
		{
			Name:        "cad_list_installations",
			Description: "扫描本机所有已安装及正在运行的 CAD（AutoCAD 2004-2027+、AutoCAD LT、中望 CAD、浩辰 CAD、BricsCAD）并返回路径、版本与实时窗口句柄 HWND。",
			InputSchema: map[string]interface{}{"type": "object", "properties": map[string]interface{}{}},
		},
		{
			Name:        "cad_scan_drawing",
			Description: "强制接管当前运行中的 CAD（自动热加载 GeekLab AutoLISP 引擎）并执行 HVAISCAN 静默扫描当前图纸的图层、实体计数、文字坐标与句柄、图块统计及闭合房间面积。",
			InputSchema: map[string]interface{}{
				"type": "object",
				"properties": map[string]interface{}{
					"target_hwnd": map[string]string{"type": "number", "description": "可选：目标 CAD 窗口句柄，0 表示自动接管当前激活 CAD"},
				},
			},
		},
		{
			Name:        "cad_draw_elements",
			Description: "强制接管当前 CAD 并在单步 UNDO 事务中精准绘制双线风管(duct)、供回水管(pipe)、房间(room)、方形散流器(diffuser)、百叶风口(grille)、阵列布置(grid)、直线/矩形/圆/文字与厂家图块(block)，单位 mm，单次 Ctrl+Z 可撤销。",
			InputSchema: map[string]interface{}{
				"type": "object",
				"properties": map[string]interface{}{
					"title":       map[string]string{"type": "string", "description": "本次绘图任务名称（自动存入本地记忆库）"},
					"target_hwnd": map[string]string{"type": "number", "description": "可选 CAD 窗口句柄"},
					"steps": map[string]interface{}{
						"type": "array",
						"items": map[string]interface{}{
							"type": "object",
							"properties": map[string]interface{}{
								"type":  map[string]string{"type": "string", "description": "duct|pipe|room|diffuser|grille|grid|line|rect|circle|label|block"},
								"x":     map[string]string{"type": "number"},
								"y":     map[string]string{"type": "number"},
								"x2":    map[string]string{"type": "number"},
								"y2":    map[string]string{"type": "number"},
								"w":     map[string]string{"type": "number"},
								"h":     map[string]string{"type": "number"},
								"r":     map[string]string{"type": "number"},
								"rows":  map[string]string{"type": "integer"},
								"cols":  map[string]string{"type": "integer"},
								"sx":    map[string]string{"type": "number"},
								"sy":    map[string]string{"type": "number"},
								"text":  map[string]string{"type": "string"},
								"layer": map[string]string{"type": "string"},
								"name":  map[string]string{"type": "string"},
								"scale": map[string]string{"type": "number"},
								"rot":   map[string]string{"type": "number"},
							},
							"required": []string{"type"},
						},
					},
				},
				"required": []string{"steps"},
			},
		},
		{
			Name:        "cad_insert_manufacturer_block",
			Description: "从 GeekLab 712 份零错 AutoCAD R2000 暖通图库（含 181 份开利 30RB 冷机/RTU、东芝开利、大金 Daikin、Titus VAV 末端原厂实测图纸与 DIN EN ISO 10628 符号）中按关键词检索并强制插入当前 CAD。",
			InputSchema: map[string]interface{}{
				"type": "object",
				"properties": map[string]interface{}{
					"keyword":     map[string]string{"type": "string", "description": "厂家或设备名，如 30RB-120T / 开利冷机 / 大金VRV / Titus VAV / 方形冷却塔 / 卧式端吸离心水泵"},
					"x":           map[string]string{"type": "number"},
					"y":           map[string]string{"type": "number"},
					"scale":       map[string]string{"type": "number"},
					"rot":         map[string]string{"type": "number"},
					"target_hwnd": map[string]string{"type": "number"},
				},
				"required": []string{"keyword"},
			},
		},
		{
			Name:        "cad_run_command",
			Description: "直接调用 GeekLab 暖通社内置 227 项成熟 CAD 专业命令（如 DTDB 新旧底图对比、DTCL 底图灰显、DTQL 底图清理、FJSB 房间面积负荷、BHCP 编号重排、STJC 智能审图、PLDY 批量PDF、HXSTUDIO 焓湿图工作站）。",
			InputSchema: map[string]interface{}{
				"type": "object",
				"properties": map[string]interface{}{
					"command":     map[string]string{"type": "string", "description": "命令缩写如 DTDB / FJSB / STJC / PLDY / FD / SG"},
					"target_hwnd": map[string]string{"type": "number"},
				},
				"required": []string{"command"},
			},
		},
		{
			Name:        "cad_create_lisp_plugin",
			Description: "编写并注册一个新的纯标准 AutoLISP CAD 插件（严禁 vl-*/vlax-*/ActiveX，全版本兼容），自动通过静态括号与安全校验后挂入右侧「自定义 AI 插件」图标工具箱并热加载进 CAD。",
			InputSchema: map[string]interface{}{
				"type": "object",
				"properties": map[string]interface{}{
					"name":         map[string]string{"type": "string", "description": "中文插件名称"},
					"command_code": map[string]string{"type": "string", "description": "全大写命令名，如 GL_AIRSUM"},
					"description":  map[string]string{"type": "string", "description": "一句话说明用途"},
					"icon":         map[string]string{"type": "string", "description": "Lucide 图标名，如 Sparkles / Wind / Layers / Calculator / ShieldCheck"},
					"color":        map[string]string{"type": "string", "description": "blue|green|orange|purple|teal|pink"},
					"lisp_code":    map[string]string{"type": "string", "description": "完整纯标准 AutoLISP 代码，包含 (defun c:<COMMAND_CODE> ...)"},
					"target_hwnd":  map[string]string{"type": "number"},
				},
				"required": []string{"name", "command_code", "lisp_code"},
			},
		},
		{
			Name:        "hvac_engineering_calc",
			Description: "执行确定性国标暖通计算：room_load(房间冷负荷与水量)、plant_summary(冷机冷冻/冷却水流量与经济管径)、duct_size(镀锌矩形风管截面与风速校核)。",
			InputSchema: map[string]interface{}{
				"type": "object",
				"properties": map[string]interface{}{
					"calc_type": map[string]string{"type": "string", "description": "room_load | plant_summary | duct_size"},
					"area_m2":   map[string]string{"type": "number"},
					"room_type": map[string]string{"type": "string"},
					"cool_kw":   map[string]string{"type": "number"},
					"dt_c":      map[string]string{"type": "number"},
					"airflow":   map[string]string{"type": "number"},
					"vmax":      map[string]string{"type": "number"},
				},
				"required": []string{"calc_type"},
			},
		},
		{
			Name:        "hvac_export_excel",
			Description: "生成真实可用的 OpenXML Excel (.xlsx) 工程计算工作簿，自动在合计行写入实时 =SUM() 动态公式并返回下载链接。",
			InputSchema: map[string]interface{}{
				"type": "object",
				"properties": map[string]interface{}{
					"title":    map[string]string{"type": "string"},
					"subtitle": map[string]string{"type": "string"},
					"notes":    map[string]string{"type": "string"},
					"columns":  map[string]interface{}{"type": "array", "items": map[string]interface{}{"type": "object"}},
					"rows":     map[string]interface{}{"type": "array", "items": map[string]interface{}{"type": "object"}},
				},
				"required": []string{"title", "columns", "rows"},
			},
		},
		{
			Name:        "hvac_generate_diagram",
			Description: "生成高精度 Apple 风格暖通工程矢量原理图（SVG）：chiller_plant(制冷机房一次泵变流量) / ahu_system(组合式空调机组) / floor_plan(典型平面风系统)。",
			InputSchema: map[string]interface{}{
				"type": "object",
				"properties": map[string]interface{}{
					"kind":          map[string]string{"type": "string", "description": "chiller_plant | ahu_system | floor_plan"},
					"title":         map[string]string{"type": "string"},
					"chiller_count": map[string]string{"type": "integer"},
					"total_kw":      map[string]string{"type": "number"},
					"airflow_m3h":   map[string]string{"type": "number"},
				},
				"required": []string{"kind", "title"},
			},
		},
		{
			Name:        "hvac_generate_proposal",
			Description: "生成完整、可打印的暖通空调设计方案书（同时输出 Markdown + Apple HIG 打印版 HTML）。",
			InputSchema: map[string]interface{}{
				"type": "object",
				"properties": map[string]interface{}{
					"title":   map[string]string{"type": "string"},
					"project": map[string]string{"type": "string"},
					"content": map[string]string{"type": "string"},
				},
				"required": []string{"title", "content"},
			},
		},
		{
			Name:        "memory_search",
			Description: "按关键词在本地持久化记忆库（MEMORY.md）与 DeepSeek 专家库问答记录中检索历史图纸、计算参数、自定义插件与设计经验。",
			InputSchema: map[string]interface{}{
				"type": "object",
				"properties": map[string]interface{}{
					"query": map[string]string{"type": "string"},
					"kind":  map[string]string{"type": "string", "description": "可选：drawing|calc|plugin|proposal|diagram|expert"},
				},
			},
		},
		{
			Name:        "memory_save",
			Description: "将本项目关键设计参数、CAD 落图摘要或工程经验持久化保存到本地 MEMORY.md（自动脱敏防密钥泄露）。",
			InputSchema: map[string]interface{}{
				"type": "object",
				"properties": map[string]interface{}{
					"kind":    map[string]string{"type": "string"},
					"title":   map[string]string{"type": "string"},
					"summary": map[string]string{"type": "string"},
					"content": map[string]string{"type": "string"},
				},
				"required": []string{"title", "summary"},
			},
		},
	}
}

// ExecuteTool executes one standardized GeekLab MCP tool and updates the optional AgentTurnResponse.
func (s *MCPServer) ExecuteTool(name string, args map[string]interface{}, defaultHWND uint64, turn *AgentTurnResponse) (string, ToolCallRecord) {
	if args == nil {
		args = map[string]interface{}{}
	}
	hwnd := defaultHWND
	if v := floatParam(args, "target_hwnd", 0); v > 0 {
		hwnd = uint64(v)
	}
	if turn == nil {
		turn = &AgentTurnResponse{}
	}

	switch name {
	case "ask_deepseek_expert":
		topic, _ := args["topic"].(string)
		q, _ := args["question"].(string)
		dctx, _ := args["drawing_context"].(string)
		model, _ := args["model"].(string)
		consult := s.app.expert.Ask(topic, q, dctx, model)
		turn.ExpertConsults = append(turn.ExpertConsults, consult)
		out, _ := json.Marshal(consult)
		srcLbl := "DeepSeek 专家 API"
		if consult.Source != "deepseek_api" {
			srcLbl = "本地国标专家库"
		}
		return string(out), ToolCallRecord{
			Tool:    name,
			Kind:    "deepseek_expert",
			Summary: fmt.Sprintf("咨询%s (%s · %s)", srcLbl, consult.Topic, consult.Model),
			OK:      true,
			Detail:  truncateRunes(consult.Answer, 140),
		}

	case "query_hvac_gb_codes":
		q, _ := args["query"].(string)
		hits := SearchGBCodes(q, 5)
		out, _ := json.Marshal(map[string]interface{}{"count": len(hits), "codes": hits})
		return string(out), ToolCallRecord{
			Tool:    name,
			Kind:    "deepseek_expert",
			Summary: fmt.Sprintf("检索中国暖通国标库 (%d 条命中)", len(hits)),
			OK:      true,
		}

	case "cad_list_installations":
		cads := s.app.cad.ScanInstalledCADs()
		out, _ := json.Marshal(map[string]interface{}{"count": len(cads), "cads": cads})
		return string(out), ToolCallRecord{
			Tool:    name,
			Kind:    "mcp_cad",
			Summary: fmt.Sprintf("扫描本机 CAD (%d 个)", len(cads)),
			OK:      true,
		}

	case "cad_scan_drawing", "inspect_cad_drawing":
		scan := s.app.cad.ScanDrawing(hwnd)
		if scan.Source == "live_cad" {
			turn.CADConnected = true
		}
		out, _ := json.Marshal(scan)
		return string(out), ToolCallRecord{
			Tool:    "cad_scan_drawing",
			Kind:    "mcp_cad",
			Summary: fmt.Sprintf("强制接管扫描图纸 (%s · %d 图元)", scan.DwgName, scan.TotalEnts),
			OK:      scan.OK,
		}

	case "cad_draw_elements", "force_takeover_cad_draw":
		rawSteps, _ := json.Marshal(args["steps"])
		var steps []ToolStep
		_ = json.Unmarshal(rawSteps, &steps)
		lisp := CompileStepsToLisp(steps)
		execRes := s.app.cad.ForceTakeoverScript(hwnd, lisp)
		if execRes.OK {
			turn.CADEntitiesAdded += execRes.Created
			if execRes.TargetCAD != "" {
				turn.CADConnected = true
			}
		}
		if title, _ := args["title"].(string); title != "" {
			m := s.app.memory.SaveMemory(HermesMemoryItem{
				Kind:    "drawing",
				Title:   title,
				Tags:    []string{"ClaudeCode", "CAD落图"},
				Summary: fmt.Sprintf("Claude Code 执行 %d 步 CAD 落图 (%s)", len(steps), execRes.Message),
				Content: lisp,
			})
			turn.SavedMemoryID = m.ID
		}
		out, _ := json.Marshal(execRes)
		return string(out), ToolCallRecord{
			Tool:    "cad_draw_elements",
			Kind:    "mcp_cad",
			Summary: fmt.Sprintf("强制接管 CAD 落图 (%d 步)", len(steps)),
			OK:      execRes.OK,
			Detail:  execRes.Message,
		}

	case "cad_insert_manufacturer_block", "insert_manufacturer_block":
		kw, _ := args["keyword"].(string)
		x := floatParam(args, "x", 0)
		y := floatParam(args, "y", 0)
		sc := floatParam(args, "scale", 1.0)
		rot := floatParam(args, "rot", 0)
		match := s.app.agent.findBestBlock(kw)
		if match == nil {
			return `{"ok":false,"error":"未在712份图库中匹配到该关键词"}`, ToolCallRecord{Tool: "cad_insert_manufacturer_block", Kind: "mcp_cad", Summary: "未找到图块: " + kw, OK: false}
		}
		lisp := fmt.Sprintf("(hvac:ai-block %q %.2f %.2f %.3f %.2f)\n", lispEsc(match.RelPath), x, y, sc, rot)
		execRes := s.app.cad.ForceTakeoverScript(hwnd, lisp)
		out, _ := json.Marshal(map[string]interface{}{"ok": execRes.OK, "block": match.Name, "brand": match.Brand, "rel_path": match.RelPath, "message": execRes.Message})
		return string(out), ToolCallRecord{
			Tool:    "cad_insert_manufacturer_block",
			Kind:    "mcp_cad",
			Summary: fmt.Sprintf("插入原厂图块: %s (%s)", match.Name, match.Brand),
			OK:      execRes.OK,
		}

	case "cad_run_command", "run_hvac_command":
		cmd, _ := args["command"].(string)
		code := strings.ToUpper(strings.TrimSpace(cmd))
		execRes := s.app.cad.DispatchCommand(hwnd, code)
		out, _ := json.Marshal(execRes)
		return string(out), ToolCallRecord{
			Tool:    "cad_run_command",
			Kind:    "mcp_cad",
			Summary: "执行 227 内置命令: " + code,
			OK:      execRes.OK,
			Detail:  execRes.Message,
		}

	case "cad_create_lisp_plugin", "create_custom_lisp_plugin":
		tname, _ := args["name"].(string)
		ccode, _ := args["command_code"].(string)
		desc, _ := args["description"].(string)
		icon, _ := args["icon"].(string)
		color, _ := args["color"].(string)
		code, _ := args["lisp_code"].(string)
		tool, err := s.app.plugins.CreateLispPlugin(tname, ccode, desc, icon, color, code, "claude_code")
		if err != nil {
			return fmt.Sprintf(`{"ok":false,"error":%q}`, err.Error()), ToolCallRecord{Tool: "cad_create_lisp_plugin", Kind: "mcp_cad", Summary: "插件校验未通过: " + err.Error(), OK: false}
		}
		turn.CreatedPlugins = append(turn.CreatedPlugins, tool)
		turn.Artifacts = append(turn.Artifacts, GeneratedArtifact{Kind: "plugin", Name: tool.Name + " (" + tool.CommandCode + ")", Path: tool.LispFile})
		loadLisp := fmt.Sprintf("(load %q)\n", filepath.ToSlash(tool.LispFile))
		_ = s.app.cad.ForceTakeoverScript(hwnd, loadLisp)
		m := s.app.memory.SaveMemory(HermesMemoryItem{
			Kind:    "plugin",
			Title:   fmt.Sprintf("Claude Code 自创插件: %s (%s)", tool.Name, tool.CommandCode),
			Tags:    []string{"ClaudeCode", "自创插件", tool.CommandCode},
			Summary: tool.Description,
			Content: tool.LispCode,
		})
		turn.SavedMemoryID = m.ID
		out, _ := json.Marshal(map[string]interface{}{"ok": true, "tool": tool})
		return string(out), ToolCallRecord{
			Tool:    "cad_create_lisp_plugin",
			Kind:    "mcp_cad",
			Summary: fmt.Sprintf("生成并注册自定义插件 %s (%s)", tool.Name, tool.CommandCode),
			OK:      true,
		}

	case "hvac_engineering_calc":
		resMap := RunHVACEngCalc(args)
		out, _ := json.Marshal(resMap)
		return string(out), ToolCallRecord{
			Tool:    name,
			Kind:    "mcp_cad",
			Summary: fmt.Sprintf("暖通工程核算 (%v)", args["calc_type"]),
			OK:      true,
		}

	case "hvac_export_excel", "generate_excel_workbook":
		raw, _ := json.Marshal(args)
		var sheet CalcSheet
		_ = json.Unmarshal(raw, &sheet)
		if sheet.Title == "" {
			sheet.Title = "暖通工程计算表"
		}
		if len(sheet.Columns) == 0 {
			sheet = DefaultCalcSheets()[0]
		}
		p, err := SaveCalcWorkbook(s.app.memory.OutputsDir(), sheet)
		if err != nil {
			return fmt.Sprintf(`{"ok":false,"error":%q}`, err.Error()), ToolCallRecord{Tool: "hvac_export_excel", Kind: "mcp_cad", Summary: "Excel 生成失败", OK: false}
		}
		fname := filepath.Base(p)
		turn.Artifacts = append(turn.Artifacts, GeneratedArtifact{Kind: "xlsx", Name: fname, Path: p, URL: "/api/outputs/" + fname})
		s.app.memory.SaveMemory(HermesMemoryItem{
			Kind:      "calc",
			Title:     "Excel 计算表: " + sheet.Title,
			Tags:      []string{"Excel", "ClaudeCode"},
			Summary:   fmt.Sprintf("含 %d 列 %d 行数据及实时 =SUM() 合计公式", len(sheet.Columns), len(sheet.Rows)),
			Content:   sheet.Notes,
			Artifacts: []string{p},
		})
		out, _ := json.Marshal(map[string]interface{}{"ok": true, "file": fname, "path": p, "download_url": "/api/outputs/" + fname})
		return string(out), ToolCallRecord{Tool: "hvac_export_excel", Kind: "mcp_cad", Summary: "导出带公式 Excel: " + fname, OK: true}

	case "hvac_generate_diagram", "generate_hvac_diagram":
		kind, _ := args["kind"].(string)
		title, _ := args["title"].(string)
		if title == "" {
			title = "暖通空调工程矢量原理图"
		}
		if kind == "" {
			kind = "chiller_plant"
		}
		svg := GenerateEngineeringSVG(kind, title, args)
		slug := strings.Map(func(r rune) rune {
			if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '_' || r == '-' {
				return r
			}
			return '_'
		}, kind)
		fname := fmt.Sprintf("diagram_%s_%d.svg", slug, time.Now().Unix())
		p := filepath.Join(s.app.memory.OutputsDir(), fname)
		if err := os.WriteFile(p, []byte(svg), 0o644); err != nil {
			return fmt.Sprintf(`{"ok":false,"error":%q}`, err.Error()), ToolCallRecord{Tool: "hvac_generate_diagram", Kind: "mcp_cad", Summary: "原理图保存失败", OK: false}
		}
		turn.InlineSVG = svg
		turn.Artifacts = append(turn.Artifacts, GeneratedArtifact{Kind: "svg", Name: fname, Path: p, URL: "/api/outputs/" + fname})
		out, _ := json.Marshal(map[string]interface{}{"ok": true, "file": fname, "download_url": "/api/outputs/" + fname})
		return string(out), ToolCallRecord{Tool: "hvac_generate_diagram", Kind: "mcp_cad", Summary: "生成工程矢量原理图: " + title, OK: true}

	case "hvac_generate_proposal", "generate_hvac_proposal":
		title, _ := args["title"].(string)
		proj, _ := args["project"].(string)
		content, _ := args["content"].(string)
		mdP, htmlP, err := SaveHVACProposal(s.app.memory.OutputsDir(), title, proj, content)
		if err != nil {
			return fmt.Sprintf(`{"ok":false,"error":%q}`, err.Error()), ToolCallRecord{Tool: "hvac_generate_proposal", Kind: "mcp_cad", Summary: "方案书生成失败", OK: false}
		}
		fname := filepath.Base(htmlP)
		turn.Artifacts = append(turn.Artifacts,
			GeneratedArtifact{Kind: "proposal", Name: fname, Path: htmlP, URL: "/api/outputs/" + fname},
			GeneratedArtifact{Kind: "proposal", Name: filepath.Base(mdP), Path: mdP, URL: "/api/outputs/" + filepath.Base(mdP)},
		)
		out, _ := json.Marshal(map[string]interface{}{"ok": true, "html": fname, "download_url": "/api/outputs/" + fname})
		return string(out), ToolCallRecord{Tool: "hvac_generate_proposal", Kind: "mcp_cad", Summary: "生成暖通设计方案书: " + title, OK: true}

	case "memory_search", "hermes_memory_search":
		q, _ := args["query"].(string)
		kind, _ := args["kind"].(string)
		mems := s.app.memory.SearchMemory(q, kind, 10)
		exps := s.app.expert.ListConsultations(q, 5)
		out, _ := json.Marshal(map[string]interface{}{"memories": mems, "expert_consultations": exps})
		return string(out), ToolCallRecord{Tool: "memory_search", Kind: "memory", Summary: fmt.Sprintf("检索本地记忆与专家库 (%d+%d 条)", len(mems), len(exps)), OK: true}

	case "memory_save", "hermes_memory_save":
		kind, _ := args["kind"].(string)
		title, _ := args["title"].(string)
		summary, _ := args["summary"].(string)
		content, _ := args["content"].(string)
		m := s.app.memory.SaveMemory(HermesMemoryItem{Kind: kind, Title: title, Summary: summary, Content: content, Tags: []string{"ClaudeCode"}})
		turn.SavedMemoryID = m.ID
		out, _ := json.Marshal(map[string]interface{}{"ok": true, "id": m.ID})
		return string(out), ToolCallRecord{Tool: "memory_save", Kind: "memory", Summary: "归档本地记忆: " + title, OK: true}

	case "todo_write":
		rawTodos, _ := json.Marshal(args["todos"])
		var todos []ClaudeTodoItem
		_ = json.Unmarshal(rawTodos, &todos)
		if len(todos) > 0 {
			turn.Todos = todos
		}
		out, _ := json.Marshal(map[string]interface{}{"ok": true, "count": len(todos)})
		return string(out), ToolCallRecord{Tool: "TodoWrite", Kind: "claude_plan", Summary: fmt.Sprintf("Claude Code 任务规划 (%d 项)", len(todos)), OK: true}

	default:
		return fmt.Sprintf(`{"ok":false,"error":"unknown MCP tool: %s"}`, name), ToolCallRecord{Tool: name, OK: false, Summary: "未知工具: " + name}
	}
}

// ServeStdio runs the newline-delimited JSON-RPC 2.0 MCP server loop on r/w.
func (s *MCPServer) ServeStdio(r io.Reader, w io.Writer) error {
	scanner := bufio.NewScanner(r)
	scanner.Buffer(make([]byte, 0, 256*1024), 16*1024*1024)
	enc := json.NewEncoder(w)

	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if line == "" {
			continue
		}
		var req jsonRPCRequest
		if err := json.Unmarshal([]byte(line), &req); err != nil {
			_ = enc.Encode(jsonRPCResponse{
				JSONRPC: "2.0",
				Error:   &jsonRPCError{Code: -32700, Message: "Parse error: " + err.Error()},
			})
			continue
		}

		// Notifications have no id -> no response required
		if len(req.ID) == 0 || string(req.ID) == "null" {
			continue
		}

		resp := s.handleRPC(req)
		if err := enc.Encode(resp); err != nil {
			return err
		}
	}
	return scanner.Err()
}

func (s *MCPServer) handleRPC(req jsonRPCRequest) jsonRPCResponse {
	switch req.Method {
	case "initialize":
		protoVer := "2025-03-26"
		var initParams struct {
			ProtocolVersion string `json:"protocolVersion"`
		}
		if json.Unmarshal(req.Params, &initParams) == nil && initParams.ProtocolVersion != "" {
			protoVer = initParams.ProtocolVersion
		}
		return jsonRPCResponse{
			JSONRPC: "2.0",
			ID:      req.ID,
			Result: map[string]interface{}{
				"protocolVersion": protoVer,
				"capabilities": map[string]interface{}{
					"tools":     map[string]interface{}{},
					"resources": map[string]interface{}{},
				},
				"serverInfo": map[string]string{
					"name":    "geeklab-hvac-cad",
					"version": HubVersion,
				},
				"instructions": "GeekLab 暖通社 v8.0 CAD MCP 服务（作者：彭工）。请先用 cad_scan_drawing 读取当前 CAD 图纸，涉及中国暖通规范/计算/设备选型时调用 ask_deepseek_expert 咨询 DeepSeek 暖通专家库，再用 cad_draw_elements / cad_insert_manufacturer_block / cad_create_lisp_plugin 精准落图。",
			},
		}

	case "ping":
		return jsonRPCResponse{JSONRPC: "2.0", ID: req.ID, Result: map[string]interface{}{}}

	case "tools/list":
		return jsonRPCResponse{
			JSONRPC: "2.0",
			ID:      req.ID,
			Result:  map[string]interface{}{"tools": s.ToolDefinitions()},
		}

	case "tools/call":
		var p struct {
			Name      string                 `json:"name"`
			Arguments map[string]interface{} `json:"arguments"`
		}
		if err := json.Unmarshal(req.Params, &p); err != nil {
			return jsonRPCResponse{
				JSONRPC: "2.0",
				ID:      req.ID,
				Error:   &jsonRPCError{Code: -32602, Message: "Invalid params: " + err.Error()},
			}
		}
		textOut, rec := s.ExecuteTool(p.Name, p.Arguments, 0, nil)
		return jsonRPCResponse{
			JSONRPC: "2.0",
			ID:      req.ID,
			Result: map[string]interface{}{
				"content": []map[string]string{{"type": "text", "text": textOut}},
				"isError": !rec.OK,
			},
		}

	case "resources/list":
		return jsonRPCResponse{
			JSONRPC: "2.0",
			ID:      req.ID,
			Result: map[string]interface{}{
				"resources": []map[string]string{
					{"uri": "geeklab://memory", "name": "GeekLab 本地记忆库 (MEMORY.md)", "mimeType": "text/markdown"},
					{"uri": "geeklab://expert-kb", "name": "DeepSeek 暖通专家库问答沉淀 (EXPERT_KB.md)", "mimeType": "text/markdown"},
					{"uri": "geeklab://gb-codes", "name": "中国暖通空调国标强条速查库", "mimeType": "application/json"},
					{"uri": "geeklab://commands-227", "name": "GeekLab 暖通社 227 项内置 CAD 命令目录", "mimeType": "application/json"},
				},
			},
		}

	case "resources/read":
		var p struct {
			URI string `json:"uri"`
		}
		_ = json.Unmarshal(req.Params, &p)
		text, mime := s.readResource(p.URI)
		return jsonRPCResponse{
			JSONRPC: "2.0",
			ID:      req.ID,
			Result: map[string]interface{}{
				"contents": []map[string]string{{"uri": p.URI, "mimeType": mime, "text": text}},
			},
		}

	default:
		return jsonRPCResponse{
			JSONRPC: "2.0",
			ID:      req.ID,
			Error:   &jsonRPCError{Code: -32601, Message: "Method not found: " + req.Method},
		}
	}
}

func (s *MCPServer) readResource(uri string) (string, string) {
	switch uri {
	case "geeklab://memory":
		raw, err := os.ReadFile(filepath.Join(filepath.Dir(s.app.memory.OutputsDir()), "MEMORY.md"))
		if err != nil {
			return "# MEMORY.md (暂无记忆条目)", "text/markdown"
		}
		return string(raw), "text/markdown"
	case "geeklab://expert-kb":
		raw, err := os.ReadFile(filepath.Join(s.app.expert.dir, "EXPERT_KB.md"))
		if err != nil {
			return "# EXPERT_KB.md (暂无专家问答记录)", "text/markdown"
		}
		return string(raw), "text/markdown"
	case "geeklab://gb-codes":
		raw, _ := json.MarshalIndent(BuiltinGBHVACKnowledge, "", "  ")
		return string(raw), "application/json"
	case "geeklab://commands-227":
		raw, _ := json.MarshalIndent(HubCatalog, "", "  ")
		return string(raw), "application/json"
	default:
		return `{"error":"resource not found"}`, "application/json"
	}
}

// RunMCPServerStdio runs the Hub binary purely as a headless JSON-RPC 2.0 MCP server.
func RunMCPServerStdio() {
	app := NewHubApp("", "", nil)
	srv := NewMCPServer(app)
	if err := srv.ServeStdio(os.Stdin, os.Stdout); err != nil {
		fmt.Fprintf(os.Stderr, "[geeklab-mcp] stdio error: %v\n", err)
		os.Exit(1)
	}
}
