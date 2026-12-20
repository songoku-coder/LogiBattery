import AppKit
import CoreGraphics
import ServiceManagement
import UserNotifications

final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    func cancel() { lock.lock(); stopped = true; lock.unlock() }
    func isCancelled() -> Bool { lock.lock(); defer { lock.unlock() }; return stopped }
}

@MainActor final class BatteryMenu: NSObject, NSApplicationDelegate {
    private let menu = NSMenu()
    private var item: NSStatusItem?
    private var details: [[NSMenuItem]] = []
    private var timeItem: NSMenuItem!
    private var statusItem: NSMenuItem!
    private var notificationsItem: NSMenuItem!
    private var loginItem: NSMenuItem!
    private var iconsItem: NSMenuItem!
    private var directItem: NSMenuItem!
    private var refreshItem: NSMenuItem!
    private var intervals: NSMenu!
    private let preferences: UserDefaults
    private let worker = DispatchQueue(label: "local.sun.logibattery.refresh", qos: .utility)
    static let configuredIntervals = [1, 5, 10, 30, 60]
    private var timer: Timer?
    private var task: CancelFlag?
    private var sleeping = false
    private var closing = false
    private var refreshPending = false
    private let icon = BarIcon()
    private let iconUpdates = IconUpdates()
    private var refreshAt: Date?
    private var alertsSent: [DeviceRole: UUID] = [:]
    private var observation: NSKeyValueObservation?
    private var readings: [Reading] = []
    private var hardwareSummary: HardwareDiagnostic?
    private let languages = NSMenu()
    private var titles: [(NSMenuItem, String)] = []
    private var headings: [NSMenuItem] = []
    private lazy var notifications = UNUserNotificationCenter.current()
    private(set) var mainWindow: MainWindowController?
    private var permissionCheck: Task<Void, Never>?
    private var requestingNotifications = false
    private var options = Options()
    private var snapshot: Snapshot {
        Snapshot(readings: readings, updated: refreshAt, diagnostic: statusItem.title,
                 refreshing: task != nil && !sleeping, sleeping: sleeping)
    }
    private func publish() {
        guard let state = mainWindow?.state else { return }
        let latest = snapshot
        if state.snapshot != latest { state.snapshot = latest }
    }

    @objc func openWindow() { showWindow(nil) }
    @objc private func settings() { showWindow(.general) }
    @objc private func about() { showWindow(.about) }
    private func showWindow(_ page: Page?) {
        guard !closing else { return }
        if mainWindow == nil {
            updateSettingsMenu()
            mainWindow = MainWindowController(state: WindowState(menu: self, snapshot: snapshot, options: options))
        }
        mainWindow?.present(page)
    }
    func windowClosed(_ controller: MainWindowController) {
        guard mainWindow === controller else { return }
        permissionCheck?.cancel()
        permissionCheck = nil
        mainWindow = nil
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openWindow()
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationDidBecomeActive(_ notification: Notification) {
        systemLanguageChanged()
        guard mainWindow != nil else { return }
        updateSettingsMenu()
        checkPermissions()
    }
    // 只在进入设置或回到应用时更新授权快照，重绘和普通刷新不触发。
    func checkPermissions() {
        permissionCheck?.cancel()
        guard let state = mainWindow?.state, state.page == .general || state.page == .notices else { return }
        #if WINDOW_TESTS
        state.inputAllowed = false
        state.authorization = .denied
        #else
        let general = state.page == .general
        permissionCheck = Task { [weak state, notifications] in
            let settings = await notifications.notificationSettings()
            guard !Task.isCancelled else { return }
            state?.authorization = settings.authorizationStatus
            if general {
                let allowed = await Task.detached(priority: .utility) { CGPreflightListenEventAccess() }.value
                if !Task.isCancelled { state?.inputAllowed = allowed }
            }
        }
        #endif
    }
    private var useNotifications: Bool { preferences.bool(forKey: "LowBatteryNotifications") }
    private var interval: Int {
        let n = preferences.integer(forKey: "RefreshMinutes")
        return Self.configuredIntervals.contains(n) ? n : 5
    }

    #if WINDOW_TESTS
    private var simulatedLogin = false
    override init() { preferences = TestPreferences() }
    #else
    init(preferences: UserDefaults = .standard) { self.preferences = preferences }
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if !WINDOW_TESTS
        let newItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item = newItem
        guard let button = newItem.button else { NSApp.terminate(nil); return }
        newItem.menu = menu
        button.imagePosition = .imageOnly
        observation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self, iconUpdates] _, _ in
            iconUpdates.request { [weak self] in self?.renderIcon() }
        }
        #endif
        Language.shared.load(preferences)
        NotificationCenter.default.addObserver(self, selector: #selector(localeChanged(_:)),
                                               name: NSLocale.currentLocaleDidChangeNotification, object: nil)
        let appMenu = NSMenu()
        action("settings", #selector(settings), in: appMenu, key: ",")
        action("window.close", #selector(closeWindow), in: appMenu, key: "w")
        action("quit", #selector(quit), in: appMenu, key: "q")
        let bar = NSMenu()
        bar.addItem(withTitle: "LogiBattery", action: nil, keyEquivalent: "").submenu = appMenu
        NSApp.mainMenu = bar
        menu.delegate = self
        menu.autoenablesItems = false
        action("window.open", #selector(openWindow), in: menu)
        menu.addItem(.separator())
        for role in DeviceRole.allCases {
            headings.append(disabled(role.label, in: menu))
            details.append((0..<4).map { _ in disabled("", in: menu) })
            menu.addItem(.separator())
        }
        timeItem = disabled("", in: menu)
        statusItem = disabled("", in: menu)
        refreshItem = action("refresh", #selector(refresh), in: menu, key: "r")
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        for value in Self.configuredIntervals {
            let row = submenu.addItem(withTitle: "", action: #selector(changeInterval(_:)), keyEquivalent: "")
            row.target = self
            row.tag = value
        }
        intervals = submenu
        submenuItem("schedule", submenu)
        languages.autoenablesItems = false
        for language in AppLanguage.allCases {
            let row = languages.addItem(withTitle: language.title, action: #selector(changeLanguage(_:)), keyEquivalent: "")
            row.target = self
            row.representedObject = language.rawValue
        }
        submenuItem("language", languages)
        iconsItem = action("showIcons", #selector(toggleIcons), in: menu)
        notificationsItem = action("notices", #selector(toggleNotifications), in: menu)
        directItem = action("direct", #selector(toggleDirect), in: menu)
        loginItem = action("login", #selector(toggleLogin), in: menu)
        menu.addItem(.separator())
        action("about", #selector(about), in: menu)
        action("quit", #selector(quit), in: menu, key: "q")
        #if !WINDOW_TESTS
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(self, selector: #selector(willSleep(_:)), name: NSWorkspace.willSleepNotification, object: nil)
        nc.addObserver(self, selector: #selector(didWake(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(didChangeScreen(_:)), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(didChangeScreen(_:)), name: NSWindow.didChangeBackingPropertiesNotification, object: button.window)
        NotificationCenter.default.addObserver(self, selector: #selector(didChangeScreen(_:)), name: NSColor.systemColorsDidChangeNotification, object: nil)
        #endif
        updateSettingsMenu()
        updateTitles()
        render()
        scheduleTimer()
        refresh()
        #if WINDOW_TESTS
        let event = WindowTests.launchEvent
        #else
        let event = NSAppleEventManager.shared().currentAppleEvent
        #endif
        if !AppInfo.isLogin(event),
           !CommandLine.arguments.contains("--smoke-test") { openWindow() }
        #if WINDOW_TESTS
        if !CommandLine.arguments.contains("--smoke-test") { WindowTests.start(self) }
        #endif
    }
    @objc private func closeWindow() { mainWindow?.window?.performClose(nil) }

    @discardableResult private func disabled(_ title: String, in target: NSMenu) -> NSMenuItem {
        let row = target.addItem(withTitle: title, action: nil, keyEquivalent: "")
        row.isEnabled = false
        return row
    }
    @discardableResult private func action(_ titleKey: String, _ selector: Selector, in target: NSMenu, key: String = "") -> NSMenuItem {
        let row = target.addItem(withTitle: L(titleKey), action: selector, keyEquivalent: key)
        titles.append((row, titleKey))
        row.target = self
        return row
    }

    private func submenuItem(_ key: String, _ submenu: NSMenu) {
        let row = menu.addItem(withTitle: L(key), action: nil, keyEquivalent: "")
        row.submenu = submenu
        titles.append((row, key))
    }

    private func updateTitles() {
        for (row, key) in titles { row.title = L(key) }
        updateLoginItem()
        for (row, role) in zip(headings, DeviceRole.allCases) { row.title = role.label }
        for row in intervals.items { row.title = Language.shared.minutes(row.tag) }
        for (row, language) in zip(languages.items, AppLanguage.allCases) {
            row.title = language.title
            row.state = Language.shared.selection == language ? .on : .off
        }
    }

    @objc private func changeLanguage(_ sender: NSMenuItem) {
        guard let code = sender.representedObject as? String, let choice = AppLanguage(rawValue: code) else { return }
        selectLanguage(choice)
    }

    func selectLanguage(_ choice: AppLanguage) {
        guard !closing, Language.shared.select(choice) else { return }
        relocalize()
    }

    @objc nonisolated private func localeChanged(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in self?.systemLanguageChanged() }
    }

    private func systemLanguageChanged() {
        guard !closing, Language.shared.resolve() else { return }
        relocalize()
    }

    private func relocalize() {
        updateTitles()
        renderText(rows)
        if let button = item?.button { icon.describe(button, rows) }
        publish()
    }

    private func scheduleTimer() {
        timer?.invalidate(); timer = nil
        guard !sleeping, !closing else { return }
        let t = Timer(timeInterval: Double(interval) * 60, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refresh() }
        }
        t.tolerance = min(30, Double(interval) * 6)
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    @objc func refresh() {
        guard task == nil, !sleeping, !closing else { return }
        let token = CancelFlag()
        let direct = options.direct
        task = token
        refreshItem.isEnabled = false
        statusItem.title = L("refresh.progress")
        publish()
        worker.async { [weak self] in
            #if WINDOW_TESTS
            let found = WindowTests.read(token)
            let summary: HardwareDiagnostic? = nil
            #else
            var diagnostic: HardwareDiagnostic?
            let found = BatterySource.read(allowDirect: direct, report: { diagnostic = $0 }, cancelled: { token.isCancelled() })
            let summary = diagnostic
            #endif
            DispatchQueue.main.async { [weak self] in self?.finish(token: token, found: found, summary: summary) }
        }
    }
    private func finish(token: CancelFlag, found: [Reading], summary: HardwareDiagnostic?) {
        guard task === token else { return }
        task = nil
        guard !closing else { return }
        refreshItem.isEnabled = !sleeping
        if !sleeping && !token.isCancelled() {
            readings = found
            hardwareSummary = summary
            refreshAt = Date()
            render()
            publish()
            notifyLow()
        }
        if refreshPending && !sleeping { refreshPending = false; refresh() }
    }
    private var rows: [BarRow] {
        DeviceRole.allCases.map { role in BarRow.make(role, reading: readings.first { $0.role == role }) }
    }

    private func renderIcon(_ current: [BarRow]? = nil) {
        guard !closing, let button = item?.button else { return }
        let height = button.bounds.height > 0 ? button.bounds.height : NSStatusBar.system.thickness
        // 同一状态项可同时显示在不同缩放的屏幕上。
        var scales = Set(NSScreen.screens.map(\.backingScaleFactor))
        scales.insert(button.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2)
        if icon.render(on: button, rows: current ?? rows, height: height, appearance: button.effectiveAppearance,
                       scales: scales.sorted(), showIcons: options.showIcons),
           let item, let width = button.image?.size.width, item.length != width {
            item.length = width
        }
    }

    private func render() {
        let rows = self.rows
        renderIcon(rows)
        renderText(rows)
    }

    private func renderText(_ rows: [BarRow]) {
        for (index, role) in DeviceRole.allCases.enumerated() {
            let value = readings.first { $0.role == role }
            let row = rows[index]
            details[index][0].title = L("menu.device", value?.name ?? L("missing"))
            details[index][1].title = L("menu.battery", row.value)
            details[index][2].title = L("menu.connection", value?.connection ?? "--")
            details[index][3].title = L("menu.charge", value?.charge.label ?? "--")
        }
        timeItem.title = L("updated", Language.shared.time(refreshAt))
        if sleeping {
            statusItem.title = L("sleep")
        } else if task != nil {
            statusItem.title = L("refresh.progress")
        } else if let hardwareSummary {
            statusItem.title = hardwareSummary.label
        } else if readings.isEmpty && !preferences.bool(forKey: "HIDPPEnabled") {
            statusItem.title = L("diag.direct")
        } else {
            statusItem.title = readings.isEmpty ? L("diag.missing") : L("diag.verified")
        }
    }

    @objc private func willSleep(_ n: Notification) {
        sleeping = true
        refreshPending = false
        timer?.invalidate(); timer = nil
        task?.cancel()
        refreshItem?.isEnabled = false
        readings = []
        render()
        publish()
    }
    @objc private func didWake(_ n: Notification) {
        guard sleeping, !closing else { return }
        sleeping = false
        scheduleTimer()
        if task != nil { refreshPending = true } else { refresh() }
    }
    @objc private func didChangeScreen(_ n: Notification) {
        iconUpdates.request { [weak self] in self?.renderIcon() }
    }

    @objc private func changeInterval(_ sender: NSMenuItem) {
        setInterval(sender.tag)
    }
    func setInterval(_ minutes: Int) {
        guard Self.configuredIntervals.contains(minutes) else { return }
        preferences.set(minutes, forKey: "RefreshMinutes")
        updateSettingsMenu()
        scheduleTimer()
    }
    private func updateSettingsMenu() {
        for row in intervals.items { row.state = row.tag == interval ? .on : .off }
        #if WINDOW_TESTS
        let login: SMAppService.Status = simulatedLogin ? .enabled : .notRegistered
        #else
        let login = SMAppService.mainApp.status
        #endif
        notificationsItem.state = useNotifications ? .on : .off
        directItem.state = preferences.bool(forKey: "HIDPPEnabled") ? .on : .off
        iconsItem.state = preferences.object(forKey: "ShowDeviceIcons") as? Bool == false ? .off : .on
        options = Options(interval: interval, showIcons: iconsItem.state == .on, direct: directItem.state == .on, notices: useNotifications,
                          login: login == .enabled, approval: login == .requiresApproval)
        updateLoginItem()
        if let state = mainWindow?.state, state.options != options { state.options = options }
    }
    private func updateLoginItem() {
        loginItem.state = options.login || options.approval ? .on : .off
        loginItem.title = options.approval ? L("login.pending") : L("login")
    }
    @objc func toggleIcons() {
        options.showIcons.toggle()
        preferences.set(options.showIcons, forKey: "ShowDeviceIcons")
        iconsItem.state = options.showIcons ? .on : .off
        mainWindow?.state.options = options
        renderIcon()
    }
    @objc func toggleDirect() {
        #if WINDOW_TESTS
        preferences.set(!options.direct, forKey: "HIDPPEnabled")
        #else
        if preferences.bool(forKey: "HIDPPEnabled") {
            preferences.set(false, forKey: "HIDPPEnabled")
        } else if !CGPreflightListenEventAccess() {
            let alert = NSAlert()
            alert.messageText = L("alert.input")
            alert.informativeText = L("alert.body")
            alert.addButton(withTitle: L("ok"))
            alert.runModal()
            return
        } else {
            preferences.set(true, forKey: "HIDPPEnabled")
        }
        #endif
        // 即使旧结果已经在主队列待处理，finish 也必须丢弃它。
        task?.cancel()
        if !preferences.bool(forKey: "HIDPPEnabled"),
           hardwareSummary != nil || readings.contains(where: { $0.isDirect }) {
            readings.removeAll { $0.isDirect }
            hardwareSummary = nil
            render()
        }
        updateSettingsMenu()
        if task != nil {
            refreshPending = !sleeping
            publish()
        } else {
            refresh()
        }
    }
    @objc func toggleLogin() {
        #if WINDOW_TESTS
        simulatedLogin.toggle()
        #else
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled || service.status == .requiresApproval { try service.unregister() }
            else { try service.register() }
        } catch {
            let sheet = NSAlert()
            sheet.messageText = L("alert.login")
            let detail = error as NSError
            sheet.informativeText = L("alert.login.body", detail.domain, detail.code)
            sheet.addButton(withTitle: L("ok"))
            sheet.runModal()
        }
        #endif
        updateSettingsMenu()
    }
    @objc func toggleNotifications() {
        guard !requestingNotifications else { return }
        if useNotifications {
            preferences.set(false, forKey: "LowBatteryNotifications")
            alertsSent.removeAll()
            updateSettingsMenu()
            return
        }
        #if WINDOW_TESTS
        preferences.set(true, forKey: "LowBatteryNotifications")
        updateSettingsMenu()
        #else
        requestingNotifications = true
        notifications.requestAuthorization(options: [.alert]) { [weak self] granted, _ in
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.closing else { return }
                self.requestingNotifications = false
                self.checkPermissions()
                self.preferences.set(granted, forKey: "LowBatteryNotifications")
                self.updateSettingsMenu()
                if granted { self.notifyLow() }
            }
        }
        #endif
    }
    private func notifyLow() {
        #if !WINDOW_TESTS
        guard useNotifications else { return }
        for reading in readings {
            let role = reading.role
            if reading.charge == .charging || reading.charge == .full {
                alertsSent[role] = nil
                continue
            }
            guard let percent = BatterySource.percentage(reading.percent) else { continue }
            if percent > 20 { alertsSent[role] = nil; continue }
            guard alertsSent[role] == nil else { continue }
            let attempt = UUID()
            alertsSent[role] = attempt
            let notice = UNMutableNotificationContent()
            let text = Language.shared.lowBattery(reading, percent: percent)
            notice.title = text.title
            notice.body = text.body
            notifications.add(UNNotificationRequest(identifier: "low." + reading.role.rawValue, content: notice, trigger: nil)) { [weak self] error in
                guard error != nil else { return }
                // 只撤销本次失败的标记，不能覆盖新一轮低电量提醒。
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.alertsSent[role] == attempt else { return }
                    self.alertsSent[role] = nil
                }
            }
        }
        #endif
    }

    @objc private func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        closing = true
        mainWindow?.close()
        timer?.invalidate(); timer = nil
        task?.cancel()
        observation?.invalidate(); observation = nil
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
    }
}
extension BatteryMenu: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) { systemLanguageChanged(); updateSettingsMenu() }
}


#if WINDOW_TESTS
extension BatteryMenu {
    var testMenu: NSMenu { menu }
    var testTimer: Timer? { timer }
    func simulateSleep() { willSleep(Notification(name: NSWorkspace.willSleepNotification)) }
    func simulateWake() { didWake(Notification(name: NSWorkspace.didWakeNotification)) }
}
#endif
