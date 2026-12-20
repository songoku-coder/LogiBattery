import AppKit

// 仅由 --self-test 进入，不打开状态栏或连接设备。
@MainActor enum RenderTests {
    private final class Button: NSButton {
        var writes = 0
        override var image: NSImage? { didSet { writes += 1 } }
    }

    static func run() {
        let icon = BarIcon(), gate = IconUpdates(), button = Button()
        let light = NSAppearance(named: .aqua)!, dark = NSAppearance(named: .darkAqua)!
        let missing = DeviceRole.allCases.map { BarRow.make($0, reading: nil) }
        precondition(missing.map(\.value) == ["--", "--"])
        var calls = 0, generated = 0
        @MainActor func render(_ rows: [BarRow], _ appearance: NSAppearance, _ h: CGFloat, _ scales: [CGFloat]) {
            calls += 1
            if icon.render(on: button, rows: rows, height: h, appearance: appearance, scales: scales) {
                generated += 1
            }
        }
        for _ in 0..<10_000 { render(missing, light, 24, [2]) }
        precondition(calls == 10_000 && generated == 1 && button.writes == 1)
        let first = button.image
        var submitted = 0
        for _ in 0..<10_000 {
            if gate.request({ render(missing, light, 24, [2]) }) { submitted += 1 }
        }
        precondition(submitted == 1 && calls == 10_000)
        let deadline = Date().addingTimeInterval(2)
        while calls == 10_000 && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        precondition(calls == 10_001 && generated == 1 && button.writes == 1 && button.image === first)
        print("PASS: 10000 states + 10000 appearance events, render=\(calls), generated=\(generated), image writes=\(button.writes), queued=\(submitted), remaining=\(10000 + submitted - calls)")

        var rows = [BarRow(role: .keyboard, value: "100%", tone: .normal),
                    BarRow(role: .mouse, value: "9%", tone: .critical)]
        render(rows, light, 24, [2])
        precondition(button.writes == 2)
        rows[0] = BarRow(role: .keyboard, value: "99%", tone: .normal)
        render(rows, light, 24, [2])
        precondition(button.writes == 3)
        rows[1] = BarRow(role: .mouse, value: "9%", tone: .charging)
        render(rows, light, 24, [2])
        precondition(button.writes == 4)
        render(rows, dark, 24, [2])
        precondition(button.writes == 5)
        render(rows, dark, 22, [2])
        precondition(button.writes == 6 && button.image?.size.height == 22)
        render(rows, dark, 22, [1])
        let width = BarLayout.width(rows, height: 22, showIcons: true)
        precondition(button.writes == 7 && button.image?.representations.first?.pixelsWide == Int(width))
        render(rows, dark, 22, [1, 2])
        let reps = button.image!.representations
        precondition(button.writes == 8 && reps.count == 2)
        precondition(reps.allSatisfy { $0 is NSBitmapImageRep && $0.size == CGSize(width: width, height: 22) })
        precondition(reps.map(\.pixelsWide).sorted() == [Int(width), Int(width)*2])
        render(missing, dark, 22, [1, 2])
        precondition(button.writes == 9 && button.toolTip == L("tooltip.row", DeviceRole.keyboard.label, "--") + L("tooltip.separator") + L("tooltip.row", DeviceRole.mouse.label, "--"))
        render(rows, dark, 22, [1, 2])
        precondition(button.writes == 10 && generated == 10)
        for show in [false, true] {
            precondition(icon.render(on: button, rows: rows, height: 22, appearance: dark, scales: [1, 2], showIcons: show))
            let cached = button.image!
            precondition(cached.size.width == (show ? width : width - 12))
            precondition(!icon.render(on: button, rows: rows, height: 22, appearance: dark, scales: [1, 2], showIcons: show))
            precondition(button.image === cached)
            for h in [CGFloat(20), 22, 24, 26] {
                for charging in [false, true] {
                    let sizes = (0...100).map { n -> CGFloat in
                        let pair = [BarRow(role: .keyboard, value: "\(n)%", tone: charging ? .charging : .normal), missing[1]]
                        return BarLayout.width(pair, height: h, showIcons: show)
                    }
                    precondition(Set(sizes).count == 1 && sizes[0] < 54)
                }
            }
        }
        precondition(button.writes == 12)
        print("PASS: mode cache, 0...100% stable widths at 20/22/24/26 pt, charging and normal")
        print("PASS: content, charging, appearance, height, scaling, bitmap-only reps, disconnect and recovery")
    }
}
