@echo off
title 暖通设计院CAD插件 v3.0.0 - 全版本一键安装程序
echo ====================================================================
echo   暖通设计院CAD插件 v3.0.0 - 全版本一键安装程序
echo   支持: AutoCAD 2004-2027+ / AutoCAD LT 2024+ / 中望CAD / 浩辰CAD
echo   包含: 开机常驻侧边拖窗面板 + 142项CAD命令 + 独立焓湿图工作站 + 463份DXF库
echo ====================================================================
echo.

set "SRC_DIR=%~dp0HVACPro.bundle"
if not exist "%SRC_DIR%\PackageContents.xml" (
    echo [错误] 未找到 HVACPro.bundle 文件夹，请确认完整解压后再运行本程序！
    pause
    exit /b 1
)

set "ACAD_PLUGINS=%APPDATA%\Autodesk\ApplicationPlugins\HVACPro.bundle"
echo [1/3] 正在部署 AutoCAD 2012-2027+ 自动加载插件包...
echo       目标路径: %ACAD_PLUGINS%
if not exist "%APPDATA%\Autodesk\ApplicationPlugins" (
    mkdir "%APPDATA%\Autodesk\ApplicationPlugins"
)
if exist "%ACAD_PLUGINS%" (
    rmdir /s /q "%ACAD_PLUGINS%"
)
xcopy "%SRC_DIR%" "%ACAD_PLUGINS%\" /e /i /y /q >nul
if %errorlevel% neq 0 (
    echo [警告] 复制到 Autodesk ApplicationPlugins 失败，请检查权限。
) else (
    echo       [成功] AutoCAD 2012-2027+ 及 AutoCAD LT 2024+ 重启后将自动加载！
)

echo.
echo [2/3] 正在部署通用副本（适配 AutoCAD 2004-2011 / 中望CAD / 浩辰CAD）...
set "LEGACY_DIR=%APPDATA%\HVACPro"
if exist "%LEGACY_DIR%" rmdir /s /q "%LEGACY_DIR%"
xcopy "%SRC_DIR%" "%LEGACY_DIR%\HVACPro.bundle\" /e /i /y /q >nul
echo       已部署通用副本至: %LEGACY_DIR%\HVACPro.bundle

echo.
echo [3/3] 安装完成！使用说明如下:
echo   1. AutoCAD 2012-2027+ / AutoCAD LT 2024+:
echo      直接重启 CAD 后，插件将自动加载并弹出【常驻侧边拖窗面板】、左侧竖向工具栏与顶部【暖通设计院】菜单！
echo      侧边拖窗可自由拖动、停靠 CAD 左右两侧、折叠收起或切换深浅主题；命令行输入 HVPANEL 可随时唤出。
echo   2. AutoCAD 2004-2011 / 中望CAD / 浩辰CAD:
echo      打开 CAD 后，把本文件夹里的【拖入CAD安装.lsp】拖入绘图区即可完成开机自启与侧边拖窗配置！
echo   3. 可选原生工具选项板 (CTRL+3):
echo      可在 AutoCAD 按 CTRL+3 右键【自定义选项板 -> 输入】导入【暖通设计院CAD插件_工具选项板.xtp】。
echo   4. 独立专业焓湿图与计算工作站:
echo      在 CAD 内输入 HXSTUDIO，或直接双击【启动暖通焓湿图与计算工作站.bat】运行！
echo.
echo 核心快捷键: HVPANEL(侧边拖窗) HV(总览) FD(风管) FDLJ(风管自动连) SG(水管) SGLJ(水管连接)
echo             HXTU(矢量焓湿图) GXBZ(梁底净高) HVBLK(463图库) HVDIAG(一键环境自检)
echo ====================================================================
pause
