# GeekLab 暖通社 — Hermes 暖通 AI Agent 桌面平台 & 全版本 CAD 插件 v7.0.0

> **作者：彭工（Kairos · 广东广州 · GeekLab 暖通社）**
> 面向甲级设计院、机电工程公司、深化设计、施工单位与独立暖通设计师的**开源共创型 Hermes（海马斯）AI Agent + 全版本 CAD 智能设计平台**。

**v7.0.0 重大版本更新**正式将插件从传统 CAD 工具箱升级为类 **Hermes（`NousResearch/hermes-agent`）自主暖通 AI Agent 桌面平台**：
- **独立 Windows `.exe` 安装程序（`GeekLab_HVAC_v7.0.0_Setup.exe`）+ 宽屏双栏桌面中心（`GeekLab_HVAC_Hub_x64/x86.exe`）**：免管理员权限安装，自动扫描本机全部 CAD（AutoCAD 2004–2027+ / LT 2024+ / 中望 / 浩辰 / BricsCAD）一键启动，并支持 `WM_COPYDATA` 自动热加载 **强制接管当前 CAD 读图画图**。
- **DeepSeek 官方 3 步开通与一键充值向导**：内置图文引导，一键直达 DeepSeek 开放平台登录（`platform.deepseek.com`）、微信/支付宝充值（`/top_up`）、获取密钥（`/api_keys`）并支持在线测试连通与查询账户余额。
- **Hermes 海马斯 12 工具自主引擎**：接入 DeepSeek API 后可自主完成**读图核算 → 强制接管 CAD 落图（单步 Ctrl+Z 可撤销）→ 一句话自创纯标准 AutoLISP 插件自动挂入右侧图标工具箱 → 生成带实时 `=SUM()` 公式的 OpenXML `.xlsx` 计算表 → 生成可打印设计方案与矢量原理图 → 自动存入本地 `MEMORY.md` 持久记忆库随时检索**。
- **宽屏 Apple HIG 彩色图标工作台（告别丑陋 12345 列表）**：`1420×880` 可拖动双栏布局，左侧 Hermes AI 终端 + 侧边 AI 快算，右侧 3×2 暖通彩色快绘磁贴、Lucide 线性图标分区卡片、自定义 AI 插件工坊、厂家视觉图库、可配置计算表、海马斯记忆与作者反馈；CAD 侧边拖窗同步加宽至 `380px`。
- **712 份原厂实测与国标零错 AutoCAD R2000 视觉图库**：直接采集审计 **181 份国际一线品牌原厂及 ISO 实测 2D DXF**（23 份**开利 Carrier 30RB 冷机 & RTU**、18 份**东芝开利 Toshiba-Carrier**、36 份**大金 Daikin**、42 份**Titus VAV 末端与风口**、13 份 DIN EN ISO 10628 工艺符号、49 份管件符号），连同国标机房/末端/详图共计 **712 份 0 错 DXF**，100% 附带真实矢量 SVG 预览卡片。
- **作者名片与在线一键反馈**：内置作者 **彭工** 微信二维码、在线检查 GitHub 新版、一键直连 GitHub Issues 提报与一键导出脱敏诊断报告。

> **GeekLab 暖通社的核心理念**
> 让设计师把时间花在设计本身，让重复性的工作交给程序与 AI Agent，让更多设计经验通过开源协作沉淀下来。

---

## 一、v7.0.0 重大版本升级矩阵

| 维度 | v7.0.0 核心升级与实测验证成果 |
|---|---|
| **1. Windows 独立 `.exe` 安装包与多 CAD 启动器** | 新增 NSIS Unicode 免管理员权限安装向导 **`GeekLab_HVAC_v7.0.0_Setup.exe`**（仅 ~45 MB，自动挂载 `HVACPro.bundle` 至 Autodesk 插件目录、创建桌面快捷方式）及宽屏桌面中心 **`GeekLab_HVAC_Hub_x64/x86.exe`**，一键扫描并启动电脑上安装的全部 AutoCAD / LT / 中望 / 浩辰 / BricsCAD。 |
| **2. Hermes 海马斯自主 AI Agent（12 工具）** | 参考 `NousResearch/hermes-agent` 构建本地多轮 ReAct 自主引擎：支持**强制接管 CAD 读图落图**、**一句话生成纯标准 AutoLISP 插件（零 `vl-*` 安全校验后自动生成图标）**、**纯 Go 生成带实时 `=SUM()` 公式的 `.xlsx` 工作簿**、**设计方案与矢量原理图生成**，并自动将画过的内容沉淀到本地 `MEMORY.md` 与 `skills/*.md` 支持全文检索与密钥脱敏。 |
| **3. DeepSeek 官方 3 步登录与一键充值引导** | 顶部显眼按钮一键弹出 3 步向导，直接跳转 DeepSeek 官方登录页、微信/支付宝充值页与 API Key 页，支持实时校验 `/models` 与 `/user/balance` 账户余额；未填 Key 时也可离线体验本地演示引擎与全部工具箱功能。 |
| **4. 宽屏 Apple HIG 彩色图标工作台** | 彻底告别 12345 纯文字列表！采用官方 Apple HIG Light/Dark 双主题（全量 WCAG ≥ 4.5:1），左侧 Hermes AI 终端 + AI 快算抽屉，右侧 6 大 Apple 分段页签：彩色图形快绘磁贴、自定义 AI 插件工坊、712 份原厂图库视觉网格、可编辑计算表、海马斯记忆库、作者彭工微信与在线反馈。 |
| **5. 712 份原厂实测与国标零错 R2000 图库** | 新增 **83 份真实原厂 2D DXF**（开利 30RB 冷机/RTU、东芝开利、Titus VAV 末端与风口），累计 **181 份原厂/ISO 标准图纸 + 531 份国标机房/末端/详图 = 712 份零错 R2000 DXF**（100% `ezdxf.audit() == 0`），全部预生成矢量 SVG 预览卡片。 |
| **6. 全栈 66 项自动化测试 + 真实 LibreCAD 实机出图** | Go 23 项（`hub` + `panel` + `studio`）+ Python 43 项自动化验证全部通过：含 **7 处 227 命令交叉核对**、无头 Chrome 实机检验 Hub & Studio 零 JS 报错、OpenXML `.xlsx` 公式回读、712 份 DXF 审计及真实 **LibreCAD `dxf2pdf`** 加载开利/东芝/Titus/大金原厂图块实机出图验证。 |

---

## 二、快速安装与启动方式（推荐直接运行 `.exe`）

1. **方式 1（强烈推荐 — Windows 一键独立安装程序）**：
   - 前往 [Releases v7.0.0](https://github.com/scalibnoca1977-pixel/HVACPro-CAD/releases/latest) 直接下载 **`GeekLab_HVAC_v7.0.0_Setup.exe`** 双击安装（无需管理员权限，自动配置 AutoCAD 自动加载并创建桌面快捷方式）。
   - 安装完成自动打开 **GeekLab 暖通社 v7.0 Hermes 桌面中心**，顶部下拉框自动列出您电脑里所有 CAD，点 **「一键启动」** 或 **「接管读图」** 即可开始作业！
2. **方式 2（便携免安装 ZIP）**：
   - 下载解压 **`GeekLab_HVAC_CAD_Plugin_v7.0.0.zip`**，直接双击根目录 **`启动GeekLab暖通社_Hermes桌面中心.exe`**，或双击 `一键安装.bat`；旧版 AutoCAD 2004–2011 / 中望 / 浩辰也可直接将 `拖入CAD安装.lsp` 拖入 CAD 绘图区加载。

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
| 10 | **Hermes AI 与系统管理** | 16 | `DSCFG` 宽屏 Hermes AI 中心、`DSDRAW` 接管命令行双向画图、`DSREAD` 实时读图、`HVAISCAN`/`HVAIRUN`、`HVPANEL` 380px 侧边拖窗、`HVDIAG` 自检 |

---

## 四、本地构建、打包 `.exe` 安装程序与全栈测试

```bash
# 1. 运行全部 Go 单元测试（Hermes Hub + Win32 侧边拖窗 + 联动焓湿工作站）
(cd hub && go test -count=1 -v ./...)
(cd panel && go test -count=1 -v ./...)
(cd studio && go test -count=1 -v ./...)

# 2. 一键构建 v7.0.0 完整发布目录 + NSIS Windows 独立 .exe 安装包
python3 scripts/build_release.py \
  --out ../GeekLab暖通社_CAD智能设计辅助插件 \
  --build-exe ../GeekLab_HVAC_v7.0.0_Setup.exe

# 3. 运行全部 43 项 Python 自动化实测（7处227命令核对、无头Chrome、OpenXML公式、712图块审计、LibreCAD出图）
HVAC_RELEASE_DIR=../GeekLab暖通社_CAD智能设计辅助插件 python3 -m unittest discover -s tests -v
```

---

## 五、作者与开源共创交流

- **作者**：**彭工（Kairos · 广东广州 · GeekLab 暖通社）**
- **交流与反馈**：启动桌面中心点击 **【作者与反馈】** 页面即可扫码添加彭工微信（亦附于发行包根目录 `作者彭工微信二维码.jpg`），或一键在线提交 [GitHub Issue](https://github.com/scalibnoca1977-pixel/HVACPro-CAD/issues/new)。
- **开源协议**：MIT License。欢迎全国暖通设计师、厂家与开发者共同提交需求、分享原厂标准图块与开源插件！
