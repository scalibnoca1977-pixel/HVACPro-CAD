# 参与 GeekLab 暖通社开源共创 (CONTRIBUTING)

欢迎加入 **GeekLab 暖通社**！

> **GeekLab 暖通社的核心理念**
> 让设计师把时间花在设计本身，让重复性的工作交给程序，让复杂的数据处理交给计算工具，让更多设计经验通过开源协作沉淀下来。

无论您是一线暖通设计师、深化工程师、施工技术人员、设备厂家技术支持，还是熟悉 AutoLISP / Go / Python 的开发者，都可以以自己最擅长的方式参与共建。

---

## 一、四种参与共创的方式

### 1. 提出真实工作痛点与功能需求（设计师）
- 在 GitHub Issues 提交您在日常画图、算量、审图、出图中最耗时的痛点场景（附简要操作步骤或截图）。
- 为其他设计师提出的优质需求点 👍 投票，高票需求将优先进入下一个迭代里程碑。

### 2. 分享标准化图块、安装大样与设备资料（设计师 / 厂家）
- 插件内置四级共享图库目录（运行 `BKGL` 一键管理）：
  - `library/user_blocks/personal/` — 个人常用图块
  - `library/user_blocks/enterprise/` — 设计院/企业标准图库
  - `library/user_blocks/community/` — **GeekLab 社区共享图库（欢迎 PR 投稿！）**
  - `library/user_blocks/vendors/` — **设备厂家标准 CAD 图块与选型资料库（欢迎厂家投稿！）**
- 投稿规范：
  - 图块格式采用纯 ASCII **DXF R12 (AC1009)** 或通用低版本 DWG/DXF，确保 AutoCAD 2004–2027+、中望、浩辰均可无损打开。
  - 插入基点置于几何中心或接管口基准点，图层归入 `0` 层（颜色/线型 `ByBlock` 或 `ByLayer`），单位 `mm`。
  - 投稿者需确认对该图块或节点大样拥有合法分享权。

### 3. 贡献 AutoLISP 命令模块或 AI 工具能力（开发者）
为保证全版本 CAD（含旧版 ANSI AutoCAD、AutoCAD LT 2024+、中望 CAD、浩辰 CAD、BricsCAD）100% 稳定运行，所有 AutoLISP 代码必须严格遵守以下红线（由 CI 自动化测试强制门禁）：

1. **纯标准 AutoLISP 铁律**：
   - 禁止使用任何 `vl-*`、`vlax-*`、`vla-*`、`vlr-*`（含 `vl-princ-to-string`）ActiveX/Visual LISP 扩展函数。
   - 禁止嵌套 `defun`（会导致中望/浩辰作用域异常）。
   - 善用 `src/core/00_compat.lsp` 提供的纯标准兼容库（如 `hvac:str-pos`、`hvac:str-ipos`、`hvac:str-replace`、`hvac:poly-centroid`、`hvac:pt-in-poly-p`、`hvac:parse-csv-line`、`hvac:move-ent-delta` 等）。
2. **双编码零乱码铁律**：
   - 入口加载器 `src/HVACPro.lsp` 与 `src/Install_HVACPro.lsp` 必须保持 **100% 纯 7-bit ASCII**。
   - 全部中文 `.lsp` / `.dcl` / `.mnu` / `.bat` 文件必须通过 **GBK (CP936) 无损往返校验**，且不得出现含 `0x5C`（反斜杠）尾字节的生僻汉字（避免旧版 ANSI CAD 字符串转义截断）。
3. **批量修改安全红线**：
   - 凡涉及批量修改图纸的命令（重编号、Excel 回写、改图签、批量替换、AI 指令执行），必须：
     - 使用 `(hvac:begin-cmd)` / `(hvac:end-cmd)` 包裹 CAD `UNDO` 事务与系统变量保护；
     - 在真正修改前给出变更摘要预览并经用户确认；
     - 避免修改 `MTEXT` 的 DXF 组码 `11`（文字方向矢量）。
4. **全链路注册一致性**：
   - 新增 `c:XXXX` 命令后，同步更新以下 5 处注册表（CI 将校验 100% 一致）：
     - `src/core/02_settings.lsp`（`*hvac-cmd-catalog*` 十大模块目录）
     - `panel/catalog.go`（侧边常驻拖窗十大模块目录，若需 AI 路由同步更新 `panel/ai_agent.go` 与 `21_audit_plot_calc_ai.lsp`）
     - `src/bundle/PackageContents.xml`
     - `src/menu/HVACPro.mnu`
     - `docs/快捷键速查表.txt`

### 4. 协助实机测试与缺陷反馈（全行业用户）
- 在您的真实 Windows CAD 环境（如 AutoCAD 2014/2018/2021/2024/2026、中望 CAD、浩辰 CAD）运行 `HVDIAG` 并反馈测试结果、截图或复现步骤。

---

## 二、本地开发与自动化验证流程

```bash
# 1. 运行 Go 常驻侧边拖窗与 AI Agent 单元测试
cd panel && go test -count=1 -v ./...

# 2. 运行 Go 桌面工作站单元测试
cd ../studio && go test -count=1 -v ./...

# 3. 运行全套 AutoLISP 语法/纯度/编码/物理计算/几何/AI 路由单元测试
cd .. && python3 -m unittest discover -s tests -v

# 4. 构建完整发布包（加 --skip-charts 可跳过 46 张 300DPI 图册加速本地验证）
python3 scripts/build_release.py --out ../GeekLab暖通社_CAD智能设计辅助插件 --skip-charts
```

提交 Pull Request 前，请确保以上全部测试 100% 通过。感谢您为暖通行业开源生态贡献力量！
