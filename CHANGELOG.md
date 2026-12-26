# 更新日志 (CHANGELOG)

## [v8.0.0] - 2026-12-26 — 重大底层架构升级：Claude Code 底层执行引擎（CLI + JSON-RPC 2.0 MCP + Messages API）× DeepSeek API 暖通专家知识库双脑协同（作者：彭工）

### 1. Claude Code 作为底层执行引擎操作 CAD（真实 CLI + MCP Stdio + Messages API）
- 新增 **`hub/mcp_server.go`**：将桌面中心二进制升级为标准 **JSON-RPC 2.0 MCP Stdio 服务器**（`GeekLab_HVAC_Hub_x64.exe --mcp-server`），完整实现 `initialize` / `ping` / `tools/list` / `tools/call` / `resources/list` / `resources/read`，暴露 **14 项标准 MCP 工具**（含 `ask_deepseek_expert`、`query_hvac_gb_codes`、`cad_list_installations`、`cad_scan_drawing`、`cad_draw_elements`、`cad_insert_manufacturer_block`、`cad_run_command`、`cad_create_lisp_plugin`、`hvac_engineering_calc`、`hvac_export_excel`、`hvac_generate_diagram`、`hvac_generate_proposal`、`memory_search`、`memory_save`）及 4 类工程资源。
- 新增 **`hub/claude_code_runtime.go`**：实现三级平滑接管的 Claude Code 底层运行时：
  1. **真实本机 Claude Code CLI**：支持 `claude -p --output-format stream-json --verbose --mcp-config mcp_geeklab_cad.json --strict-mcp-config --permission-mode <mode> [--resume <sid>]`，提供 Windows 一键安装命令（`irm https://claude.ai/install.ps1 | iex`）与 `claude mcp add` 一键全局注册；
  2. **原生 Anthropic Messages API (`/v1/messages`, `anthropic-version: 2023-06-01`)**：支持 `claude-sonnet-4-6` / `claude-opus-4-6` / `claude-opus-5-6` 及国内兼容中转 `ANTHROPIC_BASE_URL`，完整执行 `tool_use` / `tool_result` 循环与 `Plan`（只读规划）/ `Act`（自动落图）权限边界；
  3. **零配置内建 Claude Code 逻辑编排器**：按 `TodoWrite 规划 → 扫描当前 CAD → 咨询 DeepSeek 专家 → 落图/写插件/导 Excel` 完整逻辑离线可用。
- 新增项目级原生 Claude Code 工作区配置（仓库与发行包双同步）：`CLAUDE.md`、`.mcp.json`、`.claude/settings.json`、`.claude/skills/hvac-cad-engineer/SKILL.md` 及 `.claude/commands/{chiller-plant,duct-layout,gb-audit}.md`。

### 2. DeepSeek API 专注担任中国暖通专家知识库（供 Claude Code 随时提问）
- 新增 **`hub/deepseek_expert.go`（`DeepSeekExpertKB`）**：将 DeepSeek API 明确为「国家注册暖通工程师专家知识库」角色，默认选用 **`deepseek-reasoner`（DeepSeek-R1）** 或 `deepseek-chat`（V3），完整捕获并展示 R1 深度推理链（`reasoning_content`）与专家结论。
- 内置 **8 大中国暖通国家标准速查与自动 RAG 注入库**（`GB 50736-2012`、`GB 55015-2021`、`GB 50243-2016`、`GB 51251-2017`、`GB 50981-2014`、`GB/T 50114-2010`、`GB 50073` 及空调水系统水力规范），全部 Claude↔DeepSeek 问诊记录持久化写入 `expert_kb/consultations.json` 与 `EXPERT_KB.md`，并保留 DeepSeek 开放平台 3 步登录充值向导与实时余额测试。

### 3. 宽屏 Apple HIG 双脑控制台、独立 `.exe` 安装包与全栈 69 项自动化实测
- 升级 `hub/static/index.html` 与 `panel/ui_windows.go`：顶部新增 **「Claude Code 引擎」** 配置与一键注册 MCP 弹窗，左侧终端原生渲染 Claude Code `TodoWrite` 任务清单、彩色轨迹胶囊与可展开 DeepSeek-R1 专家问答卡片，右侧【专家库与记忆】页签新增直问专家栏、问答档案与 8 大国标速查网格；同步更新 `installer/GeekLab_v8_Setup.nsi`、论文级 PDF 与离线 Apple HIG 说明书。
- 全栈自动化回归测试扩展至 **69 项 100% 通过**（Go 26 项 + Python 43 项，新增实时 JSON-RPC 2.0 MCP Stdio 协议与子进程验证、Anthropic Messages API 协同 DeepSeek-R1 多轮闭环、模拟 Claude Code CLI `stream-json` 解析及 5 视角无头 Chrome 零报错实测）。

---

## [v7.0.0] - 2026-12-25 — 重大版本更新：Hermes（海马斯）自主暖通 AI Agent 桌面平台、独立 Windows `.exe` 安装包、AI 自创插件与 712 份原厂实测视觉图库（作者：彭工）

### 1. 独立 Windows `.exe` 安装包 & 全本机 CAD 自动扫描与强制接管
- 新增 NSIS Unicode 免管理员权限独立安装包 **`GeekLab_HVAC_v7.0.0_Setup.exe`**（`installer/GeekLab_v7_Setup.nsi`，中文向导、自动挂载 `HVACPro.bundle`、创建桌面与开始菜单快捷方式、安装完成自动拉起桌面中心）。
- 新增纯 Go 静态编译的宽屏双栏桌面平台 **`GeekLab_HVAC_Hub_x64.exe` / `x86.exe`**（`hub/`）：通过 Windows 注册表、盘符路径与运行窗口实时枚举本机全部 **AutoCAD 2004–2027+、LT 2024+、中望 CAD、浩辰 CAD、BricsCAD**，支持手动添加便携版路径、一键带启动脚本打开任意 CAD，并通过 `WM_COPYDATA` 自动热加载 `HVACPro.lsp` 强制接管当前 CAD 执行读图与画图。

### 2. Hermes（海马斯）12 工具自主 AI Agent & DeepSeek 官方 3 步登录充值向导
- 参考 GitHub 开源项目 `NousResearch/hermes-agent`，在 `hub/hermes_agent.go`、`hub/hermes_memory.go`、`hub/plugin_gen.go`、`hub/xlsx_gen.go`、`hub/diagram_gen.go` 中构建完整暖通自主 Agent：
  - **DeepSeek 官方 3 步开通与一键充值向导**：一键跳转 `platform.deepseek.com` 登录、`/top_up` 微信/支付宝充值、`/api_keys` 创建密钥，内置 `/models` + `/user/balance` 连通与余额实时测试。
  - **AI 一句话自创 CAD 插件**：自动生成纯标准 AutoLISP（零 `vl-*`）并经括号平衡与安全黑名单静态校验后自动挂入右侧「自定义 AI 插件」图标工具箱，同时支持 `GeekLab.Tool/1` 声明式配方与手动创建。
  - **带实时 `=SUM()` 公式的真 OpenXML `.xlsx` 计算表**：内建 4 套可配置暖通工程计算模板，支持页面在线编辑实时合计、一键画入 CAD 表格与导出真实 `.xlsx` 工作簿。
  - **设计方案书 & 矢量原理图 + 海马斯本地持久记忆库**：自动将画过的图纸、计算表、自定义插件、方案与原理图存入本地 `MEMORY.md` / `USER.md` / `skills/*.md`，支持中英文关键词检索与 API 密钥自动脱敏。

### 3. 宽屏 Apple HIG 彩色图标工作台 + 380px 加宽侧边拖窗
- 全新 `1420×880` 可拖动双栏界面（`hub/static/index.html` + ISC 授权 Lucide 矢量图标精灵 `hub/static/icons.svg`）：左侧 Hermes AI 终端 + 可折叠 AI 快算抽屉；右侧 6 大 Apple 分段页签，彻底摒弃 12345 纯文字列表，采用 3×2 暖通彩色快绘磁贴与分组彩色图标卡片。
- 原生 Win32 侧边拖窗（`panel/state.go` + `panel/ui_windows.go`）默认宽度加宽至 **`380px`**（可拉伸至 `680px`），底部新增 **「Hermes 中心」** 一键直达按钮；CAD 内输入 `DSCFG` 亦可一键拉起宽屏桌面中心。

### 4. 712 份原厂实测与国标零错 R2000 视觉图库（+83 份真实厂家 2D DXF + 全量 SVG 预览）
- 新增 `scripts/fetch_manufacturer_blocks.py`，直接从 **开利 Carrier 商用官网**（23 份 `30RB-060T~390T` 风冷冷机与 RTU）、**东芝开利 Toshiba-Carrier**（18 份 `RAVUT/RAVBT/RAVCT/RAVKR/RAVAT`）与 **Titus 暖通末端官网**（42 份 VAV 变风量末端、动力箱、地板送风与条缝风口）采集并清理审计 **83 份真实原厂 2D DXF**。
- 叠加既有大金原厂（36）、DIN EN ISO 10628（13）、管件符号（49）与国标机房/末端/详图，总库达 **712 份零错 R2000 DXF**（含 **181 份原厂/标准图纸**），并自动生成 **712/712 真实矢量 SVG 缩略图**（`block_catalog.json`）支持按厂家分类视觉预览与一键直插 CAD。

### 5. 作者名片（彭工）与联网在线一键反馈
- 嵌入作者 **彭工（Kairos · 广东广州 · GeekLab 暖通社）** 微信二维码于桌面中心【作者与反馈】页面、离线手册、论文级 PDF 及发行包根目录，提供联网检查 GitHub 最新版、一键提交 GitHub Issue 与导出脱敏诊断报告。
- 全栈自动化验证升级至 **66 项 100% 通过**（Go 23 项 + Python 43 项，含 7 处 227 命令核对、无头 Chrome 零报错实测、OpenXML `.xlsx` 公式验证及真实 LibreCAD 渲染开利/东芝/Titus 原厂图纸）。

---

## [v6.1.0] - 2026-12-25 — Apple 官方 HIG UI 全面重构、新一轮全栈功能验证与 ISO 216 图幅识别修复（精简无视频版）

### 1. 引入 GitHub Apple Design Skill 官方 HIG 设计系统（全端 UI 统一升级）
- 参考 GitHub 热门规范仓库 `dickwu/apple-design-skill`（9.5k★）与 `bowen31337/apple-design`，全面重构三大交互端：
  - **Windows 常驻侧边拖窗（`panel/theme_apple.go` + `panel/ui_windows.go`）**：采用精确的 Apple HIG Light（`#F2F2F7`/`#FFFFFF`/`#0071EC`）与 Dark（`#141416`/`#1C1C1E`/`#0974DF`）语义色板，实现原生 Apple Segmented Control 分段切换器、同心圆角分组卡片、单主色 Prominent 发送按钮；新增 `panel/apple_ui_test.go` 自动校验全部 36 组文本前景/背景对比度严格 ≥ `4.5:1`（WCAG 2.1 AA）。
  - **联动式焓湿图与压焓图工作站（`studio/static/index.html` + `studio/main.go`）**：严格执行 Apple 双层架构——仅顶部导航栏与浮动筛选栏采用 `Liquid Glass`（`backdrop-filter: blur(24px) saturate(180%)` + 顶部高光描边 `--glass-highlight`），内容卡片维持不透明 `#FFFFFF`/`#1C1C1E` 分组卡片；采用 Apple Segmented Control、Tactile `:active` 按压反馈、`prefers-reduced-motion` / `prefers-reduced-transparency` / `prefers-contrast: more` 无障碍响应，并同步刷新 `assets/test_showcase/studio_v6_light.png` 与 `studio_v6_dark.png`。
  - **离线网页说明书与论文级 PDF（`scripts/build_manuals.py`）**：离线 HTML 说明书重构为 Apple Developer Docs 风格（Liquid Glass 侧边栏、Apple 分段标签、浅/深色切换）；默认精简发行包按用户要求暂不附带 `视频教程/`（保留 `--include-videos` 开关以便最终定稿后一键打包）。

### 2. 新一轮全栈功能测试体系与实测发现的生产级 Bug 修复
- **新增 Go HTTP 端到端测试套件（`studio/e2e_test.go`）**：挂载完整 `newStudioMux()`，实测验证首页 Apple HIG Token、358 城 `cities.json`（含拉萨 3648.9m/64.51kPa）、全部 6 种湿空气输入模式在 0m/3650m 海拔双向闭环精度、全部 12 种空气处理过程、全部 10 种制冷剂压焓循环（含 CO₂ R744）、风管/水管平衡/防结露计算、R12 DXF 导出、主题同步转发与模拟侧边拖窗桥接直插 CAD。
- **新增 Python 全模块综合实测套件（`tests/test_v7_functional_suite.py`）**：
  - 自动化审计 Studio 与离线 HTML 说明书 Light/Dark 全部 CSS Token 对比度 ≥ `4.5:1`。
  - 实机编译运行 Studio Linux 服务并在无头 Chrome 中加载 `/?theme=light` 与 `/?theme=dark`，验证零 JS 语法/运行报错、358 城动态填充、Apple 分段控制渲染，并实测 `ezdxf.audit() == 0` 及真实 **LibreCAD `dxf2pdf`** 渲染导出 R12 DXF。
  - 执行 **6 处 227 项命令交叉核对**（LISP 源码 / `02_settings.lsp` / `panel/catalog.go` / `HVACPro.mnu` / `PackageContents.xml` / `docs/快捷键速查表.txt`）。
  - 在真实开源图纸（`GrandMall M100/M101`、`apartment.dxf`）及真实 629 块索引上执行全 10 大模块核心 AutoLISP 算法，并用真实 **LibreCAD `dxf2pdf`** 验证冷水机组、大金 VRV、DIN 10628 及焓湿图 DXF 正常打开与出图。
- **本轮实测捕获并修复的真实缺陷**：
  - **修复 `src/core/21_audit_plot_calc_ai.lsp` 中 `hvac:detect-paper-size` 图幅识别错位 Bug**：旧版固定阈值将 1:100 的标准 A1（`84100×59400`）、A2、A3、A4 全部误判大一档（如 A1 误判为 `A0 1:71`）；重构为精确 ISO 216（A0–A4）× 设计院标准比例矩阵匹配，同时支持 `A1+1/4`、`A1+1/2` 加长图幅。
  - **修复 `src/core/19_cad_efficiency.lsp` 中 `hvac:translate-hvac-str` 翻译模式别名兼容**：同时支持 `ZH2EN`/`CN2EN` 与 `EN2ZH`/`EN2CN`。

---

## [v6.0.0] - 2026-12-24 — 零错 R2000 629 图库、DeepSeek 双向画图插件、Claude 暗炭灰联动界面、实机 CAD 视频与论文级 PDF

### 1. 彻底根治 DXF 插入报错 & 扩充 629 份零错 AutoCAD R2000 图库
- **根因修复**：
  - `scripts/generate_dxf_library.py`：全面重写底层 `DxfDoc` 引擎基于 `ezdxf.new("R2000", setup=True)`，显式注册 `CONTINUOUS`/`DASHED`/`DASHDOT`/`CENTER`/`HIDDEN` 线型与 `$INSUNITS=4` 公制毫米单位，消除 `未定义的线型 DASHED` 报错。
  - `studio/dxf_export.go`：升级为含完整 `LTYPE` 与 `LAYER` 表的严格 R12（`AC1009`）纯 `LINE`/`CIRCLE`/`TEXT` 导出器，消除 R12 非法 `LWPOLYLINE` 实体。
  - `src/core/16_details_blocks.lsp`：修复 `hvac:insert-dxf-file` 优先识别绝对路径、预加载虚线线型、重名块防护及异常时清空 `CMDACTIVE` 避免泄漏 `1.000000`。
- **图库大幅扩充（463 → 629 份，全量 `ezdxf.audit() == 0`）**：
  - 精细化重构离心/螺杆/风冷冷机（含蒸发器/冷凝器封头与抽管检修虚线区）、方/圆/闭式冷却塔、端吸/双吸/管道泵、板换、燃气锅炉、定压机组、分集水器与多段组合式 AHU 几何图块。
  - 从开源社区与厂家库收集审计转化 **98 份国际开源实测图块**（含 36 份大金 Daikin 原厂平面/立面图块、13 份 DIN EN ISO 10628 工艺符号、49 份水风管件图块），并增补冷冻机房水泵房与数据中心制冷 P&ID 测试图纸（共 12 份实测真图）。

### 2. DeepSeek API 双向闭环 CAD 读图与自动画图插件（+5 命令 → 25 模块 / 227 独立命令）
- 新增 `src/core/24_deepseek_cad_agent.lsp`（纯标准 AutoLISP，零 `vl-*`）：实现 `HVAISCAN`（静默扫描当前图纸图层/图元/文字/图块/闭合房间输出 JSON）、`HVAIRUN`（单步 `UNDO` 事务执行 `entmake` 绘图/插块并回传实体句柄 JSON）、`DSDRAW`（接管 CAD 命令行输入直接驱动 DeepSeek 画图）、`DSREAD`、`DSCFG`。
- 新增 `panel/deepseek.go`：原生对接 DeepSeek API（`deepseek-chat` V3 / `deepseek-reasoner` R1），注册 5 项结构化 Function Calling 工具（`inspect_cad_drawing` / `draw_cad_elements` / `insert_hvac_block` / `run_hvac_command` / `hvac_engineering_calc`），支持 `/key`、`/model`、`/baseurl`、`/scan`、`/clear`、`/status`、`/help` 斜杠命令及本机 `%APPDATA%\GeekLabHVAC\deepseek_config.json` 配置。

### 3. Claude Code 风格暗炭灰 / 学术暖纸联动界面重构
- 彻底淘汰生硬的实心“熊猫黑块”配色，重构 `panel/ui_windows.go` 为默认 **Claude Code 暗炭灰**（`#171716`/`#1D1D1B`/`#34342F` 细线 + `#D97757` 陶土微标）与 **学术暖纸**（`#FAF9F5`）双主题，内置 `DeepSeek AI 终端` 与 `暖通工具箱 (227)` 双标签页。
- 新增 `panel/ui_sync.go` 与 `studio/main.go` 联动同步桥（`ui_state.json` + 本地 HTTP `/api/ui-sync` & `/api/insert-to-cad`），实现侧边拖窗与焓湿图/压焓图工作站实时主题联动及 **“一键直插当前 CAD 图纸”**。

### 4. 真实桌面 CAD 实机录屏视频教程与学术论文级 PDF 白皮书
- 新增 `scripts/record_real_cad_videos.py`：在 `Xvfb + openbox + 真实 LibreCAD 2.2 + 侧边拖窗 + 实时 Studio` 环境下通过 `ffmpeg x11grab` 实机录制 6 集 720p H.264 视频教程，彻底替换旧版幻灯片视频。
- 重构 `scripts/build_manuals.py`：输出 24 页 A4 **工程学报论文风格 PDF**（`Noto Serif CJK SC` 衬线排版、纯白学术三线表、编号公式、10 组实机截帧与 GB/T 7714 参考文献）及支持双主题切换的离线 HTML 说明书。

---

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
