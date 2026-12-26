; ============================================================================
; GeekLab 暖通社 CAD智能设计辅助插件 v8.0.0 — Windows 独立安装包 (NSIS Unicode)
; 作者: 彭工 (Kairos · 广东广州 · GeekLab 暖通社)
; 核心架构: Claude Code 底层执行引擎 (CLI + MCP JSON-RPC 2.0 + Messages API)
;           × DeepSeek API 暖通专家知识库（供 Claude Code 随时提问）
; 功能:
;   1. 免管理员权限安装至 %LOCALAPPDATA%\GeekLabHVAC（适配设计院受限内网电脑）
;   2. 自动部署标准 Autodesk HVACPro.bundle 至 %APPDATA%\Autodesk\ApplicationPlugins
;   3. 部署 CLAUDE.md / .mcp.json / .claude/skills 与 GeekLab_HVAC_Hub_x64.exe (--mcp-server)
;   4. 创建桌面与开始菜单快捷方式，安装完毕一键启动 Claude Code 宽屏桌面中心
; ============================================================================

Unicode True
SetCompressor /solid lzma
SetCompressorDictSize 32

!include "MUI2.nsh"
!include "x64.nsh"

!ifndef RELEASE_DIR
  !define RELEASE_DIR "..\..\GeekLab暖通社_CAD智能设计辅助插件"
!endif
!ifndef OUT_EXE
  !define OUT_EXE "..\..\GeekLab_HVAC_v8.0.0_Setup.exe"
!endif

!define APP_NAME      "GeekLab 暖通社 CAD智能设计辅助插件"
!define APP_SHORT     "GeekLab 暖通社 v8.0"
!define APP_VERSION   "8.0.0"
!define APP_PUBLISHER "彭工 (Kairos) · GeekLab 暖通社"
!define APP_URL       "https://github.com/scalibnoca1977-pixel/HVACPro-CAD"
!define UNINST_KEY    "Software\Microsoft\Windows\CurrentVersion\Uninstall\GeekLabHVAC"

Name "${APP_NAME} v${APP_VERSION}"
OutFile "${OUT_EXE}"
InstallDir "$LOCALAPPDATA\GeekLabHVAC"
InstallDirRegKey HKCU "${UNINST_KEY}" "InstallLocation"
RequestExecutionLevel user
ShowInstDetails show
ShowUnInstDetails show

; ---- Modern UI 2 Configuration ----
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "欢迎安装 ${APP_NAME} v${APP_VERSION}"
!define MUI_WELCOMEPAGE_TEXT "作者：彭工 (Kairos · 广东广州 · GeekLab 暖通社)$\r$\n$\r$\n本安装包将自动为您部署 v8.0 双脑协同架构：$\r$\n• Claude Code 底层执行引擎（CLI + 标准 JSON-RPC 2.0 MCP 服务器 + Messages API + CLAUDE.md/.claude 技能规范），以 TodoWrite 规划→读图→问专家→落图完整逻辑自动操作 CAD$\r$\n• DeepSeek API 暖通专家知识库（DeepSeek-R1/V3 + 内置中国暖通国标库 + 官网一键充值向导），专供 Claude Code 提问国标强条与选型校核$\r$\n• 全版本 CAD 自动扫描与一键启动器（AutoCAD 2004-2027+ / LT / 中望 / 浩辰 / BricsCAD）、227 项十大模块命令与 712 份原厂及国标零错 R2000 图库$\r$\n$\r$\n无需管理员权限，点击「下一步」即可快速完成安装。"
!define MUI_FINISHPAGE_TITLE "GeekLab 暖通社 v${APP_VERSION} 安装完成"
!define MUI_FINISHPAGE_TEXT "已自动完成 Autodesk 插件包挂载、Claude Code MCP 工作区部署与桌面快捷方式创建。$\r$\n$\r$\n推荐保持下方勾选，立即打开 Claude Code 宽屏桌面中心扫描您电脑中的全部 CAD 并一键启动！如需交流或反馈，可在中心【作者与反馈】页面扫码添加彭工微信。"
!define MUI_FINISHPAGE_RUN
!define MUI_FINISHPAGE_RUN_TEXT "立即启动 GeekLab 暖通社 v8.0 Claude Code 桌面中心（扫描本机 CAD）"
!define MUI_FINISHPAGE_RUN_FUNCTION "LaunchGeekLabHub"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "SimpChinese"

VIProductVersion "8.0.0.0"
VIAddVersionKey /LANG=${LANG_SIMPCHINESE} "ProductName" "${APP_NAME}"
VIAddVersionKey /LANG=${LANG_SIMPCHINESE} "CompanyName" "${APP_PUBLISHER}"
VIAddVersionKey /LANG=${LANG_SIMPCHINESE} "FileDescription" "GeekLab 暖通社 v8.0 Claude Code 底层 × DeepSeek 专家库 CAD 安装程序"
VIAddVersionKey /LANG=${LANG_SIMPCHINESE} "FileVersion" "8.0.0.0"
VIAddVersionKey /LANG=${LANG_SIMPCHINESE} "ProductVersion" "8.0.0.0"
VIAddVersionKey /LANG=${LANG_SIMPCHINESE} "LegalCopyright" "Copyright (C) 2026 Peng Gong · GeekLab 暖通社 (MIT)"

Var HUB_EXE

Section "GeekLab 暖通社核心系统 (必选)" SecMain
  SectionIn RO
  SetOutPath "$INSTDIR"
  DetailPrint "正在释放 GeekLab 暖通社 v8.0 Claude Code 底层引擎、712 份原厂图库与 MCP 配置..."
  File /r "${RELEASE_DIR}/*"

  ; 自动挂载标准 Autodesk ApplicationPlugins 插件包（免手工 APPLOAD）
  DetailPrint "正在同步 Autodesk ApplicationPlugins 自动加载包..."
  CreateDirectory "$APPDATA\Autodesk\ApplicationPlugins\HVACPro.bundle"
  CopyFiles /SILENT "$INSTDIR\HVACPro.bundle\*" "$APPDATA\Autodesk\ApplicationPlugins\HVACPro.bundle"

  ; 依据系统位数选取 64位/32位 Claude Code 桌面中心
  ${If} ${RunningX64}
    StrCpy $HUB_EXE "$INSTDIR\HVACPro.bundle\Contents\hub\GeekLab_HVAC_Hub_x64.exe"
  ${Else}
    StrCpy $HUB_EXE "$INSTDIR\HVACPro.bundle\Contents\hub\GeekLab_HVAC_Hub_x86.exe"
  ${EndIf}

  ; 清理旧版桌面快捷方式并创建 v8.0 快捷方式
  Delete "$DESKTOP\GeekLab 暖通社 v7.0 (Hermes AI).lnk"
  CreateShortCut "$DESKTOP\GeekLab 暖通社 v8.0 (Claude Code).lnk" "$HUB_EXE" "" "$HUB_EXE" 0

  ; 开始菜单快捷方式
  CreateDirectory "$SMPROGRAMS\GeekLab 暖通社"
  CreateShortCut "$SMPROGRAMS\GeekLab 暖通社\GeekLab 暖通社 v8.0 (Claude Code 桌面中心).lnk" "$HUB_EXE" "" "$HUB_EXE" 0
  CreateShortCut "$SMPROGRAMS\GeekLab 暖通社\离线使用说明书 (Apple HIG).lnk" "$INSTDIR\使用说明书_离线网页版.html"
  CreateShortCut "$SMPROGRAMS\GeekLab 暖通社\论文级 PDF 使用说明书.lnk" "$INSTDIR\使用说明书_专业完整版.pdf"
  CreateShortCut "$SMPROGRAMS\GeekLab 暖通社\作者彭工微信二维码.lnk" "$INSTDIR\作者彭工微信二维码.jpg"
  CreateShortCut "$SMPROGRAMS\GeekLab 暖通社\卸载 GeekLab 暖通社.lnk" "$INSTDIR\Uninstall.exe"

  ; 卸载程序与控制面板注册表项 (HKCU)
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayName" "${APP_NAME} v${APP_VERSION}"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayVersion" "${APP_VERSION}"
  WriteRegStr HKCU "${UNINST_KEY}" "Publisher" "${APP_PUBLISHER}"
  WriteRegStr HKCU "${UNINST_KEY}" "URLInfoAbout" "${APP_URL}"
  WriteRegStr HKCU "${UNINST_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINST_KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegDWORD HKCU "${UNINST_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINST_KEY}" "NoRepair" 1
SectionEnd

Function LaunchGeekLabHub
  ${If} ${RunningX64}
    Exec '"$INSTDIR\HVACPro.bundle\Contents\hub\GeekLab_HVAC_Hub_x64.exe"'
  ${Else}
    Exec '"$INSTDIR\HVACPro.bundle\Contents\hub\GeekLab_HVAC_Hub_x86.exe"'
  ${EndIf}
FunctionEnd

Section "Uninstall"
  DetailPrint "正在卸载 GeekLab 暖通社 v8.0 与自动加载插件包..."
  Delete "$DESKTOP\GeekLab 暖通社 v8.0 (Claude Code).lnk"
  Delete "$DESKTOP\GeekLab 暖通社 v7.0 (Hermes AI).lnk"
  RMDir /r "$SMPROGRAMS\GeekLab 暖通社"
  RMDir /r "$APPDATA\Autodesk\ApplicationPlugins\HVACPro.bundle"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKCU "${UNINST_KEY}"
SectionEnd
