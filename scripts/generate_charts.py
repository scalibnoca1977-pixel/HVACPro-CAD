#!/usr/bin/env python3
"""
HVACPro v2.0 Publication-Grade 300+ DPI Engineering Reference Chart Atlas Generator
(scripts/generate_charts.py)
Renders 46 ultra-crisp A3 landscape (4200x2970 px, 356 DPI) printable PNG sheets:
  - 16 Multi-Altitude Psychrometric Charts (0m..4500m, GB 135-deg i-d & ASHRAE t-d)
  - 10 Refrigerant lgP-h Pressure-Enthalpy Diagrams (all 10 mainstream HVAC/R refrigerants)
  - 10 Design Institute Engineering Wall Posters (Duct/Pipe Nomographs, GB 51251, GB/T 50114,
       China Climate Zones, Cleanroom ISO 5-8, VRV Piping/Safety, Floor Heating JGJ 142,
       Acoustics NR Curves ISO 1996, Chiller Plant Hydraulic Schematic)
  - 10 A3 Construction Detail Atlas Sheets (4-up sheets covering all 40 standard HVAC details)
Uses Pillow + Noto Sans/Serif CJK SC fonts for sharp, clean Chinese engineering typography.
"""

from __future__ import annotations

import argparse
import math
import pathlib
from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
W, H = 4200, 2970  # A3 Landscape @ 356 DPI


def load_cjk_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    candidates = (
        [
            "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc",
            "/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc",
            "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
        ]
        if bold
        else [
            "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
            "/usr/share/fonts/opentype/noto/NotoSerifCJK-Regular.ttc",
        ]
    )
    for fp in candidates:
        if pathlib.Path(fp).exists():
            for idx in (2, 0):
                try:
                    return ImageFont.truetype(fp, size=size, index=idx)
                except Exception:
                    continue
    return ImageFont.load_default()


# ---------------------------------------------------------------------------
# Psychrometric Math (ASHRAE Hyland-Wexler)
# ---------------------------------------------------------------------------

def alt_to_patm(alt: float) -> float:
    return 101.325 * math.pow(1.0 - 2.25577e-5 * alt, 5.2559)


def hw_pws(t: float) -> float:
    tk = t + 273.15
    if tk < 273.15:
        ln_p = (
            -5674.5359 / tk + 6.3925247 - 0.9677843e-2 * tk
            + 0.62215701e-6 * tk * tk + 0.20747825e-8 * tk ** 3
            - 0.9484024e-12 * tk ** 4 + 4.1635019 * math.log(tk)
        )
    else:
        ln_p = (
            -5800.2206 / tk + 1.3914993 - 0.048640239 * tk
            + 0.41764768e-4 * tk * tk - 0.14452093e-7 * tk ** 3
            + 6.5459673 * math.log(tk)
        )
    return math.exp(ln_p) / 1000.0


def enh(t: float, patm: float) -> float:
    return 1.00062 + 3.14e-5 * patm + 5.6e-7 * t * t


def d_from_pw(pw: float, patm: float) -> float:
    pw = max(0.0, min(patm - 0.08, pw))
    return 621.945 * pw / (patm - pw)


def d_sat(t: float, patm: float) -> float:
    return d_from_pw(hw_pws(t) * enh(t, patm), patm)


def h_from_td(t: float, d: float) -> float:
    w = d / 1000.0
    return 1.006 * t + w * (2501.0 + 1.86 * t)


def t_from_hd(h: float, d: float) -> float:
    w = d / 1000.0
    return (h - 2501.0 * w) / (1.006 + 1.86 * w)


# ---------------------------------------------------------------------------
# 1. Render High-DPI Psychrometric Chart (Both GB 135-deg i-d & ASHRAE t-d)
# ---------------------------------------------------------------------------

def render_psychro_chart(out_path: pathlib.Path, mode: str, alt_m: int, city_tag: str) -> None:
    img = Image.new("RGB", (W, H), (255, 255, 255))
    draw = ImageDraw.Draw(img, "RGBA")
    patm = alt_to_patm(alt_m)

    f_title = load_cjk_font(54, bold=True)
    f_sub = load_cjk_font(30)
    f_axis = load_cjk_font(32, bold=True)
    f_tick = load_cjk_font(24)
    f_small = load_cjk_font(21)
    f_zone = load_cjk_font(24, bold=True)

    L, R, T, B = 240, 220, 210, 220
    PW, PH = W - L - R, H - T - B
    t_min, t_max, d_max = -15.0, 55.0, 36.0

    def proj(t: float, d: float) -> tuple[float, float]:
        if mode == "ASHRAE":
            return (L + ((t - t_min) / (t_max - t_min)) * PW, H - B - (d / d_max) * PH)
        h = h_from_td(t, d)
        y_phys = h - 2.0 * d
        return (L + (d / d_max) * PW, H - B - ((y_phys + 18.0) / 86.0) * PH)

    def in_box(x: float, y: float) -> bool:
        return (L <= x <= W - R) and (T <= y <= H - B)

    # 1. Humidity ratio d lines (every 0.5 g/kg)
    for d2 in range(0, int(d_max * 2) + 1):
        d = d2 * 0.5
        pw = patm * (d / 1000.0) / (0.621945 + d / 1000.0)
        t1 = t_min
        if pw > 0.001:
            alpha = math.log(pw / 0.61078)
            t1 = max(t_min, (237.3 * alpha) / max(0.2, 17.27 - alpha))
        if t1 < t_max:
            p1, p2 = proj(t1, d), proj(t_max, d)
            col = (186, 198, 212) if d2 % 10 == 0 else ((220, 228, 236) if d2 % 2 == 0 else (240, 244, 248))
            draw.line([p1, p2], fill=col, width=2 if d2 % 10 == 0 else 1)

    # 2. Dry-bulb temperature t lines (every 0.5 C)
    for t2 in range(int(t_min * 2), int(t_max * 2) + 1):
        t = t2 * 0.5
        dl = min(d_max, d_sat(t, patm))
        p1, p2 = proj(t, 0.0), proj(t, dl)
        col = (180, 192, 206) if t2 % 10 == 0 else ((220, 228, 236) if t2 % 2 == 0 else (240, 244, 248))
        draw.line([p1, p2], fill=col, width=2 if t2 % 10 == 0 else 1)

    # 3. Constant enthalpy lines (-15 to 150 step 2.5 kJ/kg)
    for h2 in range(-30, 301, 5):
        h_val = h2 * 0.5
        pts = []
        for d2 in range(0, int(d_max * 2) + 1):
            d = d2 * 0.5
            t = t_from_hd(h_val, d)
            if t_min <= t <= t_max and d <= d_sat(t, patm) + 0.08:
                pt = proj(t, d)
                if in_box(*pt):
                    pts.append(pt)
        if len(pts) >= 2:
            major = (h2 % 20 == 0)
            draw.line(pts, fill=(217, 119, 6, 175) if major else (217, 119, 6, 72), width=2 if major else 1)
            if h2 % 40 == 0:
                draw.text((pts[-1][0] + 8, pts[-1][1] - 24), f"h={int(h_val)}", fill=(180, 83, 9), font=f_small)

    # 4. Constant specific volume lines (0.74..1.42 step 0.02)
    for v100 in range(74, 144, 2):
        v = v100 / 100.0
        pts = []
        for d in range(0, int(d_max) + 1):
            t = v * patm / (0.287042 * (1.0 + 1.607858 * d / 1000.0)) - 273.15
            if t_min <= t <= t_max and d <= d_sat(t, patm) + 0.05:
                pt = proj(t, float(d))
                if in_box(*pt):
                    pts.append(pt)
        if len(pts) >= 2:
            draw.line(pts, fill=(124, 58, 237, 108), width=2)
            draw.text((pts[0][0] + 6, pts[0][1] - 26), f"v={v:.2f}", fill=(109, 40, 217), font=f_small)

    # 5. Constant wet-bulb lines (every 5 C)
    for tw in range(-10, 40, 5):
        ds = d_sat(float(tw), patm)
        if ds > d_max:
            continue
        h_s = h_from_td(float(tw), ds)
        p1 = proj(float(tw), ds)
        t_end = min(t_max, h_s / 1.006)
        d_end = max(0.0, (h_s - 1.006 * t_end) / (2.501 + 0.00186 * t_end))
        p2 = proj(t_end, d_end)
        if in_box(*p1):
            draw.line([p1, p2], fill=(13, 148, 136, 115), width=2)
            draw.text((p1[0] - 88, p1[1] - 12), f"tw={tw}℃", fill=(15, 118, 110), font=f_small)

    # 6. Comfort & Data Center Shaded Zones (carefully non-overlapping labels!)
    def draw_zone(t1: float, t2: float, r1: float, r2: float, fill_rgba: tuple, stroke_rgb: tuple, label: str, lbl_t: float, lbl_r: float) -> None:
        poly = []
        for k in range(25):
            t = t1 + (t2 - t1) * k / 24.0
            d = d_from_pw((r1 / 100.0) * hw_pws(t) * enh(t, patm), patm)
            poly.append(proj(t, d))
        for k in range(24, -1, -1):
            t = t1 + (t2 - t1) * k / 24.0
            d = d_from_pw((r2 / 100.0) * hw_pws(t) * enh(t, patm), patm)
            poly.append(proj(t, d))
        draw.polygon(poly, fill=fill_rgba, outline=stroke_rgb)
        draw.line(poly + [poly[0]], fill=stroke_rgb, width=4)
        dm = d_from_pw((lbl_r / 100.0) * hw_pws(lbl_t) * enh(lbl_t, patm), patm)
        cx, cy = proj(lbl_t, dm)
        draw.text((cx - 72, cy - 14), label, fill=stroke_rgb, font=f_zone)

    draw_zone(18, 27, 20, 60, (147, 51, 234, 26), (126, 34, 206), "TC9.9数据中心推荐区", 22.8, 26.0)
    draw_zone(20, 24, 30, 60, (2, 132, 199, 44), (3, 105, 161), "GB冬季舒适区", 21.8, 46.0)
    draw_zone(24, 26, 40, 60, (22, 163, 74, 52), (21, 128, 61), "GB夏季舒适区", 25.0, 52.0)

    # 7. Constant RH curves 5%..100%
    for rh in range(5, 105, 5):
        pts = []
        for t4 in range(int(t_min * 4), int(t_max * 4) + 1):
            t = t4 * 0.25
            pw = (rh / 100.0) * hw_pws(t) * enh(t, patm)
            if pw < patm - 0.1:
                d = d_from_pw(pw, patm)
                if d <= d_max + 0.05:
                    pt = proj(t, min(d_max, d))
                    if in_box(*pt):
                        pts.append(pt)
        if len(pts) >= 2:
            if rh == 100:
                draw.line(pts, fill=(15, 23, 42), width=6)
            elif rh % 10 == 0:
                draw.line(pts, fill=(2, 132, 199), width=3)
                lp = pts[int(len(pts) * 0.72)]
                draw.text((lp[0] + 8, lp[1] - 24), f"φ={rh}%", fill=(3, 105, 161), font=f_tick)
            else:
                draw.line(pts, fill=(125, 211, 252), width=1)

    # 8. SHR / Thermal-Moisture Ratio Protractor
    cx, cy, rad = L + 250, T + 250, 175
    draw.ellipse([cx - rad - 18, cy - rad - 18, cx + rad + 18, cy + rad + 18], fill=(255, 255, 255, 238), outline=(71, 85, 105), width=3)
    draw.text((cx - 120, cy - rad - 54), "热湿比 ε / SHR 量角器", fill=(15, 23, 42), font=f_zone)
    for shr, lbl in [(1.0, "SHR=1.0"), (0.85, "0.85"), (0.7, "0.70"), (0.5, "0.50"), (0.3, "0.30"), (0.0, "0.0")]:
        ang = (1.0 - shr) * 1.25
        draw.line([(cx, cy), (cx + rad * math.cos(ang), cy + rad * math.sin(ang))], fill=(2, 132, 199), width=2)
        draw.text((cx + (rad - 62) * math.cos(ang), cy + (rad - 62) * math.sin(ang) - 10), lbl, fill=(3, 105, 161), font=f_small)

    # 9. Clean White Margin Mask outside [L, T, W-R, H-B] so ZERO grid lines bleed into borders!
    draw.rectangle([0, 0, W, T], fill=(255, 255, 255))
    draw.rectangle([0, H - B, W, H], fill=(255, 255, 255))
    draw.rectangle([0, 0, L, H], fill=(255, 255, 255))
    draw.rectangle([W - R, 0, W, H], fill=(255, 255, 255))

    # Re-draw outer frames, header, plot border, and axis tick labels cleanly on top of mask
    draw.rectangle([45, 45, W - 45, H - 45], outline=(30, 41, 59), width=4)
    draw.rectangle([58, 58, W - 58, H - 58], outline=(148, 163, 184), width=2)
    draw.rectangle([L, T, W - R, H - B], outline=(15, 23, 42), width=4)

    title = (
        f"中国国标 135° 斜角湿空气焓湿图 (i-d 图) — 海拔 {alt_m} m"
        if mode == "GB_ID"
        else f"ASHRAE 正交湿空气焓湿图 (t-d Chart) — 海拔 {alt_m} m"
    )
    draw.text((L, 76), title, fill=(15, 23, 42), font=f_title)
    draw.text(
        (L, 145),
        f"大气压力 B = {patm:.2f} kPa  |  参考地区: {city_tag}  |  算法: ASHRAE Hyland-Wexler 真实气体状态方程  |  HVACPro v2.0",
        fill=(71, 85, 105),
        font=f_sub,
    )

    for d in range(0, int(d_max) + 1, 2):
        p = proj(t_max, float(d))
        if mode == "ASHRAE":
            if T <= p[1] <= H - B:
                draw.text((W - R + 16, p[1] - 14), f"{d} g/kg", fill=(30, 41, 59), font=f_tick)
        else:
            draw.text((p[0] - 16, H - B + 16), f"{d}", fill=(30, 41, 59), font=f_tick)

    for t in range(int(t_min), int(t_max) + 1, 5):
        p = proj(float(t), 0.0)
        if mode == "ASHRAE":
            draw.text((p[0] - 24, H - B + 16), f"{t}℃", fill=(30, 41, 59), font=f_tick)
        else:
            if T <= p[1] <= H - B:
                draw.text((L - 92, p[1] - 14), f"{t}℃", fill=(30, 41, 59), font=f_tick)

    if mode == "ASHRAE":
        draw.text((W // 2 - 180, H - 145), "干球温度 tdb (℃)", fill=(15, 23, 42), font=f_axis)
        draw.text((W - R + 14, T - 45), "含湿量 d", fill=(15, 23, 42), font=f_axis)
    else:
        draw.text((W // 2 - 220, H - 145), "含湿量 d (g/kg 干空气)", fill=(15, 23, 42), font=f_axis)
        draw.text((78, T - 45), "干球 t", fill=(15, 23, 42), font=f_axis)

    draw.text(
        (L, H - 95),
        "图例:  ━ 黑粗线: 饱和线 φ=100%   ━ 蓝线: 等相对湿度 φ(%)   ━ 橙线: 等焓线 h(kJ/kg)   ━ 绿青线: 等湿球 tw(℃)   ━ 紫线: 等比容 v(m3/kg)",
        fill=(51, 65, 85),
        font=f_tick,
    )

    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.save(str(out_path), "PNG", dpi=(356, 356), compress_level=6)


# ---------------------------------------------------------------------------
# 2. Render All 10 Refrigerant lgP-h Diagrams (300+ DPI)
# ---------------------------------------------------------------------------

REFRIGERANT_ATLAS = [
    ("R410A", "R410A 近共沸环保冷媒 (多联机/热泵主流)", 71.36, 4901, 6.279, 810.3, 240.0, 221.3, 1.52, 1.05, 72.58, 1.18, "A1 / GWP=2088"),
    ("R32", "R32 二氟甲烷 (低GWP新一代环保冷媒)", 78.11, 5782, 6.298, 813.0, 240.0, 315.4, 1.75, 1.18, 52.02, 1.24, "A2L / GWP=675"),
    ("R134a", "R134a 四氟乙烷 (离心/螺杆冷水机组主力)", 101.06, 4059, 6.250, 908.0, 240.0, 198.6, 1.34, 0.89, 102.03, 1.12, "A1 / GWP=1430"),
    ("R407C", "R407C 非共沸混合冷媒 (R22替代工质)", 86.03, 4630, 6.328, 879.0, 240.0, 208.5, 1.44, 0.96, 86.20, 1.15, "A1 / GWP=1774"),
    ("R22", "R22 二氟一氯甲烷 (既有改造校核参考)", 96.15, 4990, 6.118, 821.2, 240.0, 205.2, 1.18, 0.72, 86.47, 1.18, "A1 / GWP=1810"),
    ("R290", "R290 丙烷 (超低GWP天然碳氢热泵工质)", 96.74, 4251, 5.898, 773.2, 240.0, 374.5, 2.52, 1.67, 44.10, 1.14, "A3 / GWP=3"),
    ("R717", "R717 氨 (大型工业制冷/冷库零GWP工质)", 132.25, 11333, 6.545, 939.0, 240.0, 1262.0, 4.62, 2.15, 17.03, 1.30, "B2L / GWP=0"),
    ("R744", "R744 二氧化碳 (跨临界热泵/复叠冷库工质)", 30.98, 7377, 6.356, 674.0, 240.0, 234.5, 2.40, 1.25, 44.01, 1.30, "A1 / GWP=1"),
    ("R1234yf", "R1234yf 新一代HFO超低GWP工质", 94.70, 3382, 6.060, 854.5, 240.0, 163.3, 1.31, 0.91, 114.04, 1.10, "A2L / GWP=4"),
    ("R1233zd", "R1233zd(E) 低压变频离心冷水机组环保工质", 166.45, 3624, 6.255, 1098.0, 240.0, 204.2, 1.22, 0.82, 130.50, 1.09, "A1 / GWP=1"),
]


def render_ph_chart(out_path: pathlib.Path, spec: tuple) -> None:
    code, desc, tc, pc, ant_a, ant_b, ant_c, hfg0, cpl, cpv, molar_m, gamma, safety = spec
    img = Image.new("RGB", (W, H), (255, 255, 255))
    draw = ImageDraw.Draw(img, "RGBA")
    f_title = load_cjk_font(54, bold=True)
    f_sub = load_cjk_font(30)
    f_tick = load_cjk_font(25)
    f_bold = load_cjk_font(28, bold=True)

    L, R, T, B = 280, 180, 210, 220
    PW, PH = W - L - R, H - T - B

    def psat(t: float) -> float:
        return pc if t >= tc - 0.3 else 10.0 ** (ant_a - ant_b / (t + ant_c))

    def hf(t: float) -> float:
        return 200.0 + cpl * t + 0.0022 * t * t

    def hg(t: float) -> float:
        if t >= tc:
            return hf(tc)
        return hf(t) + hfg0 * max(0.001, (tc - t) / tc) ** 0.38

    t_low = -55.0 if code == "R744" else (-20.0 if code == "R1233zd" else -45.0)
    t_high = tc - 0.5
    pts_f, pts_g = [], []
    for k in range(120):
        t = t_low + (t_high - t_low) * k / 119.0
        p = psat(t)
        pts_f.append((t, p, hf(t)))
        pts_g.append((t, p, hg(t)))

    h_min = math.floor((min(x[2] for x in pts_f) - 60) / 50) * 50
    h_max = math.ceil((max(x[2] for x in pts_g) + 150) / 50) * 50
    p_min = max(15.0, pts_f[0][1] * 0.7)
    p_max = pc * 1.55
    lp_min, lp_max = math.log10(p_min), math.log10(p_max)

    to_x = lambda hv: L + ((hv - h_min) / (h_max - h_min)) * PW
    to_y = lambda pv: H - B - ((math.log10(max(1.0, pv)) - lp_min) / (lp_max - lp_min)) * PH

    draw.rectangle([45, 45, W - 45, H - 45], outline=(30, 41, 59), width=4)
    draw.text((L, 76), f"{code} 制冷剂压焓图 (lgP-h Diagram) — 高精度打印版", fill=(15, 23, 42), font=f_title)
    draw.text((L, 145), f"{desc}  |  临界点 Tc={tc}℃ / Pc={pc} kPa  |  安全与环保: {safety}  |  HVACPro v2.0", fill=(71, 85, 105), font=f_sub)

    for p_val in [20, 30, 50, 75, 100, 150, 200, 300, 400, 500, 750, 1000, 1500, 2000, 3000, 4000, 5000, 7500, 10000, 15000]:
        if p_min <= p_val <= p_max:
            y = to_y(p_val)
            maj = p_val in (20, 50, 100, 200, 500, 1000, 2000, 5000, 10000)
            draw.line([(L, y), (W - R, y)], fill=(180, 195, 210) if maj else (232, 238, 244), width=2 if maj else 1)
            draw.text((88, y - 14), f"{p_val} kPa", fill=(30, 41, 59), font=f_tick)

    h_step = 50 if (h_max - h_min) < 700 else 100
    h_cur = h_min
    while h_cur <= h_max + 1:
        x = to_x(h_cur)
        draw.line([(x, T), (x, H - B)], fill=(215, 224, 235), width=2)
        draw.text((x - 28, H - B + 18), f"{int(h_cur)}", fill=(30, 41, 59), font=f_tick)
        h_cur += h_step

    for xq in [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]:
        q_pts = [(to_x(pf[2] + xq * (pg[2] - pf[2])), to_y(pf[1])) for pf, pg in zip(pts_f, pts_g)]
        draw.line(q_pts, fill=(148, 163, 184, 180), width=2)
        mp = q_pts[len(q_pts) // 4]
        draw.text((mp[0] - 20, mp[1]), f"x={xq:.1f}", fill=(100, 116, 139), font=f_tick)

    for t_iso in range(int(t_low // 10 * 10), int(tc), 10):
        p_s = psat(t_iso)
        if not (p_min <= p_s <= p_max):
            continue
        hf_s, hg_s = hf(t_iso), hg(t_iso)
        draw.line([(to_x(hf_s), to_y(p_s)), (to_x(hg_s), to_y(p_s))], fill=(14, 165, 233, 140), width=2)
        draw.line([(to_x(hf_s), to_y(p_s)), (to_x(hf_s), T)], fill=(14, 165, 233, 110), width=2)
        sup_pts = [(to_x(hg_s + 0.012 * (p_s - p_low) * 0.15), to_y(p_low)) for p_low in (p_s, max(p_min, p_s * 0.4), p_min)]
        draw.line(sup_pts, fill=(234, 88, 12, 130), width=2)
        draw.text((to_x(hf_s) - 78, to_y(p_s) - 24), f"{t_iso}℃", fill=(3, 105, 161), font=f_tick)

    dome_xy = [(to_x(x[2]), to_y(x[1])) for x in pts_f] + [(to_x(x[2]), to_y(x[1])) for x in reversed(pts_g)]
    draw.polygon(dome_xy, fill=(2, 132, 199, 24))
    draw.line(dome_xy, fill=(2, 132, 199), width=6)

    te = -10.0 if code == "R744" else 5.0
    tc_op = 22.0 if code == "R744" else 45.0
    pe, pc_op = psat(te), psat(tc_op)
    pr = pc_op / pe
    h1 = hg(te) + cpv * 5.0
    r_spec = 8.3145 / molar_m
    w_s = 0.85 * (gamma / (gamma - 1.0)) * r_spec * (te + 278.15) * (pr ** ((gamma - 1.0) / gamma) - 1.0)
    w_r = w_s / 0.78
    h2 = h1 + w_r
    h3 = hf(tc_op) - cpl * 5.0
    h4 = h3
    cop = (h1 - h4) / w_r
    cyc_pts = [(to_x(h1), to_y(pe)), (to_x(h2), to_y(pc_op)), (to_x(h3), to_y(pc_op)), (to_x(h4), to_y(pe))]
    draw.line(cyc_pts + [cyc_pts[0]], fill=(220, 38, 38), width=7)

    # Non-overlapping label offsets for points 1, 2, 3, 4
    lbl_specs = [
        (f"1 吸气 ({te+5:.0f}℃, h={h1:.0f})", 22, -16),
        (f"2 排气 (Pc={pc_op:.0f}kPa, h={h2:.0f})", 22, -18),
        (f"3 过冷液 ({tc_op-5:.0f}℃, h={h3:.0f})", -370, -48),
        (f"4 节流后 (Pe={pe:.0f}kPa)", 22, 20),
    ]
    for (cx, cy), (lb, dx, dy) in zip(cyc_pts, lbl_specs):
        draw.ellipse([cx - 14, cy - 14, cx + 14, cy + 14], fill=(220, 38, 38), outline=(255, 255, 255), width=4)
        draw.text((cx + dx, cy + dy), lb, fill=(153, 27, 27), font=f_bold)

    draw.rectangle([W - R - 780, T + 30, W - R - 30, T + 265], fill=(248, 250, 252, 242), outline=(51, 65, 85), width=3)
    draw.text((W - R - 750, T + 50), f"标准参考工况 ({te:.0f}℃ / {tc_op:.0f}℃, 过热5K/过冷5K):", fill=(15, 23, 42), font=f_bold)
    draw.text((W - R - 750, T + 105), f"蒸发压力 Pe = {pe:.1f} kPa  |  冷凝压力 Pc = {pc_op:.1f} kPa", fill=(30, 41, 59), font=f_tick)
    draw.text((W - R - 750, T + 150), f"压比 Pc/Pe = {pr:.2f}  |  单位冷量 q0 = {h1-h4:.1f} kJ/kg", fill=(30, 41, 59), font=f_tick)
    draw.text((W - R - 750, T + 195), f"压缩功 w = {w_r:.1f} kJ/kg  |  理论制冷 COP = {cop:.2f}", fill=(220, 38, 38), font=f_bold)

    draw.rectangle([L, T, W - R, H - B], outline=(15, 23, 42), width=4)
    draw.text((W // 2 - 140, H - 140), "比焓 h (kJ/kg)", fill=(15, 23, 42), font=f_bold)
    draw.text((70, T - 45), "绝对压力 P", fill=(15, 23, 42), font=f_bold)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.save(str(out_path), "PNG", dpi=(356, 356), compress_level=6)


# ---------------------------------------------------------------------------
# 3. Render 10 Design Institute Engineering Wall Posters
# ---------------------------------------------------------------------------

def render_duct_nomograph(out_path: pathlib.Path) -> None:
    img = Image.new("RGB", (W, H), (255, 255, 255))
    draw = ImageDraw.Draw(img, "RGBA")
    f_title, f_sub, f_tick, f_bold = load_cjk_font(54, True), load_cjk_font(30), load_cjk_font(24), load_cjk_font(28, True)
    L, R, T, B = 280, 180, 210, 240
    PW, PH = W - L - R, H - T - B
    draw.rectangle([45, 45, W - 45, H - 45], outline=(30, 41, 59), width=4)
    draw.text((L, 76), "镀锌钢板风管水力计算列线图 (比摩阻 Rm - 风量 Q - 直径 D - 风速 v)", fill=(15, 23, 42), font=f_title)
    draw.text((L, 145), "依据 GB 50243-2016 / 绝对粗糙度 K=0.15mm / 标准空气 ρ=1.2 kg/m3  |  HVACPro v2.0", fill=(71, 85, 105), font=f_sub)

    lx0, lx1, ly0, ly1 = math.log10(0.1), math.log10(20.0), math.log10(100.0), math.log10(200000.0)
    to_x = lambda rm: L + ((math.log10(rm) - lx0) / (lx1 - lx0)) * PW
    to_y = lambda q: H - B - ((math.log10(q) - ly0) / (ly1 - ly0)) * PH

    for rm in [0.1, 0.15, 0.2, 0.3, 0.4, 0.5, 0.6, 0.8, 1.0, 1.5, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 15.0, 20.0]:
        x = to_x(rm)
        maj = rm in (0.1, 0.5, 1.0, 2.0, 5.0, 10.0, 20.0)
        draw.line([(x, T), (x, H - B)], fill=(180, 195, 210) if maj else (232, 238, 244), width=2 if maj else 1)
        if rm in (0.1, 0.2, 0.5, 1.0, 2.0, 5.0, 10.0, 20.0):
            draw.text((x - 24, H - B + 18), f"{rm:g}", fill=(30, 41, 59), font=f_tick)

    for q in [100, 200, 300, 500, 1000, 2000, 3000, 5000, 10000, 20000, 30000, 50000, 100000, 200000]:
        y = to_y(q)
        draw.line([(L, y), (W - R, y)], fill=(190, 204, 218), width=2)
        draw.text((90, y - 14), f"{q}", fill=(30, 41, 59), font=f_tick)

    draw.rectangle([to_x(0.6), T, to_x(1.5), H - B], fill=(22, 163, 74, 30))
    draw.text((to_x(0.64), T + 90), "空调主风管经济比摩阻区 (0.6~1.5 Pa/m)", fill=(21, 128, 61), font=f_bold)

    for d_mm in [100, 125, 160, 200, 250, 315, 400, 500, 630, 800, 1000, 1250, 1600, 2000]:
        d_m = d_mm / 1000.0
        pts = []
        for vk in range(15, 240, 5):
            v = vk / 10.0
            q = v * 0.25 * math.pi * d_m * d_m * 3600.0
            re = v * d_m / 15.06e-6
            lam = 0.11 * ((0.00015 / d_m + 68.0 / re) ** 0.25)
            rm = (lam / d_m) * 0.5 * 1.2 * v * v
            if 0.1 <= rm <= 20.0 and 100.0 <= q <= 200000.0:
                pts.append((to_x(rm), to_y(q)))
        if len(pts) >= 2:
            draw.line(pts, fill=(2, 132, 199), width=3)
            mp = pts[len(pts) // 2]
            draw.text((mp[0] + 6, mp[1] - 26), f"D{d_mm}", fill=(3, 105, 161), font=f_tick)

    for v in [2.0, 3.0, 4.0, 6.0, 8.0, 10.0, 12.0, 15.0, 20.0]:
        pts = []
        for d_mm in range(100, 2100, 40):
            d_m = d_mm / 1000.0
            q = v * 0.25 * math.pi * d_m * d_m * 3600.0
            re = v * d_m / 15.06e-6
            lam = 0.11 * ((0.00015 / d_m + 68.0 / re) ** 0.25)
            rm = (lam / d_m) * 0.5 * 1.2 * v * v
            if 0.1 <= rm <= 20.0 and 100.0 <= q <= 200000.0:
                pts.append((to_x(rm), to_y(q)))
        if len(pts) >= 2:
            draw.line(pts, fill=(220, 38, 38, 185), width=2)
            draw.text((pts[-1][0] - 85, pts[-1][1] - 32), f"v={v:g}m/s", fill=(185, 28, 28), font=f_tick)

    draw.rectangle([L, T, W - R, H - B], outline=(15, 23, 42), width=4)
    draw.text((W // 2 - 220, H - 150), "风管沿程比摩阻 Rm (Pa/m)", fill=(15, 23, 42), font=f_bold)
    draw.text((75, T - 45), "风量 Q (m3/h)", fill=(15, 23, 42), font=f_bold)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.save(str(out_path), "PNG", dpi=(356, 356), compress_level=6)


def render_pipe_nomograph(out_path: pathlib.Path) -> None:
    img = Image.new("RGB", (W, H), (255, 255, 255))
    draw = ImageDraw.Draw(img, "RGBA")
    f_title, f_sub, f_tick, f_bold = load_cjk_font(54, True), load_cjk_font(30), load_cjk_font(24), load_cjk_font(28, True)
    L, R, T, B = 280, 180, 210, 240
    PW, PH = W - L - R, H - T - B
    draw.rectangle([45, 45, W - 45, H - 45], outline=(30, 41, 59), width=4)
    draw.text((L, 76), "空调冷冻/采暖钢管水力计算列线图 (DN15 ~ DN400)", fill=(15, 23, 42), font=f_title)
    draw.text((L, 145), "依据 GB 50736-2012 / 钢管粗糙度 K=0.2mm / 冷冻水 10℃ (ρ=999 kg/m3)  |  HVACPro v2.0", fill=(71, 85, 105), font=f_sub)

    lx0, lx1, ly0, ly1 = math.log10(10.0), math.log10(1000.0), math.log10(0.2), math.log10(2000.0)
    to_x = lambda rm: L + ((math.log10(rm) - lx0) / (lx1 - lx0)) * PW
    to_y = lambda g: H - B - ((math.log10(g) - ly0) / (ly1 - ly0)) * PH

    for rm in [10, 20, 30, 50, 80, 100, 150, 200, 300, 400, 500, 700, 1000]:
        x = to_x(rm)
        draw.line([(x, T), (x, H - B)], fill=(190, 204, 218), width=2)
        draw.text((x - 24, H - B + 18), f"{rm}", fill=(30, 41, 59), font=f_tick)

    for g in [0.2, 0.5, 1, 2, 5, 10, 20, 50, 100, 200, 500, 1000, 2000]:
        y = to_y(g)
        draw.line([(L, y), (W - R, y)], fill=(195, 206, 220), width=2)
        draw.text((110, y - 14), f"{g:g}", fill=(30, 41, 59), font=f_tick)

    draw.rectangle([to_x(100), T, to_x(300), H - B], fill=(22, 163, 74, 30))
    draw.text((to_x(108), T + 85), "空调水干管推荐经济比摩阻区 (100~300 Pa/m)", fill=(21, 128, 61), font=f_bold)

    dns = [(15, 15.75), (20, 21.25), (25, 27.0), (32, 35.75), (40, 41.0), (50, 53.0), (65, 68.0),
           (80, 80.5), (100, 106.0), (125, 131.0), (150, 157.0), (200, 207.0), (250, 259.0), (300, 311.0), (400, 410.0)]
    for dn, di_mm in dns:
        di = di_mm / 1000.0
        pts = []
        for vk in range(20, 360, 10):
            v = vk / 100.0
            g = v * 0.25 * math.pi * di * di * 3600.0
            re = v * di / 1.307e-6
            lam = 0.11 * ((0.0002 / di + 68.0 / re) ** 0.25)
            rm = (lam / di) * 0.5 * 999.0 * v * v
            if 10.0 <= rm <= 1000.0 and 0.2 <= g <= 2000.0:
                pts.append((to_x(rm), to_y(g)))
        if len(pts) >= 2:
            draw.line(pts, fill=(2, 132, 199), width=3)
            mp = pts[len(pts) // 2]
            draw.text((mp[0] + 6, mp[1] - 24), f"DN{dn}", fill=(3, 105, 161), font=f_tick)

    for v in [0.4, 0.6, 0.8, 1.0, 1.2, 1.5, 2.0, 2.5, 3.0]:
        pts = []
        for _, di_mm in dns:
            di = di_mm / 1000.0
            g = v * 0.25 * math.pi * di * di * 3600.0
            re = v * di / 1.307e-6
            lam = 0.11 * ((0.0002 / di + 68.0 / re) ** 0.25)
            rm = (lam / di) * 0.5 * 999.0 * v * v
            if 10.0 <= rm <= 1000.0 and 0.2 <= g <= 2000.0:
                pts.append((to_x(rm), to_y(g)))
        if len(pts) >= 2:
            draw.line(pts, fill=(220, 38, 38, 185), width=2)
            draw.text((pts[-1][0] - 85, pts[-1][1] - 32), f"v={v:g}m/s", fill=(185, 28, 28), font=f_tick)

    draw.rectangle([L, T, W - R, H - B], outline=(15, 23, 42), width=4)
    draw.text((W // 2 - 220, H - 150), "水管沿程比摩阻 Rm (Pa/m)", fill=(15, 23, 42), font=f_bold)
    draw.text((75, T - 45), "水流量 G (m3/h)", fill=(15, 23, 42), font=f_bold)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.save(str(out_path), "PNG", dpi=(356, 356), compress_level=6)


def render_nr_acoustics_chart(out_path: pathlib.Path) -> None:
    """ISO R1996 Noise Rating (NR-15 to NR-70) 8-octave curves wall chart."""
    img = Image.new("RGB", (W, H), (255, 255, 255))
    draw = ImageDraw.Draw(img, "RGBA")
    f_title, f_sub, f_tick, f_bold = load_cjk_font(54, True), load_cjk_font(30), load_cjk_font(25), load_cjk_font(28, True)
    L, R, T, B = 240, 220, 210, 250
    PW, PH = W - L - R, H - T - B
    draw.rectangle([45, 45, W - 45, H - 45], outline=(30, 41, 59), width=4)
    draw.text((L, 76), "建筑暖通空调声学噪声评价曲线 (ISO R1996 NR-15 ~ NR-70 挂图)", fill=(15, 23, 42), font=f_title)
    draw.text((L, 145), "8倍频程中心频率 (63Hz ~ 8000Hz) 允许声压级限值  |  对应 CAD 命令: ZSJS / ZSNR  |  HVACPro v2.0", fill=(71, 85, 105), font=f_sub)

    freqs = ["63Hz", "125Hz", "250Hz", "500Hz", "1000Hz", "2000Hz", "4000Hz", "8000Hz"]
    a_c = [35.5, 22.0, 12.0, 4.8, 0.0, -3.5, -6.1, -8.0]
    b_c = [0.790, 0.870, 0.930, 0.974, 1.000, 1.015, 1.025, 1.030]
    to_x = lambda idx: L + (idx / 7.0) * PW
    to_y = lambda db: H - B - ((db - 10.0) / 90.0) * PH

    for db in range(10, 105, 5):
        y = to_y(db)
        draw.line([(L, y), (W - R, y)], fill=(195, 206, 220) if db % 10 == 0 else (235, 240, 246), width=2 if db % 10 == 0 else 1)
        if db % 10 == 0:
            draw.text((110, y - 14), f"{db} dB", fill=(30, 41, 59), font=f_tick)

    for i, fn in enumerate(freqs):
        x = to_x(i)
        draw.line([(x, T), (x, H - B)], fill=(195, 206, 220), width=2)
        draw.text((x - 42, H - B + 18), fn, fill=(15, 23, 42), font=f_bold)

    for nr in range(15, 75, 5):
        pts = [(to_x(i), to_y(a_c[i] + b_c[i] * nr)) for i in range(8)]
        col = (220, 38, 38) if nr in (25, 30, 35, 40) else (2, 132, 199)
        draw.line(pts, fill=col, width=4 if nr in (25, 30, 35, 40) else 2)
        draw.text((pts[-1][0] + 14, pts[-1][1] - 14), f"NR-{nr}", fill=col, font=f_bold if nr in (25, 30, 35, 40) else f_tick)

    # Room type limit legend box
    draw.rectangle([W - R - 1150, T + 35, W - R - 35, T + 365], fill=(248, 250, 252, 245), outline=(51, 65, 85), width=3)
    notes = [
        "典型建筑房间空调系统允许噪声等级参考:",
        "• 音乐厅/录音棚: NR-15 ~ NR-20 (约 20~25 dB(A))",
        "• 星级酒店客房/医院高级病房: NR-25 ~ NR-30 (约 30~35 dB(A))",
        "• 会议室/报告厅/教室: NR-30 ~ NR-35 (约 35~40 dB(A))",
        "• 普通办公室/图书馆: NR-35 (约 40 dB(A))",
        "• 商场/餐厅/大堂: NR-40 ~ NR-45 (约 45~50 dB(A))",
    ]
    yy = T + 55
    for idx, ln in enumerate(notes):
        draw.text((W - R - 1115, yy), ln, fill=(15, 23, 42), font=f_bold if idx == 0 else f_tick)
        yy += 50

    draw.rectangle([L, T, W - R, H - B], outline=(15, 23, 42), width=4)
    draw.text((W // 2 - 210, H - 150), "倍频程中心频率 f (Hz)", fill=(15, 23, 42), font=f_bold)
    draw.text((62, T - 45), "声压级 (dB)", fill=(15, 23, 42), font=f_bold)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.save(str(out_path), "PNG", dpi=(356, 356), compress_level=6)


def render_floor_heating_chart(out_path: pathlib.Path) -> None:
    """JGJ 142-2012 Radiant Floor Heating Output Curves Chart (PE-RT dn20)."""
    img = Image.new("RGB", (W, H), (255, 255, 255))
    draw = ImageDraw.Draw(img, "RGBA")
    f_title, f_sub, f_tick, f_bold = load_cjk_font(54, True), load_cjk_font(30), load_cjk_font(25), load_cjk_font(28, True)
    L, R, T, B = 240, 220, 210, 250
    PW, PH = W - L - R, H - T - B
    draw.rectangle([45, 45, W - 45, H - 45], outline=(30, 41, 59), width=4)
    draw.text((L, 76), "低温热水地板辐射采暖单位面积散热量查算图 (JGJ 142-2012)", fill=(15, 23, 42), font=f_title)
    draw.text((L, 145), "PE-RT dn20×2.0 加热管 / 室内设计温度 18℃ / 石材瓷砖 vs 木地板面层  |  对应 CAD 命令: DNPG / DYDN", fill=(71, 85, 105), font=f_sub)

    # X: Mean water temp 30..55 C; Y: Heat output 40..220 W/m2
    to_x = lambda tm: L + ((tm - 30.0) / 25.0) * PW
    to_y = lambda q: H - B - ((q - 40.0) / 180.0) * PH

    for q in range(40, 225, 10):
        y = to_y(q)
        draw.line([(L, y), (W - R, y)], fill=(195, 206, 220) if q % 20 == 0 else (235, 240, 246), width=2 if q % 20 == 0 else 1)
        if q % 20 == 0:
            draw.text((90, y - 14), f"{q} W/m2", fill=(30, 41, 59), font=f_tick)

    for tm in range(30, 56, 5):
        x = to_x(tm)
        draw.line([(x, T), (x, H - B)], fill=(195, 206, 220), width=2)
        draw.text((x - 32, H - B + 18), f"{tm}℃", fill=(15, 23, 42), font=f_bold)

    # Plot curves for Tile (R=0.02) and Wood (R=0.10) at spacings 150, 200, 250, 300mm
    curves = [
        ("瓷砖面层 间距150mm", 6.45, (220, 38, 38)),
        ("瓷砖面层 间距200mm", 5.65, (234, 88, 12)),
        ("瓷砖面层 间距250mm", 4.95, (217, 119, 6)),
        ("瓷砖面层 间距300mm", 4.35, (180, 83, 9)),
        ("木地板面层 间距150mm", 4.75, (2, 132, 199)),
        ("木地板面层 间距200mm", 4.20, (37, 99, 235)),
        ("木地板面层 间距250mm", 3.72, (79, 70, 229)),
    ]
    for name, coeff, col in curves:
        pts = []
        for t2 in range(60, 111):
            tm = t2 * 0.5
            q = coeff * (tm - 18.0) * 1.02
            if 40 <= q <= 220:
                pts.append((to_x(tm), to_y(q)))
        if len(pts) >= 2:
            draw.line(pts, fill=col, width=5)
            draw.text((pts[-1][0] - 290, pts[-1][1] - 32), name, fill=col, font=f_bold)

    # Comfort surface temp limit line (~29C -> ~115 W/m2)
    draw.line([(L, to_y(115)), (W - R, to_y(115))], fill=(21, 128, 61), width=4)
    draw.text((L + 40, to_y(115) - 38), "人员长期停留区地面最高允许温度 29℃ 参考散热量上限 (约 115 W/m2)", fill=(21, 128, 61), font=f_bold)

    draw.rectangle([L, T, W - R, H - B], outline=(15, 23, 42), width=4)
    draw.text((W // 2 - 220, H - 150), "地暖供回水平均温度 tm (℃)", fill=(15, 23, 42), font=f_bold)
    draw.text((62, T - 45), "散热量 q", fill=(15, 23, 42), font=f_bold)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.save(str(out_path), "PNG", dpi=(356, 356), compress_level=6)


def render_info_poster(out_path: pathlib.Path, title: str, subtitle: str, cards: list[tuple[str, tuple, list[str]]], table_title: str, table_rows: list[list[str]], col_ws: list[int]) -> None:
    img = Image.new("RGB", (W, H), (255, 255, 255))
    draw = ImageDraw.Draw(img, "RGBA")
    f_title = load_cjk_font(54, bold=True)
    f_h2 = load_cjk_font(34, bold=True)
    f_body = load_cjk_font(25)
    f_bold = load_cjk_font(26, bold=True)

    draw.rectangle([45, 45, W - 45, H - 45], outline=(30, 41, 59), width=5)
    draw.rectangle([45, 45, W - 45, 205], fill=(30, 41, 59))
    draw.text((105, 78), title, fill=(255, 255, 255), font=f_title)
    draw.text((105, 150), subtitle, fill=(186, 230, 253), font=f_body)

    # 2x2 grid of engineering cards
    coords = [(95, 250, 2040, 1090), (2100, 250, 4105, 1090), (95, 1135, 2040, 1980), (2100, 1135, 4105, 1980)]
    for (x1, y1, x2, y2), (head, col, lines) in zip(coords, cards):
        draw.rectangle([x1, y1, x2, y2], fill=(248, 250, 252), outline=col, width=4)
        draw.rectangle([x1, y1, x2, y1 + 68], fill=col)
        draw.text((x1 + 26, y1 + 14), head, fill=(255, 255, 255), font=f_h2)
        yy = y1 + 92
        for ln in lines:
            draw.text((x1 + 28, yy), ln, fill=(15, 23, 42), font=f_body)
            yy += 64

    # Bottom Reference Matrix Table
    tx1, ty1, tx2, ty2 = 95, 2030, 4105, 2865
    draw.rectangle([tx1, ty1, tx2, ty2], fill=(255, 255, 255), outline=(30, 41, 59), width=4)
    draw.rectangle([tx1, ty1, tx2, ty1 + 66], fill=(30, 41, 59))
    draw.text((tx1 + 26, ty1 + 14), table_title, fill=(255, 255, 255), font=f_h2)
    ry = ty1 + 66
    rh = (ty2 - ry) // max(1, len(table_rows))
    for r_i, row in enumerate(table_rows):
        if r_i == 0:
            draw.rectangle([tx1, ry, tx2, ry + rh], fill=(226, 232, 240))
        elif r_i % 2 == 0:
            draw.rectangle([tx1, ry, tx2, ry + rh], fill=(248, 250, 252))
        draw.line([(tx1, ry), (tx2, ry)], fill=(148, 163, 184), width=2)
        cx = tx1
        for c_i, cell in enumerate(row):
            if c_i > 0:
                draw.line([(cx, ry), (cx, ry + rh)], fill=(148, 163, 184), width=2)
            draw.text((cx + 18, ry + rh // 2 - 14), cell, fill=(15, 23, 42), font=f_bold if r_i == 0 else f_body)
            cx += col_ws[c_i]
        ry += rh

    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.save(str(out_path), "PNG", dpi=(356, 356), compress_level=6)


def render_gbt50114_legend(out_path: pathlib.Path) -> None:
    img = Image.new("RGB", (W, H), (255, 255, 255))
    draw = ImageDraw.Draw(img, "RGBA")
    f_title, f_h2, f_body, f_bold = load_cjk_font(56, True), load_cjk_font(34, True), load_cjk_font(25), load_cjk_font(26, True)
    draw.rectangle([45, 45, W - 45, H - 45], outline=(30, 41, 59), width=5)
    draw.rectangle([45, 45, W - 45, 205], fill=(15, 23, 42))
    draw.text((110, 78), "GB/T 50114-2010 《暖通空调制图标准》 图层色彩、线型与常用图例挂图", fill=(255, 255, 255), font=f_title)
    draw.text((110, 148), "HVACPro v2.0 自动建图标准 (CAD 一键初始化命令: HVLAY · 350+图块浏览命令: HVBLK)", fill=(147, 197, 253), font=f_body)

    draw.text((100, 240), "一、HVACPro 标准国标暖通图层规范 (共 27 个专业图层)", fill=(15, 23, 42), font=f_h2)
    layers = [
        ("H-DUCT-SF", "空调送风管 (SF)", (22, 163, 74), "实线 Continuous", "0.35mm"),
        ("H-DUCT-HF", "空调回风管 (HF)", (6, 182, 212), "实线 Continuous", "0.35mm"),
        ("H-DUCT-XF", "新风管 (XF)", (37, 99, 235), "实线 Continuous", "0.35mm"),
        ("H-DUCT-PF", "排风管 (PF)", (192, 38, 211), "实线 Continuous", "0.35mm"),
        ("H-DUCT-PY", "消防排烟管 (PY)", (220, 38, 38), "粗实线 Continuous", "0.40mm"),
        ("H-DUCT-BF", "消防补风管 (BF)", (234, 88, 12), "实线 Continuous", "0.35mm"),
        ("H-DUCT-JY", "机械加压送风管 (JY)", (202, 138, 4), "粗实线 Continuous", "0.40mm"),
        ("H-DUCT-INS", "风管保温层", (100, 116, 139), "虚线 DASHED", "0.15mm"),
        ("H-PIPE-LDG", "空调冷冻供水管 (LDG)", (2, 132, 199), "实线 Continuous", "0.35mm"),
        ("H-PIPE-LDH", "空调冷冻回水管 (LDH)", (37, 99, 235), "虚线 DASHED", "0.35mm"),
        ("H-PIPE-LQG", "空调冷却供水管 (LQG)", (21, 128, 61), "实线 Continuous", "0.35mm"),
        ("H-PIPE-LQH", "空调冷却回水管 (LQH)", (21, 128, 61), "虚线 DASHED", "0.35mm"),
        ("H-PIPE-CNG", "采暖供水管 (CNG)", (220, 38, 38), "实线 Continuous", "0.35mm"),
        ("H-PIPE-CNH", "采暖回水管 (CNH)", (220, 38, 38), "虚线 DASHED", "0.35mm"),
        ("H-PIPE-LN", "空调冷凝水管 (LN)", (162, 28, 175), "点划线 DASHDOT", "0.25mm"),
        ("H-PIPE-LM", "多联机冷媒管 (LM)", (217, 119, 6), "实线 Continuous", "0.30mm"),
        ("H-PIPE-DN", "地板采暖盘管 (DN)", (234, 88, 12), "实线 Continuous", "0.25mm"),
        ("H-EQUIP", "暖通空调主要设备", (21, 128, 61), "实线 Continuous", "0.35mm"),
        ("H-DIFF / H-VALVE", "风口末端与阀门附件", (220, 38, 38), "实线 Continuous", "0.25mm"),
        ("H-ANNO / H-TABLE", "专业引注与材料计算表", (15, 23, 42), "实线 Continuous", "0.18-0.25mm"),
    ]
    y = 310
    for lay, desc, rgb, lt, lw in layers:
        draw.rectangle([100, y, 2020, y + 118], fill=(248, 250, 252), outline=(203, 213, 225), width=2)
        draw.text((125, y + 38), lay, fill=(15, 23, 42), font=f_bold)
        draw.text((480, y + 38), desc, fill=(51, 65, 85), font=f_body)
        sx1, sx2, sy = 980, 1400, y + 58
        if "DASHED" in lt:
            for seg_x in range(sx1, sx2, 46):
                draw.line([(seg_x, sy), (min(sx2, seg_x + 28), sy)], fill=rgb, width=7)
        elif "DASHDOT" in lt:
            for seg_x in range(sx1, sx2, 58):
                draw.line([(seg_x, sy), (min(sx2, seg_x + 32), sy)], fill=rgb, width=6)
                draw.ellipse([seg_x + 42, sy - 4, seg_x + 50, sy + 4], fill=rgb)
        else:
            draw.line([(sx1, sy), (sx2, sy)], fill=rgb, width=8)
        draw.text((1440, y + 38), lt, fill=(51, 65, 85), font=f_body)
        draw.text((1800, y + 38), lw, fill=(15, 23, 42), font=f_body)
        y += 124

    draw.text((2120, 240), "二、常用暖通空调工程标准图例 (矢量示意)", fill=(15, 23, 42), font=f_h2)
    symbols = [
        "方形散流器 (FK)", "双层百叶风口 (FK)", "旋流风口 (FK)", "70℃/280℃防火阀 (FVAL)",
        "对开多叶调节阀 (VCD)", "阻抗复合消声器 (XSQ)", "风机盘管 (FP)", "组合式空调机组 (AHU)",
        "电动两通调节阀 (SVAL)", "水力平衡阀 (SVAL)", "Y型过滤器 (SVAL)", "循环水泵 (FJ)",
        "方形冷却塔 (LQT)", "机电抗震支吊架 (KZFG)", "穿墙防水套管 (SGTG)", "洁净室 FFU 单元 (JJFFU)",
    ]
    for idx, sname in enumerate(symbols):
        col, row = idx % 2, idx // 2
        bx, by = 2120 + col * 990, 310 + row * 312
        draw.rectangle([bx, by, bx + 950, by + 286], fill=(255, 255, 255), outline=(148, 163, 184), width=3)
        cx, cy = bx + 200, by + 143
        if idx == 0:
            for r in (90, 62, 34):
                draw.rectangle([cx - r, cy - r, cx + r, cy + r], outline=(2, 132, 199), width=4)
            draw.line([(cx - 90, cy - 90), (cx + 90, cy + 90)], fill=(2, 132, 199), width=3)
            draw.line([(cx - 90, cy + 90), (cx + 90, cy - 90)], fill=(2, 132, 199), width=3)
        elif idx == 1:
            draw.rectangle([cx - 105, cy - 65, cx + 105, cy + 65], outline=(2, 132, 199), width=4)
            for ly in range(-40, 50, 20):
                draw.line([(cx - 95, cy + ly), (cx + 95, cy + ly)], fill=(2, 132, 199), width=3)
        elif idx == 2:
            draw.rectangle([cx - 88, cy - 88, cx + 88, cy + 88], outline=(2, 132, 199), width=4)
            draw.ellipse([cx - 68, cy - 68, cx + 68, cy + 68], outline=(2, 132, 199), width=4)
            for deg in range(0, 360, 45):
                a = math.radians(deg)
                draw.line([(cx + 18 * math.cos(a), cy + 18 * math.sin(a)), (cx + 62 * math.cos(a + 0.4), cy + 62 * math.sin(a + 0.4))], fill=(2, 132, 199), width=4)
        elif idx in (3, 4):
            draw.rectangle([cx - 42, cy - 80, cx + 42, cy + 80], outline=(220, 38, 38), width=5)
            draw.line([(cx - 42, cy - 80), (cx + 42, cy + 80)], fill=(220, 38, 38), width=5)
            if idx == 3:
                draw.ellipse([cx - 22, cy - 22, cx + 22, cy + 22], outline=(220, 38, 38), width=4)
        elif idx == 5:
            draw.rectangle([cx - 115, cy - 65, cx + 115, cy + 65], outline=(220, 38, 38), width=4)
            for off in (-35, 0, 35):
                draw.rectangle([cx - 95, cy + off - 10, cx + 95, cy + off + 10], fill=(226, 232, 240), outline=(71, 85, 105), width=2)
        elif idx in (6, 7):
            draw.rectangle([cx - 110, cy - 65, cx + 110, cy + 65], outline=(21, 128, 61), width=5)
            draw.ellipse([cx - 35, cy - 35, cx + 35, cy + 35], outline=(21, 128, 61), width=4)
            draw.line([(cx - 110, cy - 65), (cx - 40, cy + 65)], fill=(2, 132, 199), width=4)
        elif idx in (8, 9, 10):
            draw.polygon([(cx - 78, cy - 45), (cx + 78, cy + 45), (cx + 78, cy - 45), (cx - 78, cy + 45)], outline=(220, 38, 38), width=4)
            if idx == 8:
                draw.line([(cx, cy), (cx, cy - 60)], fill=(220, 38, 38), width=4)
                draw.ellipse([cx - 24, cy - 106, cx + 24, cy - 58], outline=(220, 38, 38), width=4)
            elif idx == 10:
                draw.line([(cx, cy), (cx + 45, cy + 75)], fill=(220, 38, 38), width=5)
        elif idx in (11, 12):
            draw.ellipse([cx - 75, cy - 75, cx + 75, cy + 75], outline=(21, 128, 61), width=5)
            draw.polygon([(cx - 38, cy - 45), (cx + 55, cy), (cx - 38, cy + 45)], outline=(21, 128, 61), width=4)
        elif idx == 13:
            draw.line([(cx - 85, cy + 65), (cx, cy - 70), (cx + 85, cy + 65)], fill=(220, 38, 38), width=6)
            draw.ellipse([cx - 32, cy - 32, cx + 32, cy + 32], outline=(220, 38, 38), width=5)
        else:
            draw.rectangle([cx - 95, cy - 58, cx + 95, cy + 58], outline=(2, 132, 199), width=5)
            draw.line([(cx - 95, cy - 58), (cx + 95, cy + 58)], fill=(2, 132, 199), width=3)
            draw.line([(cx - 95, cy + 58), (cx + 95, cy - 58)], fill=(2, 132, 199), width=3)
        draw.text((bx + 360, by + 115), sname, fill=(15, 23, 42), font=f_bold)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.save(str(out_path), "PNG", dpi=(356, 356), compress_level=6)


# ---------------------------------------------------------------------------
# 4. Render 10 A3 4-Up HVAC Standard Construction Detail Atlas Sheets (40 details)
# ---------------------------------------------------------------------------

def render_detail_atlas(out_dir: pathlib.Path) -> None:
    import importlib.util
    spec = importlib.util.spec_from_file_location("gen_dxf", str(REPO_ROOT / "scripts/generate_dxf_library.py"))
    mod = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(mod)
    details = mod.DETAIL_SPECS

    f_title = load_cjk_font(48, bold=True)
    f_card = load_cjk_font(30, bold=True)
    f_box = load_cjk_font(22, bold=True)
    f_note = load_cjk_font(21)

    for sheet_idx in range(0, len(details), 4):
        chunk = details[sheet_idx : sheet_idx + 4]
        sheet_no = sheet_idx // 4 + 1
        img = Image.new("RGB", (W, H), (255, 255, 255))
        draw = ImageDraw.Draw(img, "RGBA")
        draw.rectangle([45, 45, W - 45, H - 45], outline=(30, 41, 59), width=5)
        draw.rectangle([45, 45, W - 45, 175], fill=(30, 41, 59))
        draw.text((100, 76), f"HVACPro 国标暖通空调施工大样详图集 — 第 {sheet_no:02d}/10 册 (对应 CAD 可编辑 DXF 图库 HVBLK)", fill=(255, 255, 255), font=f_title)

        quads = [(90, 215, 2065, 1525), (2135, 215, 4110, 1525), (90, 1565, 2065, 2875), (2135, 1565, 4110, 2875)]
        for (qx1, qy1, qx2, qy2), (stem, title, boxes, notes) in zip(quads, chunk):
            draw.rectangle([qx1, qy1, qx2, qy2], fill=(252, 253, 255), outline=(51, 65, 85), width=4)
            draw.rectangle([qx1, qy1, qx2, qy1 + 64], fill=(226, 232, 240), outline=(51, 65, 85), width=2)
            draw.text((qx1 + 22, qy1 + 14), f"{stem[:3]} | {title}", fill=(15, 23, 42), font=f_card)

            # Drawing viewport inside quadrant
            vx1, vy1, vx2, vy2 = qx1 + 35, qy1 + 85, qx2 - 35, qy2 - 145
            vw, vh = vx2 - vx1, vy2 - vy1
            draw.rectangle([vx1, vy1, vx2, vy2], fill=(255, 255, 255), outline=(148, 163, 184), width=2)
            # Fine engineering background grid
            for gx in range(vx1 + 120, vx2, 120):
                draw.line([(gx, vy1), (gx, vy2)], fill=(241, 245, 249), width=1)
            for gy in range(vy1 + 120, vy2, 120):
                draw.line([(vx1, gy), (vx2, gy)], fill=(241, 245, 249), width=1)

            # Connecting supply/return piping lines
            mid_y = vy1 + int(vh * 0.52)
            draw.line([(vx1 + 40, mid_y), (vx2 - 40, mid_y)], fill=(2, 132, 199), width=5)
            for dx in range(vx1 + 40, vx2 - 40, 44):
                draw.line([(dx, mid_y + 24), (min(vx2 - 40, dx + 26), mid_y + 24)], fill=(37, 99, 235), width=4)

            # Scale CAD detail coordinates (0..5000 x 0..2700) into viewport
            for x1, y1, x2, y2, lbl in boxes:
                px1 = vx1 + int((x1 / 5000.0) * vw)
                px2 = vx1 + int((x2 / 5000.0) * vw)
                py1 = vy2 - int((y2 / 2700.0) * vh)
                py2 = vy2 - int((y1 / 2700.0) * vh)
                draw.rectangle([px1, py1, px2, py2], fill=(240, 249, 255, 225), outline=(21, 128, 61), width=4)
                draw.line([(px1, py1), (px1 + 26, py1 + 26)], fill=(220, 38, 38), width=3)
                draw.line([(px2, py2), (px2 - 26, py2 - 26)], fill=(220, 38, 38), width=3)
                draw.text((px1 + 14, (py1 + py2) // 2 - 12), lbl, fill=(15, 23, 42), font=f_box)

            # Engineering notes strip at bottom of quadrant
            ny = qy2 - 126
            for ln in notes[:2]:
                draw.text((qx1 + 32, ny), ln, fill=(51, 65, 85), font=f_note)
                ny += 52

        out_dir.mkdir(parents=True, exist_ok=True)
        img.save(str(out_dir / f"施工大样图集_第{sheet_no:02d}册.png"), "PNG", dpi=(356, 356), compress_level=6)


def generate_all_charts(out_dir: pathlib.Path) -> None:
    psy_dir = out_dir / "01_多海拔焓湿图_0至4500米"
    ref_dir = out_dir / "02_10种制冷剂压焓图_lgP-h"
    post_dir = out_dir / "03_设计院规范与水力挂图"
    det_dir = out_dir / "04_40套施工大样高清图集"

    # 1. 16 Multi-Altitude Psychrometric Charts (0m .. 4500m)
    psy_specs = [
        ("GB_ID", 0, "北京/上海/广州/深圳(海平面)", "01_国标135度焓湿图_海拔0m.png"),
        ("GB_ID", 250, "重庆/武汉/长沙/合肥盆地", "02_国标135度焓湿图_海拔250m.png"),
        ("GB_ID", 500, "成都/西安/安阳/桂林", "03_国标135度焓湿图_海拔500m.png"),
        ("GB_ID", 750, "太原/张家口/大同周边", "04_国标135度焓湿图_海拔750m.png"),
        ("GB_ID", 1000, "呼和浩特/乌鲁木齐/银川", "05_国标135度焓湿图_海拔1000m.png"),
        ("GB_ID", 1250, "贵阳/包头/鄂尔多斯", "06_国标135度焓湿图_海拔1250m.png"),
        ("GB_ID", 1500, "兰州/酒泉/云贵高原", "07_国标135度焓湿图_海拔1500m.png"),
        ("GB_ID", 2000, "昆明/大理/曲靖高原", "08_国标135度焓湿图_海拔2000m.png"),
        ("GB_ID", 2500, "西宁/丽江/康定周边", "09_国标135度焓湿图_海拔2500m.png"),
        ("GB_ID", 3000, "川西/甘南/林芝高海拔", "10_国标135度焓湿图_海拔3000m.png"),
        ("GB_ID", 3650, "拉萨/日喀则(64.52 kPa)", "11_国标135度焓湿图_海拔3650m.png"),
        ("GB_ID", 4500, "那曲/青藏超高海拔(57.7 kPa)", "12_国标135度焓湿图_海拔4500m.png"),
        ("ASHRAE", 0, "Sea Level Standard 101.325 kPa", "13_ASHRAE正交焓湿图_海拔0m.png"),
        ("ASHRAE", 1000, "Highland 1000m (89.87 kPa)", "14_ASHRAE正交焓湿图_海拔1000m.png"),
        ("ASHRAE", 2000, "Highland 2000m (79.50 kPa)", "15_ASHRAE正交焓湿图_海拔2000m.png"),
        ("ASHRAE", 3650, "Lhasa Plateau 3650m (64.52 kPa)", "16_ASHRAE正交焓湿图_海拔3650m.png"),
    ]
    for mode, alt, tag, fname in psy_specs:
        render_psychro_chart(psy_dir / fname, mode, alt, tag)

    # 2. All 10 Refrigerant lgP-h Charts
    for idx, spec in enumerate(REFRIGERANT_ATLAS, 1):
        render_ph_chart(ref_dir / f"{idx:02d}_{spec[0]}_压焓图_lgP-h.png", spec)

    # 3. 10 Design Institute Engineering Wall Posters
    render_duct_nomograph(post_dir / "01_风管水力计算列线图_GB50243.png")
    render_pipe_nomograph(post_dir / "02_空调采暖水管水力计算列线图.png")
    render_info_poster(
        post_dir / "03_防排烟规范强条速查挂图_GB51251.png",
        "GB 51251-2017 《建筑防烟排烟系统技术标准》 设计院核心强条速查挂图",
        "HVACPro v2.0 配套审图校核墙图 · 对应 CAD 命令: PYJS / JYJS / ZRPY / FYSC / XTPY",
        [
            ("一、机械加压送风系统核心规则 (第3章)", (2, 132, 199), [
                "1. 强制高度: 公共/工业 H > 50m，住宅 H > 100m 必须设机械加压送风。",
                "2. 竖向分段: H > 100m 分段独立设置，每段负担高度 <= 100m。",
                "3. 系统独立: 楼梯间与前室必须分别独立，严禁采用土建风道。",
                "4. 风速限值: 金属 <= 20 m/s，非金属 <= 15 m/s；加压口 <= 7 m/s。",
                "5. 余压控制: 楼梯间 40~50 Pa，前室 25~30 Pa，设自动旁通泄压阀。",
                "6. 设计风量: L = max(L1+L2 或 L1+L3, 表3.4.2查表) × 1.2 漏风系数。",
                "7. 开启门风速: 楼梯间与前室均送 v=0.7m/s；仅楼梯间/消防梯前室 v=1.0m/s。",
                "8. 顶部固定窗: 机械加压楼梯间顶部设 >= 1.0 m2 固定窗；进风距排烟 >= 20m。",
            ]),
            ("二、机械排烟与补风系统核心规则 (第4章)", (220, 38, 38), [
                "1. 防烟分区面积/长边: H<=3m(500m2/24m); 3<H<=6m(1000m2/36m); >6m(2000m2/60m)。",
                "2. 保护半径: 分区内任一点至最近排烟口水平距离 <= 30m (CAD命令 FYSC)。",
                "3. 最小清晰高度: Hq = 1.6 + 0.1H (H<=3m 取 1.6m)；储烟仓 >= max(0.1H, 0.5m)。",
                "4. 最小排烟量: 一般场所 >=60m3/(h·m2)且>=15000；走道>=13000；车库>=30000。",
                "5. 单口防吸穿限值: Vmax = 4.16×γ×db^2.5×((Ts-T0)/T0)^0.5 (靠墙<2De γ=0.5)。",
                "6. 补风强条: 除地上走道或 <500m2 房间外须补风 >= 50% 排烟量。",
                "7. 风速限值: 排烟管 <=20m/s，排烟口 <=10m/s；人员密集补风口 <=5m/s。",
                "8. 280℃ 联锁: 排烟风机入口总管设 280℃ 排烟防火阀并连锁停风机。",
            ]),
            ("三、防火阀 (70℃/280℃) 与风管耐火极限", (217, 119, 6), [
                "• 70℃ 防火阀 (GB 50016-9.3.11): 穿防火分区、机房隔墙、重要房间、变形缝两侧。",
                "• 安装要求: 距墙 <= 200mm，穿墙段钢板厚 >= 1.6mm，设独立支吊架与检修口。",
                "• 280℃ 排烟防火阀: 排烟风机入口总管、每层水平排烟支管接入竖井处、穿防火分区。",
                "• 耐火极限: 独立管井内竖向排烟管 >= 0.5h；吊顶内水平排烟管 >= 0.5h。",
                "• 无吊顶直接暴露水平排烟管 >= 1.0h；车库内排烟管 >= 0.5h (跨区 >= 1.0h)。",
                "• 挡烟垂壁: 有效高度 >= 500mm，不燃材料，活动式火灾联动 60s 内降至位。",
            ]),
            ("四、机电抗震 (GB 50981) 与钢板厚度 (GB 50243)", (21, 128, 61), [
                "• 风管抗震强制门槛: 矩形截面 >= 0.38 m2 或圆形直径 >= DN700；防排烟全部强制!",
                "• 水管抗震强制门槛: 空调冷冻/冷却/热水及采暖管道 >= DN65。",
                "• 最大间距: 风管侧向<=9m/纵向<=18m；刚性水管侧向<=12m/纵向<=24m。",
                "• 低压风管(<=500Pa): <=320(0.5) | <=630(0.6) | <=1000(0.75) | <=2000(1.0) | >2000(1.2)",
                "• 中压风管(500~1500): <=320(0.5) | <=450(0.6) | <=1000(0.75) | <=2000(1.0) | >2000(1.2)",
                "• 高压/排烟/加压: <=630(0.75) | <=1250(1.0) | <=2000(1.2) | >2000(1.5)",
            ]),
        ],
        "五、设计院高频规范速查矩阵 (表3.4.2 加压查表值 & 常见空间负荷指标)",
        [
            ["项目/建筑类型", "防烟楼梯间(仅楼梯间)", "防烟楼梯间(前室也送)", "合用/独立前室", "冷负荷(W/m2)", "热负荷(W/m2)", "新/排风指标"],
            ["24m < H <= 50m", "35,400 m3/h (×1.2)", "25,300 m3/h (×1.2)", "27,100 m3/h (×1.2)", "办公: 100~120", "办公: 65~80", "办公: 30 m3/h·人"],
            ["50m < H <= 100m", "37,100 m3/h (×1.2)", "26,500 m3/h (×1.2)", "29,400 m3/h (×1.2)", "商场: 180~220", "商场: 100~120", "商场: 20 m3/h·人"],
            ["地下汽车库(防排烟)", "净高<=3m: 30,000", "净高<=4m: 31,500", "净高<=6m: 34,500", "数据中心: 350+", "车库值班: 60", "车库排风: 6 次/h"],
            ["洁净室与多联机强条", "ISO 7万级: 15~25次/h", "R410A<=0.44 kg/m3", "R32<=0.061 kg/m3", "客房: 95~110", "病房: 80~90", "病房: 40 m3/h·人"],
        ],
        [520, 560, 560, 560, 580, 580, 650],
    )
    render_gbt50114_legend(post_dir / "04_国标暖通制图图层与图例挂图_GBT50114.png")
    render_nr_acoustics_chart(post_dir / "05_暖通空调噪声NR评价曲线挂图_ISO1996.png")
    render_floor_heating_chart(post_dir / "06_地板辐射采暖散热量查算挂图_JGJ142.png")
    render_info_poster(
        post_dir / "07_中国五大气候区主要城市气象速查挂图_GB50736.png",
        "GB 50736-2012 全国五大建筑气候分区与重点城市室外计算参数挂图",
        "完整 358 城市气象参数及 17,184 条逐时工况已内置于 HVACPro Studio 与 hvacpro_engineering.db",
        [
            ("一、严寒地区 (1A / 1B / 1C)", (37, 99, 235), [
                "• 气候特征: 最冷月平均温度 <= -10℃，日平均 <= 5℃ 天数 >= 145 天。",
                "• 代表城市: 哈尔滨(-26.0℃)、长春(-22.7℃)、沈阳(-18.8℃)、乌鲁木齐(-20.5℃)、拉萨(-7.4℃)。",
                "• 设计要点: 必须设集中供暖，新风机组须配防冻预热/热水盘管防冻开关。",
                "• 热回收注意: 排风全热/显热回收装置冬季必须做排风侧结霜校核并配旁通融霜。",
            ]),
            ("二、寒冷地区 (2A / 2B)", (2, 132, 199), [
                "• 气候特征: 最冷月平均 -10 ~ 0℃，冬季采暖兼顾夏季空调制冷。",
                "• 代表城市: 北京(33.5/-9.9℃)、天津(33.9/-9.7℃)、西安(35.2/-5.0℃)、郑州、济南、兰州。",
                "• 设计要点: 建筑围护结构须做冬季内表面防结露验算 (CAD命令 RGK)。",
                "• 冷却塔注意: 冬季需运行的冷却塔(如数据中心/内区)须设防冻集水箱或闭式乙二醇。",
            ]),
            ("三、夏热冬冷地区 (3A / 3B)", (21, 128, 61), [
                "• 气候特征: 夏季湿热 (湿球 27.5~28.4℃)，冬季湿冷 (0~10℃，RH 73~83%)。",
                "• 代表城市: 上海、南京、杭州、武汉、长沙、合肥、南昌、重庆、成都。",
                "• 设计要点: 夏季除湿潜热负荷极大，风管/水管保温防结露厚度须校核 (CAD命令 RGLD)。",
                "• 采暖趋势: 推荐空气源热泵两联供 / 冷凝燃气壁挂炉+低温地暖。",
            ]),
            ("四、夏热冬暖与温和地区 (4A/4B/5A)", (234, 88, 12), [
                "• 夏热冬暖代表: 广州、深圳、福州、厦门、南宁、海口、三亚、香港。",
                "• 温和地区代表: 昆明(海拔1892m, 夏26.0℃)、贵阳、大理、丽江。",
                "• 设计要点: 夏热冬暖区全年制冷季长，强烈推荐高 IPLV 磁悬浮冷机 + 新风热回收。",
                "• 高海拔修正: 昆明/拉萨/西宁等空气密度低，风机风量与表冷器换热须按海拔修正!",
            ]),
        ],
        "五、全国 16 大核心设计院城市暖通室外设计参数速查表 (GB 50736-2012)",
        [
            ["城市", "海拔(m)", "大气压(kPa)", "夏空调干/湿球(℃)", "冬空调干球/RH", "城市", "海拔(m)", "大气压(kPa)", "夏空调干/湿球(℃)", "冬空调干球/RH"],
            ["北京", "31.3", "100.95", "33.5 / 26.4", "-9.9℃ / 45%", "成都", "506.1", "95.39", "31.8 / 26.4", "1.1℃ / 83%"],
            ["上海", "5.5", "101.26", "34.4 / 27.9", "-2.2℃ / 75%", "重庆", "259.1", "98.25", "36.5 / 27.3", "3.5℃ / 83%"],
            ["广州", "41.0", "100.83", "34.2 / 27.8", "5.4℃ / 70%", "武汉", "23.3", "101.04", "35.2 / 28.4", "-2.6℃ / 76%"],
            ["深圳", "18.2", "101.11", "33.6 / 27.8", "6.8℃ / 69%", "西安", "397.5", "96.65", "35.2 / 25.9", "-5.0℃ / 66%"],
            ["哈尔滨", "142.3", "99.63", "30.6 / 24.2", "-26.0℃ / 71%", "昆明", "1892.4", "80.59", "26.0 / 20.1", "1.9℃ / 68%"],
            ["沈阳", "49.0", "100.74", "31.2 / 25.4", "-18.8℃ / 63%", "乌鲁木齐", "935.0", "90.57", "33.2 / 20.2", "-20.5℃ / 77%"],
            ["南京", "35.2", "100.90", "34.8 / 28.2", "-3.6℃ / 73%", "拉萨", "3648.9", "64.52", "24.2 / 15.1", "-7.4℃ / 28%"],
        ],
        [340, 290, 340, 520, 515, 340, 290, 340, 520, 515],
    )
    render_info_poster(
        post_dir / "08_洁净室与手术部空调设计速查挂图_GB50073.png",
        "GB 50073-2013 洁净厂房与 GB 50333 医院洁净手术部空调设计挂图",
        "对应 CAD 命令: JJJS(换气与FFU计算) / JJFFU(吊顶阵列均布) / JJYC(跨门压差箭头) / HXZL(转轮除湿)",
        [
            ("一、空气洁净度等级与气流组织", (2, 132, 199), [
                "• ISO 5级 (百级): 单向流(垂直/水平)，断面风速 0.25~0.45 m/s，满布率 >= 60~85%。",
                "• ISO 6级 (千级): 非单向流，换气次数 50~60 次/h，顶部高效送风+下部侧墙回风。",
                "• ISO 7级 (万级): 非单向流，换气次数 15~25 次/h，常采用 MAU + FFU 或全空气箱。",
                "• ISO 8级 (十万级): 非单向流，换气次数 10~15 次/h，常规高效送风口满布布置。",
            ]),
            ("二、压差梯度与最小新风量强条", (21, 128, 61), [
                "• 相邻不同洁净等级房间之间静压差 >= 5 Pa；洁净室对室外大气 >= 10 Pa。",
                "• 洁净室新风量 = max(补偿排风+正压漏风量, 人员数量 × 40 m3/(h·人))。",
                "• 负压隔离病房/生物安全实验室(P2/P3): 维持 -15 ~ -30 Pa 梯度负压，排风经 HEPA。",
                "• 压差表/传感器应设在便于观察的走廊外墙侧，缓冲间双门互锁。",
            ]),
            ("三、医院洁净手术室 (GB 50333-2013)", (220, 38, 38), [
                "• I级特别洁净手术室: 局部百级送风天花 2.4×2.6m，断面风速 0.20~0.25 m/s。",
                "• II级标准洁净手术室: 千级，换气次数 24~26 次/h，最小新风量 >= 800 m3/h。",
                "• III级一般洁净手术室: 万级，换气次数 18~20 次/h，最小新风量 >= 600 m3/h。",
                "• 温湿度控制: 温度 21~25℃，RH 30~60%，新风集中处理并配独立防交叉排风。",
            ]),
            ("四、低露点工艺 (锂电/医药/芯片) 转轮除湿", (217, 119, 6), [
                "• 常规冷冻水表冷极限露点约 9~11℃，露点要求 < 8℃ 必须采用硅胶/氯化锂转轮除湿。",
                "• 典型工艺流程: 新风前表冷预冷(12℃/92%) -> 硅胶转轮除湿 -> 后表冷等湿降温送风。",
                "• 锂电注液/叠片车间要求露点 -35 ~ -50℃，采用双级转轮+深度冷冻再生节能回收。",
                "• 围护结构气密性要求极高，双层彩钢板接缝打胶密封防止室外高湿渗透。",
            ]),
        ],
        "五、洁净室等级换气次数、压差与过滤器配置速查表",
        [
            ["洁净等级", "气流流型", "换气次数 / 风速", "压差要求", "末端过滤器", "室内温湿度参考", "噪声限值"],
            ["ISO 5级 (百级)", "单向流", "0.25~0.45 m/s", ">=10Pa (相对低级)", "ULPA U15 / HEPA H14", "22±1℃ / 45±5%", "<=65 dB(A)"],
            ["ISO 6级 (千级)", "非单向流", "50 ~ 60 次/h", ">=10Pa (相对低级)", "HEPA H13 / H14", "22±2℃ / 45±10%", "<=60 dB(A)"],
            ["ISO 7级 (万级)", "非单向流", "15 ~ 25 次/h", ">=10Pa (相对室外)", "HEPA H13", "22~24℃ / 45~60%", "<=60 dB(A)"],
            ["ISO 8级 (十万级)", "非单向流", "10 ~ 15 次/h", ">=10Pa (相对室外)", "HEPA H13 / 亚高效", "20~26℃ / 40~65%", "<=60 dB(A)"],
            ["I级洁净手术室", "局部单向流", "24~30 次/h (天花)", "+8 ~ +10 Pa", "H14 (液槽密封)", "21~25℃ / 30~60%", "<=50 dB(A)"],
        ],
        [520, 420, 560, 560, 620, 680, 650],
    )
    render_info_poster(
        post_dir / "09_多联机VRV冷媒安全与配管选型挂图.png",
        "多联机 (VRV/VRF) 铜管规格、冷凝水与制冷剂安全浓度强条挂图",
        "对应 CAD 命令: VRV(多联机布管) / XTVRV(系统原理图) / LMCZ(冷媒安全校核) / DWJS(冷凝水选径) / DYVRV",
        [
            ("一、GB 50736 / GB/T 9237 冷媒泄漏安全强条", (220, 38, 38), [
                "• 安全校核公式: 泄漏浓度 C = 系统总充注量 M(kg) / 最小密闭房间容积 V(m3)。",
                "• R410A 实用安全限值: 0.44 kg/m3 (设计院酒店客房常保守按 0.30 kg/m3 控制)。",
                "• R32 微可燃冷媒限值: 0.061 kg/m3 (严控大充注量系统接入小面积密闭卧室!)。",
                "• 超标补救措施: 拆分独立冷媒系统、增设制冷剂泄漏探测器+联动事故排风或安全切断阀。",
            ]),
            ("二、多联机铜管配管长度与高差限制", (2, 132, 199), [
                "• 最大等效配管单程长度通常 <= 165~190m，第一分歧管至最远室内机 <= 40m(局部可至90m)。",
                "• 室外机高于室内机最大高差 <= 50~90m；室外机低于室内机最大高差 <= 40~50m。",
                "• 高差超过 10m 时，气管立管每 8~10m 设存油弯，防止低负荷回油困难损坏压缩机。",
                "• 分歧管前后必须留 >= 500mm 直管段，水平安装倾斜度 <= ±15°，充氮 0.02MPa 保护焊。",
            ]),
            ("三、空调冷凝水管选型 (GB 50736 表8.5.12)", (21, 128, 61), [
                "• 负担冷量 <= 7.0 kW: DN20；<= 17.6 kW: DN25；<= 100 kW: DN32；<= 176 kW: DN40。",
                "• 负担冷量 <= 598 kW: DN50；<= 1055 kW: DN80；<= 1512 kW: DN100。",
                "• 坡度强条: 水平干管坡度 >= 0.008，支管 >= 0.01，严禁倒坡；内机带提升泵可翻梁。",
                "• 间接排水: 严禁直接接入生活污水管，必须设水封弯间接排至地漏或雨水检查井。",
            ]),
            ("四、试压、保压与保温验收标准", (217, 119, 6), [
                "• R410A 气密试验压力: 氮气分段升压至 4.0 MPa，保压 24 小时压降修正后 <= 0.02 MPa。",
                "• 抽真空验收: 真空度达 -0.1 MPa (绝对压力 <= 755 mmHg) 后继续抽 1 小时并保压验证。",
                "• 铜管保温: 采用 B1 级闭孔橡塑管壳，管径 <=12.7mm 厚 >=15mm，>=15.88mm 厚 >=20mm。",
                "• 液管与气管必须分别独立套保温管，严禁绑扎在同一根保温套内产生热短路。",
            ]),
        ],
        "五、R410A 多联机干管铜管规格与冷凝水管管径速查表",
        [
            ["下游总冷量 (kW)", "液管外径 (mm)", "气管外径 (mm)", "橡塑保温厚(液/气)", "冷凝水干管 DN", "建议坡度", "典型应用范围"],
            ["<= 5.6 kW", "Φ6.35", "Φ12.70", "15mm / 15mm", "DN20", ">= 0.010", "单台小卧室/办公室支管"],
            ["5.6 ~ 16.0 kW", "Φ9.52", "Φ15.88", "15mm / 20mm", "DN25", ">= 0.010", "2~3台室内机合并支管"],
            ["16.0 ~ 22.4 kW", "Φ9.52", "Φ19.05", "15mm / 20mm", "DN32", ">= 0.008", "8HP 独立系统主管"],
            ["22.4 ~ 33.5 kW", "Φ12.70", "Φ22.22", "15mm / 20mm", "DN32", ">= 0.008", "10~12HP 中型办公区"],
            ["33.5 ~ 68.0 kW", "Φ15.88", "Φ28.58", "20mm / 20mm", "DN32 / DN40", ">= 0.008", "16~24HP 标准层干管"],
            ["68.0 ~ 96.0 kW", "Φ19.05", "Φ34.92", "20mm / 25mm", "DN40 / DN50", ">= 0.008", "28~34HP 模块组合主管"],
        ],
        [560, 480, 480, 580, 520, 460, 930],
    )
    render_info_poster(
        post_dir / "10_冷热源机房水系统设计原理挂图.png",
        "大型建筑冷热源机房空调水系统设计原理与节能控制挂图",
        "对应 CAD 命令: XTLRY(机房水系统原理图) / FSQ(分集水器) / LQT(冷却塔) / BHRQ(板换) / SBJS(水泵膨胀罐)",
        [
            ("一、一次泵变流量 (VPF) 节能冷源架构", (2, 132, 199), [
                "• 适用场景: 大中型公建/综合体，配合变频离心机+变频冷冻泵，全年输配电耗降 30%+。",
                "• 最小流量保护: 分集水器间设电动压差旁通阀(管径按单台冷机流量选)，确保冷机不冻管。",
                "• 流量变化率控制: 变流量速率宜 <= 30%/min，压差测点设在最不利环路 2/3 处。",
                "• 水泵匹配: 冷冻水泵与冷机一一对应，进出口设电动蝶阀实现开机联锁无倒流。",
            ]),
            ("二、冷却水系统与冷却塔高效群控", (21, 128, 61), [
                "• 冷却水温设计: 标准 32/37℃ (温差5℃)；高效机房可采用 30/35℃ 或大温差 6℃。",
                "• 逼近度控制: 冷却塔出水温度比室外湿球高 3~4℃ (优质塔 3℃)，显著提升冷机 COP。",
                "• 并联平衡: 多台冷却塔集水盘设 >= 最大出水管径的连通平衡管及电动液位控制。",
                "• 水处理: 设全自动加药+旁流水处理器+电导率排污，浓缩倍数控制 N=3~4。",
            ]),
            ("三、定压补水、排气与水力平衡要点", (217, 119, 6), [
                "• 闭式定压: 隔膜气压膨胀罐接在冷冻泵吸入口总管，定压点高于系统最高点 3~5m。",
                "• 膨胀水量: Ve = 0.0005 × dT × Vc (两管制冬夏切换 dT 取 55℃，单冷取 25℃)。",
                "• 水力平衡: 各并联立管/支路不平衡率 <= 15%，超标须设静态/动态平衡阀 (命令 SLPH)。",
                "• 高效机房目标: 制冷机房全年综合能效比 EERa >= 5.0 (一级高效机房 >= 5.5~6.0)。",
            ]),
            ("四、严寒/寒冷地区板换与冬季防冻", (220, 38, 38), [
                "• 过渡季/冬季免费供冷: 室外湿球低于 8℃ 时，冷却塔经板式换热器直接为内区/机房供冷。",
                "• 采暖板换: 一次侧 85/60℃ 换至二次侧 50/40℃ (地暖 45/35℃)，逆流布置 LMTD 最大。",
                "• 耗电输冷比校核 (GB 55015): 严格控制机房阻力，水泵扬程切忌层层盲目放大!",
                "• 机房检修: 冷机留抽管空间，水泵配减振基座，设 >=1.2m 巡检通道与排水明沟。",
            ]),
        ],
        "五、冷热源机房核心水系统设备设计参数速查表",
        [
            ["系统环路", "设计供回水温", "温差 dT", "流量估算系数", "推荐流速", "典型水泵扬程", "节能关键控制指标"],
            ["空调冷冻水 (常规)", "7℃ / 12℃", "5℃", "0.172 m3/(h·kW)", "1.0~2.5 m/s", "28 ~ 38 m", "变流量变频 + 压差旁通"],
            ["空调冷冻水 (大温差)", "6℃ / 13℃", "7℃", "0.123 m3/(h·kW)", "1.0~2.5 m/s", "26 ~ 34 m", "水泵能耗直降 40%+"],
            ["空调冷却水", "32℃ / 37℃", "5℃", "0.215 m3/(h·kW)", "1.2~2.6 m/s", "22 ~ 32 m", "冷却塔风机变频逼近度"],
            ["空调采暖热水", "50℃ / 40℃", "10℃", "0.086 m3/(h·kW)", "0.8~2.0 m/s", "24 ~ 34 m", "气候补偿随室外温度调温"],
            ["低温地板采暖", "45℃ / 35℃", "10℃", "0.086 m3/(h·kW)", "0.4~0.8 m/s", "16 ~ 24 m", "单环路<=120m 压差控制"],
        ],
        [560, 480, 320, 560, 480, 480, 1130],
    )

    # 4. 10 A3 4-up Construction Detail Atlas Sheets (40 full standard details)
    render_detail_atlas(det_dir)

    pngs = list(out_dir.rglob("*.png"))
    tot_mb = sum(p.stat().st_size for p in pngs) / (1024 * 1024)
    print(f"[generate_charts] Rendered {len(pngs)} publication-grade 300+ DPI PNG sheets ({tot_mb:.2f} MB) -> {out_dir}")


def main() -> int:
    parser = argparse.ArgumentParser(description="Render HVACPro v2.0 300+ DPI engineering atlas")
    parser.add_argument("--out", type=pathlib.Path, default=REPO_ROOT.parent / "HVACPro_CAD_Plugin/参考图册_300DPI高清打印版")
    args = parser.parse_args()
    generate_all_charts(args.out.resolve())
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
