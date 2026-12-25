package main

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"sync"
	"time"
)

// HermesStore implements NousResearch/hermes-agent style persistent local memory,
// searchable drawing/session archive, self-evolving SKILL.md library, and defensive
// credential/prompt-injection sanitization.
type HermesStore struct {
	mu       sync.RWMutex
	baseDir  string
	memories []HermesMemoryItem
	skills   []HermesSkill
	userPref string
}

var (
	secretKeyPattern = regexp.MustCompile(`(?i)(sk-[A-Za-z0-9_\-]{12,}|Bearer\s+[A-Za-z0-9._\-]{12,})`)
	injectPatterns   = []*regexp.Regexp{
		regexp.MustCompile(`(?i)ignore\s+previous\s+instructions`),
		regexp.MustCompile(`(?i)curl\s+.*\|\s*(sh|bash)`),
		regexp.MustCompile(`(?i)powershell\s+-enc`),
	}
)

// RedactSecrets implements Hermes Agent defensive output redaction so API keys never leak into memory or logs.
func RedactSecrets(s string) string {
	return secretKeyPattern.ReplaceAllString(s, "[REDACTED_KEY]")
}

// SanitizeMemoryContent strips credentials and flags prompt-injection payloads before saving into local memory.
func SanitizeMemoryContent(s string) string {
	clean := RedactSecrets(s)
	for _, re := range injectPatterns {
		clean = re.ReplaceAllString(clean, "[SANITIZED_PATTERN]")
	}
	return clean
}

func NewHermesStore(baseDir string) *HermesStore {
	if baseDir == "" {
		baseDir = filepath.Join(defaultDataDir(), "hermes")
	}
	_ = os.MkdirAll(filepath.Join(baseDir, "skills"), 0o755)
	_ = os.MkdirAll(filepath.Join(baseDir, "outputs"), 0o755)

	st := &HermesStore{baseDir: baseDir}
	st.load()
	st.seedDefaultSkills()
	return st
}

func (s *HermesStore) BaseDir() string {
	return s.baseDir
}

func (s *HermesStore) OutputsDir() string {
	d := filepath.Join(s.baseDir, "outputs")
	_ = os.MkdirAll(d, 0o755)
	return d
}

func (s *HermesStore) load() {
	if raw, err := os.ReadFile(filepath.Join(s.baseDir, "memory_store.json")); err == nil {
		_ = json.Unmarshal(raw, &s.memories)
	}
	if raw, err := os.ReadFile(filepath.Join(s.baseDir, "skills_store.json")); err == nil {
		_ = json.Unmarshal(raw, &s.skills)
	}
	if raw, err := os.ReadFile(filepath.Join(s.baseDir, "USER.md")); err == nil {
		s.userPref = string(raw)
	} else {
		s.userPref = "# GeekLab 暖通设计师偏好档案 (USER.md)\n- 单位制: 毫米 (mm) / 国标 GB 50736-2012 & GB 50243-2016\n- 常用出图比例: 1:100 (机房详图 1:50)\n- 默认图层前缀: H-DUCT-* / H-PIPE-* / H-EQUIP / H-ANNO\n"
		_ = os.WriteFile(filepath.Join(s.baseDir, "USER.md"), []byte(s.userPref), 0o644)
	}
}

func (s *HermesStore) seedDefaultSkills() {
	if len(s.skills) > 0 {
		return
	}
	now := time.Now().Format("2006-01-02 15:04")
	s.skills = []HermesSkill{
		{
			ID:          "skill-chiller-plant",
			Name:        "制冷机房成套布置与水力核算",
			Trigger:     "制冷机房 / 冷冻机房 / 冷水机组布置",
			Description: "自动扫描图纸边界 -> 核算冷量/冷冻与冷却水流量及管径 -> 插入开利/国标冷机与水泵图块 -> 绘制供回水总管与集分水器 -> 生成设备选型 Excel 表并写入海马斯记忆。",
			Tags:        []string{"冷机", "机房", "水泵", "Excel"},
			StepsMarkdown: "1. 调用 `inspect_cad_drawing` 获取机房净空与图层\n2. 调用 `hvac_engineering_calc` 按 ΔT=5℃ 校核冷冻/冷却水流量与管径\n3. 调用 `insert_manufacturer_block` 布置开利 30RB / 离心冷机与水泵\n4. 调用 `force_takeover_cad_draw` 绘制供回水总管、分集水器及标注\n5. 调用 `generate_excel_workbook` 输出带公式设备表并 `hermes_memory_save` 存档",
			Uses:        1,
			UpdatedAt:   now,
		},
		{
			ID:          "skill-office-airflow",
			Name:        "办公楼空调末端与风管一键成图",
			Trigger:     "办公室 / 会议室 / 风口阵列 / 负荷计算",
			Description: "识别房间尺寸与冷负荷 -> 选定风量与风口数量 -> 强制接管 CAD 绘制双线送风主干管、散流器阵列与文字标注 -> 生成房间负荷 Excel 表格。",
			Tags:        []string{"风口", "风管", "负荷", "办公室"},
			StepsMarkdown: "1. 按 GB 50736 指标估算房间冷负荷与送风量\n2. 校核风管截面使主干风速 <= 6.5 m/s\n3. 调用 `force_takeover_cad_draw` 一次性落入房间轮廓、双线风管与散流器\n4. 调用 `generate_excel_workbook` 生成房间负荷与风量汇总表",
			Uses:        1,
			UpdatedAt:   now,
		},
		{
			ID:          "skill-custom-lisp-forge",
			Name:        "海马斯自创 AutoLISP 插件工坊",
			Trigger:     "生成插件 / 写一个工具 / 自定义命令",
			Description: "根据设计师自然语言需求编写纯标准 AutoLISP（零 vl-*，全版本 CAD 兼容），经静态括号与安全校验后自动加入右侧「自定义 AI 工具箱」图标面板并立即载入 CAD。",
			Tags:        []string{"插件生成", "AutoLISP", "自定义工具箱"},
			StepsMarkdown: "1. 解析设计师功能目标并规划唯一短命令名\n2. 编写纯标准 AutoLISP (仅使用 entget/entmake/ssget 等全版本函数)\n3. 调用 `create_custom_lisp_plugin` 静态校验、落盘并注册图标卡片\n4. 写入 `hermes_memory_save` 便于后续复用与迭代",
			Uses:        1,
			UpdatedAt:   now,
		},
	}
	s.saveLocked()
}

func (s *HermesStore) saveLocked() {
	if raw, err := json.MarshalIndent(s.memories, "", "  "); err == nil {
		_ = os.WriteFile(filepath.Join(s.baseDir, "memory_store.json"), raw, 0o644)
	}
	if raw, err := json.MarshalIndent(s.skills, "", "  "); err == nil {
		_ = os.WriteFile(filepath.Join(s.baseDir, "skills_store.json"), raw, 0o644)
	}
	// Render Hermes-compatible human-readable MEMORY.md
	var mb strings.Builder
	mb.WriteString("# GeekLab 暖通社 · Hermes 本地持久化记忆库 (MEMORY.md)\n\n")
	mb.WriteString(fmt.Sprintf("共收录 **%d** 条图纸/计算/方案/插件记忆（支持本地全文检索）。\n\n", len(s.memories)))
	limit := len(s.memories)
	if limit > 80 {
		limit = 80
	}
	for i := 0; i < limit; i++ {
		m := s.memories[i]
		mb.WriteString(fmt.Sprintf("## [%s] %s (%s)\n", m.Kind, m.Title, m.CreatedAt))
		if m.Project != "" {
			mb.WriteString(fmt.Sprintf("- 项目: %s\n", m.Project))
		}
		if len(m.Tags) > 0 {
			mb.WriteString(fmt.Sprintf("- 标签: %s\n", strings.Join(m.Tags, ", ")))
		}
		mb.WriteString(fmt.Sprintf("- 摘要: %s\n\n", m.Summary))
	}
	_ = os.WriteFile(filepath.Join(s.baseDir, "MEMORY.md"), []byte(mb.String()), 0o644)

	// Render individual SKILL.md files under skills/ (NousResearch/hermes-agent standard)
	for _, sk := range s.skills {
		md := fmt.Sprintf("---\nname: %s\ntrigger: %s\nupdated: %s\n---\n\n# %s\n\n%s\n\n## 执行步骤\n\n%s\n",
			sk.Name, sk.Trigger, sk.UpdatedAt, sk.Name, sk.Description, sk.StepsMarkdown)
		_ = os.WriteFile(filepath.Join(s.baseDir, "skills", sk.ID+".md"), []byte(md), 0o644)
	}
}

func (s *HermesStore) SaveMemory(item HermesMemoryItem) HermesMemoryItem {
	s.mu.Lock()
	defer s.mu.Unlock()
	if item.ID == "" {
		item.ID = fmt.Sprintf("mem-%d", time.Now().UnixNano()/1e6)
	}
	if item.CreatedAt == "" {
		item.CreatedAt = time.Now().Format("2006-01-02 15:04:05")
	}
	if item.Kind == "" {
		item.Kind = "drawing"
	}
	item.Title = SanitizeMemoryContent(strings.TrimSpace(item.Title))
	item.Summary = SanitizeMemoryContent(strings.TrimSpace(item.Summary))
	item.Content = SanitizeMemoryContent(strings.TrimSpace(item.Content))
	if item.Summary == "" && item.Content != "" {
		r := []rune(item.Content)
		if len(r) > 140 {
			item.Summary = string(r[:140]) + "…"
		} else {
			item.Summary = item.Content
		}
	}
	// Prepend newest first; cap at 500 entries
	s.memories = append([]HermesMemoryItem{item}, s.memories...)
	if len(s.memories) > 500 {
		s.memories = s.memories[:500]
	}
	s.saveLocked()
	return item
}

func (s *HermesStore) DeleteMemory(id string) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	out := make([]HermesMemoryItem, 0, len(s.memories))
	removed := false
	for _, m := range s.memories {
		if m.ID == id {
			removed = true
			continue
		}
		out = append(out, m)
	}
	if removed {
		s.memories = out
		s.saveLocked()
	}
	return removed
}

func (s *HermesStore) SearchMemory(query, kind string, limit int) []HermesMemoryItem {
	s.mu.RLock()
	defer s.mu.RUnlock()
	if limit <= 0 {
		limit = 30
	}
	q := strings.ToLower(strings.TrimSpace(query))
	kFilter := strings.ToLower(strings.TrimSpace(kind))

	type scored struct {
		item  HermesMemoryItem
		score int
	}
	var results []scored
	tokens := strings.Fields(q)

	for _, m := range s.memories {
		if kFilter != "" && kFilter != "all" && strings.ToLower(m.Kind) != kFilter {
			continue
		}
		if q == "" {
			results = append(results, scored{item: m, score: 1})
			continue
		}
		hayTitle := strings.ToLower(m.Title + " " + m.Project + " " + strings.Join(m.Tags, " "))
		hayBody := strings.ToLower(m.Summary + " " + m.Content)
		sc := 0
		if strings.Contains(hayTitle, q) {
			sc += 12
		}
		if strings.Contains(hayBody, q) {
			sc += 6
		}
		for _, tok := range tokens {
			if strings.Contains(hayTitle, tok) {
				sc += 4
			}
			if strings.Contains(hayBody, tok) {
				sc += 2
			}
		}
		// Character n-gram fallback for Chinese queries without spaces
		if sc == 0 {
			runes := []rune(q)
			if len(runes) >= 2 {
				hits := 0
				for i := 0; i < len(runes)-1; i++ {
					bg := string(runes[i : i+2])
					if strings.Contains(hayTitle, bg) || strings.Contains(hayBody, bg) {
						hits++
					}
				}
				if hits > 0 {
					sc = hits * 2
				}
			}
		}
		if sc > 0 {
			results = append(results, scored{item: m, score: sc})
		}
	}
	sort.SliceStable(results, func(i, j int) bool {
		return results[i].score > results[j].score
	})
	if len(results) > limit {
		results = results[:limit]
	}
	out := make([]HermesMemoryItem, len(results))
	for i, r := range results {
		out[i] = r.item
	}
	return out
}

func (s *HermesStore) SaveSkill(sk HermesSkill) HermesSkill {
	s.mu.Lock()
	defer s.mu.Unlock()
	if sk.ID == "" {
		sk.ID = fmt.Sprintf("skill-%d", time.Now().UnixNano()/1e6)
	}
	sk.UpdatedAt = time.Now().Format("2006-01-02 15:04")
	sk.Name = SanitizeMemoryContent(strings.TrimSpace(sk.Name))
	sk.Description = SanitizeMemoryContent(strings.TrimSpace(sk.Description))
	sk.StepsMarkdown = SanitizeMemoryContent(strings.TrimSpace(sk.StepsMarkdown))
	updated := false
	for i := range s.skills {
		if s.skills[i].ID == sk.ID || strings.EqualFold(s.skills[i].Name, sk.Name) {
			sk.ID = s.skills[i].ID
			sk.Uses = s.skills[i].Uses + 1
			s.skills[i] = sk
			updated = true
			break
		}
	}
	if !updated {
		if sk.Uses == 0 {
			sk.Uses = 1
		}
		s.skills = append([]HermesSkill{sk}, s.skills...)
	}
	s.saveLocked()
	return sk
}

func (s *HermesStore) ListSkills() []HermesSkill {
	s.mu.RLock()
	defer s.mu.RUnlock()
	cp := make([]HermesSkill, len(s.skills))
	copy(cp, s.skills)
	return cp
}

// BuildPromptContext injects relevant Hermes memories, skills, and USER.md preferences into the AI system prompt.
func (s *HermesStore) BuildPromptContext(userPrompt string) string {
	s.mu.RLock()
	pref := s.userPref
	skills := make([]HermesSkill, len(s.skills))
	copy(skills, s.skills)
	s.mu.RUnlock()

	hits := s.SearchMemory(userPrompt, "", 5)
	var b strings.Builder
	b.WriteString("### Hermes 本地设计师偏好 (USER.md)\n")
	b.WriteString(strings.TrimSpace(pref))
	b.WriteString("\n\n")
	if len(hits) > 0 {
		b.WriteString("### Hermes 检索到的历史图纸与项目记忆\n")
		for _, m := range hits {
			b.WriteString(fmt.Sprintf("- [%s | %s] %s: %s\n", m.Kind, m.CreatedAt, m.Title, m.Summary))
		}
		b.WriteString("\n")
	}
	if len(skills) > 0 {
		b.WriteString("### Hermes 可复用技能库\n")
		lim := len(skills)
		if lim > 6 {
			lim = 6
		}
		for i := 0; i < lim; i++ {
			b.WriteString(fmt.Sprintf("- %s (%s): %s\n", skills[i].Name, skills[i].Trigger, skills[i].Description))
		}
	}
	return b.String()
}
