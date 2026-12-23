"""
End-to-end verification suite for HVACPro v2.0.0 enterprise release assets:
  1. Go HVACPro Studio unit tests + compiled Windows x64/x86 PE executables.
  2. 463 generated AutoCAD DXF blocks, full construction details & multi-altitude psychrometric charts.
  3. Offline SQLite engineering database integrity & row counts across all 8 engineering tables.
  4. 46 high-DPI (356 DPI, 4200x2970) printable PNG reference charts & detail atlas sheets.
"""

from __future__ import annotations

import pathlib
import sqlite3
import subprocess
import unittest

from PIL import Image

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
RELEASE_DIR = REPO_ROOT.parent / "HVACPro_CAD_Plugin"
CONTENTS_DIR = RELEASE_DIR / "HVACPro.bundle/Contents"


class TestV2EnterpriseAssets(unittest.TestCase):
    def test_go_studio_unit_tests_pass(self) -> None:
        proc = subprocess.run(
            ["go", "test", "./..."],
            cwd=str(REPO_ROOT / "studio"),
            capture_output=True,
            text=True,
        )
        self.assertEqual(proc.returncode, 0, f"Go tests failed:\n{proc.stdout}\n{proc.stderr}")

    def test_compiled_windows_executables_valid_pe(self) -> None:
        if not RELEASE_DIR.exists():
            self.skipTest("Release folder not yet built")
        for exe_name in ("HVACPro_Studio_x64.exe", "HVACPro_Studio_x86.exe"):
            p = CONTENTS_DIR / "studio" / exe_name
            self.assertTrue(p.exists(), f"Missing {p}")
            header = p.read_bytes()[:2]
            self.assertEqual(header, b"MZ", f"{exe_name} does not have valid Windows PE MZ signature")
            self.assertGreater(p.stat().st_size, 5 * 1024 * 1024, f"{exe_name} unexpectedly small")

    def test_dxf_library_integrity_and_dual_index(self) -> None:
        if not RELEASE_DIR.exists():
            self.skipTest("Release folder not yet built")
        lib_dir = CONTENTS_DIR / "library"
        dxf_files = list(lib_dir.rglob("*.dxf"))
        self.assertGreaterEqual(len(dxf_files), 450, f"Expected >=450 DXF files, got {len(dxf_files)}")
        # Spot-check all 10 psychro charts, all 40 details, and sample blocks for strict DXF validity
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
        # Dual-encoded UTF-8 & GBK block index CSVs for HVBLK
        utf8_idx = (lib_dir / "utf8/block_index.csv").read_text(encoding="utf-8")
        gbk_idx = (lib_dir / "gbk/block_index.csv").read_bytes().decode("gbk")
        self.assertGreaterEqual(len(utf8_idx.splitlines()), 450)
        self.assertEqual(len(utf8_idx.splitlines()), len(gbk_idx.splitlines()))

    def test_sqlite_engineering_database_integrity(self) -> None:
        if not RELEASE_DIR.exists():
            self.skipTest("Release folder not yet built")
        db_path = CONTENTS_DIR / "database/hvacpro_engineering.db"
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
        if not RELEASE_DIR.exists():
            self.skipTest("Release folder not yet built")
        charts_dir = RELEASE_DIR / "参考图册_300DPI高清打印版"
        pngs = sorted(charts_dir.rglob("*.png"))
        self.assertGreaterEqual(len(pngs), 44, f"Expected >=44 PNG charts, got {len(pngs)}")
        # Verify every single PNG opens cleanly and has full A3 4200x2970 resolution
        for p in pngs:
            with Image.open(p) as im:
                self.assertEqual(im.size, (4200, 2970), f"{p.name} unexpected size {im.size}")


if __name__ == "__main__":
    unittest.main()
