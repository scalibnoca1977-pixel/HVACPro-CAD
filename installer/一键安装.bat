@echo off
title GeekLab 暖通社 CAD智能设计辅助插件 v8.0.0 (作者: 彭工) - 全版本一键安装程序
echo ====================================================================
echo   GeekLab 暖通社 CAD智能设计辅助插件 v8.0.0 (作者: 彭工) - 全版本一键安装程序
echo   支持: AutoCAD 2004-2027+ / AutoCAD LT 2024+ / 中望CAD / 浩辰CAD
echo   包含: 十大核心模块227项命令 + Apple HIG 浅/深色侧边拖窗 + Claude Code海马斯AI中心 + 712原厂与国标零错图库 + 联动工作站
echo ====================================================================
echo.

set "SRC_DIR=%~dp0HVACPro.bundle"
if not exist "%SRC_DIR%\PackageContents.xml" (
    echo [错误] 未找到 HVACPro.bundle 文件夹，请确认完整解压后再运行本程序！
    pause
    exit /b 1
)

taskkill /f /im HVACDockPanel_x64.exe >nul 2>&1
taskkill /f /im HVACDockPanel_x86.exe >nul 2>&1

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
echo      重启 CAD 后自动加载【常驻侧边拖窗面板】、左侧工具栏与顶部【GeekLab暖通社】菜单！
echo      推荐直接双击根目录【启动GeekLab暖通社_Claude Code桌面中心.exe】扫描本机CAD并按3步向导配置DeepSeek！
echo   2. AutoCAD 2004-2011 / 中望CAD / 浩辰CAD:
echo      打开 CAD 后将本目录里的【拖入CAD安装.lsp】拖入绘图区即可完成配置！
echo   3. 可选原生工具选项板 (CTRL+3):
echo      在 AutoCAD 按 CTRL+3 右键【自定义选项板 -> 输入】导入【GeekLab暖通社_工具选项板.xtp】。
echo   4. 独立专业焓湿图与计算工作站:
echo      在 CAD 输入 HXSTUDIO，或直接双击【启动暖通焓湿图与计算工作站.bat】！
echo.
echo 十大核心入口: DSDRAW(DeepSeek画图) HVBLK(712原厂与国标零错图库) DTDB(底图对比) FJSB(房间面积) EXGX(Excel联动)
echo               STJC(智能审图) PLDY(批量PDF) BHCP(编号重排) HVDIAG(环境自检)
echo ====================================================================
pause
