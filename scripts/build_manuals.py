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
    ("04 智能图块与 629 份零错误图库", "v6.0 全面升级为 ezdxf 零审计错误 R2000 图库，彻底消除旧版 R12 缺 DASHED 线型报错。",
     "建议流程：使用 HVBLK / BKSS 检索插入离心/螺杆/风冷冷机、方/圆/闭式冷却塔、端吸/双吸/立式水泵、板换、锅炉、分集水器及 98 份大金原厂与 DIN10628 符号；通过 BKGL 管理四级共享图库。"),
    ("05 房间识别与面积负荷统计", "打通建筑平面图与冷热负荷、新风量及换气次数估算的数据闭环。",
     "建议流程：执行 FJSB 框选闭合房间边界与房间名文字 → 射线法精准归属面积与体积并按 GB 50736 匹配负荷指标 → 自动绘制国标三线表并同步导出 Excel CSV。"),
    ("06 CAD 与 Excel 双向联动", "基于 AutoCAD 实体唯一句柄（HANDLE）实现零错位往返数据更新。",
     "建议流程：WZDC 导出带 HANDLE 文字表 → 在 Excel 批量修改数十台设备型号、风量与冷量 → EXCY 预览差异 → EXGX 按 HANDLE 原位精准回写，全程支持单步 UNDO。"),
    ("07 暖通专业计算工具与联动工作站", "覆盖湿空气焓湿、风/水最不利环路水力、防排烟、留洞提资、保温防结露与节能回收。",
     "建议流程：CAD 内随时调用 FGYL（风管最不利环路书）、SGYL（水泵扬程计算书）、FGLD（穿墙留洞提资）、FKXH（散流器选型）、PYFQ（防烟分区校核）以及视觉联动的 HXSTUDIO 工作站。"),
    ("08 智能图纸校核", "正式提资、施工图自校与设计院院审前的 11 项自动化综合体检防线。",
     "建议流程：运行 STJC 排查重号、叠字、旧项目名残留、未闭合区、废止规范与 FGPZ 管综平面碰撞 → 输入 STDW 键入问题序号秒级居中缩放定位销项。"),
    ("09 批量打印与出图交付", "自动识别多尺寸图框、统一更新图签并按规范图号图名批量输出 PDF/DWG。",
     "建议流程：先用 TQXG 一键更新全图设计日期与版次 → PLDY 混合尺寸图框自动批量打印 PDF → TZML 生成标准图纸目录表与 Excel → TZCF 按图框拆分为单张独立 DWG。"),
    ("10 DeepSeek 双向闭环 AI 绘图与系统管理", "v6.0 核心突破：支持 DeepSeek API（deepseek-chat / deepseek-reasoner）双向读写 CAD 图纸。",
     "建议流程：在 Claude 暗炭灰终端输入 /key sk-你的密钥 即可启用；输入 /scan 或 DSREAD 扫描当前图纸反馈 API，或直接在 CAD 命令行输入 DSDRAW 下达自然语言绘图指令，所有落图包裹于单步 UNDO 并回传实体句柄。"),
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
<title>GeekLab 暖通社 CAD 智能设计辅助系统（v6.0.0）工程技术白皮书与使用说明书</title>
<style>
  @page {{
    size: A4 portrait;
    margin: 22mm 19mm 21mm 19mm;
    @top-left {{
      content: "GeekLab 暖通社工程技术白皮书  ·  v6.1.0";
      font-family: "Noto Serif CJK SC", serif;
      font-size: 7.8pt;
      color: #6E6E6E;
      border-bottom: 0.45pt solid #CFCFCF;
      padding-bottom: 2.5mm;
      margin-bottom: 4mm;
    }}
    @top-right {{
      content: "HVAC CAD Architecture · Apple HIG & DeepSeek";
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
  <span>GeekLab 暖通社工程技术白皮书  ·  技术报告号 GL-HVAC-2026-V6.1</span>
  <span>2026 年 12 月  ·  开源版本 v6.1.0</span>
</div>

<div class="paper-title">GeekLab 暖通社智能暖通 CAD 辅助设计系统（v6.1）：<br>Apple HIG 界面规范、R2000 零错图库与 DeepSeek 双向绘图</div>
<div class="paper-title-en">System Architecture, Apple Human Interface Guidelines UI System, Audited R2000 HVAC Block Library, and Bidirectional DeepSeek API–CAD Drawing Protocol (v6.1.0)</div>
<div class="paper-authors">GeekLab 暖通社工程技术研发组</div>
<div class="paper-affil">开源暖通设计软件共创社区 · 代码仓库：https://github.com/scalibnoca1977-pixel/HVACPro-CAD</div>

<div class="abstract-box">
  <p><span class="lbl">摘　要：</span>针对建筑设计院、机电工程公司与暖通工程师在 AutoCAD、中望 CAD 及浩辰 CAD 平台日常施工图设计中普遍存在的底图整理繁琐、设备图块插入报错、手工编号校核耗时、界面视觉割裂及缺乏原生大模型闭环绘图能力等工程痛点，本文系统阐述了 GeekLab 暖通社智能设计辅助插件 v6.1.0 的软件架构与关键工程实现。系统由 25 个零 ActiveX 依赖的纯标准 AutoLISP 核心模块（覆盖十大专业模块共 {total_cmds} 项独立 CAD 命令）、遵循 <strong>Apple Human Interface Guidelines（Apple Design Skill）</strong> 的原生 Windows 异步防卡死侧边拖窗、以及采用 Liquid Glass 毛玻璃导航与分组圆角卡片的联动式焓湿图与压焓图工作站三部分构成。全部 629 份暖通图库与详图均严格通过 <code>ezdxf.audit() == 0</code> 校验（含 98 份大金原厂与 DIN EN ISO 10628 国际实测图块），同时内建基于 DeepSeek API（<code>deepseek-chat</code> / <code>deepseek-reasoner</code>）的 5 工具双向闭环 CAD 协议（<code>HVAISCAN</code> / <code>HVAIRUN</code> / <code>DSDRAW</code>）。经新一轮覆盖全 10 大模块、全 629 图块、WCAG ≥ 4.5:1 对比度与实时工作站 API 的端到端自动化功能测试验证，系统各项核心指标均达到设计院工程实用要求。</p>
  <p><span class="lbl">关键词：</span>暖通空调（HVAC）；CAD 辅助设计；Apple HIG 界面规范；AutoCAD R2000 DXF；DeepSeek API；双向闭环绘图；湿空气焓湿图</p>
</div>

<div class="meta-strip">
  <div><strong>25 模块 · {total_cmds} 命令</strong><span>纯标准 AutoLISP · 全版本适配</span></div>
  <div><strong>629 份 R2000 图库</strong><span>0 审计错误 · 含 98 份原厂/ISO块</span></div>
  <div><strong>Apple HIG 联动界面</strong><span>浅/深双外观 · WCAG ≥ 4.5:1</span></div>
  <div><strong>DeepSeek 双向闭环</strong><span>实时读图 JSON ↔ 单步 UNDO 落图</span></div>
</div>

<div class="toc-box">
  <div class="toc-title">本文内容结构（Table of Contents）</div>
  <div class="toc-grid">
    <div><span>1　引言、工程痛点与 v6.1 底层缺陷根因修复</span><span>§1</span></div>
    <div><span>5　真实开源 CAD 图纸 6 大端到端定量实测</span><span>§5</span></div>
    <div><span>2　系统架构、全版本部署与 Apple HIG 界面设计</span><span>§2</span></div>
    <div><span>6　十大核心模块实战工作流与全功能测试矩阵</span><span>§6</span></div>
    <div><span>3　R2000 图库标准化与 629 份暖通图块审计</span><span>§3</span></div>
    <div><span>7　{total_charts} 份国际权威图集目录与联动计算工作站</span><span>§7</span></div>
    <div><span>4　DeepSeek API 双向闭环 CAD 读图画图协议</span><span>§4</span></div>
    <div><span>8　附录：全部 {total_cmds} 项命令索引与参考文献</span><span>§8</span></div>
  </div>
</div>

<!-- ==================== SECTION 1: INTRODUCTION & ROOT-CAUSE FIXES ==================== -->
<h2 class="page-break">1　引言、工程痛点与 v6.1 底层缺陷根因修复</h2>
<p>建筑暖通空调（HVAC）施工图设计具有专业规范密集（GB 50736、GB 50243、GB 51251、GB 50981）、跨专业底图变更频繁、热湿与水力计算迭代多以及出图校审工作量大等显著特征。尽管国内外已存在多款传统商业 CAD 插件，但在多版本 AutoCAD（2004–2027+、LT 2024+）及国产中望/浩辰 CAD 混合部署场景下，仍普遍存在加密狗限制、旧版 ANSI/GBK 编码乱码、图块插入异常、桌面界面风格割裂及缺乏现代 AI 大模型双向交互等问题。</p>
<p>GeekLab 暖通社 v6.1.0 在 v6.0.0 根治 DXF 插入故障、扩充 629 份零错 R2000 图库与构建 DeepSeek 双向闭环画图的基础上，严格引入 GitHub 开源 <strong>Apple Design Skill（<code>dickwu/apple-design-skill</code> + <code>bowen31337/apple-design</code>）</strong> 官方 Apple HIG 语义配色、Liquid Glass 导航材质、Apple 分段控制器与 WCAG ≥ 4.5:1 对比度校验体系，并完成覆盖全部 10 大模块与全量工作站接口的新一轮自动化功能验证（表 1）。</p>

<p class="table-caption">表 1　v6.1.0 关键工程重构与实测验证矩阵</p>
<table class="acad-table">
  <thead><tr><th style="width:19%;">工程问题域</th><th style="width:36%;">历史缺陷与实测故障根因</th><th>v6.1.0 工程重构与验证结果</th></tr></thead>
  <tbody>
    <tr><td><strong>DXF 插入报错</strong><br>（未定义线型 DASHED）</td><td>早期 R12（<code>AC1009</code>）手写导出器在 <code>LAYER</code> 表中引用了 <code>DASHED</code>/<code>DASHDOT</code> 却未输出 <code>LTYPE</code> 表，且在 R12 中混用了非法 <code>LWPOLYLINE</code> 实体与 <code>$INSUNITS</code> 变量，触发 AutoCAD 放弃图形并泄露 <code>1.000000</code> 比例参数。</td><td>图库全面升级为 <code>ezdxf</code> 驱动的严格 AutoCAD R2000（<code>AC1015</code>）标准；Studio 导出器升级为含完整 <code>LTYPE/LAYER</code> 表的纯 <code>LINE/CIRCLE/TEXT</code> 严格 R12；<code>16_details_blocks.lsp</code> 优先识别绝对路径、检测重名块并在异常时清空 <code>CMDACTIVE</code>。全量 629 份图块审计错误数为 <strong>0</strong>。</td></tr>
    <tr><td><strong>侧边拖窗防卡死</strong><br>（异步 Win32 架构）</td><td>Go 协程调度迁移 Win32 消息循环线程、定时器重复注册 <code>EnumWindows</code> 回调以及主线程同步 <code>SendMessageTimeout</code> 易引发启动卡死。</td><td>主入口 <code>runtime.LockOSThread()</code> 永久绑定 OS 线程；全局静态单回调 <code>enumWinCB</code> 零泄漏；全部 CAD 命令派发改为独立异步 Goroutine + <code>atomic.Bool</code> 防重入；<code>WM_ENTERSIZEMOVE</code> 拖动保护。</td></tr>
    <tr><td><strong>Apple HIG 官方 UI</strong><br>（侧边拖窗与工作站）</td><td>旧版界面缺少统一的系统级语义层级、圆角规范与对比度数学校验，侧边拖窗与焓湿图工作站视觉层次不够纯粹。</td><td>全面引入 <strong>Apple Design Skill</strong> 官方 HIG 语义 Token（浅色 <code>#F2F2F7</code>/<code>#FFFFFF</code>/<code>#0071EC</code>，深色 <code>#141416</code>/<code>#1C1C1E</code>/<code>#0974DF</code>）、Liquid Glass 悬浮毛玻璃工具条（仅限导航层，内容区零模糊）、Apple 分段控制器与同心圆角分组卡片，36 组文字对比度全量 ≥ 4.5:1。</td></tr>
    <tr><td><strong>DeepSeek 双向闭环</strong><br>（读图 + 自动落图）</td><td>早期 AI 助手仅支持关键词路由到既有命令，无法读取当前图纸图层/文字/房间，也无法接入 DeepSeek API 自主绘制暖通设备与管线。</td><td>通过 <code>24_deepseek_cad_agent.lsp</code> 与 <code>panel/deepseek.go</code> 的 5 工具协议，实现 <code>HVAISCAN</code> 实景读图 → DeepSeek 推理选型 → <code>HVAIRUN</code> 单步 UNDO 落图 → 实体句柄 JSON 回传的完整闭环。</td></tr>
  </tbody>
</table>

<!-- ==================== SECTION 2: ARCHITECTURE & LINKED UI ==================== -->
<h2>2　系统分层架构、全版本部署与 Apple HIG 联动界面设计</h2>
<p>系统采用三层松耦合架构：（1）<strong>纯标准 AutoLISP 核心执行层</strong>（25 个核心模块，零 <code>vl-*</code>/ActiveX 依赖，构建时同步输出 UTF-8 与零 <code>0x5C</code> 尾字节风险的 GBK 双编码副本，入口引导器 <code>HVACPro.lsp</code> 采用纯 7-bit ASCII 编码并依据 <code>LISPSYS</code> 系统变量自动路由）；（2）<strong>原生 Go Win32 侧边拖窗与 DeepSeek 双向代理层</strong>（<code>HVACDockPanel_x64/x86.exe</code>，零外部运行时依赖，内嵌本地 <code>127.0.0.1</code> HTTP 同步桥）；（3）<strong>独立离线热湿计算与图表工作站层</strong>（<code>HVACPro_Studio_x64/x86.exe</code>，内嵌 ASHRAE Hyland-Wexler 求解器与 Apple HIG 双外观 Canvas 高精度绘图引擎）。</p>

<p class="table-caption">表 2　全版本 CAD 平台适配与部署方式矩阵</p>
<table class="acad-table">
  <thead><tr><th style="width:24%;">目标 CAD 平台</th><th style="width:20%;">推荐部署方式</th><th>部署机制与兼容性说明</th></tr></thead>
  <tbody>
    <tr><td><strong>AutoCAD 2012–2027+<br>AutoCAD LT 2024+</strong></td><td>双击 <code>一键安装.bat</code></td><td>免管理员权限部署 <code>HVACPro.bundle</code> 至 <code>%APPDATA%\\Autodesk\\ApplicationPlugins\\</code>，按 <code>PackageContents.xml</code> 在 <code>SeriesMin="R18.2"</code> 及以上所有未来版本自动加载 25 模块与侧边拖窗。</td></tr>
    <tr><td><strong>AutoCAD 2004–2011<br>中望 / 浩辰 / BricsCAD</strong></td><td>拖入 <code>拖入CAD安装.lsp</code></td><td>纯 7-bit ASCII 拖拽安装器自动识别 ANSI/GBK 与 Unicode/UTF-8 引擎，自动写入 <code>acaddoc.lsp</code> 实现每次打开图纸静默加载。</td></tr>
    <tr><td><strong>原生工具选项板</strong></td><td><code>CTRL+3</code> 导入 <code>.xtp</code></td><td>导入根目录 <code>GeekLab暖通社_工具选项板.xtp</code>，即刻获得 71 个常用原生 CAD 面板按钮。</td></tr>
  </tbody>
</table>

<p>在视觉交互层面，v6.1.0 严格遵循 <strong>Apple Human Interface Guidelines（<code>materials.md</code> / <code>buttons.md</code> / <code>segmented-controls.md</code> / <code>typography.md</code>）</strong>：内容层采用清晰的分组圆角不透明卡片（浅色 <code>#F2F2F7</code> 基底 + <code>#FFFFFF</code> 卡片；深色 <code>#141416</code> 基底 + <code>#1C1C1E</code> 卡片），Liquid Glass 磨砂毛玻璃材质（<code>backdrop-filter: blur(24px) saturate(180%)</code> + 顶部高光描边）仅用于悬浮工具栏与导航层；每页严格限制 1 个 Prominent 系统蓝主操作按钮（<code>#0071EC</code> / <code>#0974DF</code>），其余采用 Tinted 与 Plain 次级层级。侧边拖窗与工作站通过 <code>%APPDATA%\\GeekLabHVAC\\ui_state.json</code> 与本地 <code>/api/ui-sync</code> 实时同步浅/深外观并支持一键直插当前 CAD 图纸（图 1）。</p>

<figure class="acad-fig">
  <div class="dual-img">
    <img src="{img_base}studio_v6_light.png" alt="Apple HIG Studio Light Mode">
    <img src="{img_base}studio_v6_dark.png" alt="Apple HIG Studio Dark Mode">
  </div>
  <figcaption>图 {f_studio}　GeekLab v6.1 Apple HIG 风格联动式焓湿图与工程计算工作站实景对比（左：Apple HIG 浅色外观；右：Apple HIG 深色外观，Liquid Glass 顶栏 + Apple 分段控制器 + 一键直插 CAD）</figcaption>
</figure>

<!-- ==================== SECTION 3: 629 AUDITED R2000 BLOCKS ==================== -->
<h2>3　AutoCAD R2000 图库标准化与 629 份暖通图块审计</h2>
<p>为彻底解决历史版本在真实 Windows AutoCAD 中插入 DXF 图块时出现的 <code>未定义的线型 DASHED</code> 错误，图块生成器 <code>scripts/generate_dxf_library.py</code> 全面采用 <code>ezdxf.new("R2000", setup=True)</code> 构建，显式注册 <code>CONTINUOUS</code>、<code>DASHED</code>、<code>DASHDOT</code>、<code>CENTER</code>、<code>HIDDEN</code> 完整线型表与国标暖通图层表，设定公制毫米单位 <code>$INSUNITS = 4</code>，并在落盘前强制执行 <code>doc.audit()</code> 断言零错误。</p>
<p>同时，面向冷热源机房深化设计实际需求，图库大幅扩充了精细化多图层设备图块（含蒸发器/冷凝器封头、抽管检修虚线框、法兰接管、多叶轴流风筒、惰性混凝土水泵基础、板片组与燃烧器烟囱等真实工程几何细节），并从国际开源社区及厂家标准库中收集并审计转化了 <strong>98 份真实开源 CAD 图块</strong>（含 36 份大金 Daikin 原厂平面/立面机组图块、13 份 DIN EN ISO 10628 工艺 P&amp;ID 标准符号与 49 份水风管件开源图块），图库总规模达到 <strong>629 份零错误 R2000 DXF 文件</strong>（详见表 3 与图 2）。</p>

<p class="table-caption">表 3　GeekLab v6.1.0 629 份零错误 AutoCAD R2000 共享图库分类与审计统计</p>
<table class="acad-table">
  <thead><tr><th style="width:22%;">图库大类</th><th style="width:12%;text-align:center;">文件数</th><th style="width:16%;text-align:center;">DXF 版本 / 审计</th><th>代表性工程图块与技术特征</th></tr></thead>
  <tbody>
    <tr><td><strong>冷热源机房核心设备</strong></td><td style="text-align:center;">132</td><td style="text-align:center;">R2000 · 0 错</td><td>离心/磁悬浮冷机（含抽管检修区）、双螺杆冷机、风冷模块热泵、方形横流/圆形逆流/密闭冷却塔、卧式端吸/双吸中开/立式管道泵、板式换热器、低氮冷凝燃气锅炉、定压补水机组、DN200–DN1200 分集水器</td></tr>
    <tr><td><strong>厂家原厂与国际图库</strong></td><td style="text-align:center;">98</td><td style="text-align:center;">R2000 · 0 错</td><td>36 份大金 Daikin 原厂实测主机/室内机平面与立面块（<code>eacreel/hhpro-hvac</code>）、13 份 DIN EN ISO 10628 暖通工艺符号、49 份开源水风系统管件符号</td></tr>
    <tr><td><strong>末端设备与多联机</strong></td><td style="text-align:center;">60</td><td style="text-align:center;">R2000 · 0 错</td><td>FP-34~FP-238 卧式暗装/卡式风机盘管、5K~60K 多段组合式 AHU/PAU/ERV（含混合段、G4+F8 过滤器、表冷段、风机与消声段）、8–96HP 多联机室外机</td></tr>
    <tr><td><strong>风口、风阀与水阀附件</strong></td><td style="text-align:center;">209</td><td style="text-align:center;">R2000 · 0 错</td><td>60 份方/圆/旋流/条缝/百叶/排烟口、52 份 70℃/280℃ 防火阀/VCD/VAV/消声器、97 份 DN20–DN300 闸阀/蝶阀/电动二三通阀/平衡阀/Y 型过滤器</td></tr>
    <tr><td><strong>通风风机与洁净抗震</strong></td><td style="text-align:center;">80</td><td style="text-align:center;">R2000 · 0 错</td><td>36 份高温消防排烟风机/加压送风机、44 份柱型散热器、地暖分集水器、FFU/HEPA/层流天花及 GB 50981 抗震支吊架与 02S404 防水套管</td></tr>
    <tr><td><strong>施工大样与多海拔焓湿图</strong></td><td style="text-align:center;">50</td><td style="text-align:center;">R2000 · 0 错</td><td>40 份完整分层施工详图（D01–D40，含图框与工艺说明）+ 10 份 0m–3650m 多海拔国标 135° 与 ASHRAE 全矢量 DXF 焓湿图</td></tr>
  </tbody>
</table>

<figure class="acad-fig">
  <img src="{img_base}real_cad_02.png" alt="Real LibreCAD Plant Equipment Blocks">
  <figcaption>图 {f_blocks}　真实桌面 CAD（LibreCAD 2.2）实机打开 GeekLab 扩充冷热源设备图块库（离心/螺杆/风冷冷机、方/圆冷却塔、端吸/双吸泵、板换、锅炉与 AHU 零错误加载验证）</figcaption>
</figure>

<!-- ==================== SECTION 4: DEEPSEEK BIDIRECTIONAL CAD PROTOCOL ==================== -->
<h2>4　DeepSeek API 双向闭环 CAD 读图与自动画图协议</h2>
<p>为响应暖通工程师利用国产顶尖大模型（DeepSeek V3 / R1）直接辅助制图的实际需求，系统在侧边拖窗内嵌了 <strong>Apple HIG 风格 DeepSeek 双向终端标签页</strong>，并在 AutoCAD 内部构建了 <code>src/core/24_deepseek_cad_agent.lsp</code> 模块，形成“自然语言输入 → 实时读取 CAD 图纸 → 工程参数核算 → 安全脚本落图 → 图元句柄回传 API 验证”的完整多轮双向闭环。</p>

<h3>4.1　双向通信机制与 5 工具结构化接口</h3>
<p>用户既可在侧边终端直接对话（支持斜杠命令 <code>/key sk-...</code> 保存密钥至 <code>%APPDATA%\\GeekLabHVAC\\deepseek_config.json</code>、<code>/model deepseek-chat|deepseek-reasoner</code> 切换模型、<code>/scan</code> 立即读图、<code>/clear</code> 重置上下文），亦可在 AutoCAD 命令行直接键入 <code>DSDRAW</code> 接管命令行输入。表 4 给出了向 DeepSeek API 注册的 5 个标准函数调用（Function Calling）工具契约。</p>

<p class="table-caption">表 4　DeepSeek API 双向闭环 CAD 代理 5 项结构化工具协议规范</p>
<table class="acad-table">
  <thead><tr><th style="width:23%;">工具名称</th><th style="width:17%;">CAD 侧驱动命令</th><th>输入/输出数据契约与安全机制</th></tr></thead>
  <tbody>
    <tr><td class="mono">inspect_cad_drawing</td><td class="mono">HVAISCAN / DSREAD</td><td>静默遍历模型空间，输出 <code>%TEMP%\\geeklab_cad_ctx.json</code>（含图纸名、比例、坐标范围、最多 60 图层、各图元计数、120 条带坐标与 HANDLE 的文字、图块统计及 50 个闭合房间面积），通过 <code>.done</code> 原子信号回传给 DeepSeek API。</td></tr>
    <tr><td class="mono">draw_cad_elements</td><td class="mono">HVAIRUN</td><td>将 DeepSeek 生成的 <code>line</code>/<code>rect</code>/<code>circle</code>/<code>poly</code>/<code>text</code>/<code>duct</code>（双线风管+中心线+标注）/<code>pipe</code>（供回水管）/<code>room</code>（闭合房间+自动面积标注）编译为严格转义的纯 AutoLISP 脚本，在单步 <code>UNDO</code> 事务中调用 <code>entmake</code> 落图，并将新建图元数量、坐标范围与实体句柄数组写回 <code>geeklab_cad_result.json</code> 反馈给 API。</td></tr>
    <tr><td class="mono">insert_hvac_block</td><td class="mono">HVAIRUN + HVBLK</td><td>按中英文关键词（如“离心冷水机组 1400kW”“方形冷却塔 500T”“卧式端吸离心水泵”“daikin”）自动检索 629 份零错误 R2000 <code>block_index.csv</code> 并在指定坐标/比例/转角处安全插入，同时附加设备位号文字并回传确认结果。</td></tr>
    <tr><td class="mono">run_hvac_command</td><td class="mono">WM_COPYDATA / KEYS</td><td>直接调用插件既有 227 项标准命令（如 <code>DTDB</code> 底图对比、<code>FJSB</code> 房间面积、<code>STJC</code> 智能审图、<code>PLDY</code> 批量 PDF），实现大模型与传统确定性工程算法的无缝协同。</td></tr>
    <tr><td class="mono">hvac_engineering_calc</td><td class="mono">内置 Go 求解器</td><td>在落图前即时核算冷负荷（<code>Q = A·q</code>）、冷冻水流量与经济管径（<code>G = 0.86Q/Δt</code>）及矩形风管推荐截面，确保 AI 绘制尺寸严格符合设计规范。</td></tr>
  </tbody>
</table>

<pre class="acad-code">快速上手 DeepSeek CAD 双向绘图（3 步配置）：
  Step 1. 在左侧 Apple HIG 侧边终端输入：/key sk-你的DeepSeek密钥  （密钥仅存本机 %APPDATA%\\GeekLabHVAC\\deepseek_config.json）
  Step 2. 可选切换模型：/model deepseek-chat（V3 快速绘图，默认） 或  /model deepseek-reasoner（R1 深度推理）
  Step 3. 在终端直接输入需求，或在 CAD 命令行输入 DSDRAW：
          &gt; 读取当前机房图纸，新建 18.5×11.5m 制冷机房并布置 2 台 1400kW 离心冷机、3 台端吸泵、DN250 供回总管与 800×400 送风管
  撤销保护：每轮绘图自动包裹于单步 AutoCAD UNDO 编组内，按一次 Ctrl+Z 即可完整撤销。</pre>

<figure class="acad-fig">
  <img src="{img_base}real_cad_05.png" alt="DeepSeek Bidirectional CAD Drawing Live Capture">
  <figcaption>图 {f_deepseek}　DeepSeek API 双向闭环 CAD 读图与自动画图实机验证截帧（实时工具调用树与真实桌面 CAD 加载的 212.8 m² 制冷机房图纸）</figcaption>
</figure>

<!-- ==================== SECTION 5: REAL CAD BENCHMARKS ==================== -->
<h2>5　真实开源暖通与建筑 CAD 图纸端到端定量实测</h2>
<p>为客观检验插件核心 AutoLISP 算法在真实工程图纸中的稳健性与精度，研发组从 GitHub 及国际开源工程社区采集了 <strong>12 份真实开源建筑与暖通 <code>.dxf</code> 图纸</strong>（含商业综合体暖通施工图、大型 XREF 建筑平面、公制户型、中国国标暖通图、冷冻机房水泵房平面及数据中心制冷 P&amp;ID，全部随包附于 <code>实测CAD图纸样本/</code>），对核心算法进行了 6 组端到端实测验证。</p>

{''.join(cases_blocks_re)}

<!-- ==================== SECTION 6: WORKFLOWS ==================== -->
<h2 class="page-break">6　十大核心模块实战工作流与全功能验证矩阵</h2>
<p>插件围绕暖通设计师“接图 → 绘图 → 标注 → 图库 → 算量 → Excel 同步 → 专业计算 → 审图 → 出图 → AI 协同”的全生命周期划分为十大独立模块，各模块可按需自由组合（表 {t_mod_final}）。全部 25 个核心模块、227 项命令及本地工作站 API 均已纳入自动化回归验证套件，确保发布前核心算法、双编码兼容、629 图块零错审计与 Apple HIG 界面对比度全部达标。</p>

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
<p>本附录完整列出 GeekLab 暖通社 v6.0.0 全部十大模块共计 <strong>{total_cmds} 项独立 CAD 命令</strong>（另含主面板别名 <code>HVAC</code> 及内部回显命令 <code>HVAIECHO</code>，总计 229 个 AutoLISP 命令入口）。所有命令均可在 CAD 命令行直接键入，或通过 Claude 暗炭灰侧边拖窗中文/拼音模糊检索异步执行。</p>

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
<title>GeekLab 暖通社 v6.1.0 — Apple HIG 专业使用说明书与 227 命令检索</title>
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
          <p>v6.1.0 · Apple HIG 离线手册</p>
        </div>
      </div>
      <button class="theme-btn" id="themeBtn" onclick="toggleTheme()">切换 Apple 深色外观</button>
    </div>
    <nav class="toc">
      <a href="#sec-overview">01 版本概览与核心升级</a>
      <a href="#sec-deepseek">02 DeepSeek 双向闭环画图</a>
      <a href="#sec-blocks">03 629 份零错误 R2000 图库</a>
      {video_toc_link}
      <a href="#sec-studio">{n_studio} Apple HIG 联动图表工作站</a>
      <a href="#sec-tests">{n_tests} 真实 CAD 图纸实测报告 (6)</a>
      <a href="#sec-commands">{n_cmds} 全部 {total_cmds} 项命令实时检索</a>
      <a href="#sec-charts">{n_charts} 国际权威参考图集 ({total_charts} 份)</a>
    </nav>
    <div class="side-meta">
      <div>版本：<strong>v6.1.0</strong></div>
      <div>UI：Apple HIG (WCAG ≥ 4.5:1)</div>
      <div>核心：25 纯 AutoLISP / {total_cmds} 命令</div>
      <div>图库：629 份 R2000 零错图块</div>
      <div>AI：DeepSeek V3 / R1 双向闭环</div>
      <div>论文版：<code>使用说明书_专业完整版.pdf</code></div>
    </div>
  </aside>

  <main>
    <section id="sec-overview" class="sheet hero">
      <span class="hero-kicker">GEEKLAB HVAC v6.1.0 · APPLE HIG DESIGN SYSTEM</span>
      <h1>GeekLab 暖通社 — CAD 智能设计辅助插件专业使用说明书</h1>
      <p class="lead">面向建筑设计院、工程公司、深化设计及独立暖通工程师的全版本开源 CAD 辅助设计系统。全面采用官方 Apple Human Interface Guidelines（Apple Design Skill）界面规范，集 25 个纯标准 AutoLISP 核心模块、Apple HIG 浅/深双外观联动拖窗、DeepSeek API 双向闭环读图画图、629 份零错 R2000 图库与 28 份国际权威图集于一体。</p>
      <div class="kpi-grid">
        <div class="kpi"><div class="num">25 / {total_cmds}</div><div class="lbl">纯 AutoLISP 模块 / 独立命令</div></div>
        <div class="kpi"><div class="num">629 份</div><div class="lbl">ezdxf 零错 R2000 暖通图块</div></div>
        <div class="kpi"><div class="num">Apple HIG</div><div class="lbl">Liquid Glass · WCAG ≥ 4.5:1</div></div>
        <div class="kpi"><div class="num">DeepSeek</div><div class="lbl">双向读图 JSON + 单步 UNDO 落图</div></div>
      </div>
    </section>

    <section id="sec-deepseek" class="sheet">
      <h2>02 DeepSeek API 双向闭环 CAD 读图与自动画图 <span class="sec-no">DSDRAW · HVAISCAN · HVAIRUN</span></h2>
      <p>在左侧 Apple HIG 侧边拖窗的 <strong>DeepSeek AI 终端</strong> 中直接输入 <code>/key sk-你的DeepSeek密钥</code> 即可启用 DeepSeek V3（<code>deepseek-chat</code>）或 R1（<code>deepseek-reasoner</code>）。插件通过 5 项结构化工具让 DeepSeek 实时读取当前 CAD 图纸内容（图层、实体计数、文字坐标与句柄、图块、闭合房间面积），先核算水量/管径/风管尺寸，再在单步 UNDO 中调用 <code>entmake</code> 绘图与 629 图库插块，并将真实创建的实体句柄回传给 DeepSeek 验证。</p>
      <pre>终端快捷命令：
  /key sk-你的密钥                 — 保存 DeepSeek API Key 至本机 %APPDATA%\\GeekLabHVAC\\deepseek_config.json
  /model deepseek-chat            — 切换 DeepSeek-V3（快速绘图）或 /model deepseek-reasoner（R1 深度推理）
  /scan                           — 立即执行 HVAISCAN 扫描当前 CAD 图纸并展示统计
  DSDRAW（在 CAD 命令行直接输入）  — 直接接管 AutoCAD 命令行输入自然语言，自动驱动读图+落图闭环</pre>
      <figure class="eng-fig">
        <img src="{img_base}real_cad_05.png" alt="DeepSeek 双向画图实机界面">
        <figcaption>真实桌面 CAD 双向闭环实测：自动读回水泵房并绘制 212.8 m² 制冷机房与管网</figcaption>
      </figure>
    </section>

    <section id="sec-blocks" class="sheet">
      <h2>03 629 份零错误 AutoCAD R2000 暖通设备图库 <span class="sec-no">HVBLK · BKSS · BKGL</span></h2>
      <p>彻底根治旧版因 R12 缺失 <code>LTYPE</code> 表引发的 <code>未定义的线型 DASHED</code> 插入失败问题。全部 629 份 DXF 均通过 <code>ezdxf.audit() == 0</code> 校验并在 LibreCAD 实机打开验证，新增离心/螺杆/风冷冷机（带抽管检修区）、方/圆/密闭冷却塔、卧式端吸/双吸中开/立式管道水泵、板换、低氮燃气锅炉、膨胀定压机组及 98 份大金 Daikin 原厂与 DIN EN ISO 10628 实测 CAD 图块。</p>
      <figure class="eng-fig">
        <img src="{img_base}real_cad_02.png" alt="629 份 R2000 机房图块实机加载">
        <figcaption>真实桌面 CAD 加载扩充冷热源设备图块库（离心/螺杆/风冷冷机、方/圆冷却塔、端吸/双吸泵、板换、锅炉与 AHU）</figcaption>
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
        <figcaption>GeekLab v6.1 Apple HIG 联动工作站双外观实景（左：Apple 浅色外观；右：Apple 深色外观）</figcaption>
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
