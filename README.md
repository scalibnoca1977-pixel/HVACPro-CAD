# HVACPro — 建筑设计院暖通空调全专业 CAD 插件与焓湿图工作站 (v2.0.0)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![AutoCAD Compatibility](https://img.shields.io/badge/CAD-AutoCAD%202004--2027%2B%20%7C%20LT%202024%2B%20%7C%20ZWCAD%20%7C%20GstarCAD-brightgreen.svg)]()
[![Commands](https://img.shields.io/badge/CAD%20Commands-137-orange.svg)]()
[![Psychrometric Engine](https://img.shields.io/badge/Psychrometrics-ASHRAE%20Hyland--Wexler%20%2B%20GB%20135%C2%B0%20i--d-0284c7.svg)]()

**HVACPro** 是一套面向中国建筑设计院暖通空调（HVAC）工程师的开源全专业 CAD 插件与离线工程计算套件。坚持**简洁、干净、实用工程风**，零 ActiveX/COM/ARX 绑定，自动适配 **AutoCAD 2004–2027+、AutoCAD LT 2024+、中望 CAD、浩辰 CAD、BricsCAD** 及 UTF-8 / GBK 双编码环境。

---

## 核心能力一览 (v2.0.0)

| 能力维度 | 规格指标 | 核心亮点 |
| :--- | :--- | :--- |
| **纯 AutoLISP CAD 核心引擎** | **18 模块 · 137 项命令 · 18 个 DCL 面板** | 覆盖风管、风口阀门、水管采暖、多联机、水力计算、防排烟 (GB 51251)、洁净室 (GB 50073)、机电抗震 (GB 50981)、声学 (ISO NR)、建筑热工 (GB 50176)、系统图、材料表 CSV 与 25 项设计院通用效率工具 |
| **世界级焓湿图双引擎** | **CAD 矢量引擎 + 原生桌面工作站 (Go)** | 对标 **HDPsyChart / CYTSoft / Daikin**：ASHRAE Hyland-Wexler 真实气体方程、**国标 135° 斜角 $i$-$d$ 图** & **ASHRAE 正交 $t$-$d$ 图**、0~5000m 海拔修正、全部 **12 种空气处理过程**、实时光标 15 物性读数、一键导出 AutoCAD 矢量 DXF / PNG / CSV |
| **10 种制冷剂压焓图 ($\lg P$-$h$)** | **NIST 标定物性 + 单级压缩循环计算** | 支持 R410A / R32 / R134a / R407C / R22 / R290 / R717 / R744 / R1234yf / R1233zd(E) 交互循环与 COP/压比/排气温度核算 |
| **463 份 AutoCAD 标准 DXF 图库** | **413 图块 + 40 详图 + 10 多海拔焓湿图** | CAD 内输入 `HVBLK` 分类检索一键插入，兼容 AutoCAD 2004–2027+ 及国产 CAD |
| **离线暖通工程数据库** | **SQLite + 7 份 CSV + JSON (50,000+ 行)** | 全国 **358 城市** GB 50736 气象参数、17,184 条逐时工况、25,760 条多海拔焓湿查算表、2,198 条设备选型库、1,012 条热工材料、347 条局阻系数、222 条国标强条 |
| **300+ DPI 工程级打印图册** | **46 张 A3 高清 PNG 挂图与详图集** | 16 张 0~4500m 焓湿图、10 张制冷剂压焓图、10 张规范/水力/声学/地暖挂图、10 册 40 套施工大样图集 |

---

## 快速构建与测试

### 环境要求
- Python 3.10+（需 `Pillow` 用于渲染 300 DPI 参考图册：`pip install pillow`）
- Go 1.22+（用于交叉编译 Windows x64/x86 独立桌面工作站 `HVACPro Studio`）

### 一键运行全量测试
```bash
# 1. AutoLISP 语法、双编码安全、DCL/MNU/XML 校验与暖通物理单元测试
python3 -m unittest discover -s tests -v

# 2. Go 焓湿图 Hyland-Wexler、12 过程、制冷剂、水力与 DXF 导出单元测试
cd studio && go test -v ./...
```

### 一键构建完整发布包 (`HVACPro_CAD_Plugin/`)
```bash
python3 scripts/build_release.py --out ../HVACPro_CAD_Plugin
```

---

## 仓库目录结构

```text
HVACPro_GitHub_Repo/
├── src/
│   ├── HVACPro.lsp                # 纯 ASCII 全版本自适应引导器 (UTF-8 / GBK 自动分流)
│   ├── Install_HVACPro.lsp        # 纯 ASCII 拖入式零配置安装器
│   ├── core/                      # 18 个纯标准 AutoLISP 核心业务模块 (00_compat ~ 17_cad_pro_tools)
│   ├── ui/hvacpro.dcl             # 18 个简洁工程风原生 CAD DCL 对话框
│   ├── menu/HVACPro.mnu           # 经典顶部【暖通设计】下拉菜单与快捷工具栏
│   └── bundle/PackageContents.xml # AutoCAD 2012-2027+ 标准 .bundle 清单 (137 命令)
├── studio/                        # Go 1.24 原生桌面焓湿图与工程计算工作站源码
│   ├── main.go                    # 嵌入式零依赖本地服务与跨平台浏览器启动器
│   ├── psychro.go                 # ASHRAE Hyland-Wexler 真实气体与 12 种空气处理过程引擎
│   ├── refrigerants.go            # 10 种制冷剂 NIST 标定物性与蒸气压缩循环求解器
│   ├── hydraulics.go              # 风管/水管多支路平衡与 GB 50176 热工验算
│   ├── dxf_export.go              # 纯 Go AutoCAD R2000 矢量 DXF 焓湿图与过程导出器
│   ├── psychro_test.go            # Go 单元测试套件
│   └── static/                    # 嵌入前端 Canvas 工作台与全国 358 城 JSON 气象库
├── scripts/
│   ├── build_release.py           # 一键构建完整发布包 (双编码 + 交叉编译 + 图库 + 数据库 + 图册)
│   ├── generate_database.py       # 离线 SQLite + CSV + JSON 工程数据库生成器
│   ├── generate_dxf_library.py    # 463 份 AutoCAD DXF 图块/详图/多海拔焓湿图生成器
│   └── generate_charts.py         # 46 张 300+ DPI A3 工程挂图与详图集渲染器
├── installer/                     # Windows 一键安装 / 卸载 / Studio 启动批处理脚本
├── docs/                          # 深度调研报告、完整使用说明书、137 项快捷键速查表、架构文档
└── tests/                         # Python AutoLISP 解释器与全量自动化测试套件
```

---

## 文档导航
- [完整使用说明书](docs/使用说明书.md)
- [137 项 CAD 命令快捷键速查表](docs/快捷键速查表.txt)
- [深度调研报告与功能清单](docs/调研报告与功能清单.md)
- [全版本 CAD 适配与开发架构说明](docs/开发与适配架构说明.md)
- [版本变更日志](CHANGELOG.md)

## License
MIT License — 详见 [LICENSE](LICENSE)。
