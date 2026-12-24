"""
End-to-end verification suite for GeekLab 暖通社 CAD智能设计辅助插件 v4.0.0 release assets:
  1. Go Persistent Dockable Side Panel & AI Agent unit tests + Windows x64/x86 PE GUI executables.
  2. Go Psychrometric Workstation unit tests + compiled Windows x64/x86 PE executables.
  3. 463 generated AutoCAD DXF blocks, full construction details, multi-altitude psychro charts & user_blocks library.
  4. Offline SQLite engineering database integrity + dual UTF-8/GBK 358-city CSV files.
  5. 46 high-DPI (356 DPI, 4200x2970) printable PNG reference charts & detail atlas sheets.
  6. AutoCAD native CTRL+3 .xtp Tool Palette & Windows GBK batch launchers.
"""

from __future__ import annotations

import os
import pathlib
import sqlite3
import struct
import subprocess
import unittest
import xml.etree.ElementTree as ET

from PIL import Image

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent


def _resolve_release_dir() -> pathlib.Path:
    env_dir = os.environ.get("HVAC_RELEASE_DIR")
    if env_dir:
        return pathlib.Path(env_dir)
    v4_dir = REPO_ROOT.parent / "GeekLab暖通社_CAD智能设计辅助插件"
    if v4_dir.exists():
        return v4_dir
    v3_dir = REPO_ROOT.parent / "暖通设计院CAD插件"
    if v3_dir.exists():
        return v3_dir
    return REPO_ROOT.parent / "HVACPro_CAD_Plugin"


def _read_pe_subsystem(exe_path: pathlib.Path) -> int:
    data = exe_path.read_bytes()
    if data[:2] != b"MZ":
        raise AssertionError(f"{exe_path.name} missing MZ signature")
    pe_off = struct.unpack_from("<I", data, 0x3C)[0]
    if data[pe_off : pe_off + 4] != b"PE\x00\x00":
        raise AssertionError(f"{exe_path.name} missing PE\\0\\0 signature")
    return struct.unpack_from("<H", data, pe_off + 24 + 68)[0]


class TestV2EnterpriseAssets(unittest.TestCase):
    def test_go_panel_unit_tests_pass(self) -> None:
        proc = subprocess.run(
            ["go", "test", "-v", "./..."],
            cwd=str(REPO_ROOT / "panel"),
            capture_output=True,
            text=True,
        )
        self.assertEqual(proc.returncode, 0, f"Go panel tests failed:\n{proc.stdout}\n{proc.stderr}")

    def test_go_studio_unit_tests_pass(self) -> None:
        proc = subprocess.run(
            ["go", "test", "-v", "./..."],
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
            self.assertGreater(p.stat().st_size, 5 * 1024 * 1024, f"{exe_name} unexpectedly small")

        if (contents / "panel").exists():
            for exe_name in ("HVACDockPanel_x64.exe", "HVACDockPanel_x86.exe"):
                p = contents / "panel" / exe_name
                self.assertTrue(p.exists(), f"Missing {p}")
                subsys = _read_pe_subsystem(p)
                self.assertEqual(subsys, 2, f"{exe_name} expected WINDOWS_GUI subsystem (2), got {subsys}")
                self.assertGreater(p.stat().st_size, 1 * 1024 * 1024, f"{exe_name} unexpectedly small")

    def test_v3_palette_launchers_and_dual_cities_csv(self) -> None:
        rel_dir = _resolve_release_dir()
        if not rel_dir.exists():
            self.skipTest("Release folder not yet built")
        contents = rel_dir / "HVACPro.bundle/Contents"
        if not (contents / "panel").exists():
            self.skipTest("Legacy release folder detected")

        xtp = rel_dir / "GeekLab暖通社_工具选项板.xtp"
        if not xtp.exists():
            xtp = rel_dir / "暖通设计院CAD插件_工具选项板.xtp"
        self.assertTrue(xtp.exists(), f"Missing XTP palette in {rel_dir}")
        self.assertEqual(ET.parse(xtp).getroot().tag, "ToolPalette")

        panel_bat = rel_dir / "启动侧边拖窗面板.bat"
        self.assertTrue(panel_bat.exists(), f"Missing {panel_bat}")
        panel_bat.read_bytes().decode("gbk")

        user_blk_readme = contents / "library/user_blocks/README.txt"
        if (rel_dir / "GeekLab暖通社_工具选项板.xtp").exists():
            self.assertTrue(user_blk_readme.exists(), f"Missing {user_blk_readme}")

        utf8_c = (contents / "database/utf8/cities_358.csv").read_text(encoding="utf-8")
        gbk_c = (contents / "database/gbk/cities_358.csv").read_bytes().decode("gbk")
        self.assertGreaterEqual(len(utf8_c.splitlines()), 358)
        self.assertEqual(len(utf8_c.splitlines()), len(gbk_c.splitlines()))

    def test_dxf_library_integrity_and_dual_index(self) -> None:
        rel_dir = _resolve_release_dir()
        if not rel_dir.exists():
            self.skipTest("Release folder not yet built")
        lib_dir = rel_dir / "HVACPro.bundle/Contents/library"
        dxf_files = list(lib_dir.rglob("*.dxf"))
        self.assertGreaterEqual(len(dxf_files), 450, f"Expected >=450 DXF files, got {len(dxf_files)}")
        to_check = (
            list((lib_dir / "psychro_charts").glob("*.dxf"))
            + list((lib_dir / "details").glob("*.dxf"))
            + sorted((lib_dir / "blocks").rglob("*.dxf"))[:50]
        )
        for dxf in to_check:
            txt = dxf.read_text(encoding="ascii")
            self.assertIn("HEADER", txt, f"{dxf.name} missing HEADER")
            self.assertIn("ENTITIES", txt, f"{dxf.name} missing ENTITIES")
            self.assertTrue(txt.endswith("EOF\n"), f"{dxf.name} missing EOF terminator")
        utf8_idx = (lib_dir / "utf8/block_index.csv").read_text(encoding="utf-8")
        gbk_idx = (lib_dir / "gbk/block_index.csv").read_bytes().decode("gbk")
        self.assertGreaterEqual(len(utf8_idx.splitlines()), 450)
        self.assertEqual(len(utf8_idx.splitlines()), len(gbk_idx.splitlines()))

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

    def test_high_dpi_reference_charts_valid(self) -> None:
        rel_dir = _resolve_release_dir()
        if not rel_dir.exists():
            self.skipTest("Release folder not yet built")
        charts_dir = rel_dir / "参考图册_300DPI高清打印版"
        if not charts_dir.exists():
            self.skipTest("Reference charts skipped in fast build")
        pngs = sorted(charts_dir.rglob("*.png"))
        self.assertGreaterEqual(len(pngs), 44, f"Expected >=44 PNG charts, got {len(pngs)}")
        for p in pngs:
            with Image.open(p) as im:
                self.assertEqual(im.size, (4200, 2970), f"{p.name} unexpected size {im.size}")


if __name__ == "__main__":
    unittest.main()
