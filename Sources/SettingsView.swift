import SwiftUI

enum PermissionState {
    case allowed, denied, pending, checking
    @MainActor var label: String {
        switch self {
        case .allowed: L("allowed")
        case .denied: L("denied")
        case .pending: L("pending")
        case .checking: L("checking")
        }
    }
}

struct SettingsView: View {
    let state: WindowState
    private var options: Options { state.options }
    var body: some View {
        let general = state.page == .general
        VStack(alignment: .leading, spacing: 12) {
            Text(state.page.title).font(.system(size: 25, weight: .bold)).padding(.bottom, 5)
            if general {
                section(L("basic")) {
                    HStack {
                        Text(L("language"))
                        Spacer()
                        Picker(L("language"), selection: state.languageBinding) {
                            ForEach(AppLanguage.allCases, id: \.self) { Text($0.title).tag($0) }
                        }.pickerStyle(.menu).labelsHidden().frame(width: 174)
                    }
                    Divider()
                    setting(L("login"), enabled: options.login || options.approval) { state.menu?.toggleLogin() }
                    if options.approval { hint(L("login.hint")) }
                    Divider()
                    setting(L("showIcons"), enabled: options.showIcons) { state.menu?.toggleIcons() }
                    Divider()
                    setting(L("direct"), enabled: options.direct) { state.menu?.toggleDirect() }
                    Divider()
                    HStack {
                        Text(L("interval"))
                        Spacer()
                        Picker(L("interval"), selection: Binding(get: { options.interval },
                                                          set: { state.menu?.setInterval($0) })) {
                            ForEach(BatteryMenu.configuredIntervals, id: \.self) { Text(Language.shared.minutes($0)).tag($0) }
                        }.labelsHidden().frame(width: 174)
                    }
                }
            } else {
                section(L("low")) {
                    setting(L("notices.enable"), enabled: options.notices) { state.menu?.toggleNotifications() }
                    Divider()
                    Label(L("threshold"), systemImage: "battery.25percent")
                        .font(.headline).foregroundStyle(Color.jade)
                    hint(L("low.hint"))
                }
            }
            section(L("permissions")) {
                if general {
                    permission(L("input"), status: state.inputAllowed.map { $0 ? .allowed : .denied } ?? .checking,
                               link: AppInfo.input, hint: state.inputAllowed == true
                                ? L("input.allowed")
                                : L("input.hint"))
                    Divider()
                }
                permission(L("notifications"), status: state.noticeStatus, link: AppInfo.notifications,
                           hint: state.authorization == .denied ? L("notices.denied") :
                            L("notices.hint"))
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
            VStack(alignment: .leading, spacing: state.page == .general ? 8 : 12, content: content)
                .padding(.horizontal, 19).padding(.vertical, state.page == .general ? 12 : 16).modifier(Surface())
        }
    }
    private func permission(_ name: String, status: PermissionState, link: String, hint text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name)
                Text(status.label).font(.callout).foregroundStyle(status == .allowed ? Color.jade : .secondary)
                Spacer()
                Button(L("settings.open")) { if let url = URL(string: link) { NSWorkspace.shared.open(url) } }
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
            Text(L("build", AppInfo.version, AppInfo.build)).foregroundStyle(.secondary)
            Text(L("about.body")).font(.system(size: 14)).padding(.top, 7)
            Link("github.com/songoku-coder/LogiBattery", destination: URL(string: AppInfo.project)!)
            Link(destination: URL(string: AppInfo.project + "/releases/latest")!) {
                Label(L("latest"), systemImage: "arrow.up.right.square")
            }.buttonStyle(.bordered).padding(.top, 4)
            Spacer()
            Divider()
            Label(L("privacy"), systemImage: "hand.raised")
                .font(.callout).foregroundStyle(.secondary).padding(.vertical, 7)
            Button(L("quit")) { NSApp.terminate(nil) }.controlSize(.large)
            Spacer()
        }.frame(maxWidth: .infinity)
    }
}
