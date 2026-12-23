"""
Real execution tests for HVACPro engineering calculations, GB national standards,
XDATA serialization, geometry helpers, and floor heating coil generators.
Runs the ACTUAL AutoLISP source files inside our Python AutoLISP interpreter.
"""

from __future__ import annotations

import math
import pathlib
import unittest

from lisp_eval import AutoLispEnv, DottedPair

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
CORE_DIR = REPO_ROOT / "src/core"


def alist_to_dict(alist: list) -> dict:
    out = {}
    for item in alist:
        if isinstance(item, DottedPair):
            out[item.car] = item.cdr
        elif isinstance(item, list) and item:
            out[item[0]] = item[1:]
    return out


class TestHVACPhysicsAndAlgorithms(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.env = AutoLispEnv()
        cls.env.load_file(str(CORE_DIR / "00_compat.lsp"))
        cls.env.load_file(str(CORE_DIR / "01_standards.lsp"))
        cls.env.load_file(str(CORE_DIR / "05_pipe.lsp"))
        cls.env.load_file(str(CORE_DIR / "11_audit.lsp"))

    def test_compat_string_xdata_and_shoelace_area(self) -> None:
        self.assertEqual(self.env.run('(hvac:str-trim "  SF-1  ")'), "SF-1")
        self.assertEqual(self.env.run('(hvac:str-split "A|B|C" "|")'), ["A", "B", "C"])
        self.assertEqual(self.env.run('(hvac:str-replace "old" "new" "my old old")'), "my new new")
        self.assertTrue(self.env.run('(hvac:str-is-num-p "-3.25")'))
        self.assertIsNone(self.env.run('(hvac:str-is-num-p "12a")'))

        # XDATA roundtrip
        encoded = self.env.run('(hvac:xdata-encode \'(("TYPE" . "DUCT") ("SYS" . "SF") ("W" . "800")))')
        self.assertEqual(encoded, "TYPE=DUCT|SYS=SF|W=800")
        decoded = alist_to_dict(self.env.run(f'(hvac:xdata-decode "{encoded}")'))
        self.assertEqual(decoded, {"TYPE": "DUCT", "SYS": "SF", "W": "800"})

        # Shoelace area of 6m x 4m room (6000mm x 4000mm = 24,000,000 mm2 = 24 m2)
        area_mm2 = self.env.run("(hvac:poly-area '((0 0) (6000 0) (6000 4000) (0 4000)))")
        self.assertAlmostEqual(area_mm2 / 1e6, 24.0, places=5)

    def test_gb50243_duct_sheet_thickness(self) -> None:
        # GB 50243-2016 表 4.2.3-1
        self.assertAlmostEqual(self.env.run('(hvac:std-duct-thickness 320 "LOW")'), 0.5)
        self.assertAlmostEqual(self.env.run('(hvac:std-duct-thickness 500 "LOW")'), 0.6)
        self.assertAlmostEqual(self.env.run('(hvac:std-duct-thickness 800 "LOW")'), 0.75)
        self.assertAlmostEqual(self.env.run('(hvac:std-duct-thickness 1600 "LOW")'), 1.0)
        self.assertAlmostEqual(self.env.run('(hvac:std-duct-thickness 2500 "LOW")'), 1.2)
        # Smoke exhaust uses HIGH pressure class per GB 50243-2016 Note 2
        self.assertAlmostEqual(self.env.run('(hvac:std-duct-thickness 500 "PY")'), 0.75)
        self.assertAlmostEqual(self.env.run('(hvac:std-duct-thickness 1000 "PY")'), 1.0)
        self.assertAlmostEqual(self.env.run('(hvac:std-duct-thickness 1600 "PY")'), 1.2)

    def test_duct_hydraulics_and_auto_sizing(self) -> None:
        # Q = 7200 m3/h = 2.0 m3/s in 800x400 duct (A = 0.32 m2) => v = 6.25 m/s, de = 533.33 mm
        res = alist_to_dict(self.env.run('(hvac:calc-duct-hydraulics 7200 "RECT" 800 400 0.15)'))
        self.assertAlmostEqual(res["AREA"], 0.32, places=6)
        self.assertAlmostEqual(res["V"], 6.25, places=4)
        self.assertAlmostEqual(res["DE"], 533.3333, places=2)
        self.assertAlmostEqual(res["PD"], 0.5 * 1.2 * 6.25 * 6.25, places=3)
        # Rm for 800x400 galvanized steel @ 6.25 m/s should be around 0.75-1.15 Pa/m
        self.assertGreater(res["RM"], 0.7)
        self.assertLess(res["RM"], 1.2)

        # Auto-size 10000 m3/h @ <= 7.0 m/s
        sz = self.env.run("(hvac:auto-size-rect-duct 10000 7.0 0)")
        w, h = sz[0], sz[1]
        v_actual = (10000.0 / 3600.0) / ((w / 1000.0) * (h / 1000.0))
        self.assertLessEqual(v_actual, 7.0)
        self.assertLessEqual(w / h, 3.0)

    def test_pipe_hydraulics_and_auto_sizing(self) -> None:
        # 100 kW chilled water @ dT=5℃ => G = 0.86 * 100 / 5 = 17.2 m3/h
        flow = self.env.run("(hvac:load-to-flow 100 5)")
        self.assertAlmostEqual(flow, 17.2, places=4)

        # Auto-size steel pipe for 17.2 m3/h (typical DN80: di=80.5mm, v~0.94 m/s, Rm~130-180 Pa/m)
        res = alist_to_dict(self.env.run('(hvac:auto-size-pipe 17.2 "STEEL" 10.0 300.0)'))
        self.assertIn(res["DN"], (65, 80))
        self.assertLessEqual(res["RM"], 300.0)
        self.assertLessEqual(res["V"], res["VMAX"])

    def test_psychrometrics_against_ashrae_reference(self) -> None:
        # Standard indoor condition: 26℃, 50% RH, 101.325 kPa
        # Reference ASHRAE: Pws=3.363 kPa, d=10.50 g/kg, h=52.8 kJ/kg, td=14.8℃, tw=18.8℃, rho=1.17 kg/m3
        r = alist_to_dict(self.env.run("(hvac:calc-psychrometrics 26.0 50.0 101.325)"))
        self.assertAlmostEqual(r["PWS"], 3.363, delta=0.05)
        self.assertAlmostEqual(r["D"], 10.50, delta=0.25)
        self.assertAlmostEqual(r["H"], 52.8, delta=0.6)
        self.assertAlmostEqual(r["TD"], 14.8, delta=0.4)
        self.assertAlmostEqual(r["TW"], 18.8, delta=0.5)
        self.assertAlmostEqual(r["RHO"], 1.17, delta=0.02)

    def test_gb51251_smoke_and_pressurization(self) -> None:
        # 1. Room 400 m2, H=4.2m => Q = 400*60 = 24000 m3/h, makeup = 12000 m3/h, Hq = 1.6 + 0.42 = 2.02m
        sm = alist_to_dict(self.env.run('(hvac:calc-smoke-exhaust 400.0 4.2 "ROOM")'))
        self.assertAlmostEqual(sm["QDESIGN"], 24000.0, places=1)
        self.assertAlmostEqual(sm["QMAKEUP"], 12000.0, places=1)
        self.assertAlmostEqual(sm["HQ"], 2.02, places=3)
        self.assertAlmostEqual(sm["DBMIN"], 0.5, places=3)

        # Small room 100 m2 => minimum 15000 m3/h per GB 51251-2017 4.6.3
        sm_small = alist_to_dict(self.env.run('(hvac:calc-smoke-exhaust 100.0 3.6 "ROOM")'))
        self.assertAlmostEqual(sm_small["QDESIGN"], 15000.0, places=1)

        # Garage H=3.8m => Table 4.6.3 => 31500 m3/h
        sm_gar = alist_to_dict(self.env.run('(hvac:calc-smoke-exhaust 1800.0 3.8 "GARAGE")'))
        self.assertAlmostEqual(sm_gar["QDESIGN"], 31500.0, places=1)

        # Vmax Eq 4.6.14: gamma=1.0, db=1.5m, dT=15K => 4.16*1.0*1.5^2.5*sqrt(15/293.15)*3600
        expected_vmax = 4.16 * (1.5**2.5) * math.sqrt(15.0 / 293.15) * 3600.0
        vmax = self.env.run("(hvac:calc-smoke-vmax 1.0 1.5 15.0)")
        self.assertAlmostEqual(vmax, expected_vmax, delta=1.0)

        # Pressurization: 48m 15-story staircase (both pressurized, v=0.7m/s, 1.6x2.0m door, N1=3)
        pr = alist_to_dict(self.env.run('(hvac:calc-pressurization "STAIR_BOTH" 48.0 15 1.6 2.0 1)'))
        # L1 = 3.2 * 0.7 * 3 * 3600 = 24192 m3/h
        self.assertAlmostEqual(pr["L1"], 24192.0, delta=1.0)
        # Design airflow >= 1.2 * max(Lcalc, Ltable=25300)
        self.assertGreaterEqual(pr["LDESIGN"], 1.2 * 25300.0)
        self.assertAlmostEqual(pr["LDESIGN"], 1.2 * pr["LSEL"], delta=1.0)

    def test_floor_heating_coil_and_offset_geometry(self) -> None:
        # 4m x 3m room, 200mm spacing
        pts_spiral = self.env.run("(hvac:gen-spiral-coil 0.0 0.0 4000.0 3000.0 200.0)")
        self.assertGreater(len(pts_spiral), 20)
        for p in pts_spiral:
            self.assertGreaterEqual(p[0], -0.1)
            self.assertLessEqual(p[0], 4000.1)
            self.assertGreaterEqual(p[1], -0.1)
            self.assertLessEqual(p[1], 3000.1)
        length_m = self.env.run("(hvac:poly-length (hvac:gen-spiral-coil 0.0 0.0 4000.0 3000.0 200.0) nil)") / 1000.0
        # 12 m2 at 200mm spacing theoretically ~ 12 / 0.2 = 60m (minus perimeter margin -> ~50-65m)
        self.assertGreater(length_m, 45.0)
        self.assertLess(length_m, 70.0)

        # Parallel L-shaped polyline offset (for dual pipe SG)
        off = self.env.run("(hvac:offset-polyline '((0 0) (1000 0) (1000 1000)) 100.0)")
        self.assertEqual(len(off), 3)
        self.assertAlmostEqual(off[0][1], 100.0, places=3)
        self.assertAlmostEqual(off[1][0], 900.0, places=3)
        self.assertAlmostEqual(off[1][1], 100.0, places=3)
        self.assertAlmostEqual(off[2][0], 900.0, places=3)


if __name__ == "__main__":
    unittest.main()
