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
    private var refreshAfterWake = false
    private let icon = BarIcon()
    private let iconUpdates = IconUpdates()
    private var refreshAt: Date?
    private var alertsSent = Set<DeviceRole>()
    private var observation: NSKeyValueObservation?
    private var readings: [Reading] = []
    private var hardwareSummary: String?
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
        let newItem = NSStatusBar.system.statusItem(withLength: BarLayout.width)
        item = newItem
        guard let button = newItem.button else { NSApp.terminate(nil); return }
        newItem.menu = menu
        button.imagePosition = .imageOnly
        observation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self, iconUpdates] _, _ in
            iconUpdates.request { [weak self] in self?.renderIcon() }
        }
        #endif
        let appMenu = NSMenu()
        action("设置…", #selector(settings), in: appMenu, key: ",")
        action("关闭窗口", #selector(closeWindow), in: appMenu, key: "w")
        action("退出 LogiBattery", #selector(quit), in: appMenu, key: "q")
        let bar = NSMenu()
        bar.addItem(withTitle: "LogiBattery", action: nil, keyEquivalent: "").submenu = appMenu
        NSApp.mainMenu = bar
        menu.delegate = self
        menu.autoenablesItems = false
        action("打开 LogiBattery", #selector(openWindow), in: menu)
        menu.addItem(.separator())
        for role in DeviceRole.allCases {
            disabled(role.label, in: menu)
            details.append(["设备", "电量", "连接", "充电"].map { disabled($0 + "：--", in: menu) })
            menu.addItem(.separator())
        }
        timeItem = disabled("最后更新：--", in: menu)
        statusItem = disabled("尚未刷新", in: menu)
        refreshItem = action("立即刷新", #selector(refresh), in: menu, key: "r")
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        for value in Self.configuredIntervals {
            action("\(value) 分钟", #selector(changeInterval(_:)), in: submenu).tag = value
        }
        intervals = submenu
        let schedule = menu.addItem(withTitle: "刷新间隔", action: nil, keyEquivalent: "")
        schedule.submenu = submenu
        notificationsItem = action("低电量通知", #selector(toggleNotifications), in: menu)
        directItem = action("启用 Bolt／蓝牙电量直读", #selector(toggleDirect), in: menu)
        loginItem = action("登录时自动启动", #selector(toggleLogin), in: menu)
        menu.addItem(.separator())
        action("关于 LogiBattery", #selector(about), in: menu)
        action("退出 LogiBattery", #selector(quit), in: menu, key: "q")
        #if !WINDOW_TESTS
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(self, selector: #selector(willSleep(_:)), name: NSWorkspace.willSleepNotification, object: nil)
        nc.addObserver(self, selector: #selector(didWake(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(didChangeScreen(_:)), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(didChangeScreen(_:)), name: NSWindow.didChangeBackingPropertiesNotification, object: button.window)
        NotificationCenter.default.addObserver(self, selector: #selector(didChangeScreen(_:)), name: NSColor.systemColorsDidChangeNotification, object: nil)
        #endif
        updateSettingsMenu()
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
        WindowTests.start(self)
        #endif
    }
    @objc private func closeWindow() { mainWindow?.window?.performClose(nil) }

    @discardableResult private func disabled(_ title: String, in target: NSMenu) -> NSMenuItem {
        let row = target.addItem(withTitle: title, action: nil, keyEquivalent: "")
        row.isEnabled = false
        return row
    }
    @discardableResult private func action(_ title: String, _ selector: Selector, in target: NSMenu, key: String = "") -> NSMenuItem {
        let row = target.addItem(withTitle: title, action: selector, keyEquivalent: key)
        row.target = self
        return row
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
        task = token
        refreshItem.isEnabled = false
        statusItem.title = "正在刷新…"
        publish()
        worker.async { [weak self] in
            #if WINDOW_TESTS
            let found = WindowTests.read(token)
            let summary: String? = nil
            #else
            var diagnostic: String?
            let found = BatterySource.read(report: { diagnostic = $0 }, cancelled: token.isCancelled)
            let summary = diagnostic
            #endif
            DispatchQueue.main.async { [weak self] in self?.finish(token: token, found: found, summary: summary) }
        }
    }
    private func finish(token: CancelFlag, found: [Reading], summary: String?) {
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
        if refreshAfterWake && !sleeping { refreshAfterWake = false; refresh() }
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
        icon.render(on: button, rows: current ?? rows, height: height, appearance: button.effectiveAppearance, scales: scales.sorted())
    }

    private func render() {
        let rows = self.rows
        renderIcon(rows)
        for (index, role) in DeviceRole.allCases.enumerated() {
            let value = readings.first { $0.role == role }
            let row = rows[index]
            details[index][0].title = "设备：\(value?.name ?? "未检测到")"
            details[index][1].title = "电量：\(row.value)"
            details[index][2].title = "连接：\(value?.transport ?? "--")"
            details[index][3].title = "充电：\(value?.charge.label ?? "--")"
        }
        timeItem.title = "最后更新：" + (refreshAt?.formatted(date: .omitted, time: .standard) ?? "--")
        if let hardwareSummary {
            statusItem.title = hardwareSummary
        } else if readings.isEmpty && !preferences.bool(forKey: "HIDPPEnabled") {
            statusItem.title = "未读到键鼠；Bolt 需启用电量直读"
        } else {
            statusItem.title = readings.isEmpty ? "未检测到可读的 Logitech 键鼠" : "仅显示可验证的读数"
        }
    }

    @objc private func willSleep(_ n: Notification) {
        sleeping = true
        refreshAfterWake = false
        timer?.invalidate(); timer = nil
        task?.cancel()
        refreshItem?.isEnabled = false
        readings = []
        render()
        statusItem?.title = "系统休眠，已暂停刷新"
        publish()
    }
    @objc private func didWake(_ n: Notification) {
        sleeping = false
        scheduleTimer()
        if task != nil { refreshAfterWake = true } else { refresh() }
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
        loginItem.state = login == .enabled ? .on : .off
        notificationsItem.state = useNotifications ? .on : .off
        directItem.state = preferences.bool(forKey: "HIDPPEnabled") ? .on : .off
        options = Options(interval: interval, direct: directItem.state == .on, notices: useNotifications,
                          login: login == .enabled, approval: login == .requiresApproval)
        if let state = mainWindow?.state, state.options != options { state.options = options }
    }
    @objc func toggleDirect() {
        #if WINDOW_TESTS
        preferences.set(!options.direct, forKey: "HIDPPEnabled")
        #else
        if preferences.bool(forKey: "HIDPPEnabled") {
            preferences.set(false, forKey: "HIDPPEnabled")
        } else if !CGPreflightListenEventAccess() {
            let alert = NSAlert()
            alert.messageText = "电量直读尚未获得输入监控权限"
            alert.informativeText = "Bolt 接收器或部分蓝牙设备的电量需要通过 Logitech 厂商接口读取。请在「系统设置 → 隐私与安全性 → 输入监控」添加并允许 LogiBattery，再退出、重新打开并勾选此项。App 不会监听或记录按键，也不会修改配对。"
            alert.runModal()
            return
        } else {
            preferences.set(true, forKey: "HIDPPEnabled")
        }
        #endif
        updateSettingsMenu()
        refresh()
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
            sheet.messageText = "无法修改登录启动"
            sheet.informativeText = error.localizedDescription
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
            guard let percent = reading.percent, (0...100).contains(percent) else { continue }
            if percent > 20 || reading.charge == .charging { alertsSent.remove(reading.role); continue }
            guard alertsSent.insert(reading.role).inserted else { continue }
            let notice = UNMutableNotificationContent()
            notice.title = "\(reading.name) 电量偏低"
            notice.body = "\(reading.role.label) 剩余 \(percent)%"
            notifications.add(UNNotificationRequest(identifier: "low." + reading.role.rawValue, content: notice, trigger: nil))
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
    func menuWillOpen(_ menu: NSMenu) { updateSettingsMenu() }
}


#if WINDOW_TESTS
extension BatteryMenu {
    var testMenu: NSMenu { menu }
    var testTimer: Timer? { timer }
    func simulateSleep() { willSleep(Notification(name: NSWorkspace.willSleepNotification)) }
    func simulateWake() { didWake(Notification(name: NSWorkspace.didWakeNotification)) }
}
#endif
