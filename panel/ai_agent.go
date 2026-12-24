package main

import (
	"bytes"
	"encoding/json"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// AIPlan describes a previewable, undo-safe execution plan parsed from natural language.
type AIPlan struct {
	Command string `json:"command"`
	Title   string `json:"title"`
	Risk    string `json:"risk"`
	Summary string `json:"summary"`
	Source  string `json:"source"` // "local" or "llm"
}

// AIConfig holds optional OpenAI-compatible LLM settings stored at %APPDATA%\GeekLabHVAC\ai_config.json.
type AIConfig struct {
	APIBase string `json:"api_base"`
	APIKey  string `json:"api_key"`
	Model   string `json:"model"`
}

func containsAny(s string, subs ...string) bool {
	for _, sub := range subs {
		if strings.Contains(s, sub) {
			return true
		}
	}
	return false
}

// ParseNaturalIntent maps Chinese/English HVAC design natural-language prompts to
// concrete, previewable, undoable GeekLab CAD commands (100% offline, deterministic, <1ms).
func ParseNaturalIntent(prompt string) *AIPlan {
	q := strings.TrimSpace(prompt)
	if len([]rune(q)) < 3 {
		return nil
	}
	low := strings.ToLower(q)

	switch {
	case (containsAny(low, "编号", "重编", "重新编", "renumber") && containsAny(low, "重", "排序", "左到右", "上到下", "顺序", "renumber")):
		return &AIPlan{
			Command: "BHCP",
			Title:   "设备编号按左到右/上到下重新编号",
			Risk:    "批量修改 · 预览确认 + 支持UNDO",
			Summary: "框选文字按空间阅读顺序统一重编",
			Source:  "local",
		}
	case (containsAny(low, "面积", "房间") && containsAny(low, "统计", "办公", "excel", "表格", "识别", "负荷")):
		return &AIPlan{
			Command: "FJSB",
			Title:   "房间自动识别与面积/负荷统计导出Excel",
			Risk:    "只读统计 · 生成CAD表 + CSV",
			Summary: "识别闭合房间边界与名称，可按关键词过滤并导出Excel",
			Source:  "local",
		}
	case (containsAny(low, "对比", "比较", "变化", "变更", "diff") && containsAny(low, "底图", "建筑", "两版", "房间", "墙体", "diff")):
		return &AIPlan{
			Command: "DTDB",
			Title:   "新旧建筑底图智能对比与变更区域高亮",
			Risk:    "图层着色标注 · 支持UNDO",
			Summary: "绿标新增墙体门窗、红标已删构件、灰显无变化区域",
			Source:  "local",
		}
	case (containsAny(low, "设备表", "系统图") && containsAny(low, "平面", "一致", "核对", "数量")) || containsAny(low, "数量是否一致"):
		return &AIPlan{
			Command: "SBHD",
			Title:   "平面图与设备表/系统图数量一致性核对",
			Risk:    "只读核对 · 生成差异清单",
			Summary: "双向比对平面与表格设备编号，标出漏项与数量不符",
			Source:  "local",
		}
	case (containsAny(low, "图框", "图签") && containsAny(low, "日期", "今天", "项目", "修改", "统一", "阶段")):
		return &AIPlan{
			Command: "TQXG",
			Title:   "批量修改全图图签信息 (如设计日期改为今天)",
			Risk:    "批量修改 · 预览确认 + 支持UNDO",
			Summary: "自动扫描属性块与图签文字，一键统一设计日期或项目名",
			Source:  "local",
		}
	case containsAny(low, "pdf", "批量打印", "批量出图", "输出pdf", "打印图纸"):
		return &AIPlan{
			Command: "PLDY",
			Title:   "自动识别全部图框并按图号图名批量输出PDF",
			Risk:    "只读出图 · 批量生成PDF",
			Summary: "自动识别A0~A3混合尺寸图框，按[图号_图名.pdf]输出",
			Source:  "local",
		}
	case containsAny(low, "图纸目录", "生成目录"):
		return &AIPlan{
			Command: "TZML",
			Title:   "自动识别图框生成标准图纸目录+Excel",
			Risk:    "只读生成 · 插入目录表 + CSV",
			Summary: "提取所有图框图号/图名/图幅/比例生成目录",
			Source:  "local",
		}
	case containsAny(low, "拆分", "拆图", "单张dwg"):
		return &AIPlan{
			Command: "TZCF",
			Title:   "按图框批量拆分独立单张DWG",
			Risk:    "只读导出 · 原图完整保留",
			Summary: "将多图模型空间按图框拆分为独立DWG文件",
			Source:  "local",
		}
	case containsAny(low, "excel", "表格") && containsAny(low, "更新", "同步", "回写", "修改cad"):
		return &AIPlan{
			Command: "EXGX",
			Title:   "Excel数据差异预览并批量更新至CAD",
			Risk:    "批量修改 · 差异预览 + 支持UNDO",
			Summary: "按句柄或设备编号自动预览差异，确认后回写CAD",
			Source:  "local",
		}
	case containsAny(low, "excel", "csv") && containsAny(low, "导入", "绘表"):
		return &AIPlan{
			Command: "BGDR",
			Title:   "Excel/CSV表格一键导入绘入CAD",
			Risk:    "绘图生成 · 支持UNDO",
			Summary: "自动匹配列宽生成标准国标工程表格",
			Source:  "local",
		}
	case containsAny(low, "excel", "csv") && containsAny(low, "导出", "提取"):
		return &AIPlan{
			Command: "BGDC",
			Title:   "CAD表格自动聚类行列导出Excel",
			Risk:    "只读导出 · 生成CSV",
			Summary: "自动识别CAD文字行列结构导出Excel UTF-8 CSV",
			Source:  "local",
		}
	case containsAny(low, "审图", "校核", "全面检查", "出图检查", "查错"):
		return &AIPlan{
			Command: "STJC",
			Title:   "智能图纸综合审图自检与问题定位",
			Risk:    "只读检查 · 红圈标记 + 双击定位",
			Summary: "一次排查重号、重叠字、旧项目名、未闭合区与错字",
			Source:  "local",
		}
	case containsAny(low, "灰显", "变灰", "置灰", "淡显"):
		return &AIPlan{
			Command: "DTCL",
			Title:   "建筑底图一键深度灰显与锁定",
			Risk:    "批量修改 · 支持UNDO",
			Summary: "图层、实体强改色及非暖通图块统一8号灰锁定",
			Source:  "local",
		}
	case containsAny(low, "清理底图", "底图清理", "清理图纸"):
		return &AIPlan{
			Command: "DTQL",
			Title:   "建筑底图一键深度清理与瘦身",
			Risk:    "批量清理 · 保护H-*暖通层",
			Summary: "清理无用填充/零长线并执行全量Purge",
			Source:  "local",
		}
	case containsAny(low, "重复编号", "编号重复", "遗漏编号", "漏号", "重号"):
		return &AIPlan{
			Command: "BHJC",
			Title:   "设备/图纸编号重复与遗漏自动检查",
			Risk:    "只读检查 · 红圈标记",
			Summary: "按前缀自动识别重号与断号并输出检查报告",
			Source:  "local",
		}
	case containsAny(low, "翻译", "英文", "中英双语"):
		return &AIPlan{
			Command: "WZFY",
			Title:   "暖通专业中英文离线批量互译",
			Risk:    "批量修改 · 支持UNDO",
			Summary: "内置暖通工程专业词典，支持中译英/英译中/双语",
			Source:  "local",
		}
	case containsAny(low, "错别字", "错字", "废止规范"):
		return &AIPlan{
			Command: "WZCT",
			Title:   "设计说明错别字与废止国标规范检查",
			Risk:    "检查/可选修复 · 支持UNDO",
			Summary: "排查暖通常见错别字与过期国标号",
			Source:  "local",
		}
	case containsAny(low, "避让", "重叠文字", "文字重叠"):
		return &AIPlan{
			Command: "WZBR",
			Title:   "重叠文字自动迭代避让推开",
			Risk:    "批量修改 · 支持UNDO",
			Summary: "检测文字包围盒冲突并自动微调避让",
			Source:  "local",
		}
	case containsAny(low, "等距", "均匀排列"):
		return &AIPlan{
			Command: "DXDJ",
			Title:   "对象批量水平/竖直等距排列",
			Risk:    "批量修改 · 支持UNDO",
			Summary: "按首尾均分或固定间距自动等距排布对象",
			Source:  "local",
		}
	case containsAny(low, "节能", "回收期", "节电"):
		return &AIPlan{
			Command: "JNJS",
			Title:   "暖通节能、年节电量与投资回收期计算",
			Risk:    "工程计算 · 可插表/CSV",
			Summary: "计算COP提升后的年节电量、减碳与静态回收期",
			Source:  "local",
		}
	case containsAny(low, "换算", "冷吨", "cfm", "btu"):
		return &AIPlan{
			Command: "DWHS",
			Title:   "暖通工程全能单位换算器",
			Risk:    "工程计算 · 可插表",
			Summary: "压力/流量/功率冷量/温度即时换算",
			Source:  "local",
		}
	case containsAny(low, "焓湿图", "空气处理", "一次回风"):
		return &AIPlan{
			Command: "HXTU",
			Title:   "CAD直接绘制全矢量高精度焓湿图",
			Risk:    "绘图生成 · 支持UNDO",
			Summary: "支持国标135度i-d与ASHRAE正交双坐标系",
			Source:  "local",
		}
	case containsAny(low, "排烟", "加压送风"):
		return &AIPlan{
			Command: "PYJS",
			Title:   "GB 51251-2017 机械排烟计算与强条校核",
			Risk:    "工程计算 · 可插表/CSV",
			Summary: "计算排烟量、补风量、最小清晰高度与单口Vmax",
			Source:  "local",
		}
	case containsAny(low, "线长", "总长度", "管线长度", "zcd"):
		return &AIPlan{
			Command: "XJCC",
			Title:   "分图层管线长度自动汇总统计与导出CSV",
			Risk:    "只读统计 · 可插表/CSV",
			Summary: "统计选中直线/多段线/弧长按图层输出汇总表",
			Source:  "local",
		}
	case containsAny(low, "留洞", "孔洞", "穿墙洞"):
		return &AIPlan{
			Command: "FGLD",
			Title:   "风管/水管穿墙穿板预留孔洞生成与提资表",
			Risk:    "绘图生成 · 可导出CSV",
			Summary: "自动按保温层余量圆整留洞尺寸并出提资表",
			Source:  "local",
		}
	case containsAny(low, "管综", "碰撞", "冲突"):
		return &AIPlan{
			Command: "FGPZ",
			Title:   "机电管综平面交叉碰撞扫描与核查表",
			Risk:    "只读扫描 · 标圈出表",
			Summary: "检测风管与水管/桥架交叉点并自动标圈",
			Source:  "local",
		}
	case containsAny(low, "最不利环路", "风管计算书", "风管阻力"):
		return &AIPlan{
			Command: "FGYL",
			Title:   "风管系统最不利环路详细阻力计算书",
			Risk:    "工程计算 · 可插表/CSV",
			Summary: "计算各段沿程/局阻并给出含15%富裕风机全压",
			Source:  "local",
		}
	case containsAny(low, "扬程", "水泵扬程", "水管计算书"):
		return &AIPlan{
			Command: "SGYL",
			Title:   "空调水系统最不利环路与水泵扬程计算书",
			Risk:    "工程计算 · 可插表/CSV",
			Summary: "汇总管段压降、主机末端压降与1.1安全系数扬程",
			Source:  "local",
		}
	case containsAny(low, "方框删除", "框删", "裁剪删除"):
		return &AIPlan{
			Command: "FKSX",
			Title:   "方框内外图元批量裁剪删除",
			Risk:    "批量清理 · 预览确认+UNDO",
			Summary: "保留或删除矩形框内/框外全部图元",
			Source:  "local",
		}
	case containsAny(low, "倒字", "归正", "文字反转"):
		return &AIPlan{
			Command: "WZJX",
			Title:   "倒字与斜字一键归正为国标可读角度",
			Risk:    "批量修改 · 支持UNDO",
			Summary: "自动消除镜像倒字并保护MTEXT矢量",
			Source:  "local",
		}
	case containsAny(low, "防烟分区"):
		return &AIPlan{
			Command: "PYFQ",
			Title:   "GB 51251-2017 防烟分区面积与最长边核查",
			Risk:    "只读核查 · 超限标圈",
			Summary: "按空间净高自动校验防烟分区面积与长边限值",
			Source:  "local",
		}
	case containsAny(low, "提资", "建筑结构电气"):
		return &AIPlan{
			Command: "GCTZ",
			Title:   "暖通向建筑/结构/电气三专业提资汇总表",
			Risk:    "生成表格 · 可导出CSV",
			Summary: "一键输出机房面积/设备荷载/消防用电提资单",
			Source:  "local",
		}
	}
	return nil
}

func aiConfigPath() string {
	base := os.Getenv("APPDATA")
	if base == "" {
		home, err := os.UserHomeDir()
		if err != nil {
			return ""
		}
		base = home
	}
	return filepath.Join(base, "GeekLabHVAC", "ai_config.json")
}

// TryOptionalLLM queries a user-configured OpenAI-compatible endpoint if %APPDATA%\GeekLabHVAC\ai_config.json exists.
// Falls back cleanly to ParseNaturalIntent when unconfigured or offline.
func TryOptionalLLM(prompt string) *AIPlan {
	p := aiConfigPath()
	raw, err := os.ReadFile(p)
	if err != nil {
		return ParseNaturalIntent(prompt)
	}
	var cfg AIConfig
	if err := json.Unmarshal(raw, &cfg); err != nil || cfg.APIBase == "" || cfg.APIKey == "" {
		return ParseNaturalIntent(prompt)
	}
	if cfg.Model == "" {
		cfg.Model = "gpt-4o-mini"
	}
	reqBody := map[string]interface{}{
		"model": cfg.Model,
		"messages": []map[string]string{
			{"role": "system", "content": "You map Chinese HVAC CAD requests to one JSON object {\"command\":\"CODE\",\"title\":\"...\",\"risk\":\"...\",\"summary\":\"...\"} from GeekLab commands (DTDB,DTCL,DTQL,FJSB,BHCP,BHJC,WZTZ,BZDQ,WZBR,WZFY,WZCT,BGDC,BGDR,EXGX,EXDB,STJC,SBHD,TQXG,TZML,PLDY,TZCF,FD,SG,FLJS,SLJS,HXTU,JNJS,DWHS,PYJS). Output JSON only."},
			{"role": "user", "content": prompt},
		},
		"temperature": 0.0,
	}
	b, _ := json.Marshal(reqBody)
	client := &http.Client{Timeout: 6 * time.Second}
	req, err := http.NewRequest("POST", strings.TrimRight(cfg.APIBase, "/")+"/chat/completions", bytes.NewReader(b))
	if err != nil {
		return ParseNaturalIntent(prompt)
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+cfg.APIKey)
	resp, err := client.Do(req)
	if err != nil {
		return ParseNaturalIntent(prompt)
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return ParseNaturalIntent(prompt)
	}
	var parsed struct {
		Choices []struct {
			Message struct {
				Content string `json:"content"`
			} `json:"message"`
		} `json:"choices"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&parsed); err != nil || len(parsed.Choices) == 0 {
		return ParseNaturalIntent(prompt)
	}
	content := strings.TrimSpace(parsed.Choices[0].Message.Content)
	content = strings.TrimPrefix(content, "```json")
	content = strings.TrimPrefix(content, "```")
	content = strings.TrimSuffix(content, "```")
	var plan AIPlan
	if err := json.Unmarshal([]byte(strings.TrimSpace(content)), &plan); err != nil || plan.Command == "" {
		return ParseNaturalIntent(prompt)
	}
	plan.Command = strings.ToUpper(strings.TrimSpace(plan.Command))
	plan.Source = "llm"
	return &plan
}
