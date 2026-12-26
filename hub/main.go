package main

import (
	"embed"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"io/fs"
	"log"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"time"
)

//go:embed static/*
var hubStaticFS embed.FS

const (
	HubVersion    = "8.0.0"
	AuthorName    = "彭工 (Kairos)"
	AuthorCity    = "广东 广州"
	RepoOwner     = "scalibnoca1977-pixel"
	RepoName      = "HVACPro-CAD"
	GitHubRepoURL = "https://github.com/scalibnoca1977-pixel/HVACPro-CAD"
)

type HubApp struct {
	mu           sync.RWMutex
	dataDir      string
	bundleDir    string
	memory       *HermesStore
	plugins      *PluginManager
	cad          CADBridge
	agent        *HermesAgent
	expert       *DeepSeekExpertKB
	mcp          *MCPServer
	claude       *ClaudeCodeRuntime
	blocks       []BlockCatalogItem
	blocksLoaded bool
}

func NewHubApp(dataDir, bundleDir string, bridge CADBridge) *HubApp {
	if dataDir == "" {
		dataDir = defaultDataDir()
	}
	_ = os.MkdirAll(dataDir, 0o755)
	if bundleDir == "" {
		bundleDir = resolveBundleContentsDir()
	}
	if bridge == nil {
		bridge = NewPlatformCADBridge()
	}
	mem := NewHermesStore(filepath.Join(dataDir, "hermes"))
	pm := NewPluginManager(filepath.Join(dataDir, "custom_plugins"))
	dsCfgPath := filepath.Join(dataDir, "deepseek_config.json")
	app := &HubApp{
		dataDir:   dataDir,
		bundleDir: bundleDir,
		memory:    mem,
		plugins:   pm,
		cad:       bridge,
	}
	app.agent = NewHermesAgent(dsCfgPath, mem, pm, bridge, app.GetBlocks)
	app.expert = NewDeepSeekExpertKB(dataDir, dsCfgPath, mem)
	app.mcp = NewMCPServer(app)
	app.claude = NewClaudeCodeRuntime(app, dataDir)
	return app
}

func (a *HubApp) GetBlocks() []BlockCatalogItem {
	a.mu.RLock()
	if a.blocksLoaded {
		cp := a.blocks
		a.mu.RUnlock()
		return cp
	}
	a.mu.RUnlock()

	a.mu.Lock()
	defer a.mu.Unlock()
	if a.blocksLoaded {
		return a.blocks
	}
	candidates := []string{}
	if env := os.Getenv("GEEKLAB_BLOCK_CATALOG"); env != "" {
		candidates = append(candidates, env)
	}
	if a.bundleDir != "" {
		candidates = append(candidates, filepath.Join(a.bundleDir, "library", "block_catalog.json"))
	}
	if wd, err := os.Getwd(); err == nil {
		candidates = append(candidates,
			filepath.Join(wd, "..", "GeekLab暖通社_CAD智能设计辅助插件", "HVACPro.bundle", "Contents", "library", "block_catalog.json"),
			filepath.Join(wd, "HVACPro.bundle", "Contents", "library", "block_catalog.json"),
		)
	}
	for _, p := range candidates {
		if raw, err := os.ReadFile(p); err == nil {
			var list []BlockCatalogItem
			if json.Unmarshal(raw, &list) == nil && len(list) > 0 {
				a.blocks = list
				a.blocksLoaded = true
				return a.blocks
			}
		}
	}
	a.blocksLoaded = true
	return a.blocks
}

func writeJSON(w http.ResponseWriter, v interface{}) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	_ = json.NewEncoder(w).Encode(v)
}

func newHubMux(app *HubApp) *http.ServeMux {
	mux := http.NewServeMux()
	subFS, err := fs.Sub(hubStaticFS, "static")
	if err != nil {
		log.Fatal(err)
	}
	fileServer := http.FileServer(http.FS(subFS))

	// Serve index.html with inline Lucide SVG sprite seamlessly at "/"
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/" || r.URL.Path == "/index.html" {
			rawHTML, err := fs.ReadFile(subFS, "index.html")
			if err != nil {
				http.Error(w, err.Error(), http.StatusInternalServerError)
				return
			}
			iconsSVG, _ := fs.ReadFile(subFS, "icons.svg")
			page := strings.Replace(string(rawHTML), "<!--LUCIDE_SPRITE-->", string(iconsSVG), 1)
			w.Header().Set("Content-Type", "text/html; charset=utf-8")
			_, _ = w.Write([]byte(page))
			return
		}
		fileServer.ServeHTTP(w, r)
	})

	// 1. Bootstrap initial state in one fast call
	mux.HandleFunc("/api/bootstrap", func(w http.ResponseWriter, r *http.Request) {
		blocks := app.GetBlocks()
		mfgCnt := 0
		groups := map[string]int{}
		for _, b := range blocks {
			if b.IsMfg {
				mfgCnt++
			}
			groups[b.UIGroup]++
		}
		writeJSON(w, map[string]interface{}{
			"version":         HubVersion,
			"author":          AuthorName,
			"author_city":     AuthorCity,
			"repo_url":        GitHubRepoURL,
			"os":              runtime.GOOS,
			"arch":            runtime.GOARCH,
			"cads":            app.cad.ScanInstalledCADs(),
			"claude":          app.claude.ConfigView(),
			"deepseek":        app.expert.ConfigView(),
			"expert_consults": app.expert.ListConsultations("", 30),
			"gb_codes":        BuiltinGBHVACKnowledge,
			"mcp_tools":       app.mcp.ToolDefinitions(),
			"commands":        HubCatalog,
			"custom_tools":    app.plugins.List(),
			"calc_sheets":     DefaultCalcSheets(),
			"memories":        app.memory.SearchMemory("", "", 60),
			"skills":          app.memory.ListSkills(),
			"block_total":     len(blocks),
			"mfg_total":       mfgCnt,
			"block_groups":    groups,
			"deepseek_urls": map[string]string{
				"login":    "https://platform.deepseek.com/",
				"api_keys": "https://platform.deepseek.com/api_keys",
				"top_up":   "https://platform.deepseek.com/top_up",
				"usage":    "https://platform.deepseek.com/usage",
			},
			"claude_urls": map[string]string{
				"docs":    "https://code.claude.com/docs/en/quickstart",
				"console": "https://console.anthropic.com/",
				"mcp":     "https://code.claude.com/docs/en/mcp",
			},
		})
	})

	// 2. Multi-CAD Scanner, Custom Path, One-Click Launch & Force Takeover
	mux.HandleFunc("/api/cads", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, map[string]interface{}{"cads": app.cad.ScanInstalledCADs()})
	})
	mux.HandleFunc("/api/cads/add-custom", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ExePath string `json:"exe_path"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		if err := app.cad.AddCustomCADPath(req.ExePath); err != nil {
			writeJSON(w, map[string]interface{}{"ok": false, "error": err.Error()})
			return
		}
		writeJSON(w, map[string]interface{}{"ok": true, "cads": app.cad.ScanInstalledCADs()})
	})
	mux.HandleFunc("/api/cads/launch", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ExePath string `json:"exe_path"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		msg, err := app.cad.LaunchCAD(req.ExePath)
		if err != nil {
			writeJSON(w, map[string]interface{}{"ok": false, "error": err.Error()})
			return
		}
		writeJSON(w, map[string]interface{}{"ok": true, "message": msg})
	})

	// 3. Claude Code Underlying Runtime Configuration, CLI Detection, MCP Registration & Chat
	mux.HandleFunc("/api/claude/config", func(w http.ResponseWriter, r *http.Request) {
		if r.Method == http.MethodPost {
			var req struct {
				RuntimeMode         string `json:"runtime_mode"`
				CLIBinary           string `json:"cli_binary"`
				AnthropicAPIKey     string `json:"anthropic_api_key"`
				AnthropicBaseURL    string `json:"anthropic_base_url"`
				AnthropicModel      string `json:"anthropic_model"`
				PermissionMode      string `json:"permission_mode"`
				AutoConsultDeepSeek *bool  `json:"auto_consult_deepseek"`
				ClearKey            bool   `json:"clear_key"`
			}
			if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
				http.Error(w, err.Error(), http.StatusBadRequest)
				return
			}
			view, err := app.claude.UpdateConfig(
				req.RuntimeMode, req.CLIBinary, req.AnthropicAPIKey,
				req.AnthropicBaseURL, req.AnthropicModel, req.PermissionMode,
				req.AutoConsultDeepSeek, req.ClearKey,
			)
			if err != nil {
				writeJSON(w, map[string]interface{}{"ok": false, "error": err.Error()})
				return
			}
			writeJSON(w, map[string]interface{}{"ok": true, "config": view})
			return
		}
		app.claude.RefreshCLIDetection()
		writeJSON(w, app.claude.ConfigView())
	})
	mux.HandleFunc("/api/claude/test", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, app.claude.TestAnthropicConnection())
	})
	mux.HandleFunc("/api/claude/register-mcp", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, app.claude.RegisterGlobalMCP())
	})
	mux.HandleFunc("/api/claude/chat", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Prompt     string `json:"prompt"`
			TargetHWND uint64 `json:"target_hwnd"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		writeJSON(w, app.claude.ExecuteTurn(req.Prompt, req.TargetHWND))
	})
	mux.HandleFunc("/api/claude/clear", func(w http.ResponseWriter, r *http.Request) {
		app.claude.ClearSession()
		app.agent.ClearHistory()
		writeJSON(w, map[string]interface{}{"ok": true})
	})

	// 3b. DeepSeek API HVAC Expert Knowledge Base (专家库角色，供 Claude Code 提问)
	mux.HandleFunc("/api/deepseek/config", func(w http.ResponseWriter, r *http.Request) {
		if r.Method == http.MethodPost {
			var req struct {
				APIKey   string `json:"api_key"`
				BaseURL  string `json:"base_url"`
				Model    string `json:"model"`
				ClearKey bool   `json:"clear_key"`
			}
			if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
				http.Error(w, err.Error(), http.StatusBadRequest)
				return
			}
			view, err := app.expert.UpdateConfig(req.APIKey, req.BaseURL, req.Model, req.ClearKey)
			_, _ = app.agent.UpdateConfig(req.APIKey, req.BaseURL, req.Model, req.ClearKey)
			app.claude.EnsureClaudeWorkspace()
			if err != nil {
				writeJSON(w, map[string]interface{}{"ok": false, "error": err.Error()})
				return
			}
			writeJSON(w, map[string]interface{}{"ok": true, "config": view})
			return
		}
		writeJSON(w, app.expert.ConfigView())
	})
	mux.HandleFunc("/api/deepseek/test", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, app.expert.TestConnection())
	})
	mux.HandleFunc("/api/expert/ask", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Topic          string `json:"topic"`
			Question       string `json:"question"`
			DrawingContext string `json:"drawing_context"`
			Model          string `json:"model"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		consult := app.expert.Ask(req.Topic, req.Question, req.DrawingContext, req.Model)
		writeJSON(w, map[string]interface{}{"ok": true, "consultation": consult})
	})
	mux.HandleFunc("/api/expert/history", func(w http.ResponseWriter, r *http.Request) {
		q := r.URL.Query().Get("q")
		writeJSON(w, map[string]interface{}{
			"items":    app.expert.ListConsultations(q, 50),
			"gb_codes": SearchGBCodes(q, 8),
		})
	})
	mux.HandleFunc("/api/expert/codes", func(w http.ResponseWriter, r *http.Request) {
		q := r.URL.Query().Get("q")
		writeJSON(w, map[string]interface{}{"codes": SearchGBCodes(q, 12)})
	})
	mux.HandleFunc("/api/open-url", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			URL string `json:"url"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		if !strings.HasPrefix(req.URL, "https://") && !strings.HasPrefix(req.URL, "http://") {
			http.Error(w, "invalid url scheme", http.StatusBadRequest)
			return
		}
		_ = app.cad.OpenExternalURL(req.URL)
		writeJSON(w, map[string]interface{}{"ok": true, "url": req.URL})
	})

	// 4. Legacy Hermes Chat Route (preserved for API compatibility)
	mux.HandleFunc("/api/hermes/chat", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Prompt     string `json:"prompt"`
			TargetHWND uint64 `json:"target_hwnd"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		writeJSON(w, app.agent.Chat(req.Prompt, req.TargetHWND))
	})
	mux.HandleFunc("/api/hermes/clear", func(w http.ResponseWriter, r *http.Request) {
		app.agent.ClearHistory()
		app.claude.ClearSession()
		writeJSON(w, map[string]interface{}{"ok": true})
	})

	// 5. Hermes Local Persistent Memory & Self-Evolving Skills
	mux.HandleFunc("/api/memory", func(w http.ResponseWriter, r *http.Request) {
		if r.Method == http.MethodPost {
			var item HermesMemoryItem
			if err := json.NewDecoder(r.Body).Decode(&item); err != nil {
				http.Error(w, err.Error(), http.StatusBadRequest)
				return
			}
			saved := app.memory.SaveMemory(item)
			writeJSON(w, map[string]interface{}{"ok": true, "item": saved})
			return
		}
		if r.Method == http.MethodDelete {
			id := r.URL.Query().Get("id")
			writeJSON(w, map[string]interface{}{"ok": app.memory.DeleteMemory(id)})
			return
		}
		q := r.URL.Query().Get("q")
		kind := r.URL.Query().Get("kind")
		writeJSON(w, map[string]interface{}{"items": app.memory.SearchMemory(q, kind, 80)})
	})
	mux.HandleFunc("/api/skills", func(w http.ResponseWriter, r *http.Request) {
		if r.Method == http.MethodPost {
			var sk HermesSkill
			if err := json.NewDecoder(r.Body).Decode(&sk); err != nil {
				http.Error(w, err.Error(), http.StatusBadRequest)
				return
			}
			saved := app.memory.SaveSkill(sk)
			writeJSON(w, map[string]interface{}{"ok": true, "skill": saved})
			return
		}
		writeJSON(w, map[string]interface{}{"skills": app.memory.ListSkills()})
	})

	// 6. Custom AI Toolbox (AutoLISP Plugins + Multi-step Recipes)
	mux.HandleFunc("/api/custom-tools", func(w http.ResponseWriter, r *http.Request) {
		switch r.Method {
		case http.MethodPost:
			var tool CustomTool
			if err := json.NewDecoder(r.Body).Decode(&tool); err != nil {
				http.Error(w, err.Error(), http.StatusBadRequest)
				return
			}
			saved, err := app.plugins.SaveCustomTool(tool)
			if err != nil {
				writeJSON(w, map[string]interface{}{"ok": false, "error": err.Error()})
				return
			}
			writeJSON(w, map[string]interface{}{"ok": true, "tool": saved, "tools": app.plugins.List()})
		case http.MethodDelete:
			id := r.URL.Query().Get("id")
			ok := app.plugins.Delete(id)
			writeJSON(w, map[string]interface{}{"ok": ok, "tools": app.plugins.List()})
		default:
			writeJSON(w, map[string]interface{}{"tools": app.plugins.List()})
		}
	})
	mux.HandleFunc("/api/custom-tools/run", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ID         string `json:"id"`
			TargetHWND uint64 `json:"target_hwnd"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		tool, ok := app.plugins.Get(req.ID)
		if !ok {
			writeJSON(w, map[string]interface{}{"ok": false, "error": "未找到自定义插件"})
			return
		}
		if tool.Kind == "lisp" && tool.LispFile != "" {
			lisp := fmt.Sprintf("(load %q)\n(c:%s)\n", filepath.ToSlash(tool.LispFile), tool.CommandCode)
			writeJSON(w, app.cad.ForceTakeoverScript(req.TargetHWND, lisp))
			return
		}
		if len(tool.RecipeSteps) > 0 {
			lisp := CompileStepsToLisp(tool.RecipeSteps)
			writeJSON(w, app.cad.ForceTakeoverScript(req.TargetHWND, lisp))
			return
		}
		writeJSON(w, app.cad.DispatchCommand(req.TargetHWND, tool.CommandCode))
	})

	// 7. CAD Live Operations (Run 227 Commands, Visual Block Insert, Scan, Draw Table, Quick Calc)
	mux.HandleFunc("/api/cad/run-command", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Code       string `json:"code"`
			TargetHWND uint64 `json:"target_hwnd"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		writeJSON(w, app.cad.DispatchCommand(req.TargetHWND, strings.ToUpper(strings.TrimSpace(req.Code))))
	})
	mux.HandleFunc("/api/cad/insert-block", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			RelPath    string  `json:"rel_path"`
			Name       string  `json:"name"`
			X          float64 `json:"x"`
			Y          float64 `json:"y"`
			Scale      float64 `json:"scale"`
			Rot        float64 `json:"rot"`
			TargetHWND uint64  `json:"target_hwnd"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		if req.Scale <= 0 {
			req.Scale = 1.0
		}
		lisp := fmt.Sprintf("(hvac:ai-block %q %.2f %.2f %.3f %.2f)\n", lispEsc(req.RelPath), req.X, req.Y, req.Scale, req.Rot)
		res := app.cad.ForceTakeoverScript(req.TargetHWND, lisp)
		if req.Name != "" {
			app.memory.SaveMemory(HermesMemoryItem{
				Kind:    "drawing",
				Title:   "插入厂家图块: " + req.Name,
				Tags:    []string{"图块插入", req.Name},
				Summary: fmt.Sprintf("路径 %s · 比例 %.2f · %s", req.RelPath, req.Scale, res.Message),
				Content: lisp,
			})
		}
		writeJSON(w, res)
	})
	mux.HandleFunc("/api/cad/scan", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			TargetHWND uint64 `json:"target_hwnd"`
		}
		_ = json.NewDecoder(r.Body).Decode(&req)
		writeJSON(w, app.cad.ScanDrawing(req.TargetHWND))
	})
	mux.HandleFunc("/api/cad/draw-table", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Sheet      CalcSheet `json:"sheet"`
			TargetHWND uint64    `json:"target_hwnd"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		// Compile spreadsheet table into crisp AutoCAD lines + text grid via pure AutoLISP
		var b strings.Builder
		colW := 3200.0
		rowH := 850.0
		ncols := len(req.Sheet.Columns)
		if ncols == 0 {
			writeJSON(w, CADExecResult{OK: false, Message: "表格列为空"})
			return
		}
		totalW := float64(ncols) * colW
		nrows := len(req.Sheet.Rows) + 1
		b.WriteString(fmt.Sprintf("(hvac:ai-text %.2f %.2f 420.0 %q \"H-ANNO\")\n", totalW*0.5, rowH*0.8, lispEsc(req.Sheet.Title)))
		for rIdx := 0; rIdx <= nrows; rIdx++ {
			y := -float64(rIdx) * rowH
			b.WriteString(fmt.Sprintf("(hvac:ai-line 0.0 %.2f %.2f %.2f \"H-ANNO\")\n", y, totalW, y))
		}
		for cIdx := 0; cIdx <= ncols; cIdx++ {
			x := float64(cIdx) * colW
			b.WriteString(fmt.Sprintf("(hvac:ai-line %.2f 0.0 %.2f %.2f \"H-ANNO\")\n", x, x, -float64(nrows)*rowH))
		}
		for cIdx, col := range req.Sheet.Columns {
			cx := (float64(cIdx) + 0.5) * colW
			b.WriteString(fmt.Sprintf("(hvac:ai-text %.2f %.2f 220.0 %q \"H-ANNO\")\n", cx, -rowH*0.5, lispEsc(col.Label)))
		}
		for rIdx, row := range req.Sheet.Rows {
			cy := -(float64(rIdx)+1.5)*rowH
			for cIdx, col := range req.Sheet.Columns {
				cx := (float64(cIdx) + 0.5) * colW
				val := fmt.Sprint(row[col.Key])
				if val == "<nil>" {
					val = ""
				}
				b.WriteString(fmt.Sprintf("(hvac:ai-text %.2f %.2f 200.0 %q \"H-ANNO\")\n", cx, cy, lispEsc(val)))
			}
		}
		writeJSON(w, app.cad.ForceTakeoverScript(req.TargetHWND, b.String()))
	})

	// 8. Visual Manufacturer Block Gallery Search API (712 Audited DXFs + Real Vector SVG Thumbnails)
	mux.HandleFunc("/api/blocks", func(w http.ResponseWriter, r *http.Request) {
		q := strings.ToLower(strings.TrimSpace(r.URL.Query().Get("q")))
		group := strings.TrimSpace(r.URL.Query().Get("group"))
		mfgOnly := r.URL.Query().Get("mfg") == "1"
		all := app.GetBlocks()
		mfgHits := make([]BlockCatalogItem, 0, 80)
		gbHits := make([]BlockCatalogItem, 0, 80)
		for _, it := range all {
			if mfgOnly && !it.IsMfg {
				continue
			}
			if group != "" && group != "全部" && it.UIGroup != group {
				continue
			}
			if q != "" {
				hay := strings.ToLower(it.Name + " " + it.Brand + " " + it.Category + " " + it.Desc + " " + it.UIGroup)
				if !strings.Contains(hay, q) {
					continue
				}
			}
			if it.IsMfg {
				mfgHits = append(mfgHits, it)
			} else {
				gbHits = append(gbHits, it)
			}
		}
		filtered := append(mfgHits, gbHits...)
		total := len(filtered)
		if len(filtered) > 120 {
			filtered = filtered[:120]
		}
		writeJSON(w, map[string]interface{}{"total": total, "items": filtered})
	})

	// 9. Configurable Calculation Sheets + Real OpenXML .xlsx Export + Quick Eng Calc
	mux.HandleFunc("/api/calc-sheets", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, map[string]interface{}{"sheets": DefaultCalcSheets()})
	})
	mux.HandleFunc("/api/calc-sheets/export-xlsx", func(w http.ResponseWriter, r *http.Request) {
		var sheet CalcSheet
		if err := json.NewDecoder(r.Body).Decode(&sheet); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		raw, err := BuildXLSXBytes(sheet)
		if err != nil {
			http.Error(w, err.Error(), http.StatusInternalServerError)
			return
		}
		// Also archive a copy in outputs/
		savedPath, _ := SaveCalcWorkbook(app.memory.OutputsDir(), sheet)
		if savedPath != "" {
			app.memory.SaveMemory(HermesMemoryItem{
				Kind:      "calc",
				Title:     "导出计算表: " + sheet.Title,
				Tags:      []string{"Excel", "工程计算"},
				Summary:   fmt.Sprintf("已导出带公式 Excel 工作簿 (%d行)", len(sheet.Rows)),
				Artifacts: []string{savedPath},
			})
		}
		w.Header().Set("Content-Type", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
		w.Header().Set("Content-Disposition", `attachment; filename="GeekLab_HVAC_Calc.xlsx"`)
		_, _ = w.Write(raw)
	})
	mux.HandleFunc("/api/quick-calc", func(w http.ResponseWriter, r *http.Request) {
		var args map[string]interface{}
		if err := json.NewDecoder(r.Body).Decode(&args); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		writeJSON(w, RunHVACEngCalc(args))
	})

	// 10. Serve Generated Hermes Output Artifacts (.xlsx / .html / .svg / .md)
	mux.HandleFunc("/api/outputs/", func(w http.ResponseWriter, r *http.Request) {
		fname := filepath.Base(strings.TrimPrefix(r.URL.Path, "/api/outputs/"))
		if fname == "" || fname == "." || strings.Contains(fname, "..") {
			http.NotFound(w, r)
			return
		}
		full := filepath.Join(app.memory.OutputsDir(), fname)
		http.ServeFile(w, r, full)
	})

	// 11. Online Version Check, One-Click Feedback Diagnostic Export & Linked Studio Launch
	mux.HandleFunc("/api/version-check", func(w http.ResponseWriter, r *http.Request) {
		client := &http.Client{Timeout: 6 * time.Second}
		req, _ := http.NewRequest("GET", fmt.Sprintf("https://api.github.com/repos/%s/%s/releases/latest", RepoOwner, RepoName), nil)
		req.Header.Set("User-Agent", "GeekLab-HVAC-Hub/"+HubVersion)
		resp, err := client.Do(req)
		if err != nil {
			writeJSON(w, map[string]interface{}{"ok": false, "current": HubVersion, "message": "离线状态或无法访问 GitHub: " + err.Error()})
			return
		}
		defer resp.Body.Close()
		raw, _ := io.ReadAll(resp.Body)
		var rel struct {
			TagName string `json:"tag_name"`
			HTMLURL string `json:"html_url"`
			Name    string `json:"name"`
		}
		_ = json.Unmarshal(raw, &rel)
		writeJSON(w, map[string]interface{}{
			"ok":          resp.StatusCode == 200,
			"current":     "v" + HubVersion,
			"latest":      rel.TagName,
			"release_url": rel.HTMLURL,
			"title":       rel.Name,
		})
	})
	mux.HandleFunc("/api/feedback/export-diag", func(w http.ResponseWriter, r *http.Request) {
		diag := map[string]interface{}{
			"product":         "GeekLab 暖通社 CAD 智能设计辅助插件",
			"version":         HubVersion,
			"author":          AuthorName,
			"os":              runtime.GOOS,
			"arch":            runtime.GOARCH,
			"timestamp":       time.Now().Format(time.RFC3339),
			"cads":            app.cad.ScanInstalledCADs(),
			"claude_code":     app.claude.ConfigView(), // Never contains raw API key!
			"deepseek_expert": app.expert.ConfigView(), // Never contains raw API key!
			"expert_consults": len(app.expert.ListConsultations("", 500)),
			"custom_tools":    len(app.plugins.List()),
			"memories":        len(app.memory.SearchMemory("", "", 500)),
			"blocks":          len(app.GetBlocks()),
		}
		raw, _ := json.MarshalIndent(diag, "", "  ")
		fname := fmt.Sprintf("GeekLab_Diag_%s.json", time.Now().Format("20060102_150405"))
		_ = os.WriteFile(filepath.Join(app.memory.OutputsDir(), fname), raw, 0o644)
		writeJSON(w, map[string]interface{}{
			"ok":           true,
			"file":         fname,
			"download_url": "/api/outputs/" + fname,
			"message":      "已导出脱敏诊断报告（已自动隐藏 API 密钥），可微信发给彭工快速定位问题。",
		})
	})
	mux.HandleFunc("/api/launch-studio", func(w http.ResponseWriter, r *http.Request) {
		msg, err := app.cad.LaunchStudio()
		if err != nil {
			writeJSON(w, map[string]interface{}{"ok": false, "error": err.Error()})
			return
		}
		writeJSON(w, map[string]interface{}{"ok": true, "message": msg})
	})

	return mux
}

func main() {
	portFlag := flag.Int("port", 0, "HTTP port (0 = auto pick free localhost port)")
	noWindow := flag.Bool("no-window", false, "Do not auto-open native desktop app window")
	mcpServer := flag.Bool("mcp-server", false, "Run headless JSON-RPC 2.0 MCP stdio server for Claude Code CLI")
	flag.Parse()

	if *mcpServer {
		RunMCPServerStdio()
		return
	}

	app := NewHubApp("", "", nil)
	mux := newHubMux(app)

	addr := fmt.Sprintf("127.0.0.1:%d", *portFlag)
	ln, err := net.Listen("tcp", addr)
	if err != nil {
		log.Fatalf("Unable to listen on %s: %v", addr, err)
	}
	url := fmt.Sprintf("http://%s/", ln.Addr().String())
	fmt.Println("================================================================")
	fmt.Printf("  GeekLab 暖通社 v%s — Claude Code 底层 CAD 平台 × DeepSeek 专家库 (作者: %s)\n", HubVersion, AuthorName)
	fmt.Printf("  本地应用地址: %s\n", url)
	fmt.Println("================================================================")
	if !*noWindow {
		go func() {
			time.Sleep(250 * time.Millisecond)
			openDesktopAppWindow(url)
		}()
	}
	if err := http.Serve(ln, mux); err != nil {
		log.Fatal(err)
	}
}
