@echo off
title GeekLab 暖通社 v6.1 (Apple HIG) - 常驻侧边拖窗面板与 AI 助手
setlocal

set "BASE=%~dp0HVACPro.bundle\Contents\panel"
if not exist "%BASE%" set "BASE=%APPDATA%\Autodesk\ApplicationPlugins\HVACPro.bundle\Contents\panel"
if not exist "%BASE%" set "BASE=%APPDATA%\HVACPro\HVACPro.bundle\Contents\panel"

if "%PROCESSOR_ARCHITECTURE%"=="AMD64" (
    set "EXE=%BASE%\HVACDockPanel_x64.exe"
) else if defined PROCESSOR_ARCHITEW6432 (
    set "EXE=%BASE%\HVACDockPanel_x64.exe"
) else (
    set "EXE=%BASE%\HVACDockPanel_x86.exe"
)

if not exist "%EXE%" (
    echo [错误] 未找到侧边拖窗面板程序: %EXE%
    echo 请先解压完整插件包或运行【一键安装.bat】。
    pause
    exit /b 1
)

start "" "%EXE%" --manual
