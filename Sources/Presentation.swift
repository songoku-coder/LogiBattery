import AppKit
import Synchronization

enum Tone: Equatable { case normal, low, critical, charging, missing
    var color: NSColor {
        switch self {
        case .normal: return .labelColor
        case .low: return .systemOrange
        case .critical: return .systemRed
        case .charging: return .systemGreen
        case .missing: return .secondaryLabelColor
        }
    }
}
struct BarRow: Equatable {
    let role: DeviceRole
    let value: String
    let tone: Tone
    static func make(_ role: DeviceRole, reading: Reading?) -> Self {
        let valid = reading?.percent.flatMap { (0...100).contains($0) ? $0 : nil }
        let tone: Tone
        if reading?.charge == .charging { tone = .charging }
        else if let valid { tone = valid <= 10 ? .critical : valid <= 20 ? .low : .normal }
        else { tone = .missing }
        return Self(role: role, value: valid.map { "\($0)%" } ?? "--", tone: tone)
    }
}
extension DeviceRole {
    @MainActor var label: String { self == .keyboard ? L("keyboard") : L("mouse") }
    var symbol: String { self == .keyboard ? "keyboard" : "magicmouse" }
}
extension Charge {
    @MainActor var label: String {
        switch self {
        case .charging: return L("charging")
        case .full: return L("full")
        case .discharging: return L("discharging")
        case .unknown: return L("unknown")
        }
    }
}
@MainActor enum BarLayout {
    static func rowHeight(_ height: CGFloat) -> CGFloat { floor(min(max(height, 20), 26) / 2) }
    // 每种字号按 100% 留足一列，只有实际充电时才加入闪电列。
    static func width(_ rows: [BarRow], height: CGFloat, showIcons: Bool) -> CGFloat {
        let font = numberFont(rowHeight(height))
        let digits = ceil(("100%" as NSString).size(withAttributes: [.font: font]).width)
        return 2 + (showIcons ? 12 : 0) + digits + (rows.contains { $0.tone == .charging } ? 7 : 0)
    }
    private static func numberFont(_ h: CGFloat) -> NSFont {
        .monospacedSystemFont(ofSize: min(11, h - 1), weight: .semibold)
    }

    private static func draw(rows: [BarRow], rect: CGRect, showIcons: Bool, scale: CGFloat) {
        let h = rowHeight(rect.height), font = numberFont(h)
        let widths = rows.map { ($0.value as NSString).size(withAttributes: [.font: font]).width }
        let textWidth = widths.max() ?? 0
        let charging = rows.contains { $0.tone == .charging }
        let column = showIcons ? CGFloat(12) : 0
        func snap(_ x: CGFloat) -> CGFloat { (x * scale).rounded() / scale }
        let start = snap((rect.width - textWidth - column - (charging ? 7 : 0)) / 2) + column
        for (i, row) in rows.enumerated() {
            let y = rect.minY + CGFloat(1-i)*h
            // 按可见轮廓居中。键盘保持 12 pt 图框，鼠标去掉上下的透明边缘后等比适配行高。
            func symbol(_ name: String, center: CGFloat) {
                let s = NSImage.SymbolConfiguration(pointSize: h - 2, weight: .medium)
                    .applying(.init(paletteColors: [row.tone.color]))
                guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                        .withSymbolConfiguration(s) else { return }
                let size = image.size
                let factor = name == "keyboard" ? 12 / size.width
                    : (h - (name == "bolt.fill" ? 2 : 1)) / (size.height - 2)
                let w = size.width * factor, height = size.height * factor
                image.draw(in: CGRect(x: snap(center - w/2), y: snap(y + (h - height)/2 + 0.5),
                                      width: w, height: height))
            }
            if showIcons {
                // 鼠标比键盘窄，次要颜色的抗锯齿边缘更淡，各补偿半点。
                let center = start - 6 + (row.tone == .missing ? 0.5 : 0)
                if row.role == .keyboard { symbol("keyboard", center: center) }
                else { symbol("computermouse", center: center + 0.5) }
            }
            // 有图标时对齐首位，纯数字时对齐百分号，整组居中。
            let x = showIcons ? start + (row.value == "--" && row.tone == .charging ? 0.5 : 0)
                              : snap(start + textWidth - widths[i])
            (row.value as NSString).draw(at: CGPoint(x: x, y: y + (h - (font.ascender - font.descender))/2),
                                         withAttributes: [.font: font, .foregroundColor: row.tone.color])
            if row.tone == .charging { symbol("bolt.fill", center: x + widths[i] + 4.5) }
        }
    }
    static func image(rows: [BarRow], height: CGFloat, appearance: NSAppearance?, scales: [CGFloat] = [2], showIcons: Bool = true) -> NSImage {
        let size = CGSize(width: width(rows, height: height, showIcons: showIcons), height: 2 * rowHeight(height))
        let image = NSImage(size: size)
        // 将绘图限制在主执行器，AppKit 副本只需读取完成的像素。
        for scale in scales {
            guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil,
                    pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                  let context = NSGraphicsContext(bitmapImageRep: bitmap) else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            context.cgContext.scaleBy(x: scale, y: scale)
            let paint = { draw(rows: rows, rect: CGRect(origin: .zero, size: size), showIcons: showIcons, scale: scale) }
            if let appearance { appearance.performAsCurrentDrawingAppearance(paint) }
            else { paint() }
            NSGraphicsContext.restoreGraphicsState()
            bitmap.size = size
            image.addRepresentation(bitmap)
        }
        return image
    }
}

// KVO 回调入队前合并。执行时读取最新状态，不保存每次变化的快照。
final class IconUpdates: Sendable {
    private let pending = Mutex(false)

    @discardableResult
    func request(_ update: @escaping @MainActor @Sendable () -> Void) -> Bool {
        let alreadyQueued = pending.withLock { flag in
            let previous = flag
            flag = true
            return previous
        }
        guard !alreadyQueued else { return false }
        DispatchQueue.main.async { [self] in
            pending.withLock { $0 = false }
            update()
        }
        return true
    }
}

@MainActor final class BarIcon {
    private struct State: Equatable {
        let rows: [BarRow]
        let showIcons: Bool
        let height: CGFloat
        let appearance: NSAppearance.Name?
        let colors: [NSColor]
        let scales: [CGFloat]
    }
    private var last: State?

    @discardableResult
    func render(on button: NSButton, rows: [BarRow], height: CGFloat,
                appearance: NSAppearance, scales: [CGFloat], showIcons: Bool = true) -> Bool {
        var colors: [NSColor] = []
        appearance.performAsCurrentDrawingAppearance {
            colors = rows.map { $0.tone.color.usingColorSpace(.sRGB) ?? $0.tone.color }
        }
        let state = State(rows: rows, showIcons: showIcons, height: BarLayout.rowHeight(height),
                          appearance: appearance.bestMatch(from: [.aqua, .darkAqua]),
                          colors: colors, scales: scales)
        guard state != last else { return false }
        let image = BarLayout.image(rows: rows, height: height, appearance: appearance, scales: scales, showIcons: showIcons)
        guard image.representations.count == scales.count else { return false }
        last = state
        button.image = image
        describe(button, rows)
        return true
    }

    func describe(_ button: NSButton, _ rows: [BarRow]) {
        let summary = rows.map {
            L($0.tone == .charging ? "tooltip.charging" : "tooltip.row", $0.role.label, $0.value)
        }.joined(separator: L("tooltip.separator"))
        button.toolTip = summary
        button.setAccessibilityLabel(summary)
    }
}
