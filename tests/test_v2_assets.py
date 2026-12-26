"""
End-to-end verification suite for GeekLab 暖通社 CAD智能设计辅助插件 v5.0.0 release assets:
  1. Go Anti-Freeze Monochrome Dockable Side Panel & AI Agent unit tests + Windows x64/x86 PE GUI executables.
  2. Go Monochrome Psychrometric Workstation unit tests + compiled Windows x64/x86 PE executables.
  3. 463 generated AutoCAD DXF blocks, full construction details, multi-altitude psychro charts & user_blocks library.
  4. Offline SQLite engineering database integrity + dual UTF-8/GBK 358-city CSV files.
  5. 28 genuine international authoritative reference charts & manuals (PDF/SVG/PNG) in `专业参考图纸与权威图集/`.
  6. 8 real open-source CAD test `.dxf` drawings + 3 measured CSV outputs in `实测CAD图纸样本/`.
  7. 6 valid 720p H.264 MP4 video tutorials in `视频教程/`.
  8. Formal multi-page A4 `使用说明书_专业完整版.pdf` + monochrome `使用说明书_离线网页版.html` (zero blue fills).
"""

from __future__ import annotations

import os
import pathlib
import re
import sqlite3
import struct
import subprocess
import unittest
import xml.etree.ElementTree as ET

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent


def _resolve_release_dir() -> pathlib.Path:
    env_dir = os.environ.get("HVAC_RELEASE_DIR")
    if env_dir:
        return pathlib.Path(env_dir)
    v5_dir = REPO_ROOT.parent / "GeekLab暖通社_CAD智能设计辅助插件"
    if v5_dir.exists():
        return v5_dir
    return REPO_ROOT.parent / "HVACPro_CAD_Plugin"


def _read_pe_subsystem(exe_path: pathlib.Path) -> int:
    data = exe_path.read_bytes()
    if data[:2] != b"MZ":
        raise AssertionError(f"{exe_path.name} missing MZ signature")
    pe_off = struct.unpack_from("<I", data, 0x3C)[0]
    if data[pe_off : pe_off + 4] != b"PE\x00\x00":
        raise AssertionError(f"{exe_path.name} missing PE\\0\\0 signature")
    return struct.unpack_from("<H", data, pe_off + 24 + 68)[0]


class TestV6EnterpriseAssets(unittest.TestCase):
    def test_go_panel_unit_tests_pass(self) -> None:
        proc = subprocess.run(
            ["go", "test", "-count=1", "-v", "./..."],
            cwd=str(REPO_ROOT / "panel"),
            capture_output=True,
            text=True,
        )
        self.assertEqual(proc.returncode, 0, f"Go panel tests failed:\n{proc.stdout}\n{proc.stderr}")

    def test_go_hub_unit_tests_pass(self) -> None:
        proc = subprocess.run(
            ["go", "test", "-count=1", "-v", "./..."],
            cwd=str(REPO_ROOT / "hub"),
            capture_output=True,
            text=True,
        )
        self.assertEqual(proc.returncode, 0, f"Go hub tests failed:\n{proc.stdout}\n{proc.stderr}")

    def test_go_studio_unit_tests_pass(self) -> None:
        proc = subprocess.run(
            ["go", "test", "-count=1", "-v", "./..."],
            cwd=str(REPO_ROOT / "studio"),
            capture_output=True,
            text=True,
        )
        self.assertEqual(proc.returncode, 0, f"Go studio tests failed:\n{proc.stdout}\n{proc.stderr}")

    def test_compiled_windows_executables_valid_pe(self) -> None:
        rel_dir = _resolve_release_dir()
        if not rel_dir.exists():
            self.skipTest("Release folder not yet built")
        contents = rel_dir / "HVACPro.bundle/Contents"
        for exe_name in ("HVACPro_Studio_x64.exe", "HVACPro_Studio_x86.exe"):
            p = contents / "studio" / exe_name
            self.assertTrue(p.exists(), f"Missing {p}")
            self.assertEqual(p.read_bytes()[:2], b"MZ", f"{exe_name} invalid PE header")
            self.assertGreater(p.stat().st_size, 4 * 1024 * 1024, f"{exe_name} unexpectedly small")

        for exe_name in ("HVACDockPanel_x64.exe", "HVACDockPanel_x86.exe"):
            p = contents / "panel" / exe_name
            self.assertTrue(p.exists(), f"Missing {p}")
            subsys = _read_pe_subsystem(p)
            self.assertEqual(subsys, 2, f"{exe_name} expected WINDOWS_GUI subsystem (2), got {subsys}")
            self.assertGreater(p.stat().st_size, 4 * 1024 * 1024, f"{exe_name} unexpectedly small")

        for p in (
            contents / "hub" / "GeekLab_HVAC_Hub_x64.exe",
            contents / "hub" / "GeekLab_HVAC_Hub_x86.exe",
            rel_dir / "启动GeekLab暖通社_ClaudeCode桌面中心.exe",
        ):
            self.assertTrue(p.exists(), f"Missing Claude Code Desktop Hub binary: {p}")
            subsys = _read_pe_subsystem(p)
            self.assertEqual(subsys, 2, f"{p.name} expected WINDOWS_GUI subsystem (2), got {subsys}")
            self.assertGreater(p.stat().st_size, 5 * 1024 * 1024, f"{p.name} unexpectedly small")

        for cc_file in (
            rel_dir / "CLAUDE.md",
            rel_dir / ".mcp.json",
            rel_dir / ".claude/settings.json",
            rel_dir / ".claude/skills/hvac-cad-engineer/SKILL.md",
        ):
            self.assertTrue(cc_file.exists(), f"Missing bundled Claude Code workspace file: {cc_file}")

        qr_p = rel_dir / "作者彭工微信二维码.jpg"
        self.assertTrue(qr_p.exists(), f"Missing author WeChat QR in release root: {qr_p}")
        self.assertTrue(qr_p.read_bytes().startswith(b"\xff\xd8\xff"), "Author QR is not a valid JPEG")

    def test_v6_palette_launchers_and_dual_cities_csv(self) -> None:
        rel_dir = _resolve_release_dir()
        if not rel_dir.exists():
            self.skipTest("Release folder not yet built")
        contents = rel_dir / "HVACPro.bundle/Contents"

        xtp = rel_dir / "GeekLab暖通社_工具选项板.xtp"
        self.assertTrue(xtp.exists(), f"Missing XTP palette in {rel_dir}")
        self.assertEqual(ET.parse(xtp).getroot().tag, "ToolPalette")

        for bat_name in ("一键安装.bat", "一键卸载.bat", "启动侧边拖窗面板.bat", "启动暖通焓湿图与计算工作站.bat"):
            bat_p = rel_dir / bat_name
            self.assertTrue(bat_p.exists(), f"Missing {bat_p}")
            bat_p.read_bytes().decode("gbk")

        self.assertTrue((contents / "library/user_blocks/README.txt").exists())

        utf8_c = (contents / "database/utf8/cities_358.csv").read_text(encoding="utf-8")
        gbk_c = (contents / "database/gbk/cities_358.csv").read_bytes().decode("gbk")
        self.assertGreaterEqual(len(utf8_c.splitlines()), 358)
        self.assertEqual(len(utf8_c.splitlines()), len(gbk_c.splitlines()))

    def test_dxf_library_integrity_and_dual_index(self) -> None:
        import json as _json
        import ezdxf

        rel_dir = _resolve_release_dir()
        if not rel_dir.exists():
            self.skipTest("Release folder not yet built")
        lib_dir = rel_dir / "HVACPro.bundle/Contents/library"
        dxf_files = sorted(lib_dir.rglob("*.dxf"))
        self.assertGreaterEqual(len(dxf_files), 710, f"Expected >=710 R2000 DXF files, got {len(dxf_files)}")
        # Audit ALL plant blocks, ALL official manufacturer/web_sourced blocks (Carrier/Toshiba/Titus/Daikin/DIN10628), ALL psychro_charts, ALL details!
        to_audit = (
            list((lib_dir / "blocks/plant").glob("*.dxf"))
            + list((lib_dir / "blocks/web_sourced").glob("*.dxf"))
            + list((lib_dir / "psychro_charts").glob("*.dxf"))
            + list((lib_dir / "details").glob("*.dxf"))
            + sorted((lib_dir / "blocks").rglob("*.dxf"))[:60]
        )
        seen = set()
        for dxf in to_audit:
            if dxf in seen:
                continue
            seen.add(dxf)
            doc = ezdxf.readfile(str(dxf))
            aud = doc.audit()
            self.assertEqual(len(aud.errors), 0, f"{dxf.name} failed ezdxf audit: {aud.errors[:3]}")
            for lyr in doc.layers:
                lt = lyr.dxf.linetype
                self.assertIn(lt, doc.linetypes, f"{dxf.name}: layer {lyr.dxf.name} uses undefined linetype {lt}")

        utf8_idx = (lib_dir / "utf8/block_index.csv").read_text(encoding="utf-8")
        gbk_idx = (lib_dir / "gbk/block_index.csv").read_bytes().decode("gbk")
        self.assertGreaterEqual(len(utf8_idx.splitlines()), 710)
        self.assertEqual(len(utf8_idx.splitlines()), len(gbk_idx.splitlines()))

        cat_p = lib_dir / "block_catalog.json"
        self.assertTrue(cat_p.exists(), f"Missing visual SVG block catalog: {cat_p}")
        cat_items = _json.loads(cat_p.read_text(encoding="utf-8"))
        self.assertGreaterEqual(len(cat_items), 710)
        svg_ok = sum(1 for it in cat_items if "<svg" in it.get("svg", ""))
        self.assertEqual(svg_ok, len(cat_items), f"Some block_catalog entries missing SVG previews: {svg_ok}/{len(cat_items)}")
        mfg_cnt = sum(1 for it in cat_items if it.get("is_mfg"))
        self.assertGreaterEqual(mfg_cnt, 180, f"Expected >=180 real manufacturer/std blocks, got {mfg_cnt}")

    def test_sqlite_engineering_database_integrity(self) -> None:
        rel_dir = _resolve_release_dir()
        if not rel_dir.exists():
            self.skipTest("Release folder not yet built")
        db_path = rel_dir / "HVACPro.bundle/Contents/database/hvacpro_engineering.db"
        self.assertTrue(db_path.exists(), f"Missing SQLite DB: {db_path}")
        conn = sqlite3.connect(str(db_path))
        cur = conn.cursor()
        self.assertEqual(cur.execute("PRAGMA integrity_check").fetchone()[0], "ok")
        expected_mins = {
            "cities_gb50736": 350,
            "cities_hourly_design": 16000,
            "thermal_materials_gb50176": 1000,
            "refrigerant_tables": 2500,
            "psychro_lookup_tables": 25000,
            "equipment_catalog": 2000,
            "local_resistance_zeta": 300,
            "gb_code_clauses": 200,
        }
        for tbl, min_rows in expected_mins.items():
            cnt = cur.execute(f"SELECT COUNT(*) FROM {tbl}").fetchone()[0]
            self.assertGreaterEqual(cnt, min_rows, f"Table {tbl} has {cnt} rows, expected >={min_rows}")
        conn.close()

    def test_v6_authoritative_charts_real_dxf_videos_and_academic_manuals(self) -> None:
        rel_dir = _resolve_release_dir()
        if not rel_dir.exists():
            self.skipTest("Release folder not yet built")

        # 1. Authoritative international reference charts (28 PDFs/SVGs/PNGs, >15 MB)
        charts_dir = rel_dir / "专业参考图纸与权威图集"
        self.assertTrue(charts_dir.exists(), f"Missing authoritative charts dir: {charts_dir}")
        chart_files = [p for p in charts_dir.rglob("*") if p.is_file() and p.suffix.lower() in (".pdf", ".svg", ".png")]
        self.assertGreaterEqual(len(chart_files), 28, f"Expected >=28 authoritative charts, got {len(chart_files)}")
        total_chart_mb = sum(p.stat().st_size for p in chart_files) / (1024 * 1024)
        self.assertGreater(total_chart_mb, 15.0, f"Authoritative charts unexpectedly small: {total_chart_mb:.2f} MB")
        for p in chart_files:
            hdr = p.read_bytes()[:16]
            if p.suffix.lower() == ".pdf":
                self.assertTrue(hdr.startswith(b"%PDF-"), f"Invalid PDF header: {p.name}")

        # 2. 12 Real open-source CAD test drawings (.dxf) + measured CSV outputs
        sample_dir = rel_dir / "实测CAD图纸样本"
        self.assertTrue(sample_dir.exists(), f"Missing real CAD sample dir: {sample_dir}")
        self.assertGreaterEqual(len(list(sample_dir.glob("*.dxf"))), 12)
        self.assertGreaterEqual(len(list(sample_dir.glob("*.csv"))), 3)

        # 3. Tutorial videos: omitted by default in lean v6.1.0 release unless built with --include-videos
        vid_dir = rel_dir / "视频教程"
        videos_included = vid_dir.exists()
        if videos_included:
            mp4s = sorted(vid_dir.glob("*.mp4"))
            self.assertEqual(len(mp4s), 6, f"Expected 6 MP4 tutorials when included, got {len(mp4s)}")
            for m in mp4s:
                self.assertIn(b"ftyp", m.read_bytes()[:32], f"Invalid MP4 header: {m.name}")
                self.assertGreater(m.stat().st_size, 300 * 1024, f"MP4 unexpectedly small: {m.name}")

        # 4. Apple HIG Offline HTML Manual + Academic-Paper A4 PDF Manual
        html_p = rel_dir / "使用说明书_离线网页版.html"
        pdf_p = rel_dir / "使用说明书_专业完整版.pdf"
        self.assertTrue(html_p.exists(), "Missing offline HTML manual")
        self.assertTrue(pdf_p.exists(), "Missing formal PDF manual")

        html_txt = html_p.read_text(encoding="utf-8")
        if videos_included:
            self.assertIn("<video controls", html_txt)
        else:
            self.assertNotIn("<video", html_txt, "Lean release without videos must not render <video> tags")
        for tok in ("Apple HIG", "--accent-fill", "--bg-grouped", "backdrop-filter", "DSDRAW", "Claude Code", "DeepSeek", "MCP", "彭工", "712", "hub_v8_light.png", "hub_v8_expert.png", "hub_v8_blocks.png", "studio_v6_light.png"):
            self.assertIn(tok, html_txt, f"Apple HIG offline HTML manual missing token {tok!r}")
        self.assertNotIn("#0284c7", html_txt, "Legacy tech-blue fill leaked into HTML manual")

        self.assertTrue(pdf_p.read_bytes().startswith(b"%PDF-"))
        self.assertGreater(pdf_p.stat().st_size, 2 * 1024 * 1024, "Academic PDF manual unexpectedly small")
        info = subprocess.check_output(["pdfinfo", str(pdf_p)], text=True)
        m_pg = re.search(r"Pages:\s*(\d+)", info)
        self.assertIsNotNone(m_pg)
        self.assertGreaterEqual(int(m_pg.group(1)), 20, f"Academic PDF manual too short: {m_pg.group(1)} pages")


if __name__ == "__main__":
    unittest.main()
