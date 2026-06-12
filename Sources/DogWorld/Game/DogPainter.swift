import CoreGraphics
import Foundation
import SpriteKit

extension CoatColor {
    var cg: CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }

    func cg(_ alpha: Double) -> CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}

/// Paints every body part of a breed into crisp textures using pure
/// CoreGraphics (gradients + fur strokes), so dogs read as realistic
/// illustrations rather than flat cartoons. All parts are drawn facing
/// right; DogNode mirrors the whole rig to face left.
@MainActor
struct DogPainter {
    let breed: Breed

    // Reference skeleton in points, scaled by the breed's body spec.
    var bodyLen: CGFloat { 150 * breed.body.bodyLength }
    var bodyHt: CGFloat { 78 * breed.body.bodyBulk }
    var legLen: CGFloat { 66 * breed.body.legLength }
    var legW: CGFloat { 15 * breed.body.legThickness }
    var neckLen: CGFloat { 22 * breed.body.neckLength }
    var headR: CGFloat { 34 * breed.body.headSize }
    var snoutLen: CGFloat { 26 * breed.body.snoutLength }

    private var p: CoatPalette { breed.palette }
    private var fluffy: Bool { breed.body.furStyle == .fluffy }
    private var curly: Bool { breed.body.furStyle == .curly }

    // MARK: - Canvas

    /// Shared CG canvas → SKTexture used by every painter in the game.
    static func canvas(_ size: CGSize, draw: (CGContext) -> Void) -> SKTexture {
        let scale: CGFloat = 2
        let ctx = CGContext(
            data: nil,
            width: max(2, Int(size.width * scale)), height: max(2, Int(size.height * scale)),
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: scale, y: scale)
        draw(ctx)
        let tex = SKTexture(cgImage: ctx.makeImage()!)
        tex.filteringMode = .linear
        return tex
    }

    private func texture(_ size: CGSize, draw: (CGContext) -> Void) -> SKTexture {
        Self.canvas(size, draw: draw)
    }

    private func fillGradient(
        _ ctx: CGContext, path: CGPath, top: CGColor, bottom: CGColor,
        from start: CGPoint, to end: CGPoint
    ) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let gradient = CGGradient(
            colorsSpace: nil, colors: [top, bottom] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(
            gradient, start: start, end: end,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    /// Roughen a silhouette with same-color tufts so thick coats (samoyed,
    /// husky) and curls (poodle) don't look vacuum-sealed.
    private func tuft(_ ctx: CGContext, along points: [CGPoint], radius: CGFloat, color: CGColor) {
        ctx.setFillColor(color)
        var seed: UInt64 = 88
        for pt in points {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let jitter = CGFloat(seed % 7) - 3
            ctx.fillEllipse(in: CGRect(
                x: pt.x - radius + jitter, y: pt.y - radius,
                width: radius * 2, height: radius * 2))
        }
    }

    /// Short directional strokes that read as a real coat: slightly darker
    /// and lighter hairs layered over the base fill, following `angle`.
    private func furStrokes(
        _ ctx: CGContext, in rect: CGRect, clip: CGPath,
        angle: CGFloat, seed: UInt64, density: Int = 90
    ) {
        ctx.saveGState()
        ctx.addPath(clip)
        ctx.clip()
        var s = seed
        let dx = cos(angle), dy = sin(angle)
        for i in 0..<density {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let fx = rect.minX + CGFloat((s >> 16) % 1000) / 1000 * rect.width
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let fy = rect.minY + CGFloat((s >> 16) % 1000) / 1000 * rect.height
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let len = 4 + CGFloat((s >> 16) % 5)
            let dark = i % 2 == 0
            ctx.setStrokeColor(dark ? p.dark.cg(0.16) : p.light.cg(0.14))
            ctx.setLineWidth(0.9)
            ctx.move(to: CGPoint(x: fx, y: fy))
            ctx.addLine(to: CGPoint(x: fx + dx * len, y: fy + dy * len))
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    /// Deterministic pseudo-random spots (dalmatian).
    private func spots(_ ctx: CGContext, in rect: CGRect, count: Int, seed: UInt64) {
        var s = seed
        ctx.setFillColor(p.accent.cg)
        for _ in 0..<count {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let fx = CGFloat((s >> 16) % 1000) / 1000
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let fy = CGFloat((s >> 16) % 1000) / 1000
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let fr = 4 + CGFloat((s >> 16) % 6)
            let pt = CGPoint(x: rect.minX + fx * rect.width, y: rect.minY + fy * rect.height)
            ctx.fillEllipse(in: CGRect(x: pt.x - fr, y: pt.y - fr, width: fr * 1.7, height: fr * 1.4))
        }
    }

    // MARK: - Body

    var bodySize: CGSize { CGSize(width: bodyLen + 36, height: bodyHt + 30) }

    func bodyTexture() -> SKTexture {
        texture(bodySize) { ctx in
            let W = bodySize.width, H = bodySize.height
            let left = 18.0, right = W - 18, top = H - 8, bottom = 12.0
            let chestDepth = bottom + (top - bottom) * 0.06
            let tuck = bottom + (top - bottom) * 0.22

            // Anatomical torso, rear (left) to front (right): sloped croup,
            // arched loin, high withers, prosternum bulge, deep chest rising
            // into the belly tuck, muscled thigh at the rear.
            let span = right - left
            let h = top - bottom
            let withers = CGPoint(x: right - span * 0.2, y: top)
            let path = CGMutablePath()
            path.move(to: withers)
            path.addCurve(
                to: CGPoint(x: left + span * 0.28, y: top - h * 0.06),
                control1: CGPoint(x: right - span * 0.42, y: top - h * 0.10),
                control2: CGPoint(x: left + span * 0.48, y: top - h * 0.10))        // back → loin arch
            path.addCurve(
                to: CGPoint(x: left + 2, y: bottom + h * 0.72),
                control1: CGPoint(x: left + span * 0.1, y: top - h * 0.04),
                control2: CGPoint(x: left + 1, y: bottom + h * 0.9))                // sloped croup → tail set
            path.addCurve(
                to: CGPoint(x: left + span * 0.1, y: bottom + h * 0.3),
                control1: CGPoint(x: left - 5, y: bottom + h * 0.52),
                control2: CGPoint(x: left + 1, y: bottom + h * 0.34))               // buttock
            path.addCurve(
                to: CGPoint(x: left + span * 0.34, y: tuck),
                control1: CGPoint(x: left + span * 0.2, y: bottom + h * 0.26),
                control2: CGPoint(x: left + span * 0.26, y: tuck + 3))              // thigh → tuck
            path.addCurve(
                to: CGPoint(x: right - span * 0.24, y: chestDepth),
                control1: CGPoint(x: left + span * 0.5, y: tuck - 3),
                control2: CGPoint(x: right - span * 0.42, y: chestDepth + 2))       // belly line
            path.addCurve(
                to: CGPoint(x: right - 1, y: bottom + h * 0.42),
                control1: CGPoint(x: right - span * 0.1, y: chestDepth - 1),
                control2: CGPoint(x: right - 2, y: bottom + h * 0.18))              // chest → prosternum
            path.addCurve(
                to: withers,
                control1: CGPoint(x: right + 5, y: bottom + h * 0.72),
                control2: CGPoint(x: right - span * 0.06, y: top - h * 0.02))       // neck front → withers
            path.closeSubpath()

            if fluffy || curly {
                // Tufts first (behind), then body over them.
                let pts = stride(from: left + 6, through: right - 10, by: 14).flatMap {
                    [CGPoint(x: $0, y: tuck + 2), CGPoint(x: $0, y: top - 10)]
                }
                tuft(ctx, along: pts, radius: curly ? 7 : 9, color: p.base.cg)
            }

            fillGradient(
                ctx, path: path, top: p.base.cg, bottom: p.dark.cg,
                from: CGPoint(x: 0, y: H), to: CGPoint(x: 0, y: 0))

            // Top-light pass for roundness.
            fillGradient(
                ctx, path: path, top: p.light.cg(fluffy ? 0.35 : 0.22), bottom: p.base.cg(0),
                from: CGPoint(x: 0, y: H), to: CGPoint(x: 0, y: H * 0.55))

            // Muscle masses: shoulder and thigh read softly through the coat.
            ctx.saveGState(); ctx.addPath(path); ctx.clip()
            ctx.setFillColor(p.dark.cg(0.13))
            ctx.fillEllipse(in: CGRect(x: right - span * 0.34, y: bottom + h * 0.16, width: span * 0.26, height: h * 0.5))
            ctx.fillEllipse(in: CGRect(x: left + span * 0.04, y: bottom + h * 0.1, width: span * 0.3, height: h * 0.55))
            ctx.setFillColor(p.light.cg(0.12))
            ctx.fillEllipse(in: CGRect(x: right - span * 0.32, y: bottom + h * 0.36, width: span * 0.2, height: h * 0.3))
            ctx.fillEllipse(in: CGRect(x: left + span * 0.08, y: bottom + h * 0.32, width: span * 0.24, height: h * 0.32))
            ctx.restoreGState()

            // Markings
            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()
            switch breed.body.markings {
            case .creamPoints, .huskyMask, .whiteTrim:
                // Pale underside: chest + belly.
                let belly = CGMutablePath()
                belly.addEllipse(in: CGRect(x: left + 8, y: bottom - 14, width: W - 34, height: (top - bottom) * 0.52))
                ctx.addPath(belly)
                ctx.setFillColor(p.light.cg(0.95))
                ctx.fillPath()
            case .tricolor:
                // Beagle: white base, tan flank, black saddle over the back.
                ctx.setFillColor(p.accent.cg(0.9))
                ctx.fillEllipse(in: CGRect(x: left + 10, y: bottom + 6, width: W * 0.55, height: H * 0.62))
                ctx.setFillColor(CGColor(srgbRed: 0.16, green: 0.15, blue: 0.15, alpha: 0.92))
                ctx.fillEllipse(in: CGRect(x: left + 4, y: H * 0.42, width: W * 0.6, height: H * 0.66))
            case .spots:
                spots(ctx, in: CGRect(x: left, y: bottom, width: W - 30, height: H - 18), count: 11, seed: 7)
            case .none:
                break
            }
            // Soft shadow under the belly so legs connect believably.
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.12))
            ctx.fillEllipse(in: CGRect(x: left + 10, y: bottom - 10, width: W - 40, height: 22))
            ctx.restoreGState()

            // Coat texture: hairs lie from the head back toward the tail.
            furStrokes(
                ctx, in: CGRect(x: left, y: bottom, width: W - 36, height: H - 18),
                clip: path, angle: .pi + 0.18, seed: 17,
                density: breed.body.furStyle == .smooth ? 105 : 170)

            if breed.body.furStyle == .feathered {
                // Fringe hanging below the chest/belly line.
                ctx.setFillColor(p.dark.cg(0.85))
                var x = left + 14
                while x < right - 24 {
                    let drop: CGFloat = 8 + (x.truncatingRemainder(dividingBy: 28) < 14 ? 4 : 0)
                    let fringe = CGMutablePath()
                    fringe.move(to: CGPoint(x: x, y: tuck + 4))
                    fringe.addLine(to: CGPoint(x: x + 7, y: tuck - drop))
                    fringe.addLine(to: CGPoint(x: x + 14, y: tuck + 4))
                    fringe.closeSubpath()
                    ctx.addPath(fringe)
                    ctx.fillPath()
                    x += 16
                }
            }

            if curly {
                // Poodle curl strokes.
                ctx.setStrokeColor(p.dark.cg(0.35))
                ctx.setLineWidth(1.4)
                for row in 0..<5 {
                    for col in 0..<9 {
                        let cx = left + 12 + CGFloat(col) * (W - 40) / 9
                        let cy = bottom + 12 + CGFloat(row) * (H - 34) / 5
                        ctx.addArc(
                            center: CGPoint(x: cx, y: cy), radius: 4,
                            startAngle: .pi * 0.2, endAngle: .pi * 1.4, clockwise: false)
                        ctx.strokePath()
                    }
                }
            }
        }
    }

    // MARK: - Legs

    var legSize: CGSize { CGSize(width: legW * 2.6, height: legLen + 18) }

    func legTexture(rear: Bool) -> SKTexture {
        texture(legSize) { ctx in
            let W = legSize.width, H = legSize.height
            let w = legW
            let cx = W / 2

            // White socks for trimmed breeds; pale legs for cream-pointed.
            let sockColor: CGColor? = switch breed.body.markings {
            case .whiteTrim, .huskyMask, .tricolor: p.light.cg
            case .creamPoints: p.light.cg(0.85)
            case .spots, .none: nil
            }

            let path = CGMutablePath()
            if rear {
                // Rear leg with real angulation: broad thigh, stifle bulging
                // forward mid-height, hock pointing back low, then a straight
                // metatarsus to the paw. Front edge first (dog faces right).
                path.move(to: CGPoint(x: cx + w * 1.0, y: H))
                path.addCurve(
                    to: CGPoint(x: cx + w * 0.62, y: H * 0.5),
                    control1: CGPoint(x: cx + w * 0.92, y: H * 0.78),
                    control2: CGPoint(x: cx + w * 0.8, y: H * 0.6))                 // → stifle
                path.addCurve(
                    to: CGPoint(x: cx + w * 0.1, y: H * 0.24),
                    control1: CGPoint(x: cx + w * 0.46, y: H * 0.38),
                    control2: CGPoint(x: cx + w * 0.2, y: H * 0.3))                 // shin
                path.addLine(to: CGPoint(x: cx + w * 0.08, y: 12))
                path.addLine(to: CGPoint(x: cx - w * 0.36, y: 12))
                path.addCurve(
                    to: CGPoint(x: cx - w * 0.52, y: H * 0.3),
                    control1: CGPoint(x: cx - w * 0.4, y: H * 0.14),
                    control2: CGPoint(x: cx - w * 0.56, y: H * 0.24))               // → hock point
                path.addCurve(
                    to: CGPoint(x: cx - w * 1.15, y: H),
                    control1: CGPoint(x: cx - w * 0.46, y: H * 0.52),
                    control2: CGPoint(x: cx - w * 0.95, y: H * 0.74))               // thigh back
                path.closeSubpath()
            } else {
                // Front leg: straight column tapering to the pastern.
                path.move(to: CGPoint(x: cx + w * 0.68, y: H))
                path.addCurve(
                    to: CGPoint(x: cx + w * 0.3, y: H * 0.3),
                    control1: CGPoint(x: cx + w * 0.5, y: H * 0.7),
                    control2: CGPoint(x: cx + w * 0.32, y: H * 0.42))
                path.addLine(to: CGPoint(x: cx + w * 0.28, y: 12))
                path.addLine(to: CGPoint(x: cx - w * 0.34, y: 12))
                path.addCurve(
                    to: CGPoint(x: cx - w * 0.68, y: H),
                    control1: CGPoint(x: cx - w * 0.42, y: H * 0.4),
                    control2: CGPoint(x: cx - w * 0.6, y: H * 0.72))
                path.closeSubpath()
            }
            fillGradient(
                ctx, path: path, top: p.base.cg, bottom: p.dark.cg,
                from: CGPoint(x: cx, y: H), to: CGPoint(x: cx, y: 0))

            if let sockColor {
                ctx.saveGState()
                ctx.addPath(path)
                ctx.clip()
                ctx.setFillColor(sockColor)
                ctx.fill(CGRect(x: 0, y: 0, width: W, height: H * 0.34))
                ctx.restoreGState()
            }
            if breed.body.markings == .spots {
                ctx.saveGState()
                ctx.addPath(path)
                ctx.clip()
                spots(ctx, in: CGRect(x: 0, y: 0, width: W, height: H), count: 3, seed: rear ? 21 : 22)
                ctx.restoreGState()
            }

            // Hairs run down the leg.
            furStrokes(
                ctx, in: CGRect(x: 0, y: 0, width: W, height: H), clip: path,
                angle: -.pi / 2 + 0.12, seed: rear ? 5 : 6, density: 36)

            // Paw: forward-set oval with a toe bump.
            let pawColor = sockColor ?? p.base.cg
            ctx.setFillColor(pawColor)
            ctx.fillEllipse(in: CGRect(x: cx - w * 0.55, y: 2, width: w * 1.5, height: 13))
            ctx.fillEllipse(in: CGRect(x: cx + w * 0.55, y: 3, width: w * 0.5, height: 10))
            // Toe line.
            ctx.setStrokeColor(p.dark.cg(0.45))
            ctx.setLineWidth(1.2)
            ctx.move(to: CGPoint(x: cx + w * 0.18, y: 3))
            ctx.addLine(to: CGPoint(x: cx + w * 0.18, y: 9))
            ctx.move(to: CGPoint(x: cx - w * 0.18, y: 3))
            ctx.addLine(to: CGPoint(x: cx - w * 0.18, y: 8))
            ctx.strokePath()

            if curly {
                ctx.setFillColor(p.base.cg)
                ctx.fillEllipse(in: CGRect(x: cx - w, y: H * 0.62, width: w * 2, height: H * 0.34))
            }
        }
    }

    // MARK: - Neck (bridges shoulder to head)

    func neckSize(height: CGFloat) -> CGSize {
        CGSize(width: headR * 1.5, height: max(8, height) + 10)
    }

    func neckTexture(height: CGFloat) -> SKTexture {
        let size = neckSize(height: height)
        return texture(size) { ctx in
            let W = size.width, H = size.height
            // Trapezoid: wide where it meets the chest, narrower at the throat.
            let path = CGMutablePath()
            path.move(to: CGPoint(x: W * 0.06, y: 0))
            path.addLine(to: CGPoint(x: W * 0.28, y: H))
            path.addLine(to: CGPoint(x: W * 0.78, y: H))
            path.addLine(to: CGPoint(x: W * 0.96, y: 0))
            path.closeSubpath()
            if fluffy || curly {
                let pts = stride(from: 0.0, through: 1.0, by: 0.25).map {
                    CGPoint(x: W * (0.1 + 0.8 * $0), y: H * CGFloat($0))
                }
                tuft(ctx, along: pts, radius: curly ? 7 : 10, color: p.base.cg)
            }
            fillGradient(
                ctx, path: path, top: p.base.cg, bottom: p.dark.cg,
                from: CGPoint(x: W, y: 0), to: CGPoint(x: 0, y: 0))
            // Pale throat for breeds with light undersides.
            switch breed.body.markings {
            case .creamPoints, .huskyMask, .whiteTrim, .tricolor:
                ctx.saveGState(); ctx.addPath(path); ctx.clip()
                ctx.setFillColor(p.light.cg(0.92))
                ctx.fillEllipse(in: CGRect(x: W * 0.32, y: -H * 0.2, width: W * 0.5, height: H * 1.2))
                ctx.restoreGState()
            case .spots:
                ctx.saveGState(); ctx.addPath(path); ctx.clip()
                spots(ctx, in: CGRect(x: 0, y: 0, width: W, height: H), count: 2, seed: 41)
                ctx.restoreGState()
            case .none:
                break
            }
        }
    }

    // MARK: - Head (skull + face; ears are separate nodes)

    var headSize: CGSize { CGSize(width: headR * 2 + snoutLen + 22, height: headR * 2.25) }

    func headTexture() -> SKTexture {
        texture(headSize) { ctx in
            let W = headSize.width, H = headSize.height
            let skullC = CGPoint(x: headR + 6, y: H * 0.52)
            let muzzleTip = CGPoint(x: W - 8, y: H * 0.40)

            // One continuous head outline: domed skull, brow stop, straight
            // muzzle bridge, rounded nose, upper lip, chin, cheek and throat.
            let skull = CGMutablePath()
            let start = CGPoint(x: skullC.x - headR * 0.95, y: skullC.y + headR * 0.3)
            skull.move(to: start)
            skull.addCurve(
                to: CGPoint(x: skullC.x + headR * 0.12, y: skullC.y + headR * 0.96),
                control1: CGPoint(x: skullC.x - headR * 0.95, y: skullC.y + headR * 0.78),
                control2: CGPoint(x: skullC.x - headR * 0.42, y: skullC.y + headR * 0.96))  // occiput → dome
            skull.addCurve(
                to: CGPoint(x: skullC.x + headR * 0.8, y: skullC.y + headR * 0.4),
                control1: CGPoint(x: skullC.x + headR * 0.55, y: skullC.y + headR * 0.92),
                control2: CGPoint(x: skullC.x + headR * 0.74, y: skullC.y + headR * 0.62))  // forehead → stop
            skull.addCurve(
                to: CGPoint(x: muzzleTip.x - 3, y: muzzleTip.y + headR * 0.2),
                control1: CGPoint(x: skullC.x + headR * 1.05, y: skullC.y + headR * 0.3),
                control2: CGPoint(x: muzzleTip.x - snoutLen * 0.4, y: muzzleTip.y + headR * 0.26)) // bridge
            skull.addCurve(
                to: CGPoint(x: muzzleTip.x - 5, y: muzzleTip.y - headR * 0.12),
                control1: CGPoint(x: muzzleTip.x + 2, y: muzzleTip.y + headR * 0.1),
                control2: CGPoint(x: muzzleTip.x + 1, y: muzzleTip.y - headR * 0.06))       // nose front
            skull.addCurve(
                to: CGPoint(x: skullC.x + headR * 0.62, y: muzzleTip.y - headR * 0.3),
                control1: CGPoint(x: muzzleTip.x - snoutLen * 0.3, y: muzzleTip.y - headR * 0.3),
                control2: CGPoint(x: skullC.x + headR * 0.92, y: muzzleTip.y - headR * 0.26)) // upper lip
            skull.addCurve(
                to: CGPoint(x: skullC.x + headR * 0.1, y: skullC.y - headR * 0.82),
                control1: CGPoint(x: skullC.x + headR * 0.6, y: muzzleTip.y - headR * 0.52),
                control2: CGPoint(x: skullC.x + headR * 0.42, y: skullC.y - headR * 0.84))  // chin → jaw
            skull.addCurve(
                to: start,
                control1: CGPoint(x: skullC.x - headR * 0.6, y: skullC.y - headR * 0.78),
                control2: CGPoint(x: skullC.x - headR * 1.0, y: skullC.y - headR * 0.2))    // cheek → throat
            skull.closeSubpath()

            if fluffy || curly {
                let ring = stride(from: 0.6, to: Double.pi * 2 - 0.6, by: .pi / 7).map {
                    CGPoint(x: skullC.x + cos($0) * headR * 0.92, y: skullC.y + sin($0) * headR * 0.88)
                }
                tuft(ctx, along: ring, radius: curly ? 6 : 8, color: p.base.cg)
            }
            fillGradient(
                ctx, path: skull, top: p.base.cg, bottom: p.dark.cg,
                from: CGPoint(x: skullC.x, y: H), to: CGPoint(x: skullC.x, y: 0))

            // Lighter muzzle/lower-face patch for breeds that have one.
            let muzzleColor: CGColor? = switch breed.body.markings {
            case .creamPoints, .huskyMask, .whiteTrim, .tricolor: p.light.cg
            case .spots, .none: nil
            }
            if let muzzleColor {
                ctx.saveGState()
                ctx.addPath(skull)
                ctx.clip()
                ctx.setFillColor(muzzleColor)
                let patch = CGMutablePath()
                patch.move(to: CGPoint(x: skullC.x + headR * 0.55, y: skullC.y + headR * 0.34))
                patch.addLine(to: CGPoint(x: W, y: muzzleTip.y + headR * 0.16))
                patch.addLine(to: CGPoint(x: W, y: 0))
                patch.addLine(to: CGPoint(x: skullC.x + headR * 0.05, y: 0))
                patch.closeSubpath()
                ctx.addPath(patch)
                ctx.fillPath()
                ctx.restoreGState()
            }

            // Coat texture sweeping back from the face.
            furStrokes(
                ctx, in: CGRect(x: 0, y: H * 0.2, width: W * 0.7, height: H * 0.75),
                clip: skull, angle: .pi - 0.25, seed: 23, density: 75)

            // Head markings.
            switch breed.body.markings {
            case .creamPoints:
                ctx.setFillColor(p.light.cg(0.45))
                ctx.fillEllipse(in: CGRect(x: skullC.x - headR * 0.8, y: skullC.y - headR * 0.78, width: headR * 1.16, height: headR * 0.95)) // cheek halo
                ctx.setFillColor(p.light.cg(0.85))
                ctx.fillEllipse(in: CGRect(x: skullC.x - headR * 0.68, y: skullC.y - headR * 0.68, width: headR * 0.95, height: headR * 0.75)) // cheek
                ctx.fillEllipse(in: CGRect(x: skullC.x - headR * 0.05, y: skullC.y + headR * 0.42, width: headR * 0.34, height: headR * 0.26)) // brow
                ctx.fillEllipse(in: CGRect(x: skullC.x + headR * 0.42, y: skullC.y + headR * 0.42, width: headR * 0.34, height: headR * 0.26))
            case .huskyMask:
                ctx.setFillColor(p.light.cg(0.5))
                ctx.fillEllipse(in: CGRect(x: skullC.x - headR * 0.92, y: skullC.y - headR * 0.92, width: headR * 1.66, height: headR * 1.26)) // mask halo
                ctx.setFillColor(p.light.cg(0.9))
                ctx.fillEllipse(in: CGRect(x: skullC.x - headR * 0.82, y: skullC.y - headR * 0.82, width: headR * 1.45, height: headR * 1.06)) // lower face
                ctx.fillEllipse(in: CGRect(x: skullC.x - headR * 0.1, y: skullC.y + headR * 0.36, width: headR * 0.4, height: headR * 0.3))  // brows
                ctx.fillEllipse(in: CGRect(x: skullC.x + headR * 0.44, y: skullC.y + headR * 0.36, width: headR * 0.4, height: headR * 0.3))
            case .whiteTrim:
                // Blaze running up the face.
                ctx.setFillColor(p.light.cg)
                let blaze = CGMutablePath()
                blaze.move(to: CGPoint(x: skullC.x + headR * 0.62, y: skullC.y - headR * 0.4))
                blaze.addQuadCurve(
                    to: CGPoint(x: skullC.x + headR * 0.2, y: skullC.y + headR * 0.95),
                    control: CGPoint(x: skullC.x + headR * 0.74, y: skullC.y + headR * 0.5))
                blaze.addQuadCurve(
                    to: CGPoint(x: skullC.x - headR * 0.1, y: skullC.y - headR * 0.5),
                    control: CGPoint(x: skullC.x - headR * 0.05, y: skullC.y + headR * 0.4))
                blaze.closeSubpath()
                ctx.addPath(blaze)
                ctx.fillPath()
            case .tricolor:
                // Tan head over white muzzle.
                ctx.setFillColor(p.accent.cg)
                ctx.fillEllipse(in: CGRect(
                    x: skullC.x - headR * 0.95, y: skullC.y - headR * 0.55,
                    width: headR * 1.9, height: headR * 1.5))
                ctx.setFillColor(p.light.cg)
                ctx.fill(CGRect(x: skullC.x + headR * 0.55, y: 0, width: W, height: H * 0.5))
            case .spots:
                ctx.saveGState()
                ctx.addPath(skull)
                ctx.clip()
                spots(ctx, in: CGRect(x: 0, y: 0, width: W, height: H), count: 4, seed: 31)
                ctx.restoreGState()
            case .none:
                break
            }

            // Eye — small and almond-shaped with a natural highlight, set
            // just above and behind the stop. A faint brow ridge above it.
            let eyeC = CGPoint(x: skullC.x + headR * 0.42, y: skullC.y + headR * 0.3)
            ctx.setStrokeColor(p.dark.cg(0.5))
            ctx.setLineWidth(1.6)
            ctx.move(to: CGPoint(x: eyeC.x - 9, y: eyeC.y + 9))
            ctx.addQuadCurve(
                to: CGPoint(x: eyeC.x + 8, y: eyeC.y + 10),
                control: CGPoint(x: eyeC.x, y: eyeC.y + 13))
            ctx.strokePath()
            ctx.setFillColor(CGColor(gray: 0.08, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: eyeC.x - 8, y: eyeC.y - 6, width: 16, height: 12.5))
            ctx.setFillColor(p.eye.cg)
            ctx.fillEllipse(in: CGRect(x: eyeC.x - 5.5, y: eyeC.y - 5, width: 11, height: 10.5))
            ctx.setFillColor(CGColor(gray: 0.05, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: eyeC.x - 2.8, y: eyeC.y - 3.2, width: 6, height: 6.4))
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.9))
            ctx.fillEllipse(in: CGRect(x: eyeC.x + 0.6, y: eyeC.y + 1.0, width: 3.2, height: 3.0))
            // Upper lid line.
            ctx.setStrokeColor(p.dark.cg(0.8))
            ctx.setLineWidth(1.4)
            ctx.move(to: CGPoint(x: eyeC.x - 7, y: eyeC.y + 4))
            ctx.addQuadCurve(
                to: CGPoint(x: eyeC.x + 6, y: eyeC.y + 4.4),
                control: CGPoint(x: eyeC.x, y: eyeC.y + 7))
            ctx.strokePath()

            // Nose, nostril sheen, mouth and chin.
            let noseC = CGPoint(x: muzzleTip.x - 7, y: muzzleTip.y + 2)
            ctx.setFillColor(p.nose.cg)
            ctx.fillEllipse(in: CGRect(x: noseC.x - 7.5, y: noseC.y - 5.5, width: 15, height: 11.5))
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.25))
            ctx.fillEllipse(in: CGRect(x: noseC.x - 4, y: noseC.y + 1, width: 5, height: 3))
            // Nostril slit.
            ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.55))
            ctx.setLineWidth(1.4)
            ctx.move(to: CGPoint(x: noseC.x + 3.5, y: noseC.y + 1))
            ctx.addQuadCurve(
                to: CGPoint(x: noseC.x + 2.5, y: noseC.y - 2.5),
                control: CGPoint(x: noseC.x + 4.5, y: noseC.y - 1))
            ctx.strokePath()

            ctx.setStrokeColor(p.nose.cg(0.75))
            ctx.setLineWidth(1.6)
            ctx.move(to: CGPoint(x: noseC.x, y: noseC.y - 5))
            ctx.addLine(to: CGPoint(x: noseC.x, y: noseC.y - 11))
            ctx.addQuadCurve(
                to: CGPoint(x: noseC.x - 12, y: noseC.y - 12),
                control: CGPoint(x: noseC.x - 6, y: noseC.y - 16))
            ctx.strokePath()
        }
    }

    // MARK: - Ears

    var earSizePts: CGSize {
        let e = 26 * breed.body.earSize
        return switch breed.body.earType {
        case .erect: CGSize(width: e * 0.95, height: e * 1.5)
        case .floppy: CGSize(width: e * 0.9, height: e * 1.55)
        case .folded: CGSize(width: e * 0.95, height: e * 1.35)
        }
    }

    func earTexture() -> SKTexture {
        texture(earSizePts) { ctx in
            let W = earSizePts.width, H = earSizePts.height
            let path = CGMutablePath()
            switch breed.body.earType {
            case .erect:
                path.move(to: CGPoint(x: W * 0.08, y: 0))
                path.addQuadCurve(to: CGPoint(x: W * 0.5, y: H - 2), control: CGPoint(x: W * 0.06, y: H * 0.72))
                path.addQuadCurve(to: CGPoint(x: W * 0.95, y: 0), control: CGPoint(x: W * 0.96, y: H * 0.7))
                path.closeSubpath()
                fillGradient(ctx, path: path, top: p.base.cg, bottom: p.dark.cg,
                             from: CGPoint(x: 0, y: H), to: CGPoint(x: 0, y: 0))
                // Inner ear.
                let inner = CGMutablePath()
                inner.move(to: CGPoint(x: W * 0.28, y: 4))
                inner.addQuadCurve(to: CGPoint(x: W * 0.5, y: H * 0.66), control: CGPoint(x: W * 0.3, y: H * 0.5))
                inner.addQuadCurve(to: CGPoint(x: W * 0.74, y: 4), control: CGPoint(x: W * 0.72, y: H * 0.5))
                inner.closeSubpath()
                ctx.setFillColor(p.light.cg(0.8))
                ctx.addPath(inner)
                ctx.fillPath()
            case .floppy:
                path.move(to: CGPoint(x: W * 0.5, y: H))
                path.addCurve(to: CGPoint(x: W * 0.5, y: 4),
                              control1: CGPoint(x: W * 0.0, y: H * 0.7),
                              control2: CGPoint(x: W * 0.04, y: H * 0.18))
                path.addCurve(to: CGPoint(x: W * 0.5, y: H),
                              control1: CGPoint(x: W * 0.98, y: H * 0.2),
                              control2: CGPoint(x: W * 1.0, y: H * 0.72))
                path.closeSubpath()
                let earColor: CGColor = breed.body.markings == .tricolor ? p.accent.cg
                    : breed.body.markings == .spots ? p.accent.cg : p.dark.cg
                ctx.setFillColor(earColor)
                ctx.addPath(path)
                ctx.fillPath()
                if curly {
                    tuft(ctx, along: [
                        CGPoint(x: W * 0.3, y: H * 0.3), CGPoint(x: W * 0.65, y: H * 0.24),
                        CGPoint(x: W * 0.46, y: H * 0.12),
                    ], radius: W * 0.2, color: earColor)
                }
            case .folded:
                path.move(to: CGPoint(x: W * 0.1, y: 0))
                path.addQuadCurve(to: CGPoint(x: W * 0.46, y: H), control: CGPoint(x: W * 0.06, y: H * 0.7))
                path.addQuadCurve(to: CGPoint(x: W * 0.94, y: 0), control: CGPoint(x: W * 0.96, y: H * 0.66))
                path.closeSubpath()
                fillGradient(ctx, path: path, top: p.base.cg, bottom: p.dark.cg,
                             from: CGPoint(x: 0, y: H), to: CGPoint(x: 0, y: 0))
                // Folded tip flap.
                let flap = CGMutablePath()
                flap.move(to: CGPoint(x: W * 0.2, y: H * 0.72))
                flap.addQuadCurve(to: CGPoint(x: W * 0.78, y: H * 0.72), control: CGPoint(x: W * 0.5, y: H * 1.06))
                flap.addQuadCurve(to: CGPoint(x: W * 0.46, y: H * 0.5), control: CGPoint(x: W * 0.5, y: H * 0.6))
                flap.closeSubpath()
                ctx.setFillColor(p.dark.cg)
                ctx.addPath(flap)
                ctx.fillPath()
            }
        }
    }

    // MARK: - Tail

    var tailSizePts: CGSize {
        switch breed.body.tailType {
        case .curl: CGSize(width: 46, height: 46)
        case .saber, .plume: CGSize(width: 44, height: 58)
        case .stub: CGSize(width: 20, height: 18)
        case .whip: CGSize(width: 34, height: 52)
        case .pompom: CGSize(width: 30, height: 42)
        }
    }

    func tailTexture() -> SKTexture {
        texture(tailSizePts) { ctx in
            let W = tailSizePts.width, H = tailSizePts.height
            switch breed.body.tailType {
            case .curl:
                // Thick curl over the back, pale underside like a shiba.
                ctx.setStrokeColor(p.base.cg)
                ctx.setLineWidth(13)
                ctx.setLineCap(.round)
                ctx.addArc(center: CGPoint(x: W * 0.45, y: H * 0.45), radius: W * 0.3,
                           startAngle: -.pi * 0.7, endAngle: .pi * 0.75, clockwise: false)
                ctx.strokePath()
                ctx.setStrokeColor(p.light.cg(0.85))
                ctx.setLineWidth(5)
                ctx.addArc(center: CGPoint(x: W * 0.45, y: H * 0.45), radius: W * 0.22,
                           startAngle: -.pi * 0.6, endAngle: .pi * 0.7, clockwise: false)
                ctx.strokePath()
            case .saber, .plume, .whip:
                let thick: CGFloat = breed.body.tailType == .whip ? 7 : 11
                ctx.setStrokeColor(p.base.cg)
                ctx.setLineWidth(thick)
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: W * 0.85, y: 6))
                ctx.addQuadCurve(to: CGPoint(x: W * 0.25, y: H - 8),
                                 control: CGPoint(x: W * 0.05, y: H * 0.4))
                ctx.strokePath()
                if breed.body.tailType == .plume {
                    // Feathering along the underside.
                    ctx.setStrokeColor(p.dark.cg(0.8))
                    ctx.setLineWidth(2)
                    for t: CGFloat in [0.3, 0.5, 0.7] {
                        let bx = W * (0.85 - 0.6 * t), by = 6 + (H - 14) * t
                        ctx.move(to: CGPoint(x: bx, y: by))
                        ctx.addLine(to: CGPoint(x: bx - 8, y: by - 7))
                        ctx.strokePath()
                    }
                }
                // White tip for trimmed/tricolor breeds.
                if breed.body.markings == .whiteTrim || breed.body.markings == .tricolor {
                    ctx.setFillColor(p.light.cg)
                    ctx.fillEllipse(in: CGRect(x: W * 0.25 - 6, y: H - 14, width: 12, height: 12))
                }
            case .stub:
                ctx.setFillColor(p.base.cg)
                ctx.fillEllipse(in: CGRect(x: 2, y: 2, width: W - 4, height: H - 4))
            case .pompom:
                ctx.setStrokeColor(p.base.cg)
                ctx.setLineWidth(5)
                ctx.move(to: CGPoint(x: W * 0.7, y: 4))
                ctx.addLine(to: CGPoint(x: W * 0.5, y: H * 0.5))
                ctx.strokePath()
                tuft(ctx, along: [
                    CGPoint(x: W * 0.5, y: H * 0.72), CGPoint(x: W * 0.34, y: H * 0.6),
                    CGPoint(x: W * 0.66, y: H * 0.6), CGPoint(x: W * 0.5, y: H * 0.55),
                ], radius: 8, color: p.base.cg)
            }
        }
    }
}
