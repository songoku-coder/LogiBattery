import AppKit
import SwiftUI
import UserNotifications
import Carbon

enum Page: String, CaseIterable {
    case overview, notices, general, about
    @MainActor var title: String {
        switch self {
        case .overview: L("page.overview")
        case .notices: L("page.notices")
        case .general: L("page.general")
        case .about: L("page.about")
        }
    }
    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .notices: "bell"
        case .general: "gearshape"
        case .about: "info.circle"
        }
    }
}

enum AppInfo {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "--"
    static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "--"
    static let project = "https://github.com/songoku-coder/LogiBattery"
    static let notifications = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
    static let input = "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"

    static func isLogin(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventID == kAEOpenApplication else { return false }
        let key = AEKeyword(keyAELaunchedAsLogInItem)
        return event.paramDescriptor(forKeyword: key) != nil ||
            event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == key
    }
}

struct Options: Equatable {
    var interval = 5
    var showIcons = true
    var direct = false
    var notices = false
    var login = false
    var approval = false
}

struct Snapshot: Equatable {
    let readings: [Reading]
    let updated: Date?
    let diagnostic: String
    let refreshing: Bool
    let sleeping: Bool
    func reading(_ role: DeviceRole) -> Reading? { readings.first { $0.role == role } }
}

@MainActor @Observable final class WindowState {
    weak var menu: BatteryMenu?
    var page = Page.overview
    var snapshot: Snapshot
    var options: Options
    var inputAllowed: Bool?
    var authorization: UNAuthorizationStatus?
    var languageBinding: Binding<AppLanguage> {
        Binding(get: { Language.shared.selection }, set: { [weak self] in self?.menu?.selectLanguage($0) })
    }
    var noticeStatus: PermissionState {
        switch authorization {
        case .authorized, .provisional, .ephemeral: .allowed
        case .denied: .denied
        case .notDetermined: .pending
        default: .checking
        }
    }
    init(menu: BatteryMenu, snapshot: Snapshot, options: Options) {
        self.menu = menu
        self.snapshot = snapshot
        self.options = options
    }
    func select(_ next: Page) {
        guard next != page else { return }
        page = next
        menu?.checkPermissions()
    }
}

@MainActor final class MainWindowController: NSWindowController, NSWindowDelegate {
    let state: WindowState
    init(state: WindowState) {
        self.state = state
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 816, height: 552),
                              styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: true)
        window.title = "LogiBattery"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        let host = NSHostingController(rootView: WindowContent(state: state))
        host.sizingOptions = []
        window.contentViewController = host
        window.setContentSize(NSSize(width: 816, height: 552))
        window.center()
        super.init(window: window)
        window.delegate = self
    }
    required init?(coder: NSCoder) { fatalError() }
    func present(_ page: Page?) {
        if let page { state.select(page) }
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        let firstShow = window?.isVisible == false
        window?.makeKeyAndOrderFront(nil)
        if firstShow { window?.makeFirstResponder(nil) }
    }
    func windowWillClose(_ notification: Notification) {
        window?.delegate = nil
        state.menu?.windowClosed(self)
        state.menu = nil
    }
}

private struct SidebarMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

extension Color {
    static let jade = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.25, green: 0.84, blue: 0.75, alpha: 1)
            : NSColor(srgbRed: 0, green: 0.49, blue: 0.44, alpha: 1)
    })
}

struct WindowContent: View {
    let state: WindowState
    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 5) {
                HStack(spacing: 7) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 46, height: 46)
                    Text("LogiBattery").font(.system(size: 17, weight: .semibold))
                }.padding(.top, 49).padding(.bottom, 26)
                ForEach(Page.allCases, id: \.self) { page in
                    let selected = page == state.page
                    Button { state.select(page) } label: {
                        HStack(spacing: 11) {
                            Image(systemName: page.symbol).font(.system(size: 16)).frame(width: 20)
                            Text(page.title).font(.system(size: 14, weight: selected ? .semibold : .regular))
                            Spacer()
                        }.padding(.horizontal, 14).frame(height: 39)
                            .foregroundStyle(selected ? Color.jade : .primary)
                            .background(Color.jade.opacity(selected ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 9))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                }
                Spacer()
                #if WINDOW_TESTS
                Text(L("fixture")).foregroundStyle(.orange).font(.caption.bold())
                #endif
                Text(L("version", AppInfo.version)).foregroundStyle(.secondary).font(.callout).padding(.bottom, 23)
            }.padding(.horizontal, 13).frame(width: 192).background(SidebarMaterial())
            Divider()
            Group {
                switch state.page {
                case .overview: DashboardView(state: state)
                case .notices, .general: SettingsView(state: state)
                case .about: AboutView()
                }
            }.padding(.horizontal, 30).padding(.top, 38).padding(.bottom, 25)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Color(nsColor: .windowBackgroundColor))
        }.ignoresSafeArea().tint(.jade).environment(\.locale, Language.shared.locale)
    }
}
