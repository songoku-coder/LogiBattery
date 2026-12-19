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
    static let width: CGFloat = 54
    static func rowHeight(_ height: CGFloat) -> CGFloat { floor(min(max(height, 20), 26) / 2) }
    static func attributes(_ row: BarRow, _ h: CGFloat) -> [NSAttributedString.Key: Any] {
        [.font: NSFont.monospacedSystemFont(ofSize: min(11, h - 1), weight: .semibold), .foregroundColor: row.tone.color]
    }
    static func draw(rows: [BarRow], rect: CGRect) {
        let h = rowHeight(rect.height), baseline = floor((rect.height - 2*h)/2)
        for (i, row) in rows.enumerated() {
            let y = rect.minY + baseline + CGFloat(1-i)*h
            let font = NSFont.monospacedSystemFont(ofSize: min(11, h - 1), weight: .semibold)
            let text = row.value as NSString
            let a = attributes(row, h)
            let sz = text.size(withAttributes: a)
            let s = NSImage.SymbolConfiguration(pointSize: h - 2, weight: .medium)
                .applying(.init(paletteColors: [row.tone.color]))
            NSImage(systemSymbolName: row.role.symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(s)?.draw(in: CGRect(x: 2, y: y+1, width: 12, height: h-2))
            text.draw(at: CGPoint(x: 44-sz.width, y: y + (h - (font.ascender - font.descender))/2), withAttributes: a)
            if row.tone == .charging {
                NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)?
                    .withSymbolConfiguration(s)?.draw(in: CGRect(x: 45, y: y+1, width: 7, height: h-2))
            }
        }
    }
    static func image(rows: [BarRow], height: CGFloat, appearance: NSAppearance?, scales: [CGFloat] = [2]) -> NSImage {
        let size = CGSize(width: width, height: 2 * rowHeight(height))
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
            let paint = { draw(rows: rows, rect: CGRect(origin: .zero, size: size)) }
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
        let height: CGFloat
        let appearance: NSAppearance.Name?
        let colors: [NSColor]
        let scales: [CGFloat]
    }
    private var last: State?

    @discardableResult
    func render(on button: NSButton, rows: [BarRow], height: CGFloat,
                appearance: NSAppearance, scales: [CGFloat]) -> Bool {
        var colors: [NSColor] = []
        appearance.performAsCurrentDrawingAppearance {
            colors = rows.map { $0.tone.color.usingColorSpace(.sRGB) ?? $0.tone.color }
        }
        let state = State(rows: rows, height: BarLayout.rowHeight(height),
                          appearance: appearance.bestMatch(from: [.aqua, .darkAqua]),
                          colors: colors, scales: scales)
        guard state != last else { return false }
        let image = BarLayout.image(rows: rows, height: height, appearance: appearance, scales: scales)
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
