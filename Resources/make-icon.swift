// アプリのアイコン（1024×1024 の PNG）を描くスクリプト
// 使い方: swift Resources/make-icon.swift 出力先.png
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"

func rgb(_ hex: Int, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// 座標は左上を原点にして考える
ctx.translateBy(x: 0, y: size)
ctx.scaleBy(x: 1, y: -1)

// ── 土台（macOS 標準の大きさ：824×824、角丸） ──
let base = NSRect(x: 100, y: 100, width: 824, height: 824)
let basePath = NSBezierPath(roundedRect: base, xRadius: 185, yRadius: 185)

NSGraphicsContext.saveGraphicsState()
let sh = NSShadow()
sh.shadowColor = rgb(0x000000, 0.28)
sh.shadowBlurRadius = 24
sh.shadowOffset = NSSize(width: 0, height: -10)
sh.set()
rgb(0x1E6FE0).setFill()
basePath.fill()
NSGraphicsContext.restoreGraphicsState()

NSGraphicsContext.saveGraphicsState()
basePath.addClip()
NSGradient(starting: rgb(0x5BC0FF), ending: rgb(0x1660D8))!.draw(in: base, angle: 90)
NSGraphicsContext.restoreGraphicsState()

// ── 左右2つの窓 ──
func folder(centerX: CGFloat, centerY: CGFloat, w: CGFloat) {
    let h = w * 0.72
    let x = centerX - w / 2, y = centerY - h / 2
    let tab = NSBezierPath(roundedRect: NSRect(x: x, y: y - h * 0.12, width: w * 0.42, height: h * 0.3),
                           xRadius: w * 0.06, yRadius: w * 0.06)
    rgb(0x3D8FE8).setFill(); tab.fill()
    let back = NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: w * 0.08, yRadius: w * 0.08)
    rgb(0x3D8FE8).setFill(); back.fill()
    let front = NSBezierPath(roundedRect: NSRect(x: x, y: y + h * 0.2, width: w, height: h * 0.8),
                             xRadius: w * 0.08, yRadius: w * 0.08)
    NSGradient(starting: rgb(0x8ED0FF), ending: rgb(0x5AAEF5))!.draw(in: front, angle: 90)
}

func window(x: CGFloat) {
    let r = NSRect(x: x, y: 250, width: 316, height: 430)
    let p = NSBezierPath(roundedRect: r, xRadius: 36, yRadius: 36)
    NSGraphicsContext.saveGraphicsState()
    let s = NSShadow()
    s.shadowColor = rgb(0x06275F, 0.35)
    s.shadowBlurRadius = 22
    s.shadowOffset = NSSize(width: 0, height: -8)
    s.set()
    rgb(0xFFFFFF).setFill(); p.fill()
    NSGraphicsContext.restoreGraphicsState()

    // タイトルバー
    NSGraphicsContext.saveGraphicsState()
    p.addClip()
    rgb(0xE9EEF5).setFill()
    NSRect(x: r.minX, y: r.minY, width: r.width, height: 62).fill()
    NSGraphicsContext.restoreGraphicsState()
    for (i, c) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
        rgb(c).setFill()
        NSBezierPath(ovalIn: NSRect(x: r.minX + 26 + CGFloat(i) * 32, y: r.minY + 21, width: 20, height: 20)).fill()
    }

    // 中身：フォルダ＋一覧の線
    folder(centerX: r.midX, centerY: r.minY + 175, w: 150)
    rgb(0xC9D5E4).setFill()
    for (i, lw) in [200.0, 160.0, 185.0].enumerated() {
        NSBezierPath(roundedRect: NSRect(x: r.midX - 100, y: r.minY + 290 + CGFloat(i) * 38, width: lw, height: 16),
                     xRadius: 8, yRadius: 8).fill()
    }
}

window(x: 178)
window(x: 530)

// ── 下の ⇄ 矢印 ──
rgb(0xFFFFFF).setStroke()
rgb(0xFFFFFF).setFill()
func arrow(y: CGFloat, toRight: Bool) {
    let x0: CGFloat = 400, x1: CGFloat = 624
    let line = NSBezierPath()
    line.lineWidth = 22
    line.lineCapStyle = .round
    line.move(to: NSPoint(x: toRight ? x0 : x0 + 30, y: y))
    line.line(to: NSPoint(x: toRight ? x1 - 30 : x1, y: y))
    line.stroke()
    let head = NSBezierPath()
    let tip = toRight ? x1 + 6 : x0 - 6
    let d: CGFloat = toRight ? -1 : 1
    head.move(to: NSPoint(x: tip, y: y))
    head.line(to: NSPoint(x: tip + d * 58, y: y - 36))
    head.line(to: NSPoint(x: tip + d * 58, y: y + 36))
    head.close()
    head.fill()
}
arrow(y: 752, toRight: true)
arrow(y: 822, toRight: false)

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("saved \(out)")
