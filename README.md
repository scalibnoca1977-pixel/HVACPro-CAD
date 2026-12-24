# GeekLab 暖通社 — CAD 智能设计辅助插件 v5.0.0

面向全暖通设计行业（**甲级设计院、机电工程公司、深化设计、施工单位与独立设计师**）的**轻量化、智能化、开源共创型 CAD 辅助设计插件**。

围绕暖通设计师从**接收建筑底图 → 方案设计 → 施工图绘制 → 设计变更对比 → 综合审图定位 → 批量 PDF 出图 → AI 自然语言交互**的完整工作流，全面构建 **十大核心功能模块**、**24 个纯标准 AutoLISP 核心模块 / 222 项独立 CAD 命令（含 `HVAC` 别名共 223 项）**、**防卡死黑白常驻侧边拖窗面板 + AI 助手**、**纯黑白工程风焓湿图与热工计算工作站**、**28 份国际官方原版权威参考图集**、**8 份真实开源 CAD 图纸 6 大端到端实测验证**、**6 集 720P 离线视频教程**，并同步交付 **离线网页版与 26 页 A4 出版级 PDF 专业使用说明书**。

> **GeekLab 暖通社的核心理念**
> 让设计师把时间花在设计本身，让重复性的工作交给程序，让复杂的数据处理交给计算工具，让更多设计经验通过开源协作沉淀下来。

---

## 一、v5.0.0 重大产品级重构亮点

| 维度 | v5.0.0 核心升级与落地成果 |
|---|---|
| **1. 彻底根治拖窗启动卡死** | 针对 Windows 实测反馈的 `HVACDockPanel 未响应` 进行 6 项底层重构：`runtime.LockOSThread()` 锁定 UI 消息线程、静态化全局 `EnumWindows` 回调彻底消除 2000 槽位泄漏、按钮点击改为独立 Goroutine 异步派发（UI 线程 0ms 响应绝不卡顿）、`WM_ENTERSIZEMOVE` 拖动守卫 + 500ms 节流置顶、精确读取 `CreateMutexW` 互斥返回、以及 CAD `CMDACTIVE > 0` 安全加载守卫与 `%APPDATA%\GeekLabHVAC\panel.log` 崩溃日志。 |
| **2. 纯黑白设计院极简工程风** | 全面取消蓝色填充与科技风渐变，将常驻侧边拖窗、焓湿图/压焓图工作站、离线 HTML 说明书、A4 出版级 PDF 说明书、真实 CAD 实测对比图与 6 集离线视频教程统一重构为朴素、耐看、高对比度的纯黑白国标工程视觉体系。 |
| **3. 增补 40 项高频工程命令** | 深度调研天正暖通、鸿业暖通、源泉设计（YQArch）、贱人工具箱及 Express Tools，新增 **22 项工程通用制图命令**（`XJCC`、`WZZJ`、`WZHZ`、`WZXG`、`WZDX`、`WZJX`、`BKCJ`、`BKGM`、`BKJD`、`BKTY`、`FKSX`、`XDDK`、`ZBXB`、`BZLJ`、`TCBF`、`TCYS`、`DXPX`、`PLJD`、`PLFX`、`JHTJ`、`WJJG`、`KJBL`）与 **18 项暖通专业深化命令**（`FGLD`、`FGPX`、`FGBD`、`SGBD`、`SGPJ`、`FGPZ`、`FGYL`、`SGYL`、`FKXH`、`SFJS`、`RSJS`、`JZZB`、`GRHS`、`XFLJ`、`PYFQ`、`FDBH`、`KTSY`、`GCTZ`），总数达 **222 项**。 |
| **4. 28 份国际官方原版参考图集** | 彻底替换早期程序自绘简图，直接收录来自 **ASHRAE、Carrier、UPM、Mollier、Danfoss、DuPont、NIST、McGill AirFlow** 的 **28 份官方出版级 PDF / SVG 原件**（约 26 MB），涵盖 0–3000m 多海拔黑白公制焓湿图、制冷剂压焓图与风管水力工程设计手册。 |
| **5. 真实开源 CAD 图纸 6 大实测** | 从 GitHub 获取 **8 份真实开源建筑与暖通 `.dxf` 图纸**，直接运行本插件真实 AutoLISP 模块完成 6 大端到端实测，全套实测前/后黑白对比图、实测原始 `.dxf` 与 3 份实测导出 CSV 均随发布包附赠并写入说明书。 |
| **6. 6 集 720P 离线视频 + PDF 手册** | 制作 **6 集 1280×720 H.264 离线黑白工程风视频教程**（完整内嵌至离线网页说明书，支持无网直播），同步交付 **26 页 A4 正式出版级 `使用说明书_专业完整版.pdf`**。 |

---

## 二、十大核心功能模块总览（222 项独立命令）

| 序号 | 模块名称 | 命令数 | 核心高频代表命令 |
|---:|---|---:|---|
| 01 | **建筑底图处理** | 21 | `DTQL` 一键清理、`DTCL` 灰显锁定、`DTDB` 新旧底图智能对比、`DTTH` 替换底图、`XRFX` 外参修复、`JHTJ` 实体诊断、`PLJD` 顶点抽稀 |
| 02 | **CAD 高效绘图工具** | 40 | `FD` 贴墙双线风管、`SG` 多管并行、`PLDQ` 批量对齐、`PLPJ` 等距排列、`XDDK` 交叉打断、`DXPX` 批量偏移、`WJJG` 查重叠线、`KJBL` 克隆视口 |
| 03 | **智能文字与标注** | 24 | `BHCP` 左到右上到下重编号、`BHJC` 重漏检查、`WZCT` 错字废止规范、`WZZJ` 加前后缀、`WZHZ` 加框画圆、`SZQH` 数字求和、`ZBXB` 坐标标注 |
| 04 | **智能图块与共享图库** | 16 | `BKSS` 图块搜索、`BKGL` 四级共享图库、`BKTJ` 数量统计、`BKTH` 批量替换、`BKCJ/BKGM/BKJD/BKTY` 裁剪改名基点统一、`FKSX` 区域布风口 |
| 05 | **房间识别与面积统计** | 10 | `FJSB` 房间边界识别与 GB 50736 负荷表、`MJLE` 封闭面积统计、`FHJS` 冷热负荷估算、`XFLJ` 新风换气次数、`DTBH` 多图数据合并 |
| 06 | **CAD 与 Excel 双向联动** | 12 | `WZDC` 带句柄 HANDLE 导出 CSV、`EXGX` 按句柄原位回写 CAD、`EXCY` 图表差异校核、`BGEX/EXBG` 表格互转、`SBBG/CLBG` 设备材料表 |
| 07 | **暖通专业计算工具** | 59 | `FGYL` 风管最不利环路、`SGYL` 水泵扬程环路、`FGPZ` 管综碰撞检测、`FGLD` 穿墙留洞、`PYFQ` 防排烟分区、`FKXH` 风口选型、`GCTZ` 提资汇总、`HXSTUDIO` 焓湿图工作站 |
| 08 | **智能图纸校核** | 15 | `STJC` 全图 11 项综合审图、`STDW` 问题编号定位、`SBHD` 平面与设备表核对、`CDWZ` 重叠文字检查、`TKJC` 图框完整性检查 |
| 09 | **批量打印与出图** | 13 | `PLDY` 自动识框批量打 PDF、`TZML` 图纸目录自动生成、`TKXG` 图签批量修改、`PLCF` 批量拆分 DWG、`PDFHB` PDF 合并 |
| 10 | **AI Agent 智能设计助手** | 12 | `HVAI` 自然语言驱动 40+ 场景、`HVPANEL` 黑白常驻侧边拖窗、`HV/HVAC` 原生 DCL 面板、`HVSET` 全局比例、`HVLAY` 国标图层、`HVDIAG` 环境体检 |

---

## 三、真实开源 CAD 图纸 6 大实测摘要

全部 8 份测试图纸原件与插件实测导出 CSV 均随包保存在 `实测CAD图纸样本/` 目录，高清实测前后对比图见 `assets/test_showcase/` 与说明书第 4 章：

| 案例 | 真实开源 CAD 图纸 | 实测命令 | 实测关键验证结果 |
|---|---|---|---|
| **CASE-01** | `GrandMall_M100_GF.dxf`（292 实体） | `DTCL` + `XJCC` + `FGPZ` | 建筑墙窗一键灰显、精准累加 7 个系统总长（送风 `311.4 m` / 冷冻供水 `289.1 m`）、自动检出风/水管平面交叉碰撞 **12 处** |
| **CASE-02** | `GrandMall_M100_GF` vs `M101_L1` | `DTDB` | 调用真实 AutoLISP `hvac:diff-compare-sigs` 几何指纹引擎：识别未变 `101` 条、新增 `67` 条、已删 `35` 条 |
| **CASE-03** | `floorplan.dxf`（1.09 MB / 967 实体） | `JHTJ` + `DTQL` + `PLJD` | 一键清理无用家具/标注 `361` 项（**减负 37.3%**）、多段线抽稀无损压缩顶点 |
| **CASE-04** | `apartment.dxf`（12m×8m 公制户型） | `FJSB` + `MJLE` + `FHJS` | 射线法 100% 精准贴合内墙识别 3 间房，总净面积 `86.93 m²`、估算总冷 `11.70 kW` / 总热 `7.25 kW` 并导出 CSV |
| **CASE-05** | `CN_DWG_99DDCF.dxf` + `equipment.dxf` | `WZDC` + `BHCP` + `BHJC` + `WZCT` | 导出 `99` 条中文图纸文字含 HANDLE、精准识别 `U01/U02/U03` 设备号、检出重/漏编号与 `3` 项错字/废止规范 |
| **CASE-06** | `ConduitCAD` 风/水系统原理图 | `FGYL` + `SGYL` + `FGLD` + `FKXH` | 风管环路总阻 `182.0 Pa`（推荐风机 `209 Pa`）、水系统 `142.8 kPa`（推荐扬程 `16.0 m`）、1000×500 保温留洞 `1250×750 mm` |

---

## 四、全版本兼容与快速安装

- **全面兼容**：AutoCAD 2004–2027+、AutoCAD LT 2024+、中望 CAD（ZWCAD）、浩辰 CAD（GstarCAD）、BricsCAD。
- **安装方式 1（推荐）**：下载并完整解压 [Releases v5.0.0](https://github.com/scalibnoca1977-pixel/HVACPro-CAD/releases/latest) 中的插件包，双击运行 `一键安装.bat`，重启 CAD 即可。
- **安装方式 2（免权限/旧版/国产 CAD）**：打开 CAD 图纸后，直接将根目录 `拖入CAD安装.lsp` 拖入绘图区松手即可加载。

---

## 五、本地构建与自动化测试

```bash
# 1. 运行 Go 侧边拖窗 & 焓湿图工作站单元测试
(cd panel && go test -count=1 -v ./...)
(cd studio && go test -count=1 -v ./...)

# 2. 一键构建完整发布包（含 Windows x64/x86 PE、数据库、463 DXF、28 权威图集、6 集 MP4、HTML+PDF 说明书）
python3 scripts/build_release.py --out ../GeekLab暖通社_CAD智能设计辅助插件

# 3. 运行全套 AutoLISP 语法/编码/菜单/物理算法/AI 路由/发布包资产自动化测试
HVAC_RELEASE_DIR=../GeekLab暖通社_CAD智能设计辅助插件 python3 -m unittest discover -s tests -v
```

---

## 六、开源协议与社区共建

本项目采用 MIT 开源协议发布。欢迎设计院同行、工程技术人员与开源开发者提交 Issue、分享高质量暖通图块或贡献新命令模块，共同建设属于暖通工程师的开源 CAD 工具生态。
