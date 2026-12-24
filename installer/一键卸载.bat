@echo off
title 暖通设计院CAD插件 v3.0.0 - 一键卸载程序
echo ====================================================================
echo   暖通设计院CAD插件 v3.0.0 - 一键卸载程序
echo ====================================================================
echo.

taskkill /f /im HVACDockPanel_x64.exe >nul 2>&1
taskkill /f /im HVACDockPanel_x86.exe >nul 2>&1

set "ACAD_PLUGINS=%APPDATA%\Autodesk\ApplicationPlugins\HVACPro.bundle"
set "LEGACY_DIR=%APPDATA%\HVACPro"
set "PANEL_CFG=%APPDATA%\HVACDesignInstitute"

if exist "%ACAD_PLUGINS%" (
    rmdir /s /q "%ACAD_PLUGINS%"
    echo [已删除] %ACAD_PLUGINS%
) else (
    echo [跳过] 未检测到 %ACAD_PLUGINS%
)

if exist "%LEGACY_DIR%" (
    rmdir /s /q "%LEGACY_DIR%"
    echo [已删除] %LEGACY_DIR%
) else (
    echo [跳过] 未检测到 %LEGACY_DIR%
)

if exist "%PANEL_CFG%" (
    rmdir /s /q "%PANEL_CFG%"
    echo [已删除] %PANEL_CFG%
) else (
    echo [跳过] 未检测到 %PANEL_CFG%
)

echo.
echo 如您曾在旧版 AutoCAD / 中望CAD / 浩辰CAD 中通过拖入安装写入过 acaddoc.lsp，
echo 可打开对应 Support 目录下的 acaddoc.lsp 删除含 HVACPro.lsp 的一行。
echo 如需卸载顶部菜单与工具栏，请在 CAD 命令行输入 MENUUNLOAD 卸载 HVACPRO 菜单组。
echo.
echo 卸载已完成！
pause
