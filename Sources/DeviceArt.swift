import AppKit

// 全部路径以 240 × 126 的画板为基准。每种设备只栅格化一次。
@MainActor enum DeviceArt {
    private static let keyboard = rasterize(drawKeyboard)
    private static let mouse = rasterize(drawMouse)
    static func image(_ role: DeviceRole) -> NSImage { role == .keyboard ? keyboard : mouse }

    private static func rasterize(_ draw: @MainActor (CGContext) -> Void) -> NSImage {
        let size = NSSize(width: 240, height: 126)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 720, pixelsHigh: 378,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let c = context.cgContext
        c.translateBy(x: 0, y: 378)
        c.scaleBy(x: 3, y: -3)
        draw(c)
        NSGraphicsContext.restoreGraphicsState()
        rep.size = size
        let image = NSImage(size: size)
        image.addRepresentation(rep)
        return image
    }

    private static func ink(_ v: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: v * 0.93, green: v * 0.97, blue: v, alpha: alpha)
    }
    private static func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
    }
    private static func paint(_ c: CGContext, _ path: CGPath, _ shades: [CGFloat], diagonal: Bool = false) {
        c.saveGState()
        c.addPath(path)
        c.clip()
        let rect = path.boundingBoxOfPath
        let ramp = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                              colors: shades.map { ink($0) } as CFArray, locations: nil)!
        c.drawLinearGradient(ramp, start: rect.origin,
                             end: CGPoint(x: diagonal ? rect.maxX : rect.minX, y: rect.maxY), options: [])
        c.restoreGState()
    }
    private static func fill(_ c: CGContext, _ path: CGPath, _ color: CGColor) {
        c.addPath(path)
        c.setFillColor(color)
        c.fillPath()
    }
    private static func line(_ c: CGContext, _ path: CGPath, _ color: CGColor, _ width: CGFloat) {
        c.addPath(path)
        c.setStrokeColor(color)
        c.setLineWidth(width)
        c.strokePath()
    }
    private static func base(_ c: CGContext, _ path: CGPath) {
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -4), blur: 15, color: ink(0, 0.42))
        fill(c, path, ink(0.12))
        c.restoreGState()
    }
    private static func drawKeyboard(_ c: CGContext) {
        c.translateBy(x: 120, y: 63)
        c.rotate(by: -0.065)
        c.translateBy(x: -120, y: -63)
        base(c, box(5, 30, 230, 71, 6))
        paint(c, box(5, 28, 230, 72, 6), [0.52, 0.14, 0.22])
        let plate = box(5, 27, 230, 71, 6)
        paint(c, plate, [0.52, 0.33, 0.22], diagonal: true)
        line(c, plate, ink(0.76, 0.72), 0.55)
        func key(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ title: String) {
            fill(c, box(x - 0.45, y - 0.4, w + 0.9, h + 1.45, 2.2), ink(0.09))
            let top = box(x, y, w, h, 1.85)
            paint(c, top, [0.37, 0.25])
            line(c, top, ink(0.75, 0.55), 0.3)
            if h > 7 && w < 12 {
                fill(c, box(x+1, y+0.8, w-2, h-1.6, 4), ink(0.12, 0.22))
            }
            c.saveGState()
            c.translateBy(x: x+w/2, y: y+h/2)
            c.scaleBy(x: 1, y: -1)
            let a: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: title.count > 1 ? 2.35 : 3.6, weight: .medium),
                                                    .foregroundColor: NSColor.white.withAlphaComponent(0.86)]
            let size = (title as NSString).size(withAttributes: a)
            (title as NSString).draw(at: NSPoint(x: -size.width/2, y: -size.height/2), withAttributes: a)
            c.restoreGState()
        }
        for i in 0..<21 {
            key(9+CGFloat(i)*10.65, 31, 8.8, 6.2, i == 0 ? "esc" : i < 13 ? "F\(i)" : "•")
        }
        let rows: [[String]] = [
            ["~","1","2","3","4","5","6","7","8","9","0","-","=","delete"],
            ["tab", "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "[", "]", "|"],
            ["caps", "A", "S", "D", "F", "G", "H", "J", "K", "L", ";", "'", "return"],
            ["shift", "Z", "X", "C", "V", "B", "N", "M", ",", ".", "/", "shift"],
            ["fn","ctrl","opt","cmd","","cmd","opt","◀","▲","▶"]
        ]
        let spans: [[CGFloat]] = [[1,2], [1.5,1.5], [1.8,2.2], [2.3,2.7], [1,1,1.25,1.5,5.5,1.5,1.25,1,1,1]]
        let pad = ["789−","456+","123=","0.↵ "]
        for r in 0..<5 {
            let y = 39.6 + CGFloat(r)*11
            var x: CGFloat = 9
            for (i, text) in rows[r].enumerated() {
                let units: CGFloat = r == 4 ? spans[r][i] : i == 0 ? spans[r][0] : i == rows[r].count-1 ? spans[r][1] : 1
                key(x, y, units*10.45-1.7, 9, text)
                x += units*10.45
            }
            for i in 0..<2 {
                key(168 + CGFloat(i)*10.4, y, 8.6, 9, ["↖","↗","↑","↓","↘","↙","◀","▶","▼","▲"][r*2+i])
            }
            let labels: [String] = r == 0 ? ["/","*","−","+"] : Array(pad[r-1]).map { String($0) }
            for i in 0..<4 {
                key(190+CGFloat(i)*10.45, y, 8.75, 9, labels[i])
            }
        }
    }

    private static func drawMouse(_ c: CGContext) {
        c.translateBy(x: 120, y: 63)
        c.rotate(by: 0.33)
        c.translateBy(x: -120, y: -63)
        func path(_ x: CGFloat, _ y: CGFloat, _ curves: [[CGFloat]]) -> CGPath {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: x, y: y))
            for v in curves {
                p.addCurve(to: CGPoint(x: v[4], y: v[5]), control1: CGPoint(x: v[0], y: v[1]),
                           control2: CGPoint(x: v[2], y: v[3]))
            }
            return p
        }
        let shell = path(98,23, [[102,7,140,3,151,19],[159,32,165,83,155,102],[146,118,122,121,105,111],
                                   [95,105,91,101,79,96],[67,90,77,78,86,68],[96,57,91,38,98,23]])
        base(c, shell)
        paint(c, shell, [0.36, 0.15, 0.08])
        line(c, shell, ink(0.54), 0.7)
        let thumb = path(97,33, [[95,56,98,60,80,81],[70,97,107,104,116,110],[103,89,109,51,97,33]])
        paint(c, thumb, [0.37, 0.12, 0.32, 0.16], diagonal: true)
        c.saveGState()
        c.addPath(thumb)
        c.clip()
        for i in 0..<17 {
            let a = CGFloat(i)*4 + 36
            line(c, path(80,a+18,[[90,a+23,98,a,113,a]]), ink(0.64,0.22),0.6)
        }
        c.restoreGState()
        let palm = path(101,24, [[110,10,145,11,151,21],[158,34,163,79,155,98],
                                  [150,114,119,122,109,100],[103,87,110,70,102,53],[98,45,97,34,101,24]])
        paint(c, palm, [0.38,0.28,0.19,0.125], diagonal: true)
        line(c, palm, ink(0.55,0.7),0.6)
        let left = path(99,25, [[100,15,112,11,124,11],[125,23,126,41,125,48],[116,49,110,52,102,57],[98,48,96,35,99,25]])
        let right = path(129,11, [[140,10,150,14,152,23],[155,32,156,40,157,51],[149,48,141,47,131,47],[129,36,129,21,129,11]])
        for button in [left,right] {
            paint(c, button, [0.49,0.32,0.23], diagonal: true)
            line(c, button, ink(0.1),0.9)
        }
        fill(c, box(120.8,16,11.4,25,5.7),ink(0.08))
        paint(c, box(122.3,18,8.4,20,4),[0.48,0.95,0.51,0.24])
        for i in 0..<14 {
            fill(c,box(122.8,20+CGFloat(i)*1.2,7.4,0.5,0.2),ink(0.14,0.7))
        }
        fill(c,box(123,49,9,14,4.5), ink(0.09))
        paint(c,box(124,50,7,11,3.5),[0.41,0.22])
        fill(c,box(93,44,8,19,4),ink(0.07))
        paint(c,box(94,45,5.8,16,2.9),[0.45,0.83,0.31],diagonal:true)
        for i in 0..<10 { fill(c,box(94.5,46+CGFloat(i)*1.45,5,0.55,0.25),ink(0.2)) }
        for y: CGFloat in [64,74] { paint(c,box(95,y,6,9,2.5),[0.4,0.08],diagonal:true) }
        fill(c, box(101,65,1.8,3.4,0.9), CGColor(srgbRed: 0.51, green: 0.95, blue: 0.84, alpha: 1))
    }
}
