    @MainActor static func start(_ menu: BatteryMenu) {
        setbuf(stdout, nil)
        Task { @MainActor in
            await Regression(menu).run()
            NSApp.terminate(nil)
        }
    }
}
#endif
import IOKit.hid

enum LanguageTests { static func persistence(_ phase: String) { fatalError() } }
enum Fake {
    enum Mode { case normal, low, blocked, disconnected, silent, late, slowOpen, fault, replay, bolt, boltBlocked, mixed, held }
    struct Counts {
        var enabled = true, mode = Mode.normal
        var slots: [Int:Slot] = [:], names: [Int] = [], roots: [Int] = []
        var native = true, failNotice = false
        var lateFrame: [UInt8] = []
        var jobs = 0, alerts = 0, active = 0, peak = 0, opens = 0, closes = 0, sends = 0, paused = 0
    }
    static let state = Mutex(Counts())
    static let release = DispatchSemaphore(value: 0)
    static func devices() -> Set<Int> {
        state.withLock { c in
            if c.mode == .mixed { return c.native ? [1,3] : [3] }
            if c.mode == .disconnected { return [1] }
            if c.mode == .bolt || c.mode == .boltBlocked { return [1,3] }
            return [1,2]
        }
    }
    static func property(_ id: Int, _ key: CFString) -> CFTypeRef? {
        var table: [String: Any] = ["Product":id == 1 ? "MX Keys S" : "MX Master 3S",
            "PrimaryUsagePage":0xff00, "Transport":"Bluetooth", "MaxOutputReportSize":20]
        if id == 3 {
            table = ["Product":"Logi Bolt Receiver","VendorID":0x046d,"ProductID":0xc548,
                     "PrimaryUsagePage":0xff00,"PrimaryUsage":1,"Transport":"USB","MaxOutputReportSize":20]
        }
        if id == 1 { table["BatteryPercent"] = 84 }
        return table[key as String] as AnyObject?
    }
    static func open() -> Bool {
        let mode = state.withLock { c in
            c.active += 1; c.opens += 1; c.peak = max(c.peak,c.active)
            return c.mode
        }
        if mode == .slowOpen { Thread.sleep(forTimeInterval: 3.9) }
        return true
    }
    static func close() { state.withLock { $0.active -= 1; $0.closes += 1 } }
    static func send(_ packet: [UInt8], deliver: ([UInt8]) -> Void) -> IOReturn {
        let status = packet[2] != 0 && packet[3] & 0xf0 == 0x10
        let mode = state.withLock { c in
            c.sends += 1
            if status { c.paused += 1 }
            return c.mode
        }
        if mode == .mixed { return bolt(packet, deliver) }
        if packet[2] == 0x83 {
            let name = Array("MX Master 3S".utf8)
            deliver([0x11,0xff,0x83,0xb5,0x61,1,UInt8(name.count)] + name)
            return kIOReturnSuccess
        }
        if mode == .fault { return kIOReturnNoDevice }
        if status {
            switch mode {
            case .held:
                precondition(release.wait(timeout: .now() + 20) == .success)
            case .boltBlocked: Thread.sleep(forTimeInterval: 3.8)
            case .blocked: Thread.sleep(forTimeInterval: 5.0)
            case .low: Thread.sleep(forTimeInterval: 0.20)
            case .late: Thread.sleep(forTimeInterval: 0.36)
            case .silent:
                state.withLock { $0.lateFrame = Array(packet.prefix(4)) + [9,4,0] }
                return kIOReturnSuccess
            case .replay:
                deliver(state.withLock { $0.lateFrame })
                return kIOReturnSuccess
            default: break
            }
        }
        let payload: [UInt8] = packet[2] == 0 ? [5,0,0] : status ? [mode == .normal || mode == .bolt ? 73 : 9,4,0] : [15,2,0]
        deliver(Array(packet.prefix(4)) + payload)
        return kIOReturnSuccess
    }
}

@MainActor final class Regression {
    let menu: BatteryMenu
    init(_ menu: BatteryMenu) { self.menu = menu }
    var now: Double { ProcessInfo.processInfo.systemUptime }
    var counts: Fake.Counts { Fake.state.withLock { $0 } }
    var mouse: Int? { menu.testReadings.first { $0.role == .mouse }?.percent }
    var keyboard: Int? { menu.testReadings.first { $0.role == .keyboard }?.percent }
    var maxGap = 0.0, ticks = 0
    func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
    func wait(_ condition: () -> Bool) async {
        let stop = now + 9
        let ms = counts.mode == .normal || counts.mode == .disconnected ? 1 : 10
        while !condition() { precondition(now < stop, "test timeout"); await pause(ms) }
    }
    func idle() async { await wait { !menu.testBusy } }
    func mode(_ mode: Fake.Mode) { Fake.state.withLock { $0.mode = mode } }
    func refresh(_ m: Fake.Mode) async {
        mode(m); menu.refresh(); await idle()
        precondition(keyboard == 84)
    }
    func cpu() -> Double {
        var u = rusage()
        getrusage(RUSAGE_SELF, &u)
        return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6
    }
    func sample(_ name: String) async {
        var info = task_vm_info_data_t()
        let size = MemoryLayout.size(ofValue:info)/4
        var count = mach_msg_type_number_t(size)
        let result = withUnsafeMutablePointer(to:&info) {
            $0.withMemoryRebound(to:integer_t.self,capacity:size) {
                task_info(mach_task_self_,task_flavor_t(TASK_VM_INFO),$0,&count)
            }
        }
        precondition(result == KERN_SUCCESS)
        let c = counts
        print("phase=\(name) footprintKiB=\(info.phys_footprint/1024) jobs=\(c.jobs) opened=\(c.opens) closed=\(c.closes) active=\(c.active) peak=\(c.peak) sends=\(c.sends) alerts=\(c.alerts)")
        let url = URL(fileURLWithPath:ProcessInfo.processInfo.environment["TEST_DIR"]!).appendingPathComponent("phase")
        try! Data(name.utf8).write(to:url,options:.atomic)
        await pause(name == "leaks" ? 4200 : 450)
    }
    func run() async {
        let old = AppInfo.version == "1.2.0"
        await idle()
        precondition(mouse == 73 && keyboard == 84)
        print("version=\(AppInfo.version) build=\(AppInfo.build) initial mouse=73 keyboard=84")
        if !old { await phaseTwo() }
        if ProcessInfo.processInfo.environment["BASELINE_ONLY"] == "1" {
            print("PASS: regression \(AppInfo.version)")
            return
        }
        let beat = Task { @MainActor in
            var t = now
            while !Task.isCancelled {
                await pause(20)
                let n = now
                maxGap = max(maxGap,n-t); ticks += 1; t = n
            }
        }
        await sample("initial")
        let initial = counts
        mode(.low); menu.refresh()
        await wait { counts.paused > initial.paused }
        menu.toggleDirect()
        if !old { precondition(mouse == nil && keyboard == 84) }
        await idle()
        print("off: mouse=\(mouse.map(String.init) ?? "--") native=\(keyboard!) jobs=\(counts.jobs-initial.jobs) alerts=\(counts.alerts)")
        precondition(old ? mouse == 9 && counts.alerts == 1 : mouse == nil && counts.alerts == 0)
        mode(.normal); menu.toggleDirect(); await idle()
        precondition(mouse == 73)
        await refresh(.bolt)
        precondition(mouse == 73 && menu.testReadings.contains { $0.transport == "Logi Bolt" })
        print("PASS: Bolt mouse 73%, native keyboard 84%")
        let started = now, used = cpu()
        mode(.blocked); menu.refresh()
        await pause(600)
        await sample("blocking")
        for _ in 0..<1000 { menu.refresh() }
        await pause(2100)
        await idle()
        let elapsed = now-started
        print(String(format:"5s send: elapsed=%.4f cpu=%.3f%% mainMaxGapMs=%.2f active=%d mouse=%@ native=%d",elapsed,100*(cpu()-used)/elapsed,maxGap*1000,counts.active,mouse.map(String.init) ?? "--",keyboard!))
        precondition(old ? elapsed >= 5 : elapsed < 3.65 && counts.active == 1 && mouse == nil)
        if !old {
            let stuck = counts
            for _ in 0..<100 { await refresh(.normal); precondition(mouse == nil) }
            precondition(counts.opens == stuck.opens && counts.sends == stuck.sends && counts.active == 1)
            print("PASS: 100 refreshes during blocked I/O, no new opens or sends")
        }
        await wait { counts.active == 0 }
        await refresh(.normal); precondition(mouse == 73)
        await refresh(.late)
        print("late +360ms after send start: mouse=\(mouse.map(String.init) ?? "--")")
        precondition(old ? mouse == 9 : mouse == nil)
        await refresh(.normal)
        await refresh(.silent)
        await refresh(.replay)
        print("previous frame during next status request: mouse=\(mouse.map(String.init) ?? "--")")
        precondition(old ? mouse == 9 : mouse == nil)
        if !old {
            await refresh(.normal)
            let base = counts
            mode(.low); menu.refresh()
            await wait { counts.paused > base.paused }
            mode(.normal)
            let switchStart = now, switchCPU = cpu()
            for _ in 0..<1000 { menu.toggleDirect() }
            await idle()
            print(String(format:"1000 toggles elapsed=%.4f CPU seconds=%.4f jobs=%d",now-switchStart,cpu()-switchCPU,counts.jobs-base.jobs))
            precondition(counts.enabled && mouse == 73 && counts.alerts == 0 && counts.jobs-base.jobs == 2)
            await sample("toggles")
            let stress = now, load = cpu(), jobs = counts.jobs
            for i in 1...1000 {
                let lost = i % 10 == 9
                await refresh(lost ? .disconnected : .normal)
                precondition(lost ? mouse == nil : mouse == 73)
                if i % 200 == 0 { await sample("refresh-\(i)") }
            }
            precondition(counts.jobs-jobs == 1000)
            print(String(format:"1000 refreshes 100 reconnects elapsed=%.4f CPU seconds=%.4f",now-stress,cpu()-load))
            let t = now
            for _ in 0..<10 { await refresh(.silent); precondition(mouse == nil) }
            print(String(format:"10 silent responses: elapsed=%.4f",now-t))
            for _ in 0..<5 { await refresh(.late); precondition(mouse == nil) }
            await refresh(.fault); precondition(mouse == nil)
            await refresh(.normal); precondition(mouse == 73)
            for i in 1...2 {
                let start = now
                await refresh(.boltBlocked)
                print(String(format:"Bolt timeout %d elapsed=%.4f",i,now-start))
                precondition(now-start < 3.65 && mouse == nil)
                await wait { counts.active == 0 }
                await refresh(.bolt)
                precondition(mouse == 73)
            }
            let start = now, sends = counts.sends
            await refresh(.slowOpen)
            print(String(format:"3.9s open elapsed=%.4f",now-start))
            precondition(now-start < 3.65 && mouse == nil)
            await wait { counts.active == 0 }
            precondition(counts.sends == sends)
            await refresh(.normal)
            precondition(mouse == 73 && counts.alerts == 0 && counts.peak == 1 && counts.opens == counts.closes)
            print("PASS: delayed replies, no response, send failure, delayed open, recovery")
            if !old && AppInfo.version != "1.2.1" { await heldIO() }
        }
        beat.cancel()
        print(String(format:"main heartbeat 20ms ticks=%d maxGap=%.3fms",ticks,maxGap*1000))
        await sample("final")
        let t = now, u = cpu()
        await pause(3000)
        print(String(format:"idle CPU %.4f%%",100*(cpu()-u)/(now-t)))
        await sample("leaks")
        print("PASS: regression \(AppInfo.version)")
    }
}

import ServiceManagement
import UserNotifications

extension Fake {
    @MainActor static var login: SMAppService.Status?
    static func record(_ request: UNNotificationRequest, withCompletionHandler completion: (@Sendable (Error?) -> Void)? = nil) {
        let fail = state.withLock { c in
            c.alerts += 1
            return c.failNotice
        }
        completion?(fail ? CocoaError(.fileWriteUnknown) : nil)
    }
    enum Slot { case offline, coarse, mouse, keyboard, silent }
    static func bolt(_ packet: [UInt8], _ deliver: ([UInt8]) -> Void) -> IOReturn {
        let name = packet[2] == 0x83
        let slot = name ? Int(packet[4]) - 0x60 : Int(packet[1])
        let type = state.withLock { c in
            if name { c.names.append(slot) } else if packet[2] == 0 { c.roots.append(slot) }
            return c.slots[slot]
        }
        guard let type else { return kIOReturnNoDevice }
        if name {
            let bytes = Array((type == .keyboard ? "MX Keys S" : "MX Master 3S").utf8)
            deliver([0x11,0xff,0x83,0xb5,packet[4],1,UInt8(bytes.count)] + bytes)
        } else if type == .offline {
            deliver([0x10,packet[1],0x8f,packet[2],packet[3],8,0])
        } else if type != .silent {
            let payload: [UInt8]
            if packet[2] == 0 { payload = [5,0,0] }
            else if packet[3] & 0xf0 == 0 { payload = [15,type == .coarse ? 0 : 2,0] }
            else { payload = [type == .keyboard ? 84 : 63,4,type == .coarse ? 1 : 0] }
            deliver(Array(packet.prefix(4)) + payload)
        }
        return kIOReturnSuccess
    }
}

extension Regression {
    func mixed(_ slots: [Int:Fake.Slot], native: Bool = true) async {
        Fake.state.withLock { c in
            c.slots = slots; c.roots = []; c.names = []; c.native = native
        }
        await refresh(.mixed)
        print("mixed names=\(counts.names) roots=\(counts.roots) mouse=\(mouse ?? -1) keyboard=\(keyboard ?? -1)")
    }
    func phaseTwo() async {
        let before = AppInfo.version == "1.2.1"
        await mixed([1:.offline,2:.mouse])
        precondition(before ? mouse == nil : mouse == 63)
        if !before {
            await mixed([1:.offline,2:.mouse])
            precondition(mouse == 63 && counts.roots == [2] && counts.names == [2])
        }
        await mixed([1:.mouse,2:.coarse])
        precondition(mouse == 63)
        await mixed([1:.coarse,2:.mouse])
        precondition(before ? mouse == nil : mouse == 63)
        if !before {
            await mixed([1:.keyboard,2:.offline,3:.coarse,4:.mouse,5:.mouse], native:false)
            precondition(mouse == 63 && !counts.roots.contains(5))
            await mixed([1:.keyboard,2:.silent,3:.mouse])
            precondition(mouse == 63 && !counts.roots.contains(1))
            await mixed([1:.coarse])
            precondition(mouse == nil && menu.testReadings.first { $0.role == .mouse }?.charge == .charging)
            await mixed([1:.offline,2:.offline])
            precondition(mouse == nil)
            let busy: [Int:Fake.Slot] = [1:.silent, 2:.silent, 3:.silent, 4:.silent, 6:.mouse]
            await mixed(busy)
            precondition(mouse == nil)
            await wait { counts.active == 0 }
            await pause(50)
            await mixed(busy)
            precondition(mouse == 63 && !counts.roots.contains(1))
            await mixed([6:.mouse])
            precondition(mouse == 63 && counts.roots == [6])
        }
        await refresh(.normal)
        let start = counts.jobs
        menu.simulateSleep()
        menu.simulateWake()
        let timer = menu.testTimer
        for _ in 0..<1000 { menu.simulateWake() }
        await idle()
        let jobs = counts.jobs-start
        print("1000 duplicate wakes jobs=\(jobs) sameTimer=\(timer === menu.testTimer)")
        precondition(before ? jobs == 2 : jobs == 1 && timer === menu.testTimer)
        if !before {
            let base = counts.jobs
            menu.refresh(); menu.simulateSleep()
            for _ in 0..<1000 { menu.simulateWake() }
            await idle()
            precondition(counts.jobs == base + 2 && mouse == 73)
            print("PASS: cancelled task followed by one wake refresh")
        }
        let pending = menu.testLogin(.requiresApproval)
        print("login pending menu=\(pending.0) settings=\(pending.1) title=\(pending.2)")
        precondition(pending.1 && pending.0 != before)
        if !before {
            for language in [AppLanguage.chinese,.english,.japanese] {
                menu.selectLanguage(language)
                precondition(menu.testMenu.item(withTitle: L("login.pending"))?.state == .on)
            }
            menu.selectLanguage(.system)
            for status in [SMAppService.Status.enabled,.notRegistered,.notFound] {
                let item = menu.testLogin(status)
                precondition(item.0 == item.1 && item.0 == (status == .enabled) && item.2 == L("login"))
            }
        }
        _ = menu.testLogin(nil)
        let n = counts.alerts
        menu.testNotice(15,.discharging)
        menu.testNotice(nil,.charging)
        menu.testNotice(18,.discharging)
        print("15%, charging unknown %, 18% alerts=\(counts.alerts-n)")
        precondition(counts.alerts-n == (before ? 1 : 2))
        if !before {
            menu.testNotice(18,.unknown)
            menu.testNotice(nil,.unknown)
            menu.testNotice(10,.discharging)
            menu.testNotice(9,.charging)
            menu.testNotice(5,.full)
            menu.testNotice(101,.unknown)
            menu.testNotice(-1,.discharging)
            precondition(counts.alerts == n+2)
            menu.testNotice(20,.unknown)
            menu.testNotice(20,.unknown,role:.keyboard)
            menu.testNotice(nil,.full)
            menu.testNotice(0,.discharging)
            menu.testNotice(21,.discharging)
            menu.testNotice(19,.discharging)
            precondition(counts.alerts == n+6)
            menu.testNotice(99,.discharging)
            Fake.state.withLock { $0.failNotice = true }
            menu.testNotice(12,.discharging)
            await pause(100)
            Fake.state.withLock { $0.failNotice = false }
            menu.testNotice(12,.discharging)
            precondition(counts.alerts == n+8)
            print("PASS: charging, full, unknown, thresholds, per-role suppression, delivery retry")
        }
        menu.testNotice(90,.discharging,role:.keyboard)
        menu.testNotice(90,.discharging)
        Fake.state.withLock { $0.alerts = 0 }
        print("PASS: phase two comparison \(AppInfo.version)")
    }
}

extension Regression {
    func heldIO() async {
        let start = now, tick = ticks, before = counts
        await refresh(.held)
        precondition(now-start < 3.65 && counts.active == 1 && mouse == nil)
        let blocked = counts
        for batch in 1...3 {
            for _ in 0..<100 { await refresh(.normal); precondition(mouse == nil) }
            await refresh(.disconnected)
            await sample("held-\(batch)")
            await pause(1800)
            precondition(counts.opens == blocked.opens && counts.sends == blocked.sends && counts.active == 1)
        }
        precondition(now-start > 10.2 && counts.jobs-before.jobs == 304)
        print(String(format:"held %.3fs requests=%d active=%d added sends=%d beats=%d",now-start,counts.jobs-before.jobs,counts.active,counts.sends-blocked.sends,ticks-tick))
        Fake.release.signal()
        await wait { counts.active == 0 }
        precondition(mouse == nil && counts.alerts == 0)
        // 仅缩短测试进程中现有计时器首次等待，验证由自动刷新入口恢复。
        let jobs = counts.jobs
        mode(.normal)
        menu.testTimer!.fireDate = Date(timeIntervalSinceNow: 0.25)
        await wait { counts.jobs > jobs }
        await idle()
        precondition(counts.jobs == jobs+1 && mouse == 73 && counts.alerts == 0)
        precondition(counts.peak == 1 && counts.opens == counts.closes && maxGap < 0.5)
        print("PASS: automatic timer recovery 73%, no stale alerts, peak=1, main gap under 500ms")
        for i in 1...3 { await pause(2500); await sample("cooldown-\(i)") }
    }
}
