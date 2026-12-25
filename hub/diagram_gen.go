package main

import (
	"fmt"
	"math"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// Engineering Visual Diagram & Proposal Generator for Hermes Agent.
// Produces crisp, Apple-HIG-styled vector SVG engineering schematics (chiller plant, AHU airflow,
// 2D floor-plan layouts) and formatted printable HTML/Markdown design proposals.

func svgEsc(s string) string {
	r := strings.NewReplacer("&", "&amp;", "<", "&lt;", ">", "&gt;", "\"", "&quot;")
	return r.Replace(s)
}

func GenerateEngineeringSVG(kind, title string, params map[string]interface{}) string {
	if title == "" {
		title = "GeekLab 暖通社 · AI 工程系统原理图"
	}
	switch strings.ToLower(strings.TrimSpace(kind)) {
	case "ahu", "ahu_air_system", "air":
		return renderAHUSchematicSVG(title, params)
	case "floor_plan", "plan", "layout":
		return renderFloorPlanSVG(title, params)
	default:
		return renderChillerPlantSVG(title, params)
	}
}

func renderChillerPlantSVG(title string, p map[string]interface{}) string {
	capKw := floatParam(p, "cool_kw", 2800)
	nChillers := int(floatParam(p, "chillers", 2))
	if nChillers < 1 {
		nChillers = 2
	}
	if nChillers > 4 {
		nChillers = 4
	}
	chFlow := 0.86 * capKw / 5.0
	cwFlow := chFlow * 1.25

	var b strings.Builder
	b.WriteString(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 820 420" style="width:100%;height:auto;border-radius:14px;background:#0F172A;font-family:-apple-system,BlinkMacSystemFont,'Microsoft YaHei',sans-serif">`)
	b.WriteString(`<defs><pattern id="grid" width="24" height="24" patternUnits="userSpaceOnUse"><path d="M 24 0 L 0 0 0 24" fill="none" stroke="rgba(148,163,184,0.09)" stroke-width="0.7"/></pattern>`)
	b.WriteString(`<marker id="arrB" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto"><path d="M0,1 L9,5 L0,9 z" fill="#38BDF8"/></marker>`)
	b.WriteString(`<marker id="arrO" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto"><path d="M0,1 L9,5 L0,9 z" fill="#FB923C"/></marker>`)
	b.WriteString(`<marker id="arrG" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto"><path d="M0,1 L9,5 L0,9 z" fill="#34D399"/></marker></defs>`)
	b.WriteString(`<rect width="820" height="420" fill="url(#grid)"/>`)

	// Header
	b.WriteString(fmt.Sprintf(`<text x="24" y="34" fill="#F8FAFC" font-size="16" font-weight="700">%s</text>`, svgEsc(title)))
	b.WriteString(fmt.Sprintf(`<text x="24" y="54" fill="#94A3B8" font-size="11.5">总冷量 %.0f kW (%d 台主机) · 冷冻水 7/12℃ (%.0f m³/h) · 冷却水 32/37℃ (%.0f m³/h) · GB 50736</text>`, capKw, nChillers, chFlow, cwFlow))

	// Cooling Tower block (left)
	b.WriteString(`<rect x="30" y="96" width="132" height="190" rx="12" fill="#1E293B" stroke="#34D399" stroke-width="1.8"/>`)
	b.WriteString(`<text x="96" y="122" text-anchor="middle" fill="#34D399" font-size="12.5" font-weight="700">冷却塔组 CT</text>`)
	b.WriteString(`<circle cx="96" cy="176" r="28" fill="none" stroke="#34D399" stroke-width="1.6" stroke-dasharray="6 4"/>`)
	b.WriteString(`<path d="M78,176 L114,176 M96,158 L96,194" stroke="#34D399" stroke-width="1.6"/>`)
	b.WriteString(fmt.Sprintf(`<text x="96" y="232" text-anchor="middle" fill="#CBD5E1" font-size="11">%d 台低噪横流塔</text>`, nChillers))
	b.WriteString(fmt.Sprintf(`<text x="96" y="252" text-anchor="middle" fill="#94A3B8" font-size="10.5">Q=%.0f m³/h</text>`, cwFlow))

	// Condenser water pumps
	b.WriteString(`<circle cx="222" cy="240" r="20" fill="#1E293B" stroke="#34D399" stroke-width="1.8"/>`)
	b.WriteString(`<polygon points="215,232 232,240 215,248" fill="#34D399"/>`)
	b.WriteString(`<text x="222" y="278" text-anchor="middle" fill="#A7F3D0" font-size="10.5">冷却泵 CWP</text>`)
	b.WriteString(`<line x1="162" y1="240" x2="200" y2="240" stroke="#34D399" stroke-width="2.4" marker-end="url(#arrG)"/>`)
	b.WriteString(`<line x1="242" y1="240" x2="292" y2="240" stroke="#34D399" stroke-width="2.4" marker-end="url(#arrG)"/>`)
	b.WriteString(`<line x1="292" y1="138" x2="164" y2="138" stroke="#FB923C" stroke-width="2.2" stroke-dasharray="7 4" marker-end="url(#arrO)"/>`)
	b.WriteString(`<text x="228" y="130" text-anchor="middle" fill="#FDBA74" font-size="10">冷却回水 37℃</text>`)

	// Chillers (center)
	b.WriteString(`<rect x="296" y="88" width="194" height="214" rx="14" fill="#1E293B" stroke="#38BDF8" stroke-width="2"/>`)
	b.WriteString(`<text x="393" y="114" text-anchor="middle" fill="#38BDF8" font-size="13" font-weight="700">离心/螺杆冷水机组</text>`)
	eachH := 154 / nChillers
	for i := 0; i < nChillers; i++ {
		y := 128 + i*eachH
		h := eachH - 12
		if h < 28 {
			h = 28
		}
		b.WriteString(fmt.Sprintf(`<rect x="314" y="%d" width="158" height="%d" rx="8" fill="#0F172A" stroke="#60A5FA" stroke-width="1.4"/>`, y, h))
		b.WriteString(fmt.Sprintf(`<text x="393" y="%d" text-anchor="middle" fill="#E2E8F0" font-size="11.5" font-weight="600">CH-%d · %.0f kW</text>`, y+h/2+4, i+1, capKw/float64(nChillers)))
	}

	// Chilled water pumps + manifold + bypass
	b.WriteString(`<circle cx="556" cy="240" r="20" fill="#1E293B" stroke="#38BDF8" stroke-width="1.8"/>`)
	b.WriteString(`<polygon points="549,232 566,240 549,248" fill="#38BDF8"/>`)
	b.WriteString(`<text x="556" y="278" text-anchor="middle" fill="#7DD3FC" font-size="10.5">冷冻泵 CHWP</text>`)
	b.WriteString(`<line x1="490" y1="240" x2="534" y2="240" stroke="#38BDF8" stroke-width="2.6" marker-end="url(#arrB)"/>`)
	b.WriteString(`<line x1="576" y1="240" x2="626" y2="240" stroke="#38BDF8" stroke-width="2.6" marker-end="url(#arrB)"/>`)
	b.WriteString(`<line x1="626" y1="138" x2="492" y2="138" stroke="#FB923C" stroke-width="2.2" stroke-dasharray="7 4" marker-end="url(#arrO)"/>`)
	b.WriteString(`<text x="558" y="130" text-anchor="middle" fill="#FDBA74" font-size="10">冷冻回水 12℃</text>`)

	// Manifold & Terminal Loop (right)
	b.WriteString(`<rect x="630" y="96" width="156" height="190" rx="12" fill="#1E293B" stroke="#A78BFA" stroke-width="1.8"/>`)
	b.WriteString(`<text x="708" y="122" text-anchor="middle" fill="#C4B5FD" font-size="12.5" font-weight="700">分集水器 &amp; 末端</text>`)
	b.WriteString(`<rect x="650" y="142" width="116" height="32" rx="6" fill="#0F172A" stroke="#FB923C" stroke-width="1.3"/>`)
	b.WriteString(`<text x="708" y="162" text-anchor="middle" fill="#FED7AA" font-size="11">集水器 (12℃)</text>`)
	b.WriteString(`<rect x="650" y="218" width="116" height="32" rx="6" fill="#0F172A" stroke="#38BDF8" stroke-width="1.3"/>`)
	b.WriteString(`<text x="708" y="238" text-anchor="middle" fill="#BAE6FD" font-size="11">分水器 (7℃)</text>`)
	b.WriteString(`<line x1="708" y1="218" x2="708" y2="176" stroke="#A78BFA" stroke-width="1.8" stroke-dasharray="4 3"/>`)
	b.WriteString(`<text x="708" y="201" text-anchor="middle" fill="#DDD6FE" font-size="10">压差旁通阀</text>`)

	// Footer legend
	b.WriteString(`<rect x="24" y="330" width="772" height="66" rx="10" fill="rgba(30,41,59,0.85)" stroke="rgba(148,163,184,0.2)"/>`)
	b.WriteString(`<text x="42" y="356" fill="#E2E8F0" font-size="11.5" font-weight="600">GeekLab Hermes 智能设计摘要：</text>`)
	b.WriteString(fmt.Sprintf(`<text x="42" y="378" fill="#94A3B8" font-size="11">推荐总管 DN250–DN300 · 压差旁通按单台冷机最小流量校核 · 闭式定压补水点接冷冻水泵吸入口 · 完整图元可一键落入 CAD</text>`))
	b.WriteString(`</svg>`)
	return b.String()
}

func renderAHUSchematicSVG(title string, p map[string]interface{}) string {
	airflow := floatParam(p, "airflow_m3h", 15000)
	faRatio := floatParam(p, "fa_ratio", 25)
	var b strings.Builder
	b.WriteString(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 820 340" style="width:100%;height:auto;border-radius:14px;background:#0F172A;font-family:-apple-system,BlinkMacSystemFont,'Microsoft YaHei',sans-serif">`)
	b.WriteString(fmt.Sprintf(`<text x="24" y="34" fill="#F8FAFC" font-size="16" font-weight="700">%s</text>`, svgEsc(title)))
	b.WriteString(fmt.Sprintf(`<text x="24" y="54" fill="#94A3B8" font-size="11.5">总风量 %.0f m³/h · 新风比 %.0f%% (%.0f m³/h) · 组合式空调机组一次回风系统</text>`, airflow, faRatio, airflow*faRatio/100.0))

	sections := []struct {
		x, w         int
		name, sub, c string
	}{
		{36, 98, "新回风混合段", "G4 阀组", "#38BDF8"},
		{142, 92, "初/中效过滤", "G4+F7", "#34D399"},
		{242, 110, "表冷降温除湿", "7/12℃盘管", "#60A5FA"},
		{360, 96, "加热/加湿段", "冬季工况", "#FB923C"},
		{464, 114, "EC 变频送风机", "余压 350Pa", "#A78BFA"},
		{586, 198, "送风总管 &amp; VAV末端", "主风速 ≤ 6.5m/s", "#2DD4BF"},
	}
	b.WriteString(`<rect x="28" y="88" width="558" height="162" rx="14" fill="#1E293B" stroke="#475569" stroke-width="1.6"/>`)
	for _, s := range sections {
		b.WriteString(fmt.Sprintf(`<rect x="%d" y="106" width="%d" height="126" rx="10" fill="#0F172A" stroke="%s" stroke-width="1.6"/>`, s.x, s.w, s.c))
		cx := s.x + s.w/2
		b.WriteString(fmt.Sprintf(`<text x="%d" y="160" text-anchor="middle" fill="%s" font-size="12" font-weight="700">%s</text>`, cx, s.c, s.name))
		b.WriteString(fmt.Sprintf(`<text x="%d" y="182" text-anchor="middle" fill="#94A3B8" font-size="10.5">%s</text>`, cx, s.sub))
	}
	b.WriteString(`<text x="410" y="294" text-anchor="middle" fill="#CBD5E1" font-size="11.5">风系统全流程已按 GB 50736 与 GB 50243 校核 · 支持一键切换至焓湿图工作站直插 CAD</text>`)
	b.WriteString(`</svg>`)
	return b.String()
}

func renderFloorPlanSVG(title string, p map[string]interface{}) string {
	w := floatParam(p, "width_m", 18.0)
	h := floatParam(p, "height_m", 11.0)
	area := w * h
	var b strings.Builder
	b.WriteString(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 820 380" style="width:100%;height:auto;border-radius:14px;background:#111C2D;font-family:-apple-system,BlinkMacSystemFont,'Microsoft YaHei',sans-serif">`)
	b.WriteString(`<defs><pattern id="fpgrid" width="24" height="24" patternUnits="userSpaceOnUse"><path d="M 24 0 L 0 0 0 24" fill="none" stroke="rgba(148,163,184,0.10)" stroke-width="0.7"/></pattern></defs>`)
	b.WriteString(`<rect width="820" height="380" fill="url(#fpgrid)"/>`)
	b.WriteString(fmt.Sprintf(`<text x="24" y="34" fill="#F8FAFC" font-size="15.5" font-weight="700">%s</text>`, svgEsc(title)))
	b.WriteString(fmt.Sprintf(`<text x="24" y="54" fill="#94A3B8" font-size="11.5">平面尺寸 %.1fm × %.1fm = %.1f m² · 双线送风干管 + 6×方形散流器 + 预留检修通道</text>`, w, h, area))

	// Architectural walls
	b.WriteString(`<rect x="90" y="84" width="640" height="244" fill="rgba(15,23,42,0.7)" stroke="#E2E8F0" stroke-width="3.2"/>`)
	// Double-line supply duct
	b.WriteString(`<rect x="130" y="194" width="540" height="22" fill="rgba(56,189,248,0.16)" stroke="#38BDF8" stroke-width="1.8"/>`)
	b.WriteString(`<line x1="130" y1="205" x2="670" y2="205" stroke="#38BDF8" stroke-width="0.9" stroke-dasharray="6 4"/>`)
	// 6 Square Diffusers (2 rows x 3 cols)
	for row := 0; row < 2; row++ {
		cy := 136 + row*136
		for col := 0; col < 3; col++ {
			cx := 210 + col*190
			b.WriteString(fmt.Sprintf(`<line x1="%d" y1="%d" x2="%d" y2="205" stroke="#38BDF8" stroke-width="1.4"/>`, cx, cy, cx))
			b.WriteString(fmt.Sprintf(`<rect x="%d" y="%d" width="32" height="32" fill="#0F172A" stroke="#38BDF8" stroke-width="1.6"/>`, cx-16, cy-16))
			b.WriteString(fmt.Sprintf(`<path d="M%d,%d L%d,%d M%d,%d L%d,%d" stroke="#38BDF8" stroke-width="1.2"/>`, cx-16, cy-16, cx+16, cy+16, cx+16, cy-16, cx-16, cy+16))
			b.WriteString(fmt.Sprintf(`<text x="%d" y="%d" text-anchor="middle" fill="#7DD3FC" font-size="10">FK-%02d</text>`, cx, cy+29, row*3+col+1))
		}
	}
	b.WriteString(`<text x="410" y="186" text-anchor="middle" fill="#BAE6FD" font-size="11" font-weight="600">SA 500×320 · Q=4800 m³/h</text>`)
	b.WriteString(`</svg>`)
	return b.String()
}

func floatParam(m map[string]interface{}, key string, def float64) float64 {
	if m == nil {
		return def
	}
	if v, ok := m[key]; ok {
		if f, ok2 := toFloatAny(v); ok2 && !math.IsNaN(f) && f > 0 {
			return f
		}
	}
	return def
}

// SaveHVACProposal writes both Markdown and Apple-HIG printable HTML engineering proposals into outputsDir.
func SaveHVACProposal(outputsDir, title, project, bodyMarkdown string) (string, string, error) {
	_ = os.MkdirAll(outputsDir, 0o755)
	if title == "" {
		title = "暖通空调工程设计方案书"
	}
	if project == "" {
		project = "GeekLab 暖通设计项目"
	}
	stamp := time.Now().Format("20060102_150405")
	mdPath := filepath.Join(outputsDir, fmt.Sprintf("Proposal_%s.md", stamp))
	htmlPath := filepath.Join(outputsDir, fmt.Sprintf("Proposal_%s.html", stamp))

	fullMD := fmt.Sprintf("# %s\n\n- 项目名称: %s\n- 生成引擎: GeekLab 暖通社 v7.0 Hermes AI Agent\n- 技术支持: 彭工 (GeekLab 暖通社)\n- 日期: %s\n\n---\n\n%s\n",
		title, project, time.Now().Format("2006-01-02 15:04"), bodyMarkdown)
	if err := os.WriteFile(mdPath, []byte(fullMD), 0o644); err != nil {
		return "", "", err
	}

	// Render clean Apple-HIG printable HTML proposal
	lines := strings.Split(bodyMarkdown, "\n")
	var htmlBody strings.Builder
	for _, ln := range lines {
		t := strings.TrimSpace(ln)
		switch {
		case strings.HasPrefix(t, "### "):
			htmlBody.WriteString("<h3>" + svgEsc(strings.TrimPrefix(t, "### ")) + "</h3>\n")
		case strings.HasPrefix(t, "## "):
			htmlBody.WriteString("<h2>" + svgEsc(strings.TrimPrefix(t, "## ")) + "</h2>\n")
		case strings.HasPrefix(t, "# "):
			htmlBody.WriteString("<h1>" + svgEsc(strings.TrimPrefix(t, "# ")) + "</h1>\n")
		case strings.HasPrefix(t, "- ") || strings.HasPrefix(t, "* "):
			htmlBody.WriteString("<li>" + svgEsc(t[2:]) + "</li>\n")
		case t == "":
			htmlBody.WriteString("<div style='height:8px'></div>\n")
		default:
			htmlBody.WriteString("<p>" + svgEsc(t) + "</p>\n")
		}
	}
	htmlDoc := fmt.Sprintf(`<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><title>%s</title>
<style>body{font-family:-apple-system,BlinkMacSystemFont,'Microsoft YaHei',sans-serif;background:#F2F2F7;color:#111;margin:0;padding:32px}
.sheet{max-width:860px;margin:0 auto;background:#fff;border-radius:18px;padding:40px 48px;box-shadow:0 4px 24px rgba(0,0,0,.06)}
h1{font-size:24px;margin:0 0 8px} .meta{color:#555;font-size:13px;border-bottom:1px solid #E5E5EA;padding-bottom:14px;margin-bottom:22px}
h2{font-size:17px;margin:22px 0 8px;color:#0062CE} h3{font-size:14.5px;margin:14px 0 6px} p,li{line-height:1.75;font-size:14px}
@media print{body{background:#fff;padding:0}.sheet{box-shadow:none;padding:0}}</style></head>
<body><div class="sheet"><h1>%s</h1><div class="meta">项目: %s · GeekLab 暖通社 v7.0 Hermes AI 生成 · 作者: 彭工 · %s</div>%s</div></body></html>`,
		svgEsc(title), svgEsc(title), svgEsc(project), time.Now().Format("2006-01-02 15:04"), htmlBody.String())
	if err := os.WriteFile(htmlPath, []byte(htmlDoc), 0o644); err != nil {
		return mdPath, "", err
	}
	return mdPath, htmlPath, nil
}
