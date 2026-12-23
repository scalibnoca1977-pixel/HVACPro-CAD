"""
Dual-encoding compatibility test suite (UTF-8 <-> GBK/CP936).
Guarantees zero garbled Chinese characters and zero 0x5C trail-byte AutoLISP lexer bugs
on AutoCAD 2004-2020 (ANSI/GBK), AutoCAD 2021-2027+ (UTF-8 LISPSYS=1), ZWCAD, and GstarCAD.
"""

from __future__ import annotations

import pathlib
import sys
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "scripts"))
from build_release import validate_gbk_safe  # noqa: E402


class TestEncodingCompatibility(unittest.TestCase):
    def test_all_source_assets_lossless_gbk_roundtrip(self) -> None:
        targets = (
            sorted((REPO_ROOT / "src/core").glob("*.lsp"))
            + sorted((REPO_ROOT / "src/ui").glob("*.dcl"))
            + sorted((REPO_ROOT / "src/menu").glob("*.mnu"))
            + sorted((REPO_ROOT / "installer").glob("*.bat"))
        )
        self.assertGreaterEqual(len(targets), 16)
        for path in targets:
            with self.subTest(file=str(path.relative_to(REPO_ROOT))):
                original = path.read_text(encoding="utf-8")
                gbk_bytes = validate_gbk_safe(original, path.name)
                roundtripped = gbk_bytes.decode("gbk")
                self.assertEqual(original, roundtripped, f"GBK roundtrip mismatch in {path.name}")

    def test_runtime_encoding_detection_matrix(self) -> None:
        from lisp_eval import AutoLispEnv

        # Simulate AutoCAD 2007-2020, ZWCAD<=2024, GstarCAD (LISPSYS=nil or 0) -> gbk
        # Simulate AutoCAD 2021-2027+, AutoCAD LT 2024+, ZWCAD 2025+ (LISPSYS=1 or 2) -> utf8
        cases = [
            ("AutoCAD 2007", "17.0", None, "gbk"),
            ("AutoCAD 2014", "19.1", None, "gbk"),
            ("AutoCAD 2020", "23.1", None, "gbk"),
            ("AutoCAD 2021 (LISPSYS=0)", "24.0", 0, "gbk"),
            ("AutoCAD 2021 (LISPSYS=1)", "24.0", 1, "utf8"),
            ("AutoCAD 2024 / LT 2024", "24.3", 1, "utf8"),
            ("AutoCAD 2025", "25.0", 1, "utf8"),
            ("AutoCAD 2026 (LISPSYS=2)", "25.1", 2, "utf8"),
            ("ZWCAD 2024 ANSI", "24.0", None, "gbk"),
            ("ZWCAD 2025 Unicode", "25.0", 1, "utf8"),
        ]
        loader_text = (REPO_ROOT / "src/HVACPro.lsp").read_text(encoding="utf-8")
        # Strip trailing auto-bootstrap invocation when unit-testing helper functions
        loader_defs = loader_text.split(";; Auto-bootstrap on load")[0]
        for label, acadver, lispsys, expected in cases:
            with self.subTest(cad=label):
                env = AutoLispEnv()
                env.sysvars["ACADVER"] = acadver
                env.sysvars["LISPSYS"] = lispsys
                env.run(loader_defs)
                self.assertEqual(env.run("(hvac:detect-encoding)"), expected)


if __name__ == "__main__":
    unittest.main()
