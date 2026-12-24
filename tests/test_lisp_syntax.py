"""
Static analysis & syntax verification suite for all HVACPro AutoLISP files.
Checks:
  1. Strict balanced parentheses, strings, comments across all .lsp files.
  2. Pure 7-bit ASCII compliance for entry loaders (HVACPro.lsp, Install_HVACPro.lsp).
  3. Zero ActiveX/COM/VisualLISP dependencies (guarantees AutoCAD 2004-2027+,
     AutoCAD LT 2024+, ZWCAD, GstarCAD, BricsCAD compatibility).
  4. Zero duplicate defun symbol collisions across all core modules.
  5. Complete command registration alignment across source, HV catalog, MNU menu, and PackageContents.xml.
"""

from __future__ import annotations

import pathlib
import re
import unittest
import xml.etree.ElementTree as ET

from lisp_eval import Sym, parse_all

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC_DIR = REPO_ROOT / "src"

FORBIDDEN_VL_CALLS = (
    "vl-load-com",
    "vlax-",
    "vla-",
    "vlr-",
    "vl-remove-if",
    "vl-position",
    "vl-sort",
    "vl-string-",
    "vl-directory-files",
    "vl-file-",
    "vl-filename-",
    "vl-princ-to-string",
)


class TestLispSyntaxAndCompatibility(unittest.TestCase):
    def _all_lsp_files(self) -> list[pathlib.Path]:
        files = [SRC_DIR / "HVACPro.lsp", SRC_DIR / "Install_HVACPro.lsp"]
        files.extend(sorted((SRC_DIR / "core").glob("*.lsp")))
        return files

    def test_all_lsp_parse_cleanly(self) -> None:
        files = self._all_lsp_files()
        self.assertGreaterEqual(len(files), 15)
        for path in files:
            with self.subTest(file=path.name):
                text = path.read_text(encoding="utf-8")
                forms = parse_all(text)
                self.assertGreater(len(forms), 0, f"{path.name} parsed to 0 expressions")

    def test_loaders_are_pure_ascii(self) -> None:
        for rel in ("HVACPro.lsp", "Install_HVACPro.lsp"):
            path = SRC_DIR / rel
            text = path.read_text(encoding="utf-8")
            try:
                text.encode("ascii")
            except UnicodeEncodeError as exc:
                self.fail(f"{rel} contains non-ASCII character at offset {exc.start}: {text[exc.start]!r}")

    def test_zero_activex_or_forbidden_vl_calls(self) -> None:
        for path in self._all_lsp_files():
            text = path.read_text(encoding="utf-8")
            # Strip comments before scanning code symbols
            code_lines = [line.split(";", 1)[0].lower() for line in text.splitlines()]
            code_only = "\n".join(code_lines)
            for bad in FORBIDDEN_VL_CALLS:
                self.assertNotIn(
                    bad,
                    code_only,
                    f"{path.name} uses non-universal symbol '{bad}' (breaks AutoCAD LT / legacy CAD)",
                )

    def test_no_duplicate_defun_names(self) -> None:
        seen: dict[str, str] = {}
        for path in sorted((SRC_DIR / "core").glob("*.lsp")) + [SRC_DIR / "HVACPro.lsp"]:
            forms = parse_all(path.read_text(encoding="utf-8"))
            for form in forms:
                if isinstance(form, list) and len(form) >= 2 and isinstance(form[0], Sym) and form[0].name == "DEFUN":
                    fn_name = form[1].name
                    if fn_name in seen:
                        self.fail(f"Duplicate defun {fn_name} in {path.name} and {seen[fn_name]}")
                    seen[fn_name] = path.name
        commands = sorted(k[2:] for k in seen if k.startswith("C:"))
        self.assertGreaterEqual(len(commands), 183, f"Expected >=183 CAD commands, got {len(commands)}")

    def test_no_nested_defuns(self) -> None:
        def scan_nested(expr: object, fname: str, depth: int) -> None:
            if isinstance(expr, list) and expr:
                if isinstance(expr[0], Sym) and expr[0].name == "DEFUN":
                    if depth > 0:
                        self.fail(f"Nested defun {expr[1]} found inside {fname} (unsafe on ZWCAD/GstarCAD)")
                    for sub in expr[3:]:
                        scan_nested(sub, fname, depth + 1)
                else:
                    for sub in expr:
                        scan_nested(sub, fname, depth)

        for path in self._all_lsp_files():
            for form in parse_all(path.read_text(encoding="utf-8")):
                scan_nested(form, path.name, 0)

    def test_all_registered_commands_exist(self) -> None:
        defined_cmds: set[str] = set()
        for path in sorted((SRC_DIR / "core").glob("*.lsp")) + [SRC_DIR / "HVACPro.lsp"]:
            for form in parse_all(path.read_text(encoding="utf-8")):
                if isinstance(form, list) and len(form) >= 2 and isinstance(form[0], Sym) and form[0].name == "DEFUN":
                    if form[1].name.startswith("C:"):
                        defined_cmds.add(form[1].name[2:])

        # 1. Check PackageContents.xml commands all exist in LISP
        tree = ET.parse(SRC_DIR / "bundle/PackageContents.xml")
        xml_cmds = {elem.attrib["Global"].upper() for elem in tree.findall(".//Command")}
        missing_in_lisp = xml_cmds - defined_cmds
        self.assertEqual(missing_in_lisp, set(), f"Commands in PackageContents.xml not defined: {missing_in_lisp}")
        missing_in_xml = defined_cmds - xml_cmds
        self.assertEqual(missing_in_xml, set(), f"Defined commands missing from PackageContents.xml: {missing_in_xml}")

        # 2. Check HVACPro.mnu commands all exist in LISP
        mnu_text = (SRC_DIR / "menu/HVACPro.mnu").read_text(encoding="utf-8")
        mnu_cmds = {m.upper() for m in re.findall(r"\^C\^C([A-Za-z0-9_]+);", mnu_text)}
        self.assertGreaterEqual(len(mnu_cmds), 227)
        self.assertEqual(mnu_cmds - defined_cmds, set(), f"Undefined commands in MNU: {mnu_cmds - defined_cmds}")

        # 3. Check *hvac-cmd-catalog* in 02_settings.lsp commands all exist in LISP
        settings_text = (SRC_DIR / "core/02_settings.lsp").read_text(encoding="utf-8")
        cat_cmds = {m.upper() for m in re.findall(r'\.\s*"([A-Z0-9]+)"\)', settings_text)}
        self.assertGreaterEqual(len(cat_cmds), 227)
        self.assertEqual(cat_cmds - defined_cmds, set(), f"Undefined commands in HV catalog: {cat_cmds - defined_cmds}")

        # 4. Check persistent dockable side panel catalog parity (panel/catalog.go)
        panel_text = (REPO_ROOT / "panel/catalog.go").read_text(encoding="utf-8")
        panel_cmds = {m.upper() for m in re.findall(r'Code:\s*"([A-Za-z0-9_]+)"', panel_text)}
        self.assertEqual(len(panel_cmds), 227, f"Expected 227 unique panel commands, got {len(panel_cmds)}")
        self.assertEqual(panel_cmds - defined_cmds, set(), f"Undefined commands in panel/catalog.go: {panel_cmds - defined_cmds}")
        expected_non_alias = defined_cmds - {"HVAC", "HVAIECHO"}
        self.assertEqual(expected_non_alias - panel_cmds, set(), f"Defined commands missing from panel/catalog.go: {expected_non_alias - panel_cmds}")

        # 5. Check AutoCAD Tool Palette (.xtp) macros all exist in LISP
        xtp_text = (SRC_DIR / "menu/HVACDesignInstitute.xtp").read_text(encoding="utf-8")
        xtp_cmds = {m.upper() for m in re.findall(r"\^C\^C([A-Za-z0-9_]+);", xtp_text)}
        self.assertGreaterEqual(len(xtp_cmds), 65)
        self.assertEqual(xtp_cmds - defined_cmds, set(), f"Undefined commands in XTP palette: {xtp_cmds - defined_cmds}")


if __name__ == "__main__":
    unittest.main()
