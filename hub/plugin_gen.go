package main

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"time"
)

// PluginManager manages AI-generated pure AutoLISP CAD plugins AND declarative multi-step
// CAD recipes (GeekLab.Tool/1 style), statically validates safety/parentheses, persists them
// to %APPDATA%\GeekLabHVAC\custom_plugins\, and exposes them as visual icon tiles in the Custom Toolbox.
type PluginManager struct {
	mu       sync.RWMutex
	baseDir  string
	tools    []CustomTool
}

var (
	cmdCodeRe      = regexp.MustCompile(`^[A-Z][A-Z0-9_]{1,23}$`)
	defunCmdRe     = regexp.MustCompile(`(?i)\(\s*defun\s+c:([A-Za-z][A-Za-z0-9_]*)\b`)
	forbiddenLisp  = []string{"vl-load-com", "vlax-", "vla-", "vlr-", "startapp", "dos_", "(sh ", "(shell "}
)

func NewPluginManager(baseDir string) *PluginManager {
	if baseDir == "" {
		baseDir = filepath.Join(defaultDataDir(), "custom_plugins")
	}
	_ = os.MkdirAll(baseDir, 0o755)
	pm := &PluginManager{baseDir: baseDir}
	pm.load()
	pm.seedDefaults()
	return pm
}

func (pm *PluginManager) BaseDir() string {
	return pm.baseDir
}

func (pm *PluginManager) load() {
	if raw, err := os.ReadFile(filepath.Join(pm.baseDir, "custom_tools.json")); err == nil {
		_ = json.Unmarshal(raw, &pm.tools)
	}
}

func (pm *PluginManager) Reload() {
	pm.mu.Lock()
	defer pm.mu.Unlock()
	pm.load()
}

func (pm *PluginManager) saveLocked() {
	if raw, err := json.MarshalIndent(pm.tools, "", "  "); err == nil {
		_ = os.WriteFile(filepath.Join(pm.baseDir, "custom_tools.json"), raw, 0o644)
	}
}

func (pm *PluginManager) seedDefaults() {
	if len(pm.tools) > 0 {
		return
	}
	now := time.Now().Format("2006-01-02 15:04")
	pm.tools = []CustomTool{
		{
			ID:          "tool-recipe-supply-grid",
			Kind:        "recipe",
			Name:        "双排送风口 + 主风管一键布置",
			CommandCode: "GL_SUPPLY6",
			Category:    "AI 配方",
			Icon:        "Grid2x2",
			Color:       "teal",
			Description: "一键绘制 2×3 方形散流器阵列、6m 双线送风主干管与风管规格文字标注（可编辑参数）",
			RecipeSteps: []ToolStep{
				{Type: "grid", X: 0, Y: 0, Rows: 2, Cols: 3, SX: 3000, SY: 2600, W: 600, H: 600, Layer: "H-EQUIP"},
				{Type: "duct", X: -600, Y: 1300, X2: 6800, Y2: 1300, W: 500, Layer: "H-DUCT-SF", Text: "SA 500x320"},
			},
			CreatedBy: "hermes_ai",
			CreatedAt: now,
		},
		{
			ID:          "tool-recipe-chiller-bay",
			Kind:        "recipe",
			Name:        "标准制冷机房双冷机框架",
			CommandCode: "GL_PLANT2",
			Category:    "机房配方",
			Icon:        "Cpu",
			Color:       "blue",
			Description: "一键绘制 18×11m 制冷机房边界、双台冷机基础占位、冷冻供回水总管与机房标题",
			RecipeSteps: []ToolStep{
				{Type: "room", X: 0, Y: 0, X2: 18000, Y2: 11000, Text: "制冷机房 (198 m2)"},
				{Type: "rect", X: 2200, Y: 2200, W: 4200, H: 1800, Layer: "H-EQUIP"},
				{Type: "label", X: 4300, Y: 3100, H: 260, Text: "CH-1 离心冷水机组 1400kW"},
				{Type: "rect", X: 2200, Y: 6200, W: 4200, H: 1800, Layer: "H-EQUIP"},
				{Type: "label", X: 4300, Y: 7100, H: 260, Text: "CH-2 离心冷水机组 1400kW"},
				{Type: "pipe", X: 6400, Y: 3600, X2: 15800, Y2: 3600, Layer: "H-PIPE-LDG", Text: "CHWS DN250"},
				{Type: "pipe", X: 6400, Y: 6800, X2: 15800, Y2: 6800, Layer: "H-PIPE-LDH", Text: "CHWR DN250"},
			},
			CreatedBy: "hermes_ai",
			CreatedAt: now,
		},
	}
	pm.saveLocked()
}

// ValidatePureAutoLISP checks parenthesis/quote balance, verifies (defun c:<CMD> exists,
// and blocks ActiveX/COM/shell calls so AI-generated plugins stay 100% universal & safe.
func ValidatePureAutoLISP(code string) (string, error) {
	trimmed := strings.TrimSpace(code)
	if trimmed == "" {
		return "", fmt.Errorf("AutoLISP 代码为空")
	}
	depth := 0
	inStr := false
	escaped := false
	inComment := false
	var codeLower strings.Builder

	for i := 0; i < len(trimmed); i++ {
		ch := trimmed[i]
		if inComment {
			if ch == '\n' {
				inComment = false
			}
			continue
		}
		if inStr {
			if escaped {
				escaped = false
				continue
			}
			if ch == '\\' {
				escaped = true
				continue
			}
			if ch == '"' {
				inStr = false
			}
			continue
		}
		if ch == ';' {
			inComment = true
			continue
		}
		if ch == '"' {
			inStr = true
			continue
		}
		if ch == '(' {
			depth++
		} else if ch == ')' {
			depth--
			if depth < 0 {
				return "", fmt.Errorf("AutoLISP 括号不匹配：多余右括号")
			}
		}
		if ch >= 'A' && ch <= 'Z' {
			codeLower.WriteByte(ch + 32)
		} else {
			codeLower.WriteByte(ch)
		}
	}
	if inStr {
		return "", fmt.Errorf("AutoLISP 字符串引号未闭合")
	}
	if depth != 0 {
		return "", fmt.Errorf("AutoLISP 括号不平衡 (剩余深度 %d)", depth)
	}
	lower := codeLower.String()
	for _, bad := range forbiddenLisp {
		if strings.Contains(lower, bad) {
			return "", fmt.Errorf("检测到不兼容或不安全调用 %q（为保证全版本 CAD 与安全，禁止 ActiveX/vl-*/系统命令）", bad)
		}
	}
	m := defunCmdRe.FindStringSubmatch(trimmed)
	if len(m) < 2 {
		return "", fmt.Errorf("未检测到有效命令入口 (defun c:<命令名> ...)")
	}
	return strings.ToUpper(m[1]), nil
}

func (pm *PluginManager) List() []CustomTool {
	pm.mu.RLock()
	defer pm.mu.RUnlock()
	cp := make([]CustomTool, len(pm.tools))
	copy(cp, pm.tools)
	return cp
}

func (pm *PluginManager) Get(id string) (CustomTool, bool) {
	pm.mu.RLock()
	defer pm.mu.RUnlock()
	for _, t := range pm.tools {
		if t.ID == id || strings.EqualFold(t.CommandCode, id) {
			return t, true
		}
	}
	return CustomTool{}, false
}

func (pm *PluginManager) CreateLispPlugin(name, cmdCode, desc, icon, color, lispCode, createdBy string) (CustomTool, error) {
	detectedCmd, err := ValidatePureAutoLISP(lispCode)
	if err != nil {
		return CustomTool{}, err
	}
	if cmdCode == "" {
		cmdCode = detectedCmd
	}
	cmdCode = strings.ToUpper(strings.TrimSpace(cmdCode))
	if !cmdCodeRe.MatchString(cmdCode) {
		cmdCode = detectedCmd
	}
	if name == "" {
		name = "AI 插件 " + cmdCode
	}
	if icon == "" {
		icon = "Sparkles"
	}
	if color == "" {
		color = "purple"
	}
	if createdBy == "" {
		createdBy = "hermes_ai"
	}

	lspFile := filepath.Join(pm.baseDir, strings.ToLower(cmdCode)+".lsp")
	header := fmt.Sprintf(";;; GeekLab 暖通社 Hermes AI 自动生成纯标准 AutoLISP 插件\n;;; 名称: %s | 命令: %s | 时间: %s\n\n",
		name, cmdCode, time.Now().Format("2006-01-02 15:04:05"))
	if err := os.WriteFile(lspFile, []byte(header+strings.TrimSpace(lispCode)+"\n(princ)\n"), 0o644); err != nil {
		return CustomTool{}, err
	}

	tool := CustomTool{
		ID:          fmt.Sprintf("lisp-%s", strings.ToLower(cmdCode)),
		Kind:        "lisp",
		Name:        name,
		CommandCode: cmdCode,
		Category:    "AI 自创插件",
		Icon:        icon,
		Color:       color,
		Description: desc,
		LispCode:    strings.TrimSpace(lispCode),
		LispFile:    lspFile,
		CreatedBy:   createdBy,
		CreatedAt:   time.Now().Format("2006-01-02 15:04"),
	}

	pm.mu.Lock()
	defer pm.mu.Unlock()
	replaced := false
	for i := range pm.tools {
		if pm.tools[i].ID == tool.ID || strings.EqualFold(pm.tools[i].CommandCode, tool.CommandCode) {
			pm.tools[i] = tool
			replaced = true
			break
		}
	}
	if !replaced {
		pm.tools = append([]CustomTool{tool}, pm.tools...)
	}
	pm.saveLocked()
	return tool, nil
}

func (pm *PluginManager) SaveCustomTool(tool CustomTool) (CustomTool, error) {
	if tool.Kind == "lisp" {
		return pm.CreateLispPlugin(tool.Name, tool.CommandCode, tool.Description, tool.Icon, tool.Color, tool.LispCode, tool.CreatedBy)
	}
	if strings.TrimSpace(tool.Name) == "" {
		return CustomTool{}, fmt.Errorf("工具名称不能为空")
	}
	if tool.ID == "" {
		tool.ID = fmt.Sprintf("tool-%d", time.Now().UnixNano()/1e6)
	}
	if tool.Kind == "" {
		tool.Kind = "recipe"
	}
	if tool.Icon == "" {
		tool.Icon = "Puzzle"
	}
	if tool.Color == "" {
		tool.Color = "blue"
	}
	if tool.CommandCode == "" {
		tool.CommandCode = fmt.Sprintf("GL_U%d", time.Now().Unix()%10000)
	}
	tool.CreatedAt = time.Now().Format("2006-01-02 15:04")

	pm.mu.Lock()
	defer pm.mu.Unlock()
	replaced := false
	for i := range pm.tools {
		if pm.tools[i].ID == tool.ID {
			pm.tools[i] = tool
			replaced = true
			break
		}
	}
	if !replaced {
		pm.tools = append([]CustomTool{tool}, pm.tools...)
	}
	pm.saveLocked()
	return tool, nil
}

func (pm *PluginManager) Delete(id string) bool {
	pm.mu.Lock()
	defer pm.mu.Unlock()
	out := make([]CustomTool, 0, len(pm.tools))
	removed := false
	for _, t := range pm.tools {
		if t.ID == id {
			removed = true
			if t.LispFile != "" {
				_ = os.Remove(t.LispFile)
			}
			continue
		}
		out = append(out, t)
	}
	if removed {
		pm.tools = out
		pm.saveLocked()
	}
	return removed
}

func lispEsc(s string) string {
	s = strings.ReplaceAll(s, "\\", "\\\\")
	s = strings.ReplaceAll(s, "\"", "\\\"")
	s = strings.ReplaceAll(s, "\r", "")
	s = strings.ReplaceAll(s, "\n", " ")
	return s
}

// CompileStepsToLisp compiles declarative CAD ToolSteps (including GeekLab.Tool/1 primitives)
// into pure AutoLISP calls against 24_deepseek_cad_agent.lsp's hvac:ai-* drawing engine.
func CompileStepsToLisp(steps []ToolStep) string {
	var b strings.Builder
	for _, s := range steps {
		lay := s.Layer
		switch strings.ToLower(strings.TrimSpace(s.Type)) {
		case "room":
			x2, y2 := s.X2, s.Y2
			if x2 == 0 && s.W > 0 {
				x2 = s.X + s.W
			}
			if y2 == 0 && s.H > 0 {
				y2 = s.Y + s.H
			}
			b.WriteString(fmt.Sprintf("(hvac:ai-room %.2f %.2f %.2f %.2f %q)\n", s.X, s.Y, x2, y2, lispEsc(s.Text)))
		case "duct":
			w := s.W
			if w <= 0 {
				w = 400
			}
			if lay == "" {
				lay = "H-DUCT-SF"
			}
			b.WriteString(fmt.Sprintf("(hvac:ai-duct %.2f %.2f %.2f %.2f %.2f %q %q)\n", s.X, s.Y, s.X2, s.Y2, w, lay, lispEsc(s.Text)))
		case "pipe":
			if lay == "" {
				lay = "H-PIPE-LDG"
			}
			b.WriteString(fmt.Sprintf("(hvac:ai-pipe %.2f %.2f %.2f %.2f %q %q)\n", s.X, s.Y, s.X2, s.Y2, lay, lispEsc(s.Text)))
		case "line":
			if lay == "" {
				lay = "H-EQUIP"
			}
			b.WriteString(fmt.Sprintf("(hvac:ai-line %.2f %.2f %.2f %.2f %q)\n", s.X, s.Y, s.X2, s.Y2, lay))
		case "rect":
			if lay == "" {
				lay = "H-EQUIP"
			}
			x2, y2 := s.X+s.W, s.Y+s.H
			if s.W == 0 && s.X2 != 0 {
				x2 = s.X2
			}
			if s.H == 0 && s.Y2 != 0 {
				y2 = s.Y2
			}
			b.WriteString(fmt.Sprintf("(hvac:ai-rect %.2f %.2f %.2f %.2f %q)\n", s.X, s.Y, x2, y2, lay))
		case "circle":
			if lay == "" {
				lay = "H-EQUIP"
			}
			r := s.R
			if r <= 0 {
				r = 250
			}
			b.WriteString(fmt.Sprintf("(hvac:ai-circle %.2f %.2f %.2f %q)\n", s.X, s.Y, r, lay))
		case "label", "text":
			if lay == "" {
				lay = "H-ANNO"
			}
			h := s.H
			if h <= 0 {
				h = 220
			}
			b.WriteString(fmt.Sprintf("(hvac:ai-text %.2f %.2f %.2f %q %q)\n", s.X, s.Y, h, lispEsc(s.Text), lay))
		case "diffuser":
			if lay == "" {
				lay = "H-EQUIP"
			}
			w, h := s.W, s.H
			if w <= 0 {
				w = 600
			}
			if h <= 0 {
				h = w
			}
			hw, hh := w*0.5, h*0.5
			b.WriteString(fmt.Sprintf("(hvac:ai-rect %.2f %.2f %.2f %.2f %q)\n", s.X-hw, s.Y-hh, s.X+hw, s.Y+hh, lay))
			b.WriteString(fmt.Sprintf("(hvac:ai-line %.2f %.2f %.2f %.2f %q)\n", s.X-hw, s.Y-hh, s.X+hw, s.Y+hh, lay))
			b.WriteString(fmt.Sprintf("(hvac:ai-line %.2f %.2f %.2f %.2f %q)\n", s.X-hw, s.Y+hh, s.X+hw, s.Y-hh, lay))
		case "grille":
			if lay == "" {
				lay = "H-DUCT-HF"
			}
			w, h := s.W, s.H
			if w <= 0 {
				w = 800
			}
			if h <= 0 {
				h = 300
			}
			hw, hh := w*0.5, h*0.5
			b.WriteString(fmt.Sprintf("(hvac:ai-rect %.2f %.2f %.2f %.2f %q)\n", s.X-hw, s.Y-hh, s.X+hw, s.Y+hh, lay))
			b.WriteString(fmt.Sprintf("(hvac:ai-line %.2f %.2f %.2f %.2f %q)\n", s.X-hw, s.Y, s.X+hw, s.Y, lay))
		case "grid":
			if lay == "" {
				lay = "H-EQUIP"
			}
			rows, cols := s.Rows, s.Cols
			if rows <= 0 {
				rows = 2
			}
			if cols <= 0 {
				cols = 2
			}
			if rows*cols > 200 {
				rows, cols = 10, 10
			}
			w, h := s.W, s.H
			if w <= 0 {
				w = 600
			}
			if h <= 0 {
				h = w
			}
			sx, sy := s.SX, s.SY
			if sx <= 0 {
				sx = 3000
			}
			if sy <= 0 {
				sy = 2600
			}
			hw, hh := w*0.5, h*0.5
			for r := 0; r < rows; r++ {
				for c := 0; c < cols; c++ {
					cx := s.X + float64(c)*sx
					cy := s.Y + float64(r)*sy
					b.WriteString(fmt.Sprintf("(hvac:ai-rect %.2f %.2f %.2f %.2f %q)\n", cx-hw, cy-hh, cx+hw, cy+hh, lay))
					b.WriteString(fmt.Sprintf("(hvac:ai-line %.2f %.2f %.2f %.2f %q)\n", cx-hw, cy-hh, cx+hw, cy+hh, lay))
					b.WriteString(fmt.Sprintf("(hvac:ai-line %.2f %.2f %.2f %.2f %q)\n", cx-hw, cy+hh, cx+hw, cy-hh, lay))
				}
			}
		case "block":
			sc := s.Scale
			if sc <= 0 {
				sc = 1.0
			}
			b.WriteString(fmt.Sprintf("(hvac:ai-block %q %.2f %.2f %.3f %.2f)\n", lispEsc(s.Name), s.X, s.Y, sc, s.Rot))
		}
	}
	return b.String()
}
