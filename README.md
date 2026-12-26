# GeekLab 暖通社 — Claude Code 底层 × DeepSeek 专家库 CAD 平台 v8.0.0

> **作者：彭工（Kairos · 广东广州 · GeekLab 暖通社）**
> 面向甲级设计院、机电工程公司、深化设计、施工单位与独立暖通设计师的**开源共创型双脑协同 CAD 智能设计平台**。

**v8.0.0 架构级重大升级**正式确立**「Claude Code 作为底层执行引擎操作 CAD，DeepSeek API 作为暖通专家知识库供其提问」**的双脑协同运行逻辑：
- **Claude Code 作为底层执行引擎操作 CAD（真实 CLI + JSON-RPC 2.0 MCP + Messages API 三级接管）**：
  - 桌面中心二进制（`GeekLab_HVAC_Hub_x64.exe --mcp-server`）原生实现标准 **JSON-RPC 2.0 MCP Stdio 服务器**，暴露 **14 项 CAD/暖通 MCP 工具**与 **4 类工程资源**（`geeklab://memory`、`geeklab://expert-kb`、`geeklab://gb-codes`、`geeklab://commands-227`）。
  - 内置项目级 `CLAUDE.md`、`.mcp.json`、`.claude/settings.json`、`.claude/skills/hvac-cad-engineer/SKILL.md` 及 `/chiller-plant`、`/duct-layout`、`/gb-audit` 斜杠命令，支持在桌面中心一键安装本机 Claude Code CLI（`irm https://claude.ai/install.ps1 | iex`）并一键执行 `claude mcp add` 注册全局 MCP。
  - 严格按 Claude Code 工程闭环运行：**`TodoWrite` 任务规划 → `cad_scan_drawing` 扫描当前图纸 → `ask_deepseek_expert` 咨询暖通专家 → 单步 `Ctrl+Z` 可撤销落图/插块/编写 AutoLISP 插件/导出实时公式 Excel**，支持 `Plan` 只读规划与 `Act` 自动绘图一键切换。
- **DeepSeek API 担任中国暖通注册工程师专家知识库（供 Claude Code 随时提问）**：
  - 默认支持 **DeepSeek-R1（`deepseek-reasoner`，完整保留深度推理链 `reasoning_content`）** 与 **DeepSeek-V3（`deepseek-chat`）**，并内置 **8 大中国暖通国标速查库**（GB 50736 / GB 55015 / GB 50243 / GB 51251 / GB 50981 / GB/T 50114 / GB 50073）。
  - 保留 **DeepSeek 开放平台 3 步登录与一键充值向导**（`platform.deepseek.com` 登录 → `/top_up` 微信/支付宝充值 → `/api_keys` 获取密钥 + 在线余额测试），所有 Claude Code ↔ DeepSeek 问答持久化沉淀至本地 `EXPERT_KB.md`，并在右侧【专家库与记忆】页签支持设计师直接提问与回溯。
- **独立 Windows `.exe` 安装程序（`GeekLab_HVAC_v8.0.0_Setup.exe`）+ 宽屏双栏 Apple HIG 桌面中心**：免管理员权限安装，自动扫描本机全部 CAD（AutoCAD 2004–2027+ / LT 2024+ / 中望 / 浩辰 / BricsCAD）一键启动与 `WM_COPYDATA` 强制接管；告别丑陋 12345 列表，采用彩色暖通图标磁贴 + Lucide 线性图标分区卡片（Light/Dark 全量通过 WCAG ≥ 4.5:1 校验）。
- **712 份原厂实测与国标零错 AutoCAD R2000 视觉图库**：直接采集审计 **181 份国际一线品牌原厂及 ISO 实测 2D DXF**（23 份**开利 Carrier 30RB 冷机 & RTU**、18 份**东芝开利 Toshiba-Carrier**、36 份**大金 Daikin**、42 份**Titus VAV 末端与风口**、13 份 DIN EN ISO 10628 工艺符号、49 份管件符号），连同国标机房/末端/详图共计 **712 份 0 错 DXF**，100% 附带真实矢量 SVG 预览卡片。
- **作者名片与在线一键反馈**：内置作者 **彭工** 微信二维码、在线检查 GitHub 新版、一键直连 GitHub Issues 提报与一键导出脱敏诊断报告。

> **GeekLab 暖通社的核心理念**
> 让设计师把时间花在设计本身，让重复性的工作交给 Claude Code 与专业程序，让规范校核交给 DeepSeek 专家库，让更多设计经验通过开源协作沉淀下来。

---

## 一、v8.0.0 双脑协同架构升级矩阵

| 维度 | v8.0.0 核心升级与实测验证成果 |
|---|---|
| **1. Claude Code 底层执行引擎 + JSON-RPC 2.0 MCP（14 工具）** | `hub/mcp_server.go` + `hub/claude_code_runtime.go` 原生实现标准 MCP Stdio 服务器（`--mcp-server`）、真实本机 `claude` CLI (`--output-format stream-json --mcp-config`)、Anthropic Messages API (`/v1/messages` `tool_use`/`tool_result`，支持国内兼容中转) 及零配置内建编排器三级接管，附带完整 `CLAUDE.md`、`.mcp.json`、`.claude/skills` 与 `.claude/commands`。 |
| **2. DeepSeek API 暖通专家知识库（供 Claude Code 提问）** | `hub/deepseek_expert.go` 将 DeepSeek-R1/V3 定位为独立注册暖通工程师专家库：Claude Code 通过 `ask_deepseek_expert` 主动求证 GB 国标强条、负荷指标、风速管径与主机选型，完整捕获并渲染 R1 推理链，自动归档 `EXPERT_KB.md`，同时保留 3 步官网充值向导与 `/user/balance` 余额查询。 |
| **3. Windows 独立 `.exe` 安装包与多 CAD 扫描器** | NSIS Unicode 免管理员权限安装包 **`GeekLab_HVAC_v8.0.0_Setup.exe`** 自动挂载 `HVACPro.bundle`、部署 `CLAUDE.md`/`.mcp.json`/`.claude/`、创建桌面快捷方式并拉起桌面中心，一键扫描并强制接管电脑上全部 AutoCAD / LT / 中望 / 浩辰 / BricsCAD。 |
| **4. 宽屏 Apple HIG 双脑控制台与彩色图标工具箱** | `1420×880` 可拖动双栏布局：左侧 Claude Code CAD 终端（`TodoWrite` 任务卡 / Act-Plan 切换 / 可展开 DeepSeek-R1 专家问答卡片 / 快算抽屉），右侧 6 大 Apple 分段页签（图标工作台 / Claude 自创 AutoLISP 插件工坊 / 712 厂家图库 / 实时公式 Excel 计算表 / DeepSeek 专家库与本地记忆 / 作者彭工微信与反馈）。 |
| **5. 712 份原厂实测与国标零错 R2000 图库** | **181 份开利 30RB/RTU、东芝开利、大金 VRV、Titus VAV、DIN EN ISO 10628 原厂实测图纸 + 531 份国标机房/末端/详图 = 712 份零错 R2000 DXF**（100% `ezdxf.audit() == 0`），全部预生成矢量 SVG 缩略图并支持 Claude Code MCP 自动检索插块。 |
| **6. 全栈 69 项自动化测试 + 真实 LibreCAD 实机出图** | Go 26 项（含真实 JSON-RPC 2.0 MCP 协议测试、Anthropic Messages API 协同 DeepSeek-R1 多轮闭环、模拟 Claude Code CLI `stream-json` 测试）+ Python 43 项（含真实 `--mcp-server` 子进程协议检验、7 处 227 命令核对、无头 Chrome 5 视角零报错、OpenXML `.xlsx` 公式、712 图块审计与 LibreCAD `dxf2pdf` 出图）。 |

---

## 二、快速安装与双脑启动方式（推荐直接运行 `.exe`）

1. **方式 1（强烈推荐 — Windows 一键独立安装程序）**：
   - 前往 [Releases v8.0.0](https://github.com/scalibnoca1977-pixel/HVACPro-CAD/releases/latest) 直接下载 **`GeekLab_HVAC_v8.0.0_Setup.exe`** 双击安装（无需管理员权限，自动配置 AutoCAD 自动加载、部署 `CLAUDE.md`/`.mcp.json` 并创建桌面快捷方式）。
   - 安装完成自动打开 **GeekLab 暖通社 v8.0 Claude Code 桌面中心**，顶部下拉框自动列出您电脑里所有 CAD，点 **「一键启动」** 或 **「接管读图」** 即可开始作业！
2. **方式 2（便携免安装 ZIP）**：
   - 下载解压 **`GeekLab_HVAC_CAD_Plugin_v8.0.0.zip`**，直接双击根目录 **`启动GeekLab暖通社_ClaudeCode桌面中心.exe`**，或双击 `一键安装.bat`；旧版 AutoCAD 2004–2011 / 中望 / 浩辰也可直接将 `拖入CAD安装.lsp` 拖入 CAD 绘图区加载。
3. **方式 3（在您自己的终端直接用 Claude Code CLI 操作 CAD）**：
   - 在桌面中心点击顶部 **「Claude Code 引擎」→「一键注册 MCP」**，或直接在本项目/安装目录运行 `claude`，即可调用全部 14 项 `geeklab-cad` MCP 工具（含 `ask_deepseek_expert` 暖通专家库）！

---

## 三、十大核心功能模块总览（25 模块 / 227 项独立命令）

| 序号 | 模块名称 | 命令数 | 核心高频代表命令 |
|---:|---|---:|---|
| 01 | **建筑底图处理** | 20 | `DTQL` 一键清理、`DTCL` 灰显锁定、`DTDB` 新旧底图智能对比、`DTTH` 替换底图、`XRFX` 外参修复、`JHTJ` 实体诊断、`PLJD` 顶点抽稀 |
| 02 | **CAD 高效绘图工具** | 56 | `FD` 贴墙双线风管、`SG` 多管并行、`FGLD` 穿墙留洞、`PLDQ` 批量对齐、`PLPJ` 等距排列、`XDDK` 交叉打断、`DXPX` 批量偏移、`KJBL` 克隆视口 |
| 03 | **智能文字与标注** | 29 | `BHCP` 左到右上到下重编号、`BHJC` 重漏检查、`WZCT` 错字废止规范、`WZZJ` 加前后缀、`WZHZ` 加框画圆、`SZQH` 数字求和、`ZBXB` 坐标标注 |
| 04 | **智能图块与共享图库** | 26 | `HVBLK` 712 份原厂与国标 R2000 图库、`BKGL` 四级共享图库、`BKTJ` 数量统计、`BKTH` 批量替换、`BKCJ/BKGM/BKJD/BKTY`、`FKSX` 区域布风口 |
| 05 | **房间识别与面积统计** | 5 | `FJSB` 房间边界识别与 GB 50736 负荷表、`MJLE` 封闭面积统计、`FHJS` 冷热负荷估算、`XFLJ` 新风换气次数、`DTBH` 多图数据合并 |
| 06 | **CAD 与 Excel 双向联动** | 10 | `WZDC` 带句柄 HANDLE 导出 CSV、`EXGX` 按句柄原位回写 CAD、`EXCY` 图表差异校核、`BGEX/EXBG` 表格互转、`SBBG/CLBG` 设备材料表 |
| 07 | **暖通专业计算工具** | 51 | `HXSTUDIO` Apple HIG 联动焓湿图/压焓图工作站、`FGYL` 风管最不利环路、`SGYL` 水泵扬程、`FKXH` 风口选型、`JZZB` 制冷机房指标、`GCTZ` 提资汇总 |
| 08 | **智能图纸校核** | 8 | `STJC` 全图综合审图、`STDW` 审图定位、`SBHD` 平面与设备表核对、`FGPZ` 管综碰撞检测、`PYFQ` 防排烟分区、`CGJC` 重管重线检测 |
| 09 | **批量打印与出图** | 6 | `PLDY` 自动识框批量打 PDF、`TZML` 图纸目录自动生成、`TQXG` 图签批量修改、`TZCF` 批量拆分 DWG、`TKSB` 精确 ISO 216 识框、`TKCR` 国标图框 |
| 10 | **Claude Code × DeepSeek 与系统管理** | 16 | `DSCFG` Claude Code 宽屏中心、`DSDRAW` 接管命令行双向画图、`DSREAD` 实时读图、`HVAISCAN`/`HVAIRUN`、`HVPANEL` 380px 侧边拖窗、`HVDIAG` 自检 |

---

## 四、本地构建、打包 `.exe` 安装程序与全栈测试

```bash
# 1. 运行全部 26 项 Go 单元测试（Claude Code MCP Hub + Win32 侧边拖窗 + 联动焓湿工作站）
(cd hub && go test -count=1 -v ./...)
(cd panel && go test -count=1 -v ./...)
(cd studio && go test -count=1 -v ./...)

# 2. 一键构建 v8.0.0 完整发布目录 + NSIS Windows 独立 .exe 安装包
python3 scripts/build_release.py \
  --out ../GeekLab暖通社_CAD智能设计辅助插件 \
  --build-exe ../GeekLab_HVAC_v8.0.0_Setup.exe

# 3. 运行全部 43 项 Python 自动化实测（MCP子进程、7处227命令核对、无头Chrome、OpenXML公式、712图块审计、LibreCAD出图）
HVAC_RELEASE_DIR=../GeekLab暖通社_CAD智能设计辅助插件 python3 -m unittest discover -s tests -v
```

---

## 五、作者与开源共创交流

- **作者**：**彭工（Kairos · 广东广州 · GeekLab 暖通社）**
- **交流与反馈**：启动桌面中心点击 **【作者与反馈】** 页面即可扫码添加彭工微信（亦附于发行包根目录 `作者彭工微信二维码.jpg`），或一键在线提交 [GitHub Issue](https://github.com/scalibnoca1977-pixel/HVACPro-CAD/issues/new)。
- **开源协议**：MIT License。欢迎全国暖通设计师、厂家与开发者共同提交需求、分享原厂标准图块与开源插件！
