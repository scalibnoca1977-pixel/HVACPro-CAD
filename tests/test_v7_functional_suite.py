"""
Comprehensive v6.1.0 Functional & Apple HIG UI Verification Suite.

Covers:
  1. Official Apple HIG WCAG 2.1 >= 4.5:1 contrast verification across Light & Dark CSS tokens
     in both Studio workstation (studio/static/index.html) and Offline HTML manual.
  2. Live compiled Studio server + headless Chrome E2E verification (Light & Dark themes):
     - Zero JS syntax errors (node --check) & zero runtime console errors in Chrome.
     - Live DOM check: 358 cities loaded into #citySel, Apple Segmented Control rendered,
       initial psychrometric process solved & canvas rendered.
     - Live HTTP POST /api/export/dxf (gb_id & ashrae) parsed with ezdxf.readfile() -> 0 audit errors.
  3. 6-way 227-command cross-registry parity audit across:
     LISP source, 02_settings.lsp catalog, panel/catalog.go, HVACPro.mnu,
     PackageContents.xml, and docs/快捷键速查表.txt.
  4. All-10-Module AutoLISP functional execution against REAL open-source .dxf drawings
     (GrandMall M100 vs M101 underlay diff, apartment.dxf room polygons, CN_DWG text/CSV,
      duct/pipe/coil geometry, text numbering/typo/translation, 629-block index integrity,
      psychro/cleanroom/seismic/hydronics/thermal/acoustics/gshp/smoke calcs, audit checks,
      paper-size detection, offline AI intent & DeepSeek JSON/drawing primitives).
  5. Real LibreCAD `dxf2pdf` conversion test (under Xvfb) proving expanded chiller blocks,
     Daikin manufacturer blocks, DIN 10628 ISO blocks, and live Studio R12 psychrometric DXFs
     all open & print cleanly in a real CAD engine with exit code 0 and valid %PDF- output.
"""

from __future__ import annotations

import json
import math
import os
import pathlib
import re
import shutil
import socket
import sys
import subprocess
import tempfile
import time
import unittest
import urllib.request
import xml.etree.ElementTree as ET

import ezdxf

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from lisp_eval import AutoLispEnv, DottedPair, Sym, parse_all

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC_DIR = REPO_ROOT / "src"
CORE_DIR = SRC_DIR / "core"
REAL_DXF_DIR = REPO_ROOT / "assets/real_test_drawings"


def _resolve_release_dir() -> pathlib.Path:
    env_dir = os.environ.get("HVAC_RELEASE_DIR")
    if env_dir:
        return pathlib.Path(env_dir)
    return REPO_ROOT.parent / "GeekLab暖通社_CAD智能设计辅助插件"


def _parse_css_color(raw: str) -> tuple[int, int, int, float]:
    s = raw.strip()
    if s.startswith("#"):
        h = s[1:]
        if len(h) == 3:
            h = "".join(c * 2 for c in h)
        return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 1.0
    m = re.match(r"rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)(?:\s*,\s*([\d.]+))?\s*\)", s)
    if not m:
        raise ValueError(f"Unsupported CSS color: {raw!r}")
    return int(float(m.group(1))), int(float(m.group(2))), int(float(m.group(3))), float(m.group(4) or 1.0)


def _composite_over(fg: tuple[int, int, int, float], bg: tuple[int, int, int, float]) -> tuple[float, float, float]:
    fr, fg_, fb, fa = fg
    br, bg_, bb, _ = bg
    r = fr * fa + br * (1.0 - fa)
    g = fg_ * fa + bg_ * (1.0 - fa)
    b = fb * fa + bb * (1.0 - fa)
    return r, g, b


def _rel_luminance(rgb: tuple[float, float, float]) -> float:
    def ch(v: float) -> float:
        x = v / 255.0
        return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4

    r, g, b = rgb
    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)


def _contrast_ratio(fg_css: str, bg_css: str) -> float:
    bg = _parse_css_color(bg_css)
    fg = _parse_css_color(fg_css)
    l_fg = _rel_luminance(_composite_over(fg, bg))
    l_bg = _rel_luminance((bg[0], bg[1], bg[2]))
    hi, lo = max(l_fg, l_bg), min(l_fg, l_bg)
    return (hi + 0.05) / (lo + 0.05)


def _extract_theme_vars(css_text: str, selector_pattern: str) -> dict[str, str]:
    m = re.search(selector_pattern + r"\s*\{([^}]+)\}", css_text, re.S)
    if not m:
        return {}
    return {k.strip(): v.strip() for k, v in re.findall(r"(--[a-z0-9-]+)\s*:\s*([^;]+);", m.group(1))}


def _alist_to_dict(alist: list) -> dict:
    out = {}
    for item in alist:
        if isinstance(item, DottedPair):
            out[item.car] = item.cdr
        elif isinstance(item, list) and item:
            out[item[0]] = item[1:]
    return out


def _pick_free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


class TestV7AppleHIGAndFunctionalSuite(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.env = AutoLispEnv()
        # Load core AutoLISP modules in startup order
        load_order = [
            "00_compat.lsp",
            "01_standards.lsp",
            "02_settings.lsp",
            "03_duct.lsp",
            "04_terminal.lsp",
            "05_pipe.lsp",
            "08_annotate.lsp",
            "11_audit.lsp",
            "12_utils.lsp",
            "13_psychro_cad.lsp",
            "14_cleanroom_seismic.lsp",
            "15_hydronic_heating.lsp",
            "16_details_blocks.lsp",
            "18_underlay_diff.lsp",
            "19_cad_efficiency.lsp",
            "20_rooms_excel_blocks.lsp",
            "21_audit_plot_calc_ai.lsp",
            "22_engineering_cad_pro.lsp",
            "23_hvac_design_pro.lsp",
            "24_deepseek_cad_agent.lsp",
        ]
        for fname in load_order:
            cls.env.load_file(str(CORE_DIR / fname))

    # ------------------------------------------------------------------
    # 1. Official Apple HIG WCAG >= 4.5:1 Contrast Verification
    # ------------------------------------------------------------------
    def test_01_apple_hig_studio_and_manual_wcag_contrast(self) -> None:
        studio_html = (REPO_ROOT / "studio/static/index.html").read_text(encoding="utf-8")
        light_vars = _extract_theme_vars(studio_html, r':root,\s*html\[data-theme="light"\]')
        dark_vars = _extract_theme_vars(studio_html, r'html\[data-theme="dark"\]')
        self.assertTrue(light_vars, "Failed to parse Light theme CSS tokens from Studio index.html")
        self.assertTrue(dark_vars, "Failed to parse Dark theme CSS tokens from Studio index.html")

        for theme_name, tv in (("Studio Light", light_vars), ("Studio Dark", dark_vars)):
            pairs = [
                ("label on bg-grouped", tv["--label"], tv["--bg-grouped"]),
                ("label on bg-cell", tv["--label"], tv["--bg-cell"]),
                ("label-2 on bg-grouped", tv["--label-2"], tv["--bg-grouped"]),
                ("label-2 on bg-cell", tv["--label-2"], tv["--bg-cell"]),
                ("white on accent-fill", "#FFFFFF", tv["--accent-fill"]),
                ("accent-text on bg-cell", tv["--accent-text"], tv["--bg-cell"]),
                ("accent-text on bg-grouped", tv["--accent-text"], tv["--bg-grouped"]),
                ("green-text on bg-cell", tv["--green-text"], tv["--bg-cell"]),
                ("white on red-fill", "#FFFFFF", tv["--red-fill"]),
            ]
            for desc, fg, bg in pairs:
                ratio = _contrast_ratio(fg, bg)
                self.assertGreaterEqual(
                    ratio,
                    4.5,
                    f"{theme_name} [{desc}] ({fg} on {bg}) contrast={ratio:.2f}:1 < 4.5:1 WCAG AA",
                )

        # Also check Hub (hub/static/index.html) Apple HIG Light & Dark CSS tokens
        hub_html = (REPO_ROOT / "hub/static/index.html").read_text(encoding="utf-8")
        h_light = _extract_theme_vars(hub_html, r':root,\s*html\[data-theme="light"\]')
        h_dark = _extract_theme_vars(hub_html, r'html\[data-theme="dark"\]')
        self.assertTrue(h_light and h_dark, "Failed to parse Apple HIG tokens from hub/static/index.html")
        for theme_name, tv in (("Hub Light", h_light), ("Hub Dark", h_dark)):
            for desc, fg, bg in (
                ("label on bg-grouped", tv["--label"], tv["--bg-grouped"]),
                ("label on bg-cell", tv["--label"], tv["--bg-cell"]),
                ("label-2 on bg-grouped", tv["--label-2"], tv["--bg-grouped"]),
                ("label-2 on bg-cell", tv["--label-2"], tv["--bg-cell"]),
                ("white on accent-fill", "#FFFFFF", tv["--accent-fill"]),
                ("accent-text on bg-cell", tv["--accent-text"], tv["--bg-cell"]),
                ("green-text on bg-cell", tv["--green-text"], tv["--bg-cell"]),
                ("white on red-fill", "#FFFFFF", tv["--red-fill"]),
            ):
                ratio = _contrast_ratio(fg, bg)
                self.assertGreaterEqual(
                    ratio,
                    4.5,
                    f"{theme_name} [{desc}] ({fg} on {bg}) contrast={ratio:.2f}:1 < 4.5:1 WCAG AA",
                )

        # Also check scripts/build_manuals.py Apple HIG Light & Dark CSS tokens
        manual_py = (REPO_ROOT / "scripts/build_manuals.py").read_text(encoding="utf-8")
        m_light = _extract_theme_vars(manual_py, r':root,\s*html\[data-theme="light"\]')
        m_dark = _extract_theme_vars(manual_py, r'html\[data-theme="dark"\]')
        self.assertTrue(m_light and m_dark, "Failed to parse Apple HIG tokens from build_manuals.py")
        for theme_name, tv in (("Manual Light", m_light), ("Manual Dark", m_dark)):
            for desc, fg, bg in (
                ("label on bg-grouped", tv["--label"], tv["--bg-grouped"]),
                ("label on bg-cell", tv["--label"], tv["--bg-cell"]),
                ("label-2 on bg-grouped", tv["--label-2"], tv["--bg-grouped"]),
                ("label-2 on bg-cell", tv["--label-2"], tv["--bg-cell"]),
                ("white on accent-fill", "#FFFFFF", tv["--accent-fill"]),
                ("accent-text on bg-cell", tv["--accent-text"], tv["--bg-cell"]),
            ):
                ratio = _contrast_ratio(fg, bg)
                self.assertGreaterEqual(
                    ratio,
                    4.5,
                    f"{theme_name} [{desc}] ({fg} on {bg}) contrast={ratio:.2f}:1 < 4.5:1 WCAG AA",
                )

    # ------------------------------------------------------------------
    # 2. Live Studio + Headless Chrome Zero-JS-Error & ezdxf.audit() E2E
    # ------------------------------------------------------------------
    def test_02_studio_js_syntax_headless_chrome_and_live_dxf_audit(self) -> None:
        # 2a. Verify embedded <script> syntax in Studio index.html with node --check
        studio_html = (REPO_ROOT / "studio/static/index.html").read_text(encoding="utf-8")
        scripts = re.findall(r"<script[^>]*>(.*?)</script>", studio_html, re.S)
        self.assertGreater(len(scripts), 0, "Expected inline <script> in Studio index.html")
        node_bin = shutil.which("node")
        self.assertIsNotNone(node_bin, "node not found on PATH")
        with tempfile.TemporaryDirectory(prefix="hvac_v7_chrome_") as tmpd:
            tmp_dir = pathlib.Path(tmpd)
            for idx, sc in enumerate(scripts):
                js_file = tmp_dir / f"studio_script_{idx}.js"
                js_file.write_text(sc, encoding="utf-8")
                chk = subprocess.run([node_bin, "--check", str(js_file)], capture_output=True, text=True)
                self.assertEqual(chk.returncode, 0, f"Studio JS syntax error:\n{chk.stderr}")

            # 2b. Build Linux studio binary and launch live server on free port
            studio_bin = tmp_dir / "studio_linux"
            bld = subprocess.run(
                ["go", "build", "-o", str(studio_bin), "."],
                cwd=str(REPO_ROOT / "studio"),
                capture_output=True,
                text=True,
            )
            self.assertEqual(bld.returncode, 0, f"Failed to build Linux studio:\n{bld.stderr}")

            port = _pick_free_port()
            proc = subprocess.Popen(
                [str(studio_bin), "-port", str(port), "-no-browser"],
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
            )
            try:
                base_url = f"http://127.0.0.1:{port}"
                # Wait until server responds
                ready = False
                for _ in range(40):
                    try:
                        with urllib.request.urlopen(base_url + "/api/refrigerants", timeout=1.0) as resp:
                            if resp.status == 200:
                                ready = True
                                break
                    except Exception:
                        time.sleep(0.1)
                self.assertTrue(ready, "Live Studio server failed to start in time")

                # 2c. Headless Chrome live DOM + zero runtime JS errors on BOTH Light & Dark
                chrome_bin = shutil.which("google-chrome") or shutil.which("chromium")
                self.assertIsNotNone(chrome_bin, "Headless Chrome not found")
                for theme in ("light", "dark"):
                    cmd = [
                        chrome_bin,
                        "--headless=new",
                        "--no-sandbox",
                        "--disable-gpu",
                        "--enable-logging=stderr",
                        "--v=0",
                        "--virtual-time-budget=3500",
                        "--dump-dom",
                        f"{base_url}/?theme={theme}",
                    ]
                    res = subprocess.run(cmd, capture_output=True, text=True, timeout=35)
                    self.assertEqual(res.returncode, 0, f"Chrome failed on theme={theme}:\n{res.stderr}")
                    dom = res.stdout
                    # Verify theme attribute applied & 358 cities dynamically loaded by JS
                    self.assertIn(f'data-theme="{theme}"', dom, f"Theme {theme} not active in live DOM")
                    self.assertIn("apple-seg", dom)
                    opt_count = len(re.findall(r'<option value="\d+">', dom))
                    self.assertGreaterEqual(
                        opt_count,
                        350,
                        f"Expected >=350 cities populated into live DOM on theme={theme}, got {opt_count}",
                    )
                    # Assert ZERO uncaught JS exceptions in Chrome console log
                    for bad in ("Uncaught ", "TypeError:", "ReferenceError:", "SyntaxError:", "CONSOLE ERROR"):
                        self.assertNotIn(bad, res.stderr, f"Chrome JS error ({bad}) on theme={theme}:\n{res.stderr}")

                # 2d. Live HTTP /api/export/dxf (gb_id & ashrae) verified with ezdxf.readfile() + audit() == 0
                for coord in ("gb_id", "ashrae"):
                    payload = json.dumps(
                        {
                            "coord_mode": coord,
                            "alt": 500,
                            "show_comfort": True,
                            "show_dc": True,
                            "process_req": {
                                "process_type": "summer_1ret",
                                "t1": 33.5,
                                "rh1": 65,
                                "t2": 26,
                                "rh2": 55,
                                "q_total": 15000,
                            },
                        }
                    ).encode("utf-8")
                    req = urllib.request.Request(
                        base_url + "/api/export/dxf",
                        data=payload,
                        headers={"Content-Type": "application/json"},
                        method="POST",
                    )
                    with urllib.request.urlopen(req, timeout=10) as resp:
                        dxf_bytes = resp.read()
                    out_dxf = tmp_dir / f"live_studio_{coord}.dxf"
                    out_dxf.write_bytes(dxf_bytes)
                    doc = ezdxf.readfile(str(out_dxf))
                    aud = doc.audit()
                    self.assertEqual(
                        len(aud.errors),
                        0,
                        f"Live Studio DXF ({coord}) failed ezdxf.audit(): {aud.errors[:5]}",
                    )
                    self.assertGreater(len(list(doc.modelspace())), 150, f"Live Studio DXF ({coord}) too sparse")

                    # Also verify real LibreCAD opens & prints the live Studio R12 DXF cleanly!
                    librecad = shutil.which("librecad")
                    xvfb = shutil.which("xvfb-run")
                    if librecad and xvfb:
                        lc = subprocess.run(
                            [xvfb, "-a", librecad, "dxf2pdf", "-a", "-c", str(out_dxf)],
                            capture_output=True,
                            text=True,
                            timeout=45,
                        )
                        self.assertEqual(lc.returncode, 0, f"LibreCAD failed on live Studio {coord} DXF:\n{lc.stderr}")
                        pdf_out = out_dxf.with_suffix(".pdf")
                        self.assertTrue(pdf_out.exists() and pdf_out.read_bytes().startswith(b"%PDF-"))
                        self.assertGreater(pdf_out.stat().st_size, 4096)
            finally:
                proc.terminate()
                try:
                    proc.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    proc.kill()
                if proc.stdout:
                    proc.stdout.close()
                if proc.stderr:
                    proc.stderr.close()

    # ------------------------------------------------------------------
    # 2b. Live Hermes Desktop Hub + Headless Chrome E2E + OpenXML XLSX
    # ------------------------------------------------------------------
    def test_02b_hub_js_syntax_headless_chrome_and_live_xlsx_audit(self) -> None:
        import io
        import zipfile

        hub_html = (REPO_ROOT / "hub/static/index.html").read_text(encoding="utf-8")
        scripts = re.findall(r"<script[^>]*>(.*?)</script>", hub_html, re.S)
        self.assertGreater(len(scripts), 0, "Expected inline <script> in Hub index.html")
        node_bin = shutil.which("node")
        self.assertIsNotNone(node_bin, "node not found on PATH")

        rel_dir = _resolve_release_dir()
        cat_path = rel_dir / "HVACPro.bundle/Contents/library/block_catalog.json"

        with tempfile.TemporaryDirectory(prefix="hvac_v7_hub_e2e_") as tmpd:
            tmp_dir = pathlib.Path(tmpd)
            for idx, sc in enumerate(scripts):
                js_file = tmp_dir / f"hub_script_{idx}.js"
                js_file.write_text(sc, encoding="utf-8")
                chk = subprocess.run([node_bin, "--check", str(js_file)], capture_output=True, text=True)
                self.assertEqual(chk.returncode, 0, f"Hub JS syntax error:\n{chk.stderr}")

            hub_bin = tmp_dir / "hub_linux"
            bld = subprocess.run(
                ["go", "build", "-o", str(hub_bin), "."],
                cwd=str(REPO_ROOT / "hub"),
                capture_output=True,
                text=True,
            )
            self.assertEqual(bld.returncode, 0, f"Failed to build Linux hub:\n{bld.stderr}")

            port = _pick_free_port()
            env = os.environ.copy()
            env["HOME"] = str(tmp_dir)
            if cat_path.exists():
                env["GEEKLAB_BLOCK_CATALOG"] = str(cat_path)
            proc = subprocess.Popen(
                [str(hub_bin), "-port", str(port), "-no-window"],
                env=env,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
            )
            try:
                base_url = f"http://127.0.0.1:{port}"
                boot = None
                for _ in range(40):
                    try:
                        with urllib.request.urlopen(base_url + "/api/bootstrap", timeout=1.0) as resp:
                            if resp.status == 200:
                                boot = json.loads(resp.read().decode("utf-8"))
                                break
                    except Exception:
                        time.sleep(0.1)
                self.assertIsNotNone(boot, "Live Claude Code Hub server failed to start")
                self.assertEqual(len(boot["commands"]), 227)
                self.assertEqual(len(boot["mcp_tools"]), 14)
                self.assertGreaterEqual(len(boot["gb_codes"]), 6)
                if cat_path.exists():
                    self.assertGreaterEqual(boot["block_total"], 710)

                # Live v8.0 /api/expert/ask + /api/claude/chat dual-brain endpoints
                exp_req = urllib.request.Request(
                    base_url + "/api/expert/ask",
                    data=json.dumps({"topic": "防排烟风速", "question": "GB 51251 机械排烟金属风管最大风速是多少？"}).encode("utf-8"),
                    headers={"Content-Type": "application/json"},
                    method="POST",
                )
                with urllib.request.urlopen(exp_req, timeout=10) as resp:
                    exp_out = json.loads(resp.read().decode("utf-8"))
                self.assertTrue(exp_out.get("ok"))
                self.assertIn("GB 51251", exp_out["consultation"]["answer"])

                cc_req = urllib.request.Request(
                    base_url + "/api/claude/chat",
                    data=json.dumps({"prompt": "规划2800kW制冷机房并咨询专家生成原理图"}).encode("utf-8"),
                    headers={"Content-Type": "application/json"},
                    method="POST",
                )
                with urllib.request.urlopen(cc_req, timeout=15) as resp:
                    cc_out = json.loads(resp.read().decode("utf-8"))
                self.assertTrue(cc_out.get("ok"))
                self.assertGreaterEqual(len(cc_out.get("todos") or []), 2)
                self.assertGreaterEqual(len(cc_out.get("expert_consults") or []), 1)
                self.assertIn("<svg", cc_out.get("inline_svg", ""))

                # Live compiled binary `--mcp-server` JSON-RPC 2.0 stdio subprocess verification!
                mcp_input = (
                    '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}\n'
                    '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}\n'
                    '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"query_hvac_gb_codes","arguments":{"query":"GB 55015 冷机"}}}\n'
                )
                mcp_res = subprocess.run(
                    [str(hub_bin), "--mcp-server"],
                    input=mcp_input,
                    env=env,
                    capture_output=True,
                    text=True,
                    timeout=15,
                )
                self.assertEqual(mcp_res.returncode, 0, f"Hub --mcp-server failed:\n{mcp_res.stderr}")
                mcp_lines = [ln for ln in mcp_res.stdout.strip().splitlines() if ln.strip()]
                self.assertEqual(len(mcp_lines), 3, f"Expected 3 JSON-RPC responses, got {mcp_lines}")
                mcp_tools = json.loads(mcp_lines[1])["result"]["tools"]
                self.assertEqual(len(mcp_tools), 14)
                self.assertIn("GB 55015", mcp_lines[2])

                # Live OpenXML .xlsx generation with real =SUM() formula verification
                sheets = boot["calc_sheets"]
                self.assertGreaterEqual(len(sheets), 4)
                req = urllib.request.Request(
                    base_url + "/api/calc-sheets/export-xlsx",
                    data=json.dumps(sheets[0]).encode("utf-8"),
                    headers={"Content-Type": "application/json"},
                    method="POST",
                )
                with urllib.request.urlopen(req, timeout=10) as resp:
                    xlsx_raw = resp.read()
                with zipfile.ZipFile(io.BytesIO(xlsx_raw), "r") as zf:
                    names = set(zf.namelist())
                    self.assertIn("xl/worksheets/sheet1.xml", names)
                    self.assertIn("[Content_Types].xml", names)
                    sheet_xml = zf.read("xl/worksheets/sheet1.xml").decode("utf-8")
                    ET.fromstring(sheet_xml)
                    self.assertIn("<f>SUM(", sheet_xml, "Exported .xlsx missing live Excel =SUM() formula")

                # Headless Chrome DOM & zero JS console errors across Light, Dark, Blocks, Expert KB & Author tabs
                chrome_bin = shutil.which("google-chrome") or shutil.which("chromium")
                self.assertIsNotNone(chrome_bin, "Headless Chrome not found")
                checks = [
                    ("light", "/?theme=light", ['data-theme="light"', "227 项", "Claude Code"]),
                    ("dark", "/?theme=dark", ['data-theme="dark"', "227 项", "DeepSeek"]),
                    ("blocks", "/?theme=light&tab=blocks", ["开利", "<svg", "插入 CAD"]),
                    ("expert", "/?theme=light&tab=memory", ["DeepSeek 暖通专家", "GB 50736", "GB 55015"]),
                    ("author", "/?theme=light&tab=author", ["彭工", "author_wechat.jpg", "GitHub"]),
                ]
                for label, path_q, must_have in checks:
                    res = subprocess.run(
                        [
                            chrome_bin,
                            "--headless=new",
                            "--no-sandbox",
                            "--disable-gpu",
                            "--enable-logging=stderr",
                            "--v=0",
                            "--virtual-time-budget=3000",
                            "--dump-dom",
                            base_url + path_q,
                        ],
                        capture_output=True,
                        text=True,
                        timeout=35,
                    )
                    self.assertEqual(res.returncode, 0, f"Chrome failed on Hub {label}:\n{res.stderr}")
                    dom = res.stdout
                    for tok in must_have:
                        if label == "blocks" and not cat_path.exists() and tok == "开利":
                            continue
                        self.assertIn(tok, dom, f"Hub live DOM ({label}) missing expected token {tok!r}")
                    for bad in ("Uncaught ", "TypeError:", "ReferenceError:", "SyntaxError:", "CONSOLE ERROR"):
                        self.assertNotIn(bad, res.stderr, f"Hub Chrome JS error ({bad}) on {label}:\n{res.stderr}")
            finally:
                proc.terminate()
                try:
                    proc.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    proc.kill()
                if proc.stdout:
                    proc.stdout.close()
                if proc.stderr:
                    proc.stderr.close()

    # ------------------------------------------------------------------
    # 3. 7-Way 227-Command Cross-Registry Parity Audit (incl. Hermes Hub)
    # ------------------------------------------------------------------
    def test_03_six_way_227_command_parity_audit(self) -> None:
        # 1. LISP source definitions
        lisp_cmds: set[str] = set()
        for path in sorted(CORE_DIR.glob("*.lsp")) + [SRC_DIR / "HVACPro.lsp"]:
            for form in parse_all(path.read_text(encoding="utf-8")):
                if isinstance(form, list) and len(form) >= 2 and isinstance(form[0], Sym) and form[0].name == "DEFUN":
                    if form[1].name.startswith("C:"):
                        lisp_cmds.add(form[1].name[2:])
        core_227 = lisp_cmds - {"HVAC", "HVAIECHO"}
        self.assertEqual(len(core_227), 227, f"Expected exactly 227 cataloged commands, got {len(core_227)}")

        # 2. 02_settings.lsp catalog
        settings_txt = (CORE_DIR / "02_settings.lsp").read_text(encoding="utf-8")
        cat_cmds = {m.upper() for m in re.findall(r'\.\s*"([A-Z0-9]+)"\)', settings_txt)}
        self.assertEqual(cat_cmds, core_227, f"02_settings.lsp mismatch: diff={cat_cmds ^ core_227}")

        # 3. panel/catalog.go
        panel_txt = (REPO_ROOT / "panel/catalog.go").read_text(encoding="utf-8")
        panel_cmds = {m.upper() for m in re.findall(r'Code:\s*"([A-Za-z0-9_]+)"', panel_txt)}
        self.assertEqual(panel_cmds, core_227, f"panel/catalog.go mismatch: diff={panel_cmds ^ core_227}")

        # 4. hub/catalog_data.go (Hermes Desktop Hub)
        hub_txt = (REPO_ROOT / "hub/catalog_data.go").read_text(encoding="utf-8")
        hub_cmds = {m.upper() for m in re.findall(r'Code:\s*"([A-Za-z0-9_]+)"', hub_txt)}
        self.assertEqual(hub_cmds, core_227, f"hub/catalog_data.go mismatch: diff={hub_cmds ^ core_227}")

        # 5. HVACPro.mnu
        mnu_txt = (SRC_DIR / "menu/HVACPro.mnu").read_text(encoding="utf-8")
        mnu_cmds = {m.upper() for m in re.findall(r"\^C\^C([A-Za-z0-9_]+);", mnu_txt)}
        self.assertEqual(mnu_cmds - lisp_cmds, set(), f"Undefined commands in MNU: {mnu_cmds - lisp_cmds}")
        self.assertTrue(core_227.issubset(mnu_cmds), f"Missing commands in MNU: {core_227 - mnu_cmds}")

        # 6. PackageContents.xml
        xml_root = ET.parse(SRC_DIR / "bundle/PackageContents.xml").getroot()
        xml_cmds = {e.attrib["Global"].upper() for e in xml_root.findall(".//Command")}
        self.assertEqual(xml_cmds, lisp_cmds, f"PackageContents.xml mismatch: diff={xml_cmds ^ lisp_cmds}")

        # 7. docs/快捷键速查表.txt
        shortcut_txt = (REPO_ROOT / "docs/快捷键速查表.txt").read_text(encoding="utf-8")
        shortcut_tokens = {m.upper() for m in re.findall(r"\b([A-Z][A-Z0-9]{1,})\b", shortcut_txt)}
        missing_in_shortcut = core_227 - shortcut_tokens
        self.assertEqual(
            missing_in_shortcut,
            set(),
            f"Commands missing from docs/快捷键速查表.txt: {sorted(missing_in_shortcut)}",
        )

    # ------------------------------------------------------------------
    # 4. All-10-Module AutoLISP Functional Execution on Real DXF Samples
    # ------------------------------------------------------------------
    def test_04_module_01_underlay_diff_on_real_grandmall_drawings(self) -> None:
        """M1 建筑底图处理: Run 18_underlay_diff.lsp on real GrandMall M100 vs M101 DXF line geometry."""
        d1 = ezdxf.readfile(str(REAL_DXF_DIR / "08_开源实测商业综合体暖通施工图_GrandMall_M100_GF.dxf"))
        d2 = ezdxf.readfile(str(REAL_DXF_DIR / "09_开源实测商业综合体暖通一层平面_GrandMall_M101_L1.dxf"))

        def extract_line_sigs(doc, limit=60) -> list[str]:
            sigs = []
            for e in doc.modelspace().query("LINE"):
                p1, p2 = e.dxf.start, e.dxf.end
                expr = f"(hvac:diff-sig-line '({p1.x:.3f} {p1.y:.3f}) '({p2.x:.3f} {p2.y:.3f}) 10.0)"
                sigs.append(self.env.run(expr))
                if len(sigs) >= limit:
                    break
            return sigs

        s1 = extract_line_sigs(d1)
        s2 = extract_line_sigs(d2)
        self.assertGreater(len(s1), 15)
        self.assertGreater(len(s2), 15)
        # Feed extracted signatures into actual LISP hvac:diff-compare-sigs
        q1 = " ".join(f'"{x}"' for x in s1)
        q2 = " ".join(f'"{x}"' for x in s2)
        diff_res = self.env.run(f"(hvac:diff-compare-sigs '({q1}) '({q2}))")
        added, deleted, unchanged = diff_res[0] or [], diff_res[1] or [], diff_res[2]
        self.assertGreater(len(added) + len(deleted), 0, "Diff between M100 and M101 should detect architectural changes")
        # Identical self-comparison must yield 0 added & 0 deleted
        self_res = self.env.run(f"(hvac:diff-compare-sigs '({q1}) '({q1}))")
        self.assertFalse(self_res[0])
        self.assertFalse(self_res[1])
        self.assertEqual(self_res[2], len(s1))

    def test_05_module_02_and_03_drawing_and_text_algorithms(self) -> None:
        """M2 高效绘图 + M3 智能文字标注: duct offsets, coils, simplification, numbering, typo & EN/CN translation."""
        # M2: Duct offset, radiant floor heating spiral & snake coils, Douglas-Peucker simplification
        spiral = self.env.run("(hvac:gen-spiral-coil 0.0 0.0 4000.0 3000.0 200.0)")
        snake = self.env.run("(hvac:gen-snake-coil 0.0 0.0 4000.0 3000.0 200.0)")
        self.assertGreater(len(spiral), 15)
        self.assertGreater(len(snake), 15)
        dist = self.env.run("(hvac:pt-line-dist '(5.0 3.0) '(0.0 0.0) '(10.0 0.0))")
        self.assertAlmostEqual(dist, 3.0, places=4)
        simp = self.env.run("(hvac:simplify-poly-pts '((0.0 0.0) (50.0 0.5) (100.0 0.0) (100.0 100.0)) 5.0)")
        self.assertEqual(len(simp), 3, "Collinear middle vertex within tolerance should be simplified out")

        # M3: Elevation shift, reading-order sort, duplicate/gap tag audit, CN/EN HVAC translation, typo check
        self.assertEqual(self.env.run('(hvac:shift-elev-in-str "H+3.500m" 0.45)'), "H+3.950m")
        parsed = self.env.run('(hvac:parse-code-num "AHU-12")')
        self.assertEqual(parsed, DottedPair(car="AHU-", cdr=12))
        seq_chk = self.env.run("(hvac:seq-check-nums '(1 2 2 4 5))")
        # Returns ((dups) (gaps) min max)
        self.assertIn(2, seq_chk[0])
        self.assertIn(3, seq_chk[1])
        en = self.env.run('(hvac:translate-hvac-str "送风机" "CN2EN")')
        self.assertTrue(len(en) > 0 and en != "送风机")
        self.assertEqual(self.env.run('(hvac:str-title-case "chilled water pump")'), "Chilled Water Pump")

    def test_06_module_04_05_06_blocks_rooms_excel_on_real_dxf(self) -> None:
        """M4 图块库 + M5 房间识别(apartment.dxf) + M6 Excel CSV & XDATA联动."""
        # M4: Verify block index resolves every single real DXF AND hvac:ai-find-block-rel finds chillers/Daikin/DIN10628
        rel_dir = _resolve_release_dir()
        idx_file = rel_dir / "HVACPro.bundle/Contents/library/utf8/block_index.csv"
        if idx_file.exists():
            lines = [ln for ln in idx_file.read_text(encoding="utf-8").splitlines() if ln.strip()][1:]
            self.assertGreaterEqual(len(lines), 710)
            lib_root = rel_dir / "HVACPro.bundle/Contents/library"
            missing_files = []
            for ln in lines:
                cols = ln.split(",")
                if len(cols) >= 3:
                    p = lib_root / cols[2]
                    if not p.exists():
                        missing_files.append(cols[2])
            self.assertEqual(missing_files, [], f"block_index.csv has broken DXF paths: {missing_files[:5]}")

            # Actually execute LISP hvac:ai-find-block-rel against the real 712-block CSV index!
            root_str = (rel_dir / "HVACPro.bundle/Contents").as_posix() + "/"
            self.env.run(f'(setq *hvac-root* "{root_str}" *hvac-encoding* "utf8")')
            for kw in ("冷水机组", "冷却塔", "30rb", "toshiba", "titus", "daikin", "din10628"):
                found = self.env.run(f'(hvac:ai-find-block-rel "{kw}")')
                self.assertIsNotNone(found, f"hvac:ai-find-block-rel failed to locate keyword {kw!r}")
                self.assertTrue((lib_root / found).exists(), f"Resolved block path does not exist: {found}")

        # M5: Read REAL closed polylines from apartment.dxf and compute area via actual LISP hvac:poly-area
        apt = ezdxf.readfile(str(REAL_DXF_DIR / "02_开源实测公寓户型平面_GitHub_apartment.dxf"))
        closed_areas = []
        for pl in apt.modelspace().query("LWPOLYLINE"):
            if pl.closed and len(pl) >= 3:
                pts = " ".join(f"({p[0]:.3f} {p[1]:.3f})" for p in pl.get_points())
                a = self.env.run(f"(hvac:poly-area '({pts}))")
                if a and a > 0.1:
                    closed_areas.append(a)
        self.assertGreater(len(closed_areas), 0, "Expected closed room/zone polylines in apartment.dxf")

        # Room classification per GB 50736
        meeting = self.env.run('(hvac:room-classify "三层多功能会议室")')
        office = self.env.run('(hvac:room-classify "研发中心办公室01")')
        self.assertEqual(meeting[0], "会议室")
        self.assertAlmostEqual(meeting[1], 160.0)
        self.assertEqual(office[0], "办公室")
        self.assertAlmostEqual(office[1], 115.0)

        # M6: Real CSV roundtrip using actual LISP hvac:read-csv
        with tempfile.TemporaryDirectory(prefix="hvac_csv_") as tmpd:
            csv_p = pathlib.Path(tmpd) / "equip.csv"
            csv_p.write_text(
                "HANDLE,TAG,MODEL,FLOW_M3H,POWER_KW\nA10F,CH-1,离心式冷水机组,344.0,320.0\nA110,CP-1,冷冻水泵,180.0,30.0\n",
                encoding="utf-8",
            )
            rows = self.env.run(f'(hvac:read-csv "{csv_p.as_posix()}")')
            self.assertEqual(len(rows), 3)
            self.assertEqual(rows[1][1], "CH-1")
            self.assertEqual(rows[2][1], "CP-1")

    def test_07_module_07_08_09_10_calcs_audit_plot_and_deepseek_ai(self) -> None:
        """M7 专业计算 + M8 图纸校核 + M9 批量出图 + M10 AI与DeepSeek闭环."""
        # M7: Psychro 6-mode LISP solver, cleanroom ISO-7, seismic brace, acoustics, hangers, GSHP, smoke zone
        psy_base = _alist_to_dict(self.env.run('(hvac:psy-solve "TDB_RH" 26.0 50.0 101.325)'))
        self.assertAlmostEqual(psy_base["D"], 10.50, delta=0.25)
        psy_rt = _alist_to_dict(self.env.run(f'(hvac:psy-solve "TDB_TWB" 26.0 {psy_base["TWB"]:.4f} 101.325)'))
        self.assertAlmostEqual(psy_rt["RH"], 50.0, delta=0.8)

        # Cleanroom ISO Class 7 (idx 2 = ISO 7, 100 m2, 3m high, 10 people, FFU 1000 m3/h)
        cln = _alist_to_dict(self.env.run("(hvac:calc-cleanroom 2 100.0 3.0 10 1000.0)"))
        self.assertGreater(cln["QSUP"], 5000.0)
        # Seismic force (8 deg intensity, 150 kg duct -> F_KN per GB 50981)
        seis = _alist_to_dict(self.env.run('(hvac:calc-seismic-force 8 150.0 "DUCT")'))
        self.assertGreater(seis["F_KN"], 0.3)
        self.assertAlmostEqual(seis["ALPHAMAX"], 0.16, places=3)
        # Acoustic dB sum (60 dB + 60 dB = 63.01 dB)
        self.assertAlmostEqual(self.env.run("(hvac:db-sum '(60.0 60.0))"), 63.01, delta=0.05)
        # Pipe & duct hanger spacing + wall opening reservation + GSHP boreholes + smoke zone limit
        duct_h = self.env.run("(hvac:duct-hanger-spacing 800)")
        self.assertAlmostEqual(duct_h[0], 3.0, places=2)
        self.assertGreater(self.env.run("(hvac:pipe-hanger-spacing 100)"), 3.5)
        opening = self.env.run("(hvac:opening-size 800 400 30 T)")
        self.assertGreater(opening[0], 800)
        self.assertGreater(opening[1], 400)
        gshp = self.env.run("(hvac:calc-gshp-boreholes 500.0 420.0 45.0 100.0)")
        self.assertGreater(gshp[2], 100)  # borehole count
        smoke_lim = self.env.run("(hvac:smoke-zone-limit 4.5)")
        self.assertAlmostEqual(smoke_lim[0], 1000.0, places=1)
        self.assertAlmostEqual(smoke_lim[1], 36.0, places=1)
        # Energy saving ROI
        esav = _alist_to_dict(self.env.run("(hvac:calc-energy-saving 1000.0 4.2 5.8 1800.0 0.85 450000.0)"))
        self.assertGreater(esav["SAVEKWH"], 50000.0)
        self.assertGreater(esav["PAYBACK"], 0.5)

        # M8: Duplicate line & overlapping point audit helpers
        self.assertTrue(self.env.run("(hvac:line-same-p '(0 0) '(1000 0) '(1000.1 0.0) '(0.0 0.1) 1.0)"))
        self.assertIsNone(self.env.run("(hvac:line-same-p '(0 0) '(1000 0) '(0 500) '(1000 500) 1.0)"))

        # M9: Frame paper-size detection (ISO 216 standard & lengthened sheets) & filename sanitization
        self.assertEqual(self.env.run("(hvac:detect-paper-size 118900.0 84100.0)"), ["A0", 100])
        self.assertEqual(self.env.run("(hvac:detect-paper-size 84100.0 59400.0)"), ["A1", 100])
        self.assertEqual(self.env.run("(hvac:detect-paper-size 59400.0 42000.0)"), ["A2", 100])
        self.assertEqual(self.env.run("(hvac:detect-paper-size 42000.0 29700.0)"), ["A3", 100])
        self.assertEqual(self.env.run("(hvac:detect-paper-size 29700.0 21000.0)"), ["A4", 100])
        self.assertEqual(self.env.run("(hvac:detect-paper-size 105100.0 59400.0)"), ["A1", 100])  # A1+1/4
        self.assertEqual(self.env.run("(hvac:detect-paper-size 841.0 594.0)"), ["A1", 1])
        san = self.env.run('(hvac:sanitize-filename "KT-01:一层/空调*平面?")')
        for bad_ch in (":", "/", "*", "?"):
            self.assertNotIn(bad_ch, san)

        # M10: Offline AI natural-language router + DeepSeek JSON escaping + drawing primitives defined
        intent1 = self.env.run('(hvac:ai-parse-intent "帮我把当前图纸所有设备按从左到右重新编号")')
        self.assertEqual(intent1[0], "BHCP")
        intent2 = self.env.run('(hvac:ai-parse-intent "统计办公室面积并导出Excel")')
        self.assertEqual(intent2[0], "FJSB")
        esc = self.env.run(r'(hvac:json-esc "A\"B\\C")')
        self.assertEqual(esc, r'A\"B\\C')
        # Verify all 10 DeepSeek drawing primitives are loaded in the LISP environment
        for fn in (
            "HVAC:AI-LINE",
            "HVAC:AI-RECT",
            "HVAC:AI-CIRCLE",
            "HVAC:AI-POLY",
            "HVAC:AI-TEXT",
            "HVAC:AI-DUCT",
            "HVAC:AI-PIPE",
            "HVAC:AI-ROOM",
            "HVAC:AI-BLOCK",
            "HVAC:AI-INSERT-STUDIO-DXF",
        ):
            self.assertIn(fn, self.env.funcs, f"Missing DeepSeek CAD drawing primitive {fn}")

    # ------------------------------------------------------------------
    # 5. Real LibreCAD `dxf2pdf` CAD Engine Load & Print Verification
    # ------------------------------------------------------------------
    def test_08_real_librecad_opens_and_prints_blocks_and_studio_dxf(self) -> None:
        librecad = shutil.which("librecad")
        xvfb = shutil.which("xvfb-run")
        self.assertIsNotNone(librecad, "librecad not installed")
        self.assertIsNotNone(xvfb, "xvfb-run not installed")

        rel_dir = _resolve_release_dir()
        lib_dir = rel_dir / "HVACPro.bundle/Contents/library"
        sample_dxfs: list[tuple[str, pathlib.Path]] = []

        if lib_dir.exists():
            plant_dxfs = sorted((lib_dir / "blocks/plant").glob("*.dxf"))
            carrier_dxfs = sorted((lib_dir / "blocks/web_sourced").glob("*carrier*.dxf"))
            toshiba_dxfs = sorted((lib_dir / "blocks/web_sourced").glob("*toshiba*.dxf"))
            titus_dxfs = sorted((lib_dir / "blocks/web_sourced").glob("*titus*.dxf"))
            daikin_dxfs = sorted((lib_dir / "blocks/web_sourced").glob("*daikin*.dxf"))
            din_dxfs = sorted((lib_dir / "blocks/web_sourced").glob("*din10628*.dxf"))
            psychro_dxfs = sorted((lib_dir / "psychro_charts").glob("*.dxf"))
            if plant_dxfs:
                sample_dxfs.append(("plant_chiller", plant_dxfs[0]))
            if carrier_dxfs:
                sample_dxfs.append(("carrier_30rb_chiller", carrier_dxfs[0]))
            if toshiba_dxfs:
                sample_dxfs.append(("toshiba_carrier_vrf", toshiba_dxfs[0]))
            if titus_dxfs:
                sample_dxfs.append(("titus_vav_terminal", titus_dxfs[0]))
            if daikin_dxfs:
                sample_dxfs.append(("daikin_vrv", daikin_dxfs[0]))
            if din_dxfs:
                sample_dxfs.append(("din10628_iso", din_dxfs[0]))
            if psychro_dxfs:
                sample_dxfs.append(("psychro_r2000", psychro_dxfs[0]))
        else:
            sample_dxfs.append(("real_pump_room", REAL_DXF_DIR / "11_开源实测冷冻机房与水泵房平面_pump_room.dxf"))
            sample_dxfs.append(("real_hvac_air", REAL_DXF_DIR / "03_开源实测暖通风系统图_ConduitCAD_hvac_air.dxf"))

        with tempfile.TemporaryDirectory(prefix="hvac_librecad_") as tmpd:
            tmp_dir = pathlib.Path(tmpd)
            for tag, src_dxf in sample_dxfs:
                # Copy into isolated tmp_dir so LibreCAD writes <tag>.pdf inside tmp_dir without touching repo/release
                local_dxf = tmp_dir / f"{tag}.dxf"
                shutil.copy2(src_dxf, local_dxf)
                expected_pdf = tmp_dir / f"{tag}.pdf"
                res = subprocess.run(
                    [xvfb, "-a", librecad, "dxf2pdf", "-a", "-c", str(local_dxf)],
                    capture_output=True,
                    text=True,
                    timeout=45,
                )
                self.assertEqual(
                    res.returncode,
                    0,
                    f"LibreCAD dxf2pdf failed on {src_dxf.name}:\n{res.stdout}\n{res.stderr}",
                )
                self.assertTrue(expected_pdf.exists(), f"LibreCAD produced no PDF for {src_dxf.name}")
                raw = expected_pdf.read_bytes()
                self.assertTrue(raw.startswith(b"%PDF-"), f"LibreCAD output for {src_dxf.name} is not valid PDF")
                self.assertGreater(len(raw), 1024, f"LibreCAD PDF for {src_dxf.name} unexpectedly small ({len(raw)} B)")


if __name__ == "__main__":
    unittest.main()
