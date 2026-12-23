#!/usr/bin/env python3
"""
HVACPro Release Packager (scripts/build_release.py)
Generates the ready-to-use CAD plugin distribution folder (`HVACPro_CAD_Plugin/`)
containing dual-encoded UTF-8 & GBK (CP936) AutoLISP/DCL/MNU assets inside a
standard Autodesk `.bundle` package, plus Windows installers and user manuals.
"""

from __future__ import annotations

import argparse
import pathlib
import shutil
import sys


REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
DEFAULT_OUT = REPO_ROOT.parent / "HVACPro_CAD_Plugin"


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
    # Normalize to Windows CRLF for maximum AutoCAD 2004-2027+ compatibility
    crlf_text = text.replace("\r\n", "\n").replace("\r", "\n").replace("\n", "\r\n")
    gbk_bytes = validate_gbk_safe(crlf_text, str(src_file.relative_to(REPO_ROOT)))

    utf8_dst.parent.mkdir(parents=True, exist_ok=True)
    gbk_dst.parent.mkdir(parents=True, exist_ok=True)
    utf8_dst.write_bytes(crlf_text.encode("utf-8"))
    gbk_dst.write_bytes(gbk_bytes)


def build_release(out_dir: pathlib.Path) -> None:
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

    # 3. Build dual-encoded UTF-8 & GBK core AutoLISP modules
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

    # 5. Build dual-encoded UTF-8 & GBK MNU menu files
    for mnu in sorted((REPO_ROOT / "src/menu").glob("*.mnu")):
        write_utf8_and_gbk(
            mnu,
            contents / "menu/utf8" / mnu.name,
            contents / "menu/gbk" / mnu.name,
        )

    # 6. Copy Windows batch installers in GBK CRLF (native cmd.exe friendly)
    for bat in sorted((REPO_ROOT / "installer").glob("*.bat")):
        text = bat.read_text(encoding="utf-8").replace("\r\n", "\n").replace("\n", "\r\n")
        gbk_bytes = validate_gbk_safe(text, bat.name)
        (out_dir / bat.name).write_bytes(gbk_bytes)

    # 7. Copy user documentation & quick-reference cheat sheet if present
    manual_md = REPO_ROOT / "docs/使用说明书.md"
    if manual_md.exists():
        md_text = manual_md.read_text(encoding="utf-8")
        (out_dir / "使用说明书.md").write_text(md_text, encoding="utf-8")
        # Also write Windows Notepad friendly GBK CRLF text edition
        plain = md_text.replace("\r\n", "\n").replace("\n", "\r\n")
        (out_dir / "使用说明书(记事本可读).txt").write_bytes(
            plain.encode("gbk", errors="replace")
        )

    cheat_txt = REPO_ROOT / "docs/快捷键速查表.txt"
    if cheat_txt.exists():
        c_text = cheat_txt.read_text(encoding="utf-8").replace("\r\n", "\n").replace("\n", "\r\n")
        (out_dir / "快捷键速查表.txt").write_bytes(validate_gbk_safe(c_text, "快捷键速查表.txt"))

    print(f"[build_release] 构建完成: {out_dir}")
    print(f"  - 核心 LISP 模块数: {len(core_files)} (已同时生成 UTF-8 与 GBK 双编码)")
    print(f"  - 插件包路径: {bundle}")


def main() -> int:
    parser = argparse.ArgumentParser(description="Build HVACPro CAD plugin release folder")
    parser.add_argument("--out", type=pathlib.Path, default=DEFAULT_OUT, help="Output directory")
    args = parser.parse_args()
    build_release(args.out.resolve())
    return 0


if __name__ == "__main__":
    sys.exit(main())
