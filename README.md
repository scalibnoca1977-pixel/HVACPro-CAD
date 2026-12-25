# GeekLab 暖通社 — CAD 智能设计辅助插件 v6.1.0

面向全暖通设计行业（**甲级设计院、机电工程公司、深化设计、施工单位与独立设计师**）的**轻量化、智能化、开源共创型 CAD 辅助设计插件**。

围绕暖通设计师从**接收建筑底图 → 方案设计 → 施工图绘制 → 设计变更对比 → 综合审图定位 → 批量 PDF 出图 → DeepSeek API 双向闭环读图画图**的完整工作流，v6.1.0 全面引入基于 GitHub 官方开源规范（`dickwu/apple-design-skill` + `bowen31337/apple-design`）的 **Apple 官方 HIG UI 设计体系**，整合 **十大核心功能模块**、**25 个纯标准 AutoLISP 核心模块 / 227 项独立 CAD 命令（含 `HVAC` / `HVAIECHO` 共 229 入口）**、**Apple HIG 浅色/深色双主题常驻侧边拖窗 + DeepSeek API 双向 CAD 代理**、**Apple HIG Liquid Glass 联动式焓湿图与压焓图工作站（一键直插当前 CAD）**、**629 份严格 `ezdxf` 零错误 AutoCAD R2000 暖通图库（含 98 份大金原厂与 DIN EN ISO 10628 国际实测图块）**、**28 份国际官方原版权威参考图集**、**12 份真实开源 CAD 图纸样本**，以及 **学术论文级 22 页 A4 PDF 白皮书**与 **Apple HIG 离线网页说明书**（精简发行包暂不含视频教程，待全部定稿后按需统一打包）。

> **GeekLab 暖通社的核心理念**
> 让设计师把时间花在设计本身，让重复性的工作交给程序，让复杂的数据处理交给计算工具，让更多设计经验通过开源协作沉淀下来。

---

## 一、v6.1.0 核心升级亮点（Apple 官方 HIG UI + 全量功能回归验证）

| 维度 | v6.1.0 核心升级与实测验证成果 |
|---|---|
| **1. Apple 官方 HIG 设计体系全面落地** | 严格参照 GitHub 热门 Apple 设计规范库 `dickwu/apple-design-skill` 与 `bowen31337/apple-design` 重构全部交互界面：**双层架构**（仅导航与浮动工具栏使用 `Liquid Glass` 半透明毛玻璃 + 顶部高光描边，内容区卡片保持不透明 Grouped Inset 分组卡片 `#FFFFFF`/`#1C1C1E`）、原生 **Apple Segmented Control** 分段切换器、克制的 **单主色 Prominent CTA 按钮层级**、Light/Dark 双主题全量文本对比度严格通过 **WCAG 2.1 AA ≥ 4.5:1** 自动化审计，并完整支持 `prefers-reduced-motion` / `prefers-reduced-transparency` / `prefers-contrast: more` 无障碍规范。 |
| **2. Win32 侧边拖窗与焓湿图工作站实时联动** | 新增 [`panel/theme_apple.go`](panel/theme_apple.go) 与 [`panel/apple_ui_test.go`](panel/apple_ui_test.go)（自动校验全部 36 组浅/深色前景背景对比度 ≥ 4.5:1），Windows 常驻侧边拖窗升级为 Apple HIG 圆角分组卡片 + 分段标签页（`DeepSeek AI 终端` / `暖通工具箱 (227)`），与 `HVACPro_Studio` 焓湿图/压焓图工作站实时双向同步主题，支持**一键直插 1,799 图元零错 R12 矢量焓湿图至当前 CAD**。 |
| **3. 新一轮全栈功能验证 & 生产级缺陷修复** | 新增 [`studio/e2e_test.go`](studio/e2e_test.go) 与 [`tests/test_v7_functional_suite.py`](tests/test_v7_functional_suite.py) 全链路自动化测试，实测发现并根治 **ISO 216 国标图幅识别错位 Bug**（原 `hvac:detect-paper-size` 将 1:100 的 A1/A2/A3/A4 误判大一档，现已精确匹配 A0–A4 全比例与加长图幅 `A1+1/4`）及中英翻译模式别名兼容问题；涵盖 Go 19 项 + Python 39 项测试、6 处 227 命令交叉核对、无头 Chrome 零 JS 报错实测及真实 **LibreCAD `dxf2pdf`** 实机加载出图验证。 |
| **4. DeepSeek API 双向闭环 CAD 读图画图 (`DSDRAW`)** | 原生接入 **DeepSeek API（`deepseek-chat` V3 / `deepseek-reasoner` R1）**；支持 `/key sk-...` 本机安全配置及 CAD 命令行 `DSDRAW` 直接接管输入；通过 5 项结构化工具实现 **`HVAISCAN` 读图 JSON → 工程冷量/流量/管径核算 → `HVAIRUN` 单步 UNDO 落图与插块 → 新建句柄回传验证**闭环。 |
| **5. 629 份零错 AutoCAD R2000 图库 & 28 份权威原版图集** | 全量 629 份 R2000 图块（含离心/螺杆/风冷冷机、冷却塔、水泵、板换、锅炉、分集水器、多段 AHU 及 98 份大金 Daikin 原厂与 DIN EN ISO 10628 开源图块）100% 通过 `ezdxf.audit() == 0` 校验；配套 28 份 ASHRAE/Carrier/UPM/Mollier/Danfoss/DuPont/NIST 官方原版图集与 12 份真实开源 CAD 图纸样本。 |
| **6. 学术论文级 A4 PDF 白皮书 & Apple HIG 离线网页说明书** | `使用说明书_专业完整版.pdf` 采用工程学报论文风格（`Noto Serif CJK SC` 衬线正文、纯白学术三线表、编号公式、Apple HIG Light/Dark 双主题实拍对比图）；`使用说明书_离线网页版.html` 全面焕新为 Apple Developer Docs 风格（本次精简包按要求不含视频教程，可通过 `--include-videos` 随时恢复）。 |

---

## 二、十大核心功能模块总览（25 模块 / 227 项独立命令）

| 序号 | 模块名称 | 命令数 | 核心高频代表命令 |
|---:|---|---:|---|
| 01 | **建筑底图处理** | 20 | `DTQL` 一键清理、`DTCL` 灰显锁定、`DTDB` 新旧底图智能对比、`DTTH` 替换底图、`XRFX` 外参修复、`JHTJ` 实体诊断、`PLJD` 顶点抽稀 |
| 02 | **CAD 高效绘图工具** | 56 | `FD` 贴墙双线风管、`SG` 多管并行、`FGLD` 穿墙留洞、`PLDQ` 批量对齐、`PLPJ` 等距排列、`XDDK` 交叉打断、`DXPX` 批量偏移、`KJBL` 克隆视口 |
| 03 | **智能文字与标注** | 29 | `BHCP` 左到右上到下重编号、`BHJC` 重漏检查、`WZCT` 错字废止规范、`WZZJ` 加前后缀、`WZHZ` 加框画圆、`SZQH` 数字求和、`ZBXB` 坐标标注 |
| 04 | **智能图块与共享图库** | 26 | `HVBLK` 629 份零错 R2000 图库浏览、`BKGL` 四级共享图库、`BKTJ` 数量统计、`BKTH` 批量替换、`BKCJ/BKGM/BKJD/BKTY`、`FKSX` 区域布风口 |
| 05 | **房间识别与面积统计** | 5 | `FJSB` 房间边界识别与 GB 50736 负荷表、`MJLE` 封闭面积统计、`FHJS` 冷热负荷估算、`XFLJ` 新风换气次数、`DTBH` 多图数据合并 |
| 06 | **CAD 与 Excel 双向联动** | 10 | `WZDC` 带句柄 HANDLE 导出 CSV、`EXGX` 按句柄原位回写 CAD、`EXCY` 图表差异校核、`BGEX/EXBG` 表格互转、`SBBG/CLBG` 设备材料表 |
| 07 | **暖通专业计算工具** | 51 | `HXSTUDIO` Apple HIG 联动焓湿图/压焓图工作站、`FGYL` 风管最不利环路、`SGYL` 水泵扬程、`FKXH` 风口选型、`JZZB` 制冷机房指标、`GCTZ` 提资汇总 |
| 08 | **智能图纸校核** | 8 | `STJC` 全图综合审图、`STDW` 审图定位、`SBHD` 平面与设备表核对、`FGPZ` 管综碰撞检测、`PYFQ` 防排烟分区、`CGJC` 重管重线检测 |
| 09 | **批量打印与出图** | 6 | `PLDY` 自动识框批量打 PDF、`TZML` 图纸目录自动生成、`TQXG` 图签批量修改、`TZCF` 批量拆分 DWG、`TKSB` 精确 ISO 216 识框、`TKCR` 国标图框 |
| 10 | **DeepSeek AI 与系统管理** | 16 | `DSDRAW` DeepSeek 接管命令行双向画图、`DSREAD` 实时读图回传、`DSCFG` API 密钥配置、`HVAISCAN`/`HVAIRUN`、`HVPANEL` Apple HIG 侧边拖窗、`HVDIAG` 自检 |

---

## 三、DeepSeek API 双向闭环 CAD 画图快速上手

1. 启动 CAD 后，左侧自动停靠 **GeekLab 暖通社 v6.1 Apple HIG 侧边拖窗**，顶部提供原生分段控制器（`DeepSeek AI 终端` | `暖通工具箱 (227)`）与浅色/深色一键切换。
2. 输入 `/key sk-你的DeepSeek密钥` 回车（密钥仅加密级保存在本机 `%APPDATA%\GeekLabHVAC\deepseek_config.json`，不上传第三方）。
3. 可选输入 `/model deepseek-chat`（DeepSeek-V3 快速绘图，默认）或 `/model deepseek-reasoner`（DeepSeek-R1 深度推理）。
4. 直接在终端输入需求，或在 AutoCAD 命令行输入 `DSDRAW` 接管输入框：
   - 例如：`读取当前机房图纸，新建 18.5×11.5m 制冷机房，布置 2 台 1400kW 离心冷机、3 台端吸泵、DN250 供回总管与 800×400 送风管`
5. 每轮绘图均包裹于单步 AutoCAD `UNDO` 编组中，按一次 `Ctrl+Z` 即可完整撤销。

---

## 四、全版本兼容与快速安装

- **全面兼容**：AutoCAD 2004–2027+、AutoCAD LT 2024+、中望 CAD（ZWCAD）、浩辰 CAD（GstarCAD）、BricsCAD。
- **安装方式 1（推荐）**：下载并完整解压 [Releases v6.0.0](https://github.com/scalibnoca1977-pixel/HVACPro-CAD/releases/latest) 中的插件包，双击运行 `一键安装.bat`，重启 CAD 即可。
- **安装方式 2（免权限/旧版/国产 CAD）**：打开 CAD 图纸后，直接将根目录 `拖入CAD安装.lsp` 拖入绘图区松手即可加载。

---

## 五、本地构建与自动化测试

```bash
# 1. 运行 Go 侧边拖窗 & DeepSeek 双向闭环单元测试 + 联动工作站单元测试
(cd panel && go test -count=1 -v ./...)
(cd studio && go test -count=1 -v ./...)

# 2. 一键构建完整 v6.0.0 发布包（Windows x64/x86 PE、数据库、629 R2000 DXF、28 权威图集、12 真图、6 集实机 CAD 视频、论文级 PDF）
python3 scripts/build_release.py --out ../GeekLab暖通社_CAD智能设计辅助插件

# 3. 运行全套 AutoLISP 语法/编码/菜单/物理算法/629 DXF 审计/发布包资产自动化测试
HVAC_RELEASE_DIR=../GeekLab暖通社_CAD智能设计辅助插件 python3 -m unittest discover -s tests -v
```

---

## 六、开源协议与社区共建

本项目采用 MIT 开源协议发布。欢迎设计院同行、工程技术人员与开源开发者提交 Issue、分享高质量暖通图块或贡献新命令模块，共同建设属于暖通工程师的开源 CAD 工具生态。
