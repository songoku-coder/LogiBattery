#if WINDOW_TESTS
import AppKit
import Carbon
import Synchronization

// 所有设置只写入测试进程内存。
final class TestPreferences: UserDefaults {
    private var strings: [String: String] = [:]
    override func string(forKey key: String) -> String? { strings[key] }
    override func set(_ value: Any?, forKey key: String) { strings[key] = value as? String }
    private var values: [String: Int] = ["HIDPPEnabled": 1]
    override func object(forKey key: String) -> Any? { values[key].map { NSNumber(value: $0) } }
    override func integer(forKey key: String) -> Int { values[key] ?? 0 }
    override func bool(forKey key: String) -> Bool { integer(forKey: key) != 0 }
    override func set(_ value: Bool, forKey key: String) { values[key] = value ? 1 : 0 }
    override func set(_ value: Int, forKey key: String) { values[key] = value }
}

enum WindowTests {
    static var launchEvent: NSAppleEventDescriptor? {
        guard CommandLine.arguments.contains("--test-login") else { return nil }
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEOpenApplication),
                                           targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID), transactionID: 0)
        event.setParam(NSAppleEventDescriptor(enumCode: OSType(keyAELaunchedAsLogInItem)), forKeyword: AEKeyword(keyAEPropData))
        return event
    }
    static let calls = Mutex(0)
    static let devices = [
        Reading(role: .keyboard, name: "MX Keys S", transport: "Logi Bolt", percent: 86, charge: .discharging),
        Reading(role: .mouse, name: "MX Master 3S", transport: "Bluetooth", percent: 72, charge: .charging)
    ]
    static let output = URL(fileURLWithPath: ProcessInfo.processInfo.environment["WINDOW_OUTPUT"]!)
    static func read(_ flag: CancelFlag) -> [Reading] {
        calls.withLock { $0 += 1 }
        Thread.sleep(forTimeInterval: 0.10)
        return flag.isCancelled() ? [] : devices
    }
    @MainActor static func start(_ menu: BatteryMenu) {
        setbuf(stdout, nil)
        Task { @MainActor in
            try await Task.sleep(for: .milliseconds(650))
            if launchEvent == nil {
                if CommandLine.arguments.contains("--screenshots") {
                    try await LanguageTests.screenshots(menu)
                } else {
                    try await verify(menu)
                    try await LanguageTests.verify(menu)
                }
                print("PASS: visual tests")
                NSApp.terminate(nil)
                return
            }
            precondition(menu.mainWindow == nil)
            print("PASS: login launch silent")
            try Data().write(to: output.appendingPathComponent("ready"))
            try await idle("silent")
            menu.openWindow()
            try await idle("open")
            menu.mainWindow?.window?.performClose(nil)
            try await Task.sleep(for: .milliseconds(500))
            try await idle("closed")
            try await stress(menu)
            try await idle("after100")
            try await iconStress(menu)
            try await LanguageTests.stress(menu)
            print("PASS: finished")
            NSApp.terminate(nil)
        }
    }

    @MainActor static func capture(_ window: NSWindow, _ name: String, scale: Int = 2) async throws {
        try await Task.sleep(for: .milliseconds(320))
        guard let frame = window.contentView?.superview else { fatalError() }
        precondition(window.isVisible && frame.bounds.size == CGSize(width: 816, height: 552))
        frame.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 816*scale, pixelsHigh: 552*scale,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = frame.bounds.size
        frame.cacheDisplay(in: frame.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name + ".png"))
        print("PASS: \(name) \(rep.pixelsWide) × \(rep.pixelsHigh)")
    }

    @MainActor static func verify(_ menu: BatteryMenu) async throws {
        let controller = menu.mainWindow!, window = controller.window!, state = controller.state
        print("Window scale \(window.backingScaleFactor), screens \(NSScreen.screens.map(\.backingScaleFactor))")
        precondition(state.snapshot.readings == devices && state.options.interval == 5 && state.page == .overview)
        let launch = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEOpenApplication),
                                            targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID), transactionID: 0)
        precondition(!AppInfo.isLogin(launch))
        launch.setParam(NSAppleEventDescriptor(enumCode: OSType(keyAELaunchedAsLogInItem)), forKeyword: AEKeyword(keyAEPropData))
        precondition(AppInfo.isLogin(launch))
        precondition(menu.applicationShouldHandleReopen(NSApp, hasVisibleWindows: true))
        precondition(menu.mainWindow === controller)
        print("PASS: manual launch, login Apple event, reopen")
        window.appearance = NSAppearance(named: .aqua)
        try await capture(window, "01-overview-light")
        try await capture(window, "overview-1x", scale: 1)
        window.appearance = NSAppearance(named: .darkAqua)
        try await capture(window, "02-overview-dark")
        window.appearance = NSAppearance(named: .aqua)
        state.menu?.toggleDirect()
        try await Task.sleep(for: .milliseconds(220))
        state.select(.notices)
        precondition(state.authorization == .denied)
        try await capture(window, "03-notifications")
        let menuItem = NSApp.mainMenu!.items.first!.submenu!
        precondition(menuItem.items.first!.keyEquivalent == ",")
        let shortcut = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                                        timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                        characters: ",", charactersIgnoringModifiers: ",", isARepeat: false, keyCode: 43)!
        precondition(NSApp.mainMenu!.performKeyEquivalent(with: shortcut))
        precondition(state.page == .general && state.inputAllowed == false)
        try await capture(window, "04-general")
        let schedule = menu.testMenu.item(withTitle: L("schedule"))!.submenu!
        schedule.performActionForItem(at: 2)
        precondition(state.options.interval == 10)
        state.menu?.setInterval(30)
        precondition(schedule.item(withTag: 30)?.state == .on && state.options.interval == 30)
        state.menu?.setInterval(5)
        for (title, key, toggle) in [
            (L("notices"), \Options.notices, menu.toggleNotifications),
            (L("direct"), \Options.direct, menu.toggleDirect),
            (L("login"), \Options.login, menu.toggleLogin)
        ] {
            let index = menu.testMenu.indexOfItem(withTitle: title)
            menu.testMenu.performActionForItem(at: index)
            precondition(state.options[keyPath: key])
            toggle()
            precondition(!state.options[keyPath: key] && menu.testMenu.items[index].state == .off)
        }
        try await Task.sleep(for: .milliseconds(220))
        print("PASS: permission denial, settings command, menu ↔ window (interval, notices, direct, login)")
        state.select(.about)
        try await capture(window, "05-about")
        state.select(.overview)
        for (i, list) in [[], [devices[0]], [devices[1]], devices].enumerated() {
            state.snapshot = Snapshot(readings: list, updated: Date(), diagnostic: "模拟数据", refreshing: false, sleeping: false)
            precondition(state.snapshot.reading(.keyboard) == list.first { $0.role == .keyboard })
            precondition(state.snapshot.reading(.mouse) == list.first { $0.role == .mouse })
            if i < 3 { try await capture(window, ["06-empty","keyboard","mouse"][i]) }
        }
        for (index, value) in [0, 10, 11, 20, 21, 99, 100, nil].enumerated() {
            let sample = Reading(role: .keyboard, name: "模拟键盘", transport: "USB", percent: value, charge: .full)
            let tone = BarRow.make(.keyboard, reading: sample).tone
            precondition(tone == [Tone.critical,.critical,.low,.low,.normal,.normal,.normal,.missing][index])
            state.snapshot = Snapshot(readings: [sample], updated: Date(), diagnostic: "", refreshing: false, sleeping: false)
            try await Task.sleep(for: .milliseconds(35))
        }
        try await capture(window, "unknown-full")
        let count = calls.withLock { $0 }
        menu.testTimer!.fire()
        for _ in 0..<100 { state.menu?.refresh() }
        precondition(state.snapshot.refreshing)
        try await Task.sleep(for: .milliseconds(350))
        precondition(calls.withLock { $0 } == count + 1 && !state.snapshot.refreshing)
        menu.refresh()
        menu.simulateSleep()
        precondition(menu.testTimer == nil && state.snapshot.sleeping && state.snapshot.readings.isEmpty)
        menu.simulateWake()
        try await Task.sleep(for: .milliseconds(450))
        precondition(calls.withLock { $0 } == count + 3 && state.snapshot.readings == devices && !state.snapshot.sleeping)
        print("PASS: roles, percentages, full/unknown, timer + 100 clicks coalesced, sleep cancellation and wake")
    }

    @MainActor static func stress(_ menu: BatteryMenu) async throws {
        weak var old: MainWindowController?
        weak var model: WindowState?
        weak var window: NSWindow?
        for i in 1...100 {
            menu.testMenu.performActionForItem(at: 0)
            old = menu.mainWindow
            window = old?.window
            model = old?.state
            menu.openWindow()
            precondition(old === menu.mainWindow && window?.isVisible == true)
            try await Task.sleep(for: .milliseconds(60))
            window?.performClose(nil)
            precondition(menu.mainWindow == nil)
            try await Task.sleep(for: .milliseconds(60))
            if i.isMultiple(of: 20) {
                print("cycles=\(i) released controller=\(old == nil) state=\(model == nil) window=\(window == nil)")
                try await sample("cycle-\(i)")
            }
        }
        try await Task.sleep(for: .milliseconds(600))
        precondition(old == nil && model == nil && window == nil)
        print("PASS: 100 open, repeated open, close cycles, final weak references nil")
    }

    @MainActor static func iconStress(_ menu: BatteryMenu) async throws {
        menu.openWindow()
        weak var controller = menu.mainWindow
        controller?.state.select(.general)
        let timer = menu.testTimer, before = calls.withLock { $0 }
        let index = menu.testMenu.indexOfItem(withTitle: L("showIcons"))
        let entry = menu.testMenu.items[index]
        precondition(controller?.state.options.showIcons == true && entry.state == .on)
        // 使用与正式菜单相同的位图缓存，离屏按钮避免反复挤动用户菜单栏。
        let button = NSButton(), icon = BarIcon(), appearance = NSAppearance(named: .aqua)!
        let rows = devices.map { BarRow.make($0.role, reading: $0) }
        let images = NSHashTable<NSImage>.weakObjects()
        func paint(_ show: Bool) -> Bool {
            icon.render(on: button, rows: rows, height: 22, appearance: appearance, scales: [2], showIcons: show)
        }
        precondition(paint(true))
        let wide = button.image!.size.width
        try await sample("icons-start")
        let start = ProcessInfo.processInfo.systemUptime, used = cpu()
        var writes = 0, hits = 0
        for i in 1...1000 {
            autoreleasepool {
                let show = i.isMultiple(of: 2)
                if show { controller?.state.menu?.toggleIcons() }
                else { menu.testMenu.performActionForItem(at: index) }
                precondition(controller?.state.options.showIcons == show && entry.state == (show ? .on : .off))
                images.add(button.image!)
                if paint(show) { writes += 1 }
                let bitmap = button.image!
                precondition(bitmap.size.width == (show ? wide : wide - 12))
                if !paint(show) && button.image === bitmap { hits += 1 }
            }
            try await Task.sleep(for: .milliseconds(10))
            if i.isMultiple(of: 200) {
                print("icons=\(i) retained old images=\(images.allObjects.count)")
                try await sample("icons-\(i)")
            }
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - start, seconds = cpu() - used
        print(String(format:"1000 icon changes %.3f s, CPU %.4f s (%.3f%%)", elapsed, seconds, 100*seconds/elapsed))
        precondition(writes == 1000 && hits == 1000 && images.allObjects.isEmpty)
        precondition(timer === menu.testTimer && before == calls.withLock { $0 })
        controller?.window?.performClose(nil)
        try await Task.sleep(for: .milliseconds(500))
        precondition(controller == nil)
        print("PASS: icon menu ↔ settings, 1000 writes, 1000 hits, old images + controller released, same timer, 0 extra reads")
        try await idle("afterIcons")
    }

    static func cpu() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) +
            Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
    }
    static func sample(_ phase: String) async throws {
        var info = task_vm_info_data_t()
        let capacity = MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.stride
        var count = mach_msg_type_number_t(capacity)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        precondition(status == KERN_SUCCESS)
        print("\(phase) physical_footprint_KiB=\(info.phys_footprint/1024)")
        try Data(phase.utf8).write(to: output.appendingPathComponent("phase"), options: .atomic)
        try await Task.sleep(for: .milliseconds(650))
    }
    static func idle(_ phase: String) async throws {
        try await Task.sleep(for: .seconds(1))
        let start = ProcessInfo.processInfo.systemUptime, used = cpu()
        for i in 1...3 {
            try await sample("\(phase)-\(i)")
            try await Task.sleep(for: .seconds(2))
        }
        let elapsed = ProcessInfo.processInfo.systemUptime-start
        print(String(format: "%@ %.2f s CPU %.3f%%", phase, elapsed, 100*(cpu()-used)/elapsed))
    }
}
#endif
