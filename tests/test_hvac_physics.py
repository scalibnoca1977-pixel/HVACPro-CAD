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
        cls.env.load_file(str(CORE_DIR / "08_annotate.lsp"))
        cls.env.load_file(str(CORE_DIR / "11_audit.lsp"))
        cls.env.load_file(str(CORE_DIR / "13_psychro_cad.lsp"))
        cls.env.load_file(str(CORE_DIR / "14_cleanroom_seismic.lsp"))
        cls.env.load_file(str(CORE_DIR / "15_hydronic_heating.lsp"))
        cls.env.load_file(str(CORE_DIR / "16_details_blocks.lsp"))
        cls.env.load_file(str(CORE_DIR / "18_underlay_diff.lsp"))
        cls.env.load_file(str(CORE_DIR / "19_cad_efficiency.lsp"))
        cls.env.load_file(str(CORE_DIR / "20_rooms_excel_blocks.lsp"))
        cls.env.load_file(str(CORE_DIR / "21_audit_plot_calc_ai.lsp"))
        cls.env.load_file(str(CORE_DIR / "22_engineering_cad_pro.lsp"))
        cls.env.load_file(str(CORE_DIR / "23_hvac_design_pro.lsp"))
        cls.env.load_file(str(CORE_DIR / "24_deepseek_cad_agent.lsp"))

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

    def test_v2_psychro_hyland_wexler_and_1st_return(self) -> None:
        # Sea-level ASHRAE 25 C, 50% RH -> d~9.9 g/kg, h~50.3 kJ/kg, twb~17.9 C, tdp~13.8 C
        st = alist_to_dict(self.env.run('(hvac:psy-solve "TDB_RH" 25.0 50.0 101.325)'))
        self.assertAlmostEqual(st["D"], 9.9, delta=0.2)
        self.assertAlmostEqual(st["H"], 50.3, delta=0.5)
        self.assertAlmostEqual(st["TWB"], 17.9, delta=0.3)
        self.assertAlmostEqual(st["TDP"], 13.85, delta=0.3)

        # Cross-mode check: solving by TDB_TWB reproduces same RH
        st2 = alist_to_dict(self.env.run(f'(hvac:psy-solve "TDB_TWB" 25.0 {st["TWB"]:.4f} 101.325)'))
        self.assertAlmostEqual(st2["RH"], 50.0, delta=0.5)

        # High-altitude Lhasa 3650m -> Patm ~ 64.5 kPa
        patm_lhasa = self.env.run("(hvac:alt-to-patm 3650.0)")
        self.assertAlmostEqual(patm_lhasa, 64.5, delta=0.6)

        # Summer 1st return air process W(33.5C/65%) + N(26C/55%), 25% FA, Q=15000 m3/h
        r1 = alist_to_dict(self.env.run("(hvac:psy-1st-return 33.5 65.0 26.0 55.0 0.25 15000.0 10.0 90.0 101.325)"))
        self.assertGreater(r1["QCOOL"], 100.0)
        self.assertLess(r1["QCOOL"], 260.0)
        self.assertGreater(r1["WCOND"], 20.0)
        self.assertGreater(r1["SHR"], 0.4)
        self.assertLessEqual(r1["SHR"], 1.0)

    def test_v2_cleanroom_seismic_thermal_and_hydronics(self) -> None:
        # GB 50073 ISO 7 cleanroom 60m2 x 3m = 180 m3, 25 ACH => 4500 m3/h => 5 FFUs @ 1000 m3/h
        cr = alist_to_dict(self.env.run("(hvac:calc-cleanroom 2 60.0 3.0 10 1000.0)"))
        self.assertAlmostEqual(cr["QSUP"], 4500.0, places=1)
        self.assertEqual(cr["FFU"], 5)

        # GB 50981 seismic force: 7 deg (alpha=0.08), 500 kg, SMOKE (gamma=1.4)
        kz = alist_to_dict(self.env.run('(hvac:calc-seismic-force 7 500.0 "SMOKE")'))
        self.assertAlmostEqual(kz["ALPHAMAX"], 0.08, places=4)
        self.assertAlmostEqual(kz["GAMMA"], 1.4, places=4)
        self.assertGreater(kz["F_KN"], 1.0)

        # Acoustics dB addition: 60 dB + 60 dB = 63.01 dB
        db = self.env.run("(hvac:db-sum '(60.0 60.0))")
        self.assertAlmostEqual(db, 63.01, delta=0.05)

        # GB 50176 wall K & condensation: 200mm AAC (0.22) + 60mm XPS (0.030) + 20mm mortar (0.93)
        th = alist_to_dict(self.env.run("(hvac:calc-wall-k '((200 0.22) (60 0.030) (20 0.93)) 20.0 -10.0 55.0)"))
        self.assertLess(th["K"], 0.35)
        self.assertEqual(th["OK"], 1)

        # Anti-condensation minimum insulation thickness for 7C pipe in 32C/75%RH ambient
        ins = alist_to_dict(self.env.run("(hvac:calc-condensation-insul 32.0 75.0 7.0 0.036 8.14)"))
        self.assertGreater(ins["THICK"], 15.0)
        self.assertLess(ins["THICK"], 45.0)

        # Hydronic balancing & VRV safety & condensate DN
        bal = alist_to_dict(self.env.run("(hvac:calc-hydronic-balance 25.0 48.0 20.0 34.0 15.0 24.0)"))
        self.assertAlmostEqual(bal["UNBAL"], 50.0, places=1)
        self.assertGreater(bal["KV3"], 10.0)

        vrv_ok = alist_to_dict(self.env.run('(hvac:calc-vrv-safety "R410A" 10.0 12.0 2.8)'))
        self.assertEqual(vrv_ok["OK"], 1)
        vrv_bad = alist_to_dict(self.env.run('(hvac:calc-vrv-safety "R32" 10.0 12.0 2.8)'))
        self.assertEqual(vrv_bad["OK"], 0)

        self.assertEqual(self.env.run("(hvac:condensate-dn 5.0)"), 20)
        self.assertEqual(self.env.run("(hvac:condensate-dn 45.0)"), 32)
        self.assertEqual(self.env.run("(hvac:condensate-dn 300.0)"), 50)

    def test_v3_spiral_coil_zero_self_intersection_and_orthogonal(self) -> None:
        # Test 8 diverse rooms: square, wide, tall, small, odd/even multiples of spacing
        cases = [
            (4000.0, 3000.0, 200.0),
            (3600.0, 3600.0, 150.0),
            (6000.0, 2400.0, 200.0),
            (2500.0, 5200.0, 200.0),
            (3150.0, 2750.0, 200.0),
            (1800.0, 1600.0, 150.0),
            (4800.0, 4200.0, 250.0),
            (5000.0, 3300.0, 180.0),
        ]
        eps = 1e-4

        def segs_intersect(a1, a2, b1, b2) -> bool:
            # Strict axis-aligned segment intersection / overlap test
            ax1, ay1 = a1[0], a1[1]
            ax2, ay2 = a2[0], a2[1]
            bx1, by1 = b1[0], b1[1]
            bx2, by2 = b2[0], b2[1]
            a_horiz = abs(ay1 - ay2) < eps
            b_horiz = abs(by1 - by2) < eps
            if a_horiz and b_horiz:
                if abs(ay1 - by1) > eps:
                    return False
                return max(min(ax1, ax2), min(bx1, bx2)) <= min(max(ax1, ax2), max(bx1, bx2)) + eps
            if (not a_horiz) and (not b_horiz):
                if abs(ax1 - bx1) > eps:
                    return False
                return max(min(ay1, ay2), min(by1, by2)) <= min(max(ay1, ay2), max(by1, by2)) + eps
            if a_horiz:
                hx1, hx2, hy = min(ax1, ax2), max(ax1, ax2), ay1
                vx, vy1, vy2 = bx1, min(by1, by2), max(by1, by2)
            else:
                hx1, hx2, hy = min(bx1, bx2), max(bx1, bx2), by1
                vx, vy1, vy2 = ax1, min(ay1, ay2), max(ay1, ay2)
            return (hx1 - eps <= vx <= hx2 + eps) and (vy1 - eps <= hy <= vy2 + eps)

        for w, h, sp in cases:
            with self.subTest(w=w, h=h, spacing=sp):
                pts = self.env.run(f"(hvac:gen-spiral-coil 0.0 0.0 {w} {h} {sp})")
                self.assertGreaterEqual(len(pts), 8)
                segs = []
                for idx in range(len(pts) - 1):
                    p1, p2 = pts[idx], pts[idx + 1]
                    dx, dy = abs(p2[0] - p1[0]), abs(p2[1] - p1[1])
                    if dx < eps and dy < eps:
                        continue
                    self.assertTrue(dx < eps or dy < eps, f"Diagonal segment {p1}->{p2}")
                    segs.append((p1, p2))
                for i in range(len(segs)):
                    for j in range(i + 2, len(segs)):
                        self.assertFalse(
                            segs_intersect(segs[i][0], segs[i][1], segs[j][0], segs[j][1]),
                            f"Self-intersection in ({w}x{h}@{sp}) between seg {i} {segs[i]} and seg {j} {segs[j]}",
                        )

    def test_v3_geometry_centroid_projection_and_elev_shift(self) -> None:
        # 1. Exact Shoelace area-weighted centroid of L-shaped polygon
        # Union of [0..4000]x[0..1000] (area 4e6, c=(2000,500)) and [0..1000]x[1000..4000] (area 3e6, c=(500,2500))
        # Exact centroid = ((4*2000 + 3*500)/7, (4*500 + 3*2500)/7) = (9500/7, 9500/7) = (1357.142857, 1357.142857)
        c = self.env.run("(hvac:poly-centroid '((0 0) (4000 0) (4000 1000) (1000 1000) (1000 4000) (0 4000)))")
        self.assertAlmostEqual(c[0], 9500.0 / 7.0, places=3)
        self.assertAlmostEqual(c[1], 9500.0 / 7.0, places=3)

        # 2. Point-to-segment projection (interior & clamped endpoint)
        proj = self.env.run("(hvac:pt-seg-proj '(500.0 500.0 0.0) '(0.0 0.0 0.0) '(1000.0 0.0 0.0))")
        self.assertAlmostEqual(proj[0], 500.0, places=4)
        self.assertAlmostEqual(proj[1], 0.0, places=4)
        proj_end = self.env.run("(hvac:pt-seg-proj '(1500.0 200.0 0.0) '(0.0 0.0 0.0) '(1000.0 0.0 0.0))")
        self.assertAlmostEqual(proj_end[0], 1000.0, places=4)

        # 3. Elevation string shift (standalone + embedded H+x.xx)
        self.assertEqual(self.env.run('(hvac:shift-elev-in-str "+3.200" 0.3)'), "+3.500")
        self.assertEqual(self.env.run('(hvac:shift-elev-in-str "-0.50" 0.5)'), "+0.00")
        self.assertEqual(self.env.run('(hvac:shift-elev-in-str "SF 800x400 H+3.20" -0.4)'), "SF 800x400 H+2.80")
        self.assertEqual(self.env.run('(hvac:shift-elev-in-str "LDG DN80 H-0.45" 0.25)'), "LDG DN80 H-0.20")
        self.assertIsNone(self.env.run('(hvac:shift-elev-in-str "SF 800x400")'))

        # 4. String helpers: case-insensitive search, real list parser, display width, parallel check
        self.assertEqual(self.env.run('(hvac:str-ipos "ahu" "DXF_AHU_5000")'), 5)
        self.assertEqual(self.env.run('(hvac:parse-real-list "52, 58，60 62")'), [52.0, 58.0, 60.0, 62.0])
        # "SF风管" = 2 ASCII (2.0) + 2 CJK (3.70) = 5.70
        self.assertAlmostEqual(self.env.run('(hvac:str-display-width "SF风管")'), 5.7, places=2)
        self.assertTrue(self.env.run("(hvac:ang-parallel-p 0.0 3.1415926)"))
        self.assertIsNone(self.env.run("(hvac:ang-parallel-p 0.0 1.5707963)"))

    def test_v4_geeklab_underlay_diff_rooms_excel_audit_calc_ai(self) -> None:
        # 1. Architectural underlay diff: direction-independent quantized line signature & diff
        sig_ab = self.env.run("(hvac:diff-sig-line '(0.0 0.0) '(4000.0 1000.0) 5.0)")
        sig_ba = self.env.run("(hvac:diff-sig-line '(4001.0 999.0) '(1.0 -1.0) 5.0)")
        self.assertEqual(sig_ab, sig_ba)
        diff = self.env.run('(hvac:diff-compare-sigs \'("L:0,0-800,0" "L:0,0-0,600") \'("L:0,0-800,0" "L:0,600-800,600"))')
        self.assertEqual(diff[0], ["L:0,600-800,600"])  # added
        self.assertEqual(diff[1], ["L:0,0-0,600"])      # deleted
        self.assertEqual(diff[2], 1)                    # unchanged count

        # 2. Ray-casting point-in-polygon on concave L-shaped room
        l_poly = "'((0 0) (4000 0) (4000 1000) (1000 1000) (1000 4000) (0 4000))"
        self.assertTrue(self.env.run(f"(hvac:pt-in-poly-p '(500 500) {l_poly})"))
        self.assertTrue(self.env.run(f"(hvac:pt-in-poly-p '(500 3000) {l_poly})"))
        self.assertIsNone(self.env.run(f"(hvac:pt-in-poly-p '(2500 2500) {l_poly})"))
        self.assertIsNone(self.env.run(f"(hvac:pt-in-poly-p '(-100 500) {l_poly})"))

        # 3. Room classification against GB 50736 indices
        off = self.env.run('(hvac:room-classify "办公室01")')
        self.assertEqual(off[0], "办公室")
        self.assertAlmostEqual(off[1], 115.0, places=2)
        mtg = self.env.run('(hvac:room-classify "多功能会议室")')
        self.assertEqual(mtg[0], "会议室")
        self.assertAlmostEqual(mtg[1], 160.0, places=2)
        wc = self.env.run('(hvac:room-classify "男卫生间")')
        self.assertEqual(wc[0], "卫生间")
        self.assertAlmostEqual(wc[5], 10.0, places=2)

        # 4. RFC-4180 CSV parsing & MTEXT formatting stripper
        csv_row = self.env.run(r'(hvac:parse-csv-line "FCU-01,\"Office, 1F\",\"Note \"\"A\"\"\",85")')
        self.assertEqual(csv_row, ["FCU-01", "Office, 1F", 'Note "A"', "85"])
        plain = self.env.run(r'(hvac:mtext-plain "{\\fSimSun;办公室01\\P85m2}")')
        self.assertIn("办公室01", plain)
        self.assertIn("85m2", plain)
        self.assertNotIn("\\f", plain)

        # 5. Sequence code parsing, duplicate & missing number detection
        parsed = self.env.run('(hvac:parse-code-num "FCU-05")')
        self.assertEqual(parsed.car, "FCU-")
        self.assertEqual(parsed.cdr, 5)
        self.assertIsNone(self.env.run('(hvac:parse-code-num "3.20")'))
        seq = self.env.run("(hvac:seq-check-nums '(1 2 2 4 6))")
        self.assertEqual(seq[0], [2])       # duplicate
        self.assertEqual(seq[1], [3, 5])    # missing
        self.assertEqual(seq[2], 1)         # min
        self.assertEqual(seq[3], 6)         # max

        # 6. Offline HVAC bilingual translation & typo/obsolete-code checker
        self.assertEqual(self.env.run('(hvac:translate-hvac-str "空调机房" "ZH2EN")'), "AHU Room")
        self.assertEqual(self.env.run('(hvac:translate-hvac-str "Meeting Room" "EN2ZH")'), "会议室")
        bi = self.env.run('(hvac:translate-hvac-str "会议室" "BILINGUAL")')
        self.assertIn("会议室", bi)
        self.assertIn("Meeting Room", bi)
        typos = self.env.run('(hvac:typo-check-str "冷疑水管按GB50019-2003施工")')
        self.assertGreaterEqual(len(typos), 2)

        # 7. Energy-saving & payback calculator (JNJS)
        # Q=1000 kW, COP 4.0 (250 kW) -> 5.0 (200 kW): save 50 kW, 1000 h => 50,000 kWh, 1 RMB/kWh => 50,000 RMB/yr, capex 200,000 => 4.0 yr
        e = self.env.run("(hvac:calc-energy-saving 1000.0 4.0 5.0 1000.0 1.0 200000.0)")
        edict = {pair.car: pair.cdr for pair in e}
        self.assertAlmostEqual(edict["SAVEKW"], 50.0, places=3)
        self.assertAlmostEqual(edict["SAVEKWH"], 50000.0, places=2)
        self.assertAlmostEqual(edict["SAVERMB"], 50000.0, places=2)
        self.assertAlmostEqual(edict["PAYBACK"], 4.0, places=3)

        # 8. All-in-one HVAC unit converter (DWHS)
        pwr = {pair.car: pair.cdr for pair in self.env.run('(hvac:unit-convert "POWER" 351.685)')}
        self.assertAlmostEqual(pwr["RT(美国冷吨)"], 100.0, places=2)
        tmp = {pair.car: pair.cdr for pair in self.env.run('(hvac:unit-convert "TEMP" 0.0)')}
        self.assertAlmostEqual(tmp["F"], 32.0, places=3)
        self.assertAlmostEqual(tmp["K"], 273.15, places=3)
        flw = {pair.car: pair.cdr for pair in self.env.run('(hvac:unit-convert "FLOW" 3600.0)')}
        self.assertAlmostEqual(flw["L/s"], 1000.0, places=3)

        # 9. AI Agent natural-language intent routing (all 6 GeekLab user prompts)
        ai_cases = [
            ("帮我把当前图纸中所有设备按照从左到右、从上到下的顺序重新编号。", "BHCP"),
            ("帮我统计所有办公室的面积，生成Excel表格。", "FJSB"),
            ("对比这两版建筑图纸，标记所有发生变化的房间。", "DTDB"),
            ("检查设备表和平面图中的设备数量是否一致。", "SBHD"),
            ("把这个项目所有图框中的设计日期统一修改为今天。", "TQXG"),
            ("帮我将这20张图纸分别输出PDF，并按照图号和图名命名。", "PLDY"),
        ]
        for prompt, expected_cmd in ai_cases:
            with self.subTest(prompt=prompt):
                res = self.env.run(f'(hvac:ai-parse-intent "{prompt}")')
                self.assertIsNotNone(res, f"AI router failed to match: {prompt}")
                self.assertEqual(res[0], expected_cmd)

    def test_v5_engineering_pro_and_hvac_design_algorithms(self) -> None:
        # 1. Title case, readable angle normalization (anti-upside-down text), and polyline simplification
        self.assertEqual(self.env.run('(hvac:str-title-case "supply air duct")'), "Supply Air Duct")
        self.assertAlmostEqual(self.env.run("(hvac:normalize-readable-ang 3.14159265)"), 0.0, places=3)
        self.assertAlmostEqual(self.env.run("(hvac:normalize-readable-ang 0.5)"), 0.5, places=3)
        simp = self.env.run("(hvac:simplify-poly-pts '((0 0) (500 2) (1000 0) (1000 1000)) 10.0)")
        self.assertEqual(len(simp), 3)

        # 2. Wall/slab opening sizing (50mm modular rounding + insulation + clearance)
        op = self.env.run("(hvac:opening-size 800 400 30 T)")
        # 800 + 2*30 + 150 = 1010 -> 1050; 400 + 60 + 150 = 610 -> 650
        self.assertEqual(op, [1050, 650])

        # 3. GB 50243 duct & pipe hanger spacing
        dh = self.env.run("(hvac:duct-hanger-spacing 1200)")
        self.assertAlmostEqual(dh[0], 2.5, places=2)
        self.assertEqual(dh[1], "L40x4")
        self.assertAlmostEqual(self.env.run("(hvac:pipe-hanger-spacing 100)"), 4.5, places=2)

        # 4. Critical-path duct hydraulic loop calculation (FGYL)
        dloop = self.env.run("""(hvac:calc-duct-loop '(("S1" 10000 1000 500 20.0 1.5) ("S2" 5000 800 400 15.0 2.0)))""")
        self.assertAlmostEqual(dloop[0], 35.0, places=2)  # total length 35 m
        self.assertGreater(dloop[3], 20.0)                # total Pa > 20
        self.assertAlmostEqual(dloop[4], dloop[3] * 1.15, places=2)

        # 5. Critical-path chilled-water loop & pump head calculation (SGYL)
        ploop = self.env.run("""(hvac:calc-pipe-loop '(("M1" 80.0 150 50.0 5.0) ("M2" 20.0 80 30.0 6.0)) 120.0)""")
        self.assertAlmostEqual(ploop[0], 80.0, places=2)
        self.assertGreater(ploop[3], 125.0)               # total kPa > equip 120 kPa
        self.assertGreater(ploop[4], 14.0)                # pump head > 14 mH2O

        # 6. Smart diffuser selection (FKXH), GSHP borehole sizing (GRHS), GB 51251 smoke zone limits (PYFQ)
        diff600 = self.env.run("(hvac:select-diffuser 600.0 3.0)")
        self.assertEqual(diff600[0], 200)  # 600 / (3600 * 0.04) = 4.17 m/s <= 4.2
        self.assertLessEqual(diff600[1], 4.2)
        diff700 = self.env.run("(hvac:select-diffuser 700.0 3.0)")
        self.assertEqual(diff700[0], 250)  # 700 / (3600 * 0.0625) = 3.11 m/s <= 4.2
        gshp = self.env.run("(hvac:calc-gshp-boreholes 1000.0 800.0 50.0 100.0)")
        # peak = 1220 kW, len = 24400 m, holes = 244, area = 244*20.25 = 4941 m2
        self.assertEqual(gshp[2], 244)
        self.assertEqual(self.env.run("(hvac:smoke-zone-limit 2.8)"), [500.0, 24.0])
        self.assertEqual(self.env.run("(hvac:smoke-zone-limit 4.5)"), [1000.0, 36.0])
        self.assertEqual(self.env.run("(hvac:smoke-zone-limit 7.5)"), [2000.0, 60.0])

        # 7. New v5.0 AI natural-language routes in LISP
        for p, want in [
            ("统计一下选中风管的总长度", "XJCC"),
            ("算一下穿墙留洞尺寸", "FGLD"),
            ("扫描风管和水管管综碰撞", "FGPZ"),
            ("计算水泵扬程", "SGYL"),
            ("检查防烟分区面积", "PYFQ"),
            ("生成暖通三专业提资表", "GCTZ"),
        ]:
            res = self.env.run(f'(hvac:ai-parse-intent "{p}")')
            self.assertIsNotNone(res, f"Missing LISP AI route for {p}")
            self.assertEqual(res[0], want)

    def test_v6_deepseek_agent_and_dxf_path_helpers(self) -> None:
        # 1. DXF path basename extractor (handles Windows & UNIX slashes cleanly)
        self.assertEqual(
            self.env.run(r'(hvac:path-basename-noext "C:/HVAC/library/blocks/plant/BLK_CH_CENT_275_1400kW.dxf")'),
            "BLK_CH_CENT_275_1400kW",
        )
        self.assertEqual(
            self.env.run(r'(hvac:path-basename-noext "C:\\Users\\CAD\\CustomBlock.DXF")'),
            "CustomBlock",
        )
        # 2. Pure AutoLISP JSON escaper (quotes, backslashes, tabs)
        esc = self.env.run(r'(hvac:json-esc "Room \"A1\" \\ 120m2")')
        self.assertEqual(esc, r'Room \"A1\" \\ 120m2')


if __name__ == "__main__":
    unittest.main()
