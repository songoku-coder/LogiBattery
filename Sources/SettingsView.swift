import SwiftUI

struct SettingsView: View {
    let state: WindowState
    private var options: Options { state.options }
    var body: some View {
        let general = state.page == .general
        VStack(alignment: .leading, spacing: 16) {
            Text(state.page.rawValue).font(.system(size: 25, weight: .bold)).padding(.bottom, 5)
            if general {
                section("基础设置") {
                    setting("登录时自动启动", enabled: options.login || options.approval) { state.menu?.toggleLogin() }
                    if options.approval { hint("请在系统设置的「登录项与扩展」中批准启动。") }
                    Divider()
                    setting("启用 Bolt／蓝牙电量直读", enabled: options.direct) { state.menu?.toggleDirect() }
                    Divider()
                    HStack {
                        Text("自动刷新间隔")
                        Spacer()
                        Picker("自动刷新间隔", selection: Binding(get: { options.interval },
                                                          set: { state.menu?.setInterval($0) })) {
                            ForEach(BatteryMenu.configuredIntervals, id: \.self) { Text("\($0) 分钟").tag($0) }
                        }.labelsHidden().frame(width: 118)
                    }
                }
            } else {
                section("低电量提醒") {
                    setting("启用低电量通知", enabled: options.notices) { state.menu?.toggleNotifications() }
                    Divider()
                    Label("电量降至 20% 或以下时提醒", systemImage: "battery.25percent")
                        .font(.headline).foregroundStyle(Color.jade)
                    hint("键盘和鼠标分别提醒。充电中或无法读取电量时不提醒。电量回升至 20% 以上或开始充电后，下次低电量时会再次提醒。")
                }
            }
            section("权限管理") {
                if general {
                    permission("输入监控", status: state.inputAllowed.map { $0 ? "已允许" : "未允许" } ?? "正在检查…",
                               link: AppInfo.input, hint: state.inputAllowed == true
                                ? "直读需要访问设备接口。LogiBattery 不记录键鼠操作。"
                                : "直读需要访问设备接口。请允许 LogiBattery，然后退出并重新打开应用。")
                    Divider()
                }
                permission("通知", status: state.noticeStatus, link: AppInfo.notifications,
                           hint: state.authorization == .denied ? "请在系统设置中允许 LogiBattery 发送低电量提醒。" :
                            "用于发送低电量提醒。首次启用时，系统会请求通知权限。")
            }
        }.toggleStyle(.switch).font(.system(size: 14))
    }
    private func setting(_ title: String, enabled: Bool, change: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
            Spacer()
            Toggle(title, isOn: Binding(get: { enabled }, set: { if $0 != enabled { change() } })).labelsHidden()
        }
    }
    private func hint(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
    }
    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.headline).foregroundStyle(.secondary).padding(.leading, 4)
            VStack(alignment: .leading, spacing: 12, content: content)
                .padding(.horizontal, 19).padding(.vertical, 16).modifier(Surface())
        }
    }
    private func permission(_ name: String, status: String, link: String, hint text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name)
                Text(status).font(.callout).foregroundStyle(status == "已允许" ? Color.jade : .secondary)
                Spacer()
                Button("打开系统设置…") { if let url = URL(string: link) { NSWorkspace.shared.open(url) } }
            }
            hint(text)
        }
    }
}

struct AboutView: View {
    var body: some View {
        VStack(spacing: 11) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 108, height: 108)
            Text("LogiBattery").font(.system(size: 28, weight: .bold))
            Text("版本 \(AppInfo.version)（构建号 \(AppInfo.build)）").foregroundStyle(.secondary)
            Text("在菜单栏随时查看罗技键盘和鼠标的电量。").font(.system(size: 14)).padding(.top, 7)
            Link("github.com/songoku-coder/LogiBattery", destination: URL(string: AppInfo.project)!)
            Link(destination: URL(string: AppInfo.project + "/releases/latest")!) {
                Label("查看最新版本", systemImage: "arrow.up.right.square")
            }.buttonStyle(.bordered).padding(.top, 4)
            Spacer()
            Divider()
            Label("电量数据仅在本机处理，不记录键鼠操作，不在后台联网。", systemImage: "hand.raised")
                .font(.callout).foregroundStyle(.secondary).padding(.vertical, 7)
            Button("退出 LogiBattery") { NSApp.terminate(nil) }.controlSize(.large)
            Spacer()
        }.frame(maxWidth: .infinity)
    }
}
