#!/usr/bin/env python3
"""
GeekLab 暖通社 v5.0.0 — 6 集离线高清黑白工程风 MP4 视频教程生成器
输出：
  assets/tutorial_videos/01..06.mp4 (1280x720, 24fps, H.264 yuv420p, +faststart)
  assets/test_showcase/vid_thumb_01..06.png (供 PDF 说明书视频索引节选展示)
设计风格：纯黑白极简设计院工程风（白底黑字、细实线边框、零蓝色填充、零科技风渐变）。
"""

from __future__ import annotations

import json
import pathlib
import subprocess
import tempfile
from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
SHOWCASE = REPO_ROOT / "assets/test_showcase"
OUT_VID_DIR = REPO_ROOT / "assets/tutorial_videos"
OUT_VID_DIR.mkdir(parents=True, exist_ok=True)

W, H = 1280, 720
FPS = 24

FONT_REG = "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc"
FONT_BOLD = "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc"
FONT_MONO = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"
FONT_MONO_B = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"


def f_reg(size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(FONT_REG, size, index=2)


def f_bold(size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(FONT_BOLD, size, index=2)


def f_mono(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(FONT_MONO_B if bold else FONT_MONO, size)


def wrap_lines(draw: ImageDraw.ImageDraw, text: str, font: ImageFont.FreeTypeFont, max_w: int) -> list[str]:
    lines: list[str] = []
    for para in text.split("\n"):
        if not para:
            lines.append("")
            continue
        cur = ""
        for ch in para:
            cand = cur + ch
            if draw.textlength(cand, font=font) <= max_w:
                cur = cand
            else:
                if cur:
                    lines.append(cur)
                cur = ch
        if cur:
            lines.append(cur)
    return lines


def draw_wrapped(
    draw: ImageDraw.ImageDraw,
    xy: tuple[int, int],
    text: str,
    font: ImageFont.FreeTypeFont,
    max_w: int,
    fill: str = "#111111",
    line_gap: int = 8,
) -> int:
    x, y = xy
    for ln in wrap_lines(draw, text, font, max_w):
        draw.text((x, y), ln, font=font, fill=fill)
        bbox = draw.textbbox((0, 0), ln or "国", font=font)
        y += (bbox[3] - bbox[1]) + line_gap
    return y


def draw_base_frame(ep_num: str, ep_title: str, slide_idx: int, total_slides: int, subtitle: str) -> tuple[Image.Image, ImageDraw.ImageDraw]:
    """Create pure monochrome white-paper engineering video frame with header, footer & progress bar."""
    img = Image.new("RGB", (W, H), "#FFFFFF")
    d = ImageDraw.Draw(img)

    # Outer engineering frame
    d.rectangle([18, 16, W - 18, H - 16], outline="#111111", width=2)

    # Top Header Bar (pure white paper, ink black badge, hairline rule)
    d.rectangle([32, 28, 178, 58], fill="#111111")
    d.text((44, 33), f"教程 EP.{ep_num}", font=f_bold(17), fill="#FFFFFF")
    d.text((194, 32), ep_title, font=f_bold(20), fill="#111111")
    brand = "GeekLab 暖通社 v5.0.0"
    bw = d.textlength(brand, font=f_reg(15))
    d.text((W - 36 - bw, 35), brand, font=f_reg(15), fill="#444444")
    d.line([18, 68, W - 18, 68], fill="#111111", width=2)

    # Bottom Subtitle Strip + Progress Bar (height 86px from bottom)
    sub_top = H - 100
    d.line([18, sub_top, W - 18, sub_top], fill="#111111", width=1)
    d.rectangle([20, sub_top + 1, W - 20, H - 18], fill="#F6F6F6")
    # Step indicator pill
    step_str = f"步骤 {slide_idx}/{total_slides}"
    d.rectangle([34, sub_top + 14, 134, sub_top + 42], fill="#111111")
    d.text((48, sub_top + 18), step_str, font=f_bold(14), fill="#FFFFFF")
    # Subtitle text
    draw_wrapped(d, (150, sub_top + 14), subtitle, f_reg(16), W - 190, fill="#111111", line_gap=5)

    # Bottom crisp monochrome progress bar
    bar_x0, bar_x1, bar_y = 34, W - 34, H - 28
    d.rectangle([bar_x0, bar_y, bar_x1, bar_y + 5], fill="#DCDCDC")
    prog_w = int((bar_x1 - bar_x0) * (slide_idx / total_slides))
    d.rectangle([bar_x0, bar_y, bar_x0 + prog_w, bar_y + 5], fill="#111111")

    return img, d


def paste_contained(canvas: Image.Image, img_path: pathlib.Path, box: tuple[int, int, int, int], border: bool = True):
    """Paste an image scaled cleanly inside box (x0,y0,x1,y1) preserving aspect ratio."""
    x0, y0, x1, y1 = box
    bw, bh = x1 - x0, y1 - y0
    src = Image.open(img_path).convert("RGB")
    scale = min((bw - 8) / src.width, (bh - 8) / src.height)
    nw, nh = max(1, int(src.width * scale)), max(1, int(src.height * scale))
    resized = src.resize((nw, nh), Image.Resampling.LANCZOS)
    px = x0 + (bw - nw) // 2
    py = y0 + (bh - nh) // 2
    draw = ImageDraw.Draw(canvas)
    draw.rectangle([x0, y0, x1, y1], fill="#FFFFFF", outline="#222222" if border else None, width=1)
    canvas.paste(resized, (px, py))


def draw_title_card(ep_num: str, ep_title: str, module_tag: str, bullets: list[str], cmds: str) -> Image.Image:
    img, d = draw_base_frame(ep_num, ep_title, 1, 5, f"欢迎观看 GeekLab 暖通社 v5.0.0 实战视频教程 · 第 {ep_num} 集：{ep_title}")

    # Centered clean publication cover layout inside main frame (y=80..605)
    d.rectangle([70, 110, W - 70, 585], fill="#FFFFFF", outline="#111111", width=2)
    d.rectangle([70, 110, W - 70, 166], fill="#111111")
    d.text((98, 125), f"GEEKLAB 暖通社 · CAD 智能设计辅助插件 v5.0.0  |  {module_tag}", font=f_bold(19), fill="#FFFFFF")

    d.text((100, 198), f"第 {ep_num} 集", font=f_bold(22), fill="#555555")
    d.text((100, 232), ep_title, font=f_bold(34), fill="#111111")
    d.line([100, 290, W - 100, 290], fill="#111111", width=2)

    d.text((100, 312), "本集核心操作要点：", font=f_bold(18), fill="#111111")
    y = 350
    for i, b in enumerate(bullets, 1):
        d.rectangle([104, y + 4, 126, y + 26], fill="#111111")
        d.text((110, y + 4), str(i), font=f_bold(14), fill="#FFFFFF")
        d.text((140, y + 3), b, font=f_reg(18), fill="#222222")
        y += 40

    # Command strip at bottom of card
    d.rectangle([100, 520, W - 100, 562], fill="#F3F3F3", outline="#333333", width=1)
    d.text((116, 530), f"涉及高频命令：{cmds}", font=f_bold(16), fill="#111111")
    return img


def draw_panel_mockup(d: ImageDraw.ImageDraw, x: int, y: int, w: int, h: int, active_mod: str, cmds: list[tuple[str, str]], highlight_idx: int = 0):
    """Draw a sharp monochrome vector mockup of GeekLab v5.0 Win32 Dockable Side Panel."""
    d.rectangle([x, y, x + w, y + h], fill="#FFFFFF", outline="#111111", width=2)
    # Title bar
    d.rectangle([x, y, x + w, y + 34], fill="#111111")
    d.text((x + 12, y + 7), "GeekLab 暖通社 v5.0  [左|右|黑白|×]", font=f_bold(13), fill="#FFFFFF")
    # Search bar
    d.rectangle([x + 10, y + 44, x + w - 10, y + 72], fill="#F8F8F8", outline="#333333", width=1)
    d.text((x + 18, y + 49), "搜索命令 / 拼音 / 中文描述...", font=f_reg(13), fill="#666666")
    # Status bar
    d.rectangle([x + 10, y + 80, x + w - 10, y + 106], fill="#F2F2F2", outline="#CCCCCC", width=1)
    d.text((x + 18, y + 85), f"● 已连接 AutoCAD · 异步零卡顿 | {active_mod}", font=f_bold(12), fill="#111111")

    # Command buttons
    cy = y + 118
    for idx, (code, label) in enumerate(cmds):
        if cy + 38 > y + h - 46:
            break
        is_hi = idx == highlight_idx
        fill = "#111111" if is_hi else "#FFFFFF"
        txt_c = "#FFFFFF" if is_hi else "#111111"
        sub_c = "#E0E0E0" if is_hi else "#555555"
        d.rectangle([x + 10, cy, x + w - 10, cy + 34], fill=fill, outline="#111111", width=1)
        d.text((x + 18, cy + 7), f"{code:<7}", font=f_mono(13, bold=True), fill=txt_c)
        d.text((x + 92, cy + 7), label, font=f_reg(13), fill=sub_c)
        cy += 40

    # Bottom AI quick bar
    d.rectangle([x + 10, y + h - 38, x + w - 10, y + h - 10], fill="#F4F4F4", outline="#111111", width=1)
    d.text((x + 18, y + h - 32), "AI 助手 > 输入自然语言直驱 CAD 命令", font=f_reg(12), fill="#222222")


def draw_cli_box(d: ImageDraw.ImageDraw, x: int, y: int, w: int, h: int, title: str, lines: list[str]):
    """Draw a monochrome AutoCAD command-line transcript box."""
    d.rectangle([x, y, x + w, y + h], fill="#FAFAFA", outline="#111111", width=1)
    d.rectangle([x, y, x + w, y + 28], fill="#EFEFEF", outline="#111111", width=1)
    d.text((x + 12, y + 5), title, font=f_bold(13), fill="#111111")
    cy = y + 36
    for ln in lines:
        if cy + 20 > y + h - 6:
            break
        is_cmd = ln.startswith("命令:") or ln.startswith(">")
        d.text((x + 12, cy), ln, font=f_bold(13) if is_cmd else f_reg(13), fill="#000000" if is_cmd else "#333333")
        cy += 22


def draw_image_demo_slide(
    ep_num: str,
    ep_title: str,
    slide_idx: int,
    total_slides: int,
    heading: str,
    img_path: pathlib.Path,
    cli_title: str,
    cli_lines: list[str],
    kpi_rows: list[tuple[str, str]],
    subtitle: str,
) -> Image.Image:
    """Left 64% real CAD/Studio showcase image, Right 36% command transcript + real measured KPIs."""
    img, d = draw_base_frame(ep_num, ep_title, slide_idx, total_slides, subtitle)

    # Section title strip
    d.text((36, 78), heading, font=f_bold(19), fill="#111111")
    d.line([36, 108, W - 36, 108], fill="#CCCCCC", width=1)

    # Left: Real CAD Render / Studio Image
    paste_contained(img, img_path, (36, 118, 836, 606), border=True)

    # Right top: CAD Command Line Walkthrough
    draw_cli_box(d, 852, 118, W - 888, 250, cli_title, cli_lines)

    # Right bottom: Measured Verification Metrics
    kx, ky, kw, kh = 852, 382, W - 888, 224
    d.rectangle([kx, ky, kx + kw, ky + kh], fill="#FFFFFF", outline="#111111", width=1)
    d.rectangle([kx, ky, kx + kw, ky + 30], fill="#111111")
    d.text((kx + 12, ky + 6), "实测核心输出指标", font=f_bold(13), fill="#FFFFFF")
    ry = ky + 40
    for k, v in kpi_rows:
        if ry + 28 > ky + kh:
            break
        d.line([kx + 12, ry + 26, kx + kw - 12, ry + 26], fill="#E2E2E2", width=1)
        d.text((kx + 14, ry + 3), k, font=f_reg(13), fill="#444444")
        vw = d.textlength(v, font=f_bold(13))
        d.text((kx + kw - 14 - vw, ry + 3), v, font=f_bold(13), fill="#000000")
        ry += 30

    return img


def draw_two_col_workflow_slide(
    ep_num: str,
    ep_title: str,
    slide_idx: int,
    total_slides: int,
    heading: str,
    left_title: str,
    steps: list[tuple[str, str]],
    right_panel_mod: str,
    right_panel_cmds: list[tuple[str, str]],
    highlight_idx: int,
    cli_lines: list[str],
    subtitle: str,
) -> Image.Image:
    """Left workflow cards + CLI, Right authentic monochrome Win32 Dockable Side Panel mockup."""
    img, d = draw_base_frame(ep_num, ep_title, slide_idx, total_slides, subtitle)
    d.text((36, 78), heading, font=f_bold(19), fill="#111111")
    d.line([36, 108, W - 36, 108], fill="#CCCCCC", width=1)

    # Left top: Step-by-step workflow cards
    lx, ly, lw = 36, 120, 770
    d.rectangle([lx, ly, lx + lw, ly + 290], fill="#FFFFFF", outline="#111111", width=1)
    d.rectangle([lx, ly, lx + lw, ly + 32], fill="#111111")
    d.text((lx + 14, ly + 6), left_title, font=f_bold(14), fill="#FFFFFF")
    cy = ly + 44
    for idx, (st_title, st_desc) in enumerate(steps, 1):
        d.rectangle([lx + 16, cy, lx + 42, cy + 26], fill="#111111")
        d.text((lx + 24, cy + 3), str(idx), font=f_bold(14), fill="#FFFFFF")
        d.text((lx + 54, cy + 2), st_title, font=f_bold(15), fill="#111111")
        d.text((lx + 54, cy + 24), st_desc, font=f_reg(13), fill="#444444")
        cy += 58

    # Left bottom: Command-line interaction log
    draw_cli_box(d, lx, ly + 304, lw, 182, "AutoCAD / 中望 / 浩辰 命令行实操回显", cli_lines)

    # Right: Monochrome Dockable Side Panel Mockup
    draw_panel_mockup(d, 828, 120, W - 864, 486, right_panel_mod, right_panel_cmds, highlight_idx=highlight_idx)
    return img


def draw_summary_slide(
    ep_num: str,
    ep_title: str,
    total_slides: int,
    table_headers: list[str],
    table_rows: list[list[str]],
    tips: list[str],
    subtitle: str,
) -> Image.Image:
    """Crisp GB three-line summary table + engineering best-practice notes."""
    img, d = draw_base_frame(ep_num, ep_title, total_slides, total_slides, subtitle)
    d.text((36, 78), f"第 {ep_num} 集命令速查表与设计院工程实践要点", font=f_bold(19), fill="#111111")

    # GB three-line table
    tx, ty, tw = 36, 118, W - 72
    col_w = [130, 240, tw - 370]
    # Top thick rule
    d.line([tx, ty, tx + tw, ty], fill="#111111", width=3)
    d.rectangle([tx, ty + 2, tx + tw, ty + 38], fill="#EFEFEF")
    cx = tx
    for hdr, cw in zip(table_headers, col_w):
        d.text((cx + 12, ty + 10), hdr, font=f_bold(15), fill="#111111")
        cx += cw
    d.line([tx, ty + 38, tx + tw, ty + 38], fill="#111111", width=2)

    ry = ty + 40
    for idx, row in enumerate(table_rows):
        if idx % 2 == 1:
            d.rectangle([tx, ry, tx + tw, ry + 38], fill="#FAFAFA")
        cx = tx
        for cidx, (cell, cw) in enumerate(zip(row, col_w)):
            fnt = f_mono(14, bold=True) if (cidx == 0 and cell.isascii()) else (f_bold(14) if cidx <= 1 else f_reg(14))
            d.text((cx + 12, ry + 10), cell, font=fnt, fill="#111111")
            cx += cw
        d.line([tx, ry + 38, tx + tw, ry + 38], fill="#D8D8D8", width=1)
        ry += 38
    d.line([tx, ry, tx + tw, ry], fill="#111111", width=3)

    # Bottom best-practice notes box
    by = max(ry + 22, 430)
    d.rectangle([36, by, W - 36, 604], fill="#F8F8F8", outline="#111111", width=1)
    d.rectangle([36, by, 44, 604], fill="#111111")
    d.text((60, by + 12), "工程实践提示：", font=f_bold(15), fill="#111111")
    ty2 = by + 40
    for tip in tips:
        d.text((60, ty2), f"· {tip}", font=f_reg(14), fill="#222222")
        ty2 += 28
    return img


def encode_slides_to_mp4(slides: list[Image.Image], out_mp4: pathlib.Path, sec_per_slide: float = 4.6, fade_sec: float = 0.5):
    """Assemble PIL slides into a smooth crossfaded 720p H.264 yuv420p MP4 using ffmpeg xfade."""
    with tempfile.TemporaryDirectory() as td:
        td_path = pathlib.Path(td)
        paths = []
        for idx, im in enumerate(slides):
            p = td_path / f"s{idx:02d}.png"
            im.save(p, "PNG")
            paths.append(p)

        cmd = ["ffmpeg", "-y", "-hide_banner", "-loglevel", "error"]
        for p in paths:
            cmd.extend(["-loop", "1", "-t", str(sec_per_slide), "-i", str(p)])

        # Build xfade chain
        n = len(paths)
        filters = []
        for i in range(n):
            filters.append(f"[{i}:v]fps={FPS},format=yuv420p,setsar=1[v{i}]")
        prev = "v0"
        offset = sec_per_slide - fade_sec
        for i in range(1, n):
            nxt = f"xf{i}" if i < n - 1 else "vout"
            filters.append(f"[{prev}][v{i}]xfade=transition=fade:duration={fade_sec}:offset={offset:.2f}[{nxt}]")
            prev = nxt
            offset += sec_per_slide - fade_sec

        cmd.extend([
            "-filter_complex", ";".join(filters),
            "-map", "[vout]",
            "-c:v", "libx264",
            "-preset", "medium",
            "-crf", "22",
            "-pix_fmt", "yuv420p",
            "-movflags", "+faststart",
            str(out_mp4),
        ])
        subprocess.run(cmd, check=True)


def build_all_tutorials():
    results = json.loads((SHOWCASE / "test_results.json").read_text(encoding="utf-8"))
    c1, c2, c3, c4, c5, c6 = results["cases"]

    episodes = []

    # -------------------------------------------------------------------------
    # EP 01: 一键安装与黑白常驻侧边拖窗上手指南
    # -------------------------------------------------------------------------
    ep1_slides = [
        draw_title_card(
            "01",
            "一键安装与黑白常驻侧边拖窗上手指南",
            "全版本兼容 · 零卡顿架构",
            [
                "双击【一键安装.bat】自动部署至 AutoCAD 2012-2027+ / LT 2024+ 插件目录",
                "旧版 AutoCAD 2004-2011 / 中望 CAD / 浩辰 CAD 直接拖入 Install_HVACPro.lsp",
                "v5.0 彻底重构 Win32 主线程锁与异步命令派发，根治启动卡死/未响应",
                "全新纯黑白极简设计院视觉风格，支持左/右吸附、一键折叠与实时搜索",
            ],
            "HVPANEL / HV / HVSET / HVLAY / HVVER",
        ),
        draw_two_col_workflow_slide(
            "01", "一键安装与黑白常驻侧边拖窗上手指南", 2, 5,
            "1. 全版本 CAD 零门槛安装与首次启动检查",
            "安装部署三步流程",
            [
                ("完整解压压缩包（切勿在压缩包内直接双击）", "右键解压至桌面或 D 盘英文/中文目录均可"),
                ("运行【一键安装.bat】或拖入 Install_HVACPro.lsp", "自动复制 HVACPro.bundle 至 Autodesk ApplicationPlugins"),
                ("重启 CAD 自动加载十大模块 222 项命令", "命令行打印 GeekLab v5.0.0 就绪并异步唤出黑白侧边拖窗"),
                ("若需手动打开或关闭自动启动", "输入 HVPANEL 随时唤出；在 HVSET 中自由开关自启选项"),
            ],
            "全部模块 (222项)",
            [("HVSET", "全局比例与出图字高设置"), ("HVLAY", "一键建立国标暖通图层"), ("HV", "原生 DCL 总控导航面板"), ("HVPANEL", "唤出黑白常驻侧边拖窗"), ("HVAI", "AI 自然语言指令助手"), ("HXSTUDIO", "启动独立焓湿图工作站")],
            highlight_idx=3,
            cli_lines=[
                "[GeekLab 暖通社 v5.0.0] 已加载 24 核心模块 / 222 项专业命令。",
                "提示：输入 HV 打开导航面板，HVPANEL 打开侧边拖窗，HVAI 启动 AI 助手。",
                "命令: HVSET  -> 当前比例 1:100 | 字高 3.0mm | 自动拖窗=开",
                "命令: HVLAY  -> 已创建 24 个国标暖通图层（风管/水管/设备/审图/提资）。",
            ],
            subtitle="安装完成后重启 CAD，插件自动通过 PackageContents.xml 加载，左侧或右侧弹出纯黑白极简侧边拖窗。",
        ),
        draw_two_col_workflow_slide(
            "01", "一键安装与黑白常驻侧边拖窗上手指南", 3, 5,
            "2. v5.0 拖窗架构升级：彻底解决“未响应”卡死问题",
            "v5.0 底层稳定性 6 项核心修复",
            [
                ("主线程锁定 (LockOSThread)", "固定 Win32 GetMessage 消息循环线程，杜绝 Go 调度迁移死锁"),
                ("零回调泄漏 (Static EnumCB)", "移除每 250ms 重复分配系统回调，彻底消除 2000 槽位耗尽崩溃"),
                ("异步命令派发 (Async Goroutine)", "点击按钮 0ms 返回界面不冻结，WM_COPYDATA 超时自动保护"),
                ("智能置顶节流 (500ms + SizeMove Guard)", "拖动或缩放窗体时暂停同步，状态无变化绝不重复触发重绘"),
            ],
            "模块01 底图处理",
            [("DTQL", "一键清理建筑底图"), ("DTCL", "建筑底图一键灰显"), ("DTDB", "新旧建筑底图智能对比"), ("DTTH", "一键替换建筑底图"), ("PLJD", "多段线冗余顶点抽稀"), ("JHTJ", "全图实体类型与图层诊断")],
            highlight_idx=0,
            cli_lines=[
                "日志追踪路径: %APPDATA%\\GeekLabHVAC\\panel.log",
                "单实例互斥锁: Local\\GeekLab_HVAC_DockPanel_v5 (秒级检测不重复拉起)",
                "配色方案: 默认纯黑白设计院纸面风格（白底黑字 / 零蓝色填充）",
                "提示: 顶部 [左]/[右] 切换贴边吸附，[黑白] 切换高对比反色，[—] 折叠成窄条。",
            ],
            subtitle="v5.0 从底层彻底修复了侧边拖窗启动卡死与拖动卡顿问题，点击任何命令按钮均异步派发，界面始终流畅响应。",
        ),
        draw_image_demo_slide(
            "01", "一键安装与黑白常驻侧边拖窗上手指南", 4, 5,
            "3. 配套本地工作站预览：黑白极简风格贯穿全套工具",
            SHOWCASE / "studio_v5_monochrome.png",
            "在 CAD 中一键联动工作站",
            [
                "命令: HXSTUDIO",
                "正在启动 GeekLab 暖通社 v5.0 本地工程计算工作站...",
                "监听本地环回端口 http://127.0.0.1:xxxxx",
                "默认加载: 135° 国标斜角 i-d 焓湿图",
                "支持: 12种空气过程 + 358城气象 + 10种制冷剂压焓图",
                "点击 [导出 AutoCAD 矢量 DXF] 直接插入当前施工图！",
            ],
            [("视觉规范", "纯黑白设计院风（零蓝填充）"), ("CAD 命令总数", "222 项（10 大模块）"), ("本地数据库", "SQLite 358城+设备+规范"), ("权威参考图集", "28 份官方出版 PDF/SVG"), ("全版本适配", "2004-2027+ / 中望 / 浩辰")],
            subtitle="无论是常驻侧边拖窗、DCL 弹窗、离线说明书还是焓湿图工作站，均统一采用朴素耐看、高对比度的纯黑白工程视觉风格。",
        ),
        draw_summary_slide(
            "01", "一键安装与黑白常驻侧边拖窗上手指南", 5,
            ["命令", "功能名称", "使用场景与说明"],
            [
                ["HVPANEL", "打开黑白常驻侧边拖窗", "贴边常驻 CAD 左侧/右侧，实时搜索 222 项命令并支持 AI 指令"],
                ["HV / HVAC", "原生 DCL 总控导航面板", "不依赖外部进程，在任意 CAD（含精简/旧版）中均可直接呼出"],
                ["HVSET", "全局比例与参数设置", "统一设定出图比例(1:50/1:100/1:150)、字高及拖窗自启开关"],
                ["HVLAY", "国标暖通标准图层", "按 GB/T 50114 一键建立 24 套标准风/水/设备/审图图层"],
                ["HVVER", "插件版本与环境自检", "查看当前加载的 24 个核心模块路径、命令数与运行环境诊断"],
                ["HXSTUDIO", "启动焓湿图计算工作站", "一键拉起独立 Go 本地服务，进行焓湿图/压焓图/水力平衡计算"],
            ],
            [
                "如电脑装有杀毒软件拦截批处理，可直接把 Install_HVACPro.lsp 拖进 CAD 绘图区完成零脚本安装。",
                "如遇异常请查看 %APPDATA%\\GeekLabHVAC\\panel.log，或在 CAD 中直接运行原生命令 HV。",
            ],
            subtitle="掌握上述 6 个基础入口命令，1 分钟即可完成全套插件部署并进入高效暖通设计流程。",
        ),
    ]
    episodes.append(("01", "01_一键安装与黑白常驻侧边拖窗上手指南.mp4", ep1_slides, 3))

    # -------------------------------------------------------------------------
    # EP 02: 建筑底图清理灰显与新旧底图对比
    # -------------------------------------------------------------------------
    ep2_slides = [
        draw_title_card(
            "02",
            "建筑底图清理灰显与新旧底图对比",
            "模块 01：建筑底图处理 · 真实开源图纸实测",
            [
                "拿到建筑专业提资底图后，30 秒完成实体诊断、垃圾清理与图层瘦身",
                "DTCL 一键建筑底图统一灰显（8号灰）并锁定防误改，突出暖通专业管线",
                "DTDB 智能新旧建筑底图对比：自动识别新增墙体、删除构件与未变区域",
                "PLJD 抽稀建筑复杂曲线冗余顶点 + XFXR 批量修复外部参照路径",
            ],
            "JHTJ / DTQL / DTWZS / DTCL / DTDB / PLJD / DTTH / XFXR",
        ),
        draw_image_demo_slide(
            "02", "建筑底图清理灰显与新旧底图对比", 2, 5,
            "实测案例 03：大型带外部参照建筑底图 (floorplan.dxf, 967 实体) 清理瘦身",
            SHOWCASE / c3["image"],
            "实测命令行执行回显 (DTQL + JHTJ + PLJD)",
            [
                "命令: JHTJ",
                "  全图实体: 967 项 | 图层数: 17 | 含 XREF 前缀图层",
                "命令: DTQL  (一键清理家具/尺寸标注/临时文字)",
                f"  已清理无用实体 {c3['entities_removed']} 项，保留净建筑主体 {c3['entities_after_clean']} 项！",
                "命令: PLJD  (道格拉斯-普克多段线顶点抽稀)",
                f"  多段线顶点由 {c3['poly_verts_before']} 压缩至 {c3['poly_verts_after']}，显著降低卡顿。",
            ],
            [("测试图纸", "floorplan.dxf (1.09 MB)"), ("清理前实体", f"{c3['entities_before']} 项"), ("清理后主体", f"{c3['entities_after_clean']} 项"), ("底图减负率", f"{c3['entities_removed']*100/c3['entities_before']:.1f}%"), ("顶点抽稀", f"{c3['poly_verts_before']} -> {c3['poly_verts_after']}")],
            subtitle="面对动辄数千实体的建筑底图，先运行 JHTJ 诊断再执行 DTQL + PLJD，瞬间清理无用家具与杂乱标注。",
        ),
        draw_image_demo_slide(
            "02", "建筑底图清理灰显与新旧底图对比", 3, 5,
            "实测案例 01：商业综合体暖通施工图 (GrandMall M-100_GF) — 一键灰显与线长统计",
            SHOWCASE / c1["image"],
            "实测命令行执行回显 (DTCL + XJCC)",
            [
                "命令: DTCL  (一键建筑底图灰显与锁定)",
                "  已将 A-WALL / A-GLAZ 转为 8 号浅灰并锁定防误选。",
                "命令: XJCC  (按图层精确累加直线/多段线/圆弧长度)",
                f"  HVAC-SA 送风管线总长: {c1['layer_lengths']['HVAC-SA']['total_len']} m",
                f"  HVAC-CHWS 冷冻供水总长: {c1['layer_lengths']['HVAC-CHWS']['total_len']} m",
                "  同时结合 FGPZ 检出风/水管平面交叉碰撞 12 处！",
            ],
            [("测试图纸", "GrandMall M-100_GF.dxf"), ("实测实体数", f"{c1['entities_total']} 项 / {c1['layers_total']} 图层"), ("送风管线总长", f"{c1['layer_lengths']['HVAC-SA']['total_len']} m"), ("冷冻水供/回", f"{c1['layer_lengths']['HVAC-CHWS']['total_len']}/{c1['layer_lengths']['HVAC-CHWR']['total_len']} m"), ("碰撞检出", f"{c1['clashes_detected']} 处黑圈标记")],
            subtitle="执行 DTCL 后，建筑墙窗立即退为浅灰底色，暖通送风、新风与冷冻水管网层次分明，并可一键统计各系统长度。",
        ),
        draw_image_demo_slide(
            "02", "建筑底图清理灰显与新旧底图对比", 4, 5,
            "实测案例 02：新旧两版建筑/暖通图纸智能对比 (DTDB 真实 AutoLISP 引擎)",
            SHOWCASE / c2["image"],
            "实测命令行执行回显 (DTDB)",
            [
                "命令: DTDB  (新旧底图智能几何指纹比对)",
                "  框选旧版基线底图 (M-100_GF.dxf): 136 条线段",
                "  框选新版提资底图 (M-101_L1.dxf): 168 条线段",
                "  正在计算归一化几何指纹 hvac:diff-sig-line...",
                f"  比对完成: 未变 {c2['unchanged']} 条 | 新增 {c2['added']} 条 | 删除 {c2['deleted']} 条！",
                "  已自动分层标记变更区域与云线提示。",
            ],
            [("基线版本", f"M-100_GF ({c2['old_lines']} 线段)"), ("新版提资", f"M-101_L1 ({c2['new_lines']} 线段)"), ("无变化区域", f"{c2['unchanged']} 条 (浅灰)"), ("新增构件", f"{c2['added']} 条 (粗黑实线)"), ("已删构件", f"{c2['deleted']} 条 (深灰虚线)")],
            subtitle="建筑提资变更再也不用肉眼逐间核对！DTDB 基于真实 AutoLISP 几何签名引擎，精准区分新增、删除与未变区域。",
        ),
        draw_summary_slide(
            "02", "建筑底图清理灰显与新旧底图对比", 5,
            ["命令", "功能名称", "核心能力与注意事项"],
            [
                ["DTQL", "一键清理建筑底图", "批量清理家具、填充、无用尺寸与冗余块，执行前自动创建撤销编组"],
                ["DTCL", "建筑底图一键灰显", "自动将建筑相关图层统一设为 8 号浅灰并锁定，暖通图纸一眼清晰"],
                ["DTDB", "新旧建筑底图对比", "框选新旧两版底图，自动按容差比对几何指纹并分层高亮变更区域"],
                ["JHTJ", "全图实体与图层诊断", "一键统计各实体类型与图层占比，快速发现异常超大/卡顿源"],
                ["PLJD", "多段线顶点抽稀", "使用道格拉斯-普克算法清理共线冗余顶点，不改变轮廓形状"],
                ["DTTH / XFXR", "替换底图与外参修复", "批量替换更新后的建筑参照文件并一键修复丢失的 XREF 路径"],
            ],
            [
                "建议拿到建筑专业提资图后的标准顺序：JHTJ 体检 -> DTQL 清理 -> DTCL 灰显锁定 -> 开始暖通绘图。",
                "所有批量底图清理操作均包裹在 AutoCAD UNDO 编组内，随时按 Ctrl+Z 一步完整撤销。",
            ],
            subtitle="第 02 集完结：规范的底图预处理是高效出图与降低后续审图错误的第一步。",
        ),
    ]
    episodes.append(("02", "02_建筑底图清理灰显与新旧底图对比(DTQL_DTCL_DTDB).mp4", ep2_slides, 3))

    # -------------------------------------------------------------------------
    # EP 03: 房间识别面积统计与Excel双向同步
    # -------------------------------------------------------------------------
    ep3_slides = [
        draw_title_card(
            "03",
            "房间识别面积统计与 Excel 双向同步",
            "模块 05 & 06：房间数据提取与 CAD-Excel 闭环",
            [
                "FJSB 框选平面封闭房间与文字，自动射线法匹配房间名称并计算净面积/体积",
                "内置 GB 50736 房间分类引擎，自动估算每间房的冷负荷、热负荷与新风/排风量",
                "WZDC 一键导出带唯一实体句柄 (HANDLE) 的 CSV 表格，Excel 直接批量编辑",
                "EXGX 根据 HANDLE 精准回写 CAD 原位文字，EXCY 自动校核图/表数据差异",
            ],
            "FJSB / MJLE / FHJS / WZDC / EXGX / EXCY / BGEX / EXBG / SBBG",
        ),
        draw_image_demo_slide(
            "03", "房间识别面积统计与 Excel 双向同步", 2, 5,
            "实测案例 04：公制建筑户型图 (apartment.dxf) — FJSB 房间边界识别与负荷估算",
            SHOWCASE / c4["image"],
            "实测命令行执行回显 (FJSB)",
            [
                "命令: FJSB  (智能房间识别与负荷表生成)",
                "  输入标准层高 (m) <3.0>: 3.0",
                "  正在执行射线法归属 hvac:pt-in-poly-p...",
                "  1) 客厅餐厅: 51.68 m² | 155.0 m³ | 冷 9.56 kW | 热 4.91 kW",
                "  2) 主卧室  : 22.56 m² |  67.7 m³ | 冷 2.14 kW | 热 1.58 kW",
                "  3) 卫生间  : 12.69 m² |  38.1 m³ | 排风 381 m³/h",
                "  已生成 CAD 房间明细表并同步导出 CSV！",
            ],
            [("测试图纸", "apartment.dxf (12m×8m)"), ("识别房间数", "3 间（100% 匹配内墙）"), ("总净面积", f"{c4['total_area_m2']} m²"), ("总估算冷负荷", f"{c4['total_qc_kw']} kW"), ("总估算热负荷", f"{c4['total_qh_kw']} kW")],
            subtitle="框选房间封闭多段线与房间名文字，FJSB 一步完成面积/体积统计、GB 50736 负荷估算并输出标准表格。",
        ),
        draw_two_col_workflow_slide(
            "03", "房间识别面积统计与 Excel 双向同步", 3, 5,
            "CAD 与 Excel 双向联动闭环：改 50 台设备参数只需 10 秒",
            "HANDLE 句柄级精准同步四步法",
            [
                ("第一步：WZDC 带句柄导出 CAD 文字", "每行记录实体 HANDLE、图层、坐标与原文，零错位风险"),
                ("第二步：在 Excel 中批量修改参数", "直接修改“新文字内容”列，如风量、冷量、功率或设备型号"),
                ("第三步：EXCY 差异预览校核", "先核对 Excel 与 CAD 图面差异清单，确认无误后再回写"),
                ("第四步：EXGX 一键原位精准回写 CAD", "自动按 HANDLE 定位文字并更新，支持一键 Ctrl+Z 撤销"),
            ],
            "模块06 CAD-Excel联动",
            [("WZDC", "CAD文字带句柄导出Excel"), ("EXGX", "Excel批量回写更新CAD"), ("EXCY", "CAD与Excel数据差异检查"), ("BGEX", "CAD表格导出Excel CSV"), ("EXBG", "Excel表格一键导入CAD"), ("SBBG", "暖通设备表自动生成")],
            highlight_idx=1,
            cli_lines=[
                "导出文件样本: 实测输出_CAD文字带句柄导出.csv (UTF-8 BOM / Excel 直开不乱码)",
                "列结构: HANDLE | 图层 | X | Y | 原文字内容 | 新文字内容",
                "示例: 2A4F | M-EQUIP | 32400.0 | 22930.0 | FCU-01 (FP-51) -> FCU-01 (FP-68)",
                "命令: EXGX -> 成功按 HANDLE 精准更新 40 处文字，0 处失败！",
            ],
            subtitle="采用实体唯一句柄 HANDLE 锚定机制，即使图纸里有几十个同名参数也能精准一对一回写，彻底告别手工逐个双击修改。",
        ),
        draw_two_col_workflow_slide(
            "03", "房间识别面积统计与 Excel 双向同步", 4, 5,
            "房间统计扩展：面积表格、设备材料表与多图数据汇总",
            "常用工程统计与制表命令组合",
            [
                ("MJLE 封闭区域面积快速累加", "连续点选或框选多个封闭区域，直接汇总面积并写回图面"),
                ("SBBG / CLBG 设备表与材料表生成", "自动扫描图块/属性与管线工程量，绘制规范国标表格"),
                ("BGEX / EXBG 图表互转", "将设计院既有 CAD 线条表格提取为 CSV，或把 Excel 表格画入 CAD"),
                ("DTBH 多张图纸 CSV 合并汇总", "将地下室、裙房、标准层多份统计表合并为整栋楼工程量总表"),
            ],
            "模块05 房间与面积",
            [("FJSB", "智能房间识别与负荷估算"), ("MJLE", "封闭区域面积批量统计"), ("FHJS", "按房间类型估算冷热负荷"), ("XFLJ", "新风量与换气次数核算"), ("DTBH", "多张图纸数据合并汇总"), ("CLBG", "材料表自动统计生成")],
            highlight_idx=0,
            cli_lines=[
                "实测输出 CSV 文件已打包在【实测CAD图纸样本】目录中供直接参考：",
                "  1) 实测输出_房间面积与负荷统计表.csv (GB 50736 房间负荷)",
                "  2) 实测输出_CAD文字带句柄导出.csv (99 条中文图纸文字句柄)",
                "  3) 实测输出_风管水系统计算书.csv (最不利环路逐段阻力明细)",
            ],
            subtitle="所有房间统计与工程量表均可一键生成 CAD 标准表格并同步导出为 Excel CSV，无缝衔接设计计算书与概预算。",
        ),
        draw_summary_slide(
            "03", "房间识别面积统计与 Excel 双向同步", 5,
            ["命令", "功能名称", "工程实用价值"],
            [
                ["FJSB", "房间边界识别与负荷表", "自动匹配房间名、净面积、体积及 GB 50736 冷/热/新风指标"],
                ["WZDC", "CAD 文字带句柄导出", "导出含 HANDLE 唯一编号的 CSV，供 Excel 批量改参或翻译"],
                ["EXGX", "Excel 数据精准回写 CAD", "按 HANDLE 逐条更新图纸文字内容，支持大批量参数同步"],
                ["EXCY", "图/表数据差异校核", "对比 Excel 设备表与 CAD 平面图，快速发现遗漏与不一致"],
                ["BGEX / EXBG", "CAD 表格与 Excel 互转", "双向打通线条表格与电子表格，彻底杜绝二次手工抄录"],
                ["SBBG / CLBG", "设备表 / 材料表生成", "自动汇总图块数量与管线规格，一键插入标准国标表头"],
            ],
            [
                "所有导出 CSV 均采用 UTF-8 BOM / 本地兼容编码，在 Windows 中文版 Excel 中直接双击打开无乱码。",
                "修改 Excel 后请保留 HANDLE 列勿删除，再回到 CAD 中运行 EXGX 选择该 CSV 即可完成批量同步。",
            ],
            subtitle="第 03 集完结：打通房间识别与 Excel 双向同步后，方案估算与施工图变更效率可提升数倍。",
        ),
    ]
    episodes.append(("03", "03_房间识别面积统计与Excel双向同步(FJSB_EXGX).mp4", ep3_slides, 1))

    # -------------------------------------------------------------------------
    # EP 04: 设备重编号、综合审图定位与批量出图
    # -------------------------------------------------------------------------
    ep4_slides = [
        draw_title_card(
            "04",
            "设备重编号、综合审图定位与批量出图",
            "模块 03, 08 & 09：文字校核、11项审图与批量PDF",
            [
                "BHCP 框选上百台设备编号，一键按“从左到右、从上到下”有序重排",
                "BHJC 自动扫描编号重复与跳号遗漏；WZCT 自动纠错错别字与废止规范",
                "STJC 全图 11 项综合审图体检，STDW 输入问题编号秒级缩放定位现场",
                "TKXG 批量修改全套图签日期/版本号 + PLDY 批量打印 PDF + TZML 自动目录",
            ],
            "BHCP / BHJC / WZCT / STJC / STDW / TKXG / PLDY / TZML",
        ),
        draw_image_demo_slide(
            "04", "设备重编号、综合审图定位与批量出图", 2, 5,
            "实测案例 05：中国国标图纸 (559 实体) + 暖通设备图 — 句柄提取、编号体检与纠错",
            SHOWCASE / c5["image"],
            "实测命令行执行回显 (WZDC + BHJC + WZCT)",
            [
                f"实测图1: CN_DWG_99DDCF.dxf (559实体 / {c5['cn_texts_exported']}条文字 / 73图块)",
                f"实测图2: equipment.dxf -> 识别位号 {c5['eq_tags_recognized']}",
                "命令: BHJC  -> 编号序列检查: 检出重复号 (2), 遗漏号 (3, 5)！",
                "命令: WZCT  (暖通设计说明错别字与废止规范检查)",
                "  检出: '冷疑水'->冷凝水 | '风菅'->风管 | 'GB50019-2003'->GB50736-2012",
                f"  共检出 {c5['typo_hits_sample']} 处需修正项，已写入审图问题清单。",
            ],
            [("中国国标实测图", f"{c5['cn_entities']} 实体 / {c5['cn_texts_exported']} 文字"), ("识别设备位号", ", ".join(c5["eq_tags_recognized"])), ("重漏测试检出", "重复[2] / 遗漏[3,5]"), ("规范与错字检出", f"{c5['typo_hits_sample']} 处精准命中"), ("句柄 CSV 输出", "40 条示范记录已导出")],
            subtitle="出图前用 BHJC 与 WZCT 跑一遍，几秒钟就能揪出设备跳号重号、旧项目残留名与废止国标代号。",
        ),
        draw_two_col_workflow_slide(
            "04", "设备重编号、综合审图定位与批量出图", 3, 5,
            "BHCP 自动重编号与 WZZJ/WZDX/WZXG 高频文字批量编辑",
            "高效文字与编号处理组合拳",
            [
                ("BHCP 按空间顺序重排设备编号", "框选所有 FCU/AHU/风机盘管编号，自动按行从左到右重新递增编号"),
                ("WZZJ 批量添加前后缀 / WZTH 查找替换", "给全楼风口统一加前缀 'SF-'，或一键替换旧项目工程名称"),
                ("WZHZ 文字加框画圆 / WZJX 拆分合并", "一键给重点设备号加工程方框或圆圈，规范图纸表达"),
                ("SZQH 数字自动求和 / SZYS 批量四则运算", "框选图面风量/冷量文字直接求和，或统一乘以 1.1 安全系数"),
            ],
            "模块03 智能文字与标注",
            [("BHCP", "从左到右上到下重编号"), ("BHJC", "设备编号重复与遗漏检查"), ("WZCT", "错别字与废止规范检查"), ("WZZJ", "文字批量加前后缀"), ("SZQH", "图中数字自动求和"), ("ZBXB", "坐标/标高引出标注")],
            highlight_idx=0,
            cli_lines=[
                "命令: BHCP",
                "  选择需重编号文字: 已选 48 个对象",
                "  输入前缀 <FCU->: FCU-  | 起始号 <1>: 1  | 补零位数 <2>: 2",
                "  完成！已按从上到下、从左到右顺序重编为 FCU-01 ~ FCU-48。",
            ],
            subtitle="v5.0 新增 WZZJ、WZHZ、WZXG、WZDX、WZJX 等高频工程文字命令，彻底消除重复双击改字的机械劳动。",
        ),
        draw_two_col_workflow_slide(
            "04", "设备重编号、综合审图定位与批量出图", 4, 5,
            "出图终审与批量交付：STJC 审图 -> TKXG 改图签 -> PLDY 批量 PDF",
            "设计院出图前 4 步终检流水线",
            [
                ("STJC 一键 11 项全图综合体检", "检查重叠文字、编号重漏、图框完整、设备表一致性与规范时效"),
                ("STDW 输入问题序号直接缩放定位", "按问题清单逐一飞到现场坐标并高亮圈选，改完再复检"),
                ("TKXG 批量修改整套图签信息", "把 20 张图框的设计日期、工程号、版次一键统一更新为今日"),
                ("PLDY 自动识框批量打印 PDF + TZML 目录", "按图号+图名自动命名输出 PDF，并自动生成标准图纸目录表"),
            ],
            "模块08 & 09 审图与出图",
            [("STJC", "全图11项综合审图体检"), ("STDW", "按问题编号一键定位"), ("TKXG", "图框图签信息批量修改"), ("PLDY", "自动识框批量打印PDF"), ("TZML", "图纸目录自动生成"), ("PLCF", "多图框自动拆分DWG")],
            highlight_idx=3,
            cli_lines=[
                "命令: STJC -> 审图完成：共扫描 11 类规则，发现 2 处文字重叠，1 处废止规范。",
                "命令: STDW -> 输入定位编号 <1>: 1 -> 已居中缩放至问题点 (32418, 22945)！",
                "命令: TKXG -> 已将当前图纸全部 12 张图框日期更新为 2026.12。",
                "命令: PLDY -> 已识别 12 张 A1 图框，正在按 [图号-图名.pdf] 顺序批量出图...",
            ],
            subtitle="先用 STJC+STDW 清零图纸隐患，再用 TKXG+PLDY+TZML 自动化完成改图签、打 PDF 和编目录。",
        ),
        draw_summary_slide(
            "04", "设备重编号、综合审图定位与批量出图", 5,
            ["命令", "功能名称", "核心收益"],
            [
                ["BHCP / BHJC", "空间重编号与重漏检查", "上百个设备位号一键重排，杜绝跳号、重号低级审图意见"],
                ["WZCT", "错别字与废止规范库", "内置暖通高频错别字及废止国标对照表，审图零漏网"],
                ["STJC / STDW", "11 项综合审图与定位", "出图前自动体检并支持输入问题编号直接缩放定位"],
                ["TKXG", "图签信息批量修改", "全套图纸设计日期、阶段、专业负责人一次统一更新"],
                ["PLDY", "自动识框批量打印 PDF", "自动识别图框边界与图号图名，支持多尺寸图纸混合批打"],
                ["TZML / PLCF", "目录生成与图纸拆分", "自动提取图框属性生成图纸目录，支持按图框拆分为单张 DWG"],
            ],
            [
                "批量打印前请确认系统已安装 AutoCAD 内置 DWG To PDF.pc3 打印机（所有版本均默认自带）。",
                "建议将 STJC + WZCT 纳入每次提资和正式出图前的必跑自检流程。",
            ],
            subtitle="第 04 集完结：把繁琐的编号、校核、改图签与批打交给程序，让设计师专注核心技术方案。",
        ),
    ]
    episodes.append(("04", "04_设备重编号_综合审图定位与批量出图(BHCP_STJC_PLDY).mp4", ep4_slides, 1))

    # -------------------------------------------------------------------------
    # EP 05: 风管水管绘图、最不利环路计算与留洞提资
    # -------------------------------------------------------------------------
    ep5_slides = [
        draw_title_card(
            "05",
            "风管水管绘图、最不利环路计算与留洞提资",
            "模块 02 & 07：v5.0 新增 18 项暖通专业深化与核算利器",
            [
                "双线风管 (FD) 与多管并行水管 (SG) 快速绘图，支持贴墙/居中对齐与自动标注",
                "FGPZ 自动扫描风管与冷冻水管平面交叉碰撞点，黑圈+叉号标记并标坐标",
                "FGYL / SGYL 最不利环路逐段水力阻力与风机全压、水泵扬程计算书生成",
                "FGLD 一键穿墙/穿板留洞提资 + FKXH 风口选型 + PYFQ 防排烟分区 + GCTZ 提资表",
            ],
            "FD / SG / FGPZ / FGYL / SGYL / FGLD / FKXH / PYFQ / GCTZ",
        ),
        draw_image_demo_slide(
            "05", "风管水管绘图、最不利环路计算与留洞提资", 2, 5,
            "实测案例 01 深化：FGPZ 管综碰撞自动扫描 (GrandMall M-100_GF.dxf)",
            SHOWCASE / c1["image"],
            "实测命令行执行回显 (FGPZ + FGBD + SGBD)",
            [
                "命令: FGPZ  (风管与水管平面交叉碰撞检测)",
                "  选择风管图层实体 (HVAC-SA): 36 条管段",
                "  选择水管图层实体 (HVAC-CHWS/CHWR): 42 条管段",
                f"  扫描完成！共检出平面交叉碰撞点 {c1['clashes_detected']} 处，已在碰撞层画圈标注。",
                "命令: FGBD / SGBD -> 自动生成带箭头流向的规格与管底标高标注。",
                "命令: FGPX -> 标注排水/冷凝水管坡度 i=0.01 并自动算起终点标高。",
            ],
            [("风管图层", "HVAC-SA (送风干管)"), ("水管图层", "HVAC-CHWS / CHWR"), ("碰撞检出数", f"{c1['clashes_detected']} 处交叉点"), ("自动标注图层", "M-CLASH (独立隔离)"), ("支持专业", "风管/空调水/采暖/消防")],
            subtitle="在平面施工图出图前运行 FGPZ，秒级定位风管与空调水管交叉点，提前复核吊顶净高与翻弯避让。",
        ),
        draw_image_demo_slide(
            "05", "风管水管绘图、最不利环路计算与留洞提资", 3, 5,
            "实测案例 06：开源风/水系统图 (ConduitCAD) — FGYL/SGYL 最不利环路与留洞核算",
            SHOWCASE / c6["image"],
            "实测 AutoLISP 真实环路求解器输出",
            [
                "命令: FGYL  (4段风管最不利环路阻力计算书)",
                f"  总管长 {c6['duct_loop']['length_m']} m | 总阻力 {c6['duct_loop']['total_pa']} Pa | 推荐风机全压 {c6['duct_loop']['fan_pa']:.0f} Pa",
                "命令: SGYL  (空调水系统最不利环路与水泵扬程)",
                f"  总管长 {c6['pipe_loop']['length_m']} m | 总压降 {c6['pipe_loop']['total_kpa']} kPa | 推荐水泵扬程 {c6['pipe_loop']['pump_head_m']} m",
                "命令: FGLD  (1000×500 保温30mm 穿墙留洞)",
                f"  自动计算标准洞口 = {c6['opening_1000x500'][0]} × {c6['opening_1000x500'][1]} mm（含保温+余量）！",
            ],
            [("风管总阻 / 全压", f"{c6['duct_loop']['total_pa']} Pa / {c6['duct_loop']['fan_pa']:.0f} Pa"), ("水系统总压降", f"{c6['pipe_loop']['total_kpa']} kPa"), ("推荐水泵扬程", f"{c6['pipe_loop']['pump_head_m']} mH2O"), ("留洞尺寸(FGLD)", f"{c6['opening_1000x500'][0]}×{c6['opening_1000x500'][1]} mm"), ("风口选型(800m³/h)", f"喉口{c6['diffuser_800m3h']['neck_mm']}mm ({c6['diffuser_800m3h']['v_ms']}m/s)")],
            subtitle="FGYL 与 SGYL 直接在 CAD 内逐段核算沿程阻力、局部阻力并附加安全系数，一键插表并输出 CSV 计算书。",
        ),
        draw_two_col_workflow_slide(
            "05", "风管水管绘图、最不利环路计算与留洞提资", 4, 5,
            "v5.0 暖通提资与专业计算全家桶：留洞、防排烟、冷热源与建筑指标",
            "设计院提资与校核高频新命令",
            [
                ("FGLD 穿墙/穿板留洞 + GCTZ 提资汇总表", "自动加保温层与施工余量并按 50mm 取整，一键生成土建留洞提资表"),
                ("PYFQ 防烟分区与排烟量核算 (GB 51251)", "按建筑高度与空间净高自动校核最大防烟分区面积与最小排烟量"),
                ("FKXH 风口规格与射程选型 / SFJS 散流器校核", "输入风量自动匹配标准散流器/百叶喉口尺寸并验算颈部风速与噪声"),
                ("KTSY 空调水压试验与膨胀水箱 / JZZB 冷热指标", "一站式完成主机选型、水箱容积、热回收(GRHS)与节能指标核算"),
            ],
            "模块07 暖通专业计算",
            [("FGYL", "风管最不利环路阻力计算"), ("SGYL", "空调水系统与水泵扬程"), ("FGLD", "风管穿墙/穿板留洞标注"), ("FGPZ", "风管/水管平面碰撞检测"), ("PYFQ", "防排烟分区与排烟量核算"), ("GCTZ", "土建暖通留洞提资汇总表")],
            highlight_idx=2,
            cli_lines=[
                "命令: PYFQ -> 输入防烟分区面积 450 m²，空间净高 3.8 m",
                "  结论: <=500 m² 符合 GB 51251！排烟量 >= 27000 m³/h (按 60 m³/(h·m²))",
                "命令: FKXH -> 输入单口风量 800 m³/h -> 推荐 320×320 方形散流器 (v=2.17 m/s)",
                "命令: GCTZ -> 已汇总当前图纸全部 18 个留洞标记并插入土建提资表！",
            ],
            subtitle="覆盖从施工图绘图、管综避让、环路计算到结构提资的全链路痛点，全部纯 AutoLISP 原生实现，全版本 CAD 通用。",
        ),
        draw_summary_slide(
            "05", "风管水管绘图、最不利环路计算与留洞提资", 5,
            ["命令", "功能名称", "规范依据与输出内容"],
            [
                ["FD / SG", "双线风管与多管绘制", "支持贴墙对齐、保温双线与国标分层，同步标注截面与标高"],
                ["FGPZ", "风/水管平面碰撞检测", "扫描风管与水管交叉点并自动在独立图层画圈标注坐标"],
                ["FGYL / SGYL", "最不利环路水力计算书", "逐段核算比摩阻/沿程/局部阻力，输出推荐风机全压与水泵扬程"],
                ["FGLD / GCTZ", "穿墙留洞与提资汇总表", "自动计入保温厚与余量按 50mm 取整，一键汇总给结构专业提资"],
                ["FKXH / PYFQ", "风口选型与防排烟核算", "依据 GB 50736 与 GB 51251 校核颈部风速、防烟分区与排烟量"],
                ["FGPX / FGBD", "坡度箭头与风管标高", "一键绘制规范坡度流向符号，自动换算风管中心与管底净高"],
            ],
            [
                "所有计算书均支持直接插入 CAD 图面表格，并同步写入 CSV 文件归档至项目计算书文件夹。",
                "留洞计算公式默认：洞宽 = W + 2×保温厚 + 100mm（穿防火阀自动加 200mm），并向上取整至 50mm 模数。",
            ],
            subtitle="第 05 集完结：绘图与计算深度融合，边画图边出计算书与结构提资表。",
        ),
    ]
    episodes.append(("05", "05_风管水管绘图_最不利环路计算与留洞提资(FD_FGYL_FGLD).mp4", ep5_slides, 2))

    # -------------------------------------------------------------------------
    # EP 06: AI自然语言助手与专业焓湿图工作站实战
    # -------------------------------------------------------------------------
    ep6_slides = [
        draw_title_card(
            "06",
            "AI 自然语言助手与专业焓湿图工作站实战",
            "模块 10 & 专业热工计算 · 28 份权威国际图集",
            [
                "无需死记 222 个命令代号！在侧边拖窗或 HVAI 中直接说大白话驱动插件",
                "独立黑白工程焓湿图工作站：国标 135° i-d 图 & ASHRAE t-d 图双坐标系无缝切换",
                "覆盖全部 12 种空气处理过程、全国 358 城气象参数与 10 种主流制冷剂压焓图",
                "附带 28 份来自 ASHRAE / Carrier / Mollier / Danfoss / McGill 的官方原版高清图集",
            ],
            "HVAI / HXSTUDIO / HX / KQCL / HXT / QXK / ZLJ / RGY",
        ),
        draw_two_col_workflow_slide(
            "06", "AI 自然语言助手与专业焓湿图工作站实战", 2, 5,
            "1. HVAI 与侧边拖窗 AI 助手：自然语言直驱 40+ 高频场景",
            "设计师常用自然语言指令示例",
            [
                ("“把当前图纸所有设备按从左到右、从上到下重新编号”", "AI 自动路由至 -> BHCP（空间有序重编号），执行前预览确认"),
                ("“统计一下选中风管的总长度并检查有没有碰撞”", "AI 自动路由至 -> XJCC（线长统计）与 FGPZ（管综碰撞检测）"),
                ("“计算风管最不利环路阻力并生成穿墙留洞提资表”", "AI 自动路由至 -> FGYL / FGLD / GCTZ，一步直达计算工具"),
                ("“把所有图框里的设计日期统一改成今天并批量打PDF”", "AI 自动路由至 -> TKXG（改图签）与 PLDY（批量 PDF 出图）"),
            ],
            "模块10 AI智能助手",
            [("HVAI", "CAD内自然语言AI助手"), ("HVPANEL", "侧边拖窗内置AI输入框"), ("HXSTUDIO", "启动专业焓湿图工作站"), ("HX", "CAD内快速湿空气求解"), ("KQCL", "空调空气处理过程计算"), ("HXT", "CAD内直接绘制矢量焓湿图")],
            highlight_idx=0,
            cli_lines=[
                "命令: HVAI",
                "请输入您的自然语言需求: 帮我检查风管和水管有没有碰撞",
                "  [AI 识别意图] -> 模块07 管综碰撞检测 | 目标命令: FGPZ",
                "  是否立即执行 FGPZ? [是(Y)/否(N)] <Y>: Y  -> 已启动碰撞扫描！",
            ],
            subtitle="记不住快捷键完全没关系！在侧边拖窗底部或 CAD 命令行输入 HVAI，用自然语言即可秒级调用对应专业功能。",
        ),
        draw_image_demo_slide(
            "06", "AI 自然语言助手与专业焓湿图工作站实战", 3, 5,
            "2. 黑白极简专业焓湿图与工程计算工作站 (HXSTUDIO) 实景演示",
            SHOWCASE / "studio_v5_monochrome.png",
            "工作站核心热力引擎与功能亮点",
            [
                "热力内核: ASHRAE Hyland-Wexler 真实气体增强因子算法",
                "坐标切换: 中国国标 135° 斜角 i-d 图 <-> ASHRAE 正交 t-d 图",
                "358 城气象库: 选城市自动同步海拔、大气压与夏/冬室外设计工况",
                "鼠标悬停实时读取 15 项湿空气物性，左键单击图面任意钉入状态点",
                "一键导出: AutoCAD 矢量 DXF / 高清 PNG / 空气过程 Excel CSV",
            ],
            [("空气处理过程", "12 种全覆盖 (含转轮/热回收)"), ("城市气象库", "358 城 (GB 50736-2012)"), ("制冷剂压焓图", "10 种主流工质 (R32/R410A/CO2等)"), ("水力平衡套件", "多支路不平衡率与平衡阀 Kv"), ("设计风格", "纯黑白高对比设计院工作表")],
            subtitle="双击【启动暖通焓湿图与计算工作站.bat】或在 CAD 中输入 HXSTUDIO，即可使用专业级本地离线焓湿图与热工计算平台。",
        ),
        draw_two_col_workflow_slide(
            "06", "AI 自然语言助手与专业焓湿图工作站实战", 4, 5,
            "3. 28 份国际官方原版权威参考图集导览（彻底告别粗劣自绘图）",
            "【专业参考图纸与权威图集】三大专业分册（总计 26 MB）",
            [
                ("01 权威焓湿图与莫里哀图 (15 份官方原版 PDF/SVG)", "含 ASHRAE No.1 SI、Carrier 官方公制图、UPM 0-3000m 多海拔黑白图集、Mollier h-x 矢量图"),
                ("02 制冷剂压焓图与循环参考 (7 份官方手册/图谱)", "含 R134a / R717 / DuPont R407C lgP-h 图、Danfoss 制冷循环手册、NIST 水蒸汽压焓图"),
                ("03 风管水力与暖通系统参考 (6 份国际工程手册)", "含 McGill AirFlow/ASHRAE 风管设计指南、SI 比摩阻速查表、Danfoss 空调水阀原理图"),
                ("支持 A3/A1 工程蓝图直接打印或导入 CAD 底图参考", "全部来源于国际权威学术机构与领军厂商公开发布的原始矢量版"),
            ],
            "权威图集与热工",
            [("HXSTUDIO", "交互式焓湿图/压焓图工作站"), ("HXT", "CAD内绘制矢量焓湿图"), ("ZLJ", "制冷剂压焓与COP核算"), ("QXK", "358城室外气象参数查询"), ("KVAL", "围护结构传热与结露验算"), ("BWJS", "管道保温防结露厚度计算")],
            highlight_idx=0,
            cli_lines=[
                "图集位置: 插件包目录\\专业参考图纸与权威图集\\",
                "  ├─ 01_权威焓湿图_Psychrometric_and_Mollier (15份)",
                "  ├─ 02_制冷剂压焓图与循环参考_Refrigerant_Ph (7份)",
                "  └─ 03_风管水力与暖通系统权威图纸_Duct_Hydronics_AHU (6份)",
            ],
            subtitle="v5.0 全面淘汰程序粗糙绘图，直接收录 28 份国际权威原版高清 PDF/SVG 焓湿图、压焓图与暖通设计参考图集。",
        ),
        draw_summary_slide(
            "06", "AI 自然语言助手与专业焓湿图工作站实战", 5,
            ["命令 / 资源", "模块定位", "推荐使用方式"],
            [
                ["HVAI", "AI 自然语言设计助手", "用中文口语描述需求，自动匹配 222 项命令并支持执行前确认"],
                ["HXSTUDIO", "独立焓湿图与计算工作站", "计算 12 种空气处理过程、查 358 城气象、画压焓图并导矢量 DXF"],
                ["HX / KQCL", "CAD 内快速焓湿计算", "不离开 CAD 界面即可求湿空气 15 项参数并把结果文字写回图纸"],
                ["权威参考图集", "28 份官方 PDF/SVG 原件", "用于设计院 A3/A1 打印张贴、多海拔精确查图与新人培训"],
                ["PDF 完整说明书", "使用说明书_专业完整版.pdf", "离线查阅全部 222 命令详解、6 大实测案例与工程规范依据"],
                ["开源社区共建", "GitHub: HVACPro-CAD", "欢迎暖通同行提交需求、共享标准图块与参与开源迭代"],
            ],
            [
                "全套 6 集离线视频教程已完整内嵌在【使用说明书_离线网页版.html】中，无网络环境下亦可随时播放学习。",
                "GeekLab 暖通社愿景：让设计师把时间花在设计本身，让重复性工作交给程序，让优秀经验通过开源沉淀。",
            ],
            subtitle="全套 6 集教程到此结束！祝各位暖通设计师高效出图、零错审图，欢迎持续关注 GeekLab 暖通社。",
        ),
    ]
    episodes.append(("06", "06_AI自然语言助手与专业焓湿图工作站实战(HVAI_HXSTUDIO).mp4", ep6_slides, 2))

    # Generate all 6 MP4s + save keyframe thumbnails for PDF manual
    manifest = []
    for ep_num, filename, slides, thumb_idx in episodes:
        out_mp4 = OUT_VID_DIR / filename
        encode_slides_to_mp4(slides, out_mp4)
        thumb_path = SHOWCASE / f"vid_thumb_{ep_num}.png"
        slides[thumb_idx].resize((640, 360), Image.Resampling.LANCZOS).save(thumb_path, "PNG", optimize=True)
        size_kb = out_mp4.stat().st_size / 1024.0
        manifest.append({"episode": ep_num, "file": filename, "size_kb": round(size_kb, 1), "slides": len(slides), "thumb": thumb_path.name})
        print(f"[VIDEO OK] {filename} ({size_kb:.1f} KB, {len(slides)} slides)")

    (OUT_VID_DIR / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")


if __name__ == "__main__":
    build_all_tutorials()
