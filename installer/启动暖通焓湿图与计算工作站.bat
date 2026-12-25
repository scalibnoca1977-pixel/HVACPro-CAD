@echo off
title GeekLab 暖通社 v6.1 (Apple HIG) - 暖通焓湿图与专业工程计算桌面工作站
setlocal

set "BASE=%~dp0HVACPro.bundle\Contents\studio"
if not exist "%BASE%" set "BASE=%~dp0"

if "%PROCESSOR_ARCHITECTURE%"=="AMD64" (
    set "EXE=%BASE%\HVACPro_Studio_x64.exe"
) else if defined PROCESSOR_ARCHITEW6432 (
    set "EXE=%BASE%\HVACPro_Studio_x64.exe"
) else (
    set "EXE=%BASE%\HVACPro_Studio_x86.exe"
)

if not exist "%EXE%" (
    echo [错误] 未找到工作站程序: %EXE%
    pause
    exit /b 1
)

echo 正在启动 GeekLab 暖通社 v6.1 (Apple HIG) 专业暖通焓湿图与工程计算桌面工作站...
echo 启动后将自动在默认浏览器打开本地交互界面，关闭本窗口即可安全退出。
echo.
"%EXE%"
