package main

import (
	"archive/zip"
	"bytes"
	"encoding/xml"
	"fmt"
	"math"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

// Pure-Go Zero-Dependency OpenXML (.xlsx) Excel Workbook Generator with styled headers
// and live Excel =SUM(...) formulas for GeekLab HVAC engineering calculation sheets.

func xmlEsc(s string) string {
	var b bytes.Buffer
	_ = xml.EscapeText(&b, []byte(s))
	return b.String()
}

func colLetter(idx int) string {
	res := ""
	idx++
	for idx > 0 {
		rem := (idx - 1) % 26
		res = string(rune('A'+rem)) + res
		idx = (idx - 1) / 26
	}
	return res
}

func toFloatAny(v interface{}) (float64, bool) {
	switch x := v.(type) {
	case float64:
		if math.IsNaN(x) || math.IsInf(x, 0) {
			return 0, false
		}
		return x, true
	case int:
		return float64(x), true
	case int64:
		return float64(x), true
	case string:
		s := strings.TrimSpace(x)
		if s == "" {
			return 0, false
		}
		f, err := strconv.ParseFloat(s, 64)
		return f, err == nil
	default:
		return 0, false
	}
}

// BuildXLSXBytes generates a genuine OpenXML .xlsx workbook from a CalcSheet with live =SUM() formulas.
func BuildXLSXBytes(sheet CalcSheet) ([]byte, error) {
	var buf bytes.Buffer
	zw := zip.NewWriter(&buf)

	writePart := func(name, content string) error {
		w, err := zw.Create(name)
		if err != nil {
			return err
		}
		_, err = w.Write([]byte(content))
		return err
	}

	if err := writePart("[Content_Types].xml", `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
  <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
</Types>`); err != nil {
		return nil, err
	}

	if err := writePart("_rels/.rels", `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>`); err != nil {
		return nil, err
	}

	if err := writePart("xl/_rels/workbook.xml.rels", `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>`); err != nil {
		return nil, err
	}

	sheetName := sheet.Title
	if sheetName == "" {
		sheetName = "暖通计算表"
	}
	// Excel sheet names max 31 runes, no : \ / ? * [ ]
	for _, ch := range []string{":", "\\", "/", "?", "*", "[", "]"} {
		sheetName = strings.ReplaceAll(sheetName, ch, "_")
	}
	if rs := []rune(sheetName); len(rs) > 28 {
		sheetName = string(rs[:28])
	}

	if err := writePart("xl/workbook.xml", fmt.Sprintf(`<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets><sheet name="%s" sheetId="1" r:id="rId1"/></sheets>
</workbook>`, xmlEsc(sheetName))); err != nil {
		return nil, err
	}

	// Clean Apple HIG monochrome + blue header Excel styles:
	// style 0: default | 1: title | 2: subtitle | 3: header | 4: data cell | 5: total row
	if err := writePart("xl/styles.xml", `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <fonts count="4">
    <font><sz val="10"/><name val="Microsoft YaHei"/></font>
    <font><b/><sz val="13"/><color rgb="FF111827"/><name val="Microsoft YaHei"/></font>
    <font><b/><sz val="10"/><color rgb="FFFFFFFF"/><name val="Microsoft YaHei"/></font>
    <font><b/><sz val="10"/><color rgb="FF0062CE"/><name val="Microsoft YaHei"/></font>
  </fonts>
  <fills count="4">
    <fill><patternFill patternType="none"/></fill>
    <fill><patternFill patternType="gray125"/></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FF0071EC"/></patternFill></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FFF2F2F7"/></patternFill></fill>
  </fills>
  <borders count="2">
    <border><left/><right/><top/><bottom/><diagonal/></border>
    <border>
      <left style="thin"><color rgb="FFD1D5DB"/></left>
      <right style="thin"><color rgb="FFD1D5DB"/></right>
      <top style="thin"><color rgb="FFD1D5DB"/></top>
      <bottom style="thin"><color rgb="FFD1D5DB"/></bottom>
    </border>
  </borders>
  <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
  <cellXfs count="6">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
    <xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0"/>
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
    <xf numFmtId="0" fontId="2" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
    <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"/>
    <xf numFmtId="0" fontId="3" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>
  </cellXfs>
</styleSheet>`); err != nil {
		return nil, err
	}

	var ws strings.Builder
	ws.WriteString(`<?xml version="1.0" encoding="UTF-8" standalone="yes"?>`)
	ws.WriteString(`<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">`)

	// Column widths
	ws.WriteString(`<cols>`)
	for i, col := range sheet.Columns {
		w := 16.0
		if i == 0 {
			w = 22.0
		} else if len([]rune(col.Label)) > 6 {
			w = 20.0
		}
		ws.WriteString(fmt.Sprintf(`<col min="%d" max="%d" width="%.1f" customWidth="1"/>`, i+1, i+1, w))
	}
	ws.WriteString(`</cols><sheetData>`)

	// Row 1: Title
	ws.WriteString(fmt.Sprintf(`<row r="1" ht="24" customHeight="1"><c r="A1" t="inlineStr" s="1"><is><t>%s</t></is></c></row>`,
		xmlEsc("GeekLab 暖通社 v7.0 — "+sheet.Title)))

	// Row 2: Subtitle & timestamp
	sub := sheet.Sub
	if sub == "" {
		sub = "由 GeekLab 暖通社 Hermes AI 工程计算引擎自动生成 · 作者: 彭工"
	}
	ws.WriteString(fmt.Sprintf(`<row r="2"><c r="A2" t="inlineStr" s="2"><is><t>%s (%s)</t></is></c></row>`,
		xmlEsc(sub), time.Now().Format("2006-01-02 15:04")))

	// Row 4: Column headers
	ws.WriteString(`<row r="4" ht="22" customHeight="1">`)
	for ci, col := range sheet.Columns {
		lbl := col.Label
		if col.Unit != "" {
			lbl += " (" + col.Unit + ")"
		}
		ref := fmt.Sprintf("%s4", colLetter(ci))
		ws.WriteString(fmt.Sprintf(`<c r="%s" t="inlineStr" s="3"><is><t>%s</t></is></c>`, ref, xmlEsc(lbl)))
	}
	ws.WriteString(`</row>`)

	// Rows 5..N: Data rows
	startRow := 5
	for ri, row := range sheet.Rows {
		rNum := startRow + ri
		ws.WriteString(fmt.Sprintf(`<row r="%d">`, rNum))
		for ci, col := range sheet.Columns {
			ref := fmt.Sprintf("%s%d", colLetter(ci), rNum)
			val, exists := row[col.Key]
			if !exists || val == nil {
				ws.WriteString(fmt.Sprintf(`<c r="%s" t="inlineStr" s="4"><is><t></t></is></c>`, ref))
				continue
			}
			if sVal, ok := val.(string); ok && strings.HasPrefix(strings.TrimSpace(sVal), "=") {
				// Explicit Excel formula
				ws.WriteString(fmt.Sprintf(`<c r="%s" s="4"><f>%s</f></c>`, ref, xmlEsc(strings.TrimPrefix(strings.TrimSpace(sVal), "="))))
			} else if col.Numeric {
				if fv, ok := toFloatAny(val); ok {
					ws.WriteString(fmt.Sprintf(`<c r="%s" s="4"><v>%.4g</v></c>`, ref, fv))
				} else {
					ws.WriteString(fmt.Sprintf(`<c r="%s" t="inlineStr" s="4"><is><t>%s</t></is></c>`, ref, xmlEsc(fmt.Sprint(val))))
				}
			} else {
				ws.WriteString(fmt.Sprintf(`<c r="%s" t="inlineStr" s="4"><is><t>%s</t></is></c>`, ref, xmlEsc(fmt.Sprint(val))))
			}
		}
		ws.WriteString(`</row>`)
	}

	// Summary row with LIVE Excel =SUM() formulas!
	if len(sheet.Rows) > 0 {
		endRow := startRow + len(sheet.Rows) - 1
		sumRow := endRow + 1
		ws.WriteString(fmt.Sprintf(`<row r="%d" ht="20" customHeight="1">`, sumRow))
		for ci, col := range sheet.Columns {
			ref := fmt.Sprintf("%s%d", colLetter(ci), sumRow)
			if ci == 0 {
				ws.WriteString(fmt.Sprintf(`<c r="%s" t="inlineStr" s="5"><is><t>合计 / TOTAL</t></is></c>`, ref))
			} else if col.Sum {
				cl := colLetter(ci)
				formula := fmt.Sprintf("SUM(%s%d:%s%d)", cl, startRow, cl, endRow)
				// Precompute cached value so readers without Excel recalc also display exact total!
				total := 0.0
				for _, row := range sheet.Rows {
					if fv, ok := toFloatAny(row[col.Key]); ok {
						total += fv
					}
				}
				ws.WriteString(fmt.Sprintf(`<c r="%s" s="5"><f>%s</f><v>%.4f</v></c>`, ref, formula, total))
			} else {
				ws.WriteString(fmt.Sprintf(`<c r="%s" t="inlineStr" s="5"><is><t>—</t></is></c>`, ref))
			}
		}
		ws.WriteString(`</row>`)
		if sheet.Notes != "" {
			ws.WriteString(fmt.Sprintf(`<row r="%d"><c r="A%d" t="inlineStr"><is><t>备注: %s</t></is></c></row>`, sumRow+2, sumRow+2, xmlEsc(sheet.Notes)))
		}
	}

	ws.WriteString(`</sheetData></worksheet>`)
	if err := writePart("xl/worksheets/sheet1.xml", ws.String()); err != nil {
		return nil, err
	}
	if err := zw.Close(); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

// SaveCalcWorkbook writes a real .xlsx file into outputsDir and returns the path.
func SaveCalcWorkbook(outputsDir string, sheet CalcSheet) (string, error) {
	raw, err := BuildXLSXBytes(sheet)
	if err != nil {
		return "", err
	}
	_ = os.MkdirAll(outputsDir, 0o755)
	safe := strings.Map(func(r rune) rune {
		if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '_' || r == '-' || r > 127 {
			return r
		}
		return '_'
	}, sheet.Title)
	if safe == "" {
		safe = "HVAC_Calc"
	}
	fname := fmt.Sprintf("%s_%s.xlsx", safe, time.Now().Format("20060102_150405"))
	fullPath := filepath.Join(outputsDir, fname)
	if err := os.WriteFile(fullPath, raw, 0o644); err != nil {
		return "", err
	}
	return fullPath, nil
}

// DefaultCalcSheets returns 4 ready-to-configure Chinese GB HVAC calculation sheet templates.
func DefaultCalcSheets() []CalcSheet {
	return []CalcSheet{
		{
			ID:    "room_loads",
			Title: "房间空调冷热负荷与新风计算表",
			Sub:   "依据 GB 50736-2012《民用建筑供暖通风与空气调节设计规范》",
			Columns: []CalcSheetColumn{
				{Key: "room", Label: "房间名称"},
				{Key: "area", Label: "面积", Unit: "m²", Numeric: true, Sum: true},
				{Key: "height", Label: "层高", Unit: "m", Numeric: true},
				{Key: "qc_idx", Label: "冷指标", Unit: "W/m²", Numeric: true},
				{Key: "qc_kw", Label: "总冷负荷", Unit: "kW", Numeric: true, Sum: true},
				{Key: "qh_kw", Label: "总热负荷", Unit: "kW", Numeric: true, Sum: true},
				{Key: "fa_m3h", Label: "设计新风量", Unit: "m³/h", Numeric: true, Sum: true},
				{Key: "equip", Label: "建议末端"},
			},
			Rows: []map[string]interface{}{
				{"room": "一层开放办公区01", "area": 120.0, "height": 3.6, "qc_idx": 115.0, "qc_kw": 13.8, "qh_kw": 9.0, "fa_m3h": 450.0, "equip": "4×FP-102"},
				{"room": "一层开放办公区02", "area": 85.0, "height": 3.6, "qc_idx": 115.0, "qc_kw": 9.78, "qh_kw": 6.38, "fa_m3h": 330.0, "equip": "3×FP-102"},
				{"room": "多功能会议室", "area": 65.0, "height": 3.6, "qc_idx": 160.0, "qc_kw": 10.4, "qh_kw": 6.18, "fa_m3h": 660.0, "equip": "2×FP-136 + 新风"},
				{"room": "公共走廊与门厅", "area": 150.0, "height": 3.6, "qc_idx": 75.0, "qc_kw": 11.25, "qh_kw": 7.5, "fa_m3h": 300.0, "equip": "3×FP-102"},
			},
			Notes: "点击导出 Excel 自动附带实时 =SUM() 合计公式，可直接贴入施工图或提资表。",
		},
		{
			ID:    "duct_hydraulics",
			Title: "空调风管水力阻力计算表",
			Sub:   "依据 GB 50243-2016 镀锌钢板风管沿程与局部阻力校核",
			Columns: []CalcSheetColumn{
				{Key: "seg", Label: "管段编号"},
				{Key: "q_m3h", Label: "风量", Unit: "m³/h", Numeric: true},
				{Key: "size", Label: "风管截面", Unit: "mm"},
				{Key: "vel", Label: "风速", Unit: "m/s", Numeric: true},
				{Key: "len", Label: "管段长度", Unit: "m", Numeric: true, Sum: true},
				{Key: "rm", Label: "比摩阻", Unit: "Pa/m", Numeric: true},
				{Key: "zeta", Label: "局部阻力系数", Numeric: true},
				{Key: "dp_pa", Label: "总阻力", Unit: "Pa", Numeric: true, Sum: true},
			},
			Rows: []map[string]interface{}{
				{"seg": "D1 主干管(机房出口)", "q_m3h": 12000.0, "size": "1000×500", "vel": 6.67, "len": 14.0, "rm": 0.92, "zeta": 2.4, "dp_pa": 76.9},
				{"seg": "D2 走廊主风管", "q_m3h": 7200.0, "size": "800×400", "vel": 6.25, "len": 18.0, "rm": 0.98, "zeta": 1.8, "dp_pa": 59.8},
				{"seg": "D3 办公区支干管", "q_m3h": 3600.0, "size": "500×320", "vel": 6.25, "len": 12.0, "rm": 1.38, "zeta": 2.2, "dp_pa": 68.1},
				{"seg": "D4 末端支管+散流器", "q_m3h": 1200.0, "size": "320×200", "vel": 5.21, "len": 6.0, "rm": 1.65, "zeta": 3.5, "dp_pa": 66.9},
			},
			Notes: "风机全压选型 = 最不利环路总阻力 × 1.15 安全系数 + 机组机内阻力。",
		},
		{
			ID:    "chiller_plant",
			Title: "制冷机房主机与水泵设备选型汇总表",
			Sub:   "依据 GB 50189-2015 公共建筑节能标准 (7/12℃ 冷冻水, 32/37℃ 冷却水)",
			Columns: []CalcSheetColumn{
				{Key: "tag", Label: "设备编号"},
				{Key: "name", Label: "设备名称与型号"},
				{Key: "qty", Label: "台数", Numeric: true, Sum: true},
				{Key: "cap_kw", Label: "单台冷量", Unit: "kW", Numeric: true, Sum: true},
				{Key: "flow", Label: "额定流量", Unit: "m³/h", Numeric: true, Sum: true},
				{Key: "head", Label: "扬程/压降", Unit: "m/kPa", Numeric: true},
				{Key: "power", Label: "单台功率", Unit: "kW", Numeric: true, Sum: true},
				{Key: "brand", Label: "参考厂家"},
			},
			Rows: []map[string]interface{}{
				{"tag": "CH-1~2", "name": "变频离心式冷水机组 (COP 6.1)", "qty": 2, "cap_kw": 1400.0, "flow": 240.8, "head": 65.0, "power": 229.5, "brand": "开利 Carrier / 格力"},
				{"tag": "CHWP-1~3", "name": "端吸变频冷冻水泵 (2用1备)", "qty": 3, "cap_kw": 0.0, "flow": 265.0, "head": 32.0, "power": 37.0, "brand": "格兰富 / 威乐"},
				{"tag": "CWP-1~3", "name": "端吸冷却水泵 (2用1备)", "qty": 3, "cap_kw": 0.0, "flow": 310.0, "head": 28.0, "power": 37.0, "brand": "格兰富 / 威乐"},
				{"tag": "CT-1~2", "name": "横流低噪声方形冷却塔", "qty": 2, "cap_kw": 1750.0, "flow": 325.0, "head": 0.0, "power": 11.0, "brand": "BAC / 良机"},
			},
			Notes: "冷水机组配电功率按满负荷核算，水泵流量取 1.10 富余系数。",
		},
		{
			ID:    "pump_head",
			Title: "冷冻水系统最不利环路水泵扬程计算表",
			Sub:   "含冷机蒸发器、主干管沿程、阀门附件及末端表冷器压降",
			Columns: []CalcSheetColumn{
				{Key: "item", Label: "阻力分项"},
				{Key: "dn", Label: "管径/规格"},
				{Key: "len_m", Label: "长度", Unit: "m", Numeric: true, Sum: true},
				{Key: "rm", Label: "比摩阻", Unit: "Pa/m", Numeric: true},
				{Key: "dp_kpa", Label: "压降", Unit: "kPa", Numeric: true, Sum: true},
				{Key: "head_m", Label: "折算扬程", Unit: "mH₂O", Numeric: true, Sum: true},
				{Key: "remark", Label: "备注"},
			},
			Rows: []map[string]interface{}{
				{"item": "冷水机组蒸发器压降", "dn": "DN250", "len_m": 0.0, "rm": 0.0, "dp_kpa": 65.0, "head_m": 6.63, "remark": "按厂家样本"},
				{"item": "机房供回水总管+分集水器", "dn": "DN250", "len_m": 45.0, "rm": 160.0, "dp_kpa": 28.0, "head_m": 2.86, "remark": "含止回/蝶阀/Y滤"},
				{"item": "主立管与最不利水平干管", "dn": "DN150", "len_m": 160.0, "rm": 190.0, "dp_kpa": 52.0, "head_m": 5.31, "remark": "含30%局部阻力"},
				{"item": "末端组合式空调机组表冷器+二通阀", "dn": "DN65", "len_m": 20.0, "rm": 210.0, "dp_kpa": 75.0, "head_m": 7.65, "remark": "含动态平衡电动阀"},
				{"item": "安全裕量 (15%)", "dn": "—", "len_m": 0.0, "rm": 0.0, "dp_kpa": 33.0, "head_m": 3.37, "remark": "GB 50736 推荐"},
			},
			Notes: "总设计扬程约 25.8 mH₂O，可选额定扬程 28~30 m 变频离心泵。",
		},
	}
}
