# 即截 Windows 版 1.1.0

[下载 Windows 安装程序](../downloads/JieTu-Windows-Setup.exe?raw=true) · 适用于 Windows 10、11 桌面系统，使用系统自带的 .NET Framework 4.x。

1. 双击 `JieTu-Windows-Setup.exe`，按中文向导安装，可取消创建桌面快捷方式。安装到当前用户的 `%LOCALAPPDATA%\Programs\JieTu`，无需管理员权限。
2. 安装完成后运行即截，或从开始菜单启动。在任务栏通知区域（可能在隐藏图标中）双击即截图标，或按 **Ctrl + Alt + A** 截图。右键图标可更改快捷键或退出。升级前请先退出旧版。
3. 拖动框选后可标注矩形、椭圆、箭头、画笔、文字和马赛克。Enter 或 Ctrl+C 复制，Ctrl+S 保存透明圆角 PNG，Ctrl+Z 撤销，Esc 取消。
4. 右键托盘图标 → 设置 → 卸载即截。也可从 Windows 设置 → 应用中卸载。两种入口都由 JieTu.exe 处理，确认后自动退出，删除主程序、快捷键配置、桌面和开始菜单快捷方式、卸载注册信息以及空的应用目录。保留用户图片和其他文件。

安装包尚未签名，Windows 可能提示未知发布者。可用 PowerShell 的 `Get-FileHash .\JieTu-Windows-Setup.exe` 核对仓库中的 SHA-256。

## 构建和验证

在 macOS 上安装 Mono 和 NSIS（`brew install mono makensis`），从仓库根目录执行 `./windows/build.sh`。应用位于 `windows/build/JieTu.exe`，安装程序位于 `downloads/`。运行截图功能无需 Mono。卸载时由 Windows 自带的 PowerShell 在主程序退出后清理文件，清理脚本嵌入主程序，无需单独安装卸载工具。原 .cmd 和 .ps1 仅用于旧版。

在未安装即截的 Windows 测试账户中，用 PowerShell 运行 `windows\smoke-test.ps1` 检查静默安装、启动和卸载，按提示确认卸载。交互式框选、快捷键、标注及多显示器需另行手测。
