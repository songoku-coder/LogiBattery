<p align="center">
  <img src="Resources/LogiBattery.png" width="112" height="112" alt="LogiBattery 图标">
</p>

# LogiBattery

在 macOS 菜单栏的同一个图标里查看罗技键鼠电量。上排是键盘，下排是鼠标，不占用程序坞。

**[下载 v1.0.0 · Apple 芯片版](https://github.com/songoku-coder/LogiBattery/releases/download/v1.0.0/LogiBattery-1.0.0-macOS-arm64.zip)**　·　[SHA-256 校验文件](https://github.com/songoku-coder/LogiBattery/releases/download/v1.0.0/SHA256SUMS.txt)　·　[所有版本](https://github.com/songoku-coder/LogiBattery/releases)

需要 **Apple 芯片 Mac 和 macOS 15 或更高版本**。界面为简体中文，暂不支持 Intel Mac。

## 看懂菜单栏

| 显示 | 含义 |
| --- | --- |
| 百分比 | 设备或系统提供了可用的电量读数 |
| 橙色 / 红色 | 电量为 11–20% / 0–10% |
| 绿色闪电 | 正在充电 |
| `--` | 未连接或没有精确百分比；不会把读取失败显示为 0% |

点按图标可查看设备名称、连接方式、充电状态和最后更新时间。默认每 5 分钟刷新一次，可选 1、5、10、30 或 60 分钟，也可点按「立即刷新」。低电量通知和登录启动默认关闭。

## 安装

1. 将 ZIP 和 `SHA256SUMS.txt` 下载到同一个文件夹。在该文件夹打开终端，运行 `shasum -a 256 -c SHA256SUMS.txt`，确认结果为 `OK`。
2. 解压 ZIP，将 `LogiBattery.app` 拖到「应用程序」，双击打开。从旧版升级时，请先退出旧版。
3. 此版本使用本地临时签名（Ad hoc），没有 Developer ID 签名，也未经过 Apple 公证。如果 macOS 提示无法验证开发者，请先核实来源与校验值。仅在确认信任时，按 [Apple 的说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac) 在「系统设置 → 隐私与安全性」中为本应用选择「仍要打开」。校验失败或系统提示恶意软件时请停止安装。

## 通过 Logi Bolt 读取电量

默认优先读取 macOS 提供的百分比。如果使用 Bolt 时只看到 `--`，可按以下步骤启用直读。

1. 在「系统设置 → 隐私与安全性 → 输入监控」中添加并允许「应用程序」里的 LogiBattery。
2. 退出并重新打开 LogiBattery，勾选「启用 Bolt／蓝牙电量直读」，然后点按「立即刷新」。
3. 更新应用后若仍提示权限不可用，请重新核对输入监控授权。

「输入监控」是范围较广的系统权限。直读需要它来访问厂商 HID 接口。你可以保持直读关闭，只使用系统提供的读数。启用低电量通知时，macOS 还会请求通知权限。

### 兼容性

- 项目曾通过 Logi Bolt USB-A 接收器（`046D:C548`）读到 MX Keys S 和 MX Master 3S 的电量。v1.0.0 尚未在这一组合上复测。
- 设备休眠或通信超时可能暂时没有读数。只提供粗略档位的设备不会显示推算百分比。
- 蓝牙直连支持取决于系统属性与设备接口，兼容性尚未充分验证。暂不支持 Unifying 接收器及其他 Bolt 产品 ID 的直读。

## 隐私

应用在本机运行，无广告，无需账号或云服务。不记录按键、鼠标操作、设备序列号或蓝牙地址，不更改配对和按键设置。Bolt 诊断只向本机系统日志写入查询计数和错误状态。

## 从源码构建

使用安装了 Xcode 的 Apple 芯片 Mac。已验证的构建环境为 Xcode 26.2。源代码不依赖第三方软件包。在仓库根目录执行以下命令。

```sh
./Scripts/build.sh
open dist/LogiBattery.app
```

运行自测前请退出所有 LogiBattery 实例，在已登录的图形会话中执行 `./dist/LogiBattery.app/Contents/MacOS/LogiBattery --self-test`。

## 卸载

如已启用登录启动，请先在菜单中关闭。退出应用后，从「应用程序」中移除 LogiBattery，并按需撤销输入监控和通知权限。

## 项目与许可

LogiBattery 是独立的非官方项目，与 Logitech 无隶属关系。设备通信实现参考了 Linux HID++ 驱动和 Solaar 的协议资料，未随应用分发这些项目的代码。相关商标归各自权利人所有。

本仓库目前未指定开源许可证。
