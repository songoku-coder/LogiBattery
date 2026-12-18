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
    private let configuredIntervals = [1, 5, 10, 30, 60]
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
    private let notifications = UNUserNotificationCenter.current()
    private var useNotifications: Bool { preferences.bool(forKey: "LowBatteryNotifications") }
    private var interval: Int {
        let n = preferences.integer(forKey: "RefreshMinutes")
        return configuredIntervals.contains(n) ? n : 5
    }

    init(preferences: UserDefaults = .standard) { self.preferences = preferences }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let newItem = NSStatusBar.system.statusItem(withLength: BarLayout.width)
        item = newItem
        guard let button = newItem.button else { NSApp.terminate(nil); return }
        newItem.menu = menu
        button.imagePosition = .imageOnly
        observation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self, iconUpdates] _, _ in
            iconUpdates.request { [weak self] in self?.renderIcon() }
        }
        menu.delegate = self
        menu.autoenablesItems = false
        disabled("LogiBattery", in: menu)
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
        for value in configuredIntervals {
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
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(self, selector: #selector(willSleep(_:)), name: NSWorkspace.willSleepNotification, object: nil)
        nc.addObserver(self, selector: #selector(didWake(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(didChangeScreen(_:)), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(didChangeScreen(_:)), name: NSWindow.didChangeBackingPropertiesNotification, object: button.window)
        NotificationCenter.default.addObserver(self, selector: #selector(didChangeScreen(_:)), name: NSColor.systemColorsDidChangeNotification, object: nil)
        updateSettingsMenu()
        render()
        scheduleTimer()
        refresh()
    }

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

    @objc private func refresh() {
        guard task == nil, !sleeping, !closing else { return }
        let token = CancelFlag()
        task = token
        refreshItem.isEnabled = false
        statusItem.title = "正在刷新…"
        worker.async { [weak self] in
            var diagnostic: String?
            let found = BatterySource.read(report: { diagnostic = $0 }, cancelled: token.isCancelled)
            let summary = diagnostic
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
        guard configuredIntervals.contains(sender.tag) else { return }
        preferences.set(sender.tag, forKey: "RefreshMinutes")
        updateSettingsMenu()
        scheduleTimer()
    }
    private func updateSettingsMenu() {
        for row in intervals.items { row.state = row.tag == interval ? .on : .off }
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        notificationsItem.state = useNotifications ? .on : .off
        directItem.state = preferences.bool(forKey: "HIDPPEnabled") ? .on : .off
    }
    @objc private func toggleDirect() {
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
        updateSettingsMenu()
        refresh()
    }
    @objc private func toggleLogin() {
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
        updateSettingsMenu()
    }
    @objc private func toggleNotifications() {
        if useNotifications {
            preferences.set(false, forKey: "LowBatteryNotifications")
            alertsSent.removeAll()
            updateSettingsMenu()
            return
        }
        notifications.requestAuthorization(options: [.alert]) { [weak self] granted, _ in
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.closing else { return }
                self.preferences.set(granted, forKey: "LowBatteryNotifications")
                self.updateSettingsMenu()
                if granted { self.notifyLow() }
            }
        }
    }
    private func notifyLow() {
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
    }

    @objc private func about() {
        let alert = NSAlert()
        alert.messageText = "LogiBattery"
        alert.informativeText = "Logitech 键鼠电量菜单栏。只读取可验证的数据，不联网、不记录按键。"
        alert.runModal()
    }
    @objc private func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        closing = true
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
