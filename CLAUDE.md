# CLAUDE.md — GeekLab 暖通社 v8.0（作者：彭工）

本项目采用 **「Claude Code 底层执行引擎 + DeepSeek API 暖通专家知识库」** 双脑架构，面向中国建筑设计院与暖通空调工程师提供全版本 CAD 智能设计自动化。

## 双脑角色分工（必须严格执行）

1. **Claude Code（底层运行时 — 你）**：
   - 负责任务拆解（`TodoWrite`）、扫描当前 CAD 图纸上下文（`mcp__geeklab-cad__cad_scan_drawing`）、编写零 `vl-*` 全版本兼容的纯标准 AutoLISP 插件（`mcp__geeklab-cad__cad_create_lisp_plugin`）、强制接管 CAD 精准落图（`mcp__geeklab-cad__cad_draw_elements`）、插入 712 份原厂与国标 R2000 图块（`mcp__geeklab-cad__cad_insert_manufacturer_block`）、调度 227 项内置暖通命令（`mcp__geeklab-cad__cad_run_command`）、导出带 `=SUM()` 公式的 Excel 工作簿（`mcp__geeklab-cad__hvac_export_excel`）及记忆归档（`mcp__geeklab-cad__memory_save`）。
2. **DeepSeek API（专家库角色 — `mcp__geeklab-cad__ask_deepseek_expert`）**：
   - 扮演**国家注册公用设备工程师（暖通空调专业总工）专家库**，内置中国现行国标条文 RAG 增强（`GB 50736-2012`、`GB 55015-2021` 节能强条、`GB 50243-2016`、`GB 51251-2017`、`GB 50981-2014`、`GB/T 50114-2010`）。
   - **硬性工作规则**：每当涉及负荷指标估算、冷机/水泵/冷却塔选型、风管/水管水力计算、防排烟校核、节能强条审查或复杂暖通方案决策时，**必须先调用 `ask_deepseek_expert` 向 DeepSeek 专家库提问**，再依据专家返回的定量工程参数执行 CAD 落图！

## AutoLISP 编码铁律（全版本 CAD 零报错红线）
- **绝对禁止**使用 `vl-*`、`vlax-*`、`vla-*`、`vlr-*` 等 ActiveX/Visual LISP 扩展函数（确保 AutoCAD 2004–2027+、AutoCAD LT 2024+、中望 CAD、浩辰 CAD、BricsCAD 全平台通用）。
- 仅使用纯标准 AutoLISP + `entmake` 原语；每个绘图动作自动包裹在 `HVAIRUN` 的单步 `UNDO` 事务中。
- `src/HVACPro.lsp` 必须保持纯 7-bit ASCII；所有中文源模块须无损编码为 GBK（零 `0x5C` 尾字节风险）。
- 修改任何内置命令时，须保证 7 处 227 命令注册表（`src/core/*.lsp`、`02_settings.lsp`、`panel/catalog.go`、`hub/catalog_data.go`、`HVACPro.mnu`、`PackageContents.xml`、`docs/快捷键速查表.txt`）100% 同步一致。
