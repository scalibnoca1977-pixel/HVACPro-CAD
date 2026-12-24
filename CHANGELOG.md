# 更新日志 (CHANGELOG)

## [v5.0.0] - 2026-12-24 — 稳定性根治、纯黑白工程重构、+40专业命令、国际权威图集、真实图纸实测与视频/PDF交付

### 稳定性与防卡死核心修复
- **根治常驻侧边拖窗 `未响应` 卡死**：
  - `panel/main_windows.go`：主线程入口强制调用 `runtime.LockOSThread()` 绑定 Win32 消息循环 OS 线程，新增 panic 异常捕获与 `%APPDATA%\GeekLabHVAC\panel.log` 诊断日志。
  - `panel/cad_bridge_windows.go`：用包级单一静态回调 `enumWinCB` 替代每 250ms 重复分配的 `syscall.NewCallback`（彻底消除 Go 2000 槽位耗尽崩溃）；修复 `AcquireSingleInstanceMutex` 直接读取 `CreateMutexW` 第三返回值判定重复实例；降低 `SendMessageTimeout` 超时至 800ms 并附带 `SMTO_ABORTIFHUNG`。
  - `panel/ui_windows.go`：按钮点击命令派发全面异步化（独立 Goroutine + `atomic.Bool` 防重入 + `WM_APP+101` 状态回传），UI 界面 0ms 阻塞；新增 `WM_ENTERSIZEMOVE`/`WM_EXITSIZEMOVE` 守卫与状态变更节流 `SetWindowPos`（500ms 轮询）。
  - `src/HVACPro.lsp`：新增 `CMDACTIVE > 0` 守卫，防止 CAD 启动未就绪时执行 `MENULOAD` 阻塞命令行。

### 视觉设计体系全面升级（纯黑白极简设计院风格）
- 全面移除所有蓝色填充与科技风渐变，将 **Win32 常驻侧边拖窗**、**Go 本地焓湿图/压焓图工作站（`HXSTUDIO`）**、**离线 HTML 说明书**、**26 页 A4 出版级 PDF 说明书**、**真实 CAD 实测对比图**与 **6 集离线视频教程** 统一升级为朴素、耐看、高对比度的纯黑白国标工程视觉体系。

### 功能扩展（+40 项高频工程命令 → 总计 24 核心模块 / 222 项独立命令）
- 新增 `src/core/22_engineering_cad_pro.lsp`（22 项通用高效制图与编辑命令）：`XJCC`、`WZZJ`、`WZHZ`、`WZXG`、`WZDX`、`WZJX`、`BKCJ`、`BKGM`、`BKJD`、`BKTY`、`FKSX`、`XDDK`、`ZBXB`、`BZLJ`、`TCBF`、`TCYS`、`DXPX`、`PLJD`、`PLFX`、`JHTJ`、`WJJG`、`KJBL`。
- 新增 `src/core/23_hvac_design_pro.lsp`（18 项暖通专业深化绘图、碰撞扫描、最不利环路核算与提资命令）：`FGLD`、`FGPX`、`FGBD`、`SGBD`、`SGPJ`、`FGPZ`、`FGYL`、`SGYL`、`FKXH`、`SFJS`、`RSJS`、`JZZB`、`GRHS`、`XFLJ`、`PYFQ`、`FDBH`、`KTSY`、`GCTZ`。
- 同步更新 `02_settings.lsp`、`panel/catalog.go`、`panel/ai_agent.go`、`21_audit_plot_calc_ai.lsp`（+9 条 AI 路由）、`HVACPro.mnu`（`***POP12`）与 `HVACDesignInstitute.xtp`（71 工具）。

### 国际官方原版权威参考图集（替换粗劣程序自绘图）
- 收录 **28 份官方出版级 PDF / SVG 原件**（约 26 MB）于 `专业参考图纸与权威图集/`：
  - 01 权威焓湿图与莫里哀图（15 份：ASHRAE No.1 SI、Carrier 官方公制图、UPM 0–3000m 多海拔黑白图集、Mollier h-x 矢量图、HDPsyChart 等）
  - 02 制冷剂压焓图与循环参考（7 份：R134a / R717 / DuPont R407C lgP-h、Danfoss & GUNT 制冷手册、NIST 水蒸汽压焓图）
  - 03 风管水力与暖通系统参考（6 份：McGill AirFlow/ASHRAE 风管设计指南、SI 比摩阻速查表、Danfoss 水阀原理图等）

### 真实 CAD 图纸端到端实测、视频教程与专业 PDF 说明书
- 精选 **8 份 GitHub 真实开源建筑与暖通 `.dxf` 图纸**，运行本插件真实 AutoLISP 引擎完成 6 大端到端实测并附赠全部 `.dxf` 原件与 3 份实测 CSV 输出。
- 新增 **6 集 720P H.264 离线黑白工程风 MP4 视频教程**（完整内嵌至离线 HTML 说明书）。
- 新增 **26 页 A4 出版级 `使用说明书_专业完整版.pdf`** 与重构后的纯黑白 `使用说明书_离线网页版.html`。

---

## [v4.0.0] - 2026-12-24 — GeekLab 暖通社 十大核心模块产品化架构
- 确立 GeekLab 暖通社平台架构与十大核心模块，整合 22 个核心模块、182 项命令、常驻侧边拖窗、AI 自然语言助手、CAD-Excel 句柄双向同步、房间识别与新旧建筑底图对比。

## [v3.0.0] - 2026-12-23 — 常驻侧边拖窗与专业工作站
- 新增 Windows 原生 Go+Win32 侧边拖窗面板与 `CTRL+3` 工具选项板。

## [v2.0.0] - 2026-12-23 — 独立焓湿图工作站、358 城数据库与 463 份 DXF 图库
- 新增 Hyland-Wexler 独立计算工作站、SQLite 离线数据库与全套标准 DXF 图库。
