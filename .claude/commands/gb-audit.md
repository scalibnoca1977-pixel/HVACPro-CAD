请对当前暖通 CAD 图纸执行国标强条合规审查与审图定位：$ARGUMENTS

执行步骤：
1. 调用 `mcp__geeklab-cad__cad_scan_drawing` 全面扫描当前图纸图层、文字、设备块与闭合房间。
2. 调用 `mcp__geeklab-cad__cad_run_command` 运行 `STJC` 智能审图与 `WZCT` 废止规范核查。
3. 将扫描结果提交给 `mcp__geeklab-cad__ask_deepseek_expert`，由 DeepSeek 暖通专家库逐项对照 GB 50736 / GB 55015 / GB 51251 / GB 50981 输出整改清单与规范条文依据。
4. 调用 `mcp__geeklab-cad__hvac_generate_proposal` 生成可打印的《暖通施工图审图校核意见书》。
