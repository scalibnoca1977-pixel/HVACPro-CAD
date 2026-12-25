package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"math"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

// HermesAgent is the GeekLab 暖通社 v7.0 autonomous HVAC AI Agent engine modeled on
// NousResearch/hermes-agent: multi-step ReAct tool-calling loop, persistent local memory,
// self-evolving skills, AutoLISP plugin forging, Excel .xlsx generation, visual SVG diagrams,
// and CAD Force-Takeover read/write execution via DeepSeek API.
type HermesAgent struct {
	mu      sync.Mutex
	cfgPath string
	cfg     DeepSeekConfig
	history []dsMsg
	memory  *HermesStore
	plugins *PluginManager
	cad     CADBridge
	blocks  func() []BlockCatalogItem
}

type dsMsg struct {
	Role       string       `json:"role"`
	Content    string       `json:"content,omitempty"`
	ToolCallID string       `json:"tool_call_id,omitempty"`
	ToolCalls  []dsToolCall `json:"tool_calls,omitempty"`
}

type dsToolCall struct {
	ID       string `json:"id"`
	Type     string `json:"type"`
	Function struct {
		Name      string `json:"name"`
		Arguments string `json:"arguments"`
	} `json:"function"`
}

func NewHermesAgent(cfgPath string, mem *HermesStore, pm *PluginManager, cad CADBridge, blocksFn func() []BlockCatalogItem) *HermesAgent {
	if cfgPath == "" {
		cfgPath = filepath.Join(defaultDataDir(), "deepseek_config.json")
	}
	a := &HermesAgent{
		cfgPath: cfgPath,
		cfg: DeepSeekConfig{
			BaseURL:        "https://api.deepseek.com",
			Model:          "deepseek-chat",
			MaxSteps:       10,
			AutoSaveMemory: true,
		},
		memory:  mem,
		plugins: pm,
		cad:     cad,
		blocks:  blocksFn,
	}
	a.loadConfig()
	return a
}

func (a *HermesAgent) loadConfig() {
	if raw, err := os.ReadFile(a.cfgPath); err == nil {
		var c DeepSeekConfig
		if json.Unmarshal(raw, &c) == nil {
			if c.BaseURL != "" {
				a.cfg.BaseURL = strings.TrimRight(c.BaseURL, "/")
			}
			if c.Model != "" {
				a.cfg.Model = c.Model
			}
			if c.APIKey != "" {
				a.cfg.APIKey = c.APIKey
			}
			if c.MaxSteps > 0 {
				a.cfg.MaxSteps = c.MaxSteps
			}
			a.cfg.AutoSaveMemory = c.AutoSaveMemory
			a.cfg.UpdatedAt = c.UpdatedAt
		}
	}
	if a.cfg.APIKey == "" {
		if envKey := strings.TrimSpace(os.Getenv("DEEPSEEK_API_KEY")); envKey != "" {
			a.cfg.APIKey = envKey
		}
	}
}

func (a *HermesAgent) saveConfigLocked() error {
	_ = os.MkdirAll(filepath.Dir(a.cfgPath), 0o755)
	a.cfg.UpdatedAt = time.Now().Format("2006-01-02 15:04:05")
	raw, err := json.MarshalIndent(a.cfg, "", "  ")
	if err != nil {
		return err
	}
	return os.WriteFile(a.cfgPath, raw, 0o600)
}

func (a *HermesAgent) ConfigView() DeepSeekConfigView {
	a.mu.Lock()
	defer a.mu.Unlock()
	masked := ""
	if k := a.cfg.APIKey; len(k) > 8 {
		masked = k[:5] + "••••••••" + k[len(k)-4:]
	} else if k != "" {
		masked = "••••••"
	}
	return DeepSeekConfigView{
		Configured:     a.cfg.APIKey != "",
		MaskedKey:      masked,
		BaseURL:        a.cfg.BaseURL,
		Model:          a.cfg.Model,
		MaxSteps:       a.cfg.MaxSteps,
		AutoSaveMemory: a.cfg.AutoSaveMemory,
		UpdatedAt:      a.cfg.UpdatedAt,
	}
}

func (a *HermesAgent) UpdateConfig(apiKey, baseURL, model string, clearKey bool) (DeepSeekConfigView, error) {
	a.mu.Lock()
	if clearKey {
		a.cfg.APIKey = ""
	} else if strings.TrimSpace(apiKey) != "" {
		a.cfg.APIKey = strings.TrimSpace(apiKey)
	}
	if strings.TrimSpace(baseURL) != "" {
		a.cfg.BaseURL = strings.TrimRight(strings.TrimSpace(baseURL), "/")
	}
	if strings.TrimSpace(model) != "" {
		a.cfg.Model = strings.TrimSpace(model)
	}
	if a.cfg.MaxSteps <= 0 {
		a.cfg.MaxSteps = 10
	}
	err := a.saveConfigLocked()
	a.mu.Unlock()
	return a.ConfigView(), err
}

func (a *HermesAgent) ClearHistory() {
	a.mu.Lock()
	a.history = nil
	a.mu.Unlock()
}

// TestConnection checks DeepSeek /models and /user/balance live and returns a human-friendly report.
func (a *HermesAgent) TestConnection() map[string]interface{} {
	a.mu.Lock()
	cfg := a.cfg
	a.mu.Unlock()

	if cfg.APIKey == "" {
		return map[string]interface{}{
			"ok":      false,
			"message": "尚未填写 DeepSeek API Key。请点击「一键前往官网获取 Key」并粘贴保存。",
		}
	}
	client := &http.Client{Timeout: 12 * time.Second}
	req, _ := http.NewRequest("GET", cfg.BaseURL+"/models", nil)
	req.Header.Set("Authorization", "Bearer "+cfg.APIKey)
	resp, err := client.Do(req)
	if err != nil {
		return map[string]interface{}{"ok": false, "message": "无法连接接口: " + err.Error()}
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(resp.Body)
	if resp.StatusCode != 200 {
		msg := fmt.Sprintf("HTTP %d", resp.StatusCode)
		switch resp.StatusCode {
		case 401:
			msg = "API Key 无效或已过期 (HTTP 401)，请核对后重新粘贴。"
		case 402:
			msg = "DeepSeek 账户余额不足 (HTTP 402)，请点击「一键前往官网充值」。"
		case 429:
			msg = "请求频率受限 (HTTP 429)，请稍后再试。"
		}
		return map[string]interface{}{"ok": false, "message": msg}
	}

	var modResp struct {
		Data []struct {
			ID string `json:"id"`
		} `json:"data"`
	}
	_ = json.Unmarshal(body, &modResp)
	models := make([]string, 0, len(modResp.Data))
	for _, m := range modResp.Data {
		models = append(models, m.ID)
	}

	// Optional balance query (DeepSeek official endpoint GET /user/balance)
	balanceText := "已连通"
	bReq, _ := http.NewRequest("GET", cfg.BaseURL+"/user/balance", nil)
	bReq.Header.Set("Authorization", "Bearer "+cfg.APIKey)
	if bResp, err := client.Do(bReq); err == nil {
		defer bResp.Body.Close()
		if bResp.StatusCode == 200 {
			var bData struct {
				IsAvailable  bool `json:"is_available"`
				BalanceInfos []struct {
					Currency     string `json:"currency"`
					TotalBalance string `json:"total_balance"`
				} `json:"balance_infos"`
			}
			if json.NewDecoder(bResp.Body).Decode(&bData) == nil && len(bData.BalanceInfos) > 0 {
				parts := make([]string, 0, len(bData.BalanceInfos))
				for _, bi := range bData.BalanceInfos {
					parts = append(parts, fmt.Sprintf("%s %s", bi.TotalBalance, bi.Currency))
				}
				balanceText = "可用余额: " + strings.Join(parts, " / ")
			}
		}
	}

	return map[string]interface{}{
		"ok":      true,
		"models":  models,
		"balance": balanceText,
		"message": fmt.Sprintf("DeepSeek API 连接成功！当前模型 %s · %s", cfg.Model, balanceText),
	}
}

// Chat executes one Hermes autonomous agent turn (multi-step DeepSeek tool loop or rich offline Hermes mode).
func (a *HermesAgent) Chat(prompt string, targetHWND uint64) AgentTurnResponse {
	prompt = strings.TrimSpace(prompt)
	if prompt == "" {
		return AgentTurnResponse{OK: false, Error: "请输入设计任务或指令"}
	}

	// Fast slash commands (Hermes CLI parity: /clear, /memory, /scan, /doctor)
	if strings.HasPrefix(prompt, "/") {
		if resp, handled := a.handleSlashCommand(prompt, targetHWND); handled {
			return resp
		}
	}

	a.mu.Lock()
	cfg := a.cfg
	a.mu.Unlock()

	if cfg.APIKey == "" {
		return a.runOfflineHermes(prompt, targetHWND)
	}
	return a.runDeepSeekHermesLoop(prompt, targetHWND, cfg)
}

func (a *HermesAgent) handleSlashCommand(prompt string, targetHWND uint64) (AgentTurnResponse, bool) {
	fields := strings.Fields(prompt)
	cmd := strings.ToLower(fields[0])
	arg := strings.TrimSpace(strings.TrimPrefix(prompt, fields[0]))
	switch cmd {
	case "/clear":
		a.ClearHistory()
		return AgentTurnResponse{OK: true, Mode: "offline_hermes", Reply: "已清空当前对话上下文（本地海马斯记忆库与自定义插件保持完整）。"}, true
	case "/memory":
		hits := a.memory.SearchMemory(arg, "", 10)
		var b strings.Builder
		b.WriteString(fmt.Sprintf("🧠 **海马斯本地记忆检索** (`%s`)，命中 %d 条：\n", arg, len(hits)))
		for i, h := range hits {
			b.WriteString(fmt.Sprintf("%d. **[%s]** %s (%s) — %s\n", i+1, h.Kind, h.Title, h.CreatedAt, h.Summary))
		}
		if len(hits) == 0 {
			b.WriteString("暂无匹配记录。完成任意绘图、计算或方案生成后，海马斯会自动存档到本地供随时搜索。")
		}
		return AgentTurnResponse{OK: true, Mode: "offline_hermes", Reply: b.String()}, true
	case "/scan":
		scan := a.cad.ScanDrawing(targetHWND)
		return AgentTurnResponse{
			OK:           true,
			Mode:         "offline_hermes",
			CADConnected: scan.Source == "live_cad",
			ToolCalls:    []ToolCallRecord{{Tool: "inspect_cad_drawing", Summary: "扫描当前 CAD 图纸", OK: scan.OK, Detail: scan.DwgName}},
			Reply:        fmt.Sprintf("🔍 图纸扫描完成（来源: %s）\n- 图名: %s | 比例: 1:%.0f | 图元总数: %d | 图层数: %d", scan.Source, scan.DwgName, scan.Scale, scan.TotalEnts, len(scan.Layers)),
		}, true
	case "/doctor":
		cads := a.cad.ScanInstalledCADs()
		runCnt := 0
		for _, c := range cads {
			if c.Running {
				runCnt++
			}
		}
		cv := a.ConfigView()
		reply := fmt.Sprintf("🩺 **GeekLab Hermes 环境体检报告**\n- 本机已识别 CAD: %d 个（当前运行中 %d 个）\n- DeepSeek API: %v (%s)\n- 自定义插件数: %d 个\n- 本地海马斯记忆数: %d 条 | 技能数: %d 个\n- 厂家实测图库: %d 份 R2000 DXF",
			len(cads), runCnt, cv.Configured, cv.Model, len(a.plugins.List()), len(a.memory.SearchMemory("", "", 500)), len(a.memory.ListSkills()), len(a.blocks()))
		return AgentTurnResponse{OK: true, Mode: "offline_hermes", Reply: reply, CADConnected: runCnt > 0}, true
	}
	return AgentTurnResponse{}, false
}

func (a *HermesAgent) hermesToolDefinitions() []map[string]interface{} {
	return []map[string]interface{}{
		{
			"type": "function",
			"function": map[string]interface{}{
				"name":        "inspect_cad_drawing",
				"description": "强制扫描当前打开的 CAD 图纸，返回图层列表、图元统计、文字标注、图块清单与闭合房间信息。",
				"parameters":  map[string]interface{}{"type": "object", "properties": map[string]interface{}{}},
			},
		},
		{
			"type": "function",
			"function": map[string]interface{}{
				"name":        "force_takeover_cad_draw",
				"description": "强制接管当前 CAD 窗口，在单步 UNDO 事务内直接绘制房间、双线风管、冷热水管、散流器阵列、矩形、圆与文字标注。",
				"parameters": map[string]interface{}{
					"type": "object",
					"properties": map[string]interface{}{
						"title": map[string]interface{}{"type": "string", "description": "本次绘图任务名称（自动存入海马斯本地记忆）"},
						"steps": map[string]interface{}{
							"type": "array",
							"items": map[string]interface{}{
								"type": "object",
								"properties": map[string]interface{}{
									"type":  map[string]interface{}{"type": "string", "enum": []string{"room", "duct", "pipe", "diffuser", "grille", "grid", "line", "rect", "circle", "label", "block"}},
									"x":     map[string]interface{}{"type": "number"},
									"y":     map[string]interface{}{"type": "number"},
									"x2":    map[string]interface{}{"type": "number"},
									"y2":    map[string]interface{}{"type": "number"},
									"w":     map[string]interface{}{"type": "number"},
									"h":     map[string]interface{}{"type": "number"},
									"r":     map[string]interface{}{"type": "number"},
									"rows":  map[string]interface{}{"type": "integer"},
									"cols":  map[string]interface{}{"type": "integer"},
									"sx":    map[string]interface{}{"type": "number"},
									"sy":    map[string]interface{}{"type": "number"},
									"text":  map[string]interface{}{"type": "string"},
									"layer": map[string]interface{}{"type": "string"},
									"name":  map[string]interface{}{"type": "string"},
									"scale": map[string]interface{}{"type": "number"},
									"rot":   map[string]interface{}{"type": "number"},
								},
								"required": []string{"type"},
							},
						},
					},
					"required": []string{"steps"},
				},
			},
		},
		{
			"type": "function",
			"function": map[string]interface{}{
				"name":        "insert_manufacturer_block",
				"description": "按关键词从 712 份原厂实测 R2000 图库（开利 Carrier 冷机/RTU、东芝开利、大金 Daikin、Titus VAV/风口、DIN10628、国标机房泵塔）检索并插入 CAD。",
				"parameters": map[string]interface{}{
					"type": "object",
					"properties": map[string]interface{}{
						"keyword": map[string]interface{}{"type": "string", "description": "厂家或设备关键词，如 Carrier 30RB / 大金 / Titus VAV / 冷却塔 / 端吸泵"},
						"x":       map[string]interface{}{"type": "number"},
						"y":       map[string]interface{}{"type": "number"},
						"scale":   map[string]interface{}{"type": "number"},
						"rot":     map[string]interface{}{"type": "number"},
					},
					"required": []string{"keyword"},
				},
			},
		},
		{
			"type": "function",
			"function": map[string]interface{}{
				"name":        "run_hvac_command",
				"description": "调用 GeekLab 暖通社内置 227 项专业 CAD 命令之一（如 DTQL, DTCL, DTDB, FJSB, BHCP, STJC, PLDY, HXSTUDIO 等）。",
				"parameters": map[string]interface{}{
					"type": "object",
					"properties": map[string]interface{}{
						"command": map[string]interface{}{"type": "string"},
					},
					"required": []string{"command"},
				},
			},
		},
		{
			"type": "function",
			"function": map[string]interface{}{
				"name":        "create_custom_lisp_plugin",
				"description": "由 AI 自动编写一个新的纯标准 AutoLISP CAD 插件（严格禁止 vl-*/vlax-*/ActiveX，全版本兼容），经校验后自动添加到用户的「自定义 AI 工具箱」图标面板并载入 CAD。",
				"parameters": map[string]interface{}{
					"type": "object",
					"properties": map[string]interface{}{
						"name":         map[string]interface{}{"type": "string", "description": "中文插件名称"},
						"command_code": map[string]interface{}{"type": "string", "description": "短命令代码(大写字母数字, 如 GL_SUMFA)"},
						"description":  map[string]interface{}{"type": "string", "description": "功能简介"},
						"icon":         map[string]interface{}{"type": "string", "description": "Lucide 图标名，如 Sparkles / Wind / Calculator / Layers / Wrench"},
						"color":        map[string]interface{}{"type": "string", "enum": []string{"blue", "green", "orange", "purple", "teal", "pink"}},
						"lisp_code":    map[string]interface{}{"type": "string", "description": "完整纯标准 AutoLISP 源码，必须包含 (defun c:<COMMAND_CODE> ...)"},
					},
					"required": []string{"name", "command_code", "lisp_code"},
				},
			},
		},
		{
			"type": "function",
			"function": map[string]interface{}{
				"name":        "generate_excel_workbook",
				"description": "生成真正的带样式与实时 =SUM() 合计公式的 Excel (.xlsx) 暖通计算表/设备表/材料表并保存至本地。",
				"parameters": map[string]interface{}{
					"type": "object",
					"properties": map[string]interface{}{
						"title":    map[string]interface{}{"type": "string"},
						"subtitle": map[string]interface{}{"type": "string"},
						"columns": map[string]interface{}{
							"type": "array",
							"items": map[string]interface{}{
								"type": "object",
								"properties": map[string]interface{}{
									"key":     map[string]interface{}{"type": "string"},
									"label":   map[string]interface{}{"type": "string"},
									"unit":    map[string]interface{}{"type": "string"},
									"numeric": map[string]interface{}{"type": "boolean"},
									"sum":     map[string]interface{}{"type": "boolean"},
								},
								"required": []string{"key", "label"},
							},
						},
						"rows":  map[string]interface{}{"type": "array", "items": map[string]interface{}{"type": "object"}},
						"notes": map[string]interface{}{"type": "string"},
					},
					"required": []string{"title", "columns", "rows"},
				},
			},
		},
		{
			"type": "function",
			"function": map[string]interface{}{
				"name":        "generate_hvac_proposal",
				"description": "生成完整的暖通空调设计方案书/技术校核报告（输出 Markdown + 可打印 Apple 风格 HTML）并归档至海马斯记忆库。",
				"parameters": map[string]interface{}{
					"type": "object",
					"properties": map[string]interface{}{
						"title":   map[string]interface{}{"type": "string"},
						"project": map[string]interface{}{"type": "string"},
						"content": map[string]interface{}{"type": "string", "description": "Markdown 格式方案正文"},
					},
					"required": []string{"title", "content"},
				},
			},
		},
		{
			"type": "function",
			"function": map[string]interface{}{
				"name":        "generate_engineering_diagram",
				"description": "生成高清矢量 SVG 暖通系统原理图或平面布置预览图并实时展示在终端内。",
				"parameters": map[string]interface{}{
					"type": "object",
					"properties": map[string]interface{}{
						"kind":        map[string]interface{}{"type": "string", "enum": []string{"chiller_plant", "ahu_air_system", "floor_plan"}},
						"title":       map[string]interface{}{"type": "string"},
						"cool_kw":     map[string]interface{}{"type": "number"},
						"chillers":    map[string]interface{}{"type": "integer"},
						"airflow_m3h": map[string]interface{}{"type": "number"},
						"fa_ratio":    map[string]interface{}{"type": "number"},
						"width_m":     map[string]interface{}{"type": "number"},
						"height_m":    map[string]interface{}{"type": "number"},
					},
					"required": []string{"kind", "title"},
				},
			},
		},
		{
			"type": "function",
			"function": map[string]interface{}{
				"name":        "hvac_engineering_calc",
				"description": "精确执行暖通物理计算（冷水流量与推荐管径、风管风速与推荐截面、空气处理冷量、冷机/冷却塔/水泵配套估算）。",
				"parameters": map[string]interface{}{
					"type": "object",
					"properties": map[string]interface{}{
						"calc_type": map[string]interface{}{"type": "string", "enum": []string{"water_flow_pipe", "duct_size", "room_load", "plant_summary"}},
						"cool_kw":   map[string]interface{}{"type": "number"},
						"dt_c":      map[string]interface{}{"type": "number"},
						"airflow":   map[string]interface{}{"type": "number"},
						"vmax":      map[string]interface{}{"type": "number"},
						"area_m2":   map[string]interface{}{"type": "number"},
						"room_type": map[string]interface{}{"type": "string"},
					},
					"required": []string{"calc_type"},
				},
			},
		},
		{
			"type": "function",
			"function": map[string]interface{}{
				"name":        "hermes_memory_save",
				"description": "将本次设计图纸摘要、关键参数、项目结论保存到本地海马斯持久化记忆库（MEMORY.md），供后续本地搜索与跨会话调用。",
				"parameters": map[string]interface{}{
					"type": "object",
					"properties": map[string]interface{}{
						"kind":    map[string]interface{}{"type": "string", "enum": []string{"drawing", "calc", "plugin", "proposal", "diagram", "preference"}},
						"title":   map[string]interface{}{"type": "string"},
						"project": map[string]interface{}{"type": "string"},
						"tags":    map[string]interface{}{"type": "array", "items": map[string]interface{}{"type": "string"}},
						"summary": map[string]interface{}{"type": "string"},
						"content": map[string]interface{}{"type": "string"},
					},
					"required": []string{"title", "summary"},
				},
			},
		},
		{
			"type": "function",
			"function": map[string]interface{}{
				"name":        "hermes_memory_search",
				"description": "按关键词检索本地海马斯记忆库中保存的历史图纸、工程计算、方案书与自定义插件。",
				"parameters": map[string]interface{}{
					"type": "object",
					"properties": map[string]interface{}{
						"query": map[string]interface{}{"type": "string"},
						"kind":  map[string]interface{}{"type": "string"},
					},
					"required": []string{"query"},
				},
			},
		},
		{
			"type": "function",
			"function": map[string]interface{}{
				"name":        "hermes_skill_evolve",
				"description": "将本次成功的多步暖通设计流程沉淀为可复用的海马斯技能（SKILL.md），越用越聪明。",
				"parameters": map[string]interface{}{
					"type": "object",
					"properties": map[string]interface{}{
						"name":           map[string]interface{}{"type": "string"},
						"trigger":        map[string]interface{}{"type": "string"},
						"description":    map[string]interface{}{"type": "string"},
						"steps_markdown": map[string]interface{}{"type": "string"},
					},
					"required": []string{"name", "description", "steps_markdown"},
				},
			},
		},
	}
}

func (a *HermesAgent) runDeepSeekHermesLoop(prompt string, targetHWND uint64, cfg DeepSeekConfig) AgentTurnResponse {
	res := AgentTurnResponse{OK: true, Mode: "deepseek_hermes", Model: cfg.Model}

	sysPrompt := "你是 **GeekLab 暖通社 v7.0 Hermes（海马斯）自主暖通 AI Agent**（作者：彭工）。\n" +
		"你具备完整的自主执行闭环：读取 CAD 图纸 → 依据中国国标 (GB 50736 / GB 50243 / GB 50189 / GB 51251) 精确计算 → 强制接管 CAD 自动落图与插入原厂图块 → 生成带公式 Excel (.xlsx) 计算表 → 生成暖通设计方案书 → 生成矢量工程原理图 → 编写并注册新的纯标准 AutoLISP 自定义插件 → 自动归档至本地海马斯记忆库。\n" +
		"规则：\n" +
		"1. 当用户需要画图、布设备、做计算表、写方案、出原理图、或写新插件时，务必主动调用相应工具完成实际落地，不要只给文字建议。\n" +
		"2. 编写 AutoLISP 插件时严禁使用 vl-*/vlax-*/vla-*/vlr-* 或系统命令，必须确保括号完全平衡并定义 (defun c:<CMD> ...)。\n" +
		"3. 完成重要绘图或方案后，调用 hermes_memory_save 保存记录，便于用户本地搜索回溯。\n\n" +
		a.memory.BuildPromptContext(prompt)

	a.mu.Lock()
	msgs := make([]dsMsg, 0, len(a.history)+2)
	msgs = append(msgs, dsMsg{Role: "system", Content: sysPrompt})
	if len(a.history) > 12 {
		msgs = append(msgs, a.history[len(a.history)-12:]...)
	} else {
		msgs = append(msgs, a.history...)
	}
	msgs = append(msgs, dsMsg{Role: "user", Content: prompt})
	a.mu.Unlock()

	maxSteps := cfg.MaxSteps
	if maxSteps < 4 || maxSteps > 15 {
		maxSteps = 10
	}
	client := &http.Client{Timeout: 75 * time.Second}
	tools := a.hermesToolDefinitions()

	for step := 0; step < maxSteps; step++ {
		payload := map[string]interface{}{
			"model":       cfg.Model,
			"messages":    msgs,
			"tools":       tools,
			"tool_choice": "auto",
			"temperature": 0.2,
		}
		bodyBytes, _ := json.Marshal(payload)
		req, _ := http.NewRequest("POST", cfg.BaseURL+"/chat/completions", bytes.NewReader(bodyBytes))
		req.Header.Set("Authorization", "Bearer "+cfg.APIKey)
		req.Header.Set("Content-Type", "application/json")
		resp, err := client.Do(req)
		if err != nil {
			res.OK = false
			res.Error = "DeepSeek 请求失败: " + err.Error()
			res.Reply = res.Error
			return res
		}
		rawResp, _ := io.ReadAll(resp.Body)
		resp.Body.Close()
		if resp.StatusCode != 200 {
			res.OK = false
			res.Error = fmt.Sprintf("DeepSeek 接口返回 HTTP %d: %s", resp.StatusCode, RedactSecrets(string(rawResp)))
			if resp.StatusCode == 401 {
				res.Error = "DeepSeek API Key 无效 (HTTP 401)，请在顶部「配置 DeepSeek」重新检查密钥。"
			} else if resp.StatusCode == 402 {
				res.Error = "DeepSeek 账户余额不足 (HTTP 402)，请点击「一键前往 DeepSeek 官网充值」。"
			}
			res.Reply = res.Error
			return res
		}

		var apiOut struct {
			Choices []struct {
				Message dsMsg `json:"message"`
			} `json:"choices"`
		}
		if err := json.Unmarshal(rawResp, &apiOut); err != nil || len(apiOut.Choices) == 0 {
			res.OK = false
			res.Error = "解析 DeepSeek 返回 JSON 失败"
			res.Reply = res.Error
			return res
		}

		assistantMsg := apiOut.Choices[0].Message
		assistantMsg.Role = "assistant"
		msgs = append(msgs, assistantMsg)

		if len(assistantMsg.ToolCalls) == 0 {
			res.Reply = RedactSecrets(strings.TrimSpace(assistantMsg.Content))
			break
		}

		for _, tc := range assistantMsg.ToolCalls {
			toolOut, rec := a.executeTool(tc.Function.Name, tc.Function.Arguments, targetHWND, &res)
			res.ToolCalls = append(res.ToolCalls, rec)
			msgs = append(msgs, dsMsg{
				Role:       "tool",
				ToolCallID: tc.ID,
				Content:    toolOut,
			})
		}
	}

	if res.Reply == "" {
		res.Reply = "已完成全部自主工具执行步骤（详情见上方工具执行轨迹）。"
	}

	// Auto-save drawing/task into Hermes memory if agent didn't explicitly save one
	if cfg.AutoSaveMemory && res.SavedMemoryID == "" && len(res.ToolCalls) > 0 {
		m := a.memory.SaveMemory(HermesMemoryItem{
			Kind:    "session",
			Title:   truncateRunes(prompt, 36),
			Project: "当前暖通项目",
			Tags:    []string{"Hermes", "DeepSeek"},
			Summary: truncateRunes(res.Reply, 150),
			Content: prompt + "\n\n" + res.Reply,
		})
		res.SavedMemoryID = m.ID
	}

	a.mu.Lock()
	a.history = append(a.history, dsMsg{Role: "user", Content: prompt}, dsMsg{Role: "assistant", Content: res.Reply})
	if len(a.history) > 20 {
		a.history = a.history[len(a.history)-20:]
	}
	a.mu.Unlock()
	return res
}

func (a *HermesAgent) executeTool(name, argsJSON string, targetHWND uint64, res *AgentTurnResponse) (string, ToolCallRecord) {
	var args map[string]interface{}
	_ = json.Unmarshal([]byte(argsJSON), &args)
	if args == nil {
		args = map[string]interface{}{}
	}

	switch name {
	case "inspect_cad_drawing":
		scan := a.cad.ScanDrawing(targetHWND)
		if scan.Source == "live_cad" {
			res.CADConnected = true
		}
		raw, _ := json.Marshal(scan)
		return string(raw), ToolCallRecord{Tool: name, Summary: fmt.Sprintf("扫描图纸 (%s, %d图元)", scan.DwgName, scan.TotalEnts), OK: scan.OK}

	case "force_takeover_cad_draw":
		rawSteps, _ := json.Marshal(args["steps"])
		var steps []ToolStep
		_ = json.Unmarshal(rawSteps, &steps)
		lisp := CompileStepsToLisp(steps)
		execRes := a.cad.ForceTakeoverScript(targetHWND, lisp)
		if execRes.OK {
			res.CADEntitiesAdded += execRes.Created
			if execRes.TargetCAD != "" {
				res.CADConnected = true
			}
		}
		if title, _ := args["title"].(string); title != "" {
			m := a.memory.SaveMemory(HermesMemoryItem{
				Kind:    "drawing",
				Title:   title,
				Tags:    []string{"CAD落图", "强制接管"},
				Summary: fmt.Sprintf("共执行 %d 个步骤，生成/派发 %d 个图元 (%s)", len(steps), execRes.Created, execRes.Message),
				Content: lisp,
			})
			res.SavedMemoryID = m.ID
		}
		out, _ := json.Marshal(execRes)
		return string(out), ToolCallRecord{Tool: name, Summary: fmt.Sprintf("强制接管 CAD 绘图 (%d步)", len(steps)), OK: execRes.OK, Detail: execRes.Message}

	case "insert_manufacturer_block":
		kw, _ := args["keyword"].(string)
		x := floatParam(args, "x", 0)
		y := floatParam(args, "y", 0)
		sc := floatParam(args, "scale", 1.0)
		rot := floatParam(args, "rot", 0)
		match := a.findBestBlock(kw)
		if match == nil {
			return `{"ok":false,"error":"未在712份图库中匹配到该关键词"}`, ToolCallRecord{Tool: name, Summary: "未找到图块: " + kw, OK: false}
		}
		lisp := fmt.Sprintf("(hvac:ai-block %q %.2f %.2f %.3f %.2f)\n", lispEsc(match.RelPath), x, y, sc, rot)
		execRes := a.cad.ForceTakeoverScript(targetHWND, lisp)
		out, _ := json.Marshal(map[string]interface{}{"ok": execRes.OK, "block": match.Name, "brand": match.Brand, "rel_path": match.RelPath, "message": execRes.Message})
		return string(out), ToolCallRecord{Tool: name, Summary: fmt.Sprintf("插入原厂图块: %s", match.Name), OK: execRes.OK}

	case "run_hvac_command":
		cmd, _ := args["command"].(string)
		execRes := a.cad.DispatchCommand(targetHWND, strings.ToUpper(strings.TrimSpace(cmd)))
		out, _ := json.Marshal(execRes)
		return string(out), ToolCallRecord{Tool: name, Summary: "执行内置命令: " + strings.ToUpper(cmd), OK: execRes.OK, Detail: execRes.Message}

	case "create_custom_lisp_plugin":
		tname, _ := args["name"].(string)
		ccode, _ := args["command_code"].(string)
		desc, _ := args["description"].(string)
		icon, _ := args["icon"].(string)
		color, _ := args["color"].(string)
		code, _ := args["lisp_code"].(string)
		tool, err := a.plugins.CreateLispPlugin(tname, ccode, desc, icon, color, code, "hermes_ai")
		if err != nil {
			return fmt.Sprintf(`{"ok":false,"error":%q}`, err.Error()), ToolCallRecord{Tool: name, Summary: "插件校验未通过: " + err.Error(), OK: false}
		}
		res.CreatedPlugins = append(res.CreatedPlugins, tool)
		res.Artifacts = append(res.Artifacts, GeneratedArtifact{Kind: "plugin", Name: tool.Name + " (" + tool.CommandCode + ")", Path: tool.LispFile})
		// Auto-load newly generated plugin into live CAD
		loadLisp := fmt.Sprintf("(load %q)\n", filepath.ToSlash(tool.LispFile))
		_ = a.cad.ForceTakeoverScript(targetHWND, loadLisp)
		m := a.memory.SaveMemory(HermesMemoryItem{
			Kind:    "plugin",
			Title:   fmt.Sprintf("AI 自创插件: %s (%s)", tool.Name, tool.CommandCode),
			Tags:    []string{"自创插件", tool.CommandCode},
			Summary: tool.Description,
			Content: tool.LispCode,
		})
		res.SavedMemoryID = m.ID
		out, _ := json.Marshal(map[string]interface{}{"ok": true, "tool": tool})
		return string(out), ToolCallRecord{Tool: name, Summary: fmt.Sprintf("生成并注册自定义插件 %s (%s)", tool.Name, tool.CommandCode), OK: true}

	case "generate_excel_workbook":
		raw, _ := json.Marshal(args)
		var sheet CalcSheet
		_ = json.Unmarshal(raw, &sheet)
		if sheet.Title == "" {
			sheet.Title = "暖通工程计算表"
		}
		p, err := SaveCalcWorkbook(a.memory.OutputsDir(), sheet)
		if err != nil {
			return fmt.Sprintf(`{"ok":false,"error":%q}`, err.Error()), ToolCallRecord{Tool: name, Summary: "Excel 生成失败", OK: false}
		}
		fname := filepath.Base(p)
		res.Artifacts = append(res.Artifacts, GeneratedArtifact{Kind: "xlsx", Name: fname, Path: p, URL: "/api/outputs/" + fname})
		a.memory.SaveMemory(HermesMemoryItem{
			Kind:      "calc",
			Title:     "Excel 计算表: " + sheet.Title,
			Tags:      []string{"Excel", "计算表"},
			Summary:   fmt.Sprintf("含 %d 列 %d 行数据及实时 =SUM() 合计公式", len(sheet.Columns), len(sheet.Rows)),
			Content:   sheet.Notes,
			Artifacts: []string{p},
		})
		out, _ := json.Marshal(map[string]interface{}{"ok": true, "file": fname, "path": p, "download_url": "/api/outputs/" + fname})
		return string(out), ToolCallRecord{Tool: name, Summary: "生成带公式 Excel: " + fname, OK: true}

	case "generate_hvac_proposal":
		title, _ := args["title"].(string)
		proj, _ := args["project"].(string)
		content, _ := args["content"].(string)
		mdP, htmlP, err := SaveHVACProposal(a.memory.OutputsDir(), title, proj, content)
		if err != nil {
			return fmt.Sprintf(`{"ok":false,"error":%q}`, err.Error()), ToolCallRecord{Tool: name, Summary: "方案书生成失败", OK: false}
		}
		htmlName := filepath.Base(htmlP)
		res.Artifacts = append(res.Artifacts, GeneratedArtifact{Kind: "proposal", Name: title + " (可打印HTML)", Path: htmlP, URL: "/api/outputs/" + htmlName})
		m := a.memory.SaveMemory(HermesMemoryItem{
			Kind:      "proposal",
			Title:     title,
			Project:   proj,
			Tags:      []string{"设计方案", "报告"},
			Summary:   truncateRunes(content, 160),
			Content:   content,
			Artifacts: []string{mdP, htmlP},
		})
		res.SavedMemoryID = m.ID
		out, _ := json.Marshal(map[string]interface{}{"ok": true, "html_url": "/api/outputs/" + htmlName, "md_path": mdP})
		return string(out), ToolCallRecord{Tool: name, Summary: "生成暖通设计方案书: " + title, OK: true}

	case "generate_engineering_diagram":
		kind, _ := args["kind"].(string)
		title, _ := args["title"].(string)
		svg := GenerateEngineeringSVG(kind, title, args)
		res.InlineSVG = svg
		fname := fmt.Sprintf("Diagram_%s_%s.svg", kind, time.Now().Format("150405"))
		svgPath := filepath.Join(a.memory.OutputsDir(), fname)
		_ = os.WriteFile(svgPath, []byte(svg), 0o644)
		res.Artifacts = append(res.Artifacts, GeneratedArtifact{Kind: "svg", Name: fname, Path: svgPath, URL: "/api/outputs/" + fname})
		out, _ := json.Marshal(map[string]interface{}{"ok": true, "svg_file": fname, "download_url": "/api/outputs/" + fname})
		return string(out), ToolCallRecord{Tool: name, Summary: "生成高清矢量原理图: " + title, OK: true}

	case "hvac_engineering_calc":
		calcOut := RunHVACEngCalc(args)
		raw, _ := json.Marshal(calcOut)
		return string(raw), ToolCallRecord{Tool: name, Summary: "执行国标暖通工程计算", OK: true}

	case "hermes_memory_save":
		var item HermesMemoryItem
		raw, _ := json.Marshal(args)
		_ = json.Unmarshal(raw, &item)
		saved := a.memory.SaveMemory(item)
		res.SavedMemoryID = saved.ID
		out, _ := json.Marshal(saved)
		return string(out), ToolCallRecord{Tool: name, Summary: "写入海马斯本地记忆: " + saved.Title, OK: true}

	case "hermes_memory_search":
		q, _ := args["query"].(string)
		k, _ := args["kind"].(string)
		hits := a.memory.SearchMemory(q, k, 8)
		out, _ := json.Marshal(hits)
		return string(out), ToolCallRecord{Tool: name, Summary: fmt.Sprintf("检索海马斯记忆 (%d条命中)", len(hits)), OK: true}

	case "hermes_skill_evolve":
		var sk HermesSkill
		raw, _ := json.Marshal(args)
		_ = json.Unmarshal(raw, &sk)
		saved := a.memory.SaveSkill(sk)
		out, _ := json.Marshal(saved)
		return string(out), ToolCallRecord{Tool: name, Summary: "沉淀海马斯自进化技能: " + saved.Name, OK: true}
	}

	return `{"ok":false,"error":"unknown tool"}`, ToolCallRecord{Tool: name, Summary: "未知工具", OK: false}
}

func (a *HermesAgent) findBestBlock(keyword string) *BlockCatalogItem {
	items := a.blocks()
	kw := strings.ToLower(strings.TrimSpace(keyword))
	if kw == "" || len(items) == 0 {
		return nil
	}
	tokens := strings.Fields(kw)
	var best *BlockCatalogItem
	bestScore := 0
	for i := range items {
		it := &items[i]
		hay := strings.ToLower(it.Name + " " + it.Brand + " " + it.Category + " " + it.UIGroup + " " + it.RelPath)
		sc := 0
		if strings.Contains(hay, kw) {
			sc += 20
		}
		for _, tok := range tokens {
			if strings.Contains(hay, tok) {
				sc += 6
			}
		}
		if it.IsMfg && sc > 0 {
			sc += 3 // Prefer real official manufacturer blocks on tie!
		}
		if sc > bestScore {
			bestScore = sc
			best = it
		}
	}
	return best
}

// runOfflineHermes provides instant zero-API local Hermes capabilities (demo plugin forging,
// Excel export, engineering diagram, GB 50736 calculations, local CAD takeover recipes) when
// the user hasn't entered a DeepSeek API key yet.
func (a *HermesAgent) runOfflineHermes(prompt string, targetHWND uint64) AgentTurnResponse {
	res := AgentTurnResponse{OK: true, Mode: "offline_hermes", Model: "local-hermes-engine"}
	low := strings.ToLower(prompt)

	switch {
	case strings.Contains(prompt, "生成插件") || strings.Contains(prompt, "写一个插件") || strings.Contains(prompt, "创建插件") || strings.Contains(low, "lisp"):
		code := `(defun c:GL_AIRSUM (/ ss i ent ed txt val total)
  (setq total 0.0)
  (princ "\n[GL_AIRSUM] 请框选含风量数字的文字对象: ")
  (if (setq ss (ssget '((0 . "TEXT,MTEXT"))))
    (progn
      (setq i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i)
              ed (entget ent)
              txt (cdr (assoc 1 ed))
              val (atof txt))
        (if (> val 0.0) (setq total (+ total val)))
        (setq i (1+ i))
      )
      (princ (strcat "\n[GeekLab Hermes] 选中风口/文字风量总计 = " (rtos total 2 1) " m3/h"))
    )
    (princ "\n未选中有效文字对象。")
  )
  (princ)
)`
		argsBytes, _ := json.Marshal(map[string]interface{}{
			"name":         "风口风量一键求和统计",
			"command_code": "GL_AIRSUM",
			"description":  "框选图纸中风口风量标注文字，自动累计总风量并输出到 CAD 命令行（纯标准 AutoLISP 全版本兼容）",
			"icon":         "Calculator",
			"color":        "purple",
			"lisp_code":    code,
		})
		_, rec := a.executeTool("create_custom_lisp_plugin", string(argsBytes), targetHWND, &res)
		res.ToolCalls = append(res.ToolCalls, rec)
		res.Reply = "✨ **已由 Hermes 本地引擎为您生成并注册自定义 CAD 插件 `GL_AIRSUM`（风口风量一键求和统计）！**\n\n- 已通过纯标准 AutoLISP 静态括号与零 `vl-*` 安全校验。\n- 已自动添加为右侧 **「自定义 AI 插件」** 的图标卡片，随时一键点击运行。\n- 接入 **DeepSeek API** 后，您可以用任意自然语言定制任意复杂度的暖通 CAD 插件！"

	case strings.Contains(prompt, "表格") || strings.Contains(low, "excel") || strings.Contains(low, "xlsx"):
		sheet := DefaultCalcSheets()[0]
		if strings.Contains(prompt, "风管") {
			sheet = DefaultCalcSheets()[1]
		} else if strings.Contains(prompt, "机房") || strings.Contains(prompt, "冷机") {
			sheet = DefaultCalcSheets()[2]
		} else if strings.Contains(prompt, "水泵") || strings.Contains(prompt, "扬程") {
			sheet = DefaultCalcSheets()[3]
		}
		argsBytes, _ := json.Marshal(sheet)
		_, rec := a.executeTool("generate_excel_workbook", string(argsBytes), targetHWND, &res)
		res.ToolCalls = append(res.ToolCalls, rec)
		res.Reply = fmt.Sprintf("📊 **已生成真正的带实时 `=SUM()` 公式 Excel 工作簿：《%s》！**\n\n点击下方附件卡片即可立即下载并在 Excel / WPS 中打开编辑，也可在右侧 **「计算与图表」** 中在线修改数据后重新导出。", sheet.Title)

	case strings.Contains(prompt, "方案") || strings.Contains(prompt, "报告"):
		body := "## 一、冷热源系统方案\n- 建议采用 2 台 1400 kW 变频离心式冷水机组（COP ≥ 6.1），配套 3 台变频冷冻水泵（2 用 1 备）与 2 台低噪声横流方形冷却塔。\n- 冷冻水供回水 7/12℃，冷却水 32/37℃，闭式定压补水点设于冷冻水泵吸入口。\n\n## 二、空调末端与风系统\n- 办公区采用风机盘管 + 独立新风系统（DOAS+FCU），会议室采用全空气一次回风系统配 CO₂ 浓度控制。\n- 镀锌钢板主干风管风速控制在 6.0~6.5 m/s，满足 GB 50243-2016 刚度与噪声要求。\n\n## 三、节能与自控建议\n- 冷却塔风机与水泵全变频联控，过渡季启用全新风经济运行模式，预计综合节能 18%~24%。"
		argsBytes, _ := json.Marshal(map[string]interface{}{
			"title":   "商业办公建筑暖通空调系统设计方案书",
			"project": "GeekLab 暖通设计示范项目",
			"content": body,
		})
		_, rec := a.executeTool("generate_hvac_proposal", string(argsBytes), targetHWND, &res)
		res.ToolCalls = append(res.ToolCalls, rec)
		res.Reply = "📄 **已生成可打印暖通设计方案书（HTML + Markdown）并自动写入海马斯本地记忆库！**\n\n点击下方方案卡片即可直接预览或打印为 PDF。配置 DeepSeek API 后，Hermes 可结合您当前 CAD 图纸的真实房间与设备数据定制专属方案书。"

	case strings.Contains(prompt, "原理图") || strings.Contains(prompt, "示意图") || strings.Contains(prompt, "机房") || strings.Contains(prompt, "画图") || strings.Contains(prompt, "冷机"):
		kind := "chiller_plant"
		title := "制冷机房一次泵变流量系统原理图"
		if strings.Contains(prompt, "风系统") || strings.Contains(low, "ahu") {
			kind = "ahu_air_system"
			title = "组合式空调机组 (AHU) 一次回风系统流程图"
		} else if strings.Contains(prompt, "平面") || strings.Contains(prompt, "风口") {
			kind = "floor_plan"
			title = "标准办公区双线风管与方形散流器平面布置图"
		}
		argsBytes, _ := json.Marshal(map[string]interface{}{"kind": kind, "title": title, "cool_kw": 2800, "chillers": 2})
		_, rec := a.executeTool("generate_engineering_diagram", string(argsBytes), targetHWND, &res)
		res.ToolCalls = append(res.ToolCalls, rec)
		// Also save into Hermes memory
		m := a.memory.SaveMemory(HermesMemoryItem{
			Kind:    "diagram",
			Title:   title,
			Tags:    []string{"矢量原理图", "冷机"},
			Summary: "由 Hermes 引擎自动生成并预览的暖通工程矢量图",
			Content: prompt,
		})
		res.SavedMemoryID = m.ID
		res.Reply = fmt.Sprintf("📐 **已生成高清矢量工程图《%s》并自动存入本地海马斯记忆库！**\n\n- 如需让 AI **强制接管 AutoCAD 直接把真实图元和开利/大金原厂图块画入图纸**，请点击顶部 **「🔑 配置 DeepSeek API」** 填入密钥（支持一键直达官网登录与充值）。", title)

	default:
		// Search memory first and provide helpful Hermes guidance
		hits := a.memory.SearchMemory(prompt, "", 3)
		calc := RunHVACEngCalc(map[string]interface{}{"calc_type": "plant_summary", "cool_kw": 1400.0})
		var b strings.Builder
		b.WriteString("☤ **GeekLab 暖通社 v7.0 · Hermes（海马斯）AI 终端已就绪**\n\n")
		b.WriteString("当前处于 **本地免费演示引擎**（尚未配置 DeepSeek API Key）。您现在即可直接试说：\n")
		b.WriteString("- `帮我生成一个统计风口风量的 CAD 插件`（立即生成 AutoLISP 并加入右侧自定义图标工具箱）\n")
		b.WriteString("- `生成一张制冷机房原理图` / `生成风系统流程图` / `生成办公区平面图`\n")
		b.WriteString("- `导出制冷机房设备选型 Excel 表格`（带实时 `=SUM()` 公式）\n")
		b.WriteString("- `生成商业办公暖通空调设计方案书`\n\n")
		b.WriteString(fmt.Sprintf("💡 附参考快算（1400 kW 标况冷机）：冷冻水流量 `%.1f m³/h`（推荐 `%s`），冷却水流量 `%.1f m³/h`。\n",
			calc["chilled_flow_m3h"], calc["chilled_pipe_dn"], calc["cooling_flow_m3h"]))
		if len(hits) > 0 {
			b.WriteString(fmt.Sprintf("\n🧠 本地海马斯记忆命中 %d 条相关记录：`%s`。", len(hits), hits[0].Title))
		}
		b.WriteString("\n\n👉 点击顶部 **「🔑 配置 DeepSeek API」** 一键前往官网登录/充值后，即可解锁 **全自主多步推理 + 强制接管 CAD 自动画全套图纸**！")
		res.Reply = b.String()
	}
	return res
}

// RunHVACEngCalc computes exact GB 50736 / GB 50243 HVAC engineering sizing metrics.
func RunHVACEngCalc(args map[string]interface{}) map[string]interface{} {
	ct, _ := args["calc_type"].(string)
	switch ct {
	case "duct_size":
		q := floatParam(args, "airflow", 6000)
		vmax := floatParam(args, "vmax", 6.5)
		areaReq := (q / 3600.0) / vmax
		stdSides := []float64{200, 250, 320, 400, 500, 630, 800, 1000, 1250, 1600, 2000}
		bestW, bestH := 800.0, 400.0
		for _, w := range stdSides {
			for _, h := range stdSides {
				if h <= w && w/h <= 3.0 && (w/1000.0)*(h/1000.0) >= areaReq {
					bestW, bestH = w, h
					goto foundDuct
				}
			}
		}
	foundDuct:
		vAct := (q / 3600.0) / ((bestW / 1000.0) * (bestH / 1000.0))
		return map[string]interface{}{
			"airflow_m3h": q, "vmax_ms": vmax, "rec_w_mm": bestW, "rec_h_mm": bestH,
			"actual_v_ms": math.Round(vAct*100) / 100,
			"spec":        fmt.Sprintf("%.0f×%.0f mm (v=%.2f m/s)", bestW, bestH, vAct),
		}
	case "room_load":
		area := floatParam(args, "area_m2", 100)
		rt, _ := args["room_type"].(string)
		idx := 115.0
		switch {
		case strings.Contains(rt, "会议"):
			idx = 160
		case strings.Contains(rt, "大堂") || strings.Contains(rt, "商"):
			idx = 150
		case strings.Contains(rt, "数据") || strings.Contains(rt, "机房"):
			idx = 350
		case strings.Contains(rt, "走廊"):
			idx = 65
		}
		coolKw := area * idx / 1000.0
		flow := 0.86 * coolKw / 5.0
		return map[string]interface{}{
			"area_m2": area, "cool_index_wm2": idx, "cool_kw": math.Round(coolKw*100) / 100,
			"chilled_flow_m3h": math.Round(flow*100) / 100,
		}
	default:
		kw := floatParam(args, "cool_kw", 1400)
		dt := floatParam(args, "dt_c", 5.0)
		chFlow := 0.86 * kw / dt
		cwFlow := chFlow * 1.25
		dn := pickPipeDN(chFlow)
		cwDN := pickPipeDN(cwFlow)
		return map[string]interface{}{
			"cool_kw":          kw,
			"dt_c":             dt,
			"chilled_flow_m3h": math.Round(chFlow*10) / 10,
			"chilled_pipe_dn":  dn,
			"cooling_flow_m3h": math.Round(cwFlow*10) / 10,
			"cooling_pipe_dn":  cwDN,
			"tower_heat_kw":    math.Round(kw*1.25*10) / 10,
		}
	}
}

func pickPipeDN(flowM3h float64) string {
	table := []struct {
		maxQ float64
		dn   string
	}{
		{1.5, "DN25"}, {3.0, "DN32"}, {5.0, "DN40"}, {9.5, "DN50"},
		{17.0, "DN65"}, {26.0, "DN80"}, {52.0, "DN100"}, {88.0, "DN125"},
		{140.0, "DN150"}, {270.0, "DN200"}, {460.0, "DN250"}, {700.0, "DN300"}, {1050.0, "DN350"},
	}
	for _, r := range table {
		if flowM3h <= r.maxQ {
			return r.dn
		}
	}
	return "DN400+"
}

func truncateRunes(s string, max int) string {
	rs := []rune(strings.TrimSpace(s))
	if len(rs) <= max {
		return string(rs)
	}
	return string(rs[:max]) + "…"
}
