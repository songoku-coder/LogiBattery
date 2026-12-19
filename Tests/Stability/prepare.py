"""在测试输出目录中替换系统边界，保留两版的查询、收发时限、结果发布和通知判断。"""
from pathlib import Path
import re, sys
src, out = map(Path, sys.argv[1:])
def splice(s, begin, end, new):
    a = s.index(begin)
    return s[:a] + new + s[s.index(end,a):]

s = (src/'Sources/Battery.swift').read_text()
s = splice(s, '        let manager = IOHIDManagerCreate', '        let candidates =', '''        let manager = 1
        _ = manager
        let direct = allowDirect && Fake.state.withLock { $0.enabled }
        let devices = Fake.devices()
''')
s = re.sub(r'\bIOHIDDevice\b','Int',s).replace('IOHIDDeviceGetProperty(', 'Fake.property(')
s = splice(s,'        let result = packet.withUnsafeBufferPointer','        guard result ==', '''        let result = Fake.send(packet) { frame in
            var data = frame
            data.withUnsafeMutableBufferPointer { self.receive(UInt32(frame[0]), $0.baseAddress!, $0.count) }
        }
''')
s = s.replace('IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))','Fake.open() ? kIOReturnSuccess : kIOReturnNoDevice')
s = s.replace('IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))','Fake.close()')
close = '' if 'defer { Fake.close() }' in s else '        defer { Fake.close() }\n'
s = splice(s,'        IOHIDDeviceRegisterInputReportCallback','        return read()', close + '''
        // 为无回复场景提供真实 RunLoop 等待条件，结束时释放。
        let keepAlive = CFRunLoopTimerCreateWithHandler(nil, CFAbsoluteTimeGetCurrent()+30, 0, 0, 0) { _ in }
        CFRunLoopAddTimer(loop, keepAlive, mode)
        defer { CFRunLoopTimerInvalidate(keepAlive) }
''')
assert 'IOHIDDevice' not in s and 'IOHIDManager' not in s
(out/'Battery.swift').write_text(s)
s = (src/'Sources/BatteryMenu.swift').read_text()
s = splice(s, '            #if WINDOW_TESTS\n            let found = WindowTests.read', '            var diagnostic:', '            Fake.state.withLock { $0.jobs += 1 }\n')
s = s.replace('            let summary = diagnostic\n            #endif','            let summary = diagnostic')
s = splice(s, '        #if !WINDOW_TESTS\n        guard useNotifications', '        for reading in readings', '        #if WINDOW_TESTS\n')
s = s.replace('notifications.add(UNNotificationRequest(', 'Fake.record(UNNotificationRequest(')
s = s.replace('= simulatedLogin ? .enabled : .notRegistered', '= Fake.login ?? (simulatedLogin ? .enabled : .notRegistered)')
s = s.replace('    @objc private func quit', '''
    var testBusy: Bool { task != nil }
    var testReadings: [Reading] { readings }
    func testLogin(_ status: SMAppService.Status?) -> (Bool, Bool, String) {
        Fake.login = status
        updateSettingsMenu()
        return (loginItem.state == .on, options.login || options.approval, loginItem.title)
    }
    func testNotice(_ percent: Int?, _ charge: Charge, role: DeviceRole = .mouse) {
        let previous = readings
        readings = [Reading(role: role, name: "Mock", transport: "", percent: percent, charge: charge)]
        notifyLow()
        readings = previous
    }
    @objc private func quit''')
(out/'BatteryMenu.swift').write_text(s)
s = (src/'Tests/WindowTests.swift').read_text()
s = s[:s.index('    static let calls =')].replace('values[key] = value ? 1 : 0','values[key] = value ? 1 : 0; if key == "HIDPPEnabled" { Fake.state.withLock { $0.enabled = value } }')
s += (Path(__file__).parent/'Regression.swift').read_text()
(out/'Regression.swift').write_text(s)
# 和项目原有窗口测试使用不同的实例锁。
s = (src/'Sources/Main.swift').read_text().replace('local.sun.logibattery.windowTests.', 'local.sun.logibattery.stability.')
(out/'Main.swift').write_text(s)
