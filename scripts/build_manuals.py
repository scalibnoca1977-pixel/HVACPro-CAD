#!/usr/bin/env python3
"""
GeekLab 暖通社 v5.0.0 — 纯黑白极简工程风离线网页版 + A4 出版级 PDF 完整说明书构建器
生成交付物：
  1. 使用说明书_离线网页版.html（纯黑白设计院纸面风格、零蓝色填充、内置6集<video>播放器、222项命令实时搜索、6大真实CAD图纸实测报告）
  2. 使用说明书_专业完整版.pdf（经无头 Chrome @page A4 排版输出、含封面/目录/6大实测图文报告/222项命令全表/28份权威图集目录/6集视频分镜索引）
  3. HVACPro.bundle/Contents/docs/HVACPro_Manual.html（供 CAD 内 HVHELP 直接打开）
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
    """Parse all 10 modules and 222 unique commands from panel/catalog.go."""
    go_src = (REPO_ROOT / "panel/catalog.go").read_text(encoding="utf-8")
    body = go_src[go_src.index("func DefaultCatalog()") :]
    group_blocks = re.split(r"\{\s*\n\s*ID:", body)[1:]
    groups: list[tuple[str, list[tuple[str, str, str]]]] = []
    for gb in group_blocks:
        nm = re.search(r'Name:\s*"([^"]+)"', gb).group(1)
        cmds = re.findall(r'\{Code:\s*"([^"]+)",\s*Title:\s*"([^"]+)",\s*Desc:\s*"([^"]+)"', gb)
        if cmds:
            groups.append((nm, cmds))
    return groups


def scan_authoritative_charts() -> list[tuple[str, list[dict]]]:
    """Scan all curated authoritative reference charts with file size & PDF page counts."""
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
                items.append(
                    {
                        "name": f.name,
                        "ext": ext,
                        "pages": pages,
                        "size_kb": round(f.stat().st_size / 1024.0, 1),
                    }
                )
        sections.append((sub.name, items))
    return sections


def load_test_results() -> dict:
    return json.loads((REPO_ROOT / "assets/test_showcase/test_results.json").read_text(encoding="utf-8"))


def load_video_manifest() -> list[dict]:
    return json.loads((REPO_ROOT / "assets/tutorial_videos/manifest.json").read_text(encoding="utf-8"))


VIDEO_DESCRIPTIONS = {
    "01": {
        "title": "第 01 集：一键安装与黑白常驻侧边拖窗上手指南",
        "cmds": ["HVPANEL", "HV", "HVSET", "HVLAY", "HVVER", "HXSTUDIO"],
        "summary": "演示全版本 AutoCAD / 中望 / 浩辰零门槛安装、v5.0 防卡死异步拖窗架构、左/右吸附、纯黑白工程主题与首次绘图的标准初始化流程。",
    },
    "02": {
        "title": "第 02 集：建筑底图清理灰显与新旧底图对比",
        "cmds": ["JHTJ", "DTQL", "DTCL", "DTDB", "PLJD", "DTTH", "XFXR"],
        "summary": "结合真实 GitHub 开源建筑底图（floorplan.dxf 967 实体）与商业综合体两版施工图，实测演示一键减负 37.3%、底图锁定灰显与几何指纹级新旧底图对比。",
    },
    "03": {
        "title": "第 03 集：房间识别面积统计与 Excel 双向同步",
        "cmds": ["FJSB", "MJLE", "FHJS", "WZDC", "EXGX", "EXCY", "BGEX", "EXBG"],
        "summary": "基于真实公制户型图（apartment.dxf）演示 FJSB 射线法房间识别、GB 50736 负荷估算，以及基于实体句柄 HANDLE 的 CAD-Excel 精准双向修改闭环。",
    },
    "04": {
        "title": "第 04 集：设备重编号、综合审图定位与批量出图",
        "cmds": ["BHCP", "BHJC", "WZCT", "STJC", "STDW", "TKXG", "PLDY", "TZML"],
        "summary": "结合中国国标施工图与设备机房平面图，演示从左到右上到下有序重编号、重复/漏号与废止规范体检、11 项全图审图定位及自动识框批量打 PDF。",
    },
    "05": {
        "title": "第 05 集：风管水管绘图、最不利环路计算与留洞提资",
        "cmds": ["FD", "SG", "FGPZ", "FGYL", "SGYL", "FGLD", "FKXH", "PYFQ", "GCTZ"],
        "summary": "实测商业综合体 12 处风/水管平面碰撞扫描、ConduitCAD 风/水系统最不利环路逐段阻力与水泵扬程计算书生成，以及穿墙留洞与防排烟核算。",
    },
    "06": {
        "title": "第 06 集：AI 自然语言助手与专业焓湿图工作站实战",
        "cmds": ["HVAI", "HXSTUDIO", "HX", "KQCL", "HXT", "QXK", "ZLJ"],
        "summary": "演示中文自然语言直驱 40+ 高频 CAD 工作流，实景讲解纯黑白双坐标系焓湿图/压焓图工作站与 28 份国际官方原版权威参考图集的查阅使用。",
    },
}


MODULE_WORKFLOWS = [
    (
        "01 建筑底图处理",
        "解决暖通设计师接收建筑专业提资图后的前期整理、瘦身、锁定与变更比对痛点。",
        "标准流程：拿到建筑图后先运行 `JHTJ` 诊断卡顿源 → `DTQL` 一键清理家具/填充/冗余标注 → `PLJD` 抽稀复杂曲线顶点 → `DTCL` 全底图 8 号灰显并锁定防误改；建筑改图后执行 `DTDB` 框选新旧两版，自动输出新增、删除、未变分层结果与变更汇总表。",
        "代表命令：`DTQL`、`DTCL`、`DTDB`、`DTTH`、`XRFX`、`ZWSB`、`JHTJ`、`PLJD`、`Z0`",
    ),
    (
        "02 CAD 高效绘图工具",
        "面向全工程制图的跨专业通用高效编辑与暖通专业双线风/水管快速绘制工具。",
        "标准流程：通用编辑使用 `PLDQ` 对齐、`PLPJ` 等距排列、`DXPX` 批量偏移、`XDDK` 交叉管线一键打断避让、`WJJG` 查重叠线、`KJBL` 快速克隆视口；暖通绘图使用 `FD` 贴墙双线风管、`SG` 多管并行空调水管、`FGPX` 坡度箭头与 `FGBD/SGBD` 标高标注。",
        "代表命令：`FD`、`SG`、`PLDQ`、`PLPJ`、`PLBH`、`DXLJ`、`XDDK`、`DXPX`、`PLFX`、`WJJG`、`KJBL`、`FGPX`、`FGBD`、`SGBD`",
    ),
    (
        "03 智能文字与标注",
        "消除机械双击改字、手工重编号、逐条相加风量冷量以及设计说明错别字漏查的日常高频痛点。",
        "标准流程：`BHCP` 框选上百台设备一键按“从左到右、从上到下”有序重排 → `BHJC` 扫描重复与跳号 → `WZCT` 自动检出暖通错别字与废止国标（如 GB50019-2003）→ `WZZJ/WZHZ/WZDX/WZJX` 批量加前后缀、加框、改字高、拆分合并 → `SZQH/SZYS` 框选图中数字直接求和或四则运算。",
        "代表命令：`BHCP`、`BHJC`、`WZCT`、`WZTH`、`WZZJ`、`WZHZ`、`WZXG`、`WZDX`、`WZJX`、`SZQH`、`SZYS`、`ZBXB`、`BZLJ`",
    ),
    (
        "04 智能图块与共享图库",
        "沉淀 GeekLab 暖通社四级共享图库（个人 / 企业 / 社区 / 厂家），内置 463 份标准暖通 DXF 图块与大样。",
        "标准流程：通过 `BKSS` 快速检索、`BKGL` 浏览四级图库、`BKTJ` 统计全图图块数量生成明细、`BKTH` 批量替换图块、`BKCJ/BKGM/BKJD/BKTY` 一键裁剪、改名、重设基点与统一块内图层，并支持 `FKSX` 按区域/路径自动均匀布置风口图块。",
        "代表命令：`BKSS`、`BKGL`、`BKTJ`、`BKTH`、`BKSX`、`BKCJ`、`BKGM`、`BKJD`、`BKTY`、`FKSX`、`BKSC`",
    ),
    (
        "05 房间识别与面积统计",
        "打通建筑平面图与暖通负荷估算的数据桥梁，一步完成面积、体积与冷热新风量统计。",
        "标准流程：执行 `FJSB` 框选封闭房间多段线与房间名文字 → 插件以射线法自动归属每个房间的名称、净面积与体积，并依据 GB 50736 房间类型库自动估算冷负荷、热负荷、新风量及换气次数 → 直接在图面绘制国标三线表并同步导出 Excel CSV。",
        "代表命令：`FJSB`、`MJLE`、`FHJS`、`XFLJ`、`FJMJ`、`DTBH`",
    ),
    (
        "06 CAD 与 Excel 双向联动",
        "GeekLab 暖通社核心王牌模块：基于 CAD 实体唯一句柄（HANDLE）实现零错位双向数据同步。",
        "标准流程：执行 `WZDC` 将图纸文字连同唯一 HANDLE 导出为 CSV → 在 Excel 中批量编辑 50 台设备风量、冷量、电功率或型号 → 回到 CAD 先运行 `EXCY` 预览核对差异 → 执行 `EXGX` 按 HANDLE 精准原位回写全部文字；同时支持 `BGEX/EXBG` 表格互转与 `SBBG/CLBG` 自动生成设备材料表。",
        "代表命令：`WZDC`、`EXGX`、`EXCY`、`BGEX`、`EXBG`、`SBBG`、`CLBG`、`DTBH`",
    ),
    (
        "07 暖通专业计算工具",
        "覆盖负荷、风管/水管最不利环路水力、湿空气焓湿、防排烟、留洞提资、保温防结露与节能回收的全套设计计算。",
        "标准流程：CAD 内随时调用 `FGYL`（风管最不利环路阻力与风机全压）、`SGYL`（空调水系统阻力与水泵扬程）、`FGLD`（穿墙/穿板留洞提资）、`FGPZ`（风/水管平面碰撞检测）、`FKXH`（风口选型与射程）、`PYFQ`（防排烟分区 GB 51251）、`GRHS`（热回收节能）、`KTSY`（水压试验与膨胀水箱）与 `HXSTUDIO` 独立焓湿图工作站。",
        "代表命令：`FGYL`、`SGYL`、`FGLD`、`FGPZ`、`FKXH`、`SFJS`、`RSJS`、`JZZB`、`GRHS`、`PYFQ`、`FDBH`、`KTSY`、`GCTZ`、`HXSTUDIO`",
    ),
    (
        "08 智能图纸校核",
        "正式提资、施工图自校与设计院院审前的自动化 11 项综合体检防线。",
        "标准流程：运行 `STJC` 扫描全图重叠文字、编号重漏、图框信息完整性、平面与设备表一致性、未替换旧项目名、废止规范编号及未闭合区域，生成带编号问题清单 → 输入 `STDW` 键入问题序号即可秒级缩放居中定位至问题现场逐一销项。",
        "代表命令：`STJC`、`STDW`、`SBHD`、`CDWZ`、`BHJC`、`WZCT`、`TKJC`、`FGPZ`",
    ),
    (
        "09 批量打印与出图",
        "面向全专业 CAD 设计师的高效交付自动化引擎，彻底告别逐张框选打印与手工整理目录。",
        "标准流程：先用 `TKXG` 批量更新全套图框的设计日期、版次与工程号 → 运行 `PLDY` 自动识别图纸中全部标准/加长图框、提取图号与图名并批量输出命名规范的 PDF → 执行 `TZML` 自动汇总图框属性生成国标图纸目录表，或用 `PLCF` 一键拆分为独立单张 DWG。",
        "代表命令：`PLDY`、`TZML`、`TKXG`、`PLCF`、`PDFHB`、`TKSB`",
    ),
    (
        "10 AI Agent 智能设计助手",
        "面向未来的自然语言交互中枢，无需死记 222 个快捷键即可通过中文口语驱动插件执行复杂任务。",
        "标准流程：在黑白常驻侧边拖窗底部或 CAD 命令行输入 `HVAI`，直接输入如“把当前图纸所有设备重新编号”、“检查风管水管有没有碰撞并生成留洞”、“统计办公室面积导出 Excel”等自然语言 → 离线规则引擎（及可选自有 OpenAI 兼容 API）即时匹配目标命令并展示预览确认卡片，所有批量修改均受 CAD UNDO 保护。",
        "代表命令：`HVAI`、`HVPANEL`、`HV`、`HVDIAG`、`HVHELP`",
    ),
]


def _render_case_metrics_html(case: dict) -> str:
    """Build crisp GB three-line table rows for each real CAD test case."""
    cid = case["id"]
    rows: list[tuple[str, str, str]] = []
    if cid == "CASE-01":
        rows.append(("测试图纸与来源", case["drawing"], case["source"]))
        rows.append(("图面规模", f"{case['entities_total']} 实体 / {case['layers_total']} 图层", "完整商业综合体暖通平面"))
        for lay, info in case["layer_lengths"].items():
            rows.append((f"图层长度统计 ({lay})", f"{info['total_len']} m ({info['count']} 段)", "XJCC 真实 AutoLISP 累加"))
        rows.append(("管综平面碰撞扫描 (FGPZ)", f"检出 {case['clashes_detected']} 处交叉碰撞", "已于平面黑圈+叉号精准标注"))
    elif cid == "CASE-02":
        rows.append(("对比图纸组", case["drawing"], case["source"]))
        rows.append(("基线版 / 新版线段数", f"{case['old_lines']} 条 / {case['new_lines']} 条", "hvac:diff-sig-line 归一化指纹"))
        rows.append(("无变化构件", f"{case['unchanged']} 条", "浅灰细实线静默展示"))
        rows.append(("新增构件", f"{case['added']} 条", "粗黑实线高亮标记"))
        rows.append(("已删除构件", f"{case['deleted']} 条", "深灰虚线高亮标记"))
    elif cid == "CASE-03":
        rows.append(("测试图纸与来源", case["drawing"], case["source"]))
        rows.append(("清理前实体总数", f"{case['entities_before']} 项", "含大量 XREF 家具、标注与临时层"))
        rows.append(("DTQL 清理减负", f"移除 {case['entities_removed']} 项（减负 {case['entities_removed']*100/case['entities_before']:.1f}%）", f"保留净建筑主体 {case['entities_after_clean']} 项"))
        rows.append(("PLJD 多段线顶点抽稀", f"{case['poly_verts_before']} 顶点 -> {case['poly_verts_after']} 顶点", "hvac:simplify-poly-pts 无损保形"))
    elif cid == "CASE-04":
        rows.append(("测试图纸与来源", case["drawing"], case["source"]))
        for rm in case["rooms"]:
            rows.append(
                (
                    f"房间识别：{rm['name']}",
                    f"面积 {rm['area_m2']} m² / 体积 {rm['vol_m3']} m³",
                    f"分类[{rm['type']}] | 冷 {rm['qc_kw']} kW | 热 {rm['qh_kw']} kW | 新/排风 {int(rm['air_m3h'])} m³/h",
                )
            )
        rows.append(("整户合计与 CSV 导出", f"总面积 {case['total_area_m2']} m² | 总冷 {case['total_qc_kw']} kW | 总热 {case['total_qh_kw']} kW", f"导出文件：{case['csv']}"))
    elif cid == "CASE-05":
        rows.append(("测试图纸与来源", case["drawing"], case["source"]))
        rows.append(("中国国标图实体与文字导出", f"{case['cn_entities']} 实体 / 导出 {case['cn_texts_exported']} 条带 HANDLE 文字", f"WZDC 输出：{case['csv']}"))
        rows.append(("设备位号自动解析 (BHCP)", f"识别设备位号：{', '.join(case['eq_tags_recognized'])}", "hvac:parse-code-num 准确提取前缀与序号"))
        rows.append(("编号重漏检查 (BHJC)", f"重复号 {case['seq_check_sample']['dups']} / 遗漏号 {case['seq_check_sample']['missing']}", "hvac:seq-check-nums 零漏报"))
        rows.append(("错字与废止规范体检 (WZCT)", f"检出 {case['typo_hits_sample']} 项（冷疑水 / 风菅 / GB50019-2003）", "hvac:typo-check-str 实时命中"))
    elif cid == "CASE-06":
        rows.append(("测试图纸与来源", case["drawing"], case["source"]))
        rows.append(("风管最不利环路 (FGYL)", f"总长 {case['duct_loop']['length_m']} m | 总阻 {case['duct_loop']['total_pa']} Pa", f"推荐风机全压：{case['duct_loop']['fan_pa']:.0f} Pa（含 15% 余量）"))
        rows.append(("水系统最不利环路 (SGYL)", f"总长 {case['pipe_loop']['length_m']} m | 总压降 {case['pipe_loop']['total_kpa']} kPa", f"推荐水泵扬程：{case['pipe_loop']['pump_head_m']} mH2O"))
        rows.append(("穿墙留洞核算 (FGLD)", f"1000×500 保温 30mm -> 留洞 {case['opening_1000x500'][0]}×{case['opening_1000x500'][1]} mm", "含保温厚、防火阀余量及 50mm 模数取整"))
        rows.append(("散流器选型 (FKXH)", f"单口 800 m³/h -> 喉口 {case['diffuser_800m3h']['neck_mm']} mm", f"颈部风速 {case['diffuser_800m3h']['v_ms']} m/s | 射程 {case['diffuser_800m3h']['throw_m']} m | CSV：{case['csv']}"))

    trs = "".join(
        f"<tr><td style='width:28%;font-weight:700;'>{html.escape(k)}</td><td style='width:34%;'>{html.escape(v)}</td><td>{html.escape(n)}</td></tr>"
        for k, v, n in rows
    )
    return f"<table class='gb-table'><thead><tr><th>实测验证项</th><th>实测输出数值 / 结果</th><th>工程说明与依据</th></tr></thead><tbody>{trs}</tbody></table>"


CASE_TITLES = {
    "CASE-01": "实测案例 01：商业综合体暖通施工图（GrandMall M-100_GF.dxf）— 底图灰显、分图层线长统计与管综碰撞扫描",
    "CASE-02": "实测案例 02：新旧两版商业综合体图纸智能对比（M-100_GF vs M-101_L1）— AutoLISP DTDB 真实指纹对比引擎",
    "CASE-03": "实测案例 03：大型带外部参照建筑底图（floorplan.dxf, 967 实体）— 实体诊断、一键清理减负与顶点抽稀",
    "CASE-04": "实测案例 04：公制建筑户型图（apartment.dxf, 12m×8m）— 房间边界射线法识别与 GB 50736 负荷表导出",
    "CASE-05": "实测案例 05：中国国标施工图（CN_DWG_99DDCF.dxf）与设备机房图（equipment.dxf）— 句柄导出、重漏检查与规范纠错",
    "CASE-06": "实测案例 06：开源暖通风系统与水系统原理图（ConduitCAD）— 最不利环路计算书、水泵扬程与留洞选型",
}


def build_common_sections(
    groups: list[tuple[str, list[tuple[str, str, str]]]],
    results: dict,
    videos: list[dict],
    charts: list[tuple[str, list[dict]]],
    *,
    is_pdf: bool,
    img_base: str,
    vid_base: str,
) -> dict[str, str]:
    total_cmds = sum(len(items) for _, items in groups)
    total_charts = sum(len(items) for _, items in charts)

    # 1. Video Tutorials Section (interactive <video> in HTML; 2x3 storyboard thumbnail grid in PDF)
    if not is_pdf:
        vid_cards = []
        for v in videos:
            ep = v["episode"]
            meta = VIDEO_DESCRIPTIONS[ep]
            v_src = vid_base + urllib.parse.quote(v["file"])
            p_src = img_base + urllib.parse.quote(v["thumb"])
            cmd_tags = "".join(f"<span class='tag'>{html.escape(c)}</span>" for c in meta["cmds"])
            vid_cards.append(
                f"""
                <div class="vid-card">
                  <div class="vid-head">
                    <span class="badge">EP.{ep}</span>
                    <strong>{html.escape(meta['title'])}</strong>
                    <span class="meta">1280×720 MP4 · {v['size_kb']} KB</span>
                  </div>
                  <video controls preload="metadata" poster="{p_src}">
                    <source src="{v_src}" type="video/mp4">
                    您的浏览器不支持 HTML5 视频播放，请直接打开文件夹【视频教程/{html.escape(v['file'])}】。
                  </video>
                  <p class="vid-desc">{html.escape(meta['summary'])}</p>
                  <div class="tag-row">{cmd_tags}</div>
                </div>
                """
            )
        videos_html = f"<div class='vid-grid'>{''.join(vid_cards)}</div>"
    else:
        vid_cards = []
        for v in videos:
            ep = v["episode"]
            meta = VIDEO_DESCRIPTIONS[ep]
            p_src = img_base + urllib.parse.quote(v["thumb"])
            cmd_str = " / ".join(meta["cmds"])
            vid_cards.append(
                f"""
                <div class="pdf-vid-card">
                  <img src="{p_src}" alt="EP.{ep}">
                  <div class="pdf-vid-body">
                    <div class="pdf-vid-title"><strong>{html.escape(meta['title'])}</strong></div>
                    <div class="pdf-vid-file">视频文件：<code>视频教程/{html.escape(v['file'])}</code>（720P H.264 · {v['size_kb']} KB）</div>
                    <p>{html.escape(meta['summary'])}</p>
                    <div class="pdf-vid-cmds">涉及命令：{html.escape(cmd_str)}</div>
                  </div>
                </div>
                """
            )
        videos_html = f"<div class='pdf-vid-list'>{''.join(vid_cards)}</div>"

    # 2. Real CAD Testing Section (all 6 cases with before/after monochrome renders & measured tables)
    case_blocks = []
    for c in results["cases"]:
        cid = c["id"]
        img_src = img_base + urllib.parse.quote(c["image"])
        cmds_str = " · ".join(c["commands"])
        case_blocks.append(
            f"""
            <div class="case-block">
              <h3>{html.escape(CASE_TITLES[cid])}</h3>
              <div class="case-meta">实测命令：<code>{html.escape(cmds_str)}</code> &nbsp;|&nbsp; 原始开源图纸样本：<code>实测CAD图纸样本/{html.escape(c['drawing'])}</code></div>
              <figure class="eng-fig">
                <img src="{img_src}" alt="{html.escape(cid)}">
                <figcaption>图 {cid[-2:]}：{html.escape(CASE_TITLES[cid])}（实测 AutoLISP 引擎执行前后对比）</figcaption>
              </figure>
              {_render_case_metrics_html(c)}
            </div>
            """
        )
    cases_html = "\n".join(case_blocks)

    # 3. 10-Module Engineering Workflow Guide
    mod_blocks = []
    for title, goal, wf, reps in MODULE_WORKFLOWS:
        wf_html = re.sub(r"`([^`]+)`", r"<code>\1</code>", html.escape(wf))
        reps_html = re.sub(r"`([^`]+)`", r"<code>\1</code>", html.escape(reps))
        mod_blocks.append(
            f"""
            <div class="mod-card">
              <h3>模块 {html.escape(title)}</h3>
              <p><strong>核心定位：</strong>{html.escape(goal)}</p>
              <p><strong>推荐工程工作流：</strong>{wf_html}</p>
              <p class="mod-reps">{reps_html}</p>
            </div>
            """
        )
    modules_html = "\n".join(mod_blocks)

    # 4. Complete 222-Command Reference Table
    if not is_pdf:
        filter_btns = ['<button class="fbtn active" data-mod="" onclick="setMod(\'\', this)">全部模块 (' + str(total_cmds) + ')</button>']
        all_rows = []
        for idx, (nm, items) in enumerate(groups, 1):
            short_nm = f"{idx:02d} {nm.split(' ', 1)[-1] if ' ' in nm else nm}"
            filter_btns.append(f'<button class="fbtn" data-mod="{html.escape(nm)}" onclick="setMod(\'{html.escape(nm)}\', this)">{html.escape(short_nm)} ({len(items)})</button>')
            for code, title, desc in items:
                all_rows.append(
                    f'<tr data-mod="{html.escape(nm)}"><td>{html.escape(nm)}</td><td class="cmd-col">{html.escape(code)}</td><td style="font-weight:700;width:150px;">{html.escape(title)}</td><td>{html.escape(desc)}</td></tr>'
                )
        cmds_html = f"""
        <div class="search-wrap">
          <input id="cmdSearch" type="text" placeholder="输入命令缩写、模块名或中文功能实时检索（如：DTDB / FJSB / FGPZ / FGYL / FGLD / EXGX / PLDY / HVAI）..." oninput="filterCmdTable()">
          <span id="cmdCount" class="cmd-count">显示 {total_cmds} / {total_cmds} 项命令</span>
        </div>
        <div class="filter-bar">{''.join(filter_btns)}</div>
        <table id="cmdTable" class="gb-table">
          <thead><tr><th style="width:190px;">所属模块</th><th style="width:95px;">CAD命令</th><th style="width:150px;">功能简称</th><th>详细功能说明</th></tr></thead>
          <tbody>{''.join(all_rows)}</tbody>
        </table>
        """
    else:
        pdf_cmd_tables = []
        for nm, items in groups:
            trs = "".join(
                f"<tr><td class='cmd-col'>{html.escape(code)}</td><td style='width:140px;font-weight:700;'>{html.escape(title)}</td><td>{html.escape(desc)}</td></tr>"
                for code, title, desc in items
            )
            pdf_cmd_tables.append(
                f"""
                <div class="cmd-group-pdf">
                  <h3>{html.escape(nm)}（共 {len(items)} 项命令）</h3>
                  <table class="gb-table compact">
                    <thead><tr><th style="width:88px;">CAD命令</th><th style="width:140px;">功能简称</th><th>详细功能说明</th></tr></thead>
                    <tbody>{trs}</tbody>
                  </table>
                </div>
                """
            )
        cmds_html = "\n".join(pdf_cmd_tables)

    # 5. 28 Authoritative Reference Charts Catalog
    chart_blocks = []
    for sec_name, items in charts:
        trs = "".join(
            f"<tr><td style='font-weight:600;'>{html.escape(it['name'])}</td><td style='width:65px;text-align:center;'>{it['ext']}</td><td style='width:80px;text-align:center;'>{it['pages']}</td><td style='width:95px;text-align:right;'>{it['size_kb']} KB</td></tr>"
            for it in items
        )
        chart_blocks.append(
            f"""
            <div class="chart-sec">
              <h3>分册：{html.escape(sec_name)}（共 {len(items)} 份官方原版图纸/手册）</h3>
              <table class="gb-table compact">
                <thead><tr><th>文件名称（位于【专业参考图纸与权威图集/{html.escape(sec_name)}/】）</th><th style="text-align:center;">格式</th><th style="text-align:center;">页数/类型</th><th style="text-align:right;">大小</th></tr></thead>
                <tbody>{trs}</tbody>
              </table>
            </div>
            """
        )
    charts_html = "\n".join(chart_blocks)

    return {
        "total_cmds": str(total_cmds),
        "total_charts": str(total_charts),
        "videos_html": videos_html,
        "cases_html": cases_html,
        "modules_html": modules_html,
        "cmds_html": cmds_html,
        "charts_html": charts_html,
        "studio_img": img_base + "studio_v5_monochrome.png",
    }


def render_offline_html(groups, results, videos, charts, *, asset_prefix: str = "") -> str:
    img_base = f"{asset_prefix}docs/images/"
    vid_base = f"{asset_prefix}视频教程/"
    sec = build_common_sections(groups, results, videos, charts, is_pdf=False, img_base=img_base, vid_base=vid_base)
    return f"""<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>GeekLab 暖通社 — CAD 智能设计辅助插件 v5.0.0 专业使用说明书</title>
<style>
  :root {{
    --paper: #ffffff;
    --bg: #f4f4f4;
    --ink: #111111;
    --sub: #444444;
    --muted: #666666;
    --line: #cccccc;
    --tint: #f6f6f6;
  }}
  * {{ box-sizing: border-box; }}
  html {{ scroll-behavior: smooth; }}
  body {{
    margin: 0;
    background: var(--bg);
    color: var(--ink);
    font-family: "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", system-ui, sans-serif;
    font-size: 14px;
    line-height: 1.7;
  }}
  /* Pure Monochrome Two-Column Engineering Reference Layout */
  .shell {{ display: grid; grid-template-columns: 250px minmax(0, 1fr); min-height: 100vh; }}
  aside {{
    background: var(--paper);
    border-right: 2px solid var(--ink);
    padding: 22px 18px;
    position: sticky;
    top: 0;
    height: 100vh;
    overflow-y: auto;
  }}
  .brand-box {{ border-bottom: 2px solid var(--ink); padding-bottom: 14px; margin-bottom: 16px; }}
  .brand-tag {{ display: inline-block; background: var(--ink); color: #fff; font-size: 11px; font-weight: 700; padding: 2px 7px; letter-spacing: 0.5px; }}
  .brand-box h1 {{ margin: 8px 0 4px; font-size: 17px; line-height: 1.3; }}
  .brand-box p {{ margin: 0; font-size: 12px; color: var(--muted); }}
  .toc a {{
    display: block;
    color: var(--sub);
    text-decoration: none;
    padding: 7px 9px;
    border-left: 3px solid transparent;
    font-size: 13px;
    font-weight: 600;
    margin-bottom: 2px;
  }}
  .toc a:hover {{ color: var(--ink); background: var(--tint); border-left-color: var(--ink); }}
  .side-meta {{ margin-top: 20px; padding-top: 14px; border-top: 1px solid var(--line); font-size: 11.5px; color: var(--muted); }}

  main {{ padding: 28px 36px 70px; max-width: 1180px; width: 100%; }}
  section.sheet {{
    background: var(--paper);
    border: 1px solid var(--line);
    padding: 26px 30px;
    margin-bottom: 22px;
  }}
  .hero {{ border-top: 4px solid var(--ink); }}
  .hero-kicker {{ font-size: 12px; font-weight: 700; letter-spacing: 1px; color: var(--muted); text-transform: uppercase; }}
  .hero h1 {{ margin: 6px 0 10px; font-size: 26px; letter-spacing: 0.2px; }}
  .hero .lead {{ color: var(--sub); margin: 0 0 18px; font-size: 14.5px; }}
  .kpi-grid {{ display: grid; grid-template-columns: repeat(4, 1fr); gap: 12px; margin-top: 14px; }}
  .kpi {{ border: 1px solid var(--ink); padding: 12px 14px; background: var(--tint); }}
  .kpi .num {{ font-size: 20px; font-weight: 800; font-family: "Consolas", monospace; }}
  .kpi .lbl {{ font-size: 12px; color: var(--sub); margin-top: 2px; }}

  h2 {{
    margin: 0 0 14px;
    padding-bottom: 8px;
    border-bottom: 2px solid var(--ink);
    font-size: 19px;
    display: flex;
    justify-content: space-between;
    align-items: baseline;
  }}
  h2 span.sec-no {{ font-family: "Consolas", monospace; font-size: 12px; color: var(--muted); font-weight: 600; }}
  h3 {{ margin: 18px 0 8px; font-size: 15.5px; color: var(--ink); border-left: 4px solid var(--ink); padding-left: 10px; }}
  p {{ margin: 6px 0 10px; }}
  code {{
    font-family: "Consolas", "SFMono-Regular", monospace;
    background: #f0f0f0;
    border: 1px solid #d4d4d4;
    padding: 1px 5px;
    font-size: 12.5px;
    color: #000000;
  }}
  pre {{
    background: #f7f7f7;
    border: 1px solid var(--ink);
    border-left: 4px solid var(--ink);
    padding: 12px 15px;
    overflow-x: auto;
    font-family: "Consolas", monospace;
    font-size: 12.5px;
    line-height: 1.55;
  }}
  .callout {{
    background: var(--tint);
    border: 1px solid var(--ink);
    border-left: 4px solid var(--ink);
    padding: 12px 16px;
    margin: 12px 0;
  }}

  /* GB Standard Three-Line Engineering Table */
  table.gb-table {{
    width: 100%;
    border-collapse: collapse;
    margin: 10px 0 16px;
    font-size: 13px;
    border-top: 2px solid var(--ink);
    border-bottom: 2px solid var(--ink);
  }}
  table.gb-table th, table.gb-table td {{
    border: 1px solid #d4d4d4;
    padding: 7px 10px;
    text-align: left;
    vertical-align: top;
  }}
  table.gb-table thead th {{
    background: #efefef;
    font-weight: 700;
    border-bottom: 1.5px solid var(--ink);
  }}
  table.gb-table tbody tr:nth-child(even) td {{ background: #fafafa; }}
  td.cmd-col {{ font-family: "Consolas", monospace; font-weight: 700; color: #000000; white-space: nowrap; }}

  /* Video Tutorials Grid */
  .vid-grid {{ display: grid; grid-template-columns: repeat(2, 1fr); gap: 16px; margin-top: 12px; }}
  .vid-card {{ border: 1px solid var(--ink); background: #ffffff; padding: 12px; display: flex; flex-direction: column; gap: 8px; }}
  .vid-head {{ display: flex; align-items: center; gap: 8px; flex-wrap: wrap; border-bottom: 1px solid #dcdcdc; padding-bottom: 7px; }}
  .vid-head .badge {{ background: var(--ink); color: #fff; font-family: "Consolas", monospace; font-size: 11px; padding: 2px 6px; font-weight: 700; }}
  .vid-head .meta {{ margin-left: auto; font-size: 11px; color: var(--muted); font-family: "Consolas", monospace; }}
  .vid-card video {{ width: 100%; background: #000; border: 1px solid #222; aspect-ratio: 16/9; }}
  .vid-desc {{ font-size: 12.5px; color: var(--sub); margin: 0; }}
  .tag-row {{ display: flex; flex-wrap: wrap; gap: 5px; }}
  .tag {{ font-family: "Consolas", monospace; font-size: 11px; border: 1px solid var(--ink); padding: 1px 6px; background: var(--tint); font-weight: 700; }}

  /* Real CAD Test Figures */
  .case-block {{ border-top: 1px solid var(--line); padding-top: 14px; margin-top: 18px; }}
  .case-block:first-child {{ border-top: none; padding-top: 0; margin-top: 6px; }}
  .case-meta {{ font-size: 12.5px; color: var(--sub); margin-bottom: 10px; }}
  figure.eng-fig {{ margin: 10px 0 12px; border: 1px solid var(--ink); padding: 8px; background: #fff; }}
  figure.eng-fig img {{ width: 100%; display: block; }}
  figure.eng-fig figcaption {{ text-align: center; font-size: 12px; color: var(--sub); margin-top: 6px; font-weight: 600; }}

  /* Module Cards */
  .mod-card {{ border: 1px solid var(--line); border-left: 4px solid var(--ink); padding: 11px 15px; margin-bottom: 11px; background: #fff; }}
  .mod-card h3 {{ margin: 0 0 6px; border: none; padding: 0; font-size: 15px; }}
  .mod-reps {{ font-size: 12.5px; color: var(--sub); margin: 4px 0 0; }}

  /* Command Live Search */
  .search-wrap {{ display: flex; gap: 10px; align-items: center; margin-bottom: 10px; }}
  #cmdSearch {{ flex: 1; padding: 9px 12px; border: 2px solid var(--ink); font-size: 13.5px; background: #fff; color: var(--ink); }}
  #cmdSearch:focus {{ outline: none; background: #fafafa; }}
  .cmd-count {{ font-family: "Consolas", monospace; font-size: 12.5px; font-weight: 700; white-space: nowrap; }}
  .filter-bar {{ display: flex; flex-wrap: wrap; gap: 6px; margin-bottom: 12px; }}
  .fbtn {{ background: #fff; color: var(--ink); border: 1px solid #777; padding: 4px 9px; font-size: 12px; font-weight: 600; cursor: pointer; }}
  .fbtn:hover {{ background: #efefef; }}
  .fbtn.active {{ background: var(--ink); color: #fff; border-color: var(--ink); }}

  @media (max-width: 980px) {{
    .shell {{ grid-template-columns: 1fr; }}
    aside {{ position: static; height: auto; border-right: none; border-bottom: 2px solid var(--ink); }}
    .kpi-grid, .vid-grid {{ grid-template-columns: 1fr; }}
    main {{ padding: 16px; }}
  }}
</style>
</head>
<body>
<div class="shell">
  <aside>
    <div class="brand-box">
      <span class="brand-tag">GEEKLAB v5.0.0</span>
      <h1>GeekLab 暖通社<br>CAD 智能设计辅助插件</h1>
      <p>专业离线使用说明书与实测报告</p>
    </div>
    <nav class="toc">
      <a href="#sec-overview">01 产品定位与 v5.0 架构升级</a>
      <a href="#sec-install">02 安装部署与防卡死侧边拖窗</a>
      <a href="#sec-videos">03 离线高清视频教程（6 集）</a>
      <a href="#sec-tests">04 真实 CAD 图纸实测报告（6 案）</a>
      <a href="#sec-modules">05 十大核心模块工程实战</a>
      <a href="#sec-commands">06 全部 {sec['total_cmds']} 项命令实时检索</a>
      <a href="#sec-charts">07 国际权威参考图集目录（{sec['total_charts']} 份）</a>
      <a href="#sec-studio">08 黑白工程焓湿图计算工作站</a>
      <a href="#sec-faq">09 常见故障排查与开源共建</a>
    </nav>
    <div class="side-meta">
      <div>版本：<strong>v5.0.0（黑白极简工程版）</strong></div>
      <div>核心：24 AutoLISP 模块 / {sec['total_cmds']} 命令</div>
      <div>格式：支持 PDF 完整打印版与离线网页版</div>
      <div>适配：AutoCAD 2004–2027+ / 中望 / 浩辰</div>
    </div>
  </aside>

  <main>
    <section id="sec-overview" class="sheet hero">
      <div class="hero-kicker">GEEKLAB HVAC ENGINEERING SUITE · TECHNICAL MANUAL v5.0.0</div>
      <h1>GeekLab 暖通社 — CAD 智能设计辅助插件专业使用说明书</h1>
      <p class="lead">面向设计院、工程公司、深化设计与独立暖通设计师的轻量化、智能化、开源共创型 CAD 辅助工具箱。围绕接收建筑底图 → 方案设计 → 施工图绘制 → 变更对比 → 综合审图 → 批量 PDF 出图 → AI 自然语言交互的完整工作流打造。</p>
      <div class="kpi-grid">
        <div class="kpi"><div class="num">10 / {sec['total_cmds']}</div><div class="lbl">十大核心模块 / 独立 CAD 命令</div></div>
        <div class="kpi"><div class="num">6 案 / 8 图</div><div class="lbl">真实开源 CAD 图纸端到端实测</div></div>
        <div class="kpi"><div class="num">{sec['total_charts']} 份原件</div><div class="lbl">ASHRAE / Carrier / Danfoss 权威图集</div></div>
        <div class="kpi"><div class="num">6 集 720P</div><div class="lbl">配套离线黑白工程视频教程</div></div>
      </div>

      <h3>v5.0.0 五大核心重构亮点</h3>
      <table class="gb-table">
        <thead><tr><th style="width:200px;">升级维度</th><th>v5.0.0 工程落地内容</th></tr></thead>
        <tbody>
          <tr><td><strong>1. 彻底根治启动卡死</strong></td><td>全面重构 Windows 原生拖窗底层：新增 <code>runtime.LockOSThread()</code> 锁定 UI 消息线程、静态化全局 <code>EnumWindows</code> 回调消除 2000 槽位泄漏、点击命令改为独立异步 Goroutine 派发（0ms 响应绝不冻结）、增设 <code>WM_ENTERSIZEMOVE</code> 拖动保护与 <code>CMDACTIVE</code> 安全加载守卫。</td></tr>
          <tr><td><strong>2. 纯黑白设计院工程风格</strong></td><td>全线去除蓝色填充与科技风渐变，将常驻侧边拖窗、焓湿图工作站、离线 HTML 说明书、A4 出版级 PDF 说明书、CAD 实测图与 6 集视频教程统一升级为朴素、高对比度的纯黑白国标工程视觉体系。</td></tr>
          <tr><td><strong>3. 增补 40 项高频工程命令</strong></td><td>深度融合天正暖通、源泉设计、贱人工具箱等成熟工程插件精华，新增 22 项通用工程制图命令（<code>XJCC</code>、<code>XDDK</code>、<code>WZZJ</code>、<code>WZHZ</code>、<code>PLJD</code>、<code>JHTJ</code> 等）与 18 项暖通深化核算命令（<code>FGPZ</code>、<code>FGYL</code>、<code>SGYL</code>、<code>FGLD</code>、<code>PYFQ</code>、<code>FKXH</code>、<code>GCTZ</code> 等），总数达 <strong>{sec['total_cmds']} 项</strong>。</td></tr>
          <tr><td><strong>4. 国际权威原版参考图集</strong></td><td>彻底替换早期程序自绘简图，直接收录来自 ASHRAE、Carrier、UPM、Mollier、Danfoss、DuPont、NIST、McGill AirFlow 的 <strong>{sec['total_charts']} 份官方出版级 PDF/SVG 高清原件</strong>（含 0–3000m 多海拔黑白公制焓湿图、制冷剂压焓图与风管水力设计手册）。</td></tr>
          <tr><td><strong>5. 实测报告 + 视频 + PDF</strong></td><td>使用 8 份真实开源建筑与暖通 <code>.dxf</code> 图纸完成 6 大功能实测，完整收录实测前/后对比图、CSV 计算书与 6 集离线视频教程，同步交付网页版与 A4 专业完整 PDF 说明书。</td></tr>
        </tbody>
      </table>
    </section>

    <section id="sec-install" class="sheet">
      <h2>02 安装部署与黑白常驻侧边拖窗 <span class="sec-no">INSTALLATION &amp; DOCK PANEL</span></h2>
      <h3>2.1 全版本 CAD 适配与安装方式</h3>
      <table class="gb-table">
        <thead><tr><th style="width:220px;">目标 CAD 平台与版本</th><th style="width:190px;">推荐安装方式</th><th>操作步骤与说明</th></tr></thead>
        <tbody>
          <tr><td><strong>AutoCAD 2012 – 2027+<br>AutoCAD LT 2024+</strong></td><td>双击 <code>一键安装.bat</code></td><td>将发布包完整解压到本地目录后双击运行，自动部署至 <code>%APPDATA%\\Autodesk\\ApplicationPlugins\\HVACPro.bundle</code>，无需管理员权限，重启 CAD 自动加载全部 24 模块与侧边拖窗。</td></tr>
          <tr><td><strong>AutoCAD 2004 – 2011<br>中望 CAD / 浩辰 CAD / BricsCAD</strong></td><td>拖入 <code>拖入CAD安装.lsp</code></td><td>打开任意一张图纸后，将根目录的 <code>拖入CAD安装.lsp</code>（纯 ASCII 编码，零乱码）直接拖入 CAD 绘图区松手即可加载，并自动提示写入 <code>acaddoc.lsp</code> 实现开机自启。</td></tr>
          <tr><td><strong>AutoCAD 原生工具选项板</strong></td><td><code>CTRL+3</code> 导入 <code>.xtp</code></td><td>按 <code>CTRL+3</code> 打开工具选项板 → 右键标题栏选择“自定义选项板” → 右键“输入”根目录的 <code>GeekLab暖通社_工具选项板.xtp</code>（内置 71 个高频图标按钮）。</td></tr>
        </tbody>
      </table>

      <h3>2.2 黑白常驻侧边拖窗操作说明（防卡死 v5.0 版）</h3>
      <div class="callout">
        <strong>快速上手四步法：</strong>启动 CAD 后侧边自动停靠黑白极简拖窗 → 顶部按钮支持 <code>[左靠]</code> / <code>[右靠]</code> / <code>[黑白反色]</code> / <code>[折叠]</code> → 中间搜索框支持输入命令缩写、拼音或中文关键词即时过滤 → 点击任意按钮异步发送命令至 CAD（界面 0 阻塞），底部输入框可直接输入自然语言调用 AI 助手。
      </div>
      <pre>常用系统入口命令：
  HVPANEL   — 随时唤出/置前黑白常驻侧边拖窗面板
  HV / HVAC — 呼出原生 CAD DCL 十大模块总控台（不依赖外部进程）
  HVSET     — 设置全局出图比例（1:50/1:100/1:150）、打印字高及“启动自弹拖窗”开关
  HVLAY     — 按国标 GB/T 50114 一键创建 24 套暖通标准图层
  HVDIAG    — 一键体检 24 核心模块、数据库、图块库与运行环境
  HVAI      — 启动 CAD 内置 AI 自然语言设计助手
  HXSTUDIO  — 启动独立黑白工程焓湿图与热工计算桌面工作站</pre>
    </section>

    <section id="sec-videos" class="sheet">
      <h2>03 配套离线视频教程（全 6 集 · 720P 黑白工程演示） <span class="sec-no">VIDEO TUTORIALS</span></h2>
      <p>以下 6 集高清 MP4 视频教程已完整打包在插件包 <code>视频教程/</code> 目录中，<strong>无需联网即可在下方直接播放</strong>，亦可使用 Windows 媒体播放器或 VLC 独立全屏观看。</p>
      {sec['videos_html']}
    </section>

    <section id="sec-tests" class="sheet">
      <h2>04 真实开源暖通/建筑 CAD 图纸端到端实测报告（6 大案例） <span class="sec-no">REAL DXF VERIFICATION</span></h2>
      <p>为确保插件功能在真实工程图纸上可靠可用，我们从 GitHub 公开工程仓库精选 <strong>8 份真实建筑与暖通 CAD (<code>.dxf</code>) 图纸</strong>（含商业综合体暖通平面、带外部参照建筑底图、公制建筑户型、中国国标施工图、设备机房平面及风/水系统原理图），直接调用本插件真实 AutoLISP 算法模块完成 6 大端到端实测。全部测试原始 <code>.dxf</code> 图纸与实测导出 CSV 均随本发布包附赠于 <code>实测CAD图纸样本/</code> 目录，欢迎设计师在本地 CAD 中复测验证。</p>
      {sec['cases_html']}
    </section>

    <section id="sec-modules" class="sheet">
      <h2>05 十大核心功能模块工程实战详解 <span class="sec-no">10 CORE MODULES</span></h2>
      {sec['modules_html']}
    </section>

    <section id="sec-commands" class="sheet">
      <h2>06 全部 {sec['total_cmds']} 项 CAD 命令交互式实时检索手册 <span class="sec-no">COMMAND REFERENCE</span></h2>
      <p>支持按十大模块快速筛选，或在搜索框内直接输入命令缩写或中文关键词实时过滤（另含主面板别名 <code>HVAC</code>）。</p>
      {sec['cmds_html']}
    </section>

    <section id="sec-charts" class="sheet">
      <h2>07 国际官方原版权威参考图集目录（共 {sec['total_charts']} 份） <span class="sec-no">AUTHORITATIVE CHARTS</span></h2>
      <p>位于发布包根目录 <code>专业参考图纸与权威图集/</code>，全部收录自国际权威学术机构与领军厂商公开发布的正式矢量 PDF / SVG 原件，可直接用于设计院 A3/A1 打印张贴与多海拔精确查图。</p>
      {sec['charts_html']}
    </section>

    <section id="sec-studio" class="sheet">
      <h2>08 独立黑白工程焓湿图与计算工作站（HXSTUDIO） <span class="sec-no">ENGINEERING WORKSTATION</span></h2>
      <p>在 CAD 中输入 <code>HXSTUDIO</code> 或双击根目录 <code>启动暖通焓湿图与计算工作站.bat</code> 即可运行纯本地离线 Go 计算工作站。v5.0 全面重构为纯黑白设计院工作表风格，集成五大核心模块：</p>
      <ul>
        <li><strong>1. 双坐标系交互焓湿图</strong>：一键切换中国国标 135° 斜角 <code>i-d</code> 图与 ASHRAE 正交 <code>t-d</code> 图，基于 Hyland-Wexler 真实气体增强因子算法，支持 0–5000m 任意海拔、全部 12 种空气处理过程、鼠标悬停 15 项湿空气物性实时读数，一键导出 AutoCAD 矢量 <code>.dxf</code> / 高清 PNG / Excel CSV。</li>
        <li><strong>2. 6 模式状态全能求解器</strong>：支持 <code>t+RH</code>、<code>t+tw</code>、<code>t+td</code>、<code>t+d</code>、<code>t+h</code>、<code>h+d</code> 任意组合反求 15 项热力物性并直接落点图面。</li>
        <li><strong>3. 全国 358 城室外气象设计参数库（GB 50736-2012）</strong>：一键检索城市并自动同步海拔、大气压与冬/夏室外计算干湿球工况。</li>
        <li><strong>4. 10 种主流制冷剂 lgP-h 压焓图</strong>：支持 R410A、R32、R134a、R407C、R22、R1234yf、R1234ze、R290、R717（氨）、R744（CO2）单级压缩循环 COP、排气温度与质量流量计算。</li>
        <li><strong>5. 水力平衡与建筑热工套件</strong>：集成风管比摩阻与 GB 50243 钢板厚度、GB 50176 围护结构 K 值防结露验算、GB 50736 多支路水力不平衡率与平衡阀 Kv 选型。</li>
      </ul>
      <figure class="eng-fig">
        <img src="{sec['studio_img']}" alt="GeekLab v5.0 黑白工程焓湿图工作站实景">
        <figcaption>图 07：GeekLab 暖通社 v5.0 纯黑白工程风焓湿图与热工计算工作站实景截图</figcaption>
      </figure>
    </section>

    <section id="sec-faq" class="sheet">
      <h2>09 常见故障排查（FAQ）与开源社区共建 <span class="sec-no">FAQ &amp; COMMUNITY</span></h2>
      <table class="gb-table">
        <thead><tr><th style="width:260px;">常见问题现象</th><th>原因定位与解决方案</th></tr></thead>
        <tbody>
          <tr><td><strong>1. 旧版打开 CAD 时拖窗偶发“未响应”</strong></td><td>请升级至本 <strong>v5.0.0</strong> 版本：已彻底修复 Win32 线程锁、回调泄漏与同步阻塞派发问题。如仍需排查系统环境，请查看日志文件 <code>%APPDATA%\\GeekLabHVAC\\panel.log</code>。</td></tr>
          <tr><td><strong>2. 旧版 AutoCAD 2004–2011 中文菜单乱码</strong></td><td>本插件内置 UTF-8 / GBK 双编码自动切换机制；若手动加载，请务必从根目录 <code>拖入CAD安装.lsp</code> 拖入，勿直接 <code>APPLOAD</code> <code>core/utf8/</code> 下文件。</td></tr>
          <tr><td><strong>3. 命令点击后 CAD 命令行无反应</strong></td><td>请确认 CAD 当前不处于正在输入文字/打开模态对话框状态（可按两次 <code>ESC</code> 后重试）；或在拖窗顶部切换 <code>[直通]</code> / <code>[键入]</code> 发送通道。</td></tr>
          <tr><td><strong>4. 导出 CSV 在 Excel 中显示乱码</strong></td><td>本插件导出 CSV 已自动写入 UTF-8 BOM 或本地 GBK 编码；若使用老旧 Excel 2007，请通过“数据 → 自文本”选择 UTF-8 导入。</td></tr>
          <tr><td><strong>5. 如何参与 GeekLab 暖通社开源共建？</strong></td><td>欢迎访问 GitHub 仓库 <code>scalibnoca1977-pixel/HVACPro-CAD</code> 提交需求 Issue、反馈实测 Bug 或上传您有权共享的标准暖通图块至 <code>user_blocks/community/</code>。</td></tr>
        </tbody>
      </table>
    </section>
  </main>
</div>

<script>
let ACTIVE_MOD = "";
function setMod(mod, btn) {{
  ACTIVE_MOD = mod;
  document.querySelectorAll(".fbtn").forEach(b => b.classList.remove("active"));
  if (btn) btn.classList.add("active");
  filterCmdTable();
}}
function filterCmdTable() {{
  const q = (document.getElementById("cmdSearch").value || "").trim().toLowerCase();
  let shown = 0, total = 0;
  document.querySelectorAll("#cmdTable tbody tr").forEach(tr => {{
    total++;
    const modOk = !ACTIVE_MOD || tr.getAttribute("data-mod") === ACTIVE_MOD;
    const kwOk = !q || tr.innerText.toLowerCase().includes(q);
    const vis = modOk && kwOk;
    tr.style.display = vis ? "" : "none";
    if (vis) shown++;
  }});
  document.getElementById("cmdCount").textContent = "显示 " + shown + " / " + total + " 项命令";
}}
</script>
</body>
</html>
"""


def render_pdf_html(groups, results, videos, charts, img_abs_dir: pathlib.Path) -> str:
    img_base = img_abs_dir.resolve().as_uri().rstrip("/") + "/"
    sec = build_common_sections(groups, results, videos, charts, is_pdf=True, img_base=img_base, vid_base="")
    return f"""<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8">
<title>GeekLab 暖通社 CAD 智能设计辅助插件 v5.0.0 专业完整版使用说明书</title>
<style>
  @page {{
    size: A4 portrait;
    margin: 18mm 16mm 18mm 16mm;
  }}
  * {{ box-sizing: border-box; }}
  body {{
    margin: 0;
    background: #ffffff;
    color: #111111;
    font-family: "Noto Sans CJK SC", "Microsoft YaHei", sans-serif;
    font-size: 9.8pt;
    line-height: 1.56;
  }}
  /* Formal Monochrome Engineering Specification Cover Page (Fits cleanly inside 1 A4 page) */
  .cover {{
    height: 254mm;
    display: flex;
    flex-direction: column;
    justify-content: space-between;
    border: 2px solid #111111;
    padding: 13mm 14mm 11mm;
    page-break-after: always;
    overflow: hidden;
  }}
  .cover-top {{ border-bottom: 2px solid #111111; padding-bottom: 5mm; display: flex; justify-content: space-between; font-size: 9.2pt; color: #333333; }}
  .cover-mid {{ margin: 4mm 0; }}
  .cover-badge {{ display: inline-block; background: #111111; color: #ffffff; padding: 3px 10px; font-size: 9.2pt; font-weight: 700; letter-spacing: 0.8px; }}
  .cover h1 {{ font-size: 24pt; line-height: 1.24; margin: 6mm 0 3mm; letter-spacing: 0.4px; }}
  .cover h2.sub {{ font-size: 12pt; font-weight: 500; color: #333333; border: none; margin: 0 0 6mm; padding: 0; }}
  .cover-rule {{ height: 3px; background: #111111; width: 42mm; margin: 4mm 0 6mm; }}
  .cover-kpi {{ display: grid; grid-template-columns: repeat(2, 1fr); gap: 3.5mm; margin-top: 6mm; }}
  .cover-kpi div {{ border: 1px solid #111111; padding: 3.5mm 4.5mm; background: #f8f8f8; }}
  .cover-kpi strong {{ display: block; font-size: 12pt; font-family: "DejaVu Sans Mono", monospace; }}
  .cover-kpi span {{ font-size: 8.5pt; color: #444444; }}
  .cover-foot {{ border-top: 1.5px solid #111111; padding-top: 4mm; font-size: 8.6pt; color: #333333; }}
  .cover-foot table {{ width: 100%; border-collapse: collapse; }}
  .cover-foot td {{ padding: 1.8mm 2mm; border-bottom: 0.7pt solid #dcdcdc; }}

  /* Table of Contents */
  .toc-page {{ page-break-after: always; }}
  .toc-list {{ list-style: none; padding: 0; margin: 8mm 0; }}
  .toc-list li {{ display: flex; justify-content: space-between; padding: 3mm 0; border-bottom: 1px dotted #999999; font-size: 10.5pt; }}
  .toc-list li strong {{ font-weight: 700; }}

  /* Chapter Typography */
  .chapter {{ page-break-before: always; }}
  h2 {{
    font-size: 14.5pt;
    margin: 0 0 4.5mm;
    padding-bottom: 2.2mm;
    border-bottom: 2px solid #111111;
    display: flex;
    justify-content: space-between;
    align-items: baseline;
  }}
  h2 .sec-no {{ font-size: 8.5pt; font-family: "DejaVu Sans Mono", monospace; color: #555555; }}
  h3 {{ font-size: 10.8pt; margin: 4.5mm 0 2mm; border-left: 3.5px solid #111111; padding-left: 3mm; page-break-after: avoid; }}
  p {{ margin: 1.8mm 0 2.8mm; text-align: justify; }}
  code {{
    font-family: "DejaVu Sans Mono", monospace;
    background: #f2f2f2;
    border: 0.6pt solid #cccccc;
    padding: 0.5pt 3pt;
    font-size: 8.4pt;
  }}
  pre {{
    background: #f7f7f7;
    border: 0.8pt solid #111111;
    border-left: 3pt solid #111111;
    padding: 3.5mm 4.5mm;
    font-family: "DejaVu Sans Mono", monospace;
    font-size: 8.4pt;
    line-height: 1.48;
    white-space: pre-wrap;
    break-inside: avoid;
  }}

  /* GB Three-Line Tables */
  table.gb-table {{
    width: 100%;
    border-collapse: collapse;
    margin: 2.2mm 0 4.5mm;
    font-size: 8.5pt;
    border-top: 1.6pt solid #111111;
    border-bottom: 1.6pt solid #111111;
  }}
  table.gb-table.compact {{ font-size: 8.1pt; }}
  table.gb-table th, table.gb-table td {{
    border: 0.5pt solid #cccccc;
    padding: 1.8mm 2.4mm;
    text-align: left;
    vertical-align: top;
  }}
  table.gb-table thead th {{
    background: #efefef;
    font-weight: 700;
    border-bottom: 1pt solid #111111;
  }}
  table.gb-table tr {{ break-inside: avoid; }}
  td.cmd-col {{ font-family: "DejaVu Sans Mono", monospace; font-weight: 700; white-space: nowrap; }}

  /* Real CAD Figures */
  .case-block {{ margin-bottom: 6mm; padding-bottom: 3mm; border-bottom: 0.8pt solid #dddddd; }}
  .case-meta {{ font-size: 8.3pt; color: #444444; margin-bottom: 2mm; page-break-after: avoid; }}
  figure.eng-fig {{ margin: 2mm 0 3mm; border: 0.8pt solid #111111; padding: 2.2mm; background: #ffffff; break-inside: avoid; }}
  figure.eng-fig img {{ width: 100%; display: block; }}
  figure.eng-fig figcaption {{ text-align: center; font-size: 8.2pt; color: #333333; margin-top: 1.8mm; font-weight: 600; }}

  /* Video Storyboard Cards */
  .pdf-vid-list {{ display: flex; flex-direction: column; gap: 3.5mm; }}
  .pdf-vid-card {{
    display: grid;
    grid-template-columns: 64mm 1fr;
    gap: 4mm;
    border: 0.8pt solid #111111;
    padding: 2.8mm;
    break-inside: avoid;
    background: #ffffff;
  }}
  .pdf-vid-card img {{ width: 100%; border: 0.6pt solid #333333; display: block; }}
  .pdf-vid-title {{ font-size: 9.8pt; margin-bottom: 1.2mm; }}
  .pdf-vid-file {{ font-size: 7.9pt; color: #444444; margin-bottom: 1.2mm; }}
  .pdf-vid-body p {{ font-size: 8.4pt; margin: 1mm 0; }}
  .pdf-vid-cmds {{ font-size: 7.9pt; font-family: "DejaVu Sans Mono", monospace; font-weight: 700; margin-top: 1.2mm; }}

  .mod-card {{ border: 0.7pt solid #cccccc; border-left: 3pt solid #111111; padding: 2.5mm 3.5mm; margin-bottom: 3mm; break-inside: avoid; }}
  .mod-card h3 {{ margin: 0 0 1.5mm; border: none; padding: 0; font-size: 10pt; }}
  .mod-card p {{ margin: 1mm 0; font-size: 8.6pt; }}
  .cmd-group-pdf {{ margin-bottom: 5mm; }}
  .chart-sec {{ margin-bottom: 5mm; }}
</style>
</head>
<body>

<div class="cover">
  <div class="cover-top">
    <span>文档编号：GL-HVAC-CAD-V5.0-MANUAL</span>
    <span>GEEKLAB 暖通社 · 开源工程技术文档</span>
  </div>
  <div class="cover-mid">
    <span class="cover-badge">专业完整版技术说明书 · 黑白出版规范</span>
    <h1>GeekLab 暖通社<br>CAD 智能设计辅助插件</h1>
    <h2 class="sub">使用说明书、真实 CAD 图纸实测报告、权威图集索引与视频教程导览（v5.0.0）</h2>
    <div class="cover-rule"></div>
    <p>本手册全面系统地介绍 GeekLab 暖通社 CAD 智能设计辅助插件 v5.0.0 的安装部署、防卡死黑白常驻侧边拖窗、十大核心功能模块、全部 {sec['total_cmds']} 项 CAD 命令详解、8 份真实开源 CAD 图纸 6 大端到端实测验证、{sec['total_charts']} 份国际权威参考图集目录、独立黑白工程焓湿图工作站及 6 集配套离线视频教程。</p>
    <div class="cover-kpi">
      <div><strong>10 大模块 / {sec['total_cmds']} 项命令</strong><span>24 个纯 AutoLISP 核心模块 · 零 ActiveX 依赖</span></div>
      <div><strong>6 大实测案例 / 8 份真图</strong><span>真实开源建筑与暖通 DXF 前后对比与实测表</span></div>
      <div><strong>{sec['total_charts']} 份官方原版权威图集</strong><span>ASHRAE / Carrier / Mollier / Danfoss / McGill</span></div>
      <div><strong>6 集 720P 离线视频教程</strong><span>配套全流程操作演示 MP4（内置网页版可直播）</span></div>
    </div>
  </div>
  <div class="cover-foot">
    <table>
      <tr><td style="width:24%;font-weight:700;">适配 CAD 平台</td><td>AutoCAD 2004–2027+、AutoCAD LT 2024+、中望 CAD（ZWCAD）、浩辰 CAD（GstarCAD）、BricsCAD</td></tr>
      <tr><td style="font-weight:700;">参考国标规范</td><td>GB 50736-2012、GB 50176-2016、GB 50243-2016、GB 51251-2017、GB/T 50114-2010、ASHRAE Fundamentals</td></tr>
      <tr><td style="font-weight:700;">版本与视觉规范</td><td>v5.0.0 · 纯黑白极简设计院工程风格（零蓝色填充 / 零科技渐变 / 国标三线表）</td></tr>
      <tr><td style="font-weight:700;">开源社区仓库</td><td>https://github.com/scalibnoca1977-pixel/HVACPro-CAD</td></tr>
    </table>
  </div>
</div>

<div class="toc-page">
  <h2>目 录 <span class="sec-no">TABLE OF CONTENTS</span></h2>
  <ul class="toc-list">
    <li><strong>第 1 章　产品定位、整体架构与 v5.0.0 启动防卡死核心重构</strong><span>CH.01</span></li>
    <li><strong>第 2 章　全版本 CAD 安装部署、黑白常驻侧边拖窗与 AI 助手指南</strong><span>CH.02</span></li>
    <li><strong>第 3 章　配套 6 集离线高清视频教程分集索引与关键帧导览</strong><span>CH.03</span></li>
    <li><strong>第 4 章　真实开源暖通/建筑 CAD 图纸 6 大端到端实测报告（含前后对比图与实测数据表）</strong><span>CH.04</span></li>
    <li><strong>第 5 章　十大核心功能模块工程实战工作流详解</strong><span>CH.05</span></li>
    <li><strong>第 6 章　全部 {sec['total_cmds']} 项 CAD 命令完整参考手册（按十大模块分类）</strong><span>CH.06</span></li>
    <li><strong>第 7 章　{sec['total_charts']} 份国际官方原版权威参考图集完整目录（焓湿图 / 压焓图 / 水力手册）</strong><span>CH.07</span></li>
    <li><strong>第 8 章　独立黑白工程焓湿图与热工计算工作站（HXSTUDIO）及故障排查</strong><span>CH.08</span></li>
  </ul>
  <div class="mod-card" style="margin-top:8mm;">
    <h3>阅读与配套资源使用指引</h3>
    <p>1. 本 PDF 手册适合在电脑端查阅或直接 A4 黑白双面打印装订，作为设计院日常案头工具书。</p>
    <p>2. 若需直接播放 6 集配套高清视频或实时搜索 {sec['total_cmds']} 项命令，请双击根目录 <code>使用说明书_离线网页版.html</code>。</p>
    <p>3. 第 4 章全部实测所使用的原始 <code>.dxf</code> 图纸与实测导出 CSV 表格均位于根目录 <code>实测CAD图纸样本/</code>，可直接拖入 CAD 复现验证。</p>
    <p>4. 第 7 章收录的 {sec['total_charts']} 份国际权威原版参考图集位于根目录 <code>专业参考图纸与权威图集/</code>，支持 A3/A1 原比例高清出图。</p>
  </div>
</div>

<div class="chapter">
  <h2>第 1 章　产品定位、整体架构与 v5.0.0 核心重构 <span class="sec-no">CHAPTER 01</span></h2>
  <p>GeekLab 暖通社 CAD 智能设计辅助插件定位于打造一款面向暖通设计师的<strong>轻量化、智能化、开源共创型 CAD 辅助工具箱</strong>，服务对象涵盖甲级设计院、机电工程公司、深化设计团队、施工单位及独立暖通设计师。产品严格遵循五大设计原则：高频使用、操作简单、广泛兼容、自由组合、开源共创。</p>
  <h3>1.1 v5.0.0 启动防卡死与稳定性底层重构（6 项核心修复）</h3>
  <table class="gb-table">
    <thead><tr><th style="width:165px;">修复项</th><th>历史卡死根因</th><th>v5.0.0 底层工程解决方案</th></tr></thead>
    <tbody>
      <tr><td><strong>UI 线程锁定</strong></td><td>Go 调度器可能将 Win32 <code>GetMessageW</code> 迁移至非创建 HWND 的系统线程导致窗口假死</td><td>主入口立即调用 <code>runtime.LockOSThread()</code> 永久绑定 OS 线程，并增设异常捕获日志 <code>%APPDATA%\\GeekLabHVAC\\panel.log</code></td></tr>
      <tr><td><strong>消除系统回调泄漏</strong></td><td>定时器每 250ms 重复调用 <code>syscall.NewCallback</code>，运行久后耗尽 Go 全局 2000 回调槽位触发崩溃</td><td>重构为包级单一静态 <code>enumWinCB</code> 回调 + 进程级状态缓存，彻底实现零回调分配泄漏</td></tr>
      <tr><td><strong>异步非阻塞命令派发</strong></td><td>在 <code>wndProc</code> 内同步等待 <code>SendMessageTimeout(1500ms)</code> 或 <code>SendInput</code> 导致界面无响应</td><td>按钮点击改为独立 Goroutine 异步派发 + <code>atomic.Bool</code> 防重入 + <code>WM_APP+101</code> 回传结果，UI 线程 0ms 延迟</td></tr>
      <tr><td><strong>智能置顶与拖动保护</strong></td><td>每 250ms 无条件强刷 <code>SetWindowPos</code> 与拖动窗体冲突造成卡顿</td><td>新增 <code>WM_ENTERSIZEMOVE</code>/<code>WM_EXITSIZEMOVE</code> 守卫，仅当置顶状态变化时触发，轮询降频至 500ms</td></tr>
      <tr><td><strong>单实例互斥锁精确判定</strong></td><td>跨调用读取 <code>GetLastError()</code> 易被系统干扰导致重复拉起进程</td><td>直接读取 <code>CreateMutexW</code> 第三返回值 <code>ERROR_ALREADY_EXISTS</code> 精准复用既有实例</td></tr>
      <tr><td><strong>CAD 菜单安全加载</strong></td><td>启动 CAD 尚未进入空闲态即强行 <code>MENULOAD</code> 易阻塞命令行</td><td>在 <code>HVACPro.lsp</code> 增设 <code>CMDACTIVE &gt; 0</code> 守卫，确保图纸完全就绪后静默挂载</td></tr>
    </tbody>
  </table>
  <h3>1.2 纯黑白极简工程风与内容专业度全面升级</h3>
  <p>v5.0.0 严格按照设计院严谨朴素的审图阅读习惯，取消全部蓝色填充与科技风渐变，全套界面、文档、图表、计算工作站及视频教程统一采用白纸黑字、国标三线表、纯黑/炭灰线型体系；同时全面淘汰自绘简图，直接收录 <strong>{sec['total_charts']} 份国际权威机构原版 PDF/SVG 高清参考图集</strong>。</p>
</div>

<div class="chapter">
  <h2>第 2 章　全版本安装部署与侧边拖窗 / AI 助手 <span class="sec-no">CHAPTER 02</span></h2>
  <h3>2.1 全版本安装矩阵</h3>
  <table class="gb-table">
    <thead><tr><th style="width:175px;">适用 CAD 版本</th><th style="width:130px;">安装方式</th><th>详细操作流程</th></tr></thead>
    <tbody>
      <tr><td><strong>AutoCAD 2012–2027+<br>AutoCAD LT 2024+</strong></td><td>双击 <code>一键安装.bat</code></td><td>完整解压发布包至本地路径 → 双击 <code>一键安装.bat</code> → 自动部署 <code>HVACPro.bundle</code> 至 Autodesk 官方自动加载目录 → 重启 CAD 自动加载全部 24 模块与侧边拖窗。</td></tr>
      <tr><td><strong>AutoCAD 2004–2011<br>中望 / 浩辰 / BricsCAD</strong></td><td>拖入 <code>拖入CAD安装.lsp</code></td><td>打开任意图纸 → 将根目录 <code>拖入CAD安装.lsp</code> 拖进 CAD 绘图区松手即可完成加载，并按提示写入 <code>acaddoc.lsp</code> 实现每次打开自动加载。</td></tr>
      <tr><td><strong>工具选项板 (CTRL+3)</strong></td><td>导入 <code>.xtp</code> 文件</td><td>在 CAD 按 <code>CTRL+3</code> → 右键选项板标题 → 自定义选项板 → 输入根目录 <code>GeekLab暖通社_工具选项板.xtp</code>。</td></tr>
      <tr><td><strong>一键干净卸载</strong></td><td>双击 <code>一键卸载.bat</code></td><td>自动结束拖窗进程并移除自动加载目录，无系统注册表残留。</td></tr>
    </tbody>
  </table>
  <h3>2.2 黑白常驻侧边拖窗与 AI 自然语言助手操作</h3>
  <pre>常用总控与侧边栏指令：
  HVPANEL   — 唤出/置前黑白常驻侧边拖窗（支持左/右边缘贴靠、黑白反色切换、一键折叠）
  HV / HVAC — 呼出原生 CAD DCL 十大模块总控台（零外部进程依赖，任意旧版 CAD 可用）
  HVSET     — 设定出图比例（1:50/1:100/1:150）、打印字高与“启动 CAD 自动弹出侧边拖窗”开关
  HVLAY     — 一键建立 24 套符合 GB/T 50114 的国标暖通标准图层
  HVAI      — 启动自然语言 AI 助手（直接输入中文口语如“把设备从左到右重新编号”“检查风管水管碰撞”）
  HVDIAG    — 一键体检全部 24 个核心 AutoLISP 模块、数据库、图库与运行环境</pre>
</div>

<div class="chapter">
  <h2>第 3 章　配套 6 集离线视频教程分集索引 <span class="sec-no">CHAPTER 03</span></h2>
  <p>本插件随包提供 <strong>6 集 1280×720 高清黑白工程风 MP4 视频教程</strong>（位于根目录 <code>视频教程/</code>，总计 6.0 MB，标准 H.264 <code>yuv420p</code> 编码，兼容所有 Windows 播放器与浏览器），并在 <code>使用说明书_离线网页版.html</code> 中内置了直接播放器。以下为各集画面关键帧与课程索引：</p>
  {sec['videos_html']}
</div>

<div class="chapter">
  <h2>第 4 章　真实开源 CAD 图纸 6 大端到端实测报告 <span class="sec-no">CHAPTER 04</span></h2>
  <p>本章汇总了使用 <strong>8 份真实开源建筑与暖通 <code>.dxf</code> 图纸</strong>对本插件 AutoLISP 核心算法进行的 6 项端到端实测结果。全部测试图纸原件及插件实测导出的 3 份 CSV 成果表均保存在发布包 <code>实测CAD图纸样本/</code> 目录中，设计师可在本地 CAD 中直接复测核验。</p>
  {sec['cases_html']}
</div>

<div class="chapter">
  <h2>第 5 章　十大核心功能模块工程实战详解 <span class="sec-no">CHAPTER 05</span></h2>
  {sec['modules_html']}
</div>

<div class="chapter">
  <h2>第 6 章　全部 {sec['total_cmds']} 项 CAD 命令完整参考手册 <span class="sec-no">CHAPTER 06</span></h2>
  <p>以下按十大核心模块完整列出本插件全部 <strong>{sec['total_cmds']} 项独立 CAD 命令</strong>（另含主面板别名 <code>HVAC</code>，共 223 个入口）。全部命令均支持在 CAD 命令行直接键入，亦可在黑白侧边拖窗中搜索中文/拼音一键异步执行。</p>
  {sec['cmds_html']}
</div>

<div class="chapter">
  <h2>第 7 章　{sec['total_charts']} 份国际权威原版参考图集完整目录 <span class="sec-no">CHAPTER 07</span></h2>
  <p>全部原版矢量 PDF/SVG 图纸均存放在根目录 <code>专业参考图纸与权威图集/</code> 下三大专业分册，总容量约 26 MB，可用于设计院 A3/A1 蓝图打印、高原多海拔精确查图与专业校核。</p>
  {sec['charts_html']}
</div>

<div class="chapter">
  <h2>第 8 章　独立黑白工程焓湿图工作站与故障排查 <span class="sec-no">CHAPTER 08</span></h2>
  <p>在 CAD 中执行 <code>HXSTUDIO</code> 或双击根目录 <code>启动暖通焓湿图与计算工作站.bat</code> 即可运行本地离线计算工作站。基于 ASHRAE Hyland-Wexler 真实气体算法，内置国标 135° 斜角 <code>i-d</code> 图与 ASHRAE 正交 <code>t-d</code> 图双坐标系、0–5000m 任意海拔、12 种空气处理过程、全国 358 城气象参数库、10 种制冷剂 <code>lgP-h</code> 压焓图以及风管/水管水力平衡与建筑热工防结露套件，计算成果支持一键导出 AutoCAD 矢量 <code>.dxf</code>、高清 PNG 与 Excel CSV。</p>
  <figure class="eng-fig">
    <img src="{sec['studio_img']}" alt="GeekLab v5.0 焓湿图与工程计算工作站">
    <figcaption>图 07：GeekLab 暖通社 v5.0 纯黑白工程风焓湿图与热工计算桌面工作站实景界面</figcaption>
  </figure>
  <h3>8.1 常见问题快速排查表</h3>
  <table class="gb-table">
    <thead><tr><th style="width:190px;">问题现象</th><th>工程排查与处理建议</th></tr></thead>
    <tbody>
      <tr><td><strong>侧边拖窗未自动弹出</strong></td><td>检查 <code>HVSET</code> 中“启动 CAD 自动弹出侧边拖窗”是否开启；随时在命令行输入 <code>HVPANEL</code> 即可手动呼出。</td></tr>
      <tr><td><strong>旧版 CAD 出现中文乱码</strong></td><td>请确保通过根目录 <code>拖入CAD安装.lsp</code> 加载（自动识别 GBK/UTF-8 编码），切勿直接手动加载 <code>core/utf8/</code> 下源码。</td></tr>
      <tr><td><strong>查看拖窗运行诊断日志</strong></td><td>打开 <code>%APPDATA%\\GeekLabHVAC\\panel.log</code> 可查看启动时间、CAD 窗体绑定状态与异常堆栈。</td></tr>
      <tr><td><strong>批量编辑后需要反悔撤销</strong></td><td>全部批量清理、替换、重编号与 Excel 回写命令均包裹在 AutoCAD <code>UNDO</code> 编组内，按一次 <code>Ctrl+Z</code> 即可完整还原。</td></tr>
    </tbody>
  </table>
</div>

</body>
</html>
"""


def build_manuals(out_dir: pathlib.Path, *, bundle_manual: pathlib.Path | None = None) -> None:
    groups = parse_catalog_from_go()
    results = load_test_results()
    videos = load_video_manifest()
    charts = scan_authoritative_charts()

    out_dir.mkdir(parents=True, exist_ok=True)
    img_dir = out_dir / "docs/images"
    img_dir.mkdir(parents=True, exist_ok=True)

    # Copy all showcase & thumbnail PNGs into out_dir/docs/images
    showcase = REPO_ROOT / "assets/test_showcase"
    for png in sorted(showcase.glob("*.png")):
        (img_dir / png.name).write_bytes(png.read_bytes())

    # 1. Offline Monochrome HTML Manual at Release Root
    html_root = render_offline_html(groups, results, videos, charts, asset_prefix="")
    (out_dir / "使用说明书_离线网页版.html").write_text(html_root, encoding="utf-8")

    # 2. Bundle-internal HTML Manual (for CAD HVHELP command)
    if bundle_manual is not None:
        bundle_manual.parent.mkdir(parents=True, exist_ok=True)
        html_bundle = render_offline_html(groups, results, videos, charts, asset_prefix="../../../")
        bundle_manual.write_text(html_bundle, encoding="utf-8")

    # 3. Formal Publication-Grade A4 Monochrome PDF Manual via Headless Google Chrome
    pdf_path = out_dir / "使用说明书_专业完整版.pdf"
    pdf_html = render_pdf_html(groups, results, videos, charts, showcase)
    with tempfile.NamedTemporaryFile("w", suffix=".html", encoding="utf-8", delete=False) as tf:
        tf.write(pdf_html)
        tmp_html = pathlib.Path(tf.name)
    try:
        subprocess.run(
            [
                "google-chrome",
                "--headless",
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
    print(f"[MANUALS OK] HTML={out_dir / '使用说明书_离线网页版.html'} | PDF={pdf_path} ({pages} pages, {pdf_path.stat().st_size/1024/1024:.2f} MB)")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=pathlib.Path, required=True)
    parser.add_argument("--bundle-manual", type=pathlib.Path, default=None)
    args = parser.parse_args()
    build_manuals(args.out, bundle_manual=args.bundle_manual)


if __name__ == "__main__":
    main()
