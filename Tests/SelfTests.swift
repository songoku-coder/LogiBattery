import AppKit

@MainActor enum SelfTests {
    static func run() {
        let expected = [(0, Tone.critical), (9, .critical), (10, .critical), (20, .low), (99, .normal), (100, .normal)]
        func device(_ role: DeviceRole, _ value: Int?, _ charge: Charge = .unknown) -> Reading {
            Reading(role: role, name: "Fixture", transport: "Fixture", percent: value, charge: charge)
        }
        for (value, tone) in expected {
            let row = BarRow.make(.keyboard, reading: device(.keyboard, value))
            precondition(row.value == "\(value)%" && row.tone == tone)
        }
        precondition(BarRow.make(.mouse, reading: nil).tone == .missing)
        precondition(BarRow.make(.mouse, reading: device(.mouse, nil)).value == "--")
        precondition(BarRow.make(.mouse, reading: device(.mouse, -1)).value == "--")
        precondition(BarRow.make(.mouse, reading: device(.mouse, 101)).value == "--")
        precondition(BarRow.make(.mouse, reading: device(.mouse, 20, .charging)).tone == .charging)
        precondition(BarRow.make(.mouse, reading: device(.mouse, nil, .full)).value == "--")
        let rootResponse: [UInt8] = [0x11, 0xff, 0, 9, 5, 0, 0]
        precondition(HIDBatteryProtocol.match(rootResponse, index: 0, command: 9)?.first == 5)
        precondition(HIDBatteryProtocol.match(rootResponse, index: 0, command: 10) == nil)
        precondition(HIDBatteryProtocol.unified(capabilities: [15, 2], status: [0, 1, 0])?.percent == 0)
        precondition(HIDBatteryProtocol.unified(capabilities: [15, 0], status: [100, 8, 3])?.percent == nil)
        precondition(HIDBatteryProtocol.unified(capabilities: [15, 2], status: [60, 4, 2])?.charge == .charging)
        precondition(HIDBatteryProtocol.unified(capabilities: [15, 2], status: [255, 4, 2])?.percent == nil)
        precondition(BatterySource.classify("MX Keys S", page: nil, usage: nil) == .keyboard)
        precondition(BatterySource.classify("MX Master 3S", page: nil, usage: nil) == .mouse)
        precondition(BatterySource.classify("Logi Bolt Receiver", page: 1, usage: 6) == nil)
        precondition(BatterySource.read(cancelled: { true }).isEmpty)
        precondition(BatterySource.nativePercentage(100, product: "MX Master 3S", bluetooth: true, explicitlyFull: false) == nil)
        precondition(BatterySource.nativePercentage(100, product: "MX Master 3S", bluetooth: true, explicitlyFull: true) == 100)
        precondition(BatterySource.nativePercentage(100, product: "MX Keys S", bluetooth: true, explicitlyFull: false) == 100)
        let countFrame: [UInt8] = [0x10,0xff,0x81,0x02,0,2,0]
        precondition(BoltBatteryProtocol.receiverReply(countFrame, operation: 0x81, register: 0x02, echo: []) == [0,2,0])
        precondition(BoltBatteryProtocol.activeCount([0,2,0]) == 2)
        precondition(BoltBatteryProtocol.activeCount([0,7]) == nil)
        precondition(BoltBatteryProtocol.activeCount([0]) == nil)
        let first: [UInt8] = [0x61,1,14] + Array("MX Anywhere 3".utf8)
        let second: [UInt8] = [0x61,2] + Array("S".utf8)
        precondition(BoltBatteryProtocol.nameLength(first) == 14)
        precondition(BoltBatteryProtocol.name(first, continuation: second) == "MX Anywhere 3S")
        precondition(BoltBatteryProtocol.name(first) == nil)
        precondition(BoltBatteryProtocol.receiverReply([0x11,0xff,0x83,0xb5,0x62,2,0], operation: 0x83, register: 0xb5, echo: [0x61,2]) == nil)
        let boltHID: [UInt8] = [0x11,2,3,0x1b,42,4,0]
        precondition(HIDBatteryProtocol.match(boltHID,index: 3,command: 0x1b,address: 2)?.first == 42)
        precondition(HIDBatteryProtocol.match(boltHID,index: 3,command: 0x1b,address: 1) == nil)
        precondition(HIDBatteryProtocol.featurePacket(short: true, address: 2, index: 0, command: 9, parameters: [0x10,0x04,0]) == [0x10,2,0,9,0x10,0x04,0])
        precondition(HIDBatteryProtocol.featurePacket(short: false, address: 2, index: 0, command: 9, parameters: [0x10,0x04,0]).count == 20)
        precondition(HIDBatteryProtocol.match([0x11,0xfd,3,0x1b,42,4,0],index: 3,command: 0x1b,address: 2)?.first == 42)
        precondition(HIDBatteryProtocol.match([0x10,2,0x8f,3,0x1b,8,0],index: 3,command: 0x1b,address: 2) == [])
        let flag = CancelFlag()
        precondition(!flag.isCancelled())
        flag.cancel()
        precondition(flag.isCancelled())
        _ = NSApplication.shared
        RenderTests.run()
        var rowTransitions = 0, disconnectReconnectCycles = 0, draws = 0
        var previous: [BarRow] = []
        for i in 0..<1_100 {
            autoreleasepool {
                let lost = i % 10 == 0
                let percent = i % 101
                let rows = [BarRow.make(.keyboard, reading: lost ? nil : device(.keyboard, percent)),
                            BarRow.make(.mouse, reading: lost ? nil : device(.mouse, 100-percent, i % 2 == 0 ? .charging : .unknown))]
                if lost { precondition(rows.allSatisfy { $0.tone == .missing }) }
                if i % 10 == 1 { precondition(rows.allSatisfy { $0.tone != .missing }); disconnectReconnectCycles += 1 }
                if rows != previous { previous = rows; rowTransitions += 1 }
                if i % 7 == 0 {
                    let style: NSAppearance.Name = draws % 2 == 0 ? .aqua : .darkAqua
                    let image = BarLayout.image(rows: rows, height: 24, appearance: NSAppearance(named: style))
                    let width = BarLayout.width(rows, height: 24, showIcons: true)
                    precondition(image.size == CGSize(width: width, height: 24) && width < 54)
                    let pixels = Int(2 * width)
                    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: 48,
                                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
                    image.draw(in: NSRect(x: 0, y: 0, width: 2 * width, height: 48))
                    NSGraphicsContext.restoreGraphicsState()
                    precondition(bitmap.representation(using: .png, properties: [:])?.isEmpty == false)
                    func hasInk(_ yRange: Range<Int>) -> Bool {
                        yRange.contains { y in (0..<pixels).contains { x in (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.25 } }
                    }
                    precondition(hasInk(0..<24) && hasInk(24..<48), "Both rendered rows must contain foreground pixels")
                    draws += 1
                }
            }
        }
        precondition(disconnectReconnectCycles >= 100 && rowTransitions >= 100 && draws >= 100)
        do {
            guard let lock = SessionLock() else { fatalError("Quit other instances before self-test") }
            withExtendedLifetime(lock) { precondition(SessionLock() == nil) }
        }
        precondition(SessionLock() != nil)
        print("PASS: 41 boundary checks, 1100 mock refreshes, \(disconnectReconnectCycles) reconnects, \(draws) light/dark bitmap renders, single instance lock")
    }
}
