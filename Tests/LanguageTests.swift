#if WINDOW_TESTS
import AppKit

@MainActor enum LanguageTests {
    // 独立进程、独立偏好域。仅清理本次生成的测试域。
    static func persistence(_ phase: String) {
        let suite = "local.sun.logibattery.test." + output.lastPathComponent
        let prefs = UserDefaults(suiteName: suite)!
        let language = Language.shared
        language.load(prefs)
        switch phase {
        case "write":
            precondition(language.selection == .system)
            precondition(prefs.object(forKey: "ShowDeviceIcons") == nil)
            prefs.set(false, forKey: "ShowDeviceIcons")
            prefs.set(30, forKey: "RefreshMinutes")
            language.select(.japanese)
        case "read":
            precondition(language.selection == .japanese && language.current == .japanese)
            precondition(prefs.integer(forKey: "RefreshMinutes") == 30)
            precondition(prefs.object(forKey: "ShowDeviceIcons") as? Bool == false)
            prefs.set(true, forKey: "ShowDeviceIcons")
            language.select(.system)
        default:
            precondition(language.selection == .system && language.current == .match(Locale.preferredLanguages))
            precondition(prefs.object(forKey: "ShowDeviceIcons") as? Bool == true)
            prefs.removePersistentDomain(forName: suite)
        }
        precondition(prefs.synchronize())
        print("PASS: UserDefaults \(phase)")
    }

    static var output: URL { WindowTests.output }

    static func verify(_ menu: BatteryMenu) async throws {
        let language = Language.shared
        let controller = menu.mainWindow!, state = controller.state, window = controller.window!
        let original = state.options, timer = menu.testTimer
        let before = WindowTests.calls.withLock { $0 }
        precondition(language.selection == .system)
        let cases: [([String], AppLanguage)] = [
            (["zh"], .chinese), (["zh-Hans-CN"], .chinese), (["zh-Hant-TW"], .chinese),
            (["en-US"], .english), (["en"], .english), (["en-GB"], .english),
            (["ja"], .japanese), (["ja-JP"], .japanese), (["de", "ja_JP", "en"], .japanese),
            (["fr", "zh-HK", "ja"], .chinese), (["ko", "fr"], .english), ([], .english)
        ]
        for (list, expected) in cases {
            language.resolve(list)
            precondition(language.current == expected)
        }
        language.resolve(AppLanguage.match(Locale.preferredLanguages) == .english ? ["ja"] : ["en"])
        NotificationCenter.default.post(name: NSLocale.currentLocaleDidChangeNotification, object: nil)
        try await Task.sleep(for: .milliseconds(80))
        precondition(language.current == .match(Locale.preferredLanguages))
        print("PASS: \(cases.count) preferred lists + locale change notification")
        let submenu = menu.testMenu.item(withTitle: L("language"))!.submenu!
        state.select(.general)
        for (index, choice) in AppLanguage.allCases.enumerated().dropFirst() {
            submenu.performActionForItem(at: index)
            precondition(state.languageBinding.wrappedValue == choice && language.current == choice)
            precondition(!language.resolve(["fr", "zh"]))
            precondition(submenu.items.filter { $0.state == .on }.count == 1 && submenu.items[index].state == .on)
            precondition(menu.testMenu.items.first?.title == L("window.open"))
            precondition(NSApp.mainMenu?.items.first?.submenu?.items.first?.title == L("settings"))
            precondition(state.page == .general && menu.mainWindow === controller)
            let low = language.lowBattery(WindowTests.devices[0], percent: 15)
            precondition(low.title.contains("MX Keys S") && low.body.contains("15%"))
            let bolt = HardwareDiagnostic.bolt(2,1,3,0,4,5,6,7).label
            precondition(bolt.contains("1/2") && bolt.contains("4/5") && !bolt.contains("%"))
            print("\(choice.rawValue) \(low) \(bolt) \(language.time(Date()))")
            if choice == .english {
                precondition(language.minutes(1) == "1 minute" && language.minutes(5) == "5 minutes")
                precondition(L("count.one", 1) == "1 device" && L("count.other", 0) == "0 devices")
            }
            try await Task.sleep(for: .milliseconds(70))
            precondition(state.options == original && window === menu.mainWindow?.window)
        }
        state.languageBinding.wrappedValue = .system
        precondition(submenu.items[0].state == .on && language.current == .match(Locale.preferredLanguages))
        precondition(before == WindowTests.calls.withLock { $0 } && menu.testTimer === timer)
        print("PASS: menu, window, system restore, plural, alert, diagnostics, no extra reads")
    }

    static func stress(_ menu: BatteryMenu) async throws {
        let timer = menu.testTimer, count = WindowTests.calls.withLock { $0 }
        menu.openWindow()
        menu.mainWindow!.state.select(.general)
        weak var controller = menu.mainWindow
        let initial = controller!.state.options, frame = controller!.window!.frame
        let button = NSButton(), icon = BarIcon()
        let rows = WindowTests.devices.map { BarRow.make($0.role, reading: $0) }
        let appearance = NSAppearance(named: .aqua)!
        precondition(icon.render(on: button, rows: rows, height: 24, appearance: appearance, scales: [2]))
        let bitmap = button.image
        try await WindowTests.idle("beforeSwitch")
        let start = ProcessInfo.processInfo.systemUptime, used = WindowTests.cpu()
        let choices: [AppLanguage] = [.english, .japanese, .chinese]
        for i in 1...1000 {
            let next = choices[(i-1)%3]
            if i.isMultiple(of: 2) {
                controller?.state.languageBinding.wrappedValue = next
            } else {
                let languages = menu.testMenu.item(withTitle: L("language"))!.submenu!
                languages.performActionForItem(at: AppLanguage.allCases.firstIndex(of: next)!)
            }
            icon.describe(button, rows)
            precondition(button.image === bitmap && button.toolTip!.contains(DeviceRole.keyboard.label))
            precondition(controller === menu.mainWindow && controller?.state.page == .general)
            precondition(controller?.state.options == initial && controller?.window?.frame == frame)
            precondition(Language.shared.current == next)
            try await Task.sleep(for: .milliseconds(12))
            if i.isMultiple(of: 200) { try await WindowTests.sample("switch-\(i)") }
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        print(String(format: "1000 changes %.2f s CPU %.3f%%", elapsed, 100*(WindowTests.cpu()-used)/elapsed))
        try await WindowTests.idle("afterSwitch")
        controller?.window?.performClose(nil)
        try await Task.sleep(for: .milliseconds(500))
        precondition(controller == nil)
        for i in 0..<30 {
            menu.openWindow()
            controller = menu.mainWindow
            controller?.state.select(Page.allCases[i%4])
            menu.selectLanguage(choices[(i+1)%3])
            try await Task.sleep(for: .milliseconds(75))
            controller?.window?.performClose(nil)
            try await Task.sleep(for: .milliseconds(100))
            precondition(controller == nil)
        }
        precondition(timer === menu.testTimer && count == WindowTests.calls.withLock { $0 })
        print("PASS: 1000 switches, stable frame/page, same bitmap and timer, 30 mixed cycles, 0 extra queries")
        try await WindowTests.idle("afterMixed")
        try await WindowTests.sample("leaks")
        try await Task.sleep(for: .seconds(4))
    }

    static func screenshots(_ menu: BatteryMenu) async throws {
        let controller = menu.mainWindow!, window = controller.window!
        let state = controller.state
        for language in [AppLanguage.chinese, .english, .japanese] {
            state.select(.general)
            state.languageBinding.wrappedValue = language
            try await Task.sleep(for: .milliseconds(120))
            precondition(menu.testMenu.item(withTitle: L("language"))!.submenu!.items.first(where: { $0.state == .on })?.title == language.title)
            for dark in [false, true] {
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                for page in Page.allCases {
                    state.select(page)
                    let name = language.rawValue + "-" + page.rawValue + (dark ? "-dark" : "-light")
                    try await WindowTests.capture(window, name)
                }
            }
            let submenu = menu.testMenu.item(withTitle: L("language"))!.submenu!
            for (suffix, target) in [("menu", menu.testMenu), ("languages", submenu)] {
                print("\(language.rawValue) \(suffix) \(target.size) \(target.items.map(\.title))")
                for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                    window.appearance = NSAppearance(named: appearance)
                    NSApp.appearance = window.appearance
                    try await Task.sleep(for: .milliseconds(180))
                    popup(target, language.rawValue + "-" + suffix + "-" + mode)
                    try await Task.sleep(for: .milliseconds(240))
                }
                NSApp.appearance = nil
            }
        }
    }

    static func popup(_ target: NSMenu, _ name: String) {
        let previous = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
        let capture: @MainActor @Sendable () -> Void = {
            defer { target.cancelTrackingWithoutAnimation() }
            for window in NSApp.windows where window.isVisible && !previous.contains(ObjectIdentifier(window)) {
                guard let view = window.contentView?.superview, view.bounds.width > 60,
                      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: output.appendingPathComponent(name + ".png"))
                print("Menu window \(view.bounds.size)")
            }
        }
        let timer = Timer(timeInterval: 0.45, repeats: true) { _ in
            MainActor.assumeIsolated { capture() }
        }
        RunLoop.main.add(timer, forMode: .eventTracking)
        let screen = (NSApp.keyWindow?.screen ?? NSScreen.main)!.visibleFrame
        target.popUp(positioning: nil, at: NSPoint(x: screen.midX - target.size.width / 2, y: screen.maxY - 12), in: nil)
        timer.invalidate()
    }
}
#endif
