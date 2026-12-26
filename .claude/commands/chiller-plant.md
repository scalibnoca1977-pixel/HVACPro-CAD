请按 GeekLab 暖通社 v8.0 双脑闭环设计制冷机房：$ARGUMENTS

执行步骤：
1. 调用 `mcp__geeklab-cad__cad_scan_drawing` 读取当前 CAD 图纸范围与图层。
2. 调用 `mcp__geeklab-cad__ask_deepseek_expert` 向 DeepSeek 暖通专家库核实冷负荷、冷机台数配比、GB 55015 COP 强条、冷冻/冷却水流量及经济管径。
3. 调用 `mcp__geeklab-cad__cad_insert_manufacturer_block` 插入开利 30RB 或国标离心冷机、水泵、冷却塔图块，并调用 `mcp__geeklab-cad__cad_draw_elements` 绘制供回水总管与标注。
4. 调用 `mcp__geeklab-cad__hvac_export_excel` 生成带 `=SUM()` 公式的机房设备选型表，并调用 `mcp__geeklab-cad__memory_save` 归档。
