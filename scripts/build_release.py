#!/usr/bin/env python3
"""
GeekLab 暖通社 CAD智能设计辅助插件 v4.0.0 Release Packager (scripts/build_release.py)
Builds the complete, ready-to-use CAD plugin distribution folder (`GeekLab暖通社_CAD智能设计辅助插件/`)
containing:
  1. Dual-encoded UTF-8 & GBK (CP936) 22-module AutoLISP/DCL/MNU engine (10 Modules, 182 commands)
  2. Standard Autodesk `.bundle` package + pure-ASCII drag-and-drop installer + CTRL+3 `.xtp` Tool Palette
  3. Cross-compiled native Windows x64 & x86 Persistent Dockable CAD Side Panel + Embedded AI Agent (`HVACDockPanel`)
  4. Cross-compiled native Windows x64 & x86 Psychrometric & HVAC Engineering Workstation (`HVACPro_Studio`)
  5. Offline SQLite + CSV + JSON Engineering Database (358 cities dual UTF-8/GBK, 25k+ psychro, 2k+ equipment)
  6. 463 Valid AutoCAD DXF Blocks/Details/Psychro Charts + Personal/Enterprise/Community `user_blocks/` library
  7. 46 Publication-Grade 300+ DPI A3 Engineering Wall Charts & Construction Detail Atlas Sheets
  8. Offline Interactive HTML User Manual + Markdown / Notepad TXT Manuals + 182-Command Cheat Sheet
"""

from __future__ import annotations

import argparse
import html
import os
import pathlib
import re
import shutil
import subprocess
import sys

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
DEFAULT_OUT = REPO_ROOT.parent / "GeekLab暖通社_CAD智能设计辅助插件"


def validate_gbk_safe(text: str, label: str) -> bytes:
    """Encode UTF-8 text to GBK (CP936) and check for 0x5C trail-byte hazards."""
    try:
        raw = text.encode("gbk")
    except UnicodeEncodeError as exc:
        bad_char = text[exc.start : exc.end]
        raise RuntimeError(
            f"[GBK编码校验失败] {label}: 字符 {bad_char!r} (U+{ord(bad_char):04X}) 无法无损编码为 GBK"
        ) from exc

    i = 0
    n = len(raw)
    while i < n:
        b = raw[i]
        if b >= 0x81 and i + 1 < n:
            if raw[i + 1] == 0x5C:
                ch = raw[i : i + 2].decode("gbk")
                raise RuntimeError(
                    f"[GBK反斜杠风险] {label}: 字符 {ch!r} 的次字节为 0x5C ('\\\\')，可能破坏旧版 AutoCAD LISP 解析"
                )
            i += 2
        else:
            i += 1
    return raw


def write_utf8_and_gbk(src_file: pathlib.Path, utf8_dst: pathlib.Path, gbk_dst: pathlib.Path) -> None:
    text = src_file.read_text(encoding="utf-8")
    crlf_text = text.replace("\r\n", "\n").replace("\r", "\n").replace("\n", "\r\n")
    gbk_bytes = validate_gbk_safe(crlf_text, str(src_file.relative_to(REPO_ROOT)))
    utf8_dst.parent.mkdir(parents=True, exist_ok=True)
    gbk_dst.parent.mkdir(parents=True, exist_ok=True)
    utf8_dst.write_bytes(crlf_text.encode("utf-8"))
    gbk_dst.write_bytes(gbk_bytes)


def build_offline_html_manual(md_text: str, cheat_text: str) -> str:
    """Generate a clean, searchable, zero-dependency offline HTML engineering manual."""
    cmd_rows = []
    cur_cat = "通用"
    for ln in cheat_text.splitlines():
        s = ln.strip()
        if s.startswith("【") and "】" in s:
            cur_cat = s.strip("【】")
        elif " - " in s and not s.startswith("="):
            parts = s.split(" - ", 1)
            cmd = parts[0].strip()
            desc = parts[1].strip()
            if cmd and cmd.replace("_", "").isalnum():
                cmd_rows.append((cur_cat, cmd, desc))

    html_parts: list[str] = []
    in_code = False
    in_table = False
    for raw_ln in md_text.splitlines():
        if raw_ln.strip().startswith("```"):
            if in_code:
                html_parts.append("</code></pre>")
                in_code = False
            else:
                html_parts.append("<pre><code>")
                in_code = True
            continue
        if in_code:
            html_parts.append(html.escape(raw_ln) + "\n")
            continue
        stripped = raw_ln.strip()
        if stripped.startswith("|") and stripped.endswith("|"):
            cells = [c.strip() for c in stripped.strip("|").split("|")]
            if all(set(c) <= set("-: ") for c in cells):
                continue
            if not in_table:
                html_parts.append("<table><thead><tr>" + "".join(f"<th>{html.escape(c)}</th>" for c in cells) + "</tr></thead><tbody>")
                in_table = True
            else:
                html_parts.append("<tr>" + "".join(f"<td>{html.escape(c)}</td>" for c in cells) + "</tr>")
            continue
        elif in_table:
            html_parts.append("</tbody></table>")
            in_table = False

        if stripped.startswith("### "):
            html_parts.append(f"<h3>{html.escape(stripped[4:])}</h3>")
        elif stripped.startswith("## "):
            html_parts.append(f"<h2>{html.escape(stripped[3:])}</h2>")
        elif stripped.startswith("# "):
            html_parts.append(f"<h1>{html.escape(stripped[2:])}</h1>")
        elif stripped.startswith("- ") or stripped.startswith("* "):
            txt = re.sub(r"`([^`]+)`", r"<code>\1</code>", html.escape(stripped[2:]))
            txt = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", txt)
            html_parts.append(f"<p class='li'>• {txt}</p>")
        elif stripped:
            txt = re.sub(r"`([^`]+)`", r"<code>\1</code>", html.escape(stripped))
            txt = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", txt)
            html_parts.append(f"<p>{txt}</p>")
    if in_table:
        html_parts.append("</tbody></table>")

    table_html = "".join(
        f"<tr><td>{html.escape(cat)}</td><td class='cmd'>{html.escape(cmd)}</td><td>{html.escape(desc)}</td></tr>"
        for cat, cmd, desc in cmd_rows
    )
    body_html = "\n".join(html_parts)
    return f"""<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8">
<title>GeekLab 暖通社 CAD智能设计辅助插件 v4.0.0 - 离线使用说明书与{len(cmd_rows)}项命令速查</title>
<style>
  body {{ font-family: "Microsoft YaHei", "Noto Sans CJK SC", sans-serif; margin: 0; background: #f8fafc; color: #0f172a; line-height: 1.65; }}
  header {{ background: #1e293b; color: #fff; padding: 20px 32px; border-bottom: 3px solid #0284c7; }}
  header h1 {{ margin: 0; font-size: 22px; }}
  header p {{ margin: 6px 0 0; color: #cbd5e1; font-size: 13px; }}
  .wrap {{ max-width: 1120px; margin: 20px auto; padding: 0 20px 60px; }}
  .card {{ background: #fff; border: 1px solid #cbd5e1; border-radius: 5px; padding: 20px 26px; margin-bottom: 18px; }}
  h1, h2, h3 {{ color: #0f172a; }}
  h2 {{ border-bottom: 2px solid #e2e8f0; padding-bottom: 6px; margin-top: 24px; font-size: 18px; }}
  h3 {{ font-size: 15px; margin-top: 16px; color: #0369a1; }}
  code {{ background: #f1f5f9; border: 1px solid #e2e8f0; padding: 1px 5px; border-radius: 3px; font-family: Consolas, monospace; font-size: 12.5px; color: #0369a1; }}
  pre {{ background: #0f172a; color: #e2e8f0; padding: 12px 16px; border-radius: 4px; overflow-x: auto; }}
  pre code {{ background: none; border: none; color: inherit; }}
  table {{ width: 100%; border-collapse: collapse; margin: 12px 0; font-size: 13px; }}
  th, td {{ border: 1px solid #cbd5e1; padding: 7px 10px; text-align: left; }}
  th {{ background: #f1f5f9; font-weight: 700; }}
  tr:nth-child(even) td {{ background: #f8fafc; }}
  td.cmd {{ font-family: Consolas, monospace; font-weight: 700; color: #0284c7; width: 120px; }}
  .search-box {{ width: 100%; padding: 9px 12px; font-size: 14px; border: 2px solid #0284c7; border-radius: 4px; margin-bottom: 10px; box-sizing: border-box; }}
  .li {{ margin: 4px 0 4px 12px; }}
</style>
</head>
<body>
<header>
  <h1>GeekLab 暖通社 — CAD智能设计辅助插件 v4.0.0 使用说明书</h1>
  <p>十大核心模块 · {len(cmd_rows)} 项命令 · 开机常驻侧边拖窗 &amp; 内置 AI 自然语言助手 · CAD↔Excel 双向联动 · 独立桌面计算工作站 · 463 份共享图库</p>
</header>
<div class="wrap">
  <div class="card">
    <h2 style="margin-top:0;">全部 {len(cmd_rows)} 项 CAD 快捷键实时检索</h2>
    <input id="q" class="search-box" placeholder="输入命令缩写或中文关键词实时过滤 (如: HVAI / DTDB / FJSB / EXGX / STJC / PLDY / BHCP / HXTU)..." oninput="filterCmds()">
    <table id="cmdTbl">
      <thead><tr><th style="width:220px;">所属模块</th><th style="width:120px;">CAD命令</th><th>功能说明</th></tr></thead>
      <tbody>{table_html}</tbody>
    </table>
  </div>
  <div class="card">{body_html}</div>
</div>
<script>
function filterCmds() {{
  const q = document.getElementById("q").value.trim().toLowerCase();
  document.querySelectorAll("#cmdTbl tbody tr").forEach(tr => {{
    tr.style.display = (!q || tr.innerText.toLowerCase().includes(q)) ? "" : "none";
  }});
}}
</script>
</body>
</html>
"""


def build_go_panel(panel_out: pathlib.Path) -> None:
    panel_src = REPO_ROOT / "panel"
    panel_out.mkdir(parents=True, exist_ok=True)
    for arch, exe_name in [("amd64", "HVACDockPanel_x64.exe"), ("386", "HVACDockPanel_x86.exe")]:
        env = os.environ.copy()
        env["GOOS"] = "windows"
        env["GOARCH"] = arch
        env["CGO_ENABLED"] = "0"
        target = panel_out / exe_name
        print(f"[build_release] Cross-compiling GeekLab Dock Panel + AI ({arch}) -> {exe_name}")
        subprocess.run(
            ["go", "build", "-ldflags", "-H=windowsgui -s -w", "-o", str(target), "."],
            cwd=str(panel_src),
            env=env,
            check=True,
        )
    bat_content = (
        "@echo off\r\n"
        "if \"%PROCESSOR_ARCHITECTURE%\"==\"AMD64\" (\r\n"
        "  start \"\" \"%~dp0HVACDockPanel_x64.exe\" %*\r\n"
        ") else if defined PROCESSOR_ARCHITEW6432 (\r\n"
        "  start \"\" \"%~dp0HVACDockPanel_x64.exe\" %*\r\n"
        ") else (\r\n"
        "  start \"\" \"%~dp0HVACDockPanel_x86.exe\" %*\r\n"
        ")\r\n"
    )
    (panel_out / "launch_panel.bat").write_bytes(bat_content.encode("ascii"))


def build_go_studio(studio_out: pathlib.Path) -> None:
    studio_src = REPO_ROOT / "studio"
    studio_out.mkdir(parents=True, exist_ok=True)
    for arch, exe_name in [("amd64", "HVACPro_Studio_x64.exe"), ("386", "HVACPro_Studio_x86.exe")]:
        env = os.environ.copy()
        env["GOOS"] = "windows"
        env["GOARCH"] = arch
        env["CGO_ENABLED"] = "0"
        target = studio_out / exe_name
        print(f"[build_release] Cross-compiling GeekLab Workstation ({arch}) -> {exe_name}")
        subprocess.run(
            ["go", "build", "-o", str(target), "."],
            cwd=str(studio_src),
            env=env,
            check=True,
        )
    bat_content = (
        "@echo off\r\n"
        "if \"%PROCESSOR_ARCHITECTURE%\"==\"AMD64\" (\r\n"
        "  start \"\" \"%~dp0HVACPro_Studio_x64.exe\"\r\n"
        ") else if defined PROCESSOR_ARCHITEW6432 (\r\n"
        "  start \"\" \"%~dp0HVACPro_Studio_x64.exe\"\r\n"
        ") else (\r\n"
        "  start \"\" \"%~dp0HVACPro_Studio_x86.exe\"\r\n"
        ")\r\n"
    )
    (studio_out / "launch_studio.bat").write_bytes(bat_content.encode("ascii"))


def build_release(out_dir: pathlib.Path, skip_charts: bool = False) -> None:
    if out_dir.exists():
        shutil.rmtree(out_dir)

    bundle = out_dir / "HVACPro.bundle"
    contents = bundle / "Contents"
    contents.mkdir(parents=True, exist_ok=True)

    # 1. Copy PackageContents.xml
    shutil.copy2(REPO_ROOT / "src/bundle/PackageContents.xml", bundle / "PackageContents.xml")

    # 2. Verify and copy pure-ASCII entry loader & drag-and-drop installer
    for src_rel, dst_path in [
        ("src/HVACPro.lsp", contents / "HVACPro.lsp"),
        ("src/Install_HVACPro.lsp", out_dir / "拖入CAD安装.lsp"),
    ]:
        src = REPO_ROOT / src_rel
        txt = src.read_text(encoding="utf-8")
        try:
            txt.encode("ascii")
        except UnicodeEncodeError as exc:
            raise RuntimeError(f"入口引导器必须为纯 ASCII: {src_rel}") from exc
        crlf = txt.replace("\r\n", "\n").replace("\n", "\r\n")
        dst_path.write_bytes(crlf.encode("ascii"))

    # 3. Build dual-encoded UTF-8 & GBK core AutoLISP modules (22 modules)
    core_files = sorted((REPO_ROOT / "src/core").glob("*.lsp"))
    if not core_files:
        raise RuntimeError("未找到 src/core/*.lsp 模块文件")
    for lsp in core_files:
        write_utf8_and_gbk(
            lsp,
            contents / "core/utf8" / lsp.name,
            contents / "core/gbk" / lsp.name,
        )

    # 4. Build dual-encoded UTF-8 & GBK DCL UI files
    for dcl in sorted((REPO_ROOT / "src/ui").glob("*.dcl")):
        write_utf8_and_gbk(
            dcl,
            contents / "ui/utf8" / dcl.name,
            contents / "ui/gbk" / dcl.name,
        )

    # 5. Build dual-encoded UTF-8 & GBK MNU menu files + AutoCAD XTP Tool Palette
    for mnu in sorted((REPO_ROOT / "src/menu").glob("*.mnu")):
        write_utf8_and_gbk(
            mnu,
            contents / "menu/utf8" / mnu.name,
            contents / "menu/gbk" / mnu.name,
        )
    xtp_src = REPO_ROOT / "src/menu/HVACDesignInstitute.xtp"
    if xtp_src.exists():
        (contents / "menu").mkdir(parents=True, exist_ok=True)
        shutil.copy2(xtp_src, contents / "menu/HVACDesignInstitute.xtp")
        shutil.copy2(xtp_src, out_dir / "GeekLab暖通社_工具选项板.xtp")

    # 6. Generate Offline Engineering Database (SQLite + CSV + JSON + dual UTF-8/GBK cities_358.csv + studio cities.json)
    subprocess.run(
        [sys.executable, str(REPO_ROOT / "scripts/generate_database.py"), "--out", str(contents / "database")],
        check=True,
    )

    # 7. Cross-compile Native Windows x64 & x86 Persistent Dockable CAD Side Panel + AI Agent
    build_go_panel(contents / "panel")

    # 8. Cross-compile Native Windows x64 & x86 Go Psychrometric & HVAC Workstation
    build_go_studio(contents / "studio")

    # 9. Generate 463 Valid AutoCAD DXF Blocks, 40 Full Details & 10 Multi-Altitude Psychro DXF Charts
    subprocess.run(
        [sys.executable, str(REPO_ROOT / "scripts/generate_dxf_library.py"), "--out", str(contents / "library")],
        check=True,
    )
    # Create personal/enterprise/community/vendor shared block drop folders
    for sub in ("personal", "enterprise", "community", "vendors"):
        d = contents / "library/user_blocks" / sub
        d.mkdir(parents=True, exist_ok=True)
    (contents / "library/user_blocks/README.txt").write_text(
        "GeekLab 暖通社 共享图库目录\n"
        "- personal/   : 个人常用自定义图块 (.dxf / .dwg)\n"
        "- enterprise/ : 设计院/工程公司企业标准图库\n"
        "- community/  : GeekLab 暖通社社区共创图块与节点\n"
        "- vendors/    : 厂家标准设备图库与安装大样\n"
        "在 CAD 内运行 BKGL 或 BKSC 即可随时浏览、收藏与插入！\n",
        encoding="utf-8",
    )

    # 10. Render 46 Publication-Grade 300+ DPI Printable Engineering Wall Charts & Detail Atlas
    if not skip_charts:
        subprocess.run(
            [sys.executable, str(REPO_ROOT / "scripts/generate_charts.py"), "--out", str(out_dir / "参考图册_300DPI高清打印版")],
            check=True,
        )

    # 11. Copy Windows batch installers, Side Panel & Studio launchers in GBK CRLF
    for bat in sorted((REPO_ROOT / "installer").glob("*.bat")):
        text = bat.read_text(encoding="utf-8").replace("\r\n", "\n").replace("\n", "\r\n")
        gbk_bytes = validate_gbk_safe(text, bat.name)
        (out_dir / bat.name).write_bytes(gbk_bytes)

    # 12. Documentation: Markdown + Notepad GBK TXT + Cheat Sheet + Offline Interactive HTML Manual
    manual_md = REPO_ROOT / "docs/使用说明书.md"
    cheat_txt = REPO_ROOT / "docs/快捷键速查表.txt"
    md_text = manual_md.read_text(encoding="utf-8") if manual_md.exists() else ""
    c_text = cheat_txt.read_text(encoding="utf-8") if cheat_txt.exists() else ""

    if md_text:
        (out_dir / "使用说明书.md").write_text(md_text, encoding="utf-8")
        plain = md_text.replace("\r\n", "\n").replace("\n", "\r\n")
        (out_dir / "使用说明书(记事本可读).txt").write_bytes(plain.encode("gbk", errors="replace"))
    if c_text:
        c_crlf = c_text.replace("\r\n", "\n").replace("\n", "\r\n")
        (out_dir / "快捷键速查表.txt").write_bytes(validate_gbk_safe(c_crlf, "快捷键速查表.txt"))
    if md_text and c_text:
        html_doc = build_offline_html_manual(md_text, c_text)
        (out_dir / "使用说明书_离线网页版.html").write_text(html_doc, encoding="utf-8")
        docs_dir = contents / "docs"
        docs_dir.mkdir(parents=True, exist_ok=True)
        (docs_dir / "HVACPro_Manual.html").write_text(html_doc, encoding="utf-8")

    tot_mb = sum(p.stat().st_size for p in out_dir.rglob("*") if p.is_file()) / (1024 * 1024)
    print(f"[build_release] GeekLab 暖通社 CAD智能设计辅助插件 v4.0.0 构建完成: {out_dir}")
    print(f"  - 核心 LISP 模块数: {len(core_files)} (UTF-8 & GBK 双编码)")
    print(f"  - 原生侧边拖窗+AI: HVACDockPanel_x64.exe / x86.exe (GUI)")
    print(f"  - 独立桌面计算工作站: HVACPro_Studio_x64.exe / x86.exe")
    print(f"  - 交付目录总大小 (未压缩): {tot_mb:.2f} MB")


def main() -> int:
    parser = argparse.ArgumentParser(description="Build GeekLab 暖通社 CAD智能设计辅助插件 v4.0.0 release folder")
    parser.add_argument("--out", type=pathlib.Path, default=DEFAULT_OUT, help="Output directory")
    parser.add_argument("--skip-charts", action="store_true", help="Skip 300 DPI PNG chart rendering for fast CI")
    args = parser.parse_args()
    build_release(args.out.resolve(), skip_charts=args.skip_charts)
    return 0


if __name__ == "__main__":
    sys.exit(main())


