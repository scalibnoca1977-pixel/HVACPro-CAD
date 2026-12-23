@echo off
title HVACPro 暖通设计工具箱 - 一键卸载程序
echo ====================================================================
echo   HVACPro 暖通设计工具箱 v1.0.0 - 一键卸载程序
echo ====================================================================
echo.

set "ACAD_PLUGINS=%APPDATA%\Autodesk\ApplicationPlugins\HVACPro.bundle"
set "LEGACY_DIR=%APPDATA%\HVACPro"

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

echo.
echo 如您曾在旧版 AutoCAD / 中望CAD / 浩辰CAD 中通过拖入安装写入过 acaddoc.lsp，
echo 可打开对应 Support 目录下的 acaddoc.lsp 删除含 HVACPro.lsp 的一行。
echo 如需卸载顶部菜单，请在 CAD 命令行输入 MENUUNLOAD 卸载 HVACPRO 菜单组。
echo.
echo 卸载已完成！
pause
