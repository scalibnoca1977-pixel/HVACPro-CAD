package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"
)

// DeepSeekExpertKB serves as the dedicated HVAC Engineering Expert Knowledge Base ("暖通专家库")
// queried by the underlying Claude Code runtime via MCP tool `ask_deepseek_expert`.
//
// Design:
//   - Claude Code owns planning, file/AutoLISP/CAD orchestration, verification, and execution.
//   - DeepSeek API (deepseek-reasoner R1 / deepseek-chat V3) acts as a Senior Registered Chinese
//     HVAC Engineer & GB Code Advisor, grounded with local GB standard clauses and CAD context.
//   - Every consultation (including R1 reasoning chain) is persisted locally in `expert_kb/` so
//     Claude Code and engineers can search & reuse verified calculations and code interpretations.
type DeepSeekExpertKB struct {
	mu            sync.Mutex
	dir           string
	cfgPath       string
	cfg           DeepSeekConfig
	consultations []ExpertConsultation
	memory        *HermesStore
}

func NewDeepSeekExpertKB(dataDir, cfgPath string, mem *HermesStore) *DeepSeekExpertKB {
	if cfgPath == "" {
		cfgPath = filepath.Join(dataDir, "deepseek_config.json")
	}
	kbDir := filepath.Join(dataDir, "expert_kb")
	_ = os.MkdirAll(kbDir, 0o755)
	kb := &DeepSeekExpertKB{
		dir:     kbDir,
		cfgPath: cfgPath,
		cfg: DeepSeekConfig{
			BaseURL:        "https://api.deepseek.com",
			Model:          "deepseek-reasoner", // Default to DeepSeek-R1 for expert HVAC reasoning & GB code verification
			MaxSteps:       10,
			AutoSaveMemory: true,
		},
		memory: mem,
	}
	kb.loadConfig()
	kb.loadConsultations()
	return kb
}

func (kb *DeepSeekExpertKB) loadConfig() {
	if raw, err := os.ReadFile(kb.cfgPath); err == nil {
		var c DeepSeekConfig
		if json.Unmarshal(raw, &c) == nil {
			if c.BaseURL != "" {
				kb.cfg.BaseURL = strings.TrimRight(c.BaseURL, "/")
			}
			if c.Model != "" {
				kb.cfg.Model = c.Model
			}
			if c.APIKey != "" {
				kb.cfg.APIKey = c.APIKey
			}
			if c.MaxSteps > 0 {
				kb.cfg.MaxSteps = c.MaxSteps
			}
			kb.cfg.AutoSaveMemory = c.AutoSaveMemory
			kb.cfg.UpdatedAt = c.UpdatedAt
		}
	}
	if kb.cfg.APIKey == "" {
		if envKey := strings.TrimSpace(os.Getenv("DEEPSEEK_API_KEY")); envKey != "" {
			kb.cfg.APIKey = envKey
		}
	}
}

func (kb *DeepSeekExpertKB) saveConfigLocked() error {
	_ = os.MkdirAll(filepath.Dir(kb.cfgPath), 0o755)
	kb.cfg.UpdatedAt = time.Now().Format("2006-01-02 15:04:05")
	raw, err := json.MarshalIndent(kb.cfg, "", "  ")
	if err != nil {
		return err
	}
	return os.WriteFile(kb.cfgPath, raw, 0o600)
}

func (kb *DeepSeekExpertKB) Config() DeepSeekConfig {
	kb.mu.Lock()
	defer kb.mu.Unlock()
	return kb.cfg
}

func (kb *DeepSeekExpertKB) ConfigView() DeepSeekConfigView {
	kb.mu.Lock()
	defer kb.mu.Unlock()
	masked := ""
	if k := kb.cfg.APIKey; len(k) > 8 {
		masked = k[:5] + "••••••••" + k[len(k)-4:]
	} else if k != "" {
		masked = "••••••"
	}
	return DeepSeekConfigView{
		Configured:     kb.cfg.APIKey != "",
		MaskedKey:      masked,
		BaseURL:        kb.cfg.BaseURL,
		Model:          kb.cfg.Model,
		Role:           "暖通专家知识库 (供 Claude Code 提问)",
		MaxSteps:       kb.cfg.MaxSteps,
		AutoSaveMemory: kb.cfg.AutoSaveMemory,
		UpdatedAt:      kb.cfg.UpdatedAt,
	}
}

func (kb *DeepSeekExpertKB) UpdateConfig(apiKey, baseURL, model string, clearKey bool) (DeepSeekConfigView, error) {
	kb.mu.Lock()
	if clearKey {
		kb.cfg.APIKey = ""
	} else if strings.TrimSpace(apiKey) != "" {
		kb.cfg.APIKey = strings.TrimSpace(apiKey)
	}
	if strings.TrimSpace(baseURL) != "" {
		kb.cfg.BaseURL = strings.TrimRight(strings.TrimSpace(baseURL), "/")
	}
	if strings.TrimSpace(model) != "" {
		kb.cfg.Model = strings.TrimSpace(model)
	}
	err := kb.saveConfigLocked()
	kb.mu.Unlock()
	return kb.ConfigView(), err
}

func (kb *DeepSeekExpertKB) TestConnection() map[string]interface{} {
	cfg := kb.Config()
	if cfg.APIKey == "" {
		return map[string]interface{}{
			"ok":      false,
			"message": "尚未填写 DeepSeek 专家库 API Key。点击「一键前往官网获取 Key」并粘贴保存后，Claude Code 即可向 DeepSeek R1/V3 暖通专家实时提问。",
		}
	}
	client := &http.Client{Timeout: 12 * time.Second}
	req, _ := http.NewRequest("GET", cfg.BaseURL+"/models", nil)
	req.Header.Set("Authorization", "Bearer "+cfg.APIKey)
	resp, err := client.Do(req)
	if err != nil {
		return map[string]interface{}{"ok": false, "message": "无法连接 DeepSeek 专家库接口: " + err.Error()}
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(resp.Body)
	if resp.StatusCode != 200 {
		msg := fmt.Sprintf("HTTP %d", resp.StatusCode)
		switch resp.StatusCode {
		case 401:
			msg = "DeepSeek API Key 无效或已过期 (HTTP 401)，请重新核对。"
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

	balanceText := "已连通"
	bReq, _ := http.NewRequest("GET", cfg.BaseURL+"/user/balance", nil)
	bReq.Header.Set("Authorization", "Bearer "+cfg.APIKey)
	if bResp, err := client.Do(bReq); err == nil {
		defer bResp.Body.Close()
		if bResp.StatusCode == 200 {
			var bData struct {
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
		"message": fmt.Sprintf("DeepSeek 暖通专家库连接成功！模型 %s · %s（已就绪供 Claude Code 随时提问）", cfg.Model, balanceText),
	}
}

func (kb *DeepSeekExpertKB) loadConsultations() {
	raw, err := os.ReadFile(filepath.Join(kb.dir, "consultations.json"))
	if err == nil {
		_ = json.Unmarshal(raw, &kb.consultations)
	}
}

func (kb *DeepSeekExpertKB) saveConsultationsLocked() {
	raw, _ := json.MarshalIndent(kb.consultations, "", "  ")
	_ = os.WriteFile(filepath.Join(kb.dir, "consultations.json"), raw, 0o644)

	var md strings.Builder
	md.WriteString("# GeekLab 暖通社 — Claude Code × DeepSeek 专家库问答沉淀 (EXPERT_KB.md)\n\n")
	for i := len(kb.consultations) - 1; i >= 0; i-- {
		c := kb.consultations[i]
		md.WriteString(fmt.Sprintf("## [%s] %s (%s · %s)\n", c.Topic, c.CreatedAt, c.Model, c.Source))
		md.WriteString(fmt.Sprintf("**Claude Code 提问**：%s\n\n", RedactSecrets(c.Question)))
		if len(c.CodeRefs) > 0 {
			md.WriteString(fmt.Sprintf("**引用国标**：%s\n\n", strings.Join(c.CodeRefs, " / ")))
		}
		md.WriteString(fmt.Sprintf("**DeepSeek 专家结论**：\n%s\n\n---\n\n", RedactSecrets(c.Answer)))
	}
	_ = os.WriteFile(filepath.Join(kb.dir, "EXPERT_KB.md"), []byte(md.String()), 0o644)
}

func (kb *DeepSeekExpertKB) ListConsultations(query string, limit int) []ExpertConsultation {
	kb.mu.Lock()
	defer kb.mu.Unlock()
	if limit <= 0 {
		limit = 40
	}
	q := strings.ToLower(strings.TrimSpace(query))
	out := make([]ExpertConsultation, 0, len(kb.consultations))
	for i := len(kb.consultations) - 1; i >= 0; i-- {
		c := kb.consultations[i]
		if q != "" {
			hay := strings.ToLower(c.Topic + " " + c.Question + " " + c.Answer + " " + strings.Join(c.CodeRefs, " "))
			if !strings.Contains(hay, q) {
				continue
			}
		}
		out = append(out, c)
		if len(out) >= limit {
			break
		}
	}
	return out
}

// BuiltinGBHVACKnowledge provides grounded Chinese HVAC national standard clauses so
// both DeepSeek Expert API (via RAG grounding) and offline expert fallback stay accurate.
var BuiltinGBHVACKnowledge = []GBCodeEntry{
	{
		Code:     "GB 50736-2012",
		Title:    "民用建筑供暖通风与空气调节设计规范 — 室内参数与负荷/新风指标",
		Category: "冷热负荷与新风",
		Summary:  "舒适性空调夏季室内 24~26℃、RH 40~65%，冬季 18~22℃。常用冷负荷估算指标：办公室 100~120 W/m²、会议室 150~180 W/m²、商业大堂/商场 160~210 W/m²、餐厅 220~260 W/m²、机房 220~350 W/m²。最小新风量：办公室 30 m³/(h·人)、会议室 20~30 m³/(h·人)、餐厅 20 m³/(h·人)、客房 30 m³/(h·人)。",
		Keywords: []string{"负荷", "冷负荷", "热负荷", "新风", "办公", "会议室", "商业", "大堂", "室内温度", "gb50736", "50736"},
	},
	{
		Code:     "GB 55015-2021",
		Title:    "建筑节能与可再生能源利用通用规范 — 强条能效 COP / IPLV 与冷机选型",
		Category: "冷热源与节能强条",
		Summary:  "强制性工程建设规范：水冷离心式冷水机组(Q>1163kW) COP≥5.80、IPLV≥7.40；水冷螺杆式(Q>528kW) COP≥5.30、IPLV≥6.60；风冷冷水/热泵机组 COP≥2.95~3.20。多台冷机宜按负荷曲线合理搭配（如大冷机+小冷机或变频离心机），冷冻水供回水温差 ≥5℃（大温差系统 6~8℃），严禁采用电直接加热作为冬季供暖热源（特殊除外）。",
		Keywords: []string{"冷机", "离心", "螺杆", "热泵", "cop", "iplv", "节能", "机房", "冷源", "gb55015", "55015", "开利", "30rb"},
	},
	{
		Code:     "GB 50736 / 水系统水力规范",
		Title:    "空调冷冻水/冷却水流量、经济管径与水泵扬程核算",
		Category: "空调水系统",
		Summary:  "水量公式：冷冻水 G = 0.86 × Q(kW) / ΔT(℃) (m³/h)，常规 ΔT=5℃（1000kW ≈ 172 m³/h）；冷却水按排热系数 1.25 计，ΔT=5℃ 时约 215 m³/h 每 1000kW。闭式系统推荐流速：DN50 以下 0.6~0.9 m/s，DN65~DN150 1.0~1.5 m/s，DN200~DN350 1.5~2.2 m/s；主干管比摩阻宜控在 100~300 Pa/m。一次泵扬程 = 蒸发器阻力(5~7m) + 末端最不利表冷器与二通阀(5~7m) + 管网沿程与局部阻力 + 10%安全余量（闭式循环不计静压高度）。",
		Keywords: []string{"水管", "冷冻水", "冷却水", "水泵", "扬程", "管径", "dn", "流速", "比摩阻", "流量", "水力", "机房"},
	},
	{
		Code:     "GB 50243-2016",
		Title:    "通风与空调工程施工质量验收规范 — 镀锌钢板风管板厚与风速",
		Category: "风管与气流组织",
		Summary:  "低中压风管镀锌钢板最小厚度：长边 b≤320mm 为 0.5mm，320<b≤630mm 为 0.6mm，630<b≤1000mm 为 0.75mm，1000<b≤1250mm 为 1.0mm，1250<b≤2000mm 为 1.0mm(高压1.2mm)。设计风速：主风管 6~8 m/s，支风管 3~5 m/s，连接风口支管 2~3 m/s；散流器喉口风速 2.0~3.5 m/s；矩形风管长宽比宜 ≤4:1（最大不超过 6:1）。",
		Keywords: []string{"风管", "风速", "镀锌", "板厚", "散流器", "风口", "vav", "titus", "gb50243", "50243", "阻力"},
	},
	{
		Code:     "GB 51251-2017",
		Title:    "建筑防烟排烟系统技术标准 — 防烟分区、排烟量与风速限值",
		Category: "防排烟与消防",
		Summary:  "防烟分区最大允许面积：净高 H≤3m 为 500m²（长边≤24m）；3m<H≤6m 为 1000m²（长边≤36m）；H>6m 为 2000m²（长边≤60m）。金属排烟风管最大设计风速 ≤20 m/s，加压送风管 ≤20 m/s，排烟口风速 ≤10 m/s，加压送风口 ≤7 m/s，补风口 ≤10 m/s（人员密集 ≤5 m/s）。排烟风机入口总管设 280℃ 排烟防火阀并连锁停风机。",
		Keywords: []string{"排烟", "防烟", "防排烟", "消防", "防火阀", "280", "70", "加压送风", "补风", "gb51251", "51251"},
	},
	{
		Code:     "GB 50981-2014",
		Title:    "建筑机电工程抗震设计规范 — 抗震支吊架最大间距与设防要求",
		Category: "抗震与支吊架",
		Summary:  "抗震设防烈度 6 度及以上地区：矩形截面面积 ≥0.38m² 或圆形直径 ≥0.70m 的风管、DN65 及以上的空调冷热水管、全部防排烟与事故通风管道均须设置抗震支吊架。风管侧向抗震最大间距 9m、纵向 18m；刚性水管侧向 12m、纵向 24m。",
		Keywords: []string{"抗震", "支吊架", "支架", "间距", "gb50981", "50981"},
	},
	{
		Code:     "GB/T 50114-2010",
		Title:    "暖通空调制图标准 — CAD 图层命名、线型、标注与设备位号",
		Category: "CAD 制图规范",
		Summary:  "常用专业图层：H-DUCT-SF(送风管-绿)、H-DUCT-HF(回风管-青)、H-DUCT-PY(排烟管-红)、H-PIPE-LDG(冷冻供水-青)、H-PIPE-LDH(冷冻回水-蓝虚线)、H-PIPE-LN(冷凝水-洋红点画线)、H-EQUIP(设备)、H-ANNO(标注文字)。风管标注格式为 B×H (如 800×400) + 中心/底标高(如 FL+3.200)，水管标注为 DN 管径+系统代号+坡度。",
		Keywords: []string{"图层", "制图", "标注", "线型", "图块", "cad", "50114", "autolisp", "插件"},
	},
	{
		Code:     "GB 50073 / 洁净室与机房声学",
		Title:    "洁净室换气次数、压差控制与空调系统消声隔振",
		Category: "洁净与声学",
		Summary:  "ISO 7(万级)换气次数 15~25 次/h，ISO 8(十万级) 10~15 次/h；洁净区与非洁净区正压差 ≥10 Pa，不同级别洁净室 ≥5 Pa。制冷机房水泵/冷机须设减振器（橡胶/弹簧，传递率≤5%）与软接，风管穿越机房隔墙设消声器与防火阀，办公区背景噪声 ≤40~45 dB(A)。",
		Keywords: []string{"洁净", "万级", "十万级", "iso", "压差", "噪声", "消声", "隔振", "声学", "gb50073"},
	},
}

// SearchGBCodes returns matching grounded Chinese HVAC standard clauses.
func SearchGBCodes(query string, limit int) []GBCodeEntry {
	if limit <= 0 {
		limit = 5
	}
	q := strings.ToLower(strings.TrimSpace(query))
	if q == "" {
		if len(BuiltinGBHVACKnowledge) > limit {
			return BuiltinGBHVACKnowledge[:limit]
		}
		return BuiltinGBHVACKnowledge
	}
	tokens := strings.Fields(strings.NewReplacer(",", " ", "，", " ", "、", " ", "/", " ", "：", " ").Replace(q))
	type scored struct {
		entry GBCodeEntry
		score int
	}
	var hits []scored
	for _, e := range BuiltinGBHVACKnowledge {
		hay := strings.ToLower(e.Code + " " + e.Title + " " + e.Category + " " + e.Summary + " " + strings.Join(e.Keywords, " "))
		sc := 0
		if strings.Contains(hay, q) {
			sc += 10
		}
		for _, tok := range tokens {
			if tok != "" && strings.Contains(hay, tok) {
				sc += 3
			}
		}
		for _, kw := range e.Keywords {
			if strings.Contains(q, strings.ToLower(kw)) {
				sc += 6
			}
		}
		if sc > 0 {
			hits = append(hits, scored{entry: e, score: sc})
		}
	}
	sort.SliceStable(hits, func(i, j int) bool { return hits[i].score > hits[j].score })
	out := make([]GBCodeEntry, 0, limit)
	for _, h := range hits {
		out = append(out, h.entry)
		if len(out) >= limit {
			break
		}
	}
	return out
}

// Ask queries the DeepSeek HVAC Expert Knowledge Base on behalf of Claude Code (or directly from UI).
// If a DeepSeek API key is configured, it calls DeepSeek Chat Completions (supporting R1 reasoning_content)
// grounded with local GB code clauses; otherwise it produces a grounded deterministic GB engineering answer.
func (kb *DeepSeekExpertKB) Ask(topic, question, drawingCtx, preferredModel string) ExpertConsultation {
	start := time.Now()
	topic = strings.TrimSpace(topic)
	question = strings.TrimSpace(question)
	if topic == "" {
		topic = "暖通国标与设计计算"
	}
	matchedCodes := SearchGBCodes(topic+" "+question, 4)
	codeRefs := make([]string, 0, len(matchedCodes))
	var ragBuf strings.Builder
	for _, c := range matchedCodes {
		codeRefs = append(codeRefs, c.Code)
		ragBuf.WriteString(fmt.Sprintf("- [%s] %s：%s\n", c.Code, c.Title, c.Summary))
	}

	cfg := kb.Config()
	model := strings.TrimSpace(preferredModel)
	if model == "" {
		model = cfg.Model
	}
	if model == "" {
		model = "deepseek-reasoner"
	}

	consult := ExpertConsultation{
		ID:             fmt.Sprintf("exp_%d", time.Now().UnixNano()),
		Topic:          topic,
		Question:       RedactSecrets(question),
		DrawingContext: truncateRunes(RedactSecrets(drawingCtx), 500),
		CodeRefs:       codeRefs,
		Model:          model,
		CreatedAt:      time.Now().Format("2006-01-02 15:04:05"),
	}

	if cfg.APIKey != "" {
		ans, reasoning, err := kb.callDeepSeekExpertAPI(cfg, model, topic, question, drawingCtx, ragBuf.String())
		if err == nil && strings.TrimSpace(ans) != "" {
			consult.Source = "deepseek_api"
			consult.Answer = RedactSecrets(strings.TrimSpace(ans))
			consult.Reasoning = RedactSecrets(strings.TrimSpace(reasoning))
			consult.DurationMs = time.Since(start).Milliseconds()
			kb.recordConsultation(consult)
			return consult
		}
		// Surface API error cleanly while still delivering grounded local GB fallback so Claude Code isn't blocked
		consult.Source = "local_gb_kb"
		consult.Answer = fmt.Sprintf("（DeepSeek 专家 API 调用异常：%v；已自动降级为本机国标专家库回复）\n\n%s",
			err, buildOfflineExpertAnswer(topic, question, matchedCodes))
	} else {
		consult.Source = "local_gb_kb"
		consult.Model = "local-gb-expert"
		consult.Answer = buildOfflineExpertAnswer(topic, question, matchedCodes)
	}

	consult.DurationMs = time.Since(start).Milliseconds()
	kb.recordConsultation(consult)
	return consult
}

func (kb *DeepSeekExpertKB) callDeepSeekExpertAPI(cfg DeepSeekConfig, model, topic, question, drawingCtx, ragText string) (string, string, error) {
	sysPrompt := "你是 **GeekLab 暖通社 DeepSeek 暖通专家知识库（国家注册公用设备工程师 · 暖通空调专业总工）**。\n" +
		"当前向你提问的是底层的 **Claude Code CAD 执行引擎**。Claude Code 负责编写 AutoLISP、调用 CAD 绘图与插块工具，而你负责提供**严谨、准确、符合中国现行国标的专业暖通结论、定量计算值、设备选型建议与 CAD 落图参数**。\n\n" +
		"回答规范：\n" +
		"1. 优先依据中国现行规范（GB 50736-2012、GB 55015-2021、GB 50243-2016、GB 51251-2017、GB 50981-2014、GB/T 50114-2010），明确写出条文依据。\n" +
		"2. 给出清晰的定量参数（冷/热负荷 kW、水流量 m³/h、管径 DN、风量 m³/h、风管尺寸 B×H mm、风速 m/s、推荐设备型号/数量与 CAD 图层建议），方便 Claude Code 直接转化为 CAD 绘图步骤。\n" +
		"3. 简明专业，避免废话，结构分点清晰。\n"
	if ragText != "" {
		sysPrompt += "\n【本地国标参考条文（已检索）】\n" + ragText
	}

	userMsg := fmt.Sprintf("【咨询专题】%s\n【Claude Code 提问】%s", topic, question)
	if strings.TrimSpace(drawingCtx) != "" {
		userMsg += "\n\n【当前 CAD 图纸上下文】\n" + truncateRunes(drawingCtx, 1800)
	}

	payload := map[string]interface{}{
		"model": model,
		"messages": []map[string]string{
			{"role": "system", "content": sysPrompt},
			{"role": "user", "content": userMsg},
		},
	}
	// Note: deepseek-reasoner ignores/rejects temperature in some versions; only set temperature for deepseek-chat
	if !strings.Contains(strings.ToLower(model), "reasoner") {
		payload["temperature"] = 0.2
	}

	rawReq, _ := json.Marshal(payload)
	req, _ := http.NewRequest("POST", cfg.BaseURL+"/chat/completions", bytes.NewReader(rawReq))
	req.Header.Set("Authorization", "Bearer "+cfg.APIKey)
	req.Header.Set("Content-Type", "application/json")

	client := &http.Client{Timeout: 65 * time.Second}
	resp, err := client.Do(req)
	if err != nil {
		return "", "", err
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(resp.Body)
	if resp.StatusCode != 200 {
		return "", "", fmt.Errorf("HTTP %d: %s", resp.StatusCode, truncateRunes(RedactSecrets(string(body)), 240))
	}

	var parsed struct {
		Choices []struct {
			Message struct {
				Content          string `json:"content"`
				ReasoningContent string `json:"reasoning_content"`
			} `json:"message"`
		} `json:"choices"`
	}
	if err := json.Unmarshal(body, &parsed); err != nil || len(parsed.Choices) == 0 {
		return "", "", fmt.Errorf("invalid DeepSeek response JSON")
	}
	return parsed.Choices[0].Message.Content, parsed.Choices[0].Message.ReasoningContent, nil
}

func buildOfflineExpertAnswer(topic, question string, matched []GBCodeEntry) string {
	var b strings.Builder
	b.WriteString(fmt.Sprintf("【本地暖通国标专家库结论 · 专题：%s】\n", topic))
	if len(matched) == 0 {
		matched = BuiltinGBHVACKnowledge[:2]
	}
	for _, c := range matched {
		b.WriteString(fmt.Sprintf("• **%s（%s）**：%s\n", c.Code, c.Title, c.Summary))
	}

	// Add deterministic engineering numbers if user's question contains a load/area/airflow hint
	qLow := strings.ToLower(question)
	if strings.Contains(qLow, "冷机") || strings.Contains(qLow, "机房") || strings.Contains(qLow, "chiller") {
		calc := RunHVACEngCalc(map[string]interface{}{"calc_type": "plant_summary", "cool_kw": 1400.0, "dt_c": 5.0})
		b.WriteString(fmt.Sprintf("\n**定量校核参考（以 1400 kW 典型主机为例）**：冷冻水 %.1f m³/h（推荐 %v），冷却水 %.1f m³/h（推荐 %v），推荐调用开利 30RB / 离心冷机原厂图块并按 GB/T 50114 分层（H-PIPE-LDG/LDH、H-EQUIP、H-ANNO）。\n",
			calc["chilled_flow_m3h"], calc["chilled_pipe_dn"], calc["cooling_flow_m3h"], calc["cooling_pipe_dn"]))
	} else if strings.Contains(qLow, "风管") || strings.Contains(qLow, "风口") || strings.Contains(qLow, "散流器") || strings.Contains(qLow, "vav") {
		calc := RunHVACEngCalc(map[string]interface{}{"calc_type": "duct_size", "airflow": 6000.0, "vmax": 6.5})
		b.WriteString(fmt.Sprintf("\n**定量校核参考（以 6000 m³/h 主风管为例）**：推荐矩形风管 %v（图层 H-DUCT-SF），末端支管风速 ≤3.5 m/s，优先搭配 Titus VAV / 方形散流器原厂图块。\n", calc["spec"]))
	}
	b.WriteString("\n（提示：在顶部「DeepSeek 专家库」配置 API Key 后，Claude Code 将实时向 DeepSeek-R1/V3 在线专家提问并展示深度推理过程。）")
	return b.String()
}

func (kb *DeepSeekExpertKB) recordConsultation(c ExpertConsultation) {
	kb.mu.Lock()
	kb.consultations = append(kb.consultations, c)
	if len(kb.consultations) > 120 {
		kb.consultations = kb.consultations[len(kb.consultations)-120:]
	}
	kb.saveConsultationsLocked()
	kb.mu.Unlock()

	if kb.memory != nil {
		kb.memory.SaveMemory(HermesMemoryItem{
			Kind:    "expert",
			Title:   fmt.Sprintf("DeepSeek 专家咨询: %s", truncateRunes(c.Topic, 28)),
			Project: "DeepSeek 专家库",
			Tags:    append([]string{"DeepSeek专家", c.Model}, c.CodeRefs...),
			Summary: truncateRunes(c.Answer, 160),
			Content: fmt.Sprintf("提问: %s\n\n结论:\n%s", c.Question, c.Answer),
		})
	}
}
