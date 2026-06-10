#!/usr/bin/env swift
// Renders the Dog World app icon (a shiba face on a meadow-sky squircle)
// into the asset catalog. Usage: swift make-icon.swift <AppIcon.appiconset>
import AppKit

let DESIGN: CGFloat = 1024

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha)
}

func draw(scale s: CGFloat, fullBleed: Bool) {
    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: x * s, y: y * s, width: w * s, height: h * s)
    }
    func oval(_ r: CGRect) -> NSBezierPath { NSBezierPath(ovalIn: r) }

    // Sky-to-meadow background; same squircle trick as R TV so the masked
    // iOS icon matches the Mac icon exactly.
    let sky = NSGradient(colors: [color(0x8ED1F2), color(0xBDE89C)])!
    if fullBleed {
        sky.draw(in: NSBezierPath(rect: rect(0, 0, 1024, 1024)), angle: -90)
        if let ctx = NSGraphicsContext.current?.cgContext {
            let k = 1024.0 / 824.0
            ctx.scaleBy(x: k, y: k)
            ctx.translateBy(x: -100 * s, y: -100 * s)
        }
    } else {
        let plate = NSBezierPath(roundedRect: rect(100, 100, 824, 824), xRadius: 185 * s, yRadius: 185 * s)
        sky.draw(in: plate, angle: -90)
    }

    // grass hill
    let hill = NSBezierPath()
    hill.move(to: CGPoint(x: 100 * s, y: 100 * s))
    hill.curve(to: CGPoint(x: 924 * s, y: 100 * s),
               controlPoint1: CGPoint(x: 320 * s, y: 330 * s),
               controlPoint2: CGPoint(x: 700 * s, y: 330 * s))
    hill.line(to: CGPoint(x: 924 * s, y: 100 * s))
    hill.close()
    if !fullBleed {
        let plate = NSBezierPath(roundedRect: rect(100, 100, 824, 824), xRadius: 185 * s, yRadius: 185 * s)
        NSGraphicsContext.current?.saveGraphicsState()
        plate.addClip()
        color(0x7DBE5C).setFill(); hill.fill()
        NSGraphicsContext.current?.restoreGraphicsState()
    } else {
        color(0x7DBE5C).setFill(); hill.fill()
    }

    let orange = color(0xD0843B)
    let cream = color(0xF4E7CD)
    let darkOrange = color(0xA8642B)

    // ears (behind head)
    for flip: CGFloat in [-1, 1] {
        let ear = NSBezierPath()
        let cx = 512 + flip * 178
        ear.move(to: CGPoint(x: (cx - flip * 60) * s, y: 660 * s))
        ear.curve(to: CGPoint(x: (cx + flip * 52) * s, y: 845 * s),
                  controlPoint1: CGPoint(x: (cx - flip * 60) * s, y: 760 * s),
                  controlPoint2: CGPoint(x: (cx + flip * 6) * s, y: 835 * s))
        ear.curve(to: CGPoint(x: (cx + flip * 92) * s, y: 640 * s),
                  controlPoint1: CGPoint(x: (cx + flip * 86) * s, y: 800 * s),
                  controlPoint2: CGPoint(x: (cx + flip * 102) * s, y: 700 * s))
        ear.close()
        orange.setFill(); ear.fill()
        // inner ear
        let inner = NSBezierPath()
        inner.move(to: CGPoint(x: (cx - flip * 18) * s, y: 680 * s))
        inner.curve(to: CGPoint(x: (cx + flip * 38) * s, y: 800 * s),
                    controlPoint1: CGPoint(x: (cx - flip * 18) * s, y: 740 * s),
                    controlPoint2: CGPoint(x: (cx + flip * 10) * s, y: 790 * s))
        inner.curve(to: CGPoint(x: (cx + flip * 62) * s, y: 668 * s),
                    controlPoint1: CGPoint(x: (cx + flip * 58) * s, y: 770 * s),
                    controlPoint2: CGPoint(x: (cx + flip * 66) * s, y: 700 * s))
        inner.close()
        cream.setFill(); inner.fill()
    }

    // head
    NSGraphicsContext.current?.cgContext.setShadow(
        offset: CGSize(width: 0, height: -10 * s), blur: 28 * s,
        color: NSColor.black.withAlphaComponent(0.25).cgColor)
    NSGradient(colors: [orange, darkOrange])!.draw(in: oval(rect(282, 290, 460, 420)), angle: -90)
    NSGraphicsContext.current?.cgContext.setShadow(offset: .zero, blur: 0, color: nil)

    // cream muzzle/cheeks area
    NSGradient(colors: [cream, color(0xE8D6B4)])!.draw(in: oval(rect(342, 280, 340, 250)), angle: -90)
    // cream brows
    cream.setFill()
    oval(rect(393, 612, 74, 48)).fill()
    oval(rect(557, 612, 74, 48)).fill()

    // eyes — small, almond, warm brown: realistic not cartoon
    let eyeBrown = color(0x33231A)
    for cx: CGFloat in [430, 594] {
        eyeBrown.setFill()
        oval(rect(cx - 27, 552, 54, 46)).fill()
        color(0xFFFFFF, 0.85).setFill()
        oval(rect(cx - 13, 577, 17, 13)).fill()
    }

    // snout + nose + mouth
    color(0x231F1D).setFill()
    oval(rect(478, 432, 68, 50)).fill()
    let mouth = NSBezierPath()
    mouth.move(to: CGPoint(x: 512 * s, y: 436 * s))
    mouth.line(to: CGPoint(x: 512 * s, y: 400 * s))
    mouth.curve(to: CGPoint(x: 462 * s, y: 372 * s),
                controlPoint1: CGPoint(x: 512 * s, y: 380 * s),
                controlPoint2: CGPoint(x: 484 * s, y: 368 * s))
    mouth.move(to: CGPoint(x: 512 * s, y: 400 * s))
    mouth.curve(to: CGPoint(x: 562 * s, y: 372 * s),
                controlPoint1: CGPoint(x: 512 * s, y: 380 * s),
                controlPoint2: CGPoint(x: 540 * s, y: 368 * s))
    mouth.lineWidth = 10 * s
    mouth.lineCapStyle = .round
    color(0x231F1D, 0.8).setStroke()
    mouth.stroke()

    // happy tongue
    let tongue = oval(rect(487, 340, 50, 44))
    color(0xE2766F).setFill(); tongue.fill()
}

func renderPNG(pixels: Int, fullBleed: Bool, to url: URL) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .calibratedRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw(scale: CGFloat(pixels) / DESIGN, fullBleed: fullBleed)
    NSGraphicsContext.current?.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

guard CommandLine.arguments.count == 2 else {
    fatalError("usage: make-icon.swift <AppIcon.appiconset>")
}
let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
renderPNG(pixels: 1024, fullBleed: true, to: outDir.appendingPathComponent("AppIcon1024.png"))
renderPNG(pixels: 1024, fullBleed: false, to: outDir.appendingPathComponent("AppIcon-mac-512@2x.png"))
renderPNG(pixels: 512, fullBleed: false, to: outDir.appendingPathComponent("AppIcon-mac-512.png"))
renderPNG(pixels: 256, fullBleed: false, to: outDir.appendingPathComponent("AppIcon-mac-256.png"))
print("icons written")
