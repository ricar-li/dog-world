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
    /// Photo-modeled “cotton ball” teddy look is off — use the classic curly poodle path.
    private var isTeddy: Bool { false }

    // MARK: - Canvas

    /// Shared CG canvas → SKTexture used by every painter in the game.
    /// 4× retina keeps fine fur strands and wet-nose glints crisp on retina displays.
    static func canvas(_ size: CGSize, draw: (CGContext) -> Void) -> SKTexture {
        let scale: CGFloat = 4
        let ctx = CGContext(
            data: nil,
            width: max(2, Int(size.width * scale)), height: max(2, Int(size.height * scale)),
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: scale, y: scale)
        ctx.setShouldAntialias(true)
        ctx.setAllowsAntialiasing(true)
        ctx.interpolationQuality = .high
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
        // Three-stop blend of the caller colors (not palette base) so
        // highlight passes with translucent bottoms still look right.
        let tc = top.components ?? [0, 0, 0, 1]
        let bc = bottom.components ?? [0, 0, 0, 1]
        let n = min(tc.count, bc.count, 4)
        var midComps = [CGFloat](repeating: 0, count: 4)
        for i in 0..<n { midComps[i] = tc[i] * 0.55 + bc[i] * 0.45 }
        if n < 4 { midComps[3] = 1 }
        let mid = CGColor(srgbRed: midComps[0], green: midComps[1], blue: midComps[2], alpha: midComps[3])
        let gradient = CGGradient(
            colorsSpace: nil, colors: [top, mid, bottom] as CFArray, locations: [0, 0.52, 1])!
        ctx.drawLinearGradient(
            gradient, start: start, end: end,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    /// Soft radial volume so limbs and skull read as 3D, not flat cutouts.
    private func fillVolume(
        _ ctx: CGContext, path: CGPath, center: CGPoint, radius: CGFloat
    ) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let gradient = CGGradient(
            colorsSpace: nil,
            colors: [p.light.cg(0.34), p.base.cg(0.04), p.dark.cg(0.28)] as CFArray,
            locations: [0, 0.48, 1])!
        ctx.drawRadialGradient(
            gradient,
            startCenter: CGPoint(x: center.x, y: center.y + radius * 0.08),
            startRadius: 0,
            endCenter: CGPoint(x: center.x - radius * 0.08, y: center.y - radius * 0.2),
            endRadius: radius,
            options: [.drawsAfterEndLocation])
        ctx.restoreGState()
    }

    /// Soft outer rim light along the top edge of a silhouette.
    private func rimLight(_ ctx: CGContext, path: CGPath, strength: CGFloat = 0.22) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.setStrokeColor(p.light.cg(strength))
        ctx.setLineWidth(2.8)
        ctx.setLineJoin(.round)
        ctx.addPath(path)
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// Feathered silhouette base so the coat edge looks furry, not a hard cartoon cutout.
    private func softSilhouetteBase(_ ctx: CGContext, path: CGPath) {
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -0.5),
            blur: fluffy || curly ? 5.5 : 3.2,
            color: p.base.cg(0.55))
        ctx.setFillColor(p.base.cg)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()
    }

    /// Gentle ambient occlusion along the underside of a limb/body.
    private func bellyShade(_ ctx: CGContext, path: CGPath, rect: CGRect) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let g = CGGradient(
            colorsSpace: nil,
            colors: [CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 0.16)] as CFArray,
            locations: [0.35, 1])!
        ctx.drawLinearGradient(
            g,
            start: CGPoint(x: rect.midX, y: rect.maxY),
            end: CGPoint(x: rect.midX, y: rect.minY),
            options: [])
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
            let r = radius * (0.85 + CGFloat(seed % 5) * 0.05)
            ctx.fillEllipse(in: CGRect(
                x: pt.x - r + jitter, y: pt.y - r * 0.9,
                width: r * 2, height: r * 1.85))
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
        let baseAngle = angle
        ctx.setLineCap(.round)
        // Two layers: a soft dense undercoat, then a sparser topcoat.
        let layers = [(density, 0.55, 0.14 as CGFloat, 0.55 as CGFloat),
                      (density / 2, 1.0, 0.18 as CGFloat, 0.9 as CGFloat)]
        for (count, lenMul, alphaMul, widthMul) in layers {
            for i in 0..<count {
                s = s &* 6364136223846793005 &+ 1442695040888963407
                let fx = rect.minX + CGFloat((s >> 16) % 1000) / 1000 * rect.width
                s = s &* 6364136223846793005 &+ 1442695040888963407
                let fy = rect.minY + CGFloat((s >> 16) % 1000) / 1000 * rect.height
                s = s &* 6364136223846793005 &+ 1442695040888963407
                let len = (3.2 + CGFloat((s >> 16) % 8)) * lenMul
                s = s &* 6364136223846793005 &+ 1442695040888963407
                // Slight angle jitter so the coat doesn't look like a comb.
                let a = baseAngle + (CGFloat((s >> 16) % 1000) / 1000 - 0.5) * 0.62
                let dx = cos(a), dy = sin(a)
                let dark = i % 3 != 1
                let alpha: CGFloat = (dark ? 0.22 : 0.17) * alphaMul
                ctx.setStrokeColor(dark ? p.dark.cg(alpha) : p.light.cg(alpha))
                ctx.setLineWidth((i % 5 == 0 ? 1.2 : 0.7) * widthMul)
                ctx.move(to: CGPoint(x: fx, y: fy))
                // Tiny curve so hairs look organic, not ruler-straight.
                let mid = CGPoint(x: fx + dx * len * 0.5 + dy * 0.6,
                                  y: fy + dy * len * 0.5 - dx * 0.5)
                ctx.addQuadCurve(to: CGPoint(x: fx + dx * len, y: fy + dy * len), control: mid)
                ctx.strokePath()
            }
        }
        ctx.restoreGState()
    }

    /// Second undercoat pass with longer, softer strands for fluffy breeds.
    private func undercoat(
        _ ctx: CGContext, in rect: CGRect, clip: CGPath, seed: UInt64
    ) {
        guard fluffy || curly || breed.body.furStyle == .feathered else { return }
        ctx.saveGState()
        ctx.addPath(clip)
        ctx.clip()
        var s = seed
        ctx.setLineCap(.round)
        let n = fluffy ? 80 : 48
        for _ in 0..<n {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let fx = rect.minX + CGFloat((s >> 16) % 1000) / 1000 * rect.width
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let fy = rect.minY + CGFloat((s >> 16) % 1000) / 1000 * rect.height
            let len: CGFloat = fluffy ? 11 : 7
            ctx.setStrokeColor(p.light.cg(0.14))
            ctx.setLineWidth(1.55)
            ctx.move(to: CGPoint(x: fx, y: fy))
            ctx.addQuadCurve(
                to: CGPoint(x: fx - len, y: fy + 2),
                control: CGPoint(x: fx - len * 0.4, y: fy + 5))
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

    /// Teddy-cut wool: soft overlapping “cotton” curls (not scribble arcs).
    private func woolBalls(
        _ ctx: CGContext, in rect: CGRect, clip: CGPath?,
        seed: UInt64, density: Int, radius: CGFloat
    ) {
        if let clip {
            ctx.saveGState()
            ctx.addPath(clip)
            ctx.clip()
        }
        var s = seed
        for i in 0..<density {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let fx = rect.minX + CGFloat((s >> 16) % 1000) / 1000 * rect.width
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let fy = rect.minY + CGFloat((s >> 16) % 1000) / 1000 * rect.height
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let r = radius * (0.7 + CGFloat((s >> 16) % 6) * 0.08)
            // Soft ball + slightly darker crescent so curls read as wool, not dots.
            ctx.setFillColor(i % 3 == 0 ? p.light.cg(0.22) : p.base.cg(0.35))
            ctx.fillEllipse(in: CGRect(x: fx - r, y: fy - r * 0.9, width: r * 2, height: r * 1.85))
            ctx.setStrokeColor(p.dark.cg(0.22))
            ctx.setLineWidth(0.9)
            ctx.addArc(center: CGPoint(x: fx + r * 0.1, y: fy), radius: r * 0.72,
                       startAngle: .pi * 0.15, endAngle: .pi * 1.35, clockwise: false)
            ctx.strokePath()
        }
        if clip != nil { ctx.restoreGState() }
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
                let pts = stride(from: left + 4, through: right - 8, by: 11).flatMap {
                    [CGPoint(x: $0, y: tuck + 2), CGPoint(x: $0, y: top - 8),
                     CGPoint(x: $0 + 4, y: bottom + h * 0.55)]
                }
                tuft(ctx, along: pts, radius: curly ? 7.5 : 10, color: p.base.cg)
            }

            softSilhouetteBase(ctx, path: path)
            fillGradient(
                ctx, path: path, top: p.base.cg, bottom: p.dark.cg,
                from: CGPoint(x: 0, y: H), to: CGPoint(x: 0, y: 0))

            // Top-light pass for roundness.
            fillGradient(
                ctx, path: path, top: p.light.cg(fluffy ? 0.40 : 0.26), bottom: p.base.cg(0),
                from: CGPoint(x: 0, y: H), to: CGPoint(x: 0, y: H * 0.52))

            // Muscle masses: shoulder and thigh read softly through the coat.
            ctx.saveGState(); ctx.addPath(path); ctx.clip()
            ctx.setFillColor(p.dark.cg(0.15))
            ctx.fillEllipse(in: CGRect(x: right - span * 0.34, y: bottom + h * 0.16, width: span * 0.26, height: h * 0.5))
            ctx.fillEllipse(in: CGRect(x: left + span * 0.04, y: bottom + h * 0.1, width: span * 0.3, height: h * 0.55))
            ctx.setFillColor(p.light.cg(0.14))
            ctx.fillEllipse(in: CGRect(x: right - span * 0.32, y: bottom + h * 0.36, width: span * 0.2, height: h * 0.3))
            ctx.fillEllipse(in: CGRect(x: left + span * 0.08, y: bottom + h * 0.32, width: span * 0.24, height: h * 0.32))
            // Subtle rib / flank plane break for realism.
            ctx.setFillColor(p.dark.cg(0.07))
            ctx.fillEllipse(in: CGRect(x: left + span * 0.38, y: bottom + h * 0.28, width: span * 0.22, height: h * 0.38))
            ctx.restoreGState()
            bellyShade(ctx, path: path, rect: CGRect(x: left, y: bottom, width: span, height: h))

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

            // Soft 3D volume + rim so the torso isn't a flat paper cutout.
            fillVolume(
                ctx, path: path,
                center: CGPoint(x: left + span * 0.55, y: bottom + h * 0.62),
                radius: max(span, h) * 0.55)
            rimLight(ctx, path: path, strength: fluffy ? 0.28 : 0.18)

            // Coat texture: hairs lie from the head back toward the tail.
            let coatRect = CGRect(x: left, y: bottom, width: W - 36, height: H - 18)
            undercoat(ctx, in: coatRect, clip: path, seed: 91)
            furStrokes(
                ctx, in: coatRect,
                clip: path, angle: .pi + 0.18, seed: 17,
                density: breed.body.furStyle == .smooth ? 180 : 280)
            // Secondary flow along the flank (hairs slope slightly down toward belly).
            furStrokes(
                ctx, in: CGRect(x: left + span * 0.15, y: bottom + h * 0.15, width: span * 0.7, height: h * 0.55),
                clip: path, angle: .pi + 0.55, seed: 61,
                density: breed.body.furStyle == .smooth ? 50 : 90)

            if breed.body.furStyle == .feathered {
                // Soft feather fringe hanging below the chest/belly line.
                ctx.setFillColor(p.dark.cg(0.75))
                var x = left + 14
                while x < right - 24 {
                    let drop: CGFloat = 9 + (x.truncatingRemainder(dividingBy: 28) < 14 ? 5 : 0)
                    let fringe = CGMutablePath()
                    fringe.move(to: CGPoint(x: x, y: tuck + 4))
                    fringe.addQuadCurve(
                        to: CGPoint(x: x + 14, y: tuck + 4),
                        control: CGPoint(x: x + 7, y: tuck - drop))
                    fringe.closeSubpath()
                    ctx.addPath(fringe)
                    ctx.fillPath()
                    x += 15
                }
            }

            if curly {
                if isTeddy {
                    // Teddy-cut: dense cotton-ball coat, slightly fluffier on chest/back.
                    woolBalls(
                        ctx, in: CGRect(x: left - 2, y: bottom - 2, width: span + 8, height: h + 10),
                        clip: path, seed: 101, density: 95, radius: 5.2)
                    // Extra cloud along the top line (withers → croup).
                    woolBalls(
                        ctx, in: CGRect(x: left + 6, y: top - h * 0.28, width: span - 12, height: h * 0.32),
                        clip: path, seed: 202, density: 40, radius: 6.0)
                } else {
                    ctx.setStrokeColor(p.dark.cg(0.32))
                    ctx.setLineWidth(1.3)
                    ctx.setLineCap(.round)
                    for row in 0..<6 {
                        for col in 0..<10 {
                            let cx = left + 10 + CGFloat(col) * (W - 40) / 9
                            let cy = bottom + 10 + CGFloat(row) * (H - 34) / 5
                            ctx.addArc(
                                center: CGPoint(x: cx, y: cy), radius: 3.6,
                                startAngle: .pi * 0.15, endAngle: .pi * 1.45, clockwise: false)
                            ctx.strokePath()
                        }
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
            softSilhouetteBase(ctx, path: path)
            fillGradient(
                ctx, path: path, top: p.base.cg, bottom: p.dark.cg,
                from: CGPoint(x: cx, y: H), to: CGPoint(x: cx, y: 0))

            if let sockColor {
                ctx.saveGState()
                ctx.addPath(path)
                ctx.clip()
                ctx.setFillColor(sockColor)
                ctx.fill(CGRect(x: 0, y: 0, width: W, height: H * 0.34))
                // Soft sock blend (not a hard white cuff).
                ctx.setFillColor(p.base.cg(0.35))
                ctx.fillEllipse(in: CGRect(x: 0, y: H * 0.28, width: W, height: H * 0.12))
                ctx.restoreGState()
            }
            if breed.body.markings == .spots {
                ctx.saveGState()
                ctx.addPath(path)
                ctx.clip()
                spots(ctx, in: CGRect(x: 0, y: 0, width: W, height: H), count: 3, seed: rear ? 21 : 22)
                ctx.restoreGState()
            }

            fillVolume(
                ctx, path: path,
                center: CGPoint(x: cx + w * 0.1, y: H * 0.55),
                radius: H * 0.45)
            rimLight(ctx, path: path, strength: 0.16)
            bellyShade(ctx, path: path, rect: CGRect(x: 0, y: 0, width: W, height: H))

            // Hairs run down the leg.
            furStrokes(
                ctx, in: CGRect(x: 0, y: 0, width: W, height: H), clip: path,
                angle: -.pi / 2 + 0.12, seed: rear ? 5 : 6, density: 70)

            // Paw: forward-set pad with toe bumps + soft contact shadow.
            let pawColor = sockColor ?? p.base.cg
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.14))
            ctx.fillEllipse(in: CGRect(x: cx - w * 0.7, y: 0, width: w * 1.9, height: 6))
            ctx.setFillColor(pawColor)
            ctx.fillEllipse(in: CGRect(x: cx - w * 0.58, y: 2, width: w * 1.55, height: 13))
            // Individual toes.
            for t: CGFloat in [-0.45, -0.1, 0.28, 0.6] {
                ctx.fillEllipse(in: CGRect(
                    x: cx + w * t - w * 0.18, y: 6 + (t > 0.2 ? 1 : 0),
                    width: w * 0.42, height: 8.5))
            }
            ctx.setFillColor(p.dark.cg(0.35))
            ctx.fillEllipse(in: CGRect(x: cx - w * 0.22, y: 3.5, width: w * 0.55, height: 5.5))
            // Toe crease lines.
            ctx.setStrokeColor(p.dark.cg(0.4))
            ctx.setLineWidth(1.0)
            for t: CGFloat in [-0.22, 0.12, 0.42] {
                ctx.move(to: CGPoint(x: cx + w * t, y: 4))
                ctx.addLine(to: CGPoint(x: cx + w * t, y: 10))
            }
            ctx.strokePath()

            if curly {
                if isTeddy {
                    // Fluffy "boot" cuffs at the ankles + soft wool on the upper leg.
                    woolBalls(
                        ctx, in: CGRect(x: cx - w * 1.1, y: H * 0.55, width: w * 2.2, height: H * 0.4),
                        clip: path, seed: rear ? 33 : 34, density: 18, radius: 4.2)
                    ctx.setFillColor(p.base.cg(0.9))
                    ctx.fillEllipse(in: CGRect(x: cx - w * 0.95, y: 10, width: w * 1.9, height: H * 0.22))
                    woolBalls(
                        ctx, in: CGRect(x: cx - w * 0.9, y: 8, width: w * 1.8, height: H * 0.28),
                        clip: nil, seed: rear ? 55 : 56, density: 12, radius: 3.6)
                } else {
                    ctx.setFillColor(p.base.cg)
                    ctx.fillEllipse(in: CGRect(x: cx - w, y: H * 0.62, width: w * 2, height: H * 0.34))
                }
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

    var headSize: CGSize {
        // Teddy: near-circular cotton-ball face; short snout barely sticks out.
        if isTeddy {
            return CGSize(width: headR * 2.15 + snoutLen + 10, height: headR * 2.35)
        }
        return CGSize(width: headR * 2 + snoutLen + 22, height: headR * 2.25)
    }

    func headTexture() -> SKTexture {
        texture(headSize) { ctx in
            let W = headSize.width, H = headSize.height
            let skullC = CGPoint(x: isTeddy ? headR + 4 : headR + 6, y: H * 0.52)
            let muzzleTip = CGPoint(
                x: isTeddy ? skullC.x + headR * 0.72 + snoutLen : W - 8,
                y: isTeddy ? H * 0.44 : H * 0.40)

            // Head outline. Teddy uses a round “cotton ball” with a short stubby
            // muzzle; other breeds keep a longer anatomical skull + bridge.
            let skull = CGMutablePath()
            if isTeddy {
                // Almost circular dome; short rounded muzzle peeks right.
                let r = headR * 1.02
                skull.addEllipse(in: CGRect(
                    x: skullC.x - r, y: skullC.y - r * 0.98,
                    width: r * 2.05, height: r * 2.0))
                // Soft muzzle blob blended into the face.
                skull.move(to: CGPoint(x: skullC.x + r * 0.45, y: skullC.y + r * 0.22))
                skull.addCurve(
                    to: CGPoint(x: muzzleTip.x, y: muzzleTip.y),
                    control1: CGPoint(x: skullC.x + r * 0.85, y: skullC.y + r * 0.28),
                    control2: CGPoint(x: muzzleTip.x - 4, y: muzzleTip.y + 8))
                skull.addCurve(
                    to: CGPoint(x: skullC.x + r * 0.4, y: skullC.y - r * 0.35),
                    control1: CGPoint(x: muzzleTip.x + 2, y: muzzleTip.y - 6),
                    control2: CGPoint(x: skullC.x + r * 0.75, y: skullC.y - r * 0.28))
                skull.closeSubpath()
            } else {
                let start = CGPoint(x: skullC.x - headR * 0.95, y: skullC.y + headR * 0.3)
                skull.move(to: start)
                skull.addCurve(
                    to: CGPoint(x: skullC.x + headR * 0.12, y: skullC.y + headR * 0.96),
                    control1: CGPoint(x: skullC.x - headR * 0.95, y: skullC.y + headR * 0.78),
                    control2: CGPoint(x: skullC.x - headR * 0.42, y: skullC.y + headR * 0.96))
                skull.addCurve(
                    to: CGPoint(x: skullC.x + headR * 0.8, y: skullC.y + headR * 0.4),
                    control1: CGPoint(x: skullC.x + headR * 0.55, y: skullC.y + headR * 0.92),
                    control2: CGPoint(x: skullC.x + headR * 0.74, y: skullC.y + headR * 0.62))
                skull.addCurve(
                    to: CGPoint(x: muzzleTip.x - 3, y: muzzleTip.y + headR * 0.2),
                    control1: CGPoint(x: skullC.x + headR * 1.05, y: skullC.y + headR * 0.3),
                    control2: CGPoint(x: muzzleTip.x - snoutLen * 0.4, y: muzzleTip.y + headR * 0.26))
                skull.addCurve(
                    to: CGPoint(x: muzzleTip.x - 5, y: muzzleTip.y - headR * 0.12),
                    control1: CGPoint(x: muzzleTip.x + 2, y: muzzleTip.y + headR * 0.1),
                    control2: CGPoint(x: muzzleTip.x + 1, y: muzzleTip.y - headR * 0.06))
                skull.addCurve(
                    to: CGPoint(x: skullC.x + headR * 0.62, y: muzzleTip.y - headR * 0.3),
                    control1: CGPoint(x: muzzleTip.x - snoutLen * 0.3, y: muzzleTip.y - headR * 0.3),
                    control2: CGPoint(x: skullC.x + headR * 0.92, y: muzzleTip.y - headR * 0.26))
                skull.addCurve(
                    to: CGPoint(x: skullC.x + headR * 0.1, y: skullC.y - headR * 0.82),
                    control1: CGPoint(x: skullC.x + headR * 0.6, y: muzzleTip.y - headR * 0.52),
                    control2: CGPoint(x: skullC.x + headR * 0.42, y: skullC.y - headR * 0.84))
                skull.addCurve(
                    to: start,
                    control1: CGPoint(x: skullC.x - headR * 0.6, y: skullC.y - headR * 0.78),
                    control2: CGPoint(x: skullC.x - headR * 1.0, y: skullC.y - headR * 0.2))
                skull.closeSubpath()
            }

            if isTeddy {
                // Outer cotton fringe — makes the head read as a soft ball.
                let ring = stride(from: 0.0, to: Double.pi * 2, by: .pi / 10).map {
                    CGPoint(x: skullC.x + cos($0) * headR * 1.02,
                            y: skullC.y + sin($0) * headR * 0.98)
                }
                tuft(ctx, along: ring, radius: 8.5, color: p.base.cg)
                tuft(ctx, along: ring.map {
                    CGPoint(x: $0.x * 0.15 + skullC.x * 0.85, y: $0.y * 0.15 + skullC.y * 0.85)
                }, radius: 5.5, color: p.light.cg)
            } else if fluffy || curly {
                let ring = stride(from: 0.5, to: Double.pi * 2 - 0.5, by: .pi / 9).map {
                    CGPoint(x: skullC.x + cos($0) * headR * 0.94, y: skullC.y + sin($0) * headR * 0.9)
                }
                tuft(ctx, along: ring, radius: curly ? 6.5 : 9, color: p.base.cg)
            }
            softSilhouetteBase(ctx, path: skull)
            fillGradient(
                ctx, path: skull, top: p.base.cg, bottom: p.dark.cg,
                from: CGPoint(x: skullC.x, y: H), to: CGPoint(x: skullC.x, y: 0))

            // Lighter muzzle/lower-face patch for breeds that have one.
            if isTeddy {
                // Soft pearl-silver face wash (not tan cream like a shiba).
                ctx.saveGState()
                ctx.addPath(skull)
                ctx.clip()
                ctx.setFillColor(p.light.cg(0.72))
                ctx.fillEllipse(in: CGRect(
                    x: skullC.x - headR * 0.55, y: skullC.y - headR * 0.55,
                    width: headR * 1.55, height: headR * 1.35))
                ctx.setFillColor(p.light.cg(0.55))
                ctx.fillEllipse(in: CGRect(
                    x: muzzleTip.x - headR * 0.55, y: muzzleTip.y - headR * 0.35,
                    width: headR * 0.9, height: headR * 0.7))
                ctx.restoreGState()
            } else {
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
            }

            fillVolume(
                ctx, path: skull,
                center: CGPoint(x: skullC.x + headR * 0.05, y: skullC.y + headR * 0.12),
                radius: headR * (isTeddy ? 1.25 : 1.15))
            rimLight(ctx, path: skull, strength: isTeddy ? 0.34 : (fluffy ? 0.3 : 0.2))

            // Coat texture.
            let faceRect = CGRect(x: 0, y: H * 0.15, width: W * 0.85, height: H * 0.8)
            if isTeddy {
                woolBalls(ctx, in: faceRect, clip: skull, seed: 44, density: 70, radius: 4.8)
            } else {
                undercoat(ctx, in: faceRect, clip: skull, seed: 44)
                furStrokes(
                    ctx, in: faceRect,
                    clip: skull, angle: .pi - 0.25, seed: 23, density: 150)
                furStrokes(
                    ctx, in: CGRect(x: skullC.x, y: H * 0.15, width: W * 0.55, height: H * 0.55),
                    clip: skull, angle: 0.15, seed: 77, density: 45)
            }
            bellyShade(
                ctx, path: skull,
                rect: CGRect(x: 0, y: 0, width: W, height: H * 0.7))

            // Head markings.
            switch breed.body.markings {
            case .creamPoints:
                if isTeddy {
                    // Already applied soft silver face; tiny pale brow dots only.
                    ctx.setFillColor(p.light.cg(0.55))
                    ctx.fillEllipse(in: CGRect(
                        x: skullC.x + headR * 0.05, y: skullC.y + headR * 0.38,
                        width: headR * 0.28, height: headR * 0.18))
                    ctx.fillEllipse(in: CGRect(
                        x: skullC.x + headR * 0.38, y: skullC.y + headR * 0.36,
                        width: headR * 0.28, height: headR * 0.18))
                } else {
                    ctx.setFillColor(p.light.cg(0.45))
                    ctx.fillEllipse(in: CGRect(x: skullC.x - headR * 0.8, y: skullC.y - headR * 0.78, width: headR * 1.16, height: headR * 0.95))
                    ctx.setFillColor(p.light.cg(0.85))
                    ctx.fillEllipse(in: CGRect(x: skullC.x - headR * 0.68, y: skullC.y - headR * 0.68, width: headR * 0.95, height: headR * 0.75))
                    ctx.fillEllipse(in: CGRect(x: skullC.x - headR * 0.05, y: skullC.y + headR * 0.42, width: headR * 0.34, height: headR * 0.26))
                    ctx.fillEllipse(in: CGRect(x: skullC.x + headR * 0.42, y: skullC.y + headR * 0.42, width: headR * 0.34, height: headR * 0.26))
                }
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

            // Eye — teddy: round near-black button; others: almond with iris.
            let eyeC = CGPoint(
                x: skullC.x + headR * (isTeddy ? 0.38 : 0.42),
                y: skullC.y + headR * (isTeddy ? 0.22 : 0.3))
            if isTeddy {
                // Soft socket in the silver fur.
                ctx.setFillColor(p.dark.cg(0.12))
                ctx.fillEllipse(in: CGRect(x: eyeC.x - 11, y: eyeC.y - 10, width: 22, height: 20))
                // Round black button eye (toy-poodle look).
                ctx.setFillColor(CGColor(gray: 0.05, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: eyeC.x - 7.2, y: eyeC.y - 7.0, width: 14.4, height: 14.0))
                // Tiny warm iris ring so it isn't pure flat black.
                ctx.setFillColor(p.eye.cg)
                ctx.fillEllipse(in: CGRect(x: eyeC.x - 5.6, y: eyeC.y - 5.4, width: 11.2, height: 10.8))
                ctx.setFillColor(CGColor(gray: 0.03, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: eyeC.x - 3.4, y: eyeC.y - 3.2, width: 6.8, height: 6.6))
                // Dual catchlights.
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.95))
                ctx.fillEllipse(in: CGRect(x: eyeC.x + 0.8, y: eyeC.y + 1.2, width: 3.4, height: 3.2))
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.5))
                ctx.fillEllipse(in: CGRect(x: eyeC.x - 2.8, y: eyeC.y - 1.8, width: 1.6, height: 1.5))
                // Soft lid shadow.
                ctx.setStrokeColor(p.dark.cg(0.35))
                ctx.setLineWidth(1.2)
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: eyeC.x - 7, y: eyeC.y + 5))
                ctx.addQuadCurve(
                    to: CGPoint(x: eyeC.x + 7, y: eyeC.y + 5.2),
                    control: CGPoint(x: eyeC.x, y: eyeC.y + 8))
                ctx.strokePath()
            } else {
                ctx.setFillColor(p.dark.cg(0.18))
                ctx.fillEllipse(in: CGRect(x: eyeC.x - 10, y: eyeC.y - 8, width: 20, height: 16))
                ctx.setStrokeColor(p.dark.cg(0.45))
                ctx.setLineWidth(1.7)
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: eyeC.x - 9, y: eyeC.y + 9))
                ctx.addQuadCurve(
                    to: CGPoint(x: eyeC.x + 8, y: eyeC.y + 10),
                    control: CGPoint(x: eyeC.x, y: eyeC.y + 13.5))
                ctx.strokePath()
                ctx.setFillColor(CGColor(srgbRed: 0.92, green: 0.88, blue: 0.82, alpha: 0.55))
                ctx.fillEllipse(in: CGRect(x: eyeC.x - 8.2, y: eyeC.y - 5.8, width: 16.4, height: 12.2))
                ctx.setFillColor(CGColor(gray: 0.07, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: eyeC.x - 7.6, y: eyeC.y - 5.4, width: 15.2, height: 11.6))
                ctx.setFillColor(p.eye.cg)
                ctx.fillEllipse(in: CGRect(x: eyeC.x - 5.4, y: eyeC.y - 4.6, width: 10.8, height: 10.2))
                ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.28))
                ctx.setLineWidth(1.1)
                ctx.strokeEllipse(in: CGRect(x: eyeC.x - 5.2, y: eyeC.y - 4.4, width: 10.4, height: 9.8))
                ctx.setFillColor(CGColor(gray: 0.04, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: eyeC.x - 2.6, y: eyeC.y - 2.9, width: 5.4, height: 5.8))
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.92))
                ctx.fillEllipse(in: CGRect(x: eyeC.x + 0.5, y: eyeC.y + 1.0, width: 3.0, height: 2.8))
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.55))
                ctx.fillEllipse(in: CGRect(x: eyeC.x - 2.2, y: eyeC.y - 1.6, width: 1.5, height: 1.4))
                ctx.setStrokeColor(p.dark.cg(0.85))
                ctx.setLineWidth(1.5)
                ctx.move(to: CGPoint(x: eyeC.x - 7.2, y: eyeC.y + 3.8))
                ctx.addQuadCurve(
                    to: CGPoint(x: eyeC.x + 6.2, y: eyeC.y + 4.2),
                    control: CGPoint(x: eyeC.x, y: eyeC.y + 7.2))
                ctx.strokePath()
                ctx.setStrokeColor(p.dark.cg(0.35))
                ctx.setLineWidth(1.0)
                ctx.move(to: CGPoint(x: eyeC.x - 6.5, y: eyeC.y - 3.5))
                ctx.addQuadCurve(
                    to: CGPoint(x: eyeC.x + 5.5, y: eyeC.y - 3.2),
                    control: CGPoint(x: eyeC.x, y: eyeC.y - 5.2))
                ctx.strokePath()
                ctx.setFillColor(p.light.cg(0.55))
                ctx.fillEllipse(in: CGRect(x: eyeC.x - 8.2, y: eyeC.y - 2.2, width: 2.6, height: 2.0))
            }

            // Whisker dots on the muzzle.
            ctx.setFillColor(p.dark.cg(0.35))
            let whiskerBase = isTeddy
                ? CGPoint(x: muzzleTip.x - 8, y: muzzleTip.y - 2)
                : CGPoint(x: muzzleTip.x - 18, y: muzzleTip.y - 6)
            for (dx, dy) in [(-2.0, -2.0), (-6.0, -4.0), (-4.0, -7.0), (2.0, -5.0)] {
                ctx.fillEllipse(in: CGRect(
                    x: whiskerBase.x + dx, y: whiskerBase.y + dy, width: 1.6, height: 1.6))
            }

            // Nose — teddy gets a big black button nose; others a wet leather pad.
            let noseC = CGPoint(
                x: isTeddy ? muzzleTip.x - 2 : muzzleTip.x - 7,
                y: isTeddy ? muzzleTip.y + 1 : muzzleTip.y + 2)
            ctx.setFillColor(p.nose.cg)
            let nosePath = CGMutablePath()
            if isTeddy {
                // Large rounded button.
                nosePath.addEllipse(in: CGRect(x: noseC.x - 9.5, y: noseC.y - 7.2, width: 19, height: 14.5))
            } else {
                nosePath.addEllipse(in: CGRect(x: noseC.x - 8, y: noseC.y - 5.8, width: 16, height: 12))
            }
            ctx.addPath(nosePath)
            ctx.fillPath()
            ctx.saveGState()
            ctx.addPath(nosePath)
            ctx.clip()
            let noseGrad = CGGradient(
                colorsSpace: nil,
                colors: [
                    CGColor(gray: 1, alpha: isTeddy ? 0.35 : 0.28),
                    p.nose.cg(0),
                    CGColor(gray: 0, alpha: 0.4),
                ] as CFArray,
                locations: [0, 0.45, 1])!
            ctx.drawLinearGradient(
                noseGrad,
                start: CGPoint(x: noseC.x, y: noseC.y + 7),
                end: CGPoint(x: noseC.x, y: noseC.y - 7),
                options: [])
            ctx.restoreGState()
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.55))
            if isTeddy {
                ctx.fillEllipse(in: CGRect(x: noseC.x - 6.0, y: noseC.y - 2.6, width: 4.0, height: 4.8))
                ctx.fillEllipse(in: CGRect(x: noseC.x + 1.8, y: noseC.y - 2.4, width: 3.8, height: 4.6))
            } else {
                ctx.fillEllipse(in: CGRect(x: noseC.x - 5.2, y: noseC.y - 2.2, width: 3.4, height: 4.2))
                ctx.fillEllipse(in: CGRect(x: noseC.x + 1.6, y: noseC.y - 2.0, width: 3.2, height: 4.0))
            }
            // Philtrum + tiny smile.
            ctx.setStrokeColor(p.nose.cg(0.8))
            ctx.setLineWidth(isTeddy ? 1.8 : 1.6)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: noseC.x, y: noseC.y - (isTeddy ? 6.5 : 5.5)))
            ctx.addLine(to: CGPoint(x: noseC.x, y: noseC.y - (isTeddy ? 12 : 11.5)))
            ctx.addQuadCurve(
                to: CGPoint(x: noseC.x - (isTeddy ? 11 : 13), y: noseC.y - (isTeddy ? 11 : 12.5)),
                control: CGPoint(x: noseC.x - 5, y: noseC.y - (isTeddy ? 15 : 16.5)))
            ctx.strokePath()
            if isTeddy {
                // Soft chin fluff shadow under the ball face.
                ctx.setFillColor(p.dark.cg(0.1))
                ctx.fillEllipse(in: CGRect(
                    x: skullC.x - headR * 0.15, y: skullC.y - headR * 1.05,
                    width: headR * 0.9, height: headR * 0.32))
            } else {
                ctx.setFillColor(p.dark.cg(0.12))
                ctx.fillEllipse(in: CGRect(
                    x: skullC.x + headR * 0.15, y: skullC.y - headR * 0.95,
                    width: headR * 0.7, height: headR * 0.28))
            }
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
                softSilhouetteBase(ctx, path: path)
                fillGradient(ctx, path: path, top: p.base.cg, bottom: p.dark.cg,
                             from: CGPoint(x: 0, y: H), to: CGPoint(x: 0, y: 0))
                fillVolume(ctx, path: path, center: CGPoint(x: W * 0.5, y: H * 0.4), radius: H * 0.55)
                furStrokes(ctx, in: CGRect(x: 0, y: 0, width: W, height: H),
                           clip: path, angle: .pi / 2 + 0.1, seed: 12, density: 36)
                // Pinkish inner ear with soft edge.
                let inner = CGMutablePath()
                inner.move(to: CGPoint(x: W * 0.28, y: 4))
                inner.addQuadCurve(to: CGPoint(x: W * 0.5, y: H * 0.66), control: CGPoint(x: W * 0.3, y: H * 0.5))
                inner.addQuadCurve(to: CGPoint(x: W * 0.74, y: 4), control: CGPoint(x: W * 0.72, y: H * 0.5))
                inner.closeSubpath()
                ctx.setFillColor(CGColor(srgbRed: 0.86, green: 0.62, blue: 0.58, alpha: 0.55))
                ctx.addPath(inner)
                ctx.fillPath()
                ctx.setFillColor(p.light.cg(0.35))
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
                // Teddy ears are a shade deeper silver-gray (not black).
                let earColor: CGColor = isTeddy ? p.dark.cg
                    : breed.body.markings == .tricolor ? p.accent.cg
                    : breed.body.markings == .spots ? p.accent.cg : p.dark.cg
                softSilhouetteBase(ctx, path: path)
                ctx.setFillColor(earColor)
                ctx.addPath(path)
                ctx.fillPath()
                fillVolume(ctx, path: path, center: CGPoint(x: W * 0.48, y: H * 0.45), radius: H * 0.5)
                if isTeddy {
                    // Dense curly ear wool — darker cotton ball hanging beside the face.
                    woolBalls(
                        ctx, in: CGRect(x: 2, y: 2, width: W - 4, height: H - 4),
                        clip: path, seed: 88, density: 36, radius: max(3.5, W * 0.14))
                    ctx.saveGState(); ctx.addPath(path); ctx.clip()
                    ctx.setFillColor(p.base.cg(0.2))
                    ctx.fillEllipse(in: CGRect(x: W * 0.2, y: H * 0.2, width: W * 0.45, height: H * 0.5))
                    ctx.restoreGState()
                } else {
                    furStrokes(ctx, in: CGRect(x: 0, y: 0, width: W, height: H),
                               clip: path, angle: -.pi / 2, seed: 19, density: 40)
                    ctx.saveGState(); ctx.addPath(path); ctx.clip()
                    ctx.setFillColor(p.light.cg(0.18))
                    ctx.fillEllipse(in: CGRect(x: W * 0.22, y: H * 0.15, width: W * 0.4, height: H * 0.55))
                    ctx.restoreGState()
                    if curly {
                        tuft(ctx, along: [
                            CGPoint(x: W * 0.3, y: H * 0.3), CGPoint(x: W * 0.65, y: H * 0.24),
                            CGPoint(x: W * 0.46, y: H * 0.12),
                        ], radius: W * 0.2, color: earColor)
                    }
                }
            case .folded:
                path.move(to: CGPoint(x: W * 0.1, y: 0))
                path.addQuadCurve(to: CGPoint(x: W * 0.46, y: H), control: CGPoint(x: W * 0.06, y: H * 0.7))
                path.addQuadCurve(to: CGPoint(x: W * 0.94, y: 0), control: CGPoint(x: W * 0.96, y: H * 0.66))
                path.closeSubpath()
                softSilhouetteBase(ctx, path: path)
                fillGradient(ctx, path: path, top: p.base.cg, bottom: p.dark.cg,
                             from: CGPoint(x: 0, y: H), to: CGPoint(x: 0, y: 0))
                fillVolume(ctx, path: path, center: CGPoint(x: W * 0.5, y: H * 0.35), radius: H * 0.5)
                furStrokes(ctx, in: CGRect(x: 0, y: 0, width: W, height: H),
                           clip: path, angle: .pi / 2, seed: 28, density: 32)
                // Folded tip flap.
                let flap = CGMutablePath()
                flap.move(to: CGPoint(x: W * 0.2, y: H * 0.72))
                flap.addQuadCurve(to: CGPoint(x: W * 0.78, y: H * 0.72), control: CGPoint(x: W * 0.5, y: H * 1.06))
                flap.addQuadCurve(to: CGPoint(x: W * 0.46, y: H * 0.5), control: CGPoint(x: W * 0.5, y: H * 0.6))
                flap.closeSubpath()
                ctx.setFillColor(p.dark.cg(0.92))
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
        case .pompom: isTeddy
            ? CGSize(width: 38, height: 48)
            : CGSize(width: 30, height: 42)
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
                // Short stalk + fluffy ball (teddy-cut pompon).
                ctx.setStrokeColor(p.base.cg)
                ctx.setLineWidth(isTeddy ? 6 : 5)
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: W * 0.72, y: 3))
                ctx.addLine(to: CGPoint(x: W * 0.52, y: H * 0.42))
                ctx.strokePath()
                if isTeddy {
                    let balls: [CGPoint] = [
                        CGPoint(x: W * 0.5, y: H * 0.68),
                        CGPoint(x: W * 0.32, y: H * 0.58),
                        CGPoint(x: W * 0.68, y: H * 0.58),
                        CGPoint(x: W * 0.42, y: H * 0.48),
                        CGPoint(x: W * 0.58, y: H * 0.48),
                        CGPoint(x: W * 0.5, y: H * 0.78),
                        CGPoint(x: W * 0.38, y: H * 0.7),
                        CGPoint(x: W * 0.62, y: H * 0.7),
                    ]
                    tuft(ctx, along: balls, radius: 9, color: p.base.cg)
                    tuft(ctx, along: [
                        CGPoint(x: W * 0.5, y: H * 0.62),
                        CGPoint(x: W * 0.45, y: H * 0.55),
                    ], radius: 6, color: p.light.cg)
                    woolBalls(
                        ctx,
                        in: CGRect(x: W * 0.18, y: H * 0.38, width: W * 0.64, height: H * 0.55),
                        clip: nil, seed: 99, density: 22, radius: 4.5)
                } else {
                    tuft(ctx, along: [
                        CGPoint(x: W * 0.5, y: H * 0.72), CGPoint(x: W * 0.34, y: H * 0.6),
                        CGPoint(x: W * 0.66, y: H * 0.6), CGPoint(x: W * 0.5, y: H * 0.55),
                    ], radius: 8, color: p.base.cg)
                }
            }
        }
    }
}
