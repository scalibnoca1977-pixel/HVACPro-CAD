# HVACPro — 建筑设计院暖通空调全版本 CAD 插件

[![CI](https://github.com/hvacpro/HVACPro-CAD/actions/workflows/ci.yml/badge.svg)](https://github.com/hvacpro/HVACPro-CAD/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

面向中国建筑设计院暖通空调专业工程师的轻量、实用、全版本兼容 CAD 施工图辅助设计与计算插件。汇总并整合天正暖通、鸿业暖通、浩辰暖通、董师傅设计助手及源泉建筑等成熟工具的高频核心功能，共包含 **11 大功能模块、75 个专业命令**。

---

## 核心特性

- **全版本 CAD 兼容**：纯标准 AutoLISP + 原生 DCL + 经典 MNU 菜单 + Autodesk `.bundle`，零 ObjectARX / .NET / ActiveX 依赖，通用于 **AutoCAD 2004 ~ 2027+**（32/64位）、**AutoCAD LT 2024+**、**中望 CAD (ZWCAD)**、**浩辰 CAD (GstarCAD)** 与 **BricsCAD**。
- **UTF-8 / GBK 自动识别零乱码**：入口引导器为 100% 纯 ASCII，启动时依据 `LISPSYS` 自动加载对应编码模块，彻底解决新旧版本 CAD 中文命令行与对话框乱码问题。
- **原生图元无代理对象**：全部风管、水管、风口、阀门、设备均使用标准 CAD 直线/多段线/圆弧/文字生成，发图给建筑、结构、审图单位无需安装任何插件即可原样打开；同时附加 `HVACPRO` XDATA 工程属性，实现智能标注与一键材料统计。
- **严格依据现行中国国家标准**：内置 `GB/T 50114-2010`（暖通制图与图层）、`GB 50243-2016`（风管模数与表 4.2.3-1 钢板厚度）、`GB 50736-2012`（冷热负荷与换气指标）、`GB 51251-2017` & `20K607`（机械排烟、加压送风、自然排烟与 30m 保护半径强条校核）。
- **界面简洁干练**：无冗余花哨样式，提供分类导航面板（`HV`）、顶部【暖通设计】下拉菜单、快捷工具栏及短命令别名（`FD`/`SG`/`FK`/`FLJS`/`PYJS` 等）。

---

## 功能模块一览（75 个命令）

| 模块 | 代表命令 | 核心覆盖内容 |
| :--- | :--- | :--- |
| **1. 系统配置与标准** | `HV`, `HVSET`, `HVLAY`, `HVMENU`, `HVENC` | 分类总览面板、比例与字高联动设置、一键 27 个国标图层、菜单加载、编码切换 |
| **2. 风管系统 (12)** | `FD`, `FDS`, `FDWT`, `FDST`, `FDBJ`, `FDBW`, `FDLG`, `FDRG`, `FDFW`, `FDJY`, `FDFL`, `FDED` | 双线矩形/圆风管自动圆弧弯头、单转双、三通四通、大小头/天圆地方、保温层、立风管、软风管、绕梁翻弯、静压箱、法兰分节、风管属性刷 |
| **3. 风口与设备 (8)** | `FK`, `FKJB`, `FVAL`, `FP`, `FJ`, `SBJC`, `PYAN`, `FKLG` | 9 种国标风口、房间矩形均布、70/280℃防火阀与风阀、风机盘管按冷量选型连风口、AHU/风机/水泵/冷机图库、设备基础、排烟手动按钮、风口连支管 |
| **4. 水管/采暖/VRV (8)** | `SG`, `SGLG`, `SVAL`, `SRQ`, `DNPG`, `VRV`, `SGZD`, `SGTG` | 单/双/三管并行绘制、立管递增编号、9 种水阀、散热器选片沿窗布置、回字形/蛇形地暖盘管(超120m预警)、多联机冷媒管与分歧管、管线交叉遮挡打断、穿墙套管/预留洞 |
| **5. 专业计算 (5)** | `FLJS`, `SLJS`, `FHJS`, `HXJS`, `SBJS` | 风管水力与国标选型、水管水力与管径选型、19类房间冷热负荷/新风估算(支持拾取闭合面积)、湿空气焓湿图与处理过程、水泵/风机/膨胀水箱选型 |
| **6. 防排烟专项 (4)** | `PYJS`, `JYJS`, `ZRPY`, `FYSC` | GB 51251-2017 机械排烟与 Vmax 校核、机械加压送风与表 3.4.2 查表、自然排烟开窗折算、30m 保护半径核查与 20K607 强条自检表 |
| **7. 专业标注 (8)** | `FDBZ`, `SGBZ`, `FJBZ`, `FKBZ`, `BGBZ`, `FLJT`, `SBBH`, `BZDQ` | 风管/水管/风口自动读属性引注、管道坡度箭头、房间批量通风标注、标高符号与批量升降标高、流向箭头、自动递增编号、文字一键对齐整理 |
| **8. 系统原理图 (4)** | `XTPY`, `XTLRY`, `XTCN`, `XTVRV` | 防排烟竖向立管系统图、1~4 台冷机冷热源原理图、采暖/空调水立管展开图、多联机竖向系统原理图 |
| **9. 算量与说明 (5)** | `CLFG`, `CLSG`, `CLSB`, `CLTJ`, `SJSM` | 风管展开面积与 GB 50243 钢板厚度统计(+CSV)、水管长度统计(+CSV)、设备阀件材料表(+CSV)、通用线长面积按层统计、国标施工图设计说明 |
| **10. 管井与提资 (3)** | `GJJC`, `CGJC`, `TZKD` | 多楼层管井轴网对齐与风井风速校核、重管重线检测高亮与清理、结构预留洞口与套管提资汇总表(+CSV) |
| **11. 通用效率工具 (11)** | `DTCL`, `Z0`, `ZTTH`, `QLTU`, `TCGB`~`TCCZ`, `WZJS`, `TKCR` | 建筑底图一键变淡灰锁定、全图 Z 轴归零、字体批量替换修乱码、深度清图、图层开关孤立冻结、图面数字求和/乘除、国标 A0~A3 图框与图纸目录 |

完整调研与命令明细请参阅 [docs/调研报告与功能清单.md](docs/调研报告与功能清单.md) 与 [docs/使用说明书.md](docs/使用说明书.md)。

---

## 快速安装与打包

### 直接使用（普通设计师）
运行构建脚本或下载发布目录 `HVACPro_CAD_Plugin/`：
1. **AutoCAD 2012 ~ 2027+ / LT 2024+**：双击 `一键安装.bat`，重启 CAD 后输入 `HV`（输入 `HVMENU` 加载顶部下拉菜单）。
2. **AutoCAD 2004 ~ 2011 / 中望 CAD / 浩辰 CAD**：直接将 `拖入CAD安装.lsp` 拖入 CAD 绘图区即可。

### 从源码构建与运行测试（开发者）
```bash
# 1. 运行全部自动化单元测试 (语法/兼容性/DCL/MNU/XML/GBK编码/暖通国标计算实测)
python3 -m unittest discover -s tests -v

# 2. 生成可直接用于 CAD 的双编码发布包 (输出至 ../HVACPro_CAD_Plugin)
python3 scripts/build_release.py
```

---

## 仓库目录结构

```text
HVACPro_GitHub_Repo/
├── src/
│   ├── HVACPro.lsp                # 纯 ASCII 全版本自适应入口引导器
│   ├── Install_HVACPro.lsp        # 纯 ASCII 拖入即用安装器
│   ├── core/                      # 13 个模块化核心 AutoLISP 源码 (UTF-8 单一真理源)
│   ├── ui/hvacpro.dcl             # 11 个原生 CAD 工程风对话框
│   ├── menu/HVACPro.mnu           # 顶部下拉菜单与常用工具栏
│   └── bundle/PackageContents.xml # Autodesk ApplicationPlugins 自动加载清单
├── installer/                     # Windows 一键安装 / 卸载脚本
├── scripts/build_release.py       # UTF-8/GBK 双编码构建与安全校验打包脚本
├── tests/                         # 自动化测试套件 (含 Python AutoLISP 求值器与国标算例测试)
├── docs/                          # 调研报告、完整使用说明书、快捷键速查表、开发架构文档
├── .github/                       # GitHub Actions CI 工作流与 Issue 模板
├── CHANGELOG.md
├── CONTRIBUTING.md
└── LICENSE
```

## 开源协议

本项目基于 [MIT License](LICENSE) 开源发布，欢迎建筑设计院暖通同行自由使用、二次开发与提交 PR。
