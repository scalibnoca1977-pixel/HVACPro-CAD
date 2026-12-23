# 更新日志 (Changelog)

## [1.0.0] - 2026-12-23

### 新增
- 完成全版本通用纯 AutoLISP 架构，零 ActiveX/COM 依赖，支持 AutoCAD 2004-2027+、AutoCAD LT 2024+、中望 CAD、浩辰 CAD 与 BricsCAD。
- 新增纯 ASCII 入口引导器与 UTF-8/GBK 双编码自动识别加载机制，彻底消除新旧 CAD 中文乱码。
- 新增 11 大暖通专业模块、共 75 个施工图绘图与计算命令：
  - 系统配置与导航：`HV`, `HVAC`, `HVSET`, `HVLAY`, `HVMENU`, `HVENC`, `HVRELOAD`
  - 风管系统：`FD`, `FDS`, `FDWT`, `FDST`, `FDBJ`, `FDBW`, `FDLG`, `FDRG`, `FDFW`, `FDJY`, `FDFL`, `FDED`
  - 风口阀门设备：`FK`, `FKJB`, `FVAL`, `FP`, `FJ`, `SBJC`, `PYAN`, `FKLG`
  - 水管采暖多联机：`SG`, `SGLG`, `SVAL`, `SRQ`, `DNPG`, `VRV`, `SGZD`, `SGTG`
  - 工程计算：`FLJS`, `SLJS`, `FHJS`, `HXJS`, `SBJS`
  - 防排烟专项 (GB 51251-2017)：`PYJS`, `JYJS`, `ZRPY`, `FYSC`
  - 专业标注：`FDBZ`, `SGBZ`, `FJBZ`, `FKBZ`, `BGBZ`, `FLJT`, `SBBH`, `BZDQ`
  - 系统原理图：`XTPY`, `XTLRY`, `XTCN`, `XTVRV`
  - 算量材料表与设计说明：`CLFG`, `CLSG`, `CLSB`, `CLTJ`, `SJSM`
  - 管井校核与提资：`GJJC`, `CGJC`, `TZKD`
  - 设计院通用效率工具：`DTCL`, `Z0`, `ZTTH`, `QLTU`, `TCGB`, `TCGD`, `TCKQ`, `TCJD`, `TCCZ`, `WZJS`, `TKCR`
- 新增 11 个原生工程风 DCL 对话框、顶部【暖通设计】下拉菜单与常用工具栏。
- 新增自动化构建脚本 `scripts/build_release.py`、Windows 一键安装/卸载脚本与全套单元测试套件。
