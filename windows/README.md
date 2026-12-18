# Grab Windows 版 1.1.2 图文教程

[下载安装程序](../downloads/Grab-Windows-Setup.exe?raw=true) · [查看全部实测原图](screenshots/1.1.0/) · [返回项目首页](../README.md)

适用于 Windows 10 和 Windows 11 桌面系统，使用系统自带的 .NET Framework。软件已更名为 Grab。旧版截图中仍显示「即截」。下图来自 1.1.0 的 Windows Server 2025 测试桌面，任务栏和系统提示可能与你的电脑略有不同。

## 1. 安装和启动

1. 下载并双击 **Grab-Windows-Setup.exe**。如果已安装旧版，先右键任务栏通知区域的 Grab 图标，选择「退出 Grab」（旧版为「退出即截」）。
2. 点击「下一步」，按需勾选「创建桌面快捷方式」，再点「安装」。程序安装到当前用户的 `%LOCALAPPDATA%\Programs\JieTu`，无需管理员权限。
3. 保持勾选「运行 Grab」，点击「完成」。以后可以从开始菜单或桌面快捷方式启动。

| 选择组件 | 完成安装 |
| --- | --- |
| ![选择是否创建桌面快捷方式](screenshots/1.1.0/02-components.png) | ![勾选运行 Grab 后点击完成](screenshots/1.1.0/03-install.png) |

启动后 Grab 常驻任务栏通知区域。如果没有看到图标，点击时钟旁的向上箭头查看隐藏图标。

> 安装包尚未签名，Windows 可能提示未知发布者。可在下载目录打开 PowerShell，运行 `Get-FileHash .\Grab-Windows-Setup.exe`，与[仓库里的 SHA-256](../downloads/Grab-Windows-Setup.exe.sha256) 核对。

## 2. 截图、标注和保存

1. 把鼠标移到要截图的显示器上，按 **Ctrl + Alt + A**。也可以双击任务栏通知区域的 Grab 图标。
2. 按住鼠标左键拖动，松开后蓝框内就是截图内容。需要重新框选时，点击「重选」。
3. 在工具栏选择矩形、椭圆、箭头、画笔、文字或马赛克。在选区内拖动画图，添加文字时点击放置位置并输入文字。

![蓝色选区及下方的标注、保存和复制工具栏](screenshots/1.1.0/06-selection.png)

| 想做什么 | 操作 |
| --- | --- |
| 复制并粘贴到聊天窗口 | 按 **Enter** 或 **Ctrl + C**，切换到聊天窗口后按 **Ctrl + V** |
| 保存透明圆角 PNG | 按 **Ctrl + S**，选择保存位置 |
| 撤销上一次标注 | 按 **Ctrl + Z** |
| 取消本次截图 | 按 **Esc** 或点击「取消」 |

下图是从剪贴板读取的实际结果，尺寸为 658 × 394 像素。选区蓝框和工具栏不会出现在截图里。

![实际复制到剪贴板的截图](screenshots/1.1.0/07-clipboard.png)

## 3. 修改快捷键或退出

右键任务栏通知区域的 Grab 图标，打开「设置」。按下包含 **Ctrl** 或 **Alt** 的新组合键，再点「保存」。如果提示快捷键被占用，请换一个组合。保存后，下次启动仍会使用新快捷键。

![设置窗口上方显示当前快捷键，右下角提供卸载按钮](screenshots/1.1.0/08-settings.png)

只想暂时关闭程序时，右键托盘图标选择「退出 Grab」。快捷键设置会保留。

## 4. 卸载 Grab

右键托盘图标 → **设置 → 卸载 Grab**。也可以在 Windows「设置 → 应用」中找到 Grab 并选择卸载。两个入口均由主程序 `Grab.exe` 处理，安装目录中没有独立的 `Uninstall.exe`。

| 确认是否卸载 | 清理完成 |
| --- | --- |
| ![点击是继续，否取消](screenshots/1.1.0/09-confirm.png) | ![程序提示卸载完成](screenshots/1.1.0/10-removed.png) |

- 选择「否」可取消。确认后，Grab 自动退出，调用系统自带的 Windows PowerShell 清理程序文件、快捷键设置、桌面和开始菜单快捷方式、卸载注册信息及空目录。
- **已保存的截图和其他个人文件会保留。** 若安装目录中有个人文件，该目录也会保留。

## 测试与构建

[实测报告](screenshots/1.1.0/report.txt)记录了安装、框选复制、取消卸载、确认卸载及保留用户图片的验证结果。[全部 11 张原图](screenshots/1.1.0/)中，第 04 张为测试机的系统提示，第 05 张为资源管理器加载画面。

若更换应用图标，更新 `assets/JieTu.png` 后在仓库根目录执行 `swift DrawIcon.swift windows/JieTu.ico`。

在 macOS 安装 Mono 和 NSIS（`brew install mono makensis`），从仓库根目录运行 `./windows/build.sh`。主程序输出到 `windows/build/Grab.exe`，安装包和校验文件输出到 `downloads/`。可在未安装 Grab 的 Windows 测试账户中运行 `windows\smoke-test.ps1`，按提示确认卸载。
