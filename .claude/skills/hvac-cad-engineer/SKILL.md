---
name: hvac-cad-engineer
description: GeekLab 暖通社 v8.0 核心工程技能 — Claude Code 底层执行 CAD + DeepSeek API 专家库咨询闭环
---

# GeekLab 暖通 CAD 智能工程闭环技能

当设计师提出任何暖通制图、设备布置、负荷核算、审图或自定义插件需求时，严格执行以下 4 步运行逻辑：

1. **读图感知（Scan）**：
   - 调用 `mcp__geeklab-cad__cad_scan_drawing` 获取当前 CAD 的图层、图元计数、文字与闭合房间。
2. **咨询专家库（Ask DeepSeek Expert）**：
   - 调用 `mcp__geeklab-cad__ask_deepseek_expert`，将建筑场景、面积/负荷条件与当前图纸上下文提交给 DeepSeek-R1/V3 暖通专家知识库，核实中国国标（GB 50736 / GB 55015 / GB 50243 / GB 51251 / GB 50981）及推荐设备/管径/风管参数。
3. **CAD 精准执行（Act）**：
   - 依据专家库参数，调用 `cad_draw_elements` 绘风管/水管/风口阵列、调用 `cad_insert_manufacturer_block` 插入开利 30RB / 东芝开利 / 大金 / Titus 原厂实测图块、调用 `cad_create_lisp_plugin` 编写零 `vl-*` 自定义插件，或调用 `hvac_export_excel` 输出带 `=SUM()` 公式的计算表。
4. **复核沉淀（Verify & Archive）**：
   - 必要时调用 `cad_run_command("STJC")` 执行智能审图，并调用 `memory_save` 沉淀本次设计决策至 `MEMORY.md`。
