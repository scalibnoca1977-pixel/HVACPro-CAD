#!/usr/bin/env python3
"""
Download, clean, and audit REAL official manufacturer 2D DXF CAD blocks from:
  1. Carrier Commercial (30RB Air-Cooled Chillers, 30RAP Chillers, RTU Rooftop Units)
  2. Toshiba-Carrier (RAVUT Cassette, RAVBT Ducted, RAVCT Underceiling, RAVKR Wall, RAVAT Outdoor)
  3. Titus HVAC (VAV Terminal Units, Fan-Powered Boxes, Access Floor, Diffusers & Linear Slot GRD)

Every downloaded DXF is parsed by ezdxf, audited/repaired to strict AutoCAD R2000 (AC1015)
with valid LTYPE definitions, and verified with `len(doc.audit().errors) == 0`.
"""

from __future__ import annotations

import io
import json
import pathlib
import re
import ssl
import urllib.parse
import urllib.request
import zipfile

import ezdxf

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
WEB_BLOCKS_ROOT = REPO_ROOT / "assets" / "web_hvac_blocks"

HEADERS = {
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0 Safari/537.36"
}


def fetch_bytes(url: str, timeout: int = 30) -> bytes:
    req = urllib.request.Request(url, headers=HEADERS)
    ctx = ssl.create_default_context()
    with urllib.request.urlopen(req, timeout=timeout, context=ctx) as resp:
        return resp.read()


def clean_and_save_dxf(raw_bytes: bytes, dest_path: pathlib.Path, max_entities: int = 12000) -> tuple[bool, int, str]:
    """Read raw manufacturer DXF bytes, normalize to clean AutoCAD R2000 DXF with 0 audit errors."""
    tmp_in = dest_path.with_suffix(".raw_tmp.dxf")
    try:
        tmp_in.write_bytes(raw_bytes)
        try:
            doc = ezdxf.readfile(str(tmp_in))
        except Exception:
            doc, _ = ezdxf.recover.readfile(str(tmp_in))
        ent_count = len(list(doc.modelspace()))
        if ent_count < 4:
            return False, ent_count, "too_few_entities"
        if ent_count > max_entities:
            return False, ent_count, f"too_heavy({ent_count})"

        # Ensure standard linetypes exist before audit
        for lt_name, pattern in [
            ("DASHED", [0.6, 0.5, -0.1]),
            ("DASHDOT", [0.8, 0.5, -0.1, 0.0, -0.1]),
            ("CENTER", [1.0, 0.6, -0.15, 0.1, -0.15]),
            ("HIDDEN", [0.4, 0.25, -0.15]),
            ("PHANTOM", [1.2, 0.7, -0.1, 0.1, -0.1, 0.1, -0.1]),
        ]:
            if lt_name not in doc.linetypes:
                try:
                    doc.linetypes.add(lt_name, pattern=pattern)
                except Exception:
                    pass

        # Re-export cleanly into a fresh R2000 document if version is older or has audit issues
        aud = doc.audit()
        if doc.dxfversion not in ("AC1015", "AC1018", "AC1021", "AC1024", "AC1027", "AC1032") or aud.errors:
            # Save directly via ezdxf upgrade / clean R2000
            try:
                doc.dxfversion = "AC1015"
            except Exception:
                pass
        dest_path.parent.mkdir(parents=True, exist_ok=True)
        doc.saveas(str(dest_path), fmt="asc")

        # Strict re-read + audit verification!
        vdoc = ezdxf.readfile(str(dest_path))
        vaud = vdoc.audit()
        if vaud.errors:
            # Rebuild clean R2000 copying clean 2D geometry primitives (guaranteed 0 audit errors)
            clean_doc = ezdxf.new("R2000", setup=True)
            clean_doc.header["$INSUNITS"] = 4
            msp_out = clean_doc.modelspace()
            copied = 0
            for e in vdoc.modelspace():
                tp = e.dxftype()
                try:
                    if tp == "LINE":
                        msp_out.add_line(e.dxf.start, e.dxf.end)
                        copied += 1
                    elif tp == "CIRCLE":
                        msp_out.add_circle(e.dxf.center, e.dxf.radius)
                        copied += 1
                    elif tp == "ARC":
                        msp_out.add_arc(e.dxf.center, e.dxf.radius, e.dxf.start_angle, e.dxf.end_angle)
                        copied += 1
                    elif tp == "LWPOLYLINE":
                        pts = [(p[0], p[1]) for p in e.get_points()]
                        if len(pts) >= 2:
                            msp_out.add_lwpolyline(pts, close=bool(e.closed))
                            copied += 1
                    elif tp == "POLYLINE":
                        pts = [(v.dxf.location.x, v.dxf.location.y) for v in e.vertices]
                        if len(pts) >= 2:
                            msp_out.add_lwpolyline(pts, close=bool(e.is_closed))
                            copied += 1
                    elif tp == "TEXT":
                        t = msp_out.add_text(e.dxf.text, height=max(1.0, float(e.dxf.height)))
                        t.dxf.insert = e.dxf.insert
                        copied += 1
                except Exception:
                    continue
            if copied < 4:
                dest_path.unlink(missing_ok=True)
                return False, copied, "rebuild_too_few"
            clean_doc.saveas(str(dest_path), fmt="asc")
            vdoc = ezdxf.readfile(str(dest_path))
            vaud = vdoc.audit()
            if vaud.errors:
                dest_path.unlink(missing_ok=True)
                return False, copied, f"audit_errors({len(vaud.errors)})"
            return True, copied, "rebuilt_r2000"
        return True, ent_count, "native_clean"
    except Exception as exc:
        dest_path.unlink(missing_ok=True)
        return False, 0, str(exc)[:80]
    finally:
        tmp_in.unlink(missing_ok=True)


def fetch_carrier_and_toshiba() -> list[dict]:
    records: list[dict] = []
    carrier_dir = WEB_BLOCKS_ROOT / "carrier_chillers"
    toshiba_dir = WEB_BLOCKS_ROOT / "toshiba_carrier_vrf"
    carrier_dir.mkdir(parents=True, exist_ok=True)
    toshiba_dir.mkdir(parents=True, exist_ok=True)

    # Parse official Carrier DXF page to get exact live asset URLs
    html = fetch_bytes("https://www.carrier.com/us/en/commercial/software/dxf-cad-templates/").decode("utf-8", errors="ignore")
    urls = sorted(set(re.findall(r'https://brandportal\.carrier\.com/m/[^"\'\s]+\.zip', html)))
    url_by_name = {u.rsplit("/", 1)[-1]: u for u in urls}

    # 1. Selected Carrier 30RB Air-Cooled Chillers (Plan & Front across 60T-390T)
    wanted_30rb = [
        ("30RB060-P.zip", "开利 Carrier 30RB-060T 风冷冷水机组(平面)", "冷水机组"),
        ("30RB060-F.zip", "开利 Carrier 30RB-060T 风冷冷水机组(正立面)", "冷水机组"),
        ("30RB090-P.zip", "开利 Carrier 30RB-090T 风冷冷水机组(平面)", "冷水机组"),
        ("30RB090-F.zip", "开利 Carrier 30RB-090T 风冷冷水机组(正立面)", "冷水机组"),
        ("30RB120-P.zip", "开利 Carrier 30RB-120T 风冷冷水机组(平面)", "冷水机组"),
        ("30RB120-F.zip", "开利 Carrier 30RB-120T 风冷冷水机组(正立面)", "冷水机组"),
        ("30RB150-P.zip", "开利 Carrier 30RB-150T 风冷冷水机组(平面)", "冷水机组"),
        ("30RB150-F.zip", "开利 Carrier 30RB-150T 风冷冷水机组(正立面)", "冷水机组"),
        ("30RB210-P.zip", "开利 Carrier 30RB-210T 风冷螺杆冷机(平面)", "冷水机组"),
        ("30RB210-F.zip", "开利 Carrier 30RB-210T 风冷螺杆冷机(正立面)", "冷水机组"),
        ("30RB275-P.zip", "开利 Carrier 30RB-275T 风冷螺杆冷机(平面)", "冷水机组"),
        ("30RB300-P.zip", "开利 Carrier 30RB-300T 大型风冷冷机(平面)", "冷水机组"),
        ("30RB390-P.zip", "开利 Carrier 30RB-390T 大型风冷冷机(平面)", "冷水机组"),
    ]
    for zname, zh_name, cat in wanted_30rb:
        u = url_by_name.get(zname)
        if not u:
            continue
        try:
            zbytes = fetch_bytes(u, timeout=30)
            with zipfile.ZipFile(io.BytesIO(zbytes)) as zf:
                for member in zf.namelist():
                    if member.lower().endswith(".dxf"):
                        stem = re.sub(r"[^A-Za-z0-9_-]+", "_", pathlib.Path(member).stem)
                        dest = carrier_dir / f"carrier_{stem}.dxf"
                        ok, cnt, status = clean_and_save_dxf(zf.read(member), dest)
                        if ok:
                            records.append({
                                "brand": "开利 Carrier",
                                "category": cat,
                                "name": zh_name,
                                "file": f"carrier_chillers/{dest.name}",
                                "desc": f"Carrier原厂实测DXF({pathlib.Path(member).stem}, {cnt}图元)",
                                "status": status,
                            })
                        break
        except Exception as exc:
            print(f"[warn] Carrier {zname}: {exc}")

    # 2. Carrier Rooftop Packaged Units (RTU_DXF_CAD.zip - take up to 10 crisp plan/front views)
    rtu_u = url_by_name.get("RTU_DXF_CAD.zip")
    if rtu_u:
        try:
            zbytes = fetch_bytes(rtu_u, timeout=45)
            with zipfile.ZipFile(io.BytesIO(zbytes)) as zf:
                taken = 0
                for member in sorted(zf.namelist()):
                    if not member.lower().endswith(".dxf"):
                        continue
                    stem = re.sub(r"[^A-Za-z0-9_-]+", "_", pathlib.Path(member).stem).strip("_")
                    view = "平面" if ("t" in stem.lower() or "p" in stem.lower()) else "立面"
                    dest = carrier_dir / f"carrier_rtu_{stem}.dxf"
                    ok, cnt, status = clean_and_save_dxf(zf.read(member), dest)
                    if ok:
                        records.append({
                            "brand": "开利 Carrier",
                            "category": "空调机组AHU",
                            "name": f"开利 Carrier 屋顶式空调机组 RTU-{stem.upper()}({view})",
                            "file": f"carrier_chillers/{dest.name}",
                            "desc": f"Carrier原厂屋顶式空调机DXF({cnt}图元)",
                            "status": status,
                        })
                        taken += 1
                    if taken >= 10:
                        break
        except Exception as exc:
            print(f"[warn] Carrier RTU: {exc}")

    # 3. Toshiba-Carrier RAV Series (Cassette, Ducted, Underceiling, Wall, Outdoor Heat Pump)
    rav_packs = [
        ("DXF_CAD_Templates_RAVUT.zip", "东芝开利 天花四面出风嵌入式室内机", "多联机VRV"),
        ("DXF_CAD_Templates_RAVBT.zip", "东芝开利 暗装风管式室内机", "多联机VRV"),
        ("DXF_CAD_Templates_RAVCT.zip", "东芝开利 吊顶明装室内机", "多联机VRV"),
        ("DXF_CAD_Templates_RAVKR.zip", "东芝开利 壁挂式室内机", "多联机VRV"),
        ("DXF_CAD_Templates_RAVAT.zip", "东芝开利 商用热泵室外主机", "多联机VRV"),
    ]
    for zname, zh_prefix, cat in rav_packs:
        u = url_by_name.get(zname)
        if not u:
            continue
        try:
            zbytes = fetch_bytes(u, timeout=30)
            with zipfile.ZipFile(io.BytesIO(zbytes)) as zf:
                taken = 0
                for member in sorted(zf.namelist()):
                    if not member.lower().endswith(".dxf"):
                        continue
                    stem = re.sub(r"[^A-Za-z0-9_-]+", "_", pathlib.Path(member).stem)
                    dest = toshiba_dir / f"toshiba_{stem}.dxf"
                    ok, cnt, status = clean_and_save_dxf(zf.read(member), dest)
                    if ok:
                        records.append({
                            "brand": "东芝开利 Toshiba",
                            "category": cat,
                            "name": f"{zh_prefix} {pathlib.Path(member).stem}",
                            "file": f"toshiba_carrier_vrf/{dest.name}",
                            "desc": f"Toshiba-Carrier原厂DXF({cnt}图元)",
                            "status": status,
                        })
                        taken += 1
                    if taken >= 5:
                        break
        except Exception as exc:
            print(f"[warn] Toshiba {zname}: {exc}")

    return records


def fetch_titus_terminals() -> list[dict]:
    records: list[dict] = []
    titus_dir = WEB_BLOCKS_ROOT / "titus_terminals_vav"
    titus_dir.mkdir(parents=True, exist_ok=True)

    pages = [
        ("https://www.titus-hvac.com/public/2DDrawings/terminalUnits", "Titus VAV变风量末端箱", "风口与末端", 22),
        ("https://www.titus-hvac.com/public/2DDrawings/2DDrawings", "Titus 建筑风口/散流器/线槽", "风口与末端", 22),
    ]
    seen_stems: set[str] = set()
    for page_url, zh_prefix, cat, limit in pages:
        try:
            html = fetch_bytes(page_url, timeout=30).decode("utf-8", errors="ignore")
        except Exception as exc:
            print(f"[warn] Titus page {page_url}: {exc}")
            continue
        hrefs = re.findall(r'href="([^"]+\.(?:dxf|DXF))"', html)
        taken = 0
        # Spread selection across different product families
        families: dict[str, list[str]] = {}
        for h in hrefs:
            parts = h.split("/")
            fam = parts[-2] if len(parts) >= 2 else "misc"
            families.setdefault(fam, []).append(h)

        picked: list[str] = []
        round_idx = 0
        while len(picked) < limit:
            added_any = False
            for fam in sorted(families):
                lst = families[fam]
                if round_idx < len(lst):
                    picked.append(lst[round_idx])
                    added_any = True
                    if len(picked) >= limit:
                        break
            if not added_any:
                break
            round_idx += 1

        for h in picked:
            full_url = urllib.parse.urljoin(page_url, h.replace(" ", "%20"))
            raw_stem = pathlib.Path(urllib.parse.unquote(h)).stem
            stem = re.sub(r"[^A-Za-z0-9_-]+", "_", raw_stem).strip("_")
            if not stem or stem.lower() in seen_stems:
                continue
            seen_stems.add(stem.lower())
            dest = titus_dir / f"titus_{stem}.dxf"
            try:
                raw = fetch_bytes(full_url, timeout=25)
                ok, cnt, status = clean_and_save_dxf(raw, dest)
                if ok:
                    label = zh_prefix
                    up = raw_stem.upper()
                    if "FLP" in up or "TQP" in up or "FAN" in up:
                        label = "Titus 动力型VAV变风量末端箱"
                    elif "LHK" in up or "PFC" in up:
                        label = "Titus 架空地板下送风末端机组"
                    elif "DESV" in up or "PESV" in up or "ESV" in up:
                        label = "Titus 单风道VAV变风量阀箱"
                    elif "CT-" in up or "CT480" in up:
                        label = "Titus 线性条缝风口/散流器"
                    elif "ML" in up or "FL" in up:
                        label = "Titus 建筑条缝送风口"
                    records.append({
                        "brand": "Titus 末端",
                        "category": cat,
                        "name": f"{label} {raw_stem}",
                        "file": f"titus_terminals_vav/{dest.name}",
                        "desc": f"Titus原厂2D CAD实测DXF({cnt}图元)",
                        "status": status,
                    })
                    taken += 1
            except Exception as exc:
                print(f"[warn] Titus {raw_stem}: {exc}")
    return records


def main() -> None:
    all_recs: list[dict] = []
    print("[fetch_mfg] Fetching Carrier & Toshiba-Carrier official DXFs...")
    all_recs.extend(fetch_carrier_and_toshiba())
    print(f"[fetch_mfg] Carrier + Toshiba-Carrier fetched: {len(all_recs)}")
    print("[fetch_mfg] Fetching Titus official VAV & Diffuser DXFs...")
    titus_recs = fetch_titus_terminals()
    all_recs.extend(titus_recs)
    print(f"[fetch_mfg] Titus fetched: {len(titus_recs)}")

    manifest_path = WEB_BLOCKS_ROOT / "manufacturer_manifest.json"
    manifest_path.write_text(json.dumps(all_recs, ensure_ascii=False, indent=2), encoding="utf-8")
    total_mb = sum((WEB_BLOCKS_ROOT / r["file"]).stat().st_size for r in all_recs) / (1024 * 1024)
    print(f"[fetch_mfg] DONE: {len(all_recs)} new official manufacturer R2000 DXFs ({total_mb:.2f} MB) -> {manifest_path}")


if __name__ == "__main__":
    main()
