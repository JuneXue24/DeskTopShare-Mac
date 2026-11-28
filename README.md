# DeskTopShare Mac · 局域网屏幕查看

<img src="Assets/AppIcon.png" alt="局域网屏幕查看图标" width="96">

在 Apple 芯片 Mac 上观看 Windows 电脑通过 Yinrg.NET DeskTopShare 共享的屏幕。两台电脑连接同一局域网，Windows 端继续使用原有软件。接收端支持搜索共享电脑、输入 IP 直连、收起侧边栏、窗口置顶和全屏观看。

## 下载与使用

[下载 Mac 应用 v0.2.0（Apple 芯片，macOS 13 或更新版本）](downloads/DeskTopShare-Mac-v0.2.0-AppleSilicon.zip?raw=true)

1. 解压下载的文件，打开「局域网屏幕查看」。
2. 在 Windows 版 DeskTopShare 中点击「启动桌面共享」。
3. 在 Mac 上点击「搜索」，双击对方的电脑，或输入对方的 IP 并点击「连接观看」。

已验证的 Windows 发送端版本为 2.8.2.2。密码、网络权限和首次启动说明见[使用说明](使用说明.md)。

## 从源码构建

在装有 Apple Command Line Tools 的 Mac 上，进入项目目录后运行：

```sh
./test.command
./build.command
```

构建结果为项目目录中的「局域网屏幕查看.app」。源码位于 `Source/`，协议与图像测试位于 `Tests/`。互操作细节见[协议说明](协议说明.md)。
