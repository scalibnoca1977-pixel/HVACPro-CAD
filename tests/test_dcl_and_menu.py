"""
Verification suite for DCL dialog definitions, MNU menu structure, and PackageContents.xml.
Ensures every dialog name and every tile key used in AutoLISP actually exists in hvacpro.dcl.
"""

from __future__ import annotations

import pathlib
import re
import unittest
import xml.etree.ElementTree as ET

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC_DIR = REPO_ROOT / "src"


def parse_dcl_dialogs(dcl_text: str) -> dict[str, set[str]]:
    # Remove // comments
    cleaned = "\n".join(line.split("//", 1)[0] for line in dcl_text.splitlines())
    dialogs: dict[str, set[str]] = {}
    i = 0
    n = len(cleaned)
    pattern = re.compile(r"([A-Za-z0-9_]+)\s*:\s*dialog\s*\{")
    while True:
        m = pattern.search(cleaned, i)
        if not m:
            break
        dlg_name = m.group(1)
        depth = 1
        j = m.end()
        while j < n and depth > 0:
            if cleaned[j] == "{":
                depth += 1
            elif cleaned[j] == "}":
                depth -= 1
            j += 1
        if depth != 0:
            raise AssertionError(f"Unbalanced braces in DCL dialog {dlg_name}")
        body = cleaned[m.end() : j - 1]
        keys = set(re.findall(r'key\s*=\s*"([^"]+)"', body))
        if "ok_cancel;" in body:
            keys.update({"accept", "cancel"})
        if "ok_only;" in body:
            keys.add("accept")
        dialogs[dlg_name] = keys
        i = j
    return dialogs


class TestDclMenuAndBundle(unittest.TestCase):
    def test_dcl_braces_and_all_lisp_dialog_references(self) -> None:
        dcl_text = (SRC_DIR / "ui/hvacpro.dcl").read_text(encoding="utf-8")
        # Check global brace balance
        cleaned = "\n".join(line.split("//", 1)[0] for line in dcl_text.splitlines())
        self.assertEqual(cleaned.count("{"), cleaned.count("}"), "DCL brace count mismatch")

        dialogs = parse_dcl_dialogs(dcl_text)
        self.assertGreaterEqual(len(dialogs), 20)

        # Verify every hvac:open-dialog and every get_tile/set_tile/action_tile/populate-list key
        for lsp in sorted((SRC_DIR / "core").glob("*.lsp")):
            text = lsp.read_text(encoding="utf-8")
            dlg_matches = list(re.finditer(r'\(hvac:open-dialog\s+"([^"]+)"\)', text))
            for m in dlg_matches:
                dlg_name = m.group(1)
                self.assertIn(dlg_name, dialogs, f"{lsp.name} opens unknown dialog '{dlg_name}'")
                fn_start = text.rfind("\n(defun ", 0, m.start())
                if fn_start == -1:
                    fn_start = 0
                fn_end = text.find("\n(defun ", m.end())
                if fn_end == -1:
                    fn_end = len(text)
                chunk = text[fn_start:fn_end]
                # Also include any helper callback function referenced in action_tile
                cb_names = set(re.findall(r"\(hvac:[a-z0-9-]+-update\b", chunk))
                for cb in cb_names:
                    cb_def = "\n(defun " + cb[1:]
                    cb_start = text.find(cb_def)
                    if cb_start != -1:
                        cb_end = text.find("\n(defun ", cb_start + 5)
                        if cb_end == -1:
                            cb_end = len(text)
                        chunk += "\n" + text[cb_start:cb_end]
                used_keys = set(
                    re.findall(
                        r'(?:get_tile|set_tile|action_tile|hvac:populate-list)\s+\\?"([A-Za-z0-9_]+)\\?"',
                        chunk,
                    )
                )
                missing_keys = used_keys - dialogs[dlg_name]
                self.assertEqual(
                    missing_keys,
                    set(),
                    f"{lsp.name} references missing DCL keys {missing_keys} for dialog '{dlg_name}'",
                )

    def test_mnu_submenu_balance(self) -> None:
        mnu_text = (SRC_DIR / "menu/HVACPro.mnu").read_text(encoding="utf-8")
        self.assertIn("***MENUGROUP=HVACPRO", mnu_text)
        self.assertIn("***POP12", mnu_text)
        self.assertIn("***TOOLBARS", mnu_text)
        self.assertIn("_Left, _Show", mnu_text)
        self.assertIn("^C^CHVPANEL;", mnu_text)
        self.assertIn("^C^CHVAI;", mnu_text)
        self.assertIn("GeekLab暖通社", mnu_text)
        opens = len(re.findall(r"\[->", mnu_text))
        closes = len(re.findall(r"\[<-", mnu_text))
        self.assertEqual(opens, 10, f"Expected 10 GeekLab module submenus, got {opens}")
        self.assertEqual(opens, closes, f"MNU submenu arrows unbalanced: -> ({opens}) vs <- ({closes})")

    def test_xtp_tool_palette_valid_xml(self) -> None:
        xtp_path = SRC_DIR / "menu/HVACDesignInstitute.xtp"
        self.assertTrue(xtp_path.exists(), "Missing AutoCAD XTP Tool Palette")
        tree = ET.parse(xtp_path)
        root = tree.getroot()
        self.assertEqual(root.tag, "ToolPalette")
        pal = root.find("Palette")
        self.assertIsNotNone(pal)
        assert pal is not None
        name_el = pal.find("./Properties/ItemName")
        self.assertIsNotNone(name_el)
        assert name_el is not None
        self.assertEqual(name_el.text, "GeekLab 暖通社")
        tools = pal.findall("./Tools/Tool")
        self.assertGreaterEqual(len(tools), 65)
        for t in tools:
            ref = t.find("./Source/StockToolRef")
            macro = t.find("./Data/Command/Macro")
            self.assertIsNotNone(ref)
            self.assertIsNotNone(macro)
            assert ref is not None and macro is not None
            self.assertEqual(ref.attrib.get("id"), "{2AE7120B-CEE4-47A5-9B50-EF9F3AB2C2AC}")
            self.assertTrue((macro.text or "").startswith("^C^C"))

    def test_package_contents_all_versions_manifest(self) -> None:
        tree = ET.parse(SRC_DIR / "bundle/PackageContents.xml")
        root = tree.getroot()
        self.assertEqual(root.tag, "ApplicationPackage")
        self.assertEqual(root.attrib.get("Name"), "GeekLab 暖通社 CAD智能设计辅助插件")
        self.assertEqual(root.attrib.get("AppVersion"), "8.0.0")
        self.assertIn("彭工", root.attrib.get("Author", ""))
        reqs = root.findall(".//RuntimeRequirements")
        self.assertGreaterEqual(len(reqs), 2)
        for r in reqs:
            self.assertEqual(r.attrib.get("SeriesMin"), "R18.2")
            self.assertNotIn("SeriesMax", r.attrib)
            self.assertEqual(r.attrib.get("Platform"), "AutoCAD*")
        entry = root.find(".//ComponentEntry")
        self.assertIsNotNone(entry)
        assert entry is not None
        self.assertEqual(entry.attrib.get("LoadOnAutoCADStartup"), "True")
        self.assertEqual(entry.attrib.get("PerDocument"), "True")
        self.assertEqual(entry.attrib.get("ModuleName"), "./Contents/HVACPro.lsp")


if __name__ == "__main__":
    unittest.main()
