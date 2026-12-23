# 贡献指南 (Contributing)

欢迎暖通空调设计师与 CAD 二次开发者共同完善 **HVACPro**。为保证所有 CAD 版本（AutoCAD 2004 ~ 2027+、AutoCAD LT 2024+、中望 CAD、浩辰 CAD）的长期稳定兼容，提交代码时请遵守以下规范：

1. **纯标准 AutoLISP 原则**
   - 禁止在 `src/` 中引入 `vl-load-com`、`vlax-*`、`vla-*`、`vlr-*`、`vl-sort`、`vl-position`、`vl-remove-if` 等非通用函数；通用辅助请统一封装在 `src/core/00_compat.lsp`。
   - 禁止编写嵌套 `defun`，所有 DCL 回调函数必须定义为顶层 `hvac:*` 函数。
   - 入口文件 `src/HVACPro.lsp` 与 `src/Install_HVACPro.lsp` 必须保持 100% 纯 7-bit ASCII。

2. **GBK 无损编码安全原则**
   - 源码统一以 UTF-8 保存，但所有中文字符串与工程符号必须可无损编码为 CP936 (GBK)，避免使用 `²`、`³` 或 Emoji（统一使用 `m2`、`m3/h`、`%%c`、`℃`）。

3. **提交前必跑检查**
   ```bash
   python3 -m unittest discover -s tests -v
   python3 scripts/build_release.py --out /tmp/hvacpro_release_check
   ```
   确保 100% 测试通过后再提交 Pull Request。
