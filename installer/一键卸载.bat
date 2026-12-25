@echo off
title GeekLab 暖通社 CAD智能设计辅助插件 v6.1.0 - 一键卸载程序
echo ====================================================================
echo   GeekLab 暖通社 CAD智能设计辅助插件 v6.1.0 - 一键卸载程序
echo ====================================================================
echo.

taskkill /f /im HVACDockPanel_x64.exe >nul 2>&1
taskkill /f /im HVACDockPanel_x86.exe >nul 2>&1

set "ACAD_PLUGINS=%APPDATA%\Autodesk\ApplicationPlugins\HVACPro.bundle"
set "LEGACY_DIR=%APPDATA%\HVACPro"
set "PANEL_CFG1=%APPDATA%\GeekLabHVAC"
set "PANEL_CFG2=%APPDATA%\HVACDesignInstitute"

for %%D in ("%ACAD_PLUGINS%" "%LEGACY_DIR%" "%PANEL_CFG1%" "%PANEL_CFG2%") do (
    if exist %%D (
        rmdir /s /q %%D
        echo [已删除] %%~D
    ) else (
        echo [跳过] 未检测到 %%~D
    )
)

echo.
echo 如您曾在旧版 AutoCAD / 中望CAD / 浩辰CAD 中通过拖入安装写入过 acaddoc.lsp，
echo 可打开对应 Support 目录下的 acaddoc.lsp 删除含 HVACPro.lsp 的一行。
echo 如需卸载顶部菜单与工具栏，请在 CAD 命令行输入 MENUUNLOAD 卸载 HVACPRO 菜单组。
echo.
echo 卸载已完成！
pause
