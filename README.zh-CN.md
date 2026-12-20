<p align="center">
  <img src="Resources/LogiBattery.png" width="96" height="96" alt="LogiBattery">
</p>
<h1 align="center">LogiBattery</h1>
<p align="center">在 Mac 菜单栏分两行查看罗技键盘和鼠标的电量，也可以隐藏设备图标，只看百分比。</p>
<p align="center"><a href="./README.ja.md">🇯🇵 日本語</a> ｜ <a href="./README.md">🇺🇸 English</a> ｜ <a href="./README.zh-CN.md"><strong>🇨🇳 简体中文</strong></a></p>
<p align="center">
  <a href="https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.3"><img src="docs/images/version.svg" alt="v1.2.3"></a>
  <img src="docs/images/macos.svg" alt="macOS 15+">
  <img src="docs/images/chip.svg" alt="Apple Silicon">
  <img src="docs/images/swift.svg" alt="Swift 6.2.3">
</p>
<p align="center">
  <a href="https://github.com/songoku-coder/LogiBattery/releases/download/v1.2.3/LogiBattery-1.2.3-macOS-arm64.zip"><img src="docs/images/zh-CN/download.svg" width="300" height="44" alt="下载 Mac 版 · v1.2.3"></a><br>
  <sub><a href="https://github.com/songoku-coder/LogiBattery/releases/download/v1.2.3/SHA256SUMS.txt">SHA-256</a>　·　<a href="https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.3">更新说明</a>　·　macOS 15+ / arm64</sub>
</p>
<p align="center">
  <img src="docs/images/zh-CN/overview-light.png" width="816" alt="浅色模式下的键鼠电量概览"><br>
  <sub>以下均为实际应用界面，设备、电量及权限状态使用模拟数据。</sub>
</p>

## 选择菜单栏显示方式

在「通用设置」或菜单栏菜单里关闭**「显示设备图标」**，即可切换到纯电量模式，上排仍是键盘，下排仍是鼠标。两处开关即时同步，重启后保留选择。默认显示图标，图标和数字之间的空隙也更小了。

| 1.2.2 | 1.2.3 · 图标＋电量 | 1.2.3 · 纯电量 |
| :---: | :---: | :---: |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/bar-before-dark.png"><img src="docs/images/bar-before-light.png" width="108" height="44" alt="1.2.2 · 86% / 72%"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/bar-icons-dark.png"><img src="docs/images/bar-icons-light.png" width="78" height="44" alt="1.2.3 · 图标＋电量 · 86% / 72%"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/bar-plain-dark.png"><img src="docs/images/bar-plain-light.png" width="54" height="44" alt="1.2.3 · 纯电量 · 86% / 72%"></picture> |
| 54 pt | 39 pt | 27 pt |

实测按钮高度为 22 pt、两台设备均未充电时，纯电量模式从 1.2.2 的 54 pt 缩至 27 pt，**节省 50% 的按钮宽度**。图中为使用模拟读数的实际按钮截图，已放大展示。测量不含 macOS 额外留白。充电时两种新布局都会增加 7 pt 显示绿色闪电。低电量变色和未知状态 `--` 均保留。

## 一个菜单栏图标，两行独立电量

- **上排键盘，下排鼠标。** 电量在 11%–20% 时显示橙色，10% 及以下显示红色，充电时显示绿色闪电。不占用程序坞。
- **打开窗口看详情。** 原生设备卡片配有原创键鼠插图，显示充电状态、连接方式和上次更新时间，还可查看诊断信息。四个页面均支持浅色和深色模式。
- **分别提醒。** 开启通知后，任一设备的电量降至 20% 或以下时都会提醒。充电中或无法读取电量时不提醒。
- **按需刷新。** 支持立即刷新，也可设为每 1、5、10、30 或 60 分钟自动刷新，默认 5 分钟。
- **即时切换语言。** 可跟随系统，或手动选择简体中文、英文、日语。菜单栏和窗口中的设置双向同步。

## 界面一览

| 设备概览 · 深色模式 | 通用设置 |
| :---: | :---: |
| ![设备概览 · 深色模式](docs/images/zh-CN/overview-dark.png) | ![通用设置](docs/images/zh-CN/general-light.png) |
| **通知设置** | **关于** |
| ![通知设置](docs/images/zh-CN/notices-light.png) | ![关于](docs/images/zh-CN/about-dark.png) |

## 系统与设备兼容性

需要 **macOS 15 或更高版本** 和 **Apple 芯片（arm64）**。不支持 Intel Mac。能否读取电量取决于设备及连接方式。

| 连接方式 | 支持情况 |
| --- | --- |
| 系统读数 | 默认读取 macOS 提供的罗技键鼠精确电量百分比。 |
| Logi Bolt | USB-A 接收器 `046D:C548` 可选用直读。早期实测曾通过这款接收器读取 MX Keys S 和 MX Master 3S 的电量。 |
| 蓝牙 | 部分提供兼容罗技 HID++ 接口的设备可直读。 |

暂不支持通过 Unifying 或其他产品 ID 的 Bolt 接收器直读。1.2.3 使用模拟设备测试，未重新验证真实硬件兼容性。

## 安装与升级

1. 将上方的应用 ZIP 和 SHA-256 校验文件下载到同一文件夹。在终端进入该目录，执行 `shasum -a 256 -c SHA256SUMS.txt`，确认显示 `OK`。
2. 如有旧版正在运行，从菜单栏退出。解压 ZIP，将 `LogiBattery.app` 拖入「应用程序」并打开。升级时替换旧版，原有设置会保留。
3. 本版使用 **临时签名（Ad hoc）**，没有 Developer ID 签名，未经 Apple 公证。macOS 可能阻止启动。请先核实来源与校验值，校验失败或系统提示恶意软件时不要运行。也可按下方说明自行构建。

## 权限与隐私

- **输入监控** 仅用于 Bolt 或蓝牙直读。在「系统设置 → 隐私与安全性 → 输入监控」允许 LogiBattery，退出并重新打开应用，再在「通用设置」开启直读。升级后可能需要重新授权。
- **通知和登录启动** 默认关闭。首次开启低电量提醒时，macOS 会请求通知权限。
- 电量数据仅在本机处理。不记录按键、鼠标操作、序列号或蓝牙地址，不修改配对。Bolt 诊断只在本机记录查询计数和错误状态。应用不在后台联网，点击关于页的链接时会打开默认浏览器。

## 使用方法

点击菜单栏图标，选择「立即刷新」或「打开 LogiBattery」。按 ⌘, 打开通用设置，按 ⌘W 关闭窗口，菜单栏继续工作。手动启动时显示窗口，登录启动时保持静默。

在「通用设置 → 语言」或菜单栏的「语言」子菜单中选择语言。「跟随系统」按 macOS 首选语言顺序匹配，所有中文环境均使用简体中文，均不匹配时使用英文。手动选择在重启后保留。

## 常见问题

**为什么显示 `--`？** 设备可能正在休眠、超出通信范围，或只提供粗略电量档位。仅报告充满时也不会推算为 100%。可在设备概览中查看「诊断」。

**切换语言会重新连接设备吗？** 不会。当前页面保持不变，也不会额外查询电量。系统权限弹窗仍遵循 macOS 的语言设置。

**如何卸载或回滚？** 如已开启登录启动，先将其关闭。退出应用，从「应用程序」移除，并按需撤销权限。旧版可从[历史版本](https://github.com/songoku-coder/LogiBattery/releases)下载。

## 从源码构建

在安装了 Xcode 的 Apple 芯片 Mac 上，从新克隆的仓库根目录执行以下命令。项目使用 SwiftUI 和 AppKit，无第三方软件包依赖。

```sh
./Scripts/build.sh
open dist/1.2.3/LogiBattery.app
```

打开新构建前请先退出运行中的旧版。在图形会话中运行 `./Scripts/window-tests.sh`，可用独立测试程序和模拟读数验证窗口。

## 更新记录

- [1.2.3 · 构建号 9](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.3) — 缩小图标与电量之间的间距，新增纯电量模式，普通状态下按钮宽度减半。
- [1.2.2 · 构建号 8](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.2) — 改进直读可靠性、过期结果处理、低电量提醒和唤醒处理。
- [1.2.0 · 构建号 6](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.0) — 在简体中文基础上新增英文、日语，支持跟随系统与即时切换。
- [1.1.0](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.1.0) — 新增四页原生窗口、原创键鼠插图及菜单栏与窗口设置同步。
- [1.0.0](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.0.0) — 菜单栏双行电量显示与 Logi Bolt 直读。

---

本项目独立开发，与罗技无隶属关系。通信实现参考了 Linux HID++ 驱动和 Solaar 的协议资料，未随应用分发这些项目的代码。商标归各自权利人所有。本仓库目前未指定开源许可证。
