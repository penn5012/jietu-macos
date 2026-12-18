<img src="assets/JieTu.png" alt="Grab 应用图标" width="96">

# Grab

原名「即截」，支持 macOS 和 Windows 的截图与标注工具。

## Windows 版 1.1.2

[下载安装程序](downloads/Grab-Windows-Setup.exe?raw=true) · [查看图文教程](windows/README.md) · [实测截图与报告](windows/screenshots/1.1.0/)

按 **Ctrl + Alt + A**，拖动框选，按 **Enter** 复制或 **Ctrl + S** 保存。右键任务栏通知区域的 Grab 图标，选择「设置」即可修改快捷键或卸载 Grab。

[![Windows 版框选与标注工具栏](windows/screenshots/1.1.0/06-selection.png)](windows/README.md)

## macOS 版 0.4.8

独立的 macOS 菜单栏截图工具。需要 macOS 14 或更高版本，适用于 Apple 芯片和 Intel Mac。

### 使用

1. 解压 Grab 应用，移入「应用程序」后双击打开。菜单栏会出现剪刀图标。
2. 按 Fn + F1，或选择菜单栏里的「区域截图」。Fn + F1 适用于顶排默认调节亮度的 Mac 键盘。如果已开启「将 F1、F2 等键用作标准功能键」，请关闭该选项以使用 Fn + F1。
3. 首次截图时，按提示授予屏幕录制权限。也可手动在「系统设置 → 隐私与安全性 → 屏幕与系统音频录制」中启用 Grab，再重新打开应用。
4. 在鼠标所在的显示器上拖动框选。拖动蓝色边框或四角可调整大小，退出标注工具后可拖动选区内部来移动选区。用选区旁的工具栏画矩形、椭圆、箭头、自由线条，添加文字，区域马赛克，或识别中文和英文。再次点击当前标注工具可退出该工具。
5. 回车或 ⌘C 复制截图，⌘S 保存 PNG，⌘Z 撤销标注，Esc 取消。保存和复制的 PNG 都有透明圆角。点击「重选」可重新框选。

从菜单栏选择「快捷键设置…」，按下新组合，再点击「保存」。功能键可单独使用，其他键需搭配 ⌥、⌃ 或 ⌘⇧。仅搭配 ⌘ 的字母快捷键留给 macOS 和其他应用。自定义设置会在重启后保留，也可以点击「恢复默认」。

截图和文字识别在本机执行。当前版本支持单屏区域截图。滚动长截图、录屏和跨显示器选区尚未实现。

### 源码构建

安装 Apple Command Line Tools 后运行 `./build.sh`。默认输出到 `build/Grab.app`，也可传入完整的 .app 路径。构建产物采用本地临时签名。

运行 `build/Grab.app/Contents/MacOS/Grab --self-test` 可检查 2× 裁剪、标注坐标、PNG 编码和 Vision 文字识别。
