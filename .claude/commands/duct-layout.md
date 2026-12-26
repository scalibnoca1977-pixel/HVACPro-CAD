请按 GeekLab 暖通社 v8.0 双脑闭环完成风管与末端风口 CAD 布置：$ARGUMENTS

执行步骤：
1. 调用 `mcp__geeklab-cad__cad_scan_drawing` 识别当前建筑平面闭合房间与尺寸。
2. 调用 `mcp__geeklab-cad__ask_deepseek_expert` 向 DeepSeek 专家库核算单位面积送风量、GB 50243 风管风速限值、矩形风管截面 B×H 与散流器/Titus VAV 喉口尺寸。
3. 调用 `mcp__geeklab-cad__cad_draw_elements` 绘制双线主/支风管及散流器阵列（单步 UNDO 可撤销），必要时调用 `cad_insert_manufacturer_block` 插入 Titus VAV 原厂图块。
4. 调用 `mcp__geeklab-cad__memory_save` 归档布置方案。
