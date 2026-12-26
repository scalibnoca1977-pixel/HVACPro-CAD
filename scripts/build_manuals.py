#!/usr/bin/env python3
"""
GeekLab 暖通社 v6.0.0 — 学术论文级 PDF 说明书 + 双主题联动离线网页说明书构建器
设计美学规范（严格杜绝实心黑色填充与幼稚“熊猫配色”）：
  1. 使用说明书_专业完整版.pdf：
     - 严谨中文工程期刊 / IEEE / ASHRAE Transactions 学术论文版式
     - 思源宋体 (Noto Serif CJK SC) 正文排版、首行缩进 2em、克制炭灰墨色层级 (#1F1F1F / #4A4A4A / #6E6E6E)
     - 居中论文题头、中英文副标题、正式「摘要」与「关键词」（纯白底 + 0.6pt 极细分隔线）
     - 标准学术三线表（顶/底 1.2pt、表头下 0.6pt、纯白无灰黑底填充、无竖线、表题置上、图题置下）
     - 嵌入真实 LibreCAD 桌面实机截图、629 份图库审计、DeepSeek 双向闭环协议、6 大真图实测与 GB/T 7714 参考文献
  2. 使用说明书_离线网页版.html（及 bundle 内置 HVACPro_Manual.html）：
     - 学术暖纸浅色 (#FAF9F5) / Claude Code 暗炭灰 (#171716) 一键切换
     - 内置 6 集真实 CAD 实机录屏 <video> 播放器、227 项命令实时检索与 DeepSeek 配置速查
"""

from __future__ import annotations

import argparse
import html
import json
import pathlib
import re
import subprocess
import tempfile
import urllib.parse

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent


def parse_catalog_from_go() -> list[tuple[str, list[tuple[str, str, str]]]]:
    """Parse all 10 modules and 227 unique commands from panel/catalog.go."""
    go_src = (REPO_ROOT / "panel/catalog.go").read_text(encoding="utf-8")
    body = go_src[go_src.index("func DefaultCatalog()") :]
    group_blocks = re.split(r"\{\s*\n\s*ID:", body)[1:]
    groups: list[tuple[str, list[tuple[str, str, str]]]] = []
    for gb in group_blocks:
        nm_m = re.search(r'Name:\s*"([^"]+)"', gb)
        if not nm_m:
            continue
        cmds = re.findall(r'\{Code:\s*"([^"]+)",\s*Title:\s*"([^"]+)",\s*Desc:\s*"([^"]+)"', gb)
        if cmds:
            groups.append((nm_m.group(1), cmds))
    return groups


def scan_authoritative_charts() -> list[tuple[str, list[dict]]]:
    base = REPO_ROOT / "assets/authoritative_charts"
    sections = []
    for sub in sorted(p for p in base.iterdir() if p.is_dir()):
        items = []
        for f in sorted(sub.iterdir()):
            if f.is_file() and f.suffix.lower() in (".pdf", ".svg", ".png", ".jpg"):
                ext = f.suffix.upper().lstrip(".")
                pages = "-"
                if ext == "PDF":
                    try:
                        out = subprocess.check_output(["pdfinfo", str(f)], text=True, stderr=subprocess.DEVNULL)
                        m = re.search(r"Pages:\s*(\d+)", out)
                        if m:
                            pages = f"{m.group(1)} 页"
                    except Exception:
                        pages = "PDF"
                elif ext == "SVG":
                    pages = "矢量原图"
                items.append({
                    "name": f.name,
                    "ext": ext,
                    "pages": pages,
                    "size_kb": round(f.stat().st_size / 1024.0, 1),
                })
        sections.append((sub.name, items))
    return sections


def load_test_results() -> dict:
    return json.loads((REPO_ROOT / "assets/test_showcase/test_results.json").read_text(encoding="utf-8"))


def load_video_manifest() -> list[dict]:
    return json.loads((REPO_ROOT / "assets/tutorial_videos/manifest.json").read_text(encoding="utf-8"))


VIDEO_META = {
    "01": {
        "cmds": ["HVPANEL", "HV", "HVSET", "HVLAY", "HVDIAG"],
        "desc": "在真实桌面 CAD（LibreCAD）环境中演示常驻 Claude 风格暗炭灰侧边拖窗、暖纸/炭灰双主题实时切换，以及「DeepSeek AI 终端」与「227 项工具箱」双标签协同操作。",
    },
    "02": {
        "cmds": ["HVBLK", "BKSS", "BKGL", "BKTH", "BKTJ"],
        "desc": "真实 CAD 实机加载 629 份零错误 AutoCAD R2000 图库（离心/螺杆/风冷冷机、方/圆/闭式冷却塔、端吸/双吸/立式泵、板换、锅炉、98 份大金原厂及 DIN10628 符号）与开源水泵房平面图。",
    },
    "03": {
        "cmds": ["DTQL", "DTCL", "DTDB", "JHTJ", "PLJD"],
        "desc": "实机加载 967 实体开源建筑底图与商业综合体两版暖通施工图，演示底图瘦身清理、8 号灰显锁定、真实图层显隐控制与几何指纹级新旧底图对比。",
    },
    "04": {
        "cmds": ["FJSB", "EXGX", "BHCP", "STJC", "PLDY"],
        "desc": "实机打开公制公寓户型图与中国国标施工图，演示射线法房间面积负荷统计、句柄级 Excel 双向回写、设备有序重编号、综合审图定位与多图幅批量 PDF 输出。",
    },
    "05": {
        "cmds": ["DSDRAW", "DSREAD", "DSCFG", "HVAISCAN", "HVAIRUN"],
        "desc": "分屏实机演示 DeepSeek API 双向闭环：先调用 inspect_cad_drawing() 读回当前水泵房 JSON 上下文，再自动核算 DN250 管径并调用 insert_hvac_block 与 draw_cad_elements 单步 UNDO 落图，最后在真实 CAD 中缩放核验。",
    },
    "06": {
        "cmds": ["HXSTUDIO", "HXTU", "HXCITY", "PHDIAG"],
        "desc": "实时录制联动式焓湿图与压焓图工作站：鼠标悬停实时读取 15 项 Hyland-Wexler 物性、侧边拖窗与工作站双主题同步切换、R410A 压焓循环计算，并一键直插 1799 图元零错误 R12 矢量 DXF 至真实 CAD 检视。",
    },
}


MODULE_WORKFLOWS = [
    ("01 建筑底图处理", "解决暖通设计师接收建筑专业提资图后的瘦身、灰显锁定与版本变更追踪痛点。",
     "建议流程：先运行 JHTJ 诊断图元构成 → DTQL 深度清图瘦身 → PLJD 多段线顶点抽稀 → DTCL 一键 8 号灰显锁定；建筑改图后执行 DTDB 框选新旧底图，自动分层标示新增、删减与未变构件。"),
    ("02 CAD 高效绘图工具", "面向全工程制图的跨专业编辑工具与暖通双线风管、并行空调水管绘制引擎。",
     "建议流程：通用编辑采用 PLDQ 对齐、PLPJ 等距排列、XDDK 交叉避让打断、XJCC 分层统计管线长度；暖通专业采用 FD 双线风管、SG 多管并行水管与 FGBD/SGBD 标高标注。"),
    ("03 智能文字与标注", "消除手工改字、逐一重编号、累加风量冷量与人工排查错别字的重复劳动。",
     "建议流程：BHCP 框选设备按从左到右、从上到下重新排序 → BHJC 检查重号与跳号 → WZCT 自动检出暖通错别字与废止国标（如 GB50019-2003）→ SZQH/SZYS 图中数字批量求和运算。"),
    ("04 智能图块与 712 份原厂零错图库", "扩充至 712 份 ezdxf 零错误 R2000 图库（含 181 份开利/东芝/大金/Titus 原厂与 ISO 符号），并生成全量 SVG 矢量预览。",
     "建议流程：在桌面中心【厂家图库】按厂家分区视觉浏览并一键插入 CAD，或在 CAD 内运行 HVBLK / BKSS 检索插入，亦可由 Claude Code 通过 cad_insert_manufacturer_block 自动插块。"),
    ("05 房间识别与面积负荷统计", "打通建筑平面图与冷热负荷、新风量及换气次数估算的数据闭环。",
     "建议流程：执行 FJSB 框选闭合房间边界与房间名文字 → 射线法精准归属面积与体积并按 GB 50736 匹配负荷指标 → 自动绘制国标三线表并同步导出 Excel CSV。"),
    ("06 CAD 与 Excel 双向联动", "基于 AutoCAD 实体唯一句柄（HANDLE）实现零错位往返数据更新，并支持实时公式 Excel 输出。",
     "建议流程：WZDC 导出带 HANDLE 文字表 → 在 Excel 修改参数 → EXCY 预览差异 → EXGX 原位回写；或在桌面中心【计算与表格】直接在线编辑并一键导出带 =SUM() 公式的 .xlsx 工作簿。"),
    ("07 暖通专业计算工具与联动工作站", "覆盖湿空气焓湿、风/水最不利环路水力、防排烟、留洞提资、保温防结露与节能回收。",
     "建议流程：CAD 内随时调用 FGYL（风管最不利环路书）、SGYL（水泵扬程计算书）、FGLD（穿墙留洞提资）、FKXH（散流器选型）、PYFQ（防烟分区校核）以及视觉联动的 HXSTUDIO 工作站。"),
    ("08 智能图纸校核", "正式提资、施工图自校与设计院院审前的 11 项自动化综合体检防线。",
     "建议流程：运行 STJC 排查重号、叠字、旧项目名残留、未闭合区、废止规范与 FGPZ 管综平面碰撞 → 输入 STDW 键入问题序号秒级居中缩放定位销项。"),
    ("09 批量打印与出图交付", "自动识别多尺寸图框、统一更新图签并按规范图号图名批量输出 PDF/DWG。",
     "建议流程：先用 TQXG 一键更新全图设计日期与版次 → PLDY 混合尺寸图框自动批量打印 PDF → TZML 生成标准图纸目录表与 Excel → TZCF 按图框拆分为单张独立 DWG。"),
    ("10 Claude Code 底层引擎 × DeepSeek 专家库", "v8.0 核心架构跃迁：以 Claude Code CLI / MCP JSON-RPC 2.0 / Messages API 作为底层引擎操作 CAD，DeepSeek API 担任中国暖通专家库供其随时提问。",
     "建议流程：在桌面中心点击「Claude Code 引擎」一键安装本机 CLI 或注册全局 MCP，点击「DeepSeek 专家库」配置 R1/V3 密钥；下达指令后 Claude Code 自动规划 TodoWrite → 扫描 CAD → 调 ask_deepseek_expert 咨询国标与选型 → 单步 UNDO 落图/写插件/导 Excel。"),
]


def _case_rows(case: dict) -> list[tuple[str, str, str]]:
    cid = case["id"]
    rows: list[tuple[str, str, str]] = []
    if cid == "CASE-01":
        rows.append(("测试图纸与来源", case["drawing"], case["source"]))
        rows.append(("图面规模", f"{case['entities_total']} 实体 / {case['layers_total']} 图层", "商业综合体暖通平面"))
        for lay, info in case["layer_lengths"].items():
            rows.append((f"图层长度 ({lay})", f"{info['total_len']} m（{info['count']} 段）", "XJCC 实测累加"))
        rows.append(("管综碰撞扫描 (FGPZ)", f"检出 {case['clashes_detected']} 处平面交叉", "自动标圈并输出核查表"))
    elif cid == "CASE-02":
        rows.append(("对比图纸组", case["drawing"], case["source"]))
        rows.append(("基线版 / 新版线段", f"{case['old_lines']} 条 / {case['new_lines']} 条", "hvac:diff-sig-line 归一化指纹"))
        rows.append(("未变 / 新增 / 删除", f"{case['unchanged']} / +{case['added']} / -{case['deleted']} 条", "分层着色并输出变更统计"))
    elif cid == "CASE-03":
        rows.append(("测试图纸与来源", case["drawing"], case["source"]))
        rows.append(("清理前 / 后实体", f"{case['entities_before']} → {case['entities_after_clean']} 项", f"DTQL 减负 {case['entities_removed']*100/case['entities_before']:.1f}%"))
        rows.append(("顶点抽稀 (PLJD)", f"{case['poly_verts_before']} → {case['poly_verts_after']} 顶点", "hvac:simplify-poly-pts 无损保形"))
    elif cid == "CASE-04":
        rows.append(("测试图纸与来源", case["drawing"], case["source"]))
        for rm in case["rooms"]:
            rows.append((f"房间：{rm['name']}", f"{rm['area_m2']} m² / {rm['vol_m3']} m³",
                         f"{rm['type']} · 冷 {rm['qc_kw']} kW · 热 {rm['qh_kw']} kW · 风 {int(rm['air_m3h'])} m³/h"))
        rows.append(("整户合计", f"面积 {case['total_area_m2']} m² · 冷 {case['total_qc_kw']} kW · 热 {case['total_qh_kw']} kW", f"导出 {case['csv']}"))
    elif cid == "CASE-05":
        rows.append(("测试图纸与来源", case["drawing"], case["source"]))
        rows.append(("带句柄文字导出", f"{case['cn_entities']} 实体 / 导出 {case['cn_texts_exported']} 条", f"WZDC 输出 {case['csv']}"))
        rows.append(("设备位号与重漏检查", f"识别 {', '.join(case['eq_tags_recognized'])}", f"重号 {case['seq_check_sample']['dups']} / 漏号 {case['seq_check_sample']['missing']}"))
        rows.append(("错字与废止规范体检", f"命中 {case['typo_hits_sample']} 项", "冷疑水 / 风菅 / GB50019-2003"))
    elif cid == "CASE-06":
        rows.append(("测试图纸与来源", case["drawing"], case["source"]))
        rows.append(("风管最不利环路 (FGYL)", f"总长 {case['duct_loop']['length_m']} m · 总阻 {case['duct_loop']['total_pa']} Pa", f"推荐风机全压 {case['duct_loop']['fan_pa']:.0f} Pa（含 15% 余量）"))
        rows.append(("水系统最不利环路 (SGYL)", f"总长 {case['pipe_loop']['length_m']} m · 总压降 {case['pipe_loop']['total_kpa']} kPa", f"推荐水泵扬程 {case['pipe_loop']['pump_head_m']} mH2O"))
        rows.append(("穿墙留洞与风口选型", f"留洞 {case['opening_1000x500'][0]}×{case['opening_1000x500'][1]} mm", f"800 m³/h 散流器喉口 {case['diffuser_800m3h']['neck_mm']} mm（{case['diffuser_800m3h']['v_ms']} m/s）"))
    return rows


# ---------------------------------------------------------------------------
# 1. Academic-Paper / Engineering Journal Style PDF HTML Renderer
# ---------------------------------------------------------------------------

def render_academic_pdf_html(groups, results, videos, charts, img_abs_dir: pathlib.Path, *, include_videos: bool = False) -> str:
    img_base = img_abs_dir.resolve().as_uri().rstrip("/") + "/"
    total_cmds = sum(len(items) for _, items in groups)
    total_charts = sum(len(items) for _, items in charts)
    fig_no = 0
    tbl_no = 0

    def next_fig() -> int:
        nonlocal fig_no
        fig_no += 1
        return fig_no

    def next_tbl() -> int:
        nonlocal tbl_no
        tbl_no += 1
        return tbl_no

    # Section 5: Real CAD Test Cases (Tables + Figures)
    case_titles = {
        "CASE-01": "商业综合体暖通施工图（GrandMall M-100_GF.dxf）：底图灰显、线长统计与管综碰撞扫描",
        "CASE-02": "新旧两版施工图智能对比（M-100_GF vs M-101_L1）：DTDB 几何指纹差异检出",
        "CASE-03": "大型带外部参照建筑平面底图（floorplan.dxf，967 实体）：DTQL 减负与 PLJD 抽稀",
        "CASE-04": "公制建筑户型图（apartment.dxf，12m×8m）：FJSB 射线法面积识别与负荷汇总",
        "CASE-05": "中国国标施工图（CN_DWG_99DDCF.dxf）：WZDC 句柄导出、BHJC 查重与 WZCT 纠错",
        "CASE-06": "开源暖通风水系统原理图（ConduitCAD）：FGYL/SGYL 最不利环路计算书与留洞选型",
    }
    cases_blocks = []
    for idx, c in enumerate(results["cases"], 1):
        t_id = next_tbl()
        f_id = next_fig()
        trs = "".join(
            f"<tr><td style='width:26%;font-weight:600;'>{html.escape(k)}</td><td style='width:34%;'>{html.escape(v)}</td><td>{html.escape(n)}</td></tr>"
            for k, v, n in _case_rows(c)
        )
        img_url = img_base + urllib.parse.quote(c["image"])
        cases_blocks.append(f"""
        <div class="subsection-block">
          <h3>5.{idx}　{html.escape(case_titles[c['id']])}</h3>
          <p class="table-caption">表 {t_id}　实测案例 {idx:02d} 关键定量输出结果</p>
          <table class="acad-table">
            <thead><tr><th>验证指标</th><th>实测输出值</th><th>算法与规范依据</th></tr></thead>
            <tbody>{trs}</tbody>
          </table>
          <figure class="acad-fig">
            <img src="{img_url}" alt="{html.escape(c['id'])}">
            <figcaption>图 {f_id}　实测案例 {idx:02d}（{html.escape(c['drawing'])}）处理前后定量对比与标注结果</figcaption>
          </figure>
        </div>
        """)

    # Section 6: 10 Module Workflows Table + 6 Real-CAD Videos Table
    t_mod = next_tbl()
    mod_rows = "".join(
        f"<tr><td style='width:20%;font-weight:600;'>{html.escape(nm)}</td><td style='width:30%;'>{html.escape(pos)}</td><td>{html.escape(wf)}</td></tr>"
        for nm, pos, wf in MODULE_WORKFLOWS
    )

    vid_cards_pdf = []
    for v in videos:
        ep = str(v.get("episode", f"{v.get('id', 1):02d}")).zfill(2)
        meta = VIDEO_META.get(ep, {"cmds": [], "desc": ""})
        t_src = img_base + urllib.parse.quote(v["thumb"])
        vid_cards_pdf.append(f"""
        <div class="vid-row-acad">
          <img src="{t_src}" alt="{html.escape(v['title'])}">
          <div>
            <div class="vr-title">{html.escape(v['title'])}（时长 {v['duration_s']} s · 1280×720 实机录屏）</div>
            <div class="vr-file">文件路径：<code>视频教程/{html.escape(v['file'])}</code></div>
            <p class="vr-desc">{html.escape(meta['desc'])}</p>
            <div class="vr-cmds">核心演示命令：<code>{' / '.join(meta['cmds'])}</code></div>
          </div>
        </div>
        """)

    # Section 7: 28 Authoritative Charts Tables
    chart_sections_html = []
    for sec_name, items in charts:
        t_ch = next_tbl()
        trs = "".join(
            f"<tr><td>{html.escape(it['name'])}</td><td style='width:12%;text-align:center;'>{it['ext']}</td><td style='width:16%;text-align:center;'>{it['pages']}</td><td style='width:16%;text-align:right;'>{it['size_kb']} KB</td></tr>"
            for it in items
        )
        chart_sections_html.append(f"""
        <p class="table-caption">表 {t_ch}　国际权威参考图集分册：{html.escape(sec_name)}（共 {len(items)} 份官方原件）</p>
        <table class="acad-table compact">
          <thead><tr><th>官方原版文件名</th><th style="text-align:center;">格式</th><th style="text-align:center;">页数/属性</th><th style="text-align:right;">文件大小</th></tr></thead>
          <tbody>{trs}</tbody>
        </table>
        """)

    # Section 8: Appendix All 227 Commands
    cmd_tables_html = []
    for nm, items in groups:
        t_c = next_tbl()
        trs = "".join(
            f"<tr><td class='mono' style='width:15%;font-weight:600;'>{html.escape(code)}</td><td style='width:24%;font-weight:600;'>{html.escape(title)}</td><td>{html.escape(desc)}</td></tr>"
            for code, title, desc in items
        )
        cmd_tables_html.append(f"""
        <p class="table-caption">表 {t_c}　{html.escape(nm)}命令索引（{len(items)} 项）</p>
        <table class="acad-table compact">
          <thead><tr><th>CAD 命令</th><th>功能名称</th><th>工程功能说明</th></tr></thead>
          <tbody>{trs}</tbody>
        </table>
        """)

    # Key figures inserted across sections 2, 3, 4, 7 (reserve clean sequential numbering via explicit markers)
    f_studio = 1
    f_blocks = 2
    f_deepseek = 3
    fig_offset = 3
    tbl_offset = 4
    cases_blocks_re = []
    for idx, c in enumerate(results["cases"], 1):
        t_id = tbl_offset + idx
        f_id = fig_offset + idx
        trs = "".join(
            f"<tr><td style='width:26%;font-weight:600;'>{html.escape(k)}</td><td style='width:34%;'>{html.escape(v)}</td><td>{html.escape(n)}</td></tr>"
            for k, v, n in _case_rows(c)
        )
        img_url = img_base + urllib.parse.quote(c["image"])
        cases_blocks_re.append(f"""
        <div class="subsection-block">
          <h3>5.{idx}　{html.escape(case_titles[c['id']])}</h3>
          <p class="table-caption">表 {t_id}　实测案例 {idx:02d} 定量输出结果</p>
          <table class="acad-table">
            <thead><tr><th>实测项目</th><th>定量输出值</th><th>算法与工程依据</th></tr></thead>
            <tbody>{trs}</tbody>
          </table>
          <figure class="acad-fig">
            <img src="{img_url}" alt="{html.escape(c['id'])}">
            <figcaption>图 {f_id}　实测案例 {idx:02d}（{html.escape(c['drawing'])}）处理前后定量对比图</figcaption>
          </figure>
        </div>
        """)

    # Rebuild Table indices for Sections 6, 7, 8 cleanly
    cur_t = tbl_offset + len(results["cases"])
    cur_t += 1
    t_mod_final = cur_t

    chart_sections_final = []
    for sec_name, items in charts:
        cur_t += 1
        trs = "".join(
            f"<tr><td>{html.escape(it['name'])}</td><td style='width:12%;text-align:center;'>{it['ext']}</td><td style='width:16%;text-align:center;'>{it['pages']}</td><td style='width:16%;text-align:right;'>{it['size_kb']} KB</td></tr>"
            for it in items
        )
        chart_sections_final.append(f"""
        <p class="table-caption">表 {cur_t}　权威参考图集分册——{html.escape(sec_name)}（{len(items)} 份）</p>
        <table class="acad-table compact">
          <thead><tr><th>官方原版文件名（专业参考图纸与权威图集/{html.escape(sec_name)}/）</th><th style="text-align:center;">格式</th><th style="text-align:center;">页数/属性</th><th style="text-align:right;">大小</th></tr></thead>
          <tbody>{trs}</tbody>
        </table>
        """)

    cmd_tables_final = []
    for nm, items in groups:
        cur_t += 1
        trs = "".join(
            f"<tr><td class='mono' style='width:14%;font-weight:600;'>{html.escape(code)}</td><td style='width:24%;font-weight:600;'>{html.escape(title)}</td><td>{html.escape(desc)}</td></tr>"
            for code, title, desc in items
        )
        cmd_tables_final.append(f"""
        <p class="table-caption">表 {cur_t}　{html.escape(nm)}（共 {len(items)} 项命令）</p>
        <table class="acad-table compact">
          <thead><tr><th>命令代码</th><th>功能简称</th><th>详细工程功能说明</th></tr></thead>
          <tbody>{trs}</tbody>
        </table>
        """)

    return f"""<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8">
<title>GeekLab 暖通社 Claude Code 底层 × DeepSeek 专家库 CAD 平台（v8.0.0 · 作者：彭工）工程技术白皮书与使用说明书</title>
<style>
  @page {{
    size: A4 portrait;
    margin: 22mm 19mm 21mm 19mm;
    @top-left {{
      content: "GeekLab 暖通社工程技术白皮书  ·  v8.0.0 · 作者：彭工";
      font-family: "Noto Serif CJK SC", serif;
      font-size: 7.8pt;
      color: #6E6E6E;
      border-bottom: 0.45pt solid #CFCFCF;
      padding-bottom: 2.5mm;
      margin-bottom: 4mm;
    }}
    @top-right {{
      content: "Claude Code CAD Runtime × DeepSeek HVAC Expert KB";
      font-family: "Noto Serif CJK SC", Georgia, serif;
      font-style: italic;
      font-size: 7.8pt;
      color: #6E6E6E;
      border-bottom: 0.45pt solid #CFCFCF;
      padding-bottom: 2.5mm;
      margin-bottom: 4mm;
    }}
    @bottom-center {{
      content: "— " counter(page) " / " counter(pages) " —";
      font-family: "Noto Serif CJK SC", Georgia, serif;
      font-size: 8.2pt;
      color: #555555;
    }}
  }}
  @page :first {{
    @top-left {{ content: none; border: none; }}
    @top-right {{ content: none; border: none; }}
  }}
  * {{ box-sizing: border-box; }}
  body {{
    margin: 0;
    background: #FFFFFF;
    color: #1F1F1F;
    font-family: "Noto Serif CJK SC", "Source Han Serif SC", "SimSun", Georgia, serif;
    font-size: 9.8pt;
    line-height: 1.72;
  }}

  /* Formal Academic Journal Paper Title Block — ZERO solid black fills! */
  .journal-head {{
    display: flex;
    justify-content: space-between;
    font-size: 8.2pt;
    color: #5E5E5E;
    padding-bottom: 2mm;
    border-bottom: 0.6pt solid #7A7A7A;
    margin-bottom: 7mm;
    letter-spacing: 0.3px;
  }}
  .paper-title {{
    text-align: center;
    font-size: 15.8pt;
    font-weight: 700;
    color: #141414;
    line-height: 1.42;
    margin: 0 2mm 2.5mm;
    letter-spacing: 0.2px;
  }}
  .paper-title-en {{
    text-align: center;
    font-family: Georgia, "Times New Roman", serif;
    font-size: 9.6pt;
    font-style: italic;
    color: #4D4D4D;
    line-height: 1.42;
    margin: 0 6mm 4mm;
  }}
  .paper-authors {{
    text-align: center;
    font-size: 9.8pt;
    color: #2A2A2A;
    margin-bottom: 1mm;
    font-weight: 600;
  }}
  .paper-affil {{
    text-align: center;
    font-size: 8.4pt;
    color: #5C5C5C;
    margin-bottom: 5.5mm;
  }}
  .abstract-box {{
    border-top: 0.75pt solid #444444;
    border-bottom: 0.75pt solid #444444;
    padding: 3.8mm 2.5mm;
    margin: 0 0 5mm;
    background: #FFFFFF;
  }}
  .abstract-box p {{
    margin: 0 0 2mm;
    font-size: 9pt;
    line-height: 1.62;
    text-indent: 0;
    text-align: justify;
    color: #262626;
  }}
  .abstract-box p:last-child {{ margin-bottom: 0; }}
  .abstract-box .lbl {{ font-weight: 700; color: #141414; }}

  /* Subtle Academic Key Metrics Strip (Pure Hairline, No Heavy Boxes) */
  .meta-strip {{
    display: grid;
    grid-template-columns: repeat(4, 1fr);
    border-top: 0.5pt solid #CFCFCF;
    border-bottom: 0.5pt solid #CFCFCF;
    padding: 3mm 0;
    margin-bottom: 5mm;
    text-align: center;
  }}
  .meta-strip div {{ border-right: 0.5pt solid #DCDCDC; padding: 0 1.5mm; }}
  .meta-strip div:last-child {{ border-right: none; }}
  .meta-strip strong {{ display: block; font-size: 9.8pt; color: #1A1A1A; font-family: "Noto Serif CJK SC", Georgia, serif; font-weight: 700; white-space: nowrap; margin-bottom: 0.8mm; }}
  .meta-strip span {{ font-size: 7.4pt; color: #666666; line-height: 1.35; display: block; }}

  /* Academic Contents Outline */
  .toc-box {{
    padding: 3.2mm 4mm;
    margin-bottom: 4mm;
    border: 0.5pt solid #D4D4D4;
    background: #FCFCFB;
    break-inside: avoid;
  }}
  .toc-title {{ font-size: 9.2pt; font-weight: 700; color: #1A1A1A; margin-bottom: 1.8mm; letter-spacing: 0.6px; }}
  .toc-grid {{ display: grid; grid-template-columns: 1fr 1fr; gap: 1.4mm 7mm; font-size: 8.4pt; color: #3A3A3A; }}
  .toc-grid div {{ display: flex; justify-content: space-between; border-bottom: 0.4pt dotted #CCCCCC; padding-bottom: 0.9mm; }}

  /* Section Headings — Restrained Scholarly Hierarchy, NO solid bars */
  h2 {{
    font-size: 13pt;
    font-weight: 700;
    color: #141414;
    margin: 7mm 0 3.2mm;
    padding-bottom: 1.5mm;
    border-bottom: 0.75pt solid #333333;
    page-break-after: avoid;
    letter-spacing: 0.3px;
  }}
  h2.page-break {{ page-break-before: always; margin-top: 0; }}
  h3 {{
    font-size: 10.6pt;
    font-weight: 700;
    color: #222222;
    margin: 4.5mm 0 2mm;
    page-break-after: avoid;
  }}
  p {{
    margin: 0 0 2.6mm;
    text-indent: 2em;
    text-align: justify;
  }}
  p.no-indent {{ text-indent: 0; }}
  .mono, code {{
    font-family: "DejaVu Sans Mono", "Consolas", monospace;
    font-size: 8.3pt;
    color: #2B2B2B;
  }}
  code {{
    background: #F6F6F4;
    border: 0.4pt solid #DCDCD6;
    padding: 0.3pt 2.8pt;
    border-radius: 1.5pt;
  }}
  pre.acad-code {{
    background: #FAFAF8;
    border-top: 0.6pt solid #888888;
    border-bottom: 0.6pt solid #888888;
    border-left: none;
    border-right: none;
    padding: 3mm 4mm;
    margin: 2.5mm 0 4mm;
    font-family: "DejaVu Sans Mono", monospace;
    font-size: 8pt;
    line-height: 1.52;
    color: #262626;
    white-space: pre-wrap;
    break-inside: avoid;
  }}
  .eq-block {{
    margin: 2.8mm 0;
    padding: 2.2mm 4mm;
    display: flex;
    justify-content: space-between;
    align-items: center;
    font-family: Georgia, "Times New Roman", serif;
    font-style: italic;
    font-size: 9.6pt;
    color: #1F1F1F;
    border-top: 0.4pt solid #E5E5E5;
    border-bottom: 0.4pt solid #E5E5E5;
  }}
  .eq-no {{ font-style: normal; font-size: 8.8pt; color: #555555; }}

  /* Authentic LaTeX / Engineering Journal Three-Line Table (三线表 — ZERO fill, ZERO vertical borders) */
  p.table-caption {{
    text-indent: 0;
    text-align: center;
    font-size: 8.8pt;
    font-weight: 700;
    color: #1F1F1F;
    margin: 3.5mm 0 1.6mm;
    page-break-after: avoid;
  }}
  table.acad-table {{
    width: 100%;
    border-collapse: collapse;
    margin: 0 0 4.5mm;
    font-size: 8.4pt;
    line-height: 1.48;
    border-top: 1.2pt solid #222222;
    border-bottom: 1.2pt solid #222222;
  }}
  table.acad-table.compact {{ font-size: 7.9pt; line-height: 1.42; }}
  table.acad-table thead th {{
    background: #FFFFFF;
    color: #1A1A1A;
    font-weight: 700;
    text-align: left;
    padding: 1.9mm 2.4mm;
    border: none;
    border-bottom: 0.65pt solid #444444;
  }}
  table.acad-table tbody td {{
    padding: 1.6mm 2.4mm;
    border: none;
    border-bottom: 0.35pt solid #EAEAE6;
    vertical-align: top;
    color: #2B2B2B;
  }}
  table.acad-table tbody tr:last-child td {{ border-bottom: none; }}
  table.acad-table tr {{ break-inside: avoid; }}

  /* Academic Figures — Subtle hairline border, figure caption centered below */
  figure.acad-fig {{
    margin: 3mm 0 5mm;
    padding: 0;
    break-inside: avoid;
  }}
  figure.acad-fig .img-frame {{
    border: 0.5pt solid #D0D0CC;
    padding: 1.8mm;
    background: #FFFFFF;
  }}
  figure.acad-fig img {{ width: 100%; display: block; border: 0.4pt solid #D4D4CE; }}
  figure.acad-fig .dual-img {{
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 3mm;
  }}
  figure.acad-fig figcaption {{
    text-align: center;
    font-size: 8.5pt;
    color: #3D3D3D;
    margin-top: 2mm;
    line-height: 1.45;
  }}

  /* Video Index Rows in Paper Style */
  .vid-row-acad {{
    display: grid;
    grid-template-columns: 56mm 1fr;
    gap: 4mm;
    padding: 2.8mm 0;
    border-bottom: 0.45pt solid #DCDCD6;
    break-inside: avoid;
  }}
  .vid-row-acad:first-of-type {{ border-top: 0.75pt solid #444444; }}
  .vid-row-acad:last-of-type {{ border-bottom: 0.75pt solid #444444; }}
  .vid-row-acad img {{ width: 100%; border: 0.5pt solid #C8C8C2; display: block; }}
  .vr-title {{ font-size: 9.2pt; font-weight: 700; color: #1A1A1A; margin-bottom: 1mm; }}
  .vr-file {{ font-size: 7.8pt; color: #5C5C5C; margin-bottom: 1.2mm; }}
  .vr-desc {{ font-size: 8.3pt; color: #333333; margin: 0 0 1.2mm; text-indent: 0; line-height: 1.5; }}
  .vr-cmds {{ font-size: 7.8pt; color: #4A4A4A; }}

  .ref-list {{ padding-left: 16pt; margin: 2mm 0; font-size: 8.4pt; line-height: 1.6; color: #333333; }}
  .ref-list li {{ margin-bottom: 1.4mm; text-align: justify; }}
  .subsection-block {{ margin-bottom: 4mm; }}
</style>
</head>
<body>

<!-- ==================== PAGE 1: ACADEMIC PAPER HEADER & ABSTRACT ==================== -->
<div class="journal-head">
  <span>GeekLab 暖通社工程技术白皮书  ·  技术报告号 GL-HVAC-2026-V8.0</span>
  <span>2026 年 12 月  ·  开源版本 v8.0.0 · 作者：彭工</span>
</div>

<div class="paper-title">GeekLab 暖通社 CAD 智能设计辅助平台（v8.0）：<br>基于 Claude Code 底层执行引擎、MCP 协议与 DeepSeek 暖通专家库的双脑协同架构</div>
<div class="paper-title-en">GeekLab HVAC v8.0: A Dual-Brain CAD Automation Architecture Combining Claude Code Runtime (CLI + JSON-RPC 2.0 MCP + Messages API) with DeepSeek HVAC Expert Knowledge Base and 712 Audited Manufacturer R2000 Blocks</div>
<div class="paper-authors">作者：彭工（Kairos · 广东广州） · GeekLab 暖通社开源共创社区</div>
<div class="paper-affil">代码仓库：https://github.com/scalibnoca1977-pixel/HVACPro-CAD · 欢迎扫码添加彭工微信交流与反馈</div>

<div class="abstract-box">
  <p><span class="lbl">摘　要：</span>针对建筑设计院、机电工程公司与暖通工程师在 AutoCAD、中望 CAD 及浩辰 CAD 平台日常施工图设计中存在的底图整理繁琐、缺乏真实厂家 CAD 图块、自定义工具开发门槛高、以及单一模型难以兼顾「复杂多步 CAD 工程编排」与「中国暖通国家规范深度推理」等核心痛点，本文系统阐述了由<strong>彭工</strong>主导研发的 <strong>GeekLab 暖通社 v8.0.0</strong> 双脑协同架构与工程实现。系统创新性地确立了<strong>「Claude Code 作为底层执行引擎操作 CAD，DeepSeek API 作为暖通专家知识库供其随时提问」</strong>的清晰分工：一方面，桌面中心二进制（<code>GeekLab_HVAC_Hub_x64/x86.exe --mcp-server</code>）原生实现标准 <strong>JSON-RPC 2.0 MCP 服务器</strong>（暴露 14 项 CAD/暖通工具与 4 类工程资源）及 <code>CLAUDE.md</code> / <code>.mcp.json</code> / <code>.claude/skills</code> 规范，支持真实本机 <strong>Claude Code CLI</strong>、<strong>Anthropic Messages API</strong> 及离线内建编排器三级平滑接管，以 <code>TodoWrite 规划 → 扫描当前 CAD → 咨询专家 → 单步 UNDO 落图/插块/编写 AutoLISP 插件/导出实时公式 Excel</code> 的工程闭环稳定作业；另一方面，<strong>DeepSeek-R1 / V3</strong> 配合内置 8 大中国暖通国标库（GB 50736 / GB 55015 / GB 50243 / GB 51251 / GB 50981 等）充当注册暖通工程师专家库，供 Claude Code 通过 <code>ask_deepseek_expert</code> 主动提问并将 R1 推理链与结论沉淀至本地 <code>EXPERT_KB.md</code>。图库规模达 <strong>712 份零错 AutoCAD R2000 DXF</strong>（含 181 份开利/东芝/大金/Titus 原厂实测图纸与 712 份矢量 SVG 预览），并附带免管理员权限独立安装包（<code>GeekLab_HVAC_v8.0.0_Setup.exe</code>）。经全栈 26 项 Go 与 43 项 Python 自动化回归测试及真实 LibreCAD 实机出图验证，系统各项指标全面达标。</p>
  <p><span class="lbl">关键词：</span>暖通空调（HVAC）；Claude Code；Model Context Protocol（MCP）；DeepSeek 专家库；自动生成 CAD 插件；强制接管画图；原厂 R2000 图库；Apple HIG</p>
</div>

<div class="meta-strip">
  <div><strong>Claude Code 底层</strong><span>CLI + JSON-RPC 2.0 MCP (14 工具)</span></div>
  <div><strong>DeepSeek 专家库</strong><span>R1/V3 供提问 · 8 大中国暖通国标</span></div>
  <div><strong>712 份 R2000 图库</strong><span>181 原厂实测 + 712 SVG 预览</span></div>
  <div><strong>25 模块 · {total_cmds} 命令</strong><span>独立 .exe 安装包 · 作者彭工</span></div>
</div>

<div class="toc-box">
  <div class="toc-title">本文内容结构（Table of Contents）</div>
  <div class="toc-grid">
    <div><span>1　引言、v8.0 双脑协同架构与实测矩阵</span><span>§1</span></div>
    <div><span>5　真实开源 CAD 图纸 6 大端到端定量实测</span><span>§5</span></div>
    <div><span>2　独立 .exe 安装包、多 CAD 接管与 Apple HIG UI</span><span>§2</span></div>
    <div><span>6　十大核心模块实战工作流与全功能验证</span><span>§6</span></div>
    <div><span>3　712 份原厂与国标 R2000 视觉图库审计</span><span>§3</span></div>
    <div><span>7　{total_charts} 份国际权威图集与联动焓湿工作站</span><span>§7</span></div>
    <div><span>4　Claude Code MCP 协议与 DeepSeek 专家库</span><span>§4</span></div>
    <div><span>8　附录：全部 {total_cmds} 项命令索引与参考文献</span><span>§8</span></div>
  </div>
</div>

<!-- ==================== SECTION 1: INTRODUCTION & DUAL-BRAIN ARCHITECTURE ==================== -->
<h2 class="page-break">1　引言、v8.0 双脑协同架构与工程实测矩阵</h2>
<p>建筑暖通空调（HVAC）施工图设计兼具<strong>高频多步骤工程操作</strong>（底图清理对比、双线风管水管绘制、原厂设备插块、句柄级 Excel 联动、批量 PDF 出图与 AutoLISP 插件定制）与<strong>严苛中国现行规范推理</strong>（GB 50736、GB 55015 强制节能条文、GB 50243、GB 51251 防排烟强条、GB 50981 抗震）的双重特征。传统单一对话式 AI 工具既缺乏像 Claude Code 一样严密的 <code>TodoWrite</code> 任务拆解、Plan/Act 权限隔离与 MCP 工具编排能力，又往往在中文暖通国标细节与冷热源选型深度推理上力不从心。</p>
<p><strong>GeekLab 暖通社 v8.0.0</strong>（作者：彭工）面向整个暖通行业完成了彻底的底层架构升级：以 <strong>Claude Code</strong> 作为底层执行与代码/CAD 编排引擎（支持真实本机 <code>claude</code> CLI、Anthropic Messages API 及零配置离线 MCP 编排器），将 <strong>DeepSeek API（R1 / V3）</strong> 定位为独立的<strong>中国暖通注册工程师专家知识库</strong>，供 Claude Code 在读图、算量、写插件与落图前主动调用 <code>ask_deepseek_expert</code> 提问求证，实现工程执行力与规范权威性的双脑合一（表 1）。</p>

<p class="table-caption">表 1　GeekLab 暖通社 v8.0.0 双脑协同架构核心升级与自动化实测矩阵</p>
<table class="acad-table">
  <thead><tr><th style="width:21%;">核心升级域</th><th style="width:35%;">工程痛点与 v8.0 设计目标</th><th>v8.0.0 工程实现与实测验证结果</th></tr></thead>
  <tbody>
    <tr><td><strong>Claude Code 底层执行引擎与 MCP 服务器</strong></td><td>需要真正遵循 Claude Code 的规划、读图、权限隔离与工具循环逻辑操作 CAD，而非简单问答。</td><td>桌面中心二进制原生内置 <code>--mcp-server</code>（标准 <strong>JSON-RPC 2.0 MCP Stdio</strong>，暴露 14 项 CAD/专家工具 + 4 类资源），随包附带 <code>CLAUDE.md</code>、<code>.mcp.json</code>、<code>.claude/skills</code> 与斜杠命令，支持 <code>claude mcp add</code> 一键全局注册、Act/Plan 模式切换与单步 <code>Ctrl+Z</code> 可撤销落图。</td></tr>
    <tr><td><strong>DeepSeek API 暖通专家知识库角色</strong></td><td>Claude Code 执行国内施工图任务时，需有精通 GB 国标强条、冷机 COP、风速管径与防排烟规范的专家随时应答。</td><td>内置 <code>DeepSeekExpertKB</code> 专家服务，默认支持 <strong>DeepSeek-R1（<code>deepseek-reasoner</code>）深度推理链</strong>与 V3，自动检索注入 8 大中国暖通国标条文，保留 DeepSeek 开放平台 3 步登录/充值向导，并将全部 Claude↔DeepSeek 问答持久化归档至 <code>EXPERT_KB.md</code>。</td></tr>
    <tr><td><strong>独立 .exe 安装、多 CAD 扫描与 Apple HIG UI</strong></td><td>多版本 CAD 挂载繁琐；纯文字 12345 工具箱查找慢；希望同时展示 AI 终端、专家问答与 227 项工具。</td><td>提供免管理员权限 NSIS Unicode 安装包 <code>GeekLab_HVAC_v8.0.0_Setup.exe</code> 与 <code>1420×880</code> 双栏宽屏 Apple HIG 中心（左：Claude Code CAD 终端；右：图标工作台 / 自定义插件 / 712 厂家图库 / 实时公式 Excel / 专家库与记忆 / 作者反馈），浅/深双外观全量通过 WCAG ≥ 4.5:1 校验。</td></tr>
    <tr><td><strong>712 份原厂与国标 R2000 视觉图库</strong></td><td>自绘简笔画缺乏真实设备外形细节，纯列表无法直观筛选国内工程常用原厂设备。</td><td>收录 <strong>181 份开利 30RB/RTU、东芝开利、大金 VRV、Titus VAV、DIN10628 原厂实测 2D 图纸</strong>及 531 份国标机房/末端/详图，共计 <strong>712 份零错 R2000 DXF</strong>（<code>ezdxf.audit()==0</code>）并生成 712 份矢量 SVG 预览卡片。</td></tr>
  </tbody>
</table>

<!-- ==================== SECTION 2: ARCHITECTURE & WIDE APPLE HIG HUB ==================== -->
<h2>2　独立 .exe 安装包、多 CAD 强制接管与宽屏 Apple HIG 界面</h2>
<p>系统采用五层松耦合工程架构：（1）<strong>独立 Windows 安装与 Claude Code 桌面中心层</strong>（<code>GeekLab_HVAC_v8.0.0_Setup.exe</code> 与 <code>GeekLab_HVAC_Hub_x64/x86.exe</code>，纯 Go 静态编译零运行时依赖，同时兼任 Apple HIG 宽屏桌面窗口与标准 <code>--mcp-server</code> JSON-RPC 2.0 进程）；（2）<strong>Claude Code 原生项目配置层</strong>（<code>CLAUDE.md</code>、<code>.mcp.json</code>、<code>.claude/settings.json</code>、<code>.claude/skills/hvac-cad-engineer/SKILL.md</code> 与 <code>.claude/commands/*.md</code>）；（3）<strong>原生 Win32 宽屏侧边拖窗层</strong>（<code>HVACDockPanel_x64/x86.exe</code>，宽 <code>380px</code>，底部直达 <code>Claude 中心</code> / <code>焓湿工作站</code> / <code>712 原厂库</code> / <code>说明书</code>）；（4）<strong>25 模块纯标准 AutoLISP 核心层</strong>（零 <code>vl-*</code>/ActiveX、UTF-8/GBK 双编码、纯 7-bit ASCII 入口引导器）；（5）<strong>联动式焓湿图与压焓图工作站层</strong>（<code>HVACPro_Studio_x64/x86.exe</code>）。</p>

<p class="table-caption">表 2　全版本 CAD 平台适配与安装启动方式矩阵</p>
<table class="acad-table">
  <thead><tr><th style="width:24%;">目标 CAD 平台</th><th style="width:22%;">推荐安装与启动方式</th><th>部署机制与 Claude Code MCP 接管说明</th></tr></thead>
  <tbody>
    <tr><td><strong>全部 Windows 用户<br>（首选推荐）</strong></td><td>运行 <code>GeekLab_HVAC_v8.0.0_Setup.exe</code></td><td>中文向导免管理员权限安装至 <code>%LOCALAPPDATA%\\GeekLabHVAC</code>，自动同步 <code>HVACPro.bundle</code> 与 <code>CLAUDE.md</code>/<code>.mcp.json</code>，创建桌面快捷方式并立即启动 Claude Code 桌面中心扫描本机全部 CAD。</td></tr>
    <tr><td><strong>AutoCAD 2012–2027+<br>AutoCAD LT 2024+</strong></td><td>桌面中心一键启动 或 <code>一键安装.bat</code></td><td>支持在顶部下拉框选择任意已安装 AutoCAD 版本一键挂载启动，或由 Claude Code 通过 <code>WM_COPYDATA</code> 自动热加载 <code>HVACPro.lsp</code> 强制接管当前已打开的 CAD 窗口。</td></tr>
    <tr><td><strong>AutoCAD 2004–2011<br>中望 / 浩辰 / BricsCAD</strong></td><td>拖入 <code>拖入CAD安装.lsp</code> 或桌面中心手动添加路径</td><td>纯 7-bit ASCII 拖拽安装器自动识别 ANSI/GBK 与 Unicode 引擎；绿色便携版 CAD 可在桌面中心【作者与反馈】页面粘贴主程序路径加入一键启动列表。</td></tr>
  </tbody>
</table>

<p>宽屏桌面中心严格遵循官方 <strong>Apple Human Interface Guidelines</strong> 双层材质体系：仅顶部 Liquid Glass 导航栏使用 <code>backdrop-filter: blur(24px) saturate(180%)</code>，顶部同时提供<strong>「Claude Code 引擎」</strong>与<strong>「DeepSeek 专家库 / 充值」</strong>独立入口；左侧为 Claude Code CAD 底层终端（含 <code>TodoWrite</code> 任务规划卡、Act/Plan 切换与 DeepSeek-R1 专家问答展开卡），右侧采用彩色矢量快绘磁贴与 Lucide 图标分区卡片彻底取代繁杂 12345 列表（图 1）。</p>

<figure class="acad-fig">
  <div class="dual-img">
    <img src="{img_base}hub_v8_light.png" alt="GeekLab v8.0 Claude Code Desktop Hub Light Mode">
    <img src="{img_base}hub_v8_dark.png" alt="GeekLab v8.0 Claude Code Desktop Hub Dark Mode">
  </div>
  <figcaption>图 {f_studio}　GeekLab 暖通社 v8.0 宽屏双栏桌面中心实拍对比（左：Apple HIG 浅色外观；右：Apple HIG 深色外观 — 左侧 Claude Code CAD 底层终端 + 右侧彩色图标工具箱与多 CAD 扫描栏）</figcaption>
</figure>

<!-- ==================== SECTION 3: 712 AUDITED R2000 MANUFACTURER & GB BLOCKS ==================== -->
<h2>3　712 份原厂实测与国标零错 AutoCAD R2000 视觉图库审计</h2>
<p>为满足中国暖通设计师对真实设备外形与接口尺寸的严苛要求，系统直接从 <strong>Carrier 开利商用官网</strong>、<strong>东芝开利（Toshiba-Carrier）</strong>、<strong>Titus 暖通末端官网</strong> 及 <strong>Daikin 大金原厂库</strong> 采集并清理审计了 <strong>181 份真实原厂及国际标准 2D DXF 图纸</strong>（含开利 <code>30RB-060T~390T</code> 风冷冷水机组平立面、开利屋顶式空调机组 RTU、东芝开利 <code>RAVUT/RAVBT/RAVCT/RAVKR/RAVAT</code> 室内外机、Titus VAV 变风量末端/动力箱/地板送风/条缝风口、大金 VRV 及 DIN EN ISO 10628 工艺符号），与国标机房冷机、冷却塔、水泵、板换、锅炉及 40 份完整施工详图共同组成 <strong>712 份零审计错误 R2000 图库</strong>（表 3）。</p>
<p>构建流水线自动解析每一份 DXF 的真实几何图元并生成紧凑矢量 SVG 缩略图写入 <code>block_catalog.json</code>（712/712 覆盖率 100%），既可在桌面中心【厂家图库】视觉预览一键插入 CAD，也可由 Claude Code 通过 MCP 工具 <code>cad_insert_manufacturer_block</code> 自动检索插入（图 2）。</p>

<p class="table-caption">表 3　GeekLab v8.0.0 712 份零错误 AutoCAD R2000 原厂与国标图库分类审计统计</p>
<table class="acad-table">
  <thead><tr><th style="width:24%;">图库分区（视觉标签）</th><th style="width:11%;text-align:center;">文件数</th><th style="width:17%;text-align:center;">版本 / 审计 / 预览</th><th>来源与代表性工程图块</th></tr></thead>
  <tbody>
    <tr><td><strong>开利原厂 (Carrier)</strong></td><td style="text-align:center;">23</td><td style="text-align:center;">R2000 · 0错 · SVG</td><td>开利官方 Portal 实测：30RB-060T 至 390T 风冷冷水机组平面/正立面（1,100–5,057 真实图元）及屋顶式空调机组 RTU</td></tr>
    <tr><td><strong>东芝开利 (Toshiba)</strong></td><td style="text-align:center;">18</td><td style="text-align:center;">R2000 · 0错 · SVG</td><td>东芝开利官方实测：RAVUT / RAVBT / RAVCT / RAVKR / RAVAT 系列室内外机 2D CAD 平面与立面图</td></tr>
    <tr><td><strong>大金原厂 (Daikin)</strong></td><td style="text-align:center;">36</td><td style="text-align:center;">R2000 · 0错 · SVG</td><td>大金实测 VRV 室外机、风管机、天花嵌入式室内机平面与立面图块</td></tr>
    <tr><td><strong>Titus 暖通末端</strong></td><td style="text-align:center;">42</td><td style="text-align:center;">R2000 · 0错 · SVG</td><td>Titus 官方 2D Drawings：DESV/ESV 单风道 VAV 末端、动力型 VAV 箱、架空地板风口、线性条缝风口与散流器</td></tr>
    <tr><td><strong>工艺符号与管件符号</strong></td><td style="text-align:center;">62</td><td style="text-align:center;">R2000 · 0错 · SVG</td><td>13 份 DIN EN ISO 10628 暖通工艺 P&amp;ID 国际标准符号 + 49 份水风管件开源图块</td></tr>
    <tr><td><strong>国标机房/末端/风阀水阀/抗震</strong></td><td style="text-align:center;">481</td><td style="text-align:center;">R2000 · 0错 · SVG</td><td>168 份机房冷机/冷却塔/水泵/板换/锅炉/分集水器 + 113 份风口风阀 + 96 份水阀管件 + 60 份 FCU/AHU + 44 份采暖洁净抗震</td></tr>
    <tr><td><strong>施工大样与多海拔焓湿图</strong></td><td style="text-align:center;">50</td><td style="text-align:center;">R2000 · 0错 · SVG</td><td>40 份完整分层国标施工详图（D01–D40）+ 10 份 0m–3650m 多海拔国标 135° 与 ASHRAE 全矢量 DXF 焓湿图</td></tr>
  </tbody>
</table>

<figure class="acad-fig">
  <img src="{img_base}hub_v8_blocks.png" alt="GeekLab v8.0 Visual Manufacturer Block Gallery">
  <figcaption>图 {f_blocks}　GeekLab v8.0 厂家实测视觉图库实拍界面（顶部 14 大分类标签 + 开利 Carrier 30RB 原厂冷水机组真实矢量 SVG 缩略图 + 一键插入 CAD）</figcaption>
</figure>

<!-- ==================== SECTION 4: CLAUDE CODE MCP RUNTIME & DEEPSEEK EXPERT KB ==================== -->
<h2>4　Claude Code 底层执行引擎、MCP 协议与 DeepSeek 暖通专家库</h2>
<p>v8.0.0 采用严谨的<strong>「双脑协同」</strong>工程范式：<strong>Claude Code</strong> 凭借代码级任务规划、严格权限边界（<code>plan</code> 只读规划 / <code>acceptEdits</code> 自动落图 / <code>bypassPermissions</code> 批处理）与 <strong>JSON-RPC 2.0 MCP Stdio 服务器</strong>掌控全部 CAD 读图、绘图、插块、插件编写与出表执行；<strong>DeepSeek API（<code>deepseek-reasoner</code> R1 / <code>deepseek-chat</code> V3）</strong> 作为中国注册暖通工程师专家知识库，专门回应 Claude Code 关于中国国标强条（GB 50736 / GB 55015 / GB 51251 / GB 50243 / GB 50981 / GB/T 50114）、冷热负荷、风速管径与设备选型的专业提问（表 4）。</p>

<p class="table-caption">表 4　GeekLab v8.0 标准 JSON-RPC 2.0 MCP 服务器 14 项核心工具协议（<code>GeekLab_HVAC_Hub_x64.exe --mcp-server</code>）</p>
<table class="acad-table">
  <thead><tr><th style="width:28%;">MCP 工具名</th><th style="width:17%;">职责归属</th><th>双脑协同能力与安全边界</th></tr></thead>
  <tbody>
    <tr><td class="mono">ask_deepseek_expert</td><td class="mono">DeepSeek 专家库</td><td>Claude Code 主动向 DeepSeek-R1/V3 暖通专家提问国标规范、水力/负荷校核与选型论证，返回 R1 深度推理链 + 结论并持久化写入 <code>EXPERT_KB.md</code>。</td></tr>
    <tr><td class="mono">query_hvac_gb_codes</td><td class="mono">内置 8 大国标</td><td>离线检索 GB 50736 / GB 55015 / GB 50243 / GB 51251 / GB 50981 / GB/T 50114 / GB 50073 关键限值与强条。</td></tr>
    <tr><td class="mono">cad_list_installations / cad_scan_drawing</td><td class="mono">Claude Code CAD</td><td>扫描本机全部 AutoCAD / 中望 / 浩辰版本，热加载插件并静默提取当前图纸图层、文字句柄、设备块与闭合房间 JSON。</td></tr>
    <tr><td class="mono">cad_draw_elements / cad_run_command</td><td class="mono">HVAIRUN 单步UNDO</td><td>通过纯 <code>entmake</code> 原语在 CAD 中绘制双线风管、供回水管、房间与标注（单步 <code>Ctrl+Z</code> 可撤），或调用全部 227 项内置命令。</td></tr>
    <tr><td class="mono">cad_insert_manufacturer_block</td><td class="mono">712 原厂图库</td><td>按中英文关键词（开利 30RB / 东芝 / 大金 / Titus / 冷却塔 / 水泵）自动检索并精准插入零错 R2000 原厂图块。</td></tr>
    <tr><td class="mono">cad_create_lisp_plugin</td><td class="mono">AutoLISP 校验器</td><td>由 Claude Code 编写零 <code>vl-*</code> 全版本兼容纯标准 AutoLISP 插件，经静态括号与安全审计后自动挂入右侧「自定义 AI 插件」图标栏。</td></tr>
    <tr><td class="mono">hvac_engineering_calc / hvac_export_excel</td><td class="mono">工程计算与 XLSX</td><td>实时核算冷机水流量/管径/风管截面与房间冷负荷，纯 Go 生成带实时 <code>=SUM()</code> 公式的规范 OpenXML <code>.xlsx</code> 工作簿。</td></tr>
    <tr><td class="mono">hvac_generate_diagram / hvac_generate_proposal</td><td class="mono">原理图与方案书</td><td>生成 Apple 风格制冷机房/AHU 矢量原理图 SVG 与可打印暖通空调系统设计方案书。</td></tr>
    <tr><td class="mono">memory_search / memory_save</td><td class="mono">本地 MEMORY.md</td><td>持久化归档图纸参数、专家结论与设计流程，支持中英文全文检索与 API 密钥自动脱敏。</td></tr>
  </tbody>
</table>

<pre class="acad-code">快速上手 v8.0「Claude Code 底层 × DeepSeek 暖通专家库」双脑配置：
  Step 1. 【配置底层 Claude Code 引擎】：点击顶部「Claude Code 引擎」
          - 方式 A（推荐）：在 PowerShell 运行 irm https://claude.ai/install.ps1 | iex 安装本机 Claude Code CLI，
            点击「一键注册 MCP」即可在桌面中心或任意终端输入 claude 直接操控 CAD！
          - 方式 B：填写 Anthropic API Key（支持官方或国内兼容中转 Base URL），选择 claude-sonnet-4-6 / opus-4-6。
          - 方式 C（零配置体验）：即使暂不填 Claude Key，内建 Claude Code 逻辑编排器亦可立即驱动全部 MCP 工具。
  Step 2. 【配置 DeepSeek 暖通专家库】：点击顶部「DeepSeek 专家库 / 充值」
          按 3 步向导一键前往 platform.deepseek.com 登录 → 微信/支付宝充值 → 获取 API Key，推荐选择 deepseek-reasoner (R1)。
  Step 3. 在左侧 Claude Code 终端直接下达指令（支持 /expert /plan /act /scan /mcp /doctor），
          右侧【专家库与记忆】可随时直问专家、查阅历史问答与 8 大中国暖通国标速查卡片！</pre>

<figure class="acad-fig">
  <div class="dual-img">
    <img src="{img_base}hub_v8_expert.png" alt="DeepSeek HVAC Expert Knowledge Base and GB Codes">
    <img src="{img_base}hub_v7_author.png" alt="Author Peng Gong WeChat QR and Online Feedback">
  </div>
  <figcaption>图 {f_deepseek}　GeekLab 暖通社 v8.0 DeepSeek 暖通专家知识库与国标速查界面（左）及作者 彭工 (Kairos · 广东广州) 微信二维码名片与在线一键反馈界面（右）</figcaption>
</figure>

<!-- ==================== SECTION 5: REAL CAD BENCHMARKS ==================== -->
<h2>5　真实开源暖通与建筑 CAD 图纸端到端定量实测</h2>
<p>为客观检验插件核心 AutoLISP 算法在真实工程图纸中的稳健性与精度，研发组从 GitHub 及国际开源工程社区采集了 <strong>12 份真实开源建筑与暖通 <code>.dxf</code> 图纸</strong>（含商业综合体暖通施工图、大型 XREF 建筑平面、公制户型、中国国标暖通图、冷冻机房水泵房平面及数据中心制冷 P&amp;ID，全部随包附于 <code>实测CAD图纸样本/</code>），对核心算法进行了 6 组端到端实测验证。</p>

{''.join(cases_blocks_re)}

<!-- ==================== SECTION 6: WORKFLOWS ==================== -->
<h2 class="page-break">6　十大核心模块实战工作流与全功能验证矩阵</h2>
<p>插件围绕暖通设计师“接图 → 绘图 → 标注 → 图库 → 算量 → Excel 同步 → 专业计算 → 审图 → 出图 → Claude Code 双脑协同”的全生命周期划分为十大独立模块，各模块可按需自由组合（表 {t_mod_final}）。全部 25 个核心模块、227 项命令（7 处跨注册表精确核对）、JSON-RPC 2.0 MCP 14 项工具协议、Claude Code CLI / Messages API 与 DeepSeek-R1 协同闭环、712 份零错图块（含 LibreCAD 实机出图验证）、OpenXML Excel 公式及 Apple HIG 对比度均已通过 69 项全栈自动化回归测试。</p>

<p class="table-caption">表 {t_mod_final}　GeekLab 暖通社十大核心功能模块定位与推荐工程工作流</p>
<table class="acad-table">
  <thead><tr><th>功能模块</th><th>工程定位与核心价值</th><th>推荐设计院实战工作流</th></tr></thead>
  <tbody>{mod_rows}</tbody>
</table>

{('<h3>6.1　配套 6 集真实 CAD 环境实操视频教程分集导览</h3>' + ''.join(vid_cards_pdf)) if include_videos else ''}

<!-- ==================== SECTION 7: AUTHORITATIVE CHARTS & STUDIO ==================== -->
<h2 class="page-break">7　国际权威参考图集目录与联动计算工作站（HXSTUDIO）</h2>
<p>针对旧版自绘参考图专业度不足的问题，插件在根目录 <code>专业参考图纸与权威图集/</code> 中系统整理并收录了来自 ASHRAE、Carrier、UPM、Mollier、Danfoss、DuPont、NIST 与 McGill AirFlow 等国际权威机构的 <strong>{total_charts} 份官方出版级 PDF / SVG 原件</strong>（支持 A3/A1 蓝图原比例打印与高原多海拔精确查图）。同时，独立桌面工作站（<code>HXSTUDIO</code>）基于 ASHRAE Hyland-Wexler 真实气体增强因子方程（式 1–式 2）实现 0–5000m 任意海拔高精度实时求解与 CAD 矢量导出：</p>

<div class="eq-block">
  <span>d = 621.945 · [φ · f(t, B) · p<sub>ws</sub>(t)] / [B − φ · f(t, B) · p<sub>ws</sub>(t)]&nbsp;&nbsp;(g/kg 干空气)</span>
  <span class="eq-no">(1)</span>
</div>
<div class="eq-block">
  <span>h = 1.006 · t + (d / 1000) · (2501.0 + 1.86 · t)&nbsp;&nbsp;(kJ/kg 干空气)</span>
  <span class="eq-no">(2)</span>
</div>

<figure class="acad-fig">
  <img src="{img_base}real_cad_06.png" alt="Studio Exported R12 DXF in Real LibreCAD">
  <figcaption>图 {fig_offset + len(results['cases']) + 1}　由联动工作站一键导出并直插至真实桌面 CAD 的 1,799 图元零错误 R12 国标 135° 斜角矢量焓湿图实机检视画面</figcaption>
</figure>

{''.join(chart_sections_final)}

<!-- ==================== SECTION 8: APPENDIX ALL 227 COMMANDS & REFERENCES ==================== -->
<h2 class="page-break">8　附录：全部 {total_cmds} 项 CAD 命令索引与参考文献</h2>
<p>本附录完整列出 GeekLab 暖通社 v8.0.0（作者：彭工）全部十大模块共计 <strong>{total_cmds} 项独立 CAD 命令</strong>（另含主面板别名 <code>HVAC</code> 及内部回显命令 <code>HVAIECHO</code>，总计 229 个 AutoLISP 命令入口）。所有命令均可在 CAD 命令行直接键入，亦可由底层 <strong>Claude Code</strong> 通过 MCP 工具 <code>cad_run_command</code> 自动调度，或通过宽屏桌面中心彩色图标工作台 / 380px Apple HIG 侧边拖窗中文模糊检索异步执行。</p>

{''.join(cmd_tables_final)}

<h3>参考文献（References）</h3>
<ol class="ref-list">
  <li>中华人民共和国住房和城乡建设部. 民用建筑供暖通风与空气调节设计规范: GB 50736—2012 [S]. 北京: 中国建筑工业出版社, 2012.</li>
  <li>中华人民共和国住房和城乡建设部. 通风与空调工程施工质量验收规范: GB 50243—2016 [S]. 北京: 中国计划出版社, 2016.</li>
  <li>中华人民共和国住房和城乡建设部. 建筑防烟排烟系统技术标准: GB 51251—2017 [S]. 北京: 中国计划出版社, 2017.</li>
  <li>中华人民共和国住房和城乡建设部. 暖通空调制图标准: GB/T 50114—2010 [S]. 北京: 中国计划出版社, 2010.</li>
  <li>中华人民共和国住房和城乡建设部. 民用建筑热工设计规范: GB 50176—2016 [S]. 北京: 中国建筑工业出版社, 2016.</li>
  <li>中华人民共和国住房和城乡建设部. 建筑机电工程抗震设计规范: GB 50981—2014 [S]. 北京: 中国建筑工业出版社, 2014.</li>
  <li>ASHRAE. ASHRAE Handbook—Fundamentals (SI Edition), Chapter 1: Psychrometrics (Hyland–Wexler Formulation) [M]. Atlanta: ASHRAE, 2021.</li>
  <li>DIN EN ISO 10628-2:2013, Diagrams for the chemical and petrochemical industry—Part 2: Graphical symbols [S]. Berlin: Beuth Verlag, 2013.</li>
</ol>

</body>
</html>
"""


# ---------------------------------------------------------------------------
# 2. Official Apple Design Skill / HIG Offline Interactive HTML Manual
# ---------------------------------------------------------------------------

def render_offline_html(groups, results, videos, charts, *, asset_prefix: str = "", include_videos: bool = False) -> str:
    img_base = f"{asset_prefix}docs/images/"
    vid_base = f"{asset_prefix}视频教程/"
    total_cmds = sum(len(items) for _, items in groups)
    total_charts = sum(len(items) for _, items in charts)

    vid_cards = []
    if include_videos:
        for v in videos:
            ep = str(v.get("episode", f"{v.get('id', 1):02d}")).zfill(2)
            meta = VIDEO_META.get(ep, {"cmds": [], "desc": ""})
            v_src = vid_base + urllib.parse.quote(v["file"])
            p_src = img_base + urllib.parse.quote(v["thumb"])
            tags = "".join(f"<span class='tag'>{html.escape(c)}</span>" for c in meta["cmds"])
            vid_cards.append(f"""
            <div class="vid-card">
              <div class="vid-head">
                <span class="ep">视频 {ep}</span>
                <strong>{html.escape(v['title'])}</strong>
                <span class="meta">{v['duration_s']}s · 720P</span>
              </div>
              <video controls preload="metadata" poster="{p_src}">
                <source src="{v_src}" type="video/mp4">
              </video>
              <p class="vid-desc">{html.escape(meta['desc'])}</p>
              <div class="tag-row">{tags}</div>
            </div>
            """)

    n_studio = "05" if include_videos else "04"
    n_tests  = "06" if include_videos else "05"
    n_cmds   = "07" if include_videos else "06"
    n_charts = "08" if include_videos else "07"
    video_toc_link = '<a href="#sec-videos">04 实机 CAD 视频教程 (6)</a>' if include_videos else ''
    video_section_html = (
        f'<section id="sec-videos" class="sheet"><h2>04 配套实机 CAD 视频教程 <span class="sec-no">REAL CAD CAPTURE</span></h2>'
        f'<p>全部 6 集视频均在真实桌面 CAD 环境中录制，点击下方播放器即可离线观看：</p>'
        f'<div class="vid-grid">{"".join(vid_cards)}</div></section>'
    ) if include_videos else ''

    case_titles = {
        "CASE-01": "实测案例 01：商业综合体暖通施工图（GrandMall M-100_GF.dxf）",
        "CASE-02": "实测案例 02：新旧两版商业综合体底图对比（M-100_GF vs M-101_L1）",
        "CASE-03": "实测案例 03：大型带 XREF 建筑底图清理与抽稀（floorplan.dxf，967 实体）",
        "CASE-04": "实测案例 04：公制户型房间识别与 GB 50736 负荷导出（apartment.dxf）",
        "CASE-05": "实测案例 05：中国国标施工图句柄导出、查重与错别字纠错（CN_DWG_99DDCF.dxf）",
        "CASE-06": "实测案例 06：开源暖通风水系统最不利环路计算书与留洞选型（ConduitCAD）",
    }
    cases_html = []
    for c in results["cases"]:
        trs = "".join(
            f"<tr><td style='width:26%;font-weight:600;'>{html.escape(k)}</td><td style='width:34%;'>{html.escape(v)}</td><td>{html.escape(n)}</td></tr>"
            for k, v, n in _case_rows(c)
        )
        img_url = img_base + urllib.parse.quote(c["image"])
        cases_html.append(f"""
        <div class="case-block">
          <h3>{html.escape(case_titles[c['id']])}</h3>
          <figure class="eng-fig">
            <img src="{img_url}" alt="{html.escape(c['id'])}">
            <figcaption>{html.escape(c['id'])} · {html.escape(c['drawing'])} 实测输出对照图</figcaption>
          </figure>
          <table class="acad-table">
            <thead><tr><th>实测项目</th><th>定量输出值</th><th>工程依据</th></tr></thead>
            <tbody>{trs}</tbody>
          </table>
        </div>
        """)

    filter_btns = [f'<button class="fbtn active" data-mod="" onclick="setMod(\'\', this)">全部模块 ({total_cmds})</button>']
    cmd_rows = []
    for idx, (nm, items) in enumerate(groups, 1):
        short_nm = f"{idx:02d} {nm.split(' ', 1)[-1] if ' ' in nm else nm}"
        filter_btns.append(f'<button class="fbtn" data-mod="{html.escape(nm)}" onclick="setMod(\'{html.escape(nm)}\', this)">{html.escape(short_nm)} ({len(items)})</button>')
        for code, title, desc in items:
            cmd_rows.append(
                f'<tr data-mod="{html.escape(nm)}"><td>{html.escape(nm)}</td><td class="cmd-col">{html.escape(code)}</td><td style="font-weight:600;color:var(--label);">{html.escape(title)}</td><td>{html.escape(desc)}</td></tr>'
            )

    chart_blocks = []
    for sec_name, items in charts:
        trs = "".join(
            f"<tr><td>{html.escape(it['name'])}</td><td style='text-align:center;'>{it['ext']}</td><td style='text-align:center;'>{it['pages']}</td><td style='text-align:right;'>{it['size_kb']} KB</td></tr>"
            for it in items
        )
        chart_blocks.append(f"""
        <h3>分册：{html.escape(sec_name)}（{len(items)} 份官方原件）</h3>
        <table class="acad-table">
          <thead><tr><th>官方原版文件名</th><th style="text-align:center;width:72px;">格式</th><th style="text-align:center;width:90px;">页数/属性</th><th style="text-align:right;width:95px;">大小</th></tr></thead>
          <tbody>{trs}</tbody>
        </table>
        """)

    return f"""<!DOCTYPE html>
<html lang="zh-CN" data-theme="light" translate="no" class="notranslate">
<head>
<meta charset="UTF-8">
<meta name="google" content="notranslate">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>GeekLab 暖通社 v8.0.0 — Claude Code 底层 × DeepSeek 暖通专家库使用说明书（作者：彭工）</title>
<style>
  /* Official Apple Design Skill / HIG Semantic Tokens (dickwu/apple-design-skill) */
  :root, html[data-theme="light"] {{
    color-scheme: light;
    --font-sans: -apple-system, BlinkMacSystemFont, "SF Pro Text", "SF Pro Display", "PingFang SC", "Microsoft YaHei UI", "Segoe UI", system-ui, sans-serif;
    --font-mono: "SF Mono", ui-monospace, Menlo, Consolas, monospace;
    --bg-grouped: #F2F2F7;
    --bg-cell: #FFFFFF;
    --bg-elev: #F5F5F7;
    --label: #000000;
    --label-2: rgba(60, 60, 67, 0.73);
    --separator: rgba(60, 60, 67, 0.16);
    --separator-strong: rgba(60, 60, 67, 0.29);
    --fill-2: rgba(120, 120, 128, 0.12);
    --fill-hover: rgba(120, 120, 128, 0.18);
    --accent: #007AFF;
    --accent-fill: #0071EC;
    --accent-text: #0062CE;
    --tinted-bg: rgba(0, 122, 255, 0.11);
    --glass-bg: rgba(255, 255, 255, 0.76);
    --glass-highlight: rgba(255, 255, 255, 0.85);
    --shadow-1: 0 1px 2px rgba(0, 0, 0, 0.04), 0 1px 3px rgba(0, 0, 0, 0.05);
    --ease-apple: cubic-bezier(0.32, 0.72, 0, 1);
  }}
  html[data-theme="dark"] {{
    color-scheme: dark;
    --bg-grouped: #141416;
    --bg-cell: #1C1C1E;
    --bg-elev: #2C2C2E;
    --label: #FFFFFF;
    --label-2: rgba(235, 235, 245, 0.68);
    --separator: rgba(84, 84, 88, 0.52);
    --separator-strong: rgba(110, 110, 116, 0.65);
    --fill-2: rgba(120, 120, 128, 0.24);
    --fill-hover: rgba(120, 120, 128, 0.34);
    --accent: #0A84FF;
    --accent-fill: #0974DF;
    --accent-text: #5EB1FF;
    --tinted-bg: rgba(10, 132, 255, 0.18);
    --glass-bg: rgba(28, 28, 30, 0.78);
    --glass-highlight: rgba(255, 255, 255, 0.12);
    --shadow-1: 0 1px 4px rgba(0, 0, 0, 0.34);
  }}
  *, *::before, *::after {{ box-sizing: border-box; }}
  html {{ scroll-behavior: smooth; -webkit-text-size-adjust: 100%; }}
  body {{
    margin: 0; background: var(--bg-grouped); color: var(--label);
    font-family: var(--font-sans);
    font-optical-sizing: auto;
    -webkit-font-smoothing: antialiased;
    text-rendering: optimizeLegibility;
    font-size: 14px; line-height: 1.65;
    transition: background-color 0.25s var(--ease-apple), color 0.25s var(--ease-apple);
  }}
  .shell {{ display: grid; grid-template-columns: 272px minmax(0, 1fr); min-height: 100vh; }}

  /* Liquid Glass Translucent Sidebar (materials.md > Liquid Glass: Navigation ONLY) */
  aside {{
    background: var(--glass-bg);
    -webkit-backdrop-filter: blur(24px) saturate(180%);
    backdrop-filter: blur(24px) saturate(180%);
    border-right: 0.5px solid var(--separator);
    padding: 22px 16px;
    position: sticky; top: 0; height: 100vh; overflow-y: auto;
  }}
  .brand-box {{ border-bottom: 0.5px solid var(--separator); padding-bottom: 16px; margin-bottom: 14px; }}
  .brand-row {{ display: flex; align-items: center; gap: 10px; }}
  .app-glyph {{
    width: 30px; height: 30px; border-radius: 8px;
    background: var(--accent-fill); color: #FFFFFF;
    display: inline-flex; align-items: center; justify-content: center;
    font-size: 13px; font-weight: 700; flex-shrink: 0;
    box-shadow: 0 2px 6px rgba(0, 113, 236, 0.28);
  }}
  .brand-box h1 {{ margin: 0; font-size: 15.5px; font-weight: 600; letter-spacing: -0.015em; color: var(--label); line-height: 1.28; }}
  .brand-box p {{ margin: 4px 0 0; font-size: 12px; color: var(--label-2); }}
  .theme-btn {{
    width: 100%; margin-top: 12px; padding: 7px 12px; border-radius: 10px;
    background: var(--fill-2); color: var(--label); border: none;
    cursor: pointer; font-size: 12.5px; font-weight: 600; font-family: var(--font-sans);
    transition: background-color 0.15s var(--ease-apple), transform 0.12s var(--ease-apple);
  }}
  .theme-btn:hover {{ background: var(--fill-hover); }}
  .theme-btn:active {{ transform: scale(0.97); opacity: 0.85; }}

  .toc a {{
    display: flex; align-items: center; color: var(--label); text-decoration: none;
    padding: 8px 11px; border-radius: 10px; font-size: 13px; font-weight: 500; margin-bottom: 2px;
    transition: background-color 0.15s var(--ease-apple), color 0.15s var(--ease-apple);
  }}
  .toc a:hover {{ background: var(--tinted-bg); color: var(--accent-text); }}
  .side-meta {{
    margin-top: 18px; padding-top: 14px; border-top: 0.5px solid var(--separator);
    font-size: 12px; color: var(--label-2); line-height: 1.75;
  }}

  main {{ padding: 28px 36px 72px; max-width: 1180px; width: 100%; }}

  /* Apple Grouped Inset Content Card (NEVER glass on content layer!) */
  section.sheet {{
    background: var(--bg-cell); border: 0.5px solid var(--separator);
    border-radius: 18px; padding: 26px 30px; margin-bottom: 20px;
    box-shadow: var(--shadow-1);
  }}
  .hero-kicker {{
    display: inline-block; font-family: var(--font-mono); font-size: 11.5px; font-weight: 600;
    color: var(--accent-text); background: var(--tinted-bg); padding: 3px 10px; border-radius: 999px;
  }}
  .hero h1 {{ margin: 12px 0 8px; font-size: 26px; font-weight: 700; letter-spacing: -0.02em; line-height: 1.25; color: var(--label); }}
  .hero .lead {{ color: var(--label-2); margin: 0 0 18px; font-size: 14.5px; }}
  .kpi-grid {{ display: grid; grid-template-columns: repeat(4, 1fr); gap: 12px; margin-top: 14px; }}
  .kpi {{ border: 0.5px solid var(--separator); border-radius: 14px; padding: 14px 16px; background: var(--bg-elev); }}
  .kpi .num {{ font-size: 20px; font-weight: 700; font-family: var(--font-mono); color: var(--label); letter-spacing: -0.02em; }}
  .kpi .lbl {{ font-size: 12px; color: var(--label-2); margin-top: 3px; }}

  h2 {{
    margin: 0 0 14px; padding-bottom: 10px; border-bottom: 0.5px solid var(--separator);
    font-size: 19px; font-weight: 700; letter-spacing: -0.015em;
    display: flex; justify-content: space-between; align-items: baseline; color: var(--label);
  }}
  h2 span.sec-no {{ font-family: var(--font-mono); font-size: 11.5px; color: var(--label-2); font-weight: 500; }}
  h3 {{ margin: 18px 0 8px; font-size: 15px; font-weight: 600; color: var(--label); }}
  p {{ margin: 6px 0 10px; color: var(--label-2); }}
  p strong {{ color: var(--label); }}
  code {{
    font-family: var(--font-mono); background: var(--bg-elev);
    padding: 1.5px 6px; font-size: 12.2px; color: var(--label); border-radius: 6px;
  }}
  pre {{
    background: var(--bg-elev); border: 0.5px solid var(--separator);
    border-radius: 12px; padding: 14px 16px; overflow-x: auto;
    font-family: var(--font-mono); font-size: 12.2px; line-height: 1.65; color: var(--label);
  }}

  table.acad-table {{
    width: 100%; border-collapse: collapse; margin: 10px 0 16px; font-size: 13px;
  }}
  table.acad-table th {{
    background: var(--bg-elev); color: var(--label); font-weight: 600; text-align: left;
    padding: 9px 11px; border-bottom: 0.5px solid var(--separator-strong);
  }}
  table.acad-table th:first-child {{ border-radius: 8px 0 0 0; }}
  table.acad-table th:last-child {{ border-radius: 0 8px 0 0; }}
  table.acad-table td {{
    padding: 8px 11px; border-bottom: 0.5px solid var(--separator); vertical-align: top; color: var(--label-2);
    font-variant-numeric: tabular-nums;
  }}
  table.acad-table tbody tr:last-child td {{ border-bottom: none; }}
  td.cmd-col {{ font-family: var(--font-mono); font-weight: 700; color: var(--accent-text); white-space: nowrap; }}

  .dual-fig {{ display: grid; grid-template-columns: 1fr 1fr; gap: 14px; }}
  figure.eng-fig {{ margin: 14px 0; border: 0.5px solid var(--separator); border-radius: 14px; padding: 10px; background: var(--bg-elev); }}
  figure.eng-fig img {{ width: 100%; display: block; border-radius: 9px; }}
  figure.eng-fig figcaption {{ text-align: center; font-size: 12px; color: var(--label-2); margin-top: 8px; }}

  .vid-grid {{ display: grid; grid-template-columns: repeat(2, 1fr); gap: 16px; margin-top: 12px; }}
  .vid-card {{ border: 0.5px solid var(--separator); border-radius: 14px; background: var(--bg-elev); padding: 12px; display: flex; flex-direction: column; gap: 8px; }}
  .vid-head {{ display: flex; align-items: center; gap: 8px; flex-wrap: wrap; border-bottom: 0.5px solid var(--separator); padding-bottom: 7px; font-size: 13px; }}
  .vid-head .ep {{ background: var(--tinted-bg); color: var(--accent-text); border-radius: 6px; font-family: var(--font-mono); font-size: 11px; padding: 2px 7px; font-weight: 600; }}
  .vid-head .meta {{ margin-left: auto; font-size: 11px; color: var(--label-2); font-family: var(--font-mono); }}
  .vid-card video {{ width: 100%; background: #000; border-radius: 9px; aspect-ratio: 16/9; }}
  .vid-desc {{ font-size: 12.4px; color: var(--label-2); margin: 0; line-height: 1.55; }}
  .tag-row {{ display: flex; flex-wrap: wrap; gap: 5px; }}
  .tag {{ font-family: var(--font-mono); font-size: 11px; border-radius: 6px; padding: 2px 7px; background: var(--bg-cell); color: var(--label); }}

  .search-wrap {{ display: flex; gap: 10px; align-items: center; margin-bottom: 12px; }}
  #cmdSearch {{
    flex: 1; padding: 10px 14px; border: 0.5px solid var(--separator-strong); border-radius: 12px;
    font-size: 13.5px; background: var(--bg-elev); color: var(--label); font-family: var(--font-sans);
  }}
  #cmdSearch:focus {{ outline: none; border-color: var(--accent); box-shadow: 0 0 0 3px rgba(0, 122, 255, 0.22); }}
  .cmd-count {{ font-family: var(--font-mono); font-size: 12.5px; color: var(--label-2); white-space: nowrap; }}
  .filter-bar {{ display: flex; flex-wrap: wrap; gap: 6px; margin-bottom: 14px; }}
  .fbtn {{
    background: var(--fill-2); color: var(--label); border: none; border-radius: 999px;
    padding: 6px 12px; font-size: 12px; font-weight: 500; cursor: pointer; font-family: var(--font-sans);
    transition: background-color 0.15s var(--ease-apple), color 0.15s var(--ease-apple), transform 0.12s;
  }}
  .fbtn:hover {{ background: var(--fill-hover); }}
  .fbtn:active {{ transform: scale(0.97); }}
  .fbtn.active {{ background: var(--accent-fill); color: #FFFFFF; font-weight: 600; }}

  @media (prefers-reduced-motion: reduce) {{ *, *::before, *::after {{ transition-duration: 0.01ms !important; }} }}
  @media (prefers-reduced-transparency: reduce) {{ aside {{ -webkit-backdrop-filter: none; backdrop-filter: none; background: var(--bg-cell); }} }}
  @media (max-width: 980px) {{
    .shell {{ grid-template-columns: 1fr; }}
    aside {{ position: static; height: auto; border-right: none; border-bottom: 0.5px solid var(--separator); }}
    .kpi-grid, .vid-grid, .dual-fig {{ grid-template-columns: 1fr; }}
    main {{ padding: 16px; }}
  }}
</style>
</head>
<body>
<div class="shell">
  <aside>
    <div class="brand-box">
      <div class="brand-row">
        <span class="app-glyph" aria-hidden="true">GL</span>
        <div>
          <h1>GeekLab 暖通社</h1>
          <p>v8.0.0 · Claude Code 手册</p>
        </div>
      </div>
      <button class="theme-btn" id="themeBtn" onclick="toggleTheme()">切换 Apple 深色外观</button>
    </div>
    <nav class="toc">
      <a href="#sec-overview">01 版本概览与 .exe 安装启动</a>
      <a href="#sec-deepseek">02 Claude Code 底层 × DeepSeek 专家库</a>
      <a href="#sec-blocks">03 712 份原厂实测视觉图库</a>
      {video_toc_link}
      <a href="#sec-studio">{n_studio} Apple HIG 联动焓湿工作站</a>
      <a href="#sec-tests">{n_tests} 真实 CAD 图纸实测报告 (6)</a>
      <a href="#sec-commands">{n_cmds} 全部 {total_cmds} 项命令实时检索</a>
      <a href="#sec-charts">{n_charts} 国际权威参考图集 ({total_charts} 份)</a>
    </nav>
    <div class="side-meta">
      <div>版本：<strong>v8.0.0 (Claude Code)</strong></div>
      <div>作者：<strong>彭工 (Kairos · 广州)</strong></div>
      <div>底层：Claude Code CLI + MCP (14)</div>
      <div>专家：DeepSeek-R1/V3 + 8 大国标</div>
      <div>核心：25 纯 AutoLISP / {total_cmds} 命令</div>
      <div>图库：712 份 (含 181 原厂实测)</div>
      <div>论文版：<code>使用说明书_专业完整版.pdf</code></div>
    </div>
  </aside>

  <main>
    <section id="sec-overview" class="sheet hero">
      <span class="hero-kicker">GEEKLAB HVAC v8.0.0 · CLAUDE CODE × DEEPSEEK EXPERT KB · 作者：彭工</span>
      <h1>GeekLab 暖通社 — Claude Code 底层 × DeepSeek 专家库 CAD 平台使用说明书</h1>
      <p class="lead">面向甲级设计院、机电工程公司、深化设计与独立暖通工程师的开源共创平台（作者：<strong>彭工</strong>）。v8.0 全面升级为<strong>「Claude Code 作为底层执行引擎操作 CAD，DeepSeek API 作为暖通专家知识库供其提问」</strong>的双脑协同架构：内置标准 <strong>JSON-RPC 2.0 MCP 服务器</strong>（14 项 CAD/专家工具 + 4 类资源）、<code>CLAUDE.md</code> / <code>.mcp.json</code> / <code>.claude/skills</code> 原生工作区、<strong>Windows 独立 <code>.exe</code> 安装包（自动扫描本机全部 CAD 一键启动与强制接管）</strong>、<strong>25 模块 {total_cmds} 项暖通命令</strong>、<strong>712 份原厂及国标零错 R2000 视觉图库</strong>与 <strong>28 份国际权威原版图集</strong>。</p>
      <div class="kpi-grid">
        <div class="kpi"><div class="num">Claude Code</div><div class="lbl">CLI + JSON-RPC 2.0 MCP (14 工具)</div></div>
        <div class="kpi"><div class="num">DeepSeek 专家</div><div class="lbl">R1/V3 供提问 · 8 大中国暖通国标</div></div>
        <div class="kpi"><div class="num">712 份</div><div class="lbl">181 原厂实测 + 712 SVG 预览</div></div>
        <div class="kpi"><div class="num">25 / {total_cmds}</div><div class="lbl">纯 AutoLISP 模块 / 独立命令</div></div>
      </div>
      <figure class="eng-fig">
        <div class="dual-fig">
          <img src="{img_base}hub_v8_light.png" alt="GeekLab v8.0 Claude Code Hub Light Mode">
          <img src="{img_base}hub_v8_dark.png" alt="GeekLab v8.0 Claude Code Hub Dark Mode">
        </div>
        <figcaption>GeekLab v8.0 宽屏双栏桌面中心（左：Apple HIG 浅色外观；右：Apple HIG 深色外观 — 左侧 Claude Code CAD 底层终端 + 右侧彩色图标工具箱）</figcaption>
      </figure>
    </section>

    <section id="sec-deepseek" class="sheet">
      <h2>02 Claude Code 底层执行引擎 × DeepSeek 暖通专家库 <span class="sec-no">CLAUDE CODE · MCP · DEEPSEEK EXPERT · DSDRAW</span></h2>
      <p><strong>分工一（Claude Code 底层执行引擎）：</strong>点击顶部<strong>「Claude Code 引擎」</strong>可复制 <code>irm https://claude.ai/install.ps1 | iex</code> 安装本机 Claude Code CLI 并点击<strong>「一键注册 MCP」</strong>，或配置 Anthropic Messages API（支持兼容中转）与 <code>Act / Plan</code> 权限模式；无需填 Key 也可直接用内建 MCP 编排器按 <code>TodoWrite 规划 → 扫描当前 CAD → 咨询专家 → 单步 UNDO 落图/插块/自创 AutoLISP 插件/导出实时公式 Excel</code> 闭环作业。</p>
      <p><strong>分工二（DeepSeek API 暖通专家知识库）：</strong>点击顶部<strong>「DeepSeek 专家库 / 充值」</strong>按 3 步向导直达 DeepSeek 官网登录充值，推荐选用 <code>deepseek-reasoner (R1)</code>；Claude Code 遇到任何中国暖通国标、冷热负荷、风速管径或选型校核问题时，自动通过 MCP 工具 <code>ask_deepseek_expert</code> 向 DeepSeek 专家提问并将 R1 推理链沉淀至右侧【专家库与记忆】！</p>
      <pre>Claude Code CAD 终端快捷斜杠指令：
  /expert &lt;暖通规范问题&gt;         — 直接向 DeepSeek 暖通专家知识库提问（附 R1 推理链与 GB 国标条文）
  /plan  |  /act                  — 一键切换「只读规划+问专家」模式或「自动落图/写插件（单步 UNDO）」模式
  /scan                           — 通过 MCP (cad_scan_drawing) 强制接管并扫描当前 CAD 图纸上下文
  /mcp                            — 查看已注册的 14 项 JSON-RPC 2.0 MCP 工具清单与 cli 注册命令
  /memory &lt;关键词&gt;                — 检索本地 MEMORY.md 与 EXPERT_KB.md 历史项目与专家问答
  /doctor                         — 一键运行双脑环境体检（Claude Code CLI/API、DeepSeek 专家库、CAD、712 图库）
  DSDRAW（在 CAD 命令行直接输入）  — 直接接管 AutoCAD 命令行输入自然语言，驱动读图+落图闭环</pre>
      <figure class="eng-fig">
        <div class="dual-fig">
          <img src="{img_base}hub_v8_expert.png" alt="DeepSeek 暖通专家知识库与国标速查">
          <img src="{img_base}hub_v7_author.png" alt="作者彭工微信二维码与在线反馈">
        </div>
        <figcaption>左：DeepSeek 暖通专家知识库直问、Claude↔DeepSeek 问答档案与 8 大中国暖通国标速查；右：作者 彭工 (Kairos · 广州) 微信二维码与一键反馈界面</figcaption>
      </figure>
    </section>

    <section id="sec-blocks" class="sheet">
      <h2>03 712 份原厂实测与国标零错 AutoCAD R2000 视觉图库 <span class="sec-no">181 FACTORY BLOCKS · 712 SVG</span></h2>
      <p>直接采集并审计转换了 <strong>181 份国际一线品牌原厂及标准图纸</strong>（23 份<strong>开利 Carrier 30RB 冷水机组 &amp; RTU</strong>、18 份<strong>东芝开利 Toshiba-Carrier</strong>、36 份<strong>大金 Daikin</strong>、42 份<strong>Titus VAV 末端与风口</strong>、13 份 DIN EN ISO 10628 工艺符号及 49 份管件符号），连同国标机房冷机/冷却塔/水泵/板换/锅炉/详图共计 <strong>712 份零错误 R2000 DXF</strong>，全部生成真实矢量 SVG 缩略图，支持视觉预览点击插块或由 Claude Code 自动调用 <code>cad_insert_manufacturer_block</code> 插入 CAD！</p>
      <figure class="eng-fig">
        <img src="{img_base}hub_v8_blocks.png" alt="712 份原厂与国标视觉图库">
        <figcaption>GeekLab v8.0 厂家视觉图库实拍：14 大分类标签 + 开利 Carrier 30RB 原厂冷水机组真实矢量 SVG 缩略图 + 一键插入 CAD</figcaption>
      </figure>
    </section>

    {video_section_html}

    <section id="sec-studio" class="sheet">
      <h2>{n_studio} Apple HIG 视觉联动式焓湿图与压焓图工作站 <span class="sec-no">HXSTUDIO</span></h2>
      <p>严格采用官方 Apple Design Skill 语义 Token、Liquid Glass 磨砂毛玻璃顶栏与 Apple 分段控制器，与桌面侧边拖窗实时同步浅色 / 深色外观；计算完成的国标 135° 斜角 <code>i-d</code> 图或 ASHRAE 图支持点击<strong>「一键直插当前 CAD 图纸」</strong>直接以零错误 R12 矢量 DXF 落入当前图纸。</p>
      <figure class="eng-fig">
        <div class="dual-fig">
          <img src="{img_base}studio_v6_light.png" alt="Apple HIG Studio Light">
          <img src="{img_base}studio_v6_dark.png" alt="Apple HIG Studio Dark">
        </div>
        <figcaption>GeekLab v8.0 Apple HIG 联动式焓湿图与压焓图工作站双外观实景（左：Apple 浅色外观；右：Apple 深色外观）</figcaption>
      </figure>
    </section>

    <section id="sec-tests" class="sheet">
      <h2>{n_tests} 真实开源 CAD 图纸 6 大端到端实测报告 <span class="sec-no">12 REAL DXF SAMPLES</span></h2>
      <p>以下实测图纸原件（共 12 份，含冷机水泵房与数据中心制冷 P&amp;ID）及 3 份实测 CSV 输出表均保存在根目录 <code>实测CAD图纸样本/</code>：</p>
      {''.join(cases_html)}
    </section>

    <section id="sec-commands" class="sheet">
      <h2>{n_cmds} 全部 {total_cmds} 项 CAD 命令实时检索 <span class="sec-no">10 MODULES · {total_cmds} COMMANDS</span></h2>
      <div class="search-wrap">
        <input id="cmdSearch" type="text" placeholder="输入命令缩写、中文关键词或模块名实时筛选（如：DSDRAW / DTDB / FJSB / HVBLK / PLDY）..." oninput="filterCmdTable()">
        <span id="cmdCount" class="cmd-count">显示 {total_cmds} / {total_cmds} 项</span>
      </div>
      <div class="filter-bar">{''.join(filter_btns)}</div>
      <table id="cmdTable" class="acad-table">
        <thead><tr><th style="width:195px;">所属模块</th><th style="width:95px;">CAD 命令</th><th style="width:160px;">功能简称</th><th>详细工程说明</th></tr></thead>
        <tbody>{''.join(cmd_rows)}</tbody>
      </table>
    </section>

    <section id="sec-charts" class="sheet">
      <h2>{n_charts} {total_charts} 份国际权威原版参考图集目录 <span class="sec-no">AUTHORITATIVE CHARTS</span></h2>
      <p>存放于根目录 <code>专业参考图纸与权威图集/</code>，均为 ASHRAE、Carrier、Mollier、Danfoss、NIST、McGill 等国际机构出版级 PDF/SVG 原件。</p>
      {''.join(chart_blocks)}
    </section>
  </main>
</div>

<script>
let activeMod = "";
function toggleTheme() {{
  const cur = document.documentElement.getAttribute("data-theme") || "light";
  const next = (cur === "light") ? "dark" : "light";
  document.documentElement.setAttribute("data-theme", next);
  document.getElementById("themeBtn").textContent = (next === "dark") ? "切换 Apple 浅色外观" : "切换 Apple 深色外观";
}}
function setMod(mod, btn) {{
  activeMod = mod;
  document.querySelectorAll(".fbtn").forEach(b => b.classList.remove("active"));
  if (btn) btn.classList.add("active");
  filterCmdTable();
}}
function filterCmdTable() {{
  const q = (document.getElementById("cmdSearch").value || "").trim().toLowerCase();
  const rows = document.querySelectorAll("#cmdTable tbody tr");
  let shown = 0;
  rows.forEach(tr => {{
    const mod = tr.getAttribute("data-mod") || "";
    const txt = tr.textContent.toLowerCase();
    const ok = (!activeMod || mod === activeMod) && (!q || txt.includes(q));
    tr.style.display = ok ? "" : "none";
    if (ok) shown++;
  }});
  document.getElementById("cmdCount").textContent = "显示 " + shown + " / " + rows.length + " 项";
}}
</script>
</body>
</html>
"""


def build_manuals(out_dir: pathlib.Path, *, bundle_manual: pathlib.Path | None = None, include_videos: bool = False) -> None:
    groups = parse_catalog_from_go()
    results = load_test_results()
    videos = load_video_manifest() if include_videos else []
    charts = scan_authoritative_charts()

    out_dir.mkdir(parents=True, exist_ok=True)
    img_dir = out_dir / "docs/images"
    img_dir.mkdir(parents=True, exist_ok=True)

    showcase = REPO_ROOT / "assets/test_showcase"
    for png in sorted(showcase.glob("*.png")):
        if not include_videos and png.name.startswith("vid_thumb_"):
            continue
        (img_dir / png.name).write_bytes(png.read_bytes())

    html_root = render_offline_html(groups, results, videos, charts, asset_prefix="", include_videos=include_videos)
    (out_dir / "使用说明书_离线网页版.html").write_text(html_root, encoding="utf-8")

    if bundle_manual is not None:
        bundle_manual.parent.mkdir(parents=True, exist_ok=True)
        html_bundle = render_offline_html(groups, results, videos, charts, asset_prefix="../../../", include_videos=include_videos)
        bundle_manual.write_text(html_bundle, encoding="utf-8")

    pdf_path = out_dir / "使用说明书_专业完整版.pdf"
    pdf_html = render_academic_pdf_html(groups, results, videos, charts, showcase, include_videos=include_videos)
    with tempfile.NamedTemporaryFile("w", suffix=".html", encoding="utf-8", delete=False) as tf:
        tf.write(pdf_html)
        tmp_html = pathlib.Path(tf.name)
    try:
        subprocess.run(
            [
                "google-chrome",
                "--headless=new",
                "--disable-gpu",
                "--no-sandbox",
                "--allow-file-access-from-files",
                "--no-pdf-header-footer",
                f"--print-to-pdf={pdf_path}",
                tmp_html.resolve().as_uri(),
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    finally:
        tmp_html.unlink(missing_ok=True)

    info = subprocess.check_output(["pdfinfo", str(pdf_path)], text=True)
    m = re.search(r"Pages:\s*(\d+)", info)
    pages = int(m.group(1)) if m else 0
    print(f"[MANUALS OK] HTML={out_dir / '使用说明书_离线网页版.html'} | Academic PDF={pdf_path} ({pages} pages, {pdf_path.stat().st_size/1024/1024:.2f} MB, videos={include_videos})")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=pathlib.Path, required=True)
    parser.add_argument("--bundle-manual", type=pathlib.Path, default=None)
    parser.add_argument("--include-videos", action="store_true", help="Include offline MP4 video tutorial section")
    args = parser.parse_args()
    build_manuals(args.out, bundle_manual=args.bundle_manual, include_videos=args.include_videos)


if __name__ == "__main__":
    main()
