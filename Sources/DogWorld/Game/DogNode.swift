import SpriteKit

/// A fully assembled, animatable dog built from DogPainter textures.
/// Parts are layered and pivoted so legs swing, the tail wags, ears
/// flick, and the head bobs. The whole rig faces right by default and
/// is mirrored via `face(_:)`.
final class DogNode: SKNode {
    let breed: Breed

    private let body = SKSpriteNode()
    private let neck = SKSpriteNode()
    private let head = SKNode()
    private let headSprite = SKSpriteNode()
    private let nearEar = SKSpriteNode()
    private let farEar = SKSpriteNode()
    private let tail = SKSpriteNode()
    private var legs: [SKSpriteNode] = []
    private let outfitLayer = SKNode()
    private let nameLabel = SKLabelNode(fontNamed: "Arial Rounded MT Bold")
    private let bubble = SKShapeNode(circleOfRadius: 1)

    private let painter: DogPainter
    private var facingRight = true
    private var walking = false

    init(breed: Breed) {
        self.breed = breed
        self.painter = DogPainter(breed: breed)
        super.init()
        assemble()
        idle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Approximate standing height in points, for ground placement.
    var standHeight: CGFloat { painter.legLen + painter.bodyHt * 0.5 + painter.headR }

    // MARK: - Assembly

    private func assemble() {
        let legY = painter.legLen
        let bodyCenterY = legY + painter.bodyHt * 0.45

        // Soft contact shadow under the paws — grounds the dog in the scene.
        let shadowW = painter.bodyLen * 0.85
        let shadow = SKShapeNode(ellipseOf: CGSize(width: shadowW, height: 14))
        shadow.fillColor = SKColor(white: 0, alpha: 0.18)
        shadow.strokeColor = .clear
        shadow.position = CGPoint(x: 0, y: 4)
        shadow.zPosition = 0
        shadow.name = "groundShadow"
        addChild(shadow)

        let bodyTex = painter.bodyTexture()
        body.texture = bodyTex
        body.size = painter.bodySize
        body.position = CGPoint(x: 0, y: bodyCenterY)
        body.zPosition = 5

        // Legs: far pair behind the body, near pair in front, spaced along
        // the torso. Pivot at the hip (top) so they swing like pendulums.
        let frontTex = painter.legTexture(rear: false)
        let rearTex = painter.legTexture(rear: true)
        let legSize = painter.legSize
        let halfLen = painter.bodyLen * 0.5
        let positions: [(x: CGFloat, rear: Bool, z: CGFloat)] = [
            (halfLen * 0.62, false, 2),   // far front
            (-halfLen * 0.6, true, 2),    // far rear
            (halfLen * 0.62, false, 8),   // near front
            (-halfLen * 0.6, true, 8),    // near rear
        ]
        for (i, spec) in positions.enumerated() {
            let leg = SKSpriteNode(texture: spec.rear ? rearTex : frontTex)
            leg.size = legSize
            leg.anchorPoint = CGPoint(x: 0.5, y: 1)      // pivot at hip
            leg.position = CGPoint(x: spec.x, y: legY + painter.bodyHt * 0.12)
            leg.zPosition = spec.z
            // Far legs are dimmed slightly for depth.
            leg.color = .black
            leg.colorBlendFactor = spec.z < 5 ? 0.18 : 0
            addChild(leg)
            legs.append(leg)
            _ = i
        }

        // Neck wedge bridging shoulder → head so the head never floats.
        let neckBottom = CGPoint(x: halfLen * 0.66, y: bodyCenterY + painter.bodyHt * 0.34)
        let neckTopY = bodyCenterY + painter.bodyHt * 0.34 + painter.neckLen + painter.headR * 0.5
        neck.texture = painter.neckTexture(height: neckTopY - neckBottom.y)
        neck.size = painter.neckSize(height: neckTopY - neckBottom.y)
        neck.anchorPoint = CGPoint(x: 0.5, y: 0)
        neck.position = neckBottom
        neck.zPosition = 6
        addChild(neck)

        addChild(body)

        // Tail pinned at the rump. Curled tails attach lower and inward so
        // they wrap over the back instead of floating above it.
        tail.texture = painter.tailTexture()
        tail.size = painter.tailSizePts
        let curled = breed.body.tailType == .curl
        let pompom = breed.body.tailType == .pompom
        if curled {
            tail.anchorPoint = CGPoint(x: 0.5, y: 0.0)
        } else if pompom {
            tail.anchorPoint = CGPoint(x: 0.7, y: 0.05)
        } else {
            tail.anchorPoint = CGPoint(x: 0.85, y: 0.1)
        }
        tail.position = CGPoint(
            x: -halfLen + (curled ? 10 : pompom ? -2 : -4),
            y: bodyCenterY + painter.bodyHt * (curled ? 0.22 : pompom ? 0.08 : 0.1))
        tail.zPosition = curled ? 7 : 3
        addChild(tail)

        // Head group at the withers.
        let headTex = painter.headTexture()
        headSprite.texture = headTex
        headSprite.size = painter.headSize
        headSprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)

        let earTex = painter.earTexture()
        // Erect ears pivot at their base and stand up; floppy ears pivot at
        // the top and hang down beside the head.
        let floppy = breed.body.earType == .floppy
        for ear in [farEar, nearEar] {
            ear.texture = earTex
            ear.size = painter.earSizePts
            ear.anchorPoint = floppy ? CGPoint(x: 0.5, y: 0.95) : CGPoint(x: 0.5, y: 0.1)
        }
        // Ear bases sit on the skull dome (the dome is centered left-of-middle
        // in the head texture because the muzzle extends right).
        let domeX = (painter.headR + 6) - painter.headSize.width * 0.5
        let domeY = painter.headR * 0.78
        if floppy {
            farEar.position = CGPoint(
                x: domeX - painter.headR * 0.5,
                y: domeY + painter.headR * 0.05)
            farEar.zRerotate(0.32)
            nearEar.position = CGPoint(
                x: domeX + painter.headR * 0.42,
                y: domeY)
            nearEar.zRerotate(-0.3)
        } else {
            farEar.position = CGPoint(x: domeX - painter.headR * 0.3, y: domeY)
            farEar.zRerotate(-0.18)
            nearEar.position = CGPoint(x: domeX + painter.headR * 0.34, y: domeY - painter.headR * 0.06)
            nearEar.zRerotate(0.1)
        }
        farEar.zPosition = -1
        farEar.color = .black; farEar.colorBlendFactor = 0.15
        nearEar.zPosition = 1

        head.addChild(farEar)
        head.addChild(headSprite)
        head.addChild(nearEar)
        // Sit the head atop the neck, pulled back so its jaw overlaps the
        // neck/shoulder rather than hovering ahead of the body.
        head.position = CGPoint(
            x: halfLen * 0.66 + painter.headSize.width * 0.12,
            y: neckTopY)
        head.zPosition = 10
        addChild(head)

        outfitLayer.zPosition = 12
        addChild(outfitLayer)

        // Floating name tag.
        nameLabel.fontSize = 20
        nameLabel.fontColor = SKColor(red: 0.27, green: 0.2, blue: 0.12, alpha: 1)
        nameLabel.verticalAlignmentMode = .bottom
        nameLabel.position = CGPoint(x: 0, y: head.position.y + painter.headR + 18)
        nameLabel.zPosition = 30
        addChild(nameLabel)

        // Bubble helmet (undersea), hidden by default.
        bubble.path = CGPath(ellipseIn: CGRect(
            x: -painter.headR - 14, y: -painter.headR - 14,
            width: (painter.headR + 14) * 2, height: (painter.headR + 14) * 2), transform: nil)
        bubble.strokeColor = SKColor(white: 0.85, alpha: 0.7)
        bubble.lineWidth = 2.5
        bubble.fillColor = SKColor(red: 0.7, green: 0.9, blue: 1, alpha: 0.16)
        bubble.position = head.position
        bubble.zPosition = 20
        bubble.isHidden = true
        addChild(bubble)
    }

    // MARK: - Configuration

    func setName(_ name: String) { nameLabel.text = name }
    func hideName() { nameLabel.isHidden = true }

    func setOutfit(_ outfit: Outfit?) {
        outfitLayer.removeAllChildren()
        guard let outfit else { return }
        for node in OutfitPainter(painter: painter).nodes(for: outfit, head: head.position) {
            outfitLayer.addChild(node)
        }
    }

    func setBubbleHelmet(_ on: Bool) { bubble.isHidden = !on }

    /// Keep the whole dog standing upright. Never leave residual zRotation
    /// (no cartwheels / 360° flips) or uneven x/y scale.
    func standUpright() {
        removeAction(forKey: "spin")
        removeAction(forKey: "play")
        zRotation = 0
        let mag = max(abs(xScale), abs(yScale), 0.01)
        xScale = facingRight ? mag : -mag
        yScale = mag
        keepNameReadable()
    }

    /// The whole dog flips via a negative xScale when facing left; flip the
    /// name tag back so the text never reads mirrored.
    private func keepNameReadable() {
        nameLabel.xScale = facingRight ? 1 : -1
    }

    /// Set overall size while preserving left/right facing (SKAction.scale(to:)
    /// always writes a positive xScale, so call this after growth/age anims).
    func setScaleMagnitude(_ magnitude: CGFloat) {
        let mag = max(magnitude, 0.01)
        xScale = facingRight ? mag : -mag
        yScale = mag
        keepNameReadable()
    }

    func face(right: Bool) {
        if right != facingRight {
            facingRight = right
        }
        // Always re-apply scale so a leftover yScale squish can't stretch the dog.
        standUpright()
    }

    // MARK: - Animations

    func idle() {
        walking = false
        standUpright()
        legs.forEach { $0.removeAction(forKey: "gait"); $0.zRotation = 0 }
        // Gentle breathing + tail sway + ear twitch loop.
        body.removeAllActions()
        // Reset body local scale/position so bounce leftover doesn't stack.
        body.setScale(1)
        let breathe = SKAction.sequence([
            .scaleY(to: 1.012, duration: 0.95), .scaleY(to: 1.0, duration: 0.95)])
        body.run(.repeatForever(breathe), withKey: "idle")
        wagTail(times: 0)  // slow idle sway
        let twitch = SKAction.sequence([
            .wait(forDuration: 2.2),
            .rotate(toAngle: 0.14, duration: 0.12), .rotate(toAngle: 0.06, duration: 0.12)])
        nearEar.run(.repeatForever(twitch), withKey: "twitch")
        bobHead(speed: 1)
    }

    func walk() {
        standUpright()
        guard !walking else { return }
        walking = true
        nearEar.removeAction(forKey: "twitch")
        body.removeAction(forKey: "idle")
        body.setScale(1)
        bobHead(speed: 1.8)
        // Realistic trot: modest stride angle (big angles looked like flips).
        // Diagonal gait: near-front + far-rear together.
        let period = 0.38
        let amp: CGFloat = 0.28
        for (i, leg) in legs.enumerated() {
            leg.removeAction(forKey: "gait")
            leg.zRotation = 0
            // legs: 0 far-front, 1 far-rear, 2 near-front, 3 near-rear
            let diagonalA = (i == 0 || i == 3)
            let swing = SKAction.sequence([
                .rotate(toAngle: diagonalA ? amp : -amp, duration: period / 2),
                .rotate(toAngle: diagonalA ? -amp : amp, duration: period / 2),
            ])
            swing.timingMode = .easeInEaseOut
            leg.run(.repeatForever(swing), withKey: "gait")
        }
        // Slight body bounce only (never rotate the whole dog).
        let bounce = SKAction.sequence([
            .moveBy(x: 0, y: 2.5, duration: period / 2),
            .moveBy(x: 0, y: -2.5, duration: period / 2)])
        bounce.timingMode = .easeInEaseOut
        body.run(.repeatForever(bounce), withKey: "bounce")
        wagTail(times: 3)
    }

    func stopWalking() {
        walking = false
        body.removeAction(forKey: "bounce")
        // Snap body back to its assembled rest Y (bounce uses relative moves).
        let restY = painter.legLen + painter.bodyHt * 0.45
        body.run(.moveTo(y: restY, duration: 0.08))
        idle()
    }

    /// Happy in-place play: hops + tail wag only. **Never** rotates the whole
    /// dog (no 360° cartwheels / flip-flops).
    func happyPlay(completion: (() -> Void)? = nil) {
        standUpright()
        wagTail(times: 5)
        let hop = SKAction.sequence([
            .moveBy(x: 0, y: 16, duration: 0.12),
            .moveBy(x: 0, y: -16, duration: 0.12),
            .moveBy(x: 0, y: 10, duration: 0.10),
            .moveBy(x: 0, y: -10, duration: 0.10),
            .run { [weak self] in
                self?.standUpright()
                completion?()
            },
        ])
        run(hop, withKey: "play")
    }

    /// Legacy name — same as `happyPlay` (no spinning).
    func happySpin(completion: (() -> Void)? = nil) {
        happyPlay(completion: completion)
    }

    func wagTail(times: Int) {
        tail.removeAction(forKey: "wag")
        let amp: CGFloat = times > 0 ? 0.42 : 0.16
        let dur = times > 0 ? 0.16 : 0.8
        let wag = SKAction.sequence([
            .rotate(toAngle: amp, duration: dur),
            .rotate(toAngle: -amp * 0.55, duration: dur),
        ])
        wag.timingMode = .easeInEaseOut
        tail.run(.repeatForever(wag), withKey: "wag")
    }

    /// Happy bark pose: fast wag + head bob — never whole-body spin or flip.
    func celebrate() {
        standUpright()
        wagTail(times: 5)
        head.removeAction(forKey: "celebrate")
        let bob = SKAction.sequence([
            .moveBy(x: 0, y: 6, duration: 0.1),
            .moveBy(x: 0, y: -6, duration: 0.12),
            .moveBy(x: 0, y: 4, duration: 0.08),
            .moveBy(x: 0, y: -4, duration: 0.1),
        ])
        head.run(bob, withKey: "celebrate")
        run(.sequence([.wait(forDuration: 1.2), .run { [weak self] in
            self?.standUpright()
            self?.wagTail(times: self?.walking == true ? 3 : 0)
        }]))
    }

    /// A quick downward head dip — used when eating. Only the head moves
    /// (no body rotation), so the dog never tips over or spins.
    func nibble() {
        head.run(.sequence([
            .moveBy(x: 0, y: -12, duration: 0.12),
            .moveBy(x: 0, y: 12, duration: 0.14)]))
        wagTail(times: 4)
    }

    // MARK: - Mouth (bones, flowers, crops)

    /// Puts `item` in the dog's mouth. It rides on the head so it bobs and
    /// flips with the dog. Replaces anything already held.
    func carryInMouth(_ item: SKNode) {
        dropFromMouth()
        item.removeFromParent()
        item.name = "mouthItem"
        let w = painter.headSize.width, h = painter.headSize.height
        item.position = CGPoint(x: w * 0.5 - 14, y: -h * 0.22)
        item.zPosition = 4
        head.addChild(item)
        nibble()
    }

    var mouthItem: SKNode? { head.childNode(withName: "mouthItem") }

    /// Parent-space y just above the name tag — floating texts start here
    /// so they never sit on top of the dog's name.
    var aboveNameY: CGFloat {
        position.y + (nameLabel.position.y + nameLabel.fontSize + 14) * abs(yScale)
    }

    func dropFromMouth() {
        head.childNode(withName: "mouthItem")?.removeFromParent()
    }

    /// Front paws scrape the ground fast while the head dips — repeats
    /// `times` and lasts ~0.3 s each. Body never tilts.
    func digPaws(times: Int) {
        stopWalking()
        let front = [legs[0], legs[2]]
        for (i, leg) in front.enumerated() {
            leg.removeAction(forKey: "dig")
            let scrape = SKAction.sequence([
                .rotate(toAngle: i == 0 ? -0.7 : 0.5, duration: 0.07),
                .rotate(toAngle: i == 0 ? 0.5 : -0.7, duration: 0.08),
            ])
            leg.run(.sequence([.repeat(scrape, count: times * 2),
                               .rotate(toAngle: 0, duration: 0.06)]), withKey: "dig")
        }
        let dip = SKAction.sequence([.moveBy(x: 0, y: -8, duration: 0.15),
                                     .moveBy(x: 0, y: 8, duration: 0.15)])
        head.run(.repeat(dip, count: times), withKey: "dig")
        wagTail(times: times)
    }

    /// Puppy huddles low behind mom when something scary appears.
    func cower() {
        stopWalking()
        standUpright()
        removeAction(forKey: "cower")
        // Only the head dips — never squash whole-node scale (would skew face).
        let duck = SKAction.sequence([
            .run { [weak self] in
                self?.head.run(.sequence([
                    .moveBy(x: 0, y: -8, duration: 0.1),
                    .moveBy(x: 0, y: 8, duration: 0.12),
                ]))
            },
            .wait(forDuration: 0.4),
        ])
        run(.repeat(duck, count: 4), withKey: "cower")
        wagTail(times: 0)
    }

    /// Mom's protective bark-and-brace pose (no whole-body tilt).
    func protectStance() {
        stopWalking()
        standUpright()
        wagTail(times: 0)
        head.run(.sequence([
            .moveBy(x: 6, y: 0, duration: 0.1),
            .moveBy(x: -6, y: 0, duration: 0.12),
        ]), withKey: "protect")
    }

    private func bobHead(speed: Double) {
        head.removeAction(forKey: "bob")
        let bob = SKAction.sequence([
            .rotate(toAngle: 0.04, duration: 0.5 / speed),
            .rotate(toAngle: -0.02, duration: 0.5 / speed)])
        bob.timingMode = .easeInEaseOut
        head.run(.repeatForever(bob), withKey: "bob")
    }
}

private extension SKSpriteNode {
    /// Sets initial resting rotation (named to avoid clashing with zRotation).
    func zRerotate(_ angle: CGFloat) { zRotation = angle }
}
