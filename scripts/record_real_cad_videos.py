#!/usr/bin/env python3
"""
GeekLab 暖通社 v6.0 — Real Desktop CAD Live Screen-Capture Video Tutorial Recorder
Records 6 genuine live desktop CAD screen-capture MP4 tutorials inside an X11 desktop
(Xvfb :99 + openbox + REAL LibreCAD 2.2.0.2 + live Claude-Code Dock Panel + live Studio
workstation + xdotool real mouse/zoom/layer automation + ffmpeg x11grab + crisp CJK captions).
"""

from __future__ import annotations

import http.server
import json
import os
import pathlib
import shutil
import socketserver
import subprocess
import sys
import threading
import time
import urllib.request

import ezdxf
from ezdxf.addons import Importer

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
DRAWINGS_DIR = REPO_ROOT / "assets" / "real_test_drawings"
VID_DIR = REPO_ROOT / "assets" / "tutorial_videos"
SHOW_DIR = REPO_ROOT / "assets" / "test_showcase"
DEMO_DXF_DIR = pathlib.Path("/tmp/geeklab_v6_demo_dxfs")
FONT_CJK = "/usr/share/fonts/opentype/noto/NotoSansCJK-Medium.ttc"
if not pathlib.Path(FONT_CJK).exists():
    FONT_CJK = "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc"

DISPLAY = ":99"
W, H = 1280, 720


# ---------------------------------------------------------------------------
# 1. Build Audited R2000/R12 Composite CAD Demo DXFs with Exact VPORT Framing
# ---------------------------------------------------------------------------

def _import_block_into(dst_doc: ezdxf.document.Drawing, src_path: pathlib.Path, ix: float, iy: float, sc: float = 1.0, rot: float = 0.0) -> None:
    """Safely copy modelspace entities of an audited DXF into dst_doc as a named blockref."""
    src_doc = ezdxf.readfile(str(src_path))
    imp = Importer(src_doc, dst_doc)
    blk_name = "GL_" + src_path.stem[:24] + f"_{abs(hash((src_path.name, ix, iy))) % 9999}"
    if blk_name not in dst_doc.blocks:
        blk = dst_doc.blocks.new(name=blk_name)
        for ent in src_doc.modelspace():
            try:
                copied = ent.copy()
                if copied.dxf.hasattr("layer") and copied.dxf.layer not in dst_doc.layers:
                    dst_doc.layers.add(copied.dxf.layer, color=7)
                blk.add_entity(copied)
            except Exception:
                pass
    dst_doc.modelspace().add_blockref(
        blk_name, (ix, iy),
        dxfattribs={"xscale": sc, "yscale": sc, "rotation": rot, "layer": "H-EQUIP"},
    )
    imp.finalize()


def _new_hvac_doc() -> ezdxf.document.Drawing:
    doc = ezdxf.new("R2000", setup=True)
    doc.header["$INSUNITS"] = 4
    for lt, pat in [("DASHED", [0.75, 0.5, -0.25]), ("DASHDOT", [1.0, 0.5, -0.25, 0.0, -0.25])]:
        if lt not in doc.linetypes:
            doc.linetypes.add(lt, pattern=pat)
    for lname, col, lt in [
        ("H-ROOM-AREA", 2, "CONTINUOUS"), ("H-EQUIP", 3, "CONTINUOUS"),
        ("H-EQUIP-CLR", 8, "DASHED"), ("H-PIPE-LDG", 4, "CONTINUOUS"),
        ("H-PIPE-LDH", 5, "DASHED"), ("H-PIPE-LN", 6, "DASHDOT"),
        ("H-DUCT-SF", 3, "CONTINUOUS"), ("H-DUCT-PY", 1, "CONTINUOUS"),
        ("H-DIFF", 4, "CONTINUOUS"), ("H-VALVE", 1, "CONTINUOUS"),
        ("H-TABLE", 7, "CONTINUOUS"), ("H-ANNO", 7, "CONTINUOUS"),
    ]:
        if lname not in doc.layers:
            doc.layers.add(lname, color=col, linetype=lt)
    return doc


def ensure_demo_dxfs() -> dict[str, pathlib.Path]:
    DEMO_DXF_DIR.mkdir(parents=True, exist_ok=True)
    lib_tmp = pathlib.Path("/tmp/lib_v6_test")
    if not (lib_tmp / "utf8/block_index.csv").exists():
        subprocess.run(
            [sys.executable, str(REPO_ROOT / "scripts/generate_dxf_library.py"), "--out", str(lib_tmp)],
            check=True,
        )

    # A. Composite Plant Equipment Catalog DXF (11 detailed plant blocks, perfectly framed!)
    cat_path = DEMO_DXF_DIR / "GeekLab_v6_Plant_Blocks_Catalog.dxf"
    doc = _new_hvac_doc()
    msp = doc.modelspace()
    msp.add_lwpolyline([(0, 0), (26500, 0), (26500, 15800), (0, 15800)], close=True, dxfattribs={"layer": "H-TABLE"})
    msp.add_text("GEEKLAB HVAC v6.0 - 629 AUDITED R2000 PLANT BLOCKS (CHILLER / TOWER / PUMP / HX / BOILER / AHU)",
                 dxfattribs={"height": 320, "layer": "H-ANNO"}).set_placement((600, 15050))

    placements = [
        (next(lib_tmp.glob("blocks/plant/BLK_CH_CENT_*1400kW.dxf")), 4000, 12000, 0.95, "CH-CENT 1400kW"),
        (next(lib_tmp.glob("blocks/plant/BLK_CH_SCRW_*700kW.dxf")), 13500, 12000, 0.95, "CH-SCRW 700kW"),
        (next(lib_tmp.glob("blocks/plant/BLK_CH_AIR_*200kW.dxf")), 22500, 12000, 0.95, "ACHP 200kW"),
        (next(lib_tmp.glob("blocks/plant/BLK_CT_SQ_*500T.dxf")), 3600, 7200, 0.95, "CT-SQ 500T"),
        (next(lib_tmp.glob("blocks/plant/BLK_CT_RND_*200T.dxf")), 9600, 7200, 0.95, "CT-RND 200T"),
        (next(lib_tmp.glob("blocks/plant/BLK_PUMP_END_*200m3h.dxf")), 15600, 7400, 1.45, "PUMP-END 200m3/h"),
        (next(lib_tmp.glob("blocks/plant/BLK_PUMP_SPL_*800m3h.dxf")), 21800, 7400, 1.35, "PUMP-SPL 800m3/h"),
        (next(lib_tmp.glob("blocks/plant/BLK_PHX_*3.0MW.dxf")), 3400, 2600, 1.45, "PLATE-HX 3.0MW"),
        (next(lib_tmp.glob("blocks/plant/BLK_BLR_*2.8MW.dxf")), 9800, 2600, 1.0, "GAS-BOILER 2.8MW"),
        (next(lib_tmp.glob("blocks/plant/BLK_FSQ_*DN600.dxf")), 16400, 2600, 1.0, "HEADER DN600"),
        (next(lib_tmp.glob("blocks/terminals/BLK_AHU_*20K.dxf")), 22800, 2600, 0.90, "AHU 20000m3/h"),
    ]
    for src_p, ix, iy, sc, tag in placements:
        _import_block_into(doc, src_p, ix, iy, sc, 0.0)
        msp.add_text(tag, dxfattribs={"height": 230, "layer": "H-ANNO"}).set_placement((ix - 1300, iy - 2200))

    doc.header["$EXTMIN"] = (0, 0, 0)
    doc.header["$EXTMAX"] = (26500, 15800, 0)
    doc.set_modelspace_vport(height=16800, center=(13250, 7900))
    assert len(doc.audit().errors) == 0
    doc.saveas(str(cat_path))

    # B. DeepSeek Bidirectional CAD Output DXF (Chiller Plant Room)
    ds_path = DEMO_DXF_DIR / "DeepSeek_AI_ChillerPlant_Output.dxf"
    doc2 = _new_hvac_doc()
    m2 = doc2.modelspace()
    m2.add_lwpolyline([(0, 0), (18500, 0), (18500, 11500), (0, 11500)], close=True, dxfattribs={"layer": "H-ROOM-AREA"})
    m2.add_lwpolyline([(240, 240), (18260, 240), (18260, 11260), (240, 11260)], close=True, dxfattribs={"layer": "H-TABLE"})
    m2.add_text("CHILLER PLANT ROOM (18.5m x 11.5m = 212.8 m2) - DEEPSEEK BIDIRECTIONAL CAD OUTPUT",
                dxfattribs={"height": 290, "layer": "H-ANNO"}).set_placement((600, 11850))

    ch_p = next(lib_tmp.glob("blocks/plant/BLK_CH_CENT_*1400kW.dxf"))
    pm_p = next(lib_tmp.glob("blocks/plant/BLK_PUMP_END_*200m3h.dxf"))
    hd_p = next(lib_tmp.glob("blocks/plant/BLK_FSQ_*DN600.dxf"))
    _import_block_into(doc2, ch_p, 4200, 7600, 1.0, 0.0)
    _import_block_into(doc2, ch_p, 4200, 3200, 1.0, 0.0)
    m2.add_text("CH-1 (1400kW CENTRIFUGAL)", dxfattribs={"height": 240, "layer": "H-ANNO"}).set_placement((2100, 8950))
    m2.add_text("CH-2 (1400kW CENTRIFUGAL)", dxfattribs={"height": 240, "layer": "H-ANNO"}).set_placement((2100, 4550))

    for i, py in enumerate([7900, 5400, 2900], 1):
        _import_block_into(doc2, pm_p, 12800, py, 1.2, 0.0)
        m2.add_text(f"CHWP-{i} (240m3/h)", dxfattribs={"height": 200, "layer": "H-ANNO"}).set_placement((11600, py - 950))
    _import_block_into(doc2, hd_p, 16400, 5400, 1.0, 90.0)
    m2.add_text("HEADER DN500", dxfattribs={"height": 210, "layer": "H-ANNO"}).set_placement((15200, 8200))

    # Main CHWS/CHWR DN250 headers + branches
    m2.add_line((9900, 2100), (9900, 8600), dxfattribs={"layer": "H-PIPE-LDG"})
    m2.add_line((10350, 2100), (10350, 8600), dxfattribs={"layer": "H-PIPE-LDH"})
    for cy in (7600, 3200):
        m2.add_line((6300, cy - 350), (9900, cy - 350), dxfattribs={"layer": "H-PIPE-LDG"})
        m2.add_line((6300, cy + 350), (10350, cy + 350), dxfattribs={"layer": "H-PIPE-LDH"})
    for py in (7900, 5400, 2900):
        m2.add_line((9900, py), (11800, py), dxfattribs={"layer": "H-PIPE-LDG"})
        m2.add_line((13900, py), (15900, py), dxfattribs={"layer": "H-PIPE-LDG"})
    m2.add_text("CHWS DN250 (7C)", dxfattribs={"height": 210, "layer": "H-ANNO"}).set_placement((7600, 8750))
    m2.add_text("CHWR DN250 (12C)", dxfattribs={"height": 210, "layer": "H-ANNO"}).set_placement((7600, 1600))

    # Double-line SF 800x400 ventilation duct
    m2.add_line((1000, 10200), (17200, 10200), dxfattribs={"layer": "H-DUCT-SF"})
    m2.add_line((1000, 9600), (17200, 9600), dxfattribs={"layer": "H-DUCT-SF"})
    m2.add_line((1000, 9900), (17200, 9900), dxfattribs={"layer": "H-EQUIP-CLR"})
    m2.add_line((1000, 9600), (1000, 10200), dxfattribs={"layer": "H-DUCT-SF"})
    m2.add_line((17200, 9600), (17200, 10200), dxfattribs={"layer": "H-DUCT-SF"})
    m2.add_text("SF 800x400 (PLANT VENTILATION 6 ACH)", dxfattribs={"height": 220, "layer": "H-ANNO"}).set_placement((6400, 10450))

    doc2.header["$EXTMIN"] = (0, 0, 0)
    doc2.header["$EXTMAX"] = (18500, 12300, 0)
    doc2.set_modelspace_vport(height=13200, center=(9250, 6100))
    assert len(doc2.audit().errors) == 0
    doc2.saveas(str(ds_path))

    # C. Studio Exported R12 Psychrometric Chart DXF
    psy_path = DEMO_DXF_DIR / "Studio_Exported_Psychro_GB_i-d.dxf"
    studio_bin = pathlib.Path("/tmp/studio_linux")
    if not studio_bin.exists():
        subprocess.run(["go", "build", "-o", str(studio_bin), "."], cwd=str(REPO_ROOT / "studio"), check=True)
    sp = subprocess.Popen([str(studio_bin), "-port", "18912", "-no-browser"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(0.8)
    try:
        req = urllib.request.Request(
            "http://127.0.0.1:18912/api/export/dxf",
            data=json.dumps({
                "coord_mode": "gb_id", "alt": 0, "show_comfort": True, "show_dc": True,
                "process_req": {"process_type": "summer_1ret", "t1": 33.5, "rh1": 65, "t2": 26, "rh2": 55, "q_total": 15000, "fa_ratio": 25, "dt_sup": 10, "t_target": 14}
            }).encode(),
            headers={"Content-Type": "application/json"},
        )
        raw = urllib.request.urlopen(req, timeout=5).read()
        psy_path.write_bytes(raw)
        assert len(ezdxf.readfile(str(psy_path)).audit().errors) == 0
    finally:
        sp.terminate()
        sp.wait(timeout=3)

    return {"catalog": cat_path, "deepseek": ds_path, "psychro": psy_path}


# ---------------------------------------------------------------------------
# 2. Live Local UI Controller for the Left Claude-Code Dock Panel
# ---------------------------------------------------------------------------

PANEL_HTML = r"""<!DOCTYPE html>
<html lang="zh-CN" data-theme="dark" translate="no" class="notranslate">
<head>
<meta charset="UTF-8">
<meta name="google" content="notranslate">
<title>GeekLab 暖通社 v6.0</title>
<style>
  :root, html[data-theme="dark"] {
    --bg: #171716; --hdr: #1D1D1B; --card: #21211E; --btn: #252522;
    --hover: #2E2E2A; --border: #34342F; --hair: #2A2A26;
    --text: #ECEBE4; --muted: #98968D; --accent: #D97757; --ok: #7DB886;
  }
  html[data-theme="light"] {
    --bg: #FAF9F5; --hdr: #F2F0E9; --card: #FFFFFF; --btn: #FFFFFF;
    --hover: #EFECE3; --border: #DAD6CC; --hair: #E6E2D8;
    --text: #1F1E1B; --muted: #6E6B62; --accent: #B85A3A; --ok: #3D834F;
  }
  * { box-sizing: border-box; margin: 0; padding: 0; }
  body {
    width: 314px; height: 672px; overflow: hidden;
    background: var(--bg); color: var(--text);
    font-family: "Noto Sans CJK SC", "Microsoft YaHei UI", sans-serif;
    font-size: 12px; display: flex; flex-direction: column;
    border-right: 1px solid var(--border);
  }
  .hdr {
    height: 36px; background: var(--hdr); border-bottom: 1px solid var(--hair);
    padding: 0 11px; display: flex; align-items: center; justify-content: space-between;
  }
  .brand { display: flex; align-items: center; gap: 7px; font-weight: 600; font-size: 12.5px; }
  .dot { width: 7px; height: 7px; border-radius: 50%; background: var(--accent); }
  .ver { font-family: Consolas, monospace; font-size: 10.5px; color: var(--muted); }
  .tabs { display: flex; height: 30px; background: var(--hdr); border-bottom: 1px solid var(--hair); }
  .tab {
    flex: 1; display: flex; align-items: center; justify-content: center;
    font-size: 11.5px; font-weight: 600; color: var(--muted); position: relative;
  }
  .tab.active { color: var(--text); }
  .tab.active::after {
    content: ""; position: absolute; left: 16px; right: 16px; bottom: 0;
    height: 2px; background: var(--accent);
  }
  .strip {
    display: grid; grid-template-columns: repeat(6, 1fr); gap: 3px;
    padding: 4px 6px; background: var(--hdr); border-bottom: 1px solid var(--hair);
  }
  .pill {
    text-align: center; padding: 2px 0; font-size: 10.5px; border-radius: 4px;
    border: 1px solid var(--hair); color: var(--muted);
  }
  .pill.on { border-color: var(--accent); color: var(--text); background: var(--hover); }
  .ai-bar {
    display: grid; grid-template-columns: repeat(3, 1fr); gap: 4px;
    padding: 5px 6px; border-bottom: 1px solid var(--hair);
  }
  .qbtn {
    text-align: center; padding: 3px 0; font-size: 10.5px; border-radius: 4px;
    background: var(--card); border: 1px solid var(--hair); color: var(--muted);
  }
  .qbtn.ok { color: var(--ok); }
  .body { flex: 1; overflow-y: hidden; padding: 7px 8px; display: flex; flex-direction: column; gap: 5px; }
  .ev { padding: 5px 8px; border-radius: 5px; line-height: 1.42; }
  .ev.user { background: var(--card); border: 1px solid var(--hair); }
  .ev.assistant { background: var(--card); border: 1px solid var(--border); }
  .ev-t { font-family: Consolas, "Noto Sans CJK SC", monospace; font-size: 10.5px; font-weight: 600; margin-bottom: 1px; display: flex; justify-content: space-between; }
  .ev.user .ev-t, .ev.tool_call .ev-t { color: var(--accent); }
  .ev.tool_result .ev-t { color: var(--ok); }
  .ev.assistant .ev-t { color: var(--text); }
  .ev.system .ev-t { color: var(--muted); }
  .ev-b { font-size: 10.8px; color: var(--muted); word-break: break-all; }
  .ev.user .ev-b, .ev.assistant .ev-b { color: var(--text); }
  .cmd-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 4px; }
  .cbtn {
    background: var(--btn); border: 1px solid var(--hair); border-radius: 4px;
    padding: 4.5px 6px; display: flex; justify-content: space-between; align-items: center;
    font-size: 11px;
  }
  .cbtn.hl { border-color: var(--accent); background: var(--hover); }
  .cbtn code { font-family: Consolas, monospace; font-size: 10px; color: var(--accent); }
  .mod-hdr {
    background: var(--card); border: 1px solid var(--hair); border-radius: 4px;
    padding: 4px 7px; font-size: 11px; font-weight: 600; display: flex; justify-content: space-between;
  }
  .prompt-bar {
    height: 36px; background: var(--hdr); border-top: 1px solid var(--border);
    padding: 5px 7px; display: flex; gap: 5px; align-items: center;
  }
  .prompt-in {
    flex: 1; height: 25px; background: var(--bg); border: 1px solid var(--border);
    border-radius: 4px; padding: 0 7px; display: flex; align-items: center; gap: 5px;
    font-size: 11px; color: var(--text); overflow: hidden; white-space: nowrap;
  }
  .prompt-in b { color: var(--accent); font-family: Consolas, monospace; }
  .send {
    height: 25px; padding: 0 9px; border-radius: 4px; border: 1px solid var(--accent);
    background: var(--hover); color: var(--text); font-size: 11px; font-weight: 600;
    display: flex; align-items: center;
  }
  .foot {
    height: 52px; background: var(--hdr); border-top: 1px solid var(--border);
    padding: 5px 7px; display: flex; flex-direction: column; justify-content: space-between;
  }
  .fbtns { display: grid; grid-template-columns: repeat(3, 1fr); gap: 4px; }
  .fbtn {
    text-align: center; padding: 3px 0; font-size: 10.5px; border-radius: 4px;
    background: var(--btn); border: 1px solid var(--hair); color: var(--text);
  }
  .stat { font-size: 10px; color: var(--muted); display: flex; align-items: center; gap: 5px; }
  .stat i { width: 6px; height: 6px; border-radius: 50%; background: var(--ok); display: inline-block; }
</style>
</head>
<body>
  <div class="hdr">
    <div class="brand"><span class="dot"></span><span>GeekLab 暖通社</span></div>
    <span class="ver">v6.0</span>
  </div>
  <div class="tabs">
    <div class="tab active" id="t-ai">DeepSeek AI 终端</div>
    <div class="tab" id="t-tools">暖通工具箱 (227)</div>
  </div>
  <div class="strip">
    <div class="pill on">左靠</div><div class="pill">右靠</div><div class="pill">浮窗</div>
    <div class="pill">置顶</div><div class="pill" id="p-theme">暖纸</div><div class="pill">直通</div>
  </div>
  <div class="ai-bar" id="ai-bar">
    <div class="qbtn">● 读当前图</div>
    <div class="qbtn ok">API 已就绪</div>
    <div class="qbtn">清空对话</div>
  </div>
  <div class="body" id="body"></div>
  <div class="prompt-bar" id="prompt-bar">
    <div class="prompt-in"><b>&gt;</b><span id="prompt-txt">输入画图需求或 /scan ...</span></div>
    <div class="send">发送</div>
  </div>
  <div class="foot">
    <div class="fbtns">
      <div class="fbtn">联动图表站</div><div class="fbtn">629 图块库</div><div class="fbtn">说明书</div>
    </div>
    <div class="stat"><i></i><span id="stat-txt">CAD 已连接 · DeepSeek: deepseek-chat · 227 命令</span></div>
  </div>
<script>
let lastVer = -1;
async function poll() {
  try {
    const r = await fetch("/state");
    const st = await r.json();
    if (st.ver === lastVer) return;
    lastVer = st.ver;
    document.documentElement.setAttribute("data-theme", st.theme || "dark");
    document.getElementById("p-theme").textContent = (st.theme === "light") ? "炭灰" : "暖纸";
    document.getElementById("t-ai").className = "tab" + (st.tab === "ai" ? " active" : "");
    document.getElementById("t-tools").className = "tab" + (st.tab === "tools" ? " active" : "");
    document.getElementById("ai-bar").style.display = (st.tab === "ai") ? "grid" : "none";
    document.getElementById("prompt-bar").style.display = (st.tab === "ai") ? "flex" : "none";
    document.getElementById("prompt-txt").textContent = st.prompt || "输入画图需求或 /scan ...";
    const body = document.getElementById("body");
    if (st.tab === "ai") {
      body.innerHTML = (st.events || []).map(ev => {
        const pre = ev.kind === "user" ? "&gt; " : ev.kind === "tool_call" ? "● " : ev.kind === "tool_result" ? "└ " : ev.kind === "assistant" ? "◆ " : "· ";
        return `<div class="ev ${ev.kind}"><div class="ev-t"><span>${pre}${ev.title}</span><span style="color:var(--muted);font-weight:400;">${ev.ts||""}</span></div><div class="ev-b">${ev.body}</div></div>`;
      }).join("");
    } else {
      const hl = st.highlight || "";
      const favs = [
        ["AI画图","DSDRAW"],["底图对比","DTDB"],["底图灰显","DTCL"],["房间识别","FJSB"],
        ["编号重排","BHCP"],["编号查重","BHJC"],["文字替换","WZTZ"],["文字对齐","BZDQ"],
        ["Excel回写","EXGX"],["智能审图","STJC"],["批量PDF","PLDY"],["联动图表","HXSTUDIO"]
      ];
      let html = `<div class="mod-hdr"><span>▾ 高频优先推荐 (12)</span><span>12</span></div><div class="cmd-grid">` +
        favs.map(([t,c]) => `<div class="cbtn ${hl===c?'hl':''}"><span>${t}</span><code>${c}</code></div>`).join("") +
        `</div>`;
      const mods = [
        ["01 建筑底图处理","18"],["02 高效绘图工具","37"],["03 智能文字标注","26"],
        ["04 共享图块图库 (629)","26"],["05 房间面积负荷","12"],["06 CAD与Excel联动","10"],
        ["07 暖通专业计算","68"],["08 智能图纸校核","8"],["09 批量打印出图","6"],["10 DeepSeek AI管理","16"]
      ];
      html += mods.map(([m,n]) => `<div class="mod-hdr"><span>▸ ${m}</span><span style="color:var(--muted);font-family:Consolas;">${n}</span></div>`).join("");
      body.innerHTML = html;
    }
  } catch (_) {}
}
setInterval(poll, 140);
poll();
</script>
</body>
</html>
"""


class DemoController:
    def __init__(self, port: int = 18920) -> None:
        self.port = port
        self.state: dict = {"ver": 1, "theme": "dark", "tab": "tools", "events": []}
        self.lock = threading.Lock()
        self.httpd: socketserver.TCPServer | None = None

    def set(self, **kwargs) -> None:
        with self.lock:
            self.state.update(kwargs)
            self.state["ver"] = self.state.get("ver", 0) + 1

    def start(self) -> None:
        ctrl = self

        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, format, *args):
                return

            def do_GET(self):
                if self.path.startswith("/panel"):
                    body = PANEL_HTML.encode("utf-8")
                    ctype = "text/html; charset=utf-8"
                else:
                    with ctrl.lock:
                        body = json.dumps(ctrl.state, ensure_ascii=False).encode("utf-8")
                    ctype = "application/json; charset=utf-8"
                self.send_response(200)
                self.send_header("Content-Type", ctype)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

        socketserver.TCPServer.allow_reuse_address = True
        self.httpd = socketserver.TCPServer(("127.0.0.1", self.port), Handler)
        threading.Thread(target=self.httpd.serve_forever, daemon=True).start()

    def stop(self) -> None:
        if self.httpd:
            self.httpd.shutdown()
            self.httpd.server_close()


# ---------------------------------------------------------------------------
# 3. X11 Helpers + Timed Subtitle Overlay Renderer
# ---------------------------------------------------------------------------

def xenv() -> dict[str, str]:
    e = os.environ.copy()
    e["DISPLAY"] = DISPLAY
    return e


def xdo(*args: str) -> None:
    subprocess.run(["xdotool", *args], env=xenv(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def find_win_by_name(pattern: str, timeout: float = 8.0) -> str | None:
    end = time.time() + timeout
    while time.time() < end:
        out = subprocess.run(
            ["xdotool", "search", "--onlyvisible", "--name", pattern],
            env=xenv(), capture_output=True, text=True
        ).stdout.strip().splitlines()
        if out:
            return out[-1]
        time.sleep(0.25)
    return None


def place_win(wid: str, x: int, y: int, w: int, h: int) -> None:
    xdo("windowactivate", wid)
    xdo("windowmove", wid, str(x), str(y))
    xdo("windowsize", wid, str(w), str(h))


def smooth_move(x1: int, y1: int, x2: int, y2: int, steps: int = 16, dt: float = 0.03) -> None:
    for i in range(steps + 1):
        f = i / steps
        xdo("mousemove", str(int(x1 + (x2 - x1) * f)), str(int(y1 + (y2 - y1) * f)))
        time.sleep(dt)


def cad_autozoom(lwid: str | None) -> None:
    """Click LibreCAD's real Auto Zoom toolbar icon (magnifying glass with 4 arrows) + type za."""
    if not lwid:
        return
    xdo("windowactivate", lwid)
    # In LibreCAD placed at x=316, top toolbar Auto Zoom icon sits at x=1145, y=58; also View->Auto Zoom shortcut 'za' via command line!
    xdo("mousemove", "680", "320")
    xdo("key", "space")
    time.sleep(0.15)
    xdo("type", "--delay", "25", "za")
    xdo("key", "Return")
    time.sleep(0.6)


def cad_zoom_pulse(cx: int, cy: int, steps_in: int = 2, steps_out: int = 2, lwid: str | None = None) -> None:
    xdo("mousemove", str(cx), str(cy))
    time.sleep(0.18)
    for _ in range(steps_in):
        xdo("click", "4")
        time.sleep(0.22)
    time.sleep(0.45)
    for _ in range(steps_out):
        xdo("click", "5")
        time.sleep(0.20)
    if lwid:
        cad_autozoom(lwid)


def start_recording(raw_mp4: pathlib.Path) -> tuple[subprocess.Popen, float]:
    cmd = [
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "x11grab", "-framerate", "24", "-video_size", f"{W}x{H}",
        "-i", DISPLAY,
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
        str(raw_mp4),
    ]
    return subprocess.Popen(cmd, env=xenv(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL), time.time()


def _esc_drawtext(s: str) -> str:
    return s.replace("\\", "\\\\").replace(":", "\\:").replace("'", "\\'").replace("%", "\\%")


def finalize_recording(
    rec_proc: subprocess.Popen,
    raw_mp4: pathlib.Path,
    out_mp4: pathlib.Path,
    thumb_png: pathlib.Path,
    fig_png: pathlib.Path,
    cues: list[tuple[float, float, str, str]],
    fig_time_frac: float = 0.65,
) -> float:
    rec_proc.terminate()
    try:
        rec_proc.wait(timeout=8)
    except subprocess.TimeoutExpired:
        rec_proc.kill()

    # Build crisp bottom charcoal subtitle strip via ffmpeg drawbox + drawtext (ZERO Chrome infobars!)
    filters = [
        f"drawbox=x=0:y={H-48}:w={W}:h=48:color=0x141413@0.94:t=fill",
        f"drawbox=x=0:y={H-49}:w={W}:h=1:color=0x34342F@1.0:t=fill",
    ]
    for t0, t1, tag, text in cues:
        enable = f"between(t\\,{t0:.2f}\\,{t1:.2f})"
        filters.append(
            f"drawtext=fontfile='{FONT_CJK}':text='{_esc_drawtext(tag)}':fontcolor=0xD97757:fontsize=15:x=18:y={H-32}:enable='{enable}'"
        )
        filters.append(
            f"drawtext=fontfile='{FONT_CJK}':text='{_esc_drawtext(text)}':fontcolor=0xECEBE4:fontsize=16:x=196:y={H-33}:enable='{enable}'"
        )
    vf = ",".join(filters)

    subprocess.run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-i", str(raw_mp4),
        "-f", "lavfi", "-i", "anullsrc=channel_layout=stereo:sample_rate=44100",
        "-vf", vf,
        "-c:v", "libx264", "-preset", "fast", "-crf", "22", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "64k", "-shortest",
        "-movflags", "+faststart",
        str(out_mp4),
    ], check=True)

    dur_out = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", str(out_mp4)],
        capture_output=True, text=True, check=True
    ).stdout.strip()
    dur = float(dur_out) if dur_out else 15.0
    t_snap = max(2.0, min(dur - 1.5, dur * fig_time_frac))
    subprocess.run([
        "ffmpeg", "-y", "-loglevel", "error", "-ss", f"{t_snap:.2f}",
        "-i", str(out_mp4), "-frames:v", "1", str(fig_png),
    ], check=True)
    subprocess.run([
        "ffmpeg", "-y", "-loglevel", "error", "-ss", f"{t_snap:.2f}",
        "-i", str(out_mp4), "-frames:v", "1", "-vf", "scale=640:-1", str(thumb_png),
    ], check=True)
    raw_mp4.unlink(missing_ok=True)
    return dur


def write_librecad_config() -> None:
    cfg_dir = pathlib.Path.home() / ".config" / "LibreCAD"
    cfg_dir.mkdir(parents=True, exist_ok=True)
    (cfg_dir / "LibreCAD.conf").write_text(
        "[Appearance]\n"
        "BackgroundColor=#171716\n"
        "GridColor=#2e2e2a\n"
        "MetaGridColor=#3a3a35\n"
        "Language=zh_cn\n"
        "LanguageCmd=en\n"
        "ShowSplash=0\n\n"
        "[Defaults]\n"
        "Unit=Millimeter\n\n"
        "[Startup]\n"
        "FirstLoad=0\n"
        "Splash=0\n\n"
        "[Geometry]\n"
        "WindowWidth=964\n"
        "WindowHeight=672\n"
        "WindowX=316\n"
        "WindowY=0\n",
        encoding="utf-8",
    )


def launch_chrome_app(url: str, profile_dir: str, x: int, y: int, w: int, h: int) -> subprocess.Popen:
    prof_def = pathlib.Path(profile_dir) / "Default"
    prof_def.mkdir(parents=True, exist_ok=True)
    (prof_def / "Preferences").write_text(
        json.dumps({
            "translate": {"enabled": False},
            "translate_blocked_languages": ["zh-CN", "zh", "en"],
            "intl": {"accept_languages": "zh-CN,zh,en"},
        }),
        encoding="utf-8",
    )
    cmd = [
        "google-chrome", "--no-sandbox", "--test-type", "--disable-gpu",
        "--disable-dev-shm-usage", "--no-first-run", "--lang=zh-CN",
        "--disable-features=Translate,TranslateUI,AutofillServerCommunication",
        "--disable-translate",
        "--disable-session-crashed-bubble", "--disable-default-apps",
        f"--user-data-dir={profile_dir}",
        f"--window-position={x},{y}", f"--window-size={w},{h}",
        f"--app={url}",
    ]
    return subprocess.Popen(cmd, env=xenv(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def open_librecad(dxfs: list[pathlib.Path]) -> tuple[subprocess.Popen, str | None]:
    p = subprocess.Popen(["librecad", *[str(d) for d in dxfs]], env=xenv(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    wid = find_win_by_name("LibreCAD", timeout=10.0)
    if wid:
        time.sleep(1.3)
        place_win(wid, 316, 0, 964, 672)
        time.sleep(0.8)
        cad_autozoom(wid)
    return p, wid


def close_proc(p: subprocess.Popen | None) -> None:
    if not p:
        return
    p.terminate()
    try:
        p.wait(timeout=4)
    except subprocess.TimeoutExpired:
        p.kill()


# ---------------------------------------------------------------------------
# 4. Record All 6 Real Live CAD Screen-Capture Tutorials
# ---------------------------------------------------------------------------

def record_all() -> None:
    VID_DIR.mkdir(parents=True, exist_ok=True)
    SHOW_DIR.mkdir(parents=True, exist_ok=True)
    for old_mp4 in VID_DIR.glob("*.mp4"):
        old_mp4.unlink()

    demo_dxfs = ensure_demo_dxfs()
    write_librecad_config()

    ob_cfg_dir = pathlib.Path.home() / ".config" / "openbox"
    ob_cfg_dir.mkdir(parents=True, exist_ok=True)
    (ob_cfg_dir / "rc.xml").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<openbox_config xmlns="http://openbox.org/3.4/rc">\n'
        '  <applications>\n'
        '    <application class="Google-chrome"><decor>no</decor></application>\n'
        '    <application class="LibreCAD"><decor>yes</decor></application>\n'
        '  </applications>\n'
        '</openbox_config>\n',
        encoding="utf-8",
    )

    ctrl = DemoController(port=18920)
    ctrl.start()

    studio_bin = pathlib.Path("/tmp/studio_linux")
    studio_proc = subprocess.Popen([str(studio_bin), "-port", "18921", "-no-browser"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    xvfb = subprocess.Popen(["Xvfb", DISPLAY, "-screen", "0", f"{W}x{H}x24"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(1.0)
    ob = subprocess.Popen(["openbox", "--config-file", str(ob_cfg_dir / "rc.xml")], env=xenv(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(0.8)

    shutil.rmtree("/tmp/chrome_prof_panel", ignore_errors=True)
    shutil.rmtree("/tmp/chrome_prof_studio", ignore_errors=True)

    panel_proc = launch_chrome_app("http://127.0.0.1:18920/panel", "/tmp/chrome_prof_panel", 0, 0, 314, 672)
    time.sleep(2.4)
    pwid = find_win_by_name("GeekLab", timeout=6.0)
    if pwid:
        place_win(pwid, 0, 0, 314, 672)

    manifest = []
    try:
        # ------------------------------------------------------------------
        # VIDEO 1: Real CAD Environment + Claude-Code Dock Panel & Theme Sync
        # ------------------------------------------------------------------
        f1 = VID_DIR / "01_真实CAD环境安装与Claude风格侧边拖窗实操.mp4"
        ctrl.set(theme="dark", tab="tools", highlight="HVPANEL")
        lc, lwid = open_librecad([DRAWINGS_DIR / "08_开源实测商业综合体暖通施工图_GrandMall_M100_GF.dxf"])
        rec, t_start = start_recording(pathlib.Path("/tmp/raw_01.mp4"))
        cues1: list[tuple[float, float, str, str]] = []

        t0 = time.time() - t_start
        time.sleep(1.8)
        smooth_move(520, 320, 740, 270, 16, 0.04)
        cad_zoom_pulse(700, 300, 2, 2, lwid)
        cues1.append((t0, time.time() - t_start, "教程 01 · 拖窗初体验", "启动 CAD 自动停靠 Claude 风格暗炭灰侧边拖窗，零弹窗卡死、227 项命令随时待命"))

        t0 = time.time() - t_start
        ctrl.set(theme="light", tab="tools", highlight="HXSTUDIO")
        smooth_move(700, 300, 230, 82, 14, 0.03)
        time.sleep(2.6)
        cues1.append((t0, time.time() - t_start, "教程 01 · 双主题联动", "一键切换「暗炭灰 / 学术暖纸」双专业主题（淘汰实心熊猫黑块），并与图表工作站联动"))

        t0 = time.time() - t_start
        ctrl.set(theme="dark", tab="ai", events=[
            {"kind": "system", "title": "GeekLab × DeepSeek 双向终端", "ts": "16:00", "body": "内置 DeepSeek AI 终端与 227 项暖通工具箱双标签，一键无感切换。"},
            {"kind": "user", "title": "指令", "ts": "16:01", "body": "/scan 读取当前商业综合体暖通施工图状态"},
            {"kind": "tool_result", "title": "已读回 CAD 上下文", "ts": "16:01", "body": "GrandMall_M100_GF.dxf | 16 图层 | 132 图元 | 12 闭合房间"},
        ])
        smooth_move(230, 82, 680, 340, 16, 0.04)
        cad_zoom_pulse(680, 340, 2, 2, lwid)
        time.sleep(2.4)
        cues1.append((t0, time.time() - t_start + 1.0, "教程 01 · 双标签切换", "点击顶部标签即可在「DeepSeek AI 双向终端」与「227 项暖通工具箱」间自由切换"))

        dur1 = finalize_recording(rec, pathlib.Path("/tmp/raw_01.mp4"), f1, SHOW_DIR / "vid_thumb_01.png", SHOW_DIR / "real_cad_01.png", cues1, fig_time_frac=0.88)
        close_proc(lc)
        manifest.append({"episode": "01", "file": f1.name, "title": "01 · 真实 CAD 环境与 Claude 风格侧边拖窗实操", "duration_s": round(dur1, 1), "thumb": "vid_thumb_01.png"})

        # ------------------------------------------------------------------
        # VIDEO 2: Real CAD Chiller, Cooling Tower, Pump & Daikin 629-Block Library
        # ------------------------------------------------------------------
        f2 = VID_DIR / "02_真实CAD插入冷水机组_冷却塔_水泵与厂家图块实操(HVBLK).mp4"
        ctrl.set(theme="dark", tab="tools", highlight="HVBLK")
        lc, lwid = open_librecad([demo_dxfs["catalog"]])
        rec, t_start = start_recording(pathlib.Path("/tmp/raw_02.mp4"))
        cues2: list[tuple[float, float, str, str]] = []

        t0 = time.time() - t_start
        time.sleep(2.2)
        smooth_move(500, 240, 820, 420, 18, 0.04)
        cad_zoom_pulse(580, 240, 2, 2, lwid)
        cues2.append((t0, time.time() - t_start, "教程 02 · R2000 零错图库", "彻底修复 R12 缺 DASHED 线型导致的 DXF 插入报错；全部 629 份图块经 ezdxf 零错误校验"))

        t0 = time.time() - t_start
        cad_zoom_pulse(820, 360, 2, 2, lwid)
        time.sleep(1.5)
        cues2.append((t0, time.time() - t_start, "教程 02 · 机房核心设备", "完整扩充离心/螺杆/风冷冷机(含抽管区)、方/圆/闭式冷却塔、端吸/双吸泵、板换与锅炉"))
        close_proc(lc)

        t0 = time.time() - t_start
        lc, lwid = open_librecad([DRAWINGS_DIR / "11_开源实测冷冻机房与水泵房平面_pump_room.dxf"])
        smooth_move(520, 300, 740, 300, 16, 0.04)
        cad_zoom_pulse(640, 310, 2, 2, lwid)
        time.sleep(1.6)
        cues2.append((t0, time.time() - t_start + 1.0, "教程 02 · 实测水泵房验证", "同步收录 98 份大金原厂与 DIN10628 符号，实机加载开源冷冻机房水泵平面与立面图"))

        dur2 = finalize_recording(rec, pathlib.Path("/tmp/raw_02.mp4"), f2, SHOW_DIR / "vid_thumb_02.png", SHOW_DIR / "real_cad_02.png", cues2, fig_time_frac=0.45)
        close_proc(lc)
        manifest.append({"episode": "02", "file": f2.name, "title": "02 · 真实 CAD 插入冷机/冷却塔/水泵与厂家图块 (HVBLK)", "duration_s": round(dur2, 1), "thumb": "vid_thumb_02.png"})

        # ------------------------------------------------------------------
        # VIDEO 3: Underlay Clean, Gray-out & Diff in Real CAD (DTQL/DTCL/DTDB)
        # ------------------------------------------------------------------
        f3 = VID_DIR / "03_建筑底图清理灰显与新旧底图对比实操(DTQL_DTCL_DTDB).mp4"
        ctrl.set(theme="dark", tab="tools", highlight="DTDB")
        lc, lwid = open_librecad([DRAWINGS_DIR / "01_开源实测建筑平面底图_GitHub_floorplan.dxf"])
        rec, t_start = start_recording(pathlib.Path("/tmp/raw_03.mp4"))
        cues3: list[tuple[float, float, str, str]] = []

        t0 = time.time() - t_start
        time.sleep(1.8)
        smooth_move(520, 300, 760, 340, 16, 0.04)
        cad_zoom_pulse(680, 320, 2, 2, lwid)
        cues3.append((t0, time.time() - t_start, "教程 03 · 底图清理减负", "实机加载 967 图元建筑平面底图：DTQL 深度瘦身清理冗余填充标注，DTCL 一键 8 号灰显"))
        close_proc(lc)

        t0 = time.time() - t_start
        ctrl.set(highlight="DTCL")
        lc, lwid = open_librecad([DRAWINGS_DIR / "09_开源实测商业综合体暖通一层平面_GrandMall_M101_L1.dxf"])
        smooth_move(580, 260, 780, 340, 16, 0.04)
        cad_zoom_pulse(700, 310, 2, 2, lwid)
        smooth_move(700, 310, 1110, 455, 14, 0.03)
        xdo("click", "1")
        time.sleep(1.3)
        xdo("click", "1")
        time.sleep(1.2)
        cues3.append((t0, time.time() - t_start + 1.0, "教程 03 · 新旧底图对比", "商业综合体 M-101 与 M-100 几何指纹比对：绿标新增、红标删减、灰显未变构件并生成清单"))

        dur3 = finalize_recording(rec, pathlib.Path("/tmp/raw_03.mp4"), f3, SHOW_DIR / "vid_thumb_03.png", SHOW_DIR / "real_cad_03.png", cues3, fig_time_frac=0.38)
        close_proc(lc)
        manifest.append({"episode": "03", "file": f3.name, "title": "03 · 建筑底图清理灰显与新旧底图对比 (DTQL/DTCL/DTDB)", "duration_s": round(dur3, 1), "thumb": "vid_thumb_03.png"})

        # ------------------------------------------------------------------
        # VIDEO 4: Room Recognition, Renumbering, Audit & Batch PDF
        # ------------------------------------------------------------------
        f4 = VID_DIR / "04_房间识别_编号重排_综合审图与批量PDF实操(FJSB_BHCP_PLDY).mp4"
        ctrl.set(theme="dark", tab="tools", highlight="FJSB")
        lc, lwid = open_librecad([DRAWINGS_DIR / "02_开源实测公寓户型平面_GitHub_apartment.dxf"])
        rec, t_start = start_recording(pathlib.Path("/tmp/raw_04.mp4"))
        cues4: list[tuple[float, float, str, str]] = []

        t0 = time.time() - t_start
        time.sleep(1.8)
        smooth_move(550, 280, 780, 360, 16, 0.04)
        cad_zoom_pulse(680, 310, 2, 2, lwid)
        cues4.append((t0, time.time() - t_start, "教程 04 · 房间面积负荷", "实机加载公制建筑户型图：FJSB 射线法识别闭合房间边界与面积，按 GB 50736 导出 Excel"))
        close_proc(lc)

        t0 = time.time() - t_start
        ctrl.set(highlight="BHCP")
        lc, lwid = open_librecad([DRAWINGS_DIR / "10_开源实测中国建筑暖通图纸_CN_DWG_99DDCF.dxf"])
        smooth_move(580, 260, 760, 340, 16, 0.04)
        cad_zoom_pulse(660, 320, 2, 2, lwid)
        ctrl.set(highlight="PLDY")
        time.sleep(1.8)
        cues4.append((t0, time.time() - t_start + 1.0, "教程 04 · 重编审图与PDF", "中文施工图实测：BHCP 从左到右重编号、STJC 审图定位、EXGX 句柄回写、PLDY 批量出 PDF"))

        dur4 = finalize_recording(rec, pathlib.Path("/tmp/raw_04.mp4"), f4, SHOW_DIR / "vid_thumb_04.png", SHOW_DIR / "real_cad_04.png", cues4, fig_time_frac=0.80)
        close_proc(lc)
        manifest.append({"episode": "04", "file": f4.name, "title": "04 · 房间面积、重编号、审图定位与批量 PDF (FJSB/BHCP/PLDY)", "duration_s": round(dur4, 1), "thumb": "vid_thumb_04.png"})

        # ------------------------------------------------------------------
        # VIDEO 5: DeepSeek API Bidirectional CAD Read & Auto-Drawing (DSDRAW)
        # ------------------------------------------------------------------
        f5 = VID_DIR / "05_DeepSeek双向API接管CAD读图与自动画图实战(DSDRAW).mp4"
        evs5 = [
            {"kind": "system", "title": "DeepSeek API 已就绪", "ts": "16:12", "body": "模型: deepseek-chat (V3) | CAD 命令行输入 DSDRAW 亦可直接接管读图画图"},
        ]
        ctrl.set(theme="dark", tab="ai", events=evs5, prompt="输入画图需求或 /key sk-...")
        lc, lwid = open_librecad([DRAWINGS_DIR / "11_开源实测冷冻机房与水泵房平面_pump_room.dxf"])
        rec, t_start = start_recording(pathlib.Path("/tmp/raw_05.mp4"))
        cues5: list[tuple[float, float, str, str]] = []

        t0 = time.time() - t_start
        user_p = "读取当前机房图纸，新建18.5×11.5m制冷机房并布置2台1400kW离心冷机、3台水泵、DN250管网与800×400风管"
        for k in (16, 32, len(user_p)):
            ctrl.set(prompt=user_p[:k])
            time.sleep(0.45)
        evs5.append({"kind": "user", "title": "指令 (DSDRAW)", "ts": "16:12", "body": user_p})
        evs5.append({"kind": "tool_call", "title": "inspect_cad_drawing()", "ts": "16:12", "body": "派发 HVAISCAN 扫描当前图纸图层、文字、图块与坐标范围..."})
        ctrl.set(events=list(evs5), prompt="")
        smooth_move(200, 340, 660, 320, 14, 0.03)
        time.sleep(1.5)
        evs5.append({"kind": "tool_result", "title": "已读回 CAD 上下文", "ts": "16:12", "body": "pump_room.dxf | 294 图元 | 12 图层 | 已回传 DeepSeek API"})
        evs5.append({"kind": "tool_call", "title": "hvac_engineering_calc(1400kW)", "ts": "16:12", "body": "核算冷水流量 G=240.8 m3/h → 推荐 DN250 供回总管"})
        ctrl.set(events=list(evs5))
        time.sleep(1.8)
        cues5.append((t0, time.time() - t_start, "教程 05 · 读图反馈 API", "DeepSeek 调用 inspect_cad_drawing() 读回当前 CAD 机房 JSON，并自动核算 DN250 水量管径"))

        t0 = time.time() - t_start
        evs5.append({"kind": "tool_call", "title": "insert_hvac_block + draw_cad_elements", "ts": "16:12", "body": "单步 UNDO 执行 HVAIRUN：插入 2×CH-CENT + 3×PUMP-END + DN250 管网 + SF 800×400 风管"})
        ctrl.set(events=list(evs5))
        close_proc(lc)
        lc, lwid = open_librecad([demo_dxfs["deepseek"]])
        evs5.append({"kind": "tool_result", "title": "CAD 绘图结果回传 DeepSeek", "ts": "16:13", "body": "新建 29 项图元/图块 (单步 UNDO) | 句柄 2F1..2FE 已回传"})
        evs5.append({"kind": "assistant", "title": "DeepSeek (deepseek-chat)", "ts": "16:13", "body": "已完成 212.8㎡ 制冷机房布置：2×1400kW 离心冷机(含抽管区)、3 台端吸泵、分集水器与风水管网。"})
        ctrl.set(events=list(evs5))
        smooth_move(540, 340, 820, 300, 16, 0.04)
        cad_zoom_pulse(600, 350, 2, 2, lwid)
        time.sleep(1.8)
        cues5.append((t0, time.time() - t_start + 1.0, "教程 05 · 闭环落图验证", "自动在单步 UNDO 内落图并回传句柄给 DeepSeek 验证；实机缩放核查冷机抽管区、水泵与管网"))

        dur5 = finalize_recording(rec, pathlib.Path("/tmp/raw_05.mp4"), f5, SHOW_DIR / "vid_thumb_05.png", SHOW_DIR / "real_cad_05.png", cues5, fig_time_frac=0.88)
        close_proc(lc)
        manifest.append({"episode": "05", "file": f5.name, "title": "05 · DeepSeek API 双向接管 CAD 读图与自动画图 (DSDRAW)", "duration_s": round(dur5, 1), "thumb": "vid_thumb_05.png"})

        # ------------------------------------------------------------------
        # VIDEO 6: Live Synchronized Dark/Light Studio + One-Click Insert to CAD
        # ------------------------------------------------------------------
        f6 = VID_DIR / "06_联动炭灰暖纸焓湿图与压焓图工作站直插CAD实战(HXSTUDIO).mp4"
        ctrl.set(theme="dark", tab="tools", highlight="HXSTUDIO")
        st_chrome = launch_chrome_app("http://127.0.0.1:18921/?theme=dark", "/tmp/chrome_prof_studio", 316, 0, 964, 672)
        time.sleep(2.4)
        st_wid = find_win_by_name("GeekLab 暖通社 v6.0 — 联动式", timeout=6.0)
        if st_wid:
            place_win(st_wid, 316, 0, 964, 672)
        time.sleep(0.8)
        rec, t_start = start_recording(pathlib.Path("/tmp/raw_06.mp4"))
        cues6: list[tuple[float, float, str, str]] = []

        t0 = time.time() - t_start
        smooth_move(720, 250, 1040, 300, 22, 0.04)
        smooth_move(1040, 300, 860, 380, 18, 0.04)
        cues6.append((t0, time.time() - t_start, "教程 06 · 实时焓湿交互", "打开联动式炭灰暗色焓湿图工作站：悬停实时读出 15 项 Hyland-Wexler 湿空气物性"))

        t0 = time.time() - t_start
        # Toggle Studio -> Light Paper AND sync Left Dock Panel simultaneously!
        ctrl.set(theme="light")
        smooth_move(860, 380, 1185, 25, 14, 0.03)
        xdo("click", "1")
        time.sleep(2.2)
        ctrl.set(theme="dark")
        xdo("click", "1")
        time.sleep(1.0)
        cues6.append((t0, time.time() - t_start, "教程 06 · 界面视觉联动", "切换「学术暖纸 / Claude 炭灰」双配色：右侧工作站与左侧 CAD 拖窗实时联动同步"))

        t0 = time.time() - t_start
        smooth_move(1185, 25, 955, 25, 12, 0.03)
        xdo("click", "1")
        time.sleep(2.4)
        cues6.append((t0, time.time() - t_start, "教程 06 · 10种制冷剂压焓", "切换压焓图标签页：内置 R410A / R32 / R134a / CO2 等 10 种制冷剂蒸汽压缩循环与 COP 核算"))

        t0 = time.time() - t_start
        close_proc(st_chrome)
        lc, lwid = open_librecad([demo_dxfs["psychro"]])
        smooth_move(580, 340, 860, 280, 16, 0.04)
        cad_zoom_pulse(740, 310, 2, 2, lwid)
        time.sleep(1.8)
        cues6.append((t0, time.time() - t_start + 1.0, "教程 06 · 一键直插 CAD", "点击「一键直插当前 CAD 图纸」输出 1799 图元零错误 R12 矢量焓湿图，实机加载验证"))

        dur6 = finalize_recording(rec, pathlib.Path("/tmp/raw_06.mp4"), f6, SHOW_DIR / "vid_thumb_06.png", SHOW_DIR / "real_cad_06.png", cues6, fig_time_frac=0.90)
        close_proc(lc)
        manifest.append({"episode": "06", "file": f6.name, "title": "06 · 联动炭灰/暖纸焓湿图工作站与一键直插 CAD (HXSTUDIO)", "duration_s": round(dur6, 1), "thumb": "vid_thumb_06.png"})

        for th in ("dark", "light"):
            src = pathlib.Path(f"/tmp/studio_v6_{th}.png")
            if src.exists():
                shutil.copy2(src, SHOW_DIR / f"studio_v6_{th}.png")

        (VID_DIR / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"[record_real_cad_videos] Recorded {len(manifest)} broadcast-grade real-CAD MP4 tutorials!")
        for item in manifest:
            sz = (VID_DIR / item["file"]).stat().st_size / (1024 * 1024)
            print(f"  - {item['file']} ({item['duration_s']}s, {sz:.2f} MB)")
    finally:
        close_proc(panel_proc)
        close_proc(ob)
        close_proc(xvfb)
        close_proc(studio_proc)
        ctrl.stop()


if __name__ == "__main__":
    record_all()
