# 暖通设计院CAD插件 (v3.0.0)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![AutoCAD Compatibility](https://img.shields.io/badge/CAD-AutoCAD%202004--2027%2B%20%7C%20LT%202024%2B%20%7C%20ZWCAD%20%7C%20GstarCAD-brightgreen.svg)]()
[![Commands](https://img.shields.io/badge/CAD%20Commands-142-orange.svg)]()
[![Side Panel](https://img.shields.io/badge/UI-%E5%BC%80%E6%9C%BA%E5%B8%B8%E9%A9%BB%E4%BE%A7%E8%BE%B9%E6%8B%96%E7%AA%97-0284c7.svg)]()

**暖通设计院CAD插件** 是一套面向中国建筑设计院暖通空调（HVAC）工程师的开源全专业 CAD 插件与离线工程计算套件。坚持**简洁、干净、实用工程风**，打开 CAD 即自动常驻**可拖拽停靠侧边拖窗面板**、左侧竖向工具栏与顶部【暖通设计院】菜单；零 ActiveX/COM/ARX 版本绑定，全面兼容 **AutoCAD 2004–2027+、AutoCAD LT 2024+、中望 CAD、浩辰 CAD、BricsCAD** 及 UTF-8 / GBK 双编码环境。

---

## v3.0.0 核心升级亮点

1. **开机常驻侧边拖窗面板（全 CAD 平台通用）**：
   - 打开 CAD 后自动弹出并吸附停靠在绘图窗口左/右侧边缘（纯 Go + Win32 原生 GUI，2.2 MB 零依赖无黑框，支持 64 位与 32 位 Windows）。
   - 支持**自由拖拽、边缘自动吸附（左靠/右靠/浮窗）、一键折叠为 30px 侧边条、置顶切换、深浅色工程主题、12 项置顶高频快捷键、14 大类 142 项折叠手风琴分组、中英文/拼音实时搜索**。
   - 点击按钮通过 `WM_COPYDATA` 直通 AutoCAD 命令行，并内置防中文输入法误吞的 `SendInput` Unicode 回退通道（兼容 LT / 中望 / 浩辰 / BricsCAD）；CAD 最小化自动隐藏、关闭自动退出，布局状态自动记忆。
   - 同步提供 **CAD 原生左侧竖向工具栏**（`HVACPro.mnu`）与 **AutoCAD 原生 `CTRL+3` 工具选项板**（`暖通设计院CAD插件_工具选项板.xtp`）三重常驻入口。
2. **全线核心绘图与编辑命令实战级重构（+5 项高频新命令）**：
   - 新增 **`HVPANEL`**（唤出侧边拖窗）、**`HVAUTO`**（开关开机自启拖窗）、**`HVDIAG`**（一键环境/图库/358城数据自检）、**`FDLJ`**（风管 L 型弯头/T 型三通自动连接）、**`SGLJ`**（水管正交/45° 支干管自动连接）、**`GXBZ`**（梁底与管线吊顶净高验算标注）。
   - **风管系统 (`FD` / `FDED` / `FDBW` / `FDS`)**：新增左/中/右贴墙对齐、`Undo` 连续绘制、`FDED` 修改规格/系统自动重绘双线管壁、`FDBW` 支持圆弧弯头保温及局部/全部清除。
   - **多段折线对齐与交叉遮断 (`FVAL` / `SVAL` / `FKLG` / `SGZD`)**：全部升级为真实最近管段投影算法，彻底修复折线管仅认第一段角度的缺陷；`SGZD` 完整支持 `LINE` 与 `LWPOLYLINE` 交叉遮断并保留线宽与 XDATA 属性。
   - **地暖回字形盘管 (`DNPG`)**：数学重写螺旋盘管生成器，经 8 种长宽比房型严格校验 **100% 正交、零自交**。
   - **标注/底图/图块实战修复**：`BGBZ` 支持同时升降独立标高与管线标签内嵌 `H+3.20`；`BZDQ` 对齐不再破坏 `MTEXT` 旋转矢量；`DTCL` 深度置灰图层、强改色实体及建筑图块内部；`HVBLK` 改用 `_.-INSERT` + 关闭捕捉避免新版本弹块面板漂移；`HXCITY` 接入全部 358 城双编码气象库；`BLTZ` / `TCGL` 全面底层 `entmod` 化消除捕捉偏移与当前层弹窗。

---

## 核心能力一览 (v3.0.0)

| 能力维度 | 规格指标 | 核心亮点 |
| :--- | :--- | :--- |
| **开机常驻侧边拖窗面板** | **Win32 原生 GUI (`x64`/`x86`) + 原生工具栏 + `.xtp`** | 打开 CAD 自动常驻停靠，支持拖拽、折叠、深浅主题、142 项命令实时搜索与一键直达 |
| **纯 AutoLISP CAD 核心引擎** | **18 模块 · 142 项独立命令 · 18 个 DCL 面板** | 覆盖风管、风口阀门、水管采暖多联机、水力计算、防排烟 (GB 51251)、洁净室 (GB 50073)、机电抗震 (GB 50981)、声学 (ISO NR)、建筑热工 (GB 50176)、系统图、材料表 CSV 与 25 项设计院通用效率工具 |
| **专业焓湿图双引擎** | **CAD 矢量引擎 + 独立桌面工作站 (Go)** | ASHRAE Hyland-Wexler 真实气体方程、**国标 135° 斜角 $i$-$d$ 图** & **ASHRAE 正交 $t$-$d$ 图**、0~5000m 海拔修正、全部 **12 种空气处理过程**、实时光标 15 物性读数、一键导出 AutoCAD 矢量 DXF / PNG / CSV |
| **10 种制冷剂压焓图 ($\lg P$-$h$)** | **NIST 标定物性 + 单级压缩循环计算** | 支持 R410A / R32 / R134a / R407C / R22 / R290 / R717 / R744 / R1234yf / R1233zd(E) 交互循环与 COP/压比/排气温度核算 |
| **463 份 AutoCAD 标准 DXF 图库** | **413 图块 + 40 详图 + 10 多海拔焓湿图** | CAD 内输入 `HVBLK` 分类检索一键插入，兼容 AutoCAD 2004–2027+ 及国产 CAD |
| **离线暖通工程数据库** | **SQLite + CSV + 双编码 358 城库 (50,000+ 行)** | 全国 **358 城市** GB 50736 气象参数（CAD 内 `HXCITY` 可直接全量检索）、17,184 条逐时工况、25,760 条多海拔焓湿查算表、2,198 条设备选型库、1,012 条热工材料、347 条局阻系数、222 条国标强条 |
| **300+ DPI 工程级打印图册** | **46 张 A3 高清 PNG 挂图与详图集** | 16 张 0~4500m 焓湿图、10 张制冷剂压焓图、10 张规范/水力/声学/地暖挂图、10 册 40 套施工大样图集 |

---

## 快速构建与测试

### 环境要求
- Python 3.10+（需 `Pillow` 用于渲染 300 DPI 参考图册：`pip install pillow`）
- Go 1.22+（用于交叉编译 Windows x64/x86 侧边拖窗面板与独立桌面工作站）

### 一键运行全量测试
```bash
# 1. Go 侧边拖窗面板单元测试 (目录完整性、检索、停靠几何与持久化)
cd panel && go test -v ./... && cd ..

# 2. Go 焓湿图工作站单元测试 (Hyland-Wexler、12 过程、制冷剂、水力与 DXF 导出)
cd studio && go test -v ./... && cd ..

# 3. AutoLISP 语法、双编码安全、DCL/MNU/XTP/XML/侧边栏一致性与物理几何单元测试
python3 -m unittest discover -s tests -v
```

### 一键构建完整发布包 (`暖通设计院CAD插件/`)
```bash
python3 scripts/build_release.py --out ../暖通设计院CAD插件
```

---

## 仓库目录结构

```text
HVACPro_GitHub_Repo/
├── panel/                         # Go 1.24 原生 Windows 常驻侧边拖窗面板 (零依赖 Win32 GUI)
│   ├── catalog.go                 # 14 大类 142 项命令目录、12 项置顶快捷键与关键词搜索
│   ├── state.go                   # 停靠几何算法 (左靠/右靠/浮窗/折叠) 与 JSON 状态持久化
│   ├── cad_bridge_windows.go      # 多平台 CAD 窗口识别 + WM_COPYDATA / SendInput 命令通道
│   ├── ui_windows.go              # 双缓冲无闪烁自定义工程风拖窗界面 (深浅主题/手风琴/滚动)
│   └── panel_test.go              # 侧边拖窗面板单元测试
├── src/
│   ├── HVACPro.lsp                # 纯 7-bit ASCII 全版本引导器 (双编码分流 + 自动菜单 + 自启拖窗)
│   ├── Install_HVACPro.lsp        # 纯 7-bit ASCII 拖入式零配置安装器
│   ├── core/                      # 18 个纯标准 AutoLISP 核心业务模块 (00_compat ~ 17_cad_pro_tools)
│   ├── ui/hvacpro.dcl             # 18 个简洁工程风原生 CAD DCL 对话框
│   ├── menu/HVACPro.mnu           # 顶部【暖通设计院】下拉菜单 + 左侧常驻竖向工具栏
│   ├── menu/HVACDesignInstitute.xtp # AutoCAD 原生 CTRL+3 工具选项板 XML
│   └── bundle/PackageContents.xml # AutoCAD 2012-2027+ 标准 .bundle 清单 (143 命令注册)
├── studio/                        # Go 1.24 独立桌面焓湿图与工程计算工作站源码
├── scripts/
│   ├── build_release.py           # 一键构建完整 v3.0.0 发布包 (双编码 + 双 Go 程序 + 图库 + 数据库 + 图册)
│   ├── generate_database.py       # 离线 SQLite + CSV + JSON + 双编码 358 城库生成器
│   ├── generate_dxf_library.py    # 463 份 AutoCAD DXF 图块/详图/多海拔焓湿图生成器
│   └── generate_charts.py         # 46 张 300+ DPI A3 工程挂图与详图集渲染器
├── installer/                     # Windows 一键安装 / 卸载 / 侧边拖窗启动 / 工作站启动脚本
├── docs/                          # 完整使用说明书、142 项快捷键速查表、调研清单、适配架构说明
└── tests/                         # Python AutoLISP 解释器与全量自动化测试套件 (30 项用例)
```

---

## 文档导航
- [完整使用说明书](docs/使用说明书.md)
- [142 项 CAD 命令快捷键速查表](docs/快捷键速查表.txt)
- [深度调研报告与功能清单](docs/调研报告与功能清单.md)
- [全版本 CAD 适配与开发架构说明](docs/开发与适配架构说明.md)
- [版本变更日志](CHANGELOG.md)

## License
MIT License — 详见 [LICENSE](LICENSE)。
