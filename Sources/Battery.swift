import CoreGraphics
import Foundation
import IOKit.hid
import OSLog
import Synchronization

enum DeviceRole: String, CaseIterable, Sendable {
    case keyboard, mouse
}

enum Charge: Equatable, Sendable {
    case charging, full, discharging, unknown
}

struct Reading: Equatable, Sendable {
    let role: DeviceRole
    let name: String
    let transport: String
    let percent: Int?
    let charge: Charge
    var isDirect = false
}

enum BatterySource {
    static func percentage(_ value: Int?) -> Int? {
        guard let value, (0...100).contains(value) else { return nil }
        return value
    }

    static func classify(_ name: String, page: Int?, usage: Int?) -> DeviceRole? {
        let product = name.lowercased()
        if ["receiver", "接收器", "unifying", "dongle", "logi bolt"].contains(where: product.contains) { return nil }
        if ["mx keys", "keyboard", "mx mechanical"].contains(where: product.contains) { return .keyboard }
        if ["mx master", "mx anywhere", "mx ergo", "mouse", "lift", "trackball"].contains(where: product.contains) { return .mouse }
        guard page == 1 else { return nil }
        if usage == 6 { return .keyboard }
        if usage == 2 { return .mouse }
        return nil
    }

    static func nativePercentage(_ value: Int?, product: String, bluetooth: Bool, explicitlyFull: Bool) -> Int? {
        let model = product.lowercased()
        // Known MX Master BLE implementations can expose a static 100 via BAS.
        // A percentage of 100 is accepted from this fallback only with independent
        // full status; a real HID++ state-of-charge of 100 is always accepted.
        let suspect = model.contains("mx master 3") || model.contains("mx master 4")
        if bluetooth && suspect && value == 100 && !explicitlyFull { return nil }
        return percentage(value)
    }

    static func read(allowDirect: Bool = true, report: (HardwareDiagnostic) -> Void = { _ in }, cancelled: @escaping @Sendable () -> Bool) -> [Reading] {
        guard !cancelled() else { return [] }
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        // Enumeration only; the manager is never opened or registered for input events.
        IOHIDManagerSetDeviceMatching(manager, ["VendorID": 0x046d] as CFDictionary)
        // 即使枚举为空，也由本次后台刷新提供权限诊断，绘图无需再次预检。
        let optedIn = allowDirect && UserDefaults.standard.bool(forKey: "HIDPPEnabled")
        let direct = optedIn && CGPreflightListenEventAccess()
        if optedIn && !direct { report(.permission) }
        guard let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> else { return [] }
        let candidates = devices.compactMap(Candidate.init).sorted {
            if ($0.percent != nil) != ($1.percent != nil) { return $0.percent != nil }
            if ($0.charge == .unknown) != ($1.charge == .unknown) { return $0.charge != .unknown }
            return ($0.name, $0.transportSortKey, -$0.reportSize) < ($1.name, $1.transportSortKey, -$1.reportSize)
        }
        let native = DeviceRole.allCases.compactMap { role in
            candidates.first { $0.role == role }?.reading
        }
        guard !cancelled() else { return [] }
        guard direct, native.compactMap(\.percent).count < DeviceRole.allCases.count else { return native }

        // 仅隔离直读。原生枚举、结果发布和下一次刷新仍由原串行队列管理。
        let session = HIDSession(native: native)
        let snapshot = session.run {
            withExtendedLifetime(manager) {
                readDirect(candidates, devices: devices, session: session, cancelled: cancelled)
            }
        }
        guard !cancelled() else { return [] }
        if let summary = snapshot.summary {
            report(summary)
            Logger(subsystem: "local.sun.logibattery", category: "Bolt").notice("\(String(describing: summary), privacy: .public)")
        }
        return snapshot.readings
    }

    private static func readDirect(_ candidates: [Candidate], devices: Set<IOHIDDevice>,
                                   session: HIDSession, cancelled: () -> Bool) {
        let deadline = session.deadline
        guard !cancelled(), ProcessInfo.processInfo.systemUptime < deadline else { return }
        var results: [Reading] = DeviceRole.allCases.compactMap { role in
            guard !cancelled() else { return nil }
            let matches = candidates.filter { $0.role == role }
            guard let first = matches.first else { return nil }
            if first.percent != nil { return first.reading }
            // 只查最匹配的厂商接口，避免轮询休眠设备。
            if let vendor = matches.first(where: { $0.bluetooth && $0.vendorInterface && $0.reportSize >= 20 }),
               let data = HIDPPReader(vendor.device, deadline: deadline).read(cancelled: cancelled),
               !cancelled() {
                return Reading(role: role, name: vendor.name, transport: vendor.transport,
                               percent: data.percent, charge: data.charge == .unknown ? vendor.charge : data.charge, isDirect: true)
            }
            return first.reading
        }
        let missing = Set(DeviceRole.allCases.filter { role in !results.contains { $0.role == role && $0.percent != nil } })
        // Both active transports require the same explicit app opt-in and existing macOS permission.
        session.save(results)
        if !missing.isEmpty, !cancelled(), ProcessInfo.processInfo.systemUptime < deadline,
           let receiver = devices.filter(BoltBatteryProtocol.isVendorInterface)
            .min(by: { (usbLocation($0) ?? 0) < (usbLocation($1) ?? 0) }) {
            let reader = HIDPPReader(receiver, deadline: deadline)
            reader.readBolt(wanted: missing, cancelled: cancelled) { reading in
                if let i = results.firstIndex(where: { $0.role == reading.role }),
                   results[i].percent == nil {
                    if reading.percent != nil || (results[i].charge == .unknown && reading.charge != .unknown) {
                        results[i] = reading
                    }
                } else if !results.contains(where: { $0.role == reading.role }) {
                    results.append(reading)
                }
                // 后续槽位若阻塞，仍保留预算内已取得的有效结果。
                session.save(results)
            }
            guard !cancelled() else { return }
            session.save(results, summary: reader.boltSummary)
        }
    }

    private static func usbLocation(_ device: IOHIDDevice) -> Int? {
        (IOHIDDeviceGetProperty(device, "LocationID" as CFString) as? NSNumber)?.intValue
    }

    private struct Candidate {
        let device: IOHIDDevice
        let role: DeviceRole
        let name: String
        let transport: String
        // 保留 1.1.0 缺少 Transport 时的排序键，不将其用于显示。
        let transportSortKey: String
        let percent: Int?
        let charge: Charge
        let reportSize: Int
        let vendorInterface: Bool

        var bluetooth: Bool { transport.localizedCaseInsensitiveContains("bluetooth") }
        var reading: Reading {
            Reading(role: role, name: name, transport: transport, percent: percent, charge: charge)
        }

        init?(_ device: IOHIDDevice) {
            func prop(_ key: String) -> CFTypeRef? {
                IOHIDDeviceGetProperty(device, key as CFString)
            }
            func int(_ key: String) -> Int? {
                guard let raw = prop(key), CFGetTypeID(raw) == CFNumberGetTypeID(),
                      let number = raw as? NSNumber else { return nil }
                let value = number.doubleValue
                guard value.isFinite, value >= -65_536, value <= 65_536,
                      value.rounded(.towardZero) == value else { return nil }
                return Int(value)
            }
            func flag(_ key: String) -> Bool? {
                guard let raw = prop(key), let number = raw as? NSNumber else { return nil }
                if CFGetTypeID(raw) == CFBooleanGetTypeID() { return number.boolValue }
                guard let value = int(key), value == 0 || value == 1 else { return nil }
                return value == 1
            }
            let page = int("PrimaryUsagePage")
            guard let name = prop("Product") as? String, !name.isEmpty,
                  let role = BatterySource.classify(name, page: page, usage: int("PrimaryUsage")) else { return nil }
            self.device = device
            self.role = role
            self.name = name
            let rawTransport = prop("Transport") as? String
            transportSortKey = rawTransport ?? "未知"
            let transport = rawTransport ?? ""
            self.transport = transport
            self.reportSize = int("MaxOutputReportSize") ?? 0
            self.vendorInterface = (page ?? 0) >= 0xff00
            let full = flag("IsFullyCharged") == true
            let percent = ["BatteryPercent", "BatteryPercentage"].lazy.compactMap({ BatterySource.percentage(int($0)) }).first
            self.percent = BatterySource.nativePercentage(percent, product: name,
                             bluetooth: transport.localizedCaseInsensitiveContains("bluetooth"), explicitlyFull: full)
            if full {
                charge = .full
            } else if flag("IsCharging") == true || flag("BatteryIsCharging") == true {
                charge = .charging
            } else {
                // “Not charging” also occurs on external power and cannot prove discharging.
                charge = .unknown
            }
        }
    }
}

/// Minimal HID++ 2.0 read-only feature requests. No HID input beyond vendor report IDs is accepted.
/// Protocol reference: linux/drivers/hid/hid-logitech-hidpp.c (feature 0x1004).
enum HIDBatteryProtocol {
    static func match(_ data: [UInt8], index: UInt8, command: UInt8, address: UInt8 = 0xff) -> [UInt8]? {
        guard data.count >= 7, [0x10, 0x11, 0x12].contains(data[0]) else { return nil }
        let mirroredSlot = (1...6).contains(address) && data[1] == (address ^ 0xff)
        guard data[1] == address || mirroredSlot else { return nil }
        if [0xff, 0x8f].contains(data[2]) && data[3] == index && data[4] == command { return [] }
        guard data[2] == index, data[3] == command else { return nil }
        return Array(data.dropFirst(4))
    }

    static func featurePacket(short: Bool, address: UInt8, index: UInt8, command: UInt8, parameters: [UInt8]) -> [UInt8] {
        let size = short ? 7 : 20
        var packet: [UInt8] = [short ? 0x10 : 0x11, address, index, command] + parameters.prefix(size - 4)
        packet += Array(repeating: 0, count: size - packet.count)
        return packet
    }

    static func unified(capabilities: [UInt8], status: [UInt8]) -> (percent: Int?, charge: Charge)? {
        guard capabilities.count >= 2, status.count >= 3 else { return nil }
        let percent = capabilities[1] & 0x02 != 0 ? BatterySource.percentage(Int(status[0])) : nil
        let charge: Charge
        switch status[2] {
        case 0: charge = .discharging
        case 1, 2, 4: charge = .charging
        case 3: charge = .full
        default: charge = .unknown
        }
        // An explicit complete status is not converted to 100% when no percent was reported.
        return (percent, charge)
    }
}

/// Bolt receiver protocol metadata: Solaar docs/devices.md and public receiver implementation.
enum BoltBatteryProtocol {
    static func isVendorInterface(_ device: IOHIDDevice) -> Bool {
        func number(_ key: String) -> Int? {
            (IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber)?.intValue
        }
        let transport = IOHIDDeviceGetProperty(device, "Transport" as CFString) as? String
        return number("VendorID") == 0x046d && number("ProductID") == 0xc548
            && number("PrimaryUsagePage") == 0xff00 && number("PrimaryUsage") == 1
            && (number("MaxOutputReportSize") ?? 0) >= 20 && transport == "USB"
    }

    static func receiverReply(_ frame: [UInt8], operation: UInt8, register: UInt8, echo: [UInt8]) -> [UInt8]? {
        guard frame.count >= 7, [0x10, 0x11].contains(frame[0]), frame[1] == 0xff else { return nil }
        if frame[2] == 0x8f && frame[3] == operation && frame[4] == register { return [] }
        guard frame[2] == operation, frame[3] == register else { return nil }
        let payload = Array(frame.dropFirst(4))
        return payload.starts(with: echo) ? payload : nil
    }

    static func activeCount(_ payload: [UInt8]) -> Int? {
        guard payload.count >= 2, payload[1] <= 6 else { return nil }
        return Int(payload[1])
    }

    static func nameLength(_ initial: [UInt8]) -> Int? {
        guard initial.count >= 3, initial[2] > 0, initial[2] <= 28 else { return nil }
        return Int(initial[2])
    }

    static func name(_ initial: [UInt8], continuation: [UInt8] = []) -> String? {
        guard let count = nameLength(initial) else { return nil }
        let first = Array(initial.dropFirst(3).prefix(min(count, 13)))
        let second = Array(continuation.dropFirst(2).prefix(max(0, count - 13)))
        let bytes = first + second
        guard bytes.count == count, let text = String(bytes: bytes, encoding: .utf8),
              !text.isEmpty, !text.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return nil }
        return text
    }
}

// 同步 IOKit 调用没有取消句柄。超时只结束上层等待，不跨线程关闭仍在使用的设备。
// 直到原调用完成并释放回调和设备前，后续刷新只返回原生读数，不排队、不创建新工作线程。
private final class HIDSession: Sendable {
    private static let slot = DispatchSemaphore(value: 1)
    private static let io = DispatchQueue(label: "local.sun.logibattery.hid", qos: .utility)
    private static let budget = 3.4
    private let limit = DispatchTime.now() + budget
    let deadline = ProcessInfo.processInfo.systemUptime + budget
    typealias Snapshot = (readings: [Reading], summary: HardwareDiagnostic?)
    private let snapshot: Mutex<Snapshot>

    init(native: [Reading]) { snapshot = Mutex((native, nil)) }

    func save(_ readings: [Reading], summary: HardwareDiagnostic? = nil) {
        snapshot.withLock { value in
            if DispatchTime.now() < limit { value = (readings, summary) }
        }
    }

    func run(_ body: @escaping () -> Void) -> Snapshot {
        if Self.slot.wait(timeout: .now()) == .success {
            let work = DispatchWorkItem {
                defer { Self.slot.signal() }
                autoreleasepool { body() }
            }
            Self.io.async(execute: work)
            _ = work.wait(timeout: limit)
        }
        return snapshot.withLock { $0 }
    }
}

private final class HIDPPReader {
    private let device: IOHIDDevice
    private let deadline: TimeInterval
    private let mode = CFRunLoopMode(rawValue: "LogiBatteryBatteryOnly" as CFString)
    private let bytes = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private var pending: (([UInt8]) -> [UInt8]?)?
    private var reply: [UInt8]?
    // 跨会话继续轮换软件 ID，避免下一轮同一命令立即复用上一轮的标识。
    private static let nextID = Mutex<UInt8>(9)
    private var vendorReplies = 0
    private var acceptedReplies = 0
    private var waitFailures = 0
    private var writeFailures = 0
    private var openStatus: IOReturn?
    private var namedSlots = 0
    private var preciseReadings = 0
    private var rootReplies = 0
    private var longFallbacks = 0

    var boltSummary: HardwareDiagnostic {
        if let openStatus, openStatus != kIOReturnSuccess {
            return .openFailed(String(format: "0x%08X", UInt32(bitPattern: openStatus)))
        }
        return .bolt(namedSlots, preciseReadings, rootReplies, longFallbacks,
                     acceptedReplies, vendorReplies, waitFailures, writeFailures)
    }

    init(_ device: IOHIDDevice, deadline: TimeInterval) {
        self.device = device
        self.deadline = deadline
    }
    deinit { bytes.deallocate() }

    private func receive(_ id: UInt32, _ bytes: UnsafeMutablePointer<UInt8>, _ count: Int) {
        guard let pending, (6...64).contains(count) else { return }
        let data = Array(UnsafeBufferPointer(start: bytes, count: count))
        let ids: [UInt8] = [0x10, 0x11, 0x12]
        let report: [UInt8]
        if let first = data.first, ids.contains(first) {
            report = data
        } else if id <= 0xff, ids.contains(UInt8(id)) {
            report = [UInt8(id)] + data
        } else { return }
        vendorReplies += 1
        if let message = pending(report) { acceptedReplies += 1; reply = message }
    }

    private func transact(_ packet: [UInt8], match: @escaping ([UInt8]) -> [UInt8]?, wait: Double = 0.30, cancelled: () -> Bool) -> [UInt8]? {
        guard !cancelled(), ProcessInfo.processInfo.systemUptime < deadline else { return nil }
        let limit = min(deadline, ProcessInfo.processInfo.systemUptime + wait)
        pending = match
        reply = nil
        defer { pending = nil }
        let result = packet.withUnsafeBufferPointer {
            IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(packet[0]), $0.baseAddress!, $0.count)
        }
        guard result == kIOReturnSuccess else { writeFailures += 1; return nil }
        while !cancelled() && reply == nil {
            let remaining = limit - ProcessInfo.processInfo.systemUptime
            guard remaining > 0 else { break }
            if CFRunLoopRunInMode(mode, min(0.05, remaining), true) == .finished { break }
        }
        guard !cancelled() else { return nil }
        guard let reply, ProcessInfo.processInfo.systemUptime < limit else {
            waitFailures += 1
            return nil
        }
        return reply
    }

    private func featureRequest(address: UInt8, index: UInt8, function: UInt8, parameters: [UInt8],
                                cancelled: () -> Bool) -> [UInt8]? {
        let boltSlot = (1...6).contains(address)
        func send(short: Bool, wait: Double) -> [UInt8]? {
            let id = Self.nextID.withLock { next in
                defer { next = next == 15 ? 9 : next + 1 }
                return next
            }
            let command = function | id
            let packet = HIDBatteryProtocol.featurePacket(short: short, address: address, index: index,
                                                          command: command, parameters: parameters)
            return transact(packet, match: { HIDBatteryProtocol.match($0, index: index, command: command, address: address) },
                            wait: wait, cancelled: cancelled)
        }
        if boltSlot {
            if let returned = send(short: true, wait: 0.45) { return returned }
            // One bounded fallback only, with a different software ID so a delayed
            // reply to the first request cannot be accepted for the second.
            guard !cancelled(), ProcessInfo.processInfo.systemUptime < deadline else { return nil }
            longFallbacks += 1
            return send(short: false, wait: 0.55)
        }
        return send(short: false, wait: 0.30)
    }

    private func withDevice<T>(cancelled: () -> Bool, read: () -> T) -> T? {
        guard !cancelled(), ProcessInfo.processInfo.systemUptime < deadline,
              let loop = CFRunLoopGetCurrent() else { return nil }
        let opened = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        openStatus = opened
        guard opened == kIOReturnSuccess else { return nil }
        defer { IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone)) }
        guard !cancelled(), ProcessInfo.processInfo.systemUptime < deadline else { return nil }
        IOHIDDeviceRegisterInputReportCallback(device, bytes, 64, { context, result, _, kind, id, bytes, count in
            guard let context, result == kIOReturnSuccess, kind == kIOHIDReportTypeInput else { return }
            Unmanaged<HIDPPReader>.fromOpaque(context).takeUnretainedValue().receive(id, bytes, count)
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, loop, mode.rawValue)
        defer {
            IOHIDDeviceUnscheduleFromRunLoop(device, loop, mode.rawValue)
            IOHIDDeviceRegisterInputReportCallback(device, bytes, 64, nil, nil)
        }
        return read()
    }

    private func unified(address: UInt8, cancelled: () -> Bool) -> (percent: Int?, charge: Charge)? {
        guard let index = featureRequest(address: address, index: 0, function: 0, parameters: [0x10, 0x04, 0],
                                         cancelled: cancelled)?.first, index != 0 else { return nil }
        if (1...6).contains(address) { rootReplies += 1 }
        guard let capabilities = featureRequest(address: address, index: index, function: 0, parameters: [],
                                                cancelled: cancelled), !capabilities.isEmpty,
              let status = featureRequest(address: address, index: index, function: 0x10, parameters: [],
                                         cancelled: cancelled) else { return nil }
        return HIDBatteryProtocol.unified(capabilities: capabilities, status: status)
    }

    func read(cancelled: () -> Bool) -> (percent: Int?, charge: Charge)? {
        withDevice(cancelled: cancelled) { unified(address: 0xff, cancelled: cancelled) } ?? nil
    }

    // 只在内存保留搜索顺序，不缓存读数或设备标识。每次仍核实名称及类型。
    private struct SlotOrder {
        var preferred: [DeviceRole: UInt8] = [:]
        var start: UInt8 = 1
    }
    private static let order = Mutex(SlotOrder())

    func readBolt(wanted: Set<DeviceRole>, cancelled: () -> Bool, accept: (Reading) -> Void) {
        guard BoltBatteryProtocol.isVendorInterface(device) else { return }
        _ = withDevice(cancelled: cancelled) {
            func register(_ operation: UInt8, _ address: UInt8, _ parameters: [UInt8], echo: [UInt8]) -> [UInt8]? {
                var packet: [UInt8] = [0x10, 0xff, operation, address] + parameters
                packet += Array(repeating: 0, count: 7 - packet.count)
                return transact(packet, match: { BoltBatteryProtocol.receiverReply($0, operation: operation, register: address, echo: echo) },
                                wait: 0.18, cancelled: cancelled)
            }
            var order = Self.order.withLock { $0 }
            let priority = DeviceRole.allCases.filter(wanted.contains).compactMap { order.preferred[$0] }
            let rest = (UInt8(0)..<6).map { (order.start - 1 + $0) % 6 + 1 }
            var remaining = wanted
            defer {
                if !cancelled(), ProcessInfo.processInfo.systemUptime < deadline { order.start = 1 }
                Self.order.withLock { $0 = order }
            }
            for slot in priority + rest.filter({ !priority.contains($0) }) {
                guard !remaining.isEmpty, !cancelled(), ProcessInfo.processInfo.systemUptime < deadline else { break }
                // 上一轮若耗尽预算，下轮从后续槽位继续，避免前面的离线设备长期挡住后面的设备。
                order.start = slot % 6 + 1
                order.preferred = order.preferred.filter { $0.value != slot }
                let subregister = 0x60 + slot
                guard let first = register(0x83, 0xb5, [subregister, 1], echo: [subregister, 1]),
                      let length = BoltBatteryProtocol.nameLength(first) else { continue }
                let extra = length > 13 ? (register(0x83, 0xb5, [subregister, 2], echo: [subregister, 2]) ?? []) : []
                let leadingName = String(bytes: first.dropFirst(3).prefix(13), encoding: .utf8)
                let abbreviated = length > 13 ? leadingName.map { $0 + "…" } : nil
                guard let name = BoltBatteryProtocol.name(first, continuation: extra) ?? abbreviated,
                      !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
                      let role = BatterySource.classify(name, page: nil, usage: nil), remaining.contains(role) else { continue }
                namedSlots += 1
                guard let battery = unified(address: slot, cancelled: cancelled), !cancelled() else { continue }
                if battery.percent != nil {
                    preciseReadings += 1
                    remaining.remove(role)
                    order.preferred[role] = slot
                }
                accept(Reading(role: role, name: name, transport: "Logi Bolt", percent: battery.percent,
                               charge: battery.charge, isDirect: true))
            }
        }
    }
}
