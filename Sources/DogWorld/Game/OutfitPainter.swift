import SpriteKit

/// Draws outfit layers sized to a specific dog. Positions are expressed
/// relative to the body (origin at the dog's feet center) and the head
/// node's position, matching DogNode's coordinate space.
@MainActor
struct OutfitPainter {
    let painter: DogPainter

    private var bodyCenterY: CGFloat { painter.legLen + painter.bodyHt * 0.45 }
    private var halfLen: CGFloat { painter.bodyLen * 0.5 }

    func nodes(for outfit: Outfit, head: CGPoint) -> [SKNode] {
        switch outfit.id {
        case "scarf": [scarf()]
        case "raincoat": [raincoat()]
        case "harness": [harness()]
        case "crown": [crown(head: head)]
        case "detective": [hat(head: head)]
        case "cape": [cape()]
        default: []
        }
    }

    private func sprite(_ size: CGSize, at point: CGPoint, z: CGFloat, draw: (CGContext) -> Void) -> SKSpriteNode {
        let node = SKSpriteNode(texture: DogPainter.canvas(size, draw: draw))
        node.size = size
        node.position = point
        node.zPosition = z
        return node
    }

    private func scarf() -> SKSpriteNode {
        let w = painter.bodyHt * 0.9, h = painter.bodyHt * 0.7
        return sprite(CGSize(width: w, height: h),
                      at: CGPoint(x: halfLen * 0.5, y: bodyCenterY + painter.bodyHt * 0.34), z: 14) { ctx in
            ctx.setFillColor(CGColor(srgbRed: 0.86, green: 0.22, blue: 0.2, alpha: 1))
            ctx.fill(CGRect(x: 0, y: h * 0.45, width: w, height: h * 0.4))
            // hanging knot
            let knot = CGRect(x: w * 0.5, y: h * 0.05, width: w * 0.28, height: h * 0.55)
            ctx.fillEllipse(in: knot)
            ctx.setStrokeColor(CGColor(srgbRed: 0.7, green: 0.12, blue: 0.12, alpha: 1))
            ctx.setLineWidth(2)
            ctx.stroke(CGRect(x: 0, y: h * 0.45, width: w, height: h * 0.4))
        }
    }

    private func raincoat() -> SKSpriteNode {
        let w = painter.bodyLen * 0.9, h = painter.bodyHt * 0.9
        return sprite(CGSize(width: w, height: h),
                      at: CGPoint(x: -halfLen * 0.1, y: bodyCenterY + painter.bodyHt * 0.1), z: 13) { ctx in
            ctx.setFillColor(CGColor(srgbRed: 0.98, green: 0.8, blue: 0.16, alpha: 0.96))
            let coat = CGMutablePath()
            coat.addRoundedRect(in: CGRect(x: 0, y: h * 0.1, width: w, height: h * 0.8),
                                cornerWidth: 14, cornerHeight: 14)
            ctx.addPath(coat); ctx.fillPath()
            // hood at the front
            ctx.fillEllipse(in: CGRect(x: w * 0.66, y: h * 0.5, width: w * 0.34, height: h * 0.5))
            ctx.setStrokeColor(CGColor(srgbRed: 0.85, green: 0.62, blue: 0.0, alpha: 1))
            ctx.setLineWidth(2.5)
            for i in 1..<4 {
                let x = w * CGFloat(i) / 4
                ctx.move(to: CGPoint(x: x, y: h * 0.12)); ctx.addLine(to: CGPoint(x: x, y: h * 0.88))
            }
            ctx.strokePath()
        }
    }

    private func harness() -> SKSpriteNode {
        let w = painter.bodyHt * 0.95, h = painter.bodyHt * 0.95
        return sprite(CGSize(width: w, height: h),
                      at: CGPoint(x: halfLen * 0.45, y: bodyCenterY), z: 14) { ctx in
            ctx.setStrokeColor(CGColor(srgbRed: 0.16, green: 0.42, blue: 0.82, alpha: 1))
            ctx.setLineWidth(8); ctx.setLineCap(.round)
            ctx.addEllipse(in: CGRect(x: w * 0.2, y: h * 0.2, width: w * 0.6, height: h * 0.6))
            ctx.strokePath()
            ctx.move(to: CGPoint(x: w * 0.5, y: h * 0.8))
            ctx.addLine(to: CGPoint(x: w * 0.5, y: h * 0.95))
            ctx.strokePath()
            ctx.setFillColor(CGColor(srgbRed: 0.95, green: 0.78, blue: 0.2, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: w * 0.4, y: h * 0.42, width: w * 0.2, height: h * 0.2))
        }
    }

    private func crown(head: CGPoint) -> SKSpriteNode {
        let s = painter.headR * 1.5
        return sprite(CGSize(width: s, height: s * 0.8),
                      at: CGPoint(x: head.x, y: head.y + painter.headR * 1.05), z: 31) { ctx in
            let w = s, h = s * 0.8
            ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.82, blue: 0.2, alpha: 1))
            let crown = CGMutablePath()
            crown.move(to: CGPoint(x: w * 0.1, y: h * 0.2))
            crown.addLine(to: CGPoint(x: w * 0.1, y: h * 0.6))
            crown.addLine(to: CGPoint(x: w * 0.28, y: h * 0.35))
            crown.addLine(to: CGPoint(x: w * 0.5, y: h * 0.78))
            crown.addLine(to: CGPoint(x: w * 0.72, y: h * 0.35))
            crown.addLine(to: CGPoint(x: w * 0.9, y: h * 0.6))
            crown.addLine(to: CGPoint(x: w * 0.9, y: h * 0.2))
            crown.closeSubpath()
            ctx.addPath(crown); ctx.fillPath()
            ctx.setFillColor(CGColor(srgbRed: 0.9, green: 0.25, blue: 0.3, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: w * 0.43, y: h * 0.28, width: w * 0.14, height: h * 0.16))
        }
    }

    private func hat(head: CGPoint) -> SKSpriteNode {
        let s = painter.headR * 2.0
        return sprite(CGSize(width: s, height: s * 0.7),
                      at: CGPoint(x: head.x, y: head.y + painter.headR * 0.95), z: 31) { ctx in
            let w = s, h = s * 0.7
            ctx.setFillColor(CGColor(srgbRed: 0.6, green: 0.42, blue: 0.3, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: 0, y: h * 0.1, width: w, height: h * 0.3))      // brim
            ctx.fillEllipse(in: CGRect(x: w * 0.22, y: h * 0.3, width: w * 0.56, height: h * 0.6)) // crown
            ctx.setStrokeColor(CGColor(srgbRed: 0.4, green: 0.27, blue: 0.18, alpha: 1))
            ctx.setLineWidth(4)
            ctx.stroke(CGRect(x: w * 0.22, y: h * 0.38, width: w * 0.56, height: h * 0.12))
        }
    }

    private func cape() -> SKSpriteNode {
        let w = painter.bodyLen * 0.7, h = painter.bodyHt * 1.1
        return sprite(CGSize(width: w, height: h),
                      at: CGPoint(x: -halfLen * 0.4, y: bodyCenterY + painter.bodyHt * 0.1), z: 1) { ctx in
            let stripes: [CGColor] = [
                CGColor(srgbRed: 0.9, green: 0.2, blue: 0.2, alpha: 0.95),
                CGColor(srgbRed: 0.97, green: 0.6, blue: 0.1, alpha: 0.95),
                CGColor(srgbRed: 0.96, green: 0.85, blue: 0.2, alpha: 0.95),
                CGColor(srgbRed: 0.3, green: 0.75, blue: 0.35, alpha: 0.95),
                CGColor(srgbRed: 0.2, green: 0.5, blue: 0.9, alpha: 0.95),
                CGColor(srgbRed: 0.55, green: 0.3, blue: 0.8, alpha: 0.95),
            ]
            let band = h / CGFloat(stripes.count)
            for (i, c) in stripes.enumerated() {
                ctx.setFillColor(c)
                let cape = CGMutablePath()
                let y0 = CGFloat(i) * band
                cape.move(to: CGPoint(x: w, y: y0 + band))
                cape.addLine(to: CGPoint(x: w, y: y0))
                cape.addQuadCurve(to: CGPoint(x: 0, y: y0 + band * 0.4),
                                  control: CGPoint(x: w * 0.4, y: y0 - band * 0.6))
                cape.addLine(to: CGPoint(x: 0, y: y0 + band * 1.4))
                cape.closeSubpath()
                ctx.addPath(cape); ctx.fillPath()
            }
        }
    }
}
