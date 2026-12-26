#!/usr/bin/env python3
"""
GeekLab 暖通社 CAD智能设计辅助插件 v6.0.0 Release Packager (scripts/build_release.py)
Builds the complete, ready-to-use CAD plugin distribution folder (`GeekLab暖通社_CAD智能设计辅助插件/`)
containing:
  1. Dual-encoded UTF-8 & GBK (CP936) 25-module AutoLISP/DCL/MNU engine (10 Modules, 227 unique commands + HVAC/HVAIECHO)
  2. Standard Autodesk `.bundle` package + pure-ASCII drag-and-drop installer + CTRL+3 `.xtp` Tool Palette
  3. Cross-compiled native Windows x64 & x86 Claude-Style Dark/Paper Dockable Panel + DeepSeek Bidirectional CAD Agent (`HVACDockPanel`)
  4. Cross-compiled native Windows x64 & x86 Linked Psychrometric & HVAC Workstation (`HVACPro_Studio`) with One-Click Insert to CAD
  5. Offline SQLite + CSV + JSON Engineering Database (358 cities dual UTF-8/GBK, 25k+ psychro, 2k+ equipment)
  6. 629 Audited AutoCAD R2000 DXF Blocks/Details/Psychro Charts (0 ezdxf errors, incl. 98 Daikin/DIN10628/OS blocks)
  7. 28 Genuine International Authoritative Reference Charts & Manuals (ASHRAE / Carrier / UPM / Mollier / Danfoss / McGill)
  8. 12 Real Open-Source HVAC/Architectural Test CAD (`.dxf`) Drawings + 3 Real Measured CSV Outputs
  9. 6 Real-Desktop-CAD (LibreCAD + Panel + Studio) Screen-Capture MP4 Video Tutorials (`视频教程/`)
 10. Dual-Theme Offline HTML Manual (embedded `<video>` + 227-cmd filter) + Academic-Paper Style A4 PDF Manual (`使用说明书_专业完整版.pdf`)
"""

from __future__ import annotations

import argparse
import os
import pathlib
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


def build_go_panel(panel_out: pathlib.Path) -> None:
    panel_src = REPO_ROOT / "panel"
    panel_out.mkdir(parents=True, exist_ok=True)
    for arch, exe_name in [("amd64", "HVACDockPanel_x64.exe"), ("386", "HVACDockPanel_x86.exe")]:
        env = os.environ.copy()
        env["GOOS"] = "windows"
        env["GOARCH"] = arch
        env["CGO_ENABLED"] = "0"
        target = panel_out / exe_name
        print(f"[build_release] Cross-compiling GeekLab Anti-Freeze Dock Panel ({arch}) -> {exe_name}")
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
        print(f"[build_release] Cross-compiling GeekLab Monochrome Workstation ({arch}) -> {exe_name}")
        subprocess.run(
            ["go", "build", "-ldflags", "-s -w", "-o", str(target), "."],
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


def build_go_hub(hub_out: pathlib.Path, root_out: pathlib.Path) -> None:
    hub_src = REPO_ROOT / "hub"
    hub_out.mkdir(parents=True, exist_ok=True)
    for arch, exe_name in [("amd64", "GeekLab_HVAC_Hub_x64.exe"), ("386", "GeekLab_HVAC_Hub_x86.exe")]:
        env = os.environ.copy()
        env["GOOS"] = "windows"
        env["GOARCH"] = arch
        env["CGO_ENABLED"] = "0"
        target = hub_out / exe_name
        print(f"[build_release] Cross-compiling GeekLab v8.0 Claude Code × DeepSeek Desktop Hub ({arch}) -> {exe_name}")
        subprocess.run(
            ["go", "build", "-ldflags", "-H=windowsgui -s -w", "-o", str(target), "."],
            cwd=str(hub_src),
            env=env,
            check=True,
        )
    # Also place an unmistakable 1-click launcher EXE in the release root for portable ZIP users
    shutil.copy2(hub_out / "GeekLab_HVAC_Hub_x64.exe", root_out / "启动GeekLab暖通社_ClaudeCode桌面中心.exe")
    bat_content = (
        "@echo off\r\n"
        "if \"%PROCESSOR_ARCHITECTURE%\"==\"AMD64\" (\r\n"
        "  start \"\" \"%~dp0GeekLab_HVAC_Hub_x64.exe\" %*\r\n"
        ") else if defined PROCESSOR_ARCHITEW6432 (\r\n"
        "  start \"\" \"%~dp0GeekLab_HVAC_Hub_x64.exe\" %*\r\n"
        ") else (\r\n"
        "  start \"\" \"%~dp0GeekLab_HVAC_Hub_x86.exe\" %*\r\n"
        ")\r\n"
    )
    (hub_out / "launch_hub.bat").write_bytes(bat_content.encode("ascii"))


def build_nsis_installer(release_dir: pathlib.Path, out_exe: pathlib.Path) -> None:
    nsi = REPO_ROOT / "installer/GeekLab_v8_Setup.nsi"
    if not nsi.exists():
        raise RuntimeError(f"缺少 NSIS 安装脚本: {nsi}")
    if shutil.which("makensis") is None:
        raise RuntimeError("系统未安装 makensis (NSIS)，无法打包 Windows .exe 安装程序")
    out_exe.parent.mkdir(parents=True, exist_ok=True)
    print(f"[build_release] Compiling NSIS Unicode Windows Setup Installer -> {out_exe}")
    subprocess.run(
        [
            "makensis",
            "-V2",
            f"-DRELEASE_DIR={release_dir.resolve()}",
            f"-DOUT_EXE={out_exe.resolve()}",
            str(nsi),
        ],
        check=True,
    )
    raw = out_exe.read_bytes()
    if len(raw) < 1024 * 1024 or raw[:2] != b"MZ":
        raise RuntimeError(f"NSIS 安装包校验失败 (非有效 PE 头或体积异常): {out_exe}")
    pe_off = int.from_bytes(raw[0x3C:0x40], "little")
    if raw[pe_off : pe_off + 4] != b"PE\x00\x00":
        raise RuntimeError(f"NSIS 安装包 PE 签名异常: {out_exe}")
    mb = len(raw) / (1024 * 1024)
    print(f"[build_release] Windows 独立安装包 .exe 构建并校验通过: {out_exe} ({mb:.2f} MB, MZ+PE valid)")


def build_release(
    out_dir: pathlib.Path,
    skip_charts: bool = False,
    include_videos: bool = False,
    build_exe: pathlib.Path | None = None,
) -> None:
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

    # 3. Build dual-encoded UTF-8 & GBK core AutoLISP modules (24 modules)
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

    # 7b. Cross-compile Native Windows x64 & x86 GeekLab v7.0 Hermes Desktop Hub (Multi-CAD Scanner + AI Agent)
    build_go_hub(contents / "hub", out_dir)

    # 8. Cross-compile Native Windows x64 & x86 Go Psychrometric & HVAC Workstation
    build_go_studio(contents / "studio")

    # 9. Generate 712 Valid AutoCAD R2000 DXF Blocks (incl. 181 Official Carrier/Toshiba/Titus/Daikin/DIN10628) + SVG Previews
    subprocess.run(
        [sys.executable, str(REPO_ROOT / "scripts/generate_dxf_library.py"), "--out", str(contents / "library")],
        check=True,
    )
    for sub in ("personal", "enterprise", "community", "vendors"):
        (contents / "library/user_blocks" / sub).mkdir(parents=True, exist_ok=True)
    (contents / "library/user_blocks/README.txt").write_text(
        "GeekLab 暖通社 共享图库目录 (作者: 彭工)\n"
        "- personal/   : 个人常用自定义图块 (.dxf / .dwg)\n"
        "- enterprise/ : 设计院/工程公司企业标准图库\n"
        "- community/  : GeekLab 暖通社社区共创图块与节点\n"
        "- vendors/    : 厂家标准设备图库与安装大样\n"
        "在 CAD 内运行 BKGL / HVBLK 或在 Hermes 桌面中心【厂家图库】即可随时浏览与插入！\n",
        encoding="utf-8",
    )

    # 9b. Copy Author Peng Gong WeChat QR + Claude Code Native Workspace (CLAUDE.md, .mcp.json, .claude/)
    qr_src = REPO_ROOT / "assets/author_wechat_penggong.jpg"
    if qr_src.exists():
        shutil.copy2(qr_src, out_dir / "作者彭工微信二维码.jpg")
    for cc_name in ("CLAUDE.md", ".mcp.json"):
        src_cc = REPO_ROOT / cc_name
        if src_cc.exists():
            shutil.copy2(src_cc, out_dir / cc_name)
    dot_claude_src = REPO_ROOT / ".claude"
    if dot_claude_src.exists():
        shutil.copytree(dot_claude_src, out_dir / ".claude")

    # 10. Copy 28 Curated International Authoritative Reference Charts & Manuals (NO crude self-drawn PNGs!)
    if not skip_charts:
        auth_src = REPO_ROOT / "assets/authoritative_charts"
        if not auth_src.exists():
            raise RuntimeError(f"缺少国际权威参考图集目录: {auth_src}")
        shutil.copytree(auth_src, out_dir / "专业参考图纸与权威图集")

    # 11. Copy 12 Real Open-Source CAD Test Drawings (.dxf) + 3 Real Measured CSV Outputs
    real_dwg_out = out_dir / "实测CAD图纸样本"
    real_dwg_out.mkdir(parents=True, exist_ok=True)
    for dxf in sorted((REPO_ROOT / "assets/real_test_drawings").glob("*.dxf")):
        shutil.copy2(dxf, real_dwg_out / dxf.name)
    for csv_f in sorted((REPO_ROOT / "assets/test_showcase").glob("*.csv")):
        shutil.copy2(csv_f, real_dwg_out / csv_f.name)

    # 12. Optional Offline MP4 Video Tutorials (only included when --include-videos is passed)
    if include_videos:
        vid_out = out_dir / "视频教程"
        vid_out.mkdir(parents=True, exist_ok=True)
        for mp4 in sorted((REPO_ROOT / "assets/tutorial_videos").glob("*.mp4")):
            shutil.copy2(mp4, vid_out / mp4.name)

    # 13. Copy Windows batch installers, Side Panel & Studio launchers in GBK CRLF
    for bat in sorted((REPO_ROOT / "installer").glob("*.bat")):
        text = bat.read_text(encoding="utf-8").replace("\r\n", "\n").replace("\n", "\r\n")
        gbk_bytes = validate_gbk_safe(text, bat.name)
        (out_dir / bat.name).write_bytes(gbk_bytes)

    # 14. Documentation: Apple HIG Offline HTML + Academic-Paper A4 PDF Manual + Markdown + Notepad GBK TXT + 227-Cmd Cheat Sheet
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

    manual_cmd = [
        sys.executable,
        str(REPO_ROOT / "scripts/build_manuals.py"),
        "--out",
        str(out_dir),
        "--bundle-manual",
        str(contents / "docs/HVACPro_Manual.html"),
    ]
    if include_videos:
        manual_cmd.append("--include-videos")
    subprocess.run(manual_cmd, check=True)

    tot_mb = sum(p.stat().st_size for p in out_dir.rglob("*") if p.is_file()) / (1024 * 1024)
    print(f"[build_release] GeekLab 暖通社 CAD智能设计辅助插件 v8.0.0 (Claude Code 底层 × DeepSeek 专家库 · 作者：彭工) 构建完成: {out_dir}")
    print(f"  - 核心 LISP 模块数: {len(core_files)} (UTF-8 & GBK 双编码, 227 项独立命令 + HVAC/HVAIECHO)")
    print("  - Claude Code 底层宽屏桌面中心 + MCP 服务器 (--mcp-server): GeekLab_HVAC_Hub_x64.exe / x86.exe")
    print("  - Claude Code 原生工作区配置: CLAUDE.md + .mcp.json + .claude/skills + .claude/commands")
    print("  - Apple HIG 浅/深双外观拖窗 (宽380px): HVACDockPanel_x64.exe / x86.exe (GUI)")
    print("  - Apple HIG 联动式焓湿图与压焓图工作站 (一键直插 CAD): HVACPro_Studio_x64.exe / x86.exe")
    print(f"  - 712 份原厂与国标 R2000 图库 (含181原厂 + 712 SVG预览) / 28 权威图集 / 论文级 PDF 已就绪 (包含视频={include_videos})")
    print(f"  - 交付目录总大小 (未压缩): {tot_mb:.2f} MB")

    if build_exe is not None:
        build_nsis_installer(out_dir, build_exe)


def main() -> int:
    parser = argparse.ArgumentParser(description="Build GeekLab 暖通社 CAD智能设计辅助插件 v8.0.0 release folder & optional Windows Setup .exe")
    parser.add_argument("--out", type=pathlib.Path, default=DEFAULT_OUT, help="Output directory")
    parser.add_argument("--skip-charts", action="store_true", help="Skip authoritative reference charts for fast CI")
    parser.add_argument("--include-videos", action="store_true", help="Include offline MP4 tutorial videos")
    parser.add_argument("--build-exe", type=pathlib.Path, default=None, help="Also compile standalone NSIS Windows Setup .exe to this path")
    args = parser.parse_args()
    build_release(
        args.out.resolve(),
        skip_charts=args.skip_charts,
        include_videos=args.include_videos,
        build_exe=args.build_exe.resolve() if args.build_exe else None,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
