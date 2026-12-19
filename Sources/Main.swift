import AppKit
import Darwin

final class SessionLock {
    private let fd: Int32
    init?() {
        #if WINDOW_TESTS
        let prefix = "local.sun.logibattery.windowTests."
        #else
        let prefix = "local.sun.logibattery."
        #endif
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent(prefix + String(getuid()) + ".lock").path
        let f = Darwin.open(path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard f >= 0 else { return nil }
        guard flock(f, LOCK_EX | LOCK_NB) == 0 else { Darwin.close(f); return nil }
        fd = f
    }
    deinit { Darwin.close(fd) }
}

@main enum Main {
    @MainActor static func main() {
        #if WINDOW_TESTS
        if CommandLine.arguments.contains("--persistence") {
            LanguageTests.persistence(CommandLine.arguments.last!)
            return
        }
        #endif
        if CommandLine.arguments.contains("--probe") {
            let found = BatterySource.read(allowDirect: false) { false }
            for role in DeviceRole.allCases {
                guard let r = found.first(where: { $0.role == role }) else {
                    print(L("probe", role.label, L("missing")))
                    continue
                }
                let info = [r.name, r.connection, r.percent.map { "\($0)%" } ?? "--", r.charge.label]
                print(L("probe", role.label, info.joined(separator: " | ")))
            }
            return
        }
        if CommandLine.arguments.contains("--self-test") {
            SelfTests.run()
            return
        }
        if CommandLine.arguments.contains("--lock-check") {
            guard let a = SessionLock() else { exit(75) }
            withExtendedLifetime(a) { print("lock acquired") }
            return
        }
        guard let lock = SessionLock() else { exit(75) }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = BatteryMenu()
        app.delegate = delegate
        if CommandLine.arguments.contains("--smoke-test") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 75) { NSApp.terminate(nil) }
        }
        withExtendedLifetime((lock, delegate)) { app.run() }
    }
}
