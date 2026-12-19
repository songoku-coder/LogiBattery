<p align="center">
  <img src="Resources/LogiBattery.png" width="96" height="96" alt="LogiBattery 应用图标">
</p>
<h1 align="center">LogiBattery</h1>
<p align="center">在 Mac 菜单栏一眼看清罗技键鼠电量，打开原生窗口查看充电状态与连接方式。</p>
<p align="center">
  <img src="docs/images/version.svg" alt="版本 1.1.0">
  <img src="docs/images/macos.svg" alt="macOS 15 或更高版本">
  <img src="docs/images/chip.svg" alt="Apple 芯片">
  <img src="docs/images/swift.svg" alt="Swift 6.2.3">
</p>
<p align="center">
  <strong><a href="https://github.com/songoku-coder/LogiBattery/releases/download/v1.1.0/LogiBattery-1.1.0-macOS-arm64.zip">下载 LogiBattery 1.1.0 · Apple 芯片版</a></strong>
 　·　<a href="https://github.com/songoku-coder/LogiBattery/releases/download/v1.1.0/SHA256SUMS.txt">SHA-256 校验文件</a>
 　·　<a href="https://github.com/songoku-coder/LogiBattery/releases/tag/v1.1.0">更新说明</a>
</p>
<p align="center">
  <img src="docs/images/01-overview-light.png" width="816" alt="设备概览，左侧键盘、右侧鼠标，使用演示数据">
  <br>
  <sub>以下所有截图均使用演示数据，设备名称、电量及权限状态仅供展示。</sub>
</p>

## 两行看电量，一个窗口看详情

- **菜单栏常驻**　上排键盘、下排鼠标，不占用程序坞。电量 11%–20% 时显示橙色，0%–10% 时显示红色，充电时显示绿色闪电。
- **设备概览**　查看电量、充电状态、连接方式和上次更新时间。没有精确读数时显示 `--`，可点开「诊断」了解读取情况。
- **按需提醒**　可选的低电量通知在电量降至 20% 或以下时分别提醒。充电时暂停提醒。
- **一处修改，两处同步**　按 ⌘, 打开通用设置。默认每 5 分钟刷新，可选 1、5、10、30 或 60 分钟。菜单栏和窗口共用同一套读数与设置。

手动启动会打开窗口。关闭窗口后，菜单栏继续工作。点按「打开 LogiBattery」或再次双击应用即可返回。可选的登录启动保持静默。

## 界面一览

| 浅色模式 | 深色模式 |
| :---: | :---: |
| ![浅色模式](docs/images/01-overview-light.png) | ![深色模式](docs/images/02-overview-dark.png) |
| **通知设置** | **通用设置** |
| ![通知设置](docs/images/03-notifications.png) | ![通用设置](docs/images/04-general.png) |
| **关于** | **未检测到设备** |
| ![关于](docs/images/05-about.png) | ![未检测到设备](docs/images/06-empty.png) |

## 设备与兼容性

需要 **macOS 15 或更高版本**及 **Apple 芯片**。界面为简体中文。

| 连接方式 | 支持情况 |
| --- | --- |
| 系统提供的读数 | 默认读取 macOS 公开的罗技键盘和鼠标电量，无需开启直读 |
| Logi Bolt | 支持 USB-A 接收器 `046D:C548` 的可选直读。项目早期曾通过该接收器读取 MX Keys S 和 MX Master 3S 的电量 |
| 蓝牙直连 | 部分设备可通过厂商接口直读，取决于设备和系统提供的接口 |

## 安装

1. 下载上方的应用 ZIP 和校验文件，放在同一个文件夹。在该目录的终端执行 `shasum -a 256 -c SHA256SUMS.txt`，确认显示 `OK`。
2. 如有旧版正在运行，请从菜单栏退出。解压 ZIP，将 `LogiBattery.app` 拖到「应用程序」并双击打开。
3. 本版使用临时签名（Ad hoc），没有 Developer ID 签名，未经 Apple 公证。macOS 可能阻止首次打开。请先核实来源和校验值，校验失败或系统提示恶意软件时不要运行。

## 权限与隐私

- **输入监控**　仅 Bolt／蓝牙直读需要此权限来访问厂商 HID 接口。若要使用，请在「系统设置 → 隐私与安全性 → 输入监控」允许 LogiBattery，退出并重新打开应用，再开启「启用 Bolt／蓝牙电量直读」。升级后可能需要重新授权。
- **通知和登录启动**　默认关闭。首次开启低电量提醒时，系统会请求通知权限。登录启动由 macOS 管理。
- **本机处理**　不记录按键、鼠标操作、设备序列号或蓝牙地址，不更改配对。Bolt 诊断仅在本机记录查询计数和错误状态。应用不在后台联网，点按关于页的项目或版本链接时由默认浏览器打开。

## 从源码构建

在安装了 Xcode 的 Apple 芯片 Mac 上，从仓库根目录执行以下命令。项目使用 SwiftUI 和 AppKit，无第三方软件包依赖。

```sh
./Scripts/build.sh
open dist/1.1.0/LogiBattery.app
```

如需运行原有自检，先退出所有 LogiBattery 实例，再执行 `./dist/1.1.0/LogiBattery.app/Contents/MacOS/LogiBattery --self-test`。也可在图形会话中运行 `./Scripts/window-tests.sh`，使用隔离测试程序和模拟读数验证窗口。

## 卸载与回滚

如已开启登录启动，先在应用中关闭。退出 LogiBattery，从「应用程序」移除它，并按需撤销输入监控与通知权限。需要旧版时可下载 [v1.0.0](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.0.0)。

## 已知限制

- v1.1.0 已通过模拟读数和窗口测试，尚未完成真实硬件复测和长期运行验证。
- 设备休眠、通信超时或仅提供粗略电量档位时可能没有百分比。暂不支持 Unifying 和其他 Bolt 产品 ID 的直读。
- 当前仅提供 Apple 芯片构建，暂不支持 Intel Mac。

---

LogiBattery 是独立的非官方项目，与 Logitech 无隶属关系。设备通信实现参考了 Linux HID++ 驱动和 Solaar 的协议资料，未随应用分发这些项目的代码。相关商标归各自权利人所有。本仓库目前未指定开源许可证。
