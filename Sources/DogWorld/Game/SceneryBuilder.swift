import SpriteKit

/// Builds the painted backdrop for each location and crossfades between
/// day and night. The world is a fixed design space (see GameScene); the
/// backdrop fills it and sits behind everything at a low zPosition.
@MainActor
final class SceneryBuilder {
    let size: CGSize
    /// Y of the ground line; dogs walk on or above it.
    let groundY: CGFloat

    private let root = SKNode()
    private var dayNodes: [SKNode] = []
    private var nightNodes: [SKNode] = []
    private var skySprite = SKSpriteNode()

    init(size: CGSize) {
        self.size = size
        self.groundY = size.height * 0.26
        root.zPosition = -100
    }

    var node: SKNode { root }

    // MARK: - Building

    func build(location: Location, night: Bool) {
        root.removeAllChildren()
        dayNodes = []
        nightNodes = []

        // Sky over-draws far above the design height so a zoomed-out camera
        // (portrait iPhone) never reveals void above the world.
        skySprite = SKSpriteNode(texture: skyTexture(for: location, night: night))
        skySprite.size = CGSize(width: size.width, height: size.height * 2)
        skySprite.anchorPoint = CGPoint(x: 0.5, y: 0)
        skySprite.position = CGPoint(x: size.width / 2, y: 0)
        skySprite.zPosition = -100
        root.addChild(skySprite)

        // Soil strip below y=0 for the same reason.
        let soil = SKSpriteNode(color: soilColor(for: location),
                                size: CGSize(width: size.width, height: 400))
        soil.anchorPoint = CGPoint(x: 0.5, y: 1)
        soil.position = CGPoint(x: size.width / 2, y: 1)
        soil.zPosition = -59
        root.addChild(soil)

        switch location {
        case .home: buildHome()
        case .meadow: buildMeadow()
        case .village: buildVillage()
        case .beach: buildBeach()
        case .underseaTemple: buildTemple()
        }

        applyNight(night, animated: false)
    }

    /// Crossfade sky + swap day/night-only props.
    func setNight(_ night: Bool, location: Location) {
        let newSky = skyTexture(for: location, night: night)
        skySprite.run(.sequence([
            .fadeAlpha(to: 0.4, duration: 0.35),
            .run { [weak self] in self?.skySprite.texture = newSky },
            .fadeAlpha(to: 1, duration: 0.35),
        ]))
        applyNight(night, animated: true)
    }

    private func applyNight(_ night: Bool, animated: Bool) {
        let dur = animated ? 0.5 : 0
        for n in dayNodes { n.run(.fadeAlpha(to: night ? 0 : 1, duration: dur)) }
        for n in nightNodes { n.run(.fadeAlpha(to: night ? 1 : 0, duration: dur)) }
    }

    private func addDay(_ n: SKNode) { n.zPosition = -50; dayNodes.append(n); root.addChild(n) }
    private func addNight(_ n: SKNode) { n.zPosition = -49; n.alpha = 0; nightNodes.append(n); root.addChild(n) }
    private func addProp(_ n: SKNode, z: CGFloat = -40) { n.zPosition = z; root.addChild(n) }

    private func soilColor(for location: Location) -> SKColor {
        switch location {
        case .home: SKColor(red: 0.55, green: 0.4, blue: 0.24, alpha: 1)
        case .meadow, .village: SKColor(red: 0.32, green: 0.5, blue: 0.2, alpha: 1)
        case .beach: SKColor(red: 0.82, green: 0.7, blue: 0.45, alpha: 1)
        case .underseaTemple: SKColor(red: 0.1, green: 0.22, blue: 0.3, alpha: 1)
        }
    }

    // MARK: - Sky

    private func skyTexture(for location: Location, night: Bool) -> SKTexture {
        let (top, bottom): (UInt32, UInt32)
        switch (location, night) {
        case (.underseaTemple, false): (top, bottom) = (0x1E88A8, 0x0B3E54)
        case (.underseaTemple, true): (top, bottom) = (0x0A2B3D, 0x041824)
        case (_, false): (top, bottom) = (0x8FD3F0, 0xDDF3E4)
        case (_, true): (top, bottom) = (0x1A2348, 0x35305E)
        }
        // Painted as a narrow strip and stretched: the gradient is vertical,
        // and a full-world-width canvas would exceed Metal's texture limit.
        return DogPainter.canvas(CGSize(width: 32, height: size.height)) { ctx in
            let g = CGGradient(colorsSpace: nil,
                               colors: [hex(top), hex(bottom)] as CFArray, locations: [0, 1])!
            ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: size.height),
                                   end: CGPoint(x: 0, y: 0), options: [])
        }
    }

    // MARK: - Ground helper

    private func groundSprite(top: UInt32, bottom: UInt32) -> SKSpriteNode {
        let s = SKSpriteNode(texture: DogPainter.canvas(CGSize(width: 32, height: groundY)) { ctx in
            let g = CGGradient(colorsSpace: nil,
                               colors: [hex(top), hex(bottom)] as CFArray, locations: [0, 1])!
            ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: groundY),
                                   end: CGPoint(x: 0, y: 0), options: [])
        })
        s.size = CGSize(width: size.width, height: groundY)
        s.position = CGPoint(x: size.width / 2, y: groundY / 2)
        return s
    }

    // MARK: - Celestial bodies + stars (shared day/night accents)

    private func sun() -> SKNode {
        let n = SKShapeNode(circleOfRadius: 46)
        n.fillColor = SKColor(red: 1, green: 0.92, blue: 0.5, alpha: 1)
        n.strokeColor = .clear
        n.glowWidth = 8
        n.position = CGPoint(x: size.width * 0.5 - 360, y: size.height * 0.82)
        let pulse = SKAction.sequence([.scale(to: 1.05, duration: 1.6), .scale(to: 1.0, duration: 1.6)])
        n.run(.repeatForever(pulse))
        return n
    }

    private func moonAndStars() -> SKNode {
        let n = SKNode()
        let moon = SKShapeNode(circleOfRadius: 38)
        moon.fillColor = SKColor(white: 0.96, alpha: 1)
        moon.strokeColor = .clear
        moon.glowWidth = 6
        moon.position = CGPoint(x: size.width * 0.5 + 360, y: size.height * 0.82)
        let crater = SKShapeNode(circleOfRadius: 36)
        crater.fillColor = SKColor(red: 0.3, green: 0.33, blue: 0.45, alpha: 0.25)
        crater.strokeColor = .clear
        crater.position = CGPoint(x: 12, y: 8)
        moon.addChild(crater)
        n.addChild(moon)
        var seed: UInt64 = 99
        for _ in 0..<110 {
            seed = seed &* 6364136223846793005 &+ 1; let fx = CGFloat(seed % 1000) / 1000
            seed = seed &* 6364136223846793005 &+ 1; let fy = CGFloat(seed % 1000) / 1000
            let star = SKShapeNode(circleOfRadius: 1.6 + CGFloat(seed % 2))
            star.fillColor = .white; star.strokeColor = .clear
            star.position = CGPoint(x: fx * size.width, y: groundY + fy * (size.height - groundY))
            let tw = SKAction.sequence([
                .fadeAlpha(to: 0.3, duration: 0.6 + Double(seed % 10) / 10),
                .fadeAlpha(to: 1, duration: 0.6 + Double(seed % 7) / 10)])
            star.run(.repeatForever(tw))
            n.addChild(star)
        }
        return n
    }

    private func fireflies() -> SKNode {
        let n = SKNode()
        var seed: UInt64 = 7
        for _ in 0..<36 {
            seed = seed &* 2862933555777941757 &+ 1; let fx = CGFloat(seed % 1000) / 1000
            seed = seed &* 2862933555777941757 &+ 1; let fy = CGFloat(seed % 1000) / 1000
            let fly = SKShapeNode(circleOfRadius: 2.6)
            fly.fillColor = SKColor(red: 0.85, green: 1, blue: 0.5, alpha: 1)
            fly.strokeColor = .clear; fly.glowWidth = 4
            let bx = fx * size.width, by = groundY * 0.5 + fy * size.height * 0.5
            fly.position = CGPoint(x: bx, y: by)
            let drift = SKAction.sequence([
                .move(by: CGVector(dx: 30 - CGFloat(seed % 60), dy: 20), duration: 2),
                .move(by: CGVector(dx: CGFloat(seed % 40) - 20, dy: -20), duration: 2)])
            let blink = SKAction.sequence([.fadeAlpha(to: 0.2, duration: 0.5), .fadeAlpha(to: 1, duration: 0.5)])
            fly.run(.repeatForever(.group([drift, blink])))
            n.addChild(fly)
        }
        return n
    }

    // MARK: - Home

    private func buildHome() {
        // Warm wall + wooden floor.
        let wall = SKSpriteNode(color: SKColor(red: 0.96, green: 0.88, blue: 0.78, alpha: 1),
                                size: CGSize(width: size.width, height: size.height - groundY))
        wall.position = CGPoint(x: size.width / 2, y: groundY + (size.height - groundY) / 2)
        wall.zPosition = -90
        root.addChild(wall)
        addProp(groundSprite(top: 0xC9A06B, bottom: 0xA87B45), z: -60)

        // Floor planks.
        let planks = SKNode()
        for i in stride(from: 0, to: Int(size.width), by: 80) {
            let line = SKShapeNode(rectOf: CGSize(width: 2, height: groundY))
            line.fillColor = SKColor(white: 0.3, alpha: 0.12); line.strokeColor = .clear
            line.position = CGPoint(x: CGFloat(i), y: groundY / 2)
            planks.addChild(line)
        }
        addProp(planks, z: -59)

        // Window showing sky (day shows sun glow, night shows moon).
        let win = SKShapeNode(rect: CGRect(x: size.width * 0.62, y: size.height * 0.5,
                                           width: 150, height: 130), cornerRadius: 8)
        win.lineWidth = 8
        win.strokeColor = SKColor(red: 0.55, green: 0.4, blue: 0.28, alpha: 1)
        let dayWin = win.copy() as! SKShapeNode
        dayWin.fillColor = SKColor(red: 0.6, green: 0.85, blue: 1, alpha: 1)
        addDay(dayWin)
        let nightWin = win.copy() as! SKShapeNode
        nightWin.fillColor = SKColor(red: 0.12, green: 0.15, blue: 0.35, alpha: 1)
        addNight(nightWin)
        addProp(win, z: -39)

        // Cozy rug + fireplace + dog bowl.
        let rug = SKShapeNode(ellipseOf: CGSize(width: 280, height: 90))
        rug.fillColor = SKColor(red: 0.8, green: 0.3, blue: 0.3, alpha: 0.85); rug.strokeColor = .clear
        rug.position = CGPoint(x: size.width * 0.4, y: groundY * 0.5)
        addProp(rug, z: -58)

        let bowl = SKShapeNode(ellipseOf: CGSize(width: 54, height: 26))
        bowl.fillColor = SKColor(red: 0.3, green: 0.6, blue: 0.9, alpha: 1); bowl.strokeColor = .clear
        bowl.position = CGPoint(x: size.width * 0.82, y: groundY * 0.5)
        addProp(bowl)

        // Night: lamp glow.
        let lamp = SKShapeNode(circleOfRadius: 70)
        lamp.fillColor = SKColor(red: 1, green: 0.9, blue: 0.5, alpha: 0.25); lamp.strokeColor = .clear
        lamp.glowWidth = 30
        lamp.position = CGPoint(x: size.width * 0.2, y: size.height * 0.55)
        addNight(lamp)
    }

    // MARK: - Meadow

    private func buildMeadow() {
        addProp(groundSprite(top: 0x9AD66B, bottom: 0x5FA63C), z: -60)
        addDay(sun())
        addNight(moonAndStars())
        addNight(fireflies())

        // Rolling hills behind.
        for (i, scale) in [(0, 0.9), (1, 0.7)].enumerated() {
            let hill = SKShapeNode(ellipseOf: CGSize(width: size.width * 0.6, height: 260 * scale.1))
            hill.fillColor = SKColor(red: 0.42 + CGFloat(i) * 0.08, green: 0.66, blue: 0.34, alpha: 1)
            hill.strokeColor = .clear
            hill.position = CGPoint(x: size.width * (0.3 + 0.4 * CGFloat(i)), y: groundY - 30)
            addProp(hill, z: -70 + CGFloat(i))
        }

        // Flowers scattered on the grass.
        addProp(flowerPatch(count: 64), z: -55)
        // Butterflies (day).
        addDay(butterflies())
    }

    private func flowerPatch(count: Int) -> SKNode {
        let n = SKNode()
        var seed: UInt64 = 13
        let colors: [SKColor] = [.systemPink, .systemYellow, .systemPurple, .white, .systemOrange]
        for _ in 0..<count {
            seed = seed &* 6364136223846793005 &+ 1; let fx = CGFloat(seed % 1000) / 1000
            seed = seed &* 6364136223846793005 &+ 1; let fy = CGFloat(seed % 1000) / 1000
            let f = SKNode()
            let petalColor = colors[Int(seed % UInt64(colors.count))]
            for a in stride(from: 0.0, to: .pi * 2, by: .pi / 2.5) {
                let petal = SKShapeNode(circleOfRadius: 4)
                petal.fillColor = petalColor; petal.strokeColor = .clear
                petal.position = CGPoint(x: cos(a) * 5, y: sin(a) * 5)
                f.addChild(petal)
            }
            let center = SKShapeNode(circleOfRadius: 2.5)
            center.fillColor = .systemYellow; center.strokeColor = .clear
            f.addChild(center)
            f.position = CGPoint(x: fx * size.width, y: fy * groundY * 0.8 + 8)
            f.setScale(0.7 + CGFloat(seed % 5) / 10)
            n.addChild(f)
        }
        return n
    }

    private func butterflies() -> SKNode {
        let n = SKNode()
        for i in 0..<8 {
            let b = SKLabelNode(text: "🦋")
            b.fontSize = 26
            b.position = CGPoint(x: size.width * (0.08 + 0.115 * CGFloat(i)), y: groundY + 80)
            let path = SKAction.sequence([
                .moveBy(x: 60, y: 40, duration: 1.5), .moveBy(x: -40, y: -50, duration: 1.4),
                .moveBy(x: -50, y: 30, duration: 1.3), .moveBy(x: 30, y: -20, duration: 1.2)])
            b.run(.repeatForever(path))
            n.addChild(b)
        }
        return n
    }

    // MARK: - Village

    private func buildVillage() {
        addProp(groundSprite(top: 0x8FC65C, bottom: 0x5E9636), z: -60)
        addDay(sun())
        addNight(moonAndStars())
        addNight(fireflies())

        // A path.
        let path = SKShapeNode(rect: CGRect(x: size.width * 0.4, y: 0, width: 120, height: groundY))
        path.fillColor = SKColor(red: 0.8, green: 0.68, blue: 0.45, alpha: 1); path.strokeColor = .clear
        addProp(path, z: -58)

        // Cottages with lit windows at night.
        let spots: [(CGFloat, CGFloat, UInt32)] = [
            (0.08, 1.0, 0xE08A6B), (0.3, 0.92, 0xD9C36B), (0.46, 0.8, 0xA8C97E),
            (0.62, 0.95, 0xB48BC2), (0.78, 0.85, 0xE0B46B), (0.92, 1.05, 0x8FB6D9),
        ]
        for (fx, scale, roof) in spots {
            let house = cottage(scale: scale, roof: roof)
            house.position = CGPoint(x: size.width * fx, y: groundY + 60 * scale)
            addProp(house, z: -68)
        }
        // Windmill.
        addProp(windmill(at: CGPoint(x: size.width * 0.9, y: groundY + 120)), z: -69)
    }

    private func cottage(scale: CGFloat, roof: UInt32) -> SKNode {
        let n = SKNode()
        let w = 130 * scale, h = 100 * scale
        let body = SKShapeNode(rect: CGRect(x: -w / 2, y: 0, width: w, height: h), cornerRadius: 4)
        body.fillColor = SKColor(white: 0.95, alpha: 1); body.strokeColor = SKColor(white: 0.6, alpha: 1)
        n.addChild(body)
        let roofShape = SKShapeNode()
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -w / 2 - 8, y: h)); p.addLine(to: CGPoint(x: 0, y: h + 50 * scale))
        p.addLine(to: CGPoint(x: w / 2 + 8, y: h)); p.closeSubpath()
        roofShape.path = p; roofShape.fillColor = hexColor(roof); roofShape.strokeColor = .clear
        n.addChild(roofShape)
        let door = SKShapeNode(rect: CGRect(x: -14 * scale, y: 0, width: 28 * scale, height: 46 * scale), cornerRadius: 4)
        door.fillColor = SKColor(red: 0.5, green: 0.34, blue: 0.2, alpha: 1); door.strokeColor = .clear
        n.addChild(door)
        // Window: dark by day, glowing at night.
        let winFrame = CGRect(x: w * 0.18, y: h * 0.45, width: 26 * scale, height: 26 * scale)
        let dayW = SKShapeNode(rect: winFrame, cornerRadius: 3)
        dayW.fillColor = SKColor(red: 0.5, green: 0.7, blue: 0.85, alpha: 1); dayW.strokeColor = .clear
        addDay(childPositioned(dayW, in: n))
        let nightW = SKShapeNode(rect: winFrame, cornerRadius: 3)
        nightW.fillColor = SKColor(red: 1, green: 0.85, blue: 0.4, alpha: 1); nightW.strokeColor = .clear
        nightW.glowWidth = 6
        addNight(childPositioned(nightW, in: n))
        return n
    }

    /// Re-parents a node's coordinates into world space so day/night layers
    /// (which live at root) line up with a prop drawn in its own space.
    private func childPositioned(_ node: SKShapeNode, in parent: SKNode) -> SKNode {
        let holder = SKNode()
        holder.position = parent.position
        node.move(toParent: holder)
        return holder
    }

    private func windmill(at pos: CGPoint) -> SKNode {
        let n = SKNode(); n.position = pos
        let tower = SKShapeNode()
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -24, y: 0)); p.addLine(to: CGPoint(x: -16, y: 150))
        p.addLine(to: CGPoint(x: 16, y: 150)); p.addLine(to: CGPoint(x: 24, y: 0)); p.closeSubpath()
        tower.path = p; tower.fillColor = SKColor(white: 0.92, alpha: 1)
        tower.strokeColor = SKColor(white: 0.6, alpha: 1)
        n.addChild(tower)
        let blades = SKNode(); blades.position = CGPoint(x: 0, y: 150)
        for a in stride(from: 0.0, to: .pi * 2, by: .pi / 2) {
            let blade = SKShapeNode(rect: CGRect(x: -6, y: 0, width: 12, height: 70))
            blade.fillColor = SKColor(red: 0.8, green: 0.5, blue: 0.3, alpha: 1); blade.strokeColor = .clear
            blade.zRotation = a
            blades.addChild(blade)
        }
        blades.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 8)))
        n.addChild(blades)
        return n
    }

    // MARK: - Beach

    private func buildBeach() {
        addProp(groundSprite(top: 0xF2DDA0, bottom: 0xE3C77A), z: -60)
        addDay(sun())
        addNight(moonAndStars())

        // Sea band above the sand.
        let sea = SKSpriteNode(color: SKColor(red: 0.25, green: 0.6, blue: 0.78, alpha: 1),
                               size: CGSize(width: size.width, height: 120))
        sea.position = CGPoint(x: size.width / 2, y: groundY + 60)
        addProp(sea, z: -72)
        // Foam line with gentle waves.
        let foam = SKShapeNode(rect: CGRect(x: 0, y: groundY - 4, width: size.width, height: 14))
        foam.fillColor = .white; foam.strokeColor = .clear
        foam.run(.repeatForever(.sequence([
            .moveBy(x: 0, y: 8, duration: 1.4), .moveBy(x: 0, y: -8, duration: 1.4)])))
        addProp(foam, z: -57)

        // Palm tree + beach ball + crab.
        for fx: CGFloat in [0.05, 0.38, 0.71, 0.95] {
            addProp(palm(at: CGPoint(x: size.width * fx, y: groundY)), z: -55)
        }
        let ball = SKShapeNode(circleOfRadius: 22)
        ball.fillColor = .white; ball.strokeColor = .systemRed; ball.lineWidth = 3
        ball.position = CGPoint(x: size.width * 0.7, y: groundY * 0.6)
        addProp(ball)
        let crab = SKLabelNode(text: "🦀"); crab.fontSize = 30
        crab.position = CGPoint(x: size.width * 0.5, y: groundY * 0.4)
        crab.run(.repeatForever(.sequence([
            .moveBy(x: 60, y: 0, duration: 2), .moveBy(x: -60, y: 0, duration: 2)])))
        addProp(crab)
    }

    private func palm(at pos: CGPoint) -> SKNode {
        let n = SKNode(); n.position = pos
        let trunk = SKShapeNode()
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -12, y: 0))
        p.addQuadCurve(to: CGPoint(x: 10, y: 170), control: CGPoint(x: -40, y: 90))
        p.addQuadCurve(to: CGPoint(x: -2, y: 170), control: CGPoint(x: 4, y: 90))
        p.addQuadCurve(to: CGPoint(x: 12, y: 0), control: CGPoint(x: -18, y: 90))
        p.closeSubpath()
        trunk.path = p; trunk.fillColor = SKColor(red: 0.6, green: 0.42, blue: 0.25, alpha: 1)
        trunk.strokeColor = .clear
        n.addChild(trunk)
        for a in stride(from: -0.6, through: 0.6, by: 0.3) {
            let frond = SKShapeNode()
            let fp = CGMutablePath()
            fp.move(to: CGPoint(x: 4, y: 168))
            fp.addQuadCurve(to: CGPoint(x: 4 + cos(a + 1.6) * 110, y: 168 + sin(a + 1.6) * 70),
                            control: CGPoint(x: 4 + cos(a + 1.6) * 50, y: 200))
            frond.path = fp; frond.strokeColor = SKColor(red: 0.2, green: 0.6, blue: 0.3, alpha: 1)
            frond.lineWidth = 14; frond.lineCap = .round
            n.addChild(frond)
        }
        let coconut = SKShapeNode(circleOfRadius: 9)
        coconut.fillColor = SKColor(red: 0.4, green: 0.27, blue: 0.16, alpha: 1); coconut.strokeColor = .clear
        coconut.position = CGPoint(x: 6, y: 160)
        n.addChild(coconut)
        return n
    }

    // MARK: - Undersea Temple

    private func buildTemple() {
        addProp(groundSprite(top: 0x3A6B7E, bottom: 0x1E4254), z: -60)

        // God-rays (day) descending from the surface.
        let rays = SKNode()
        for i in 0..<5 {
            let ray = SKShapeNode()
            let p = CGMutablePath()
            let x = size.width * (0.1 + 0.2 * CGFloat(i))
            p.move(to: CGPoint(x: x, y: size.height))
            p.addLine(to: CGPoint(x: x + 60, y: size.height))
            p.addLine(to: CGPoint(x: x + 140, y: groundY))
            p.addLine(to: CGPoint(x: x + 40, y: groundY))
            p.closeSubpath()
            ray.path = p; ray.fillColor = SKColor(white: 1, alpha: 0.08); ray.strokeColor = .clear
            rays.addChild(ray)
        }
        addDay(rays)
        // Glowing jellyfish (night).
        addNight(jellyfish())

        // Greek-style temple columns + pediment.
        let temple = SKNode()
        let colW: CGFloat = 34, colH: CGFloat = 200
        let baseX = size.width * 0.5 - 180
        for i in 0..<4 {
            let col = SKShapeNode(rect: CGRect(x: 0, y: 0, width: colW, height: colH), cornerRadius: 4)
            col.fillColor = SKColor(red: 0.85, green: 0.86, blue: 0.8, alpha: 0.95)
            col.strokeColor = SKColor(white: 0.6, alpha: 0.6)
            col.position = CGPoint(x: baseX + CGFloat(i) * 110, y: groundY - 10)
            // Flutes.
            for fx in stride(from: 6, to: colW, by: 8) {
                let flute = SKShapeNode(rect: CGRect(x: fx, y: 6, width: 1.5, height: colH - 12))
                flute.fillColor = SKColor(white: 0.4, alpha: 0.2); flute.strokeColor = .clear
                col.addChild(flute)
            }
            temple.addChild(col)
        }
        let pediment = SKShapeNode()
        let pp = CGMutablePath()
        pp.move(to: CGPoint(x: baseX - 14, y: groundY + colH - 8))
        pp.addLine(to: CGPoint(x: baseX + 3 * 110 + colW + 14, y: groundY + colH - 8))
        pp.addLine(to: CGPoint(x: baseX + 3 * 110 + colW + 14, y: groundY + colH + 20))
        pp.addLine(to: CGPoint(x: baseX + (3 * 110 + colW) / 2, y: groundY + colH + 70))
        pp.addLine(to: CGPoint(x: baseX - 14, y: groundY + colH + 20))
        pp.closeSubpath()
        pediment.path = pp
        pediment.fillColor = SKColor(red: 0.8, green: 0.82, blue: 0.76, alpha: 0.95); pediment.strokeColor = .clear
        temple.addChild(pediment)
        addProp(temple, z: -70)

        // Seaweed + bubbles + fish.
        addProp(seaweed(), z: -55)
        addProp(bubbleStream(), z: -30)
        addProp(fishSchool(), z: -35)
    }

    private func jellyfish() -> SKNode {
        let n = SKNode()
        for i in 0..<10 {
            let j = SKNode()
            let bell = SKShapeNode(ellipseOf: CGSize(width: 40, height: 34))
            bell.fillColor = SKColor(red: 1, green: 0.6, blue: 0.85, alpha: 0.55)
            bell.strokeColor = .clear; bell.glowWidth = 8
            j.addChild(bell)
            for t in -2...2 {
                let tent = SKShapeNode(rect: CGRect(x: CGFloat(t) * 6, y: -34, width: 2, height: 30))
                tent.fillColor = SKColor(red: 1, green: 0.7, blue: 0.9, alpha: 0.4); tent.strokeColor = .clear
                j.addChild(tent)
            }
            j.position = CGPoint(x: size.width * (0.05 + 0.095 * CGFloat(i)), y: size.height * 0.6)
            j.run(.repeatForever(.sequence([
                .moveBy(x: 0, y: 30, duration: 2), .moveBy(x: 0, y: -30, duration: 2)])))
            n.addChild(j)
        }
        return n
    }

    private func seaweed() -> SKNode {
        let n = SKNode()
        for i in 0..<16 {
            let blade = SKShapeNode()
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 0, y: 0))
            p.addQuadCurve(to: CGPoint(x: 0, y: 90), control: CGPoint(x: 24, y: 45))
            blade.path = p
            blade.strokeColor = SKColor(red: 0.2, green: 0.6, blue: 0.4, alpha: 0.85)
            blade.lineWidth = 10; blade.lineCap = .round
            blade.position = CGPoint(x: size.width * (0.03 + 0.06 * CGFloat(i)), y: 6)
            let sway = SKAction.sequence([
                .rotate(toAngle: 0.18, duration: 1.6), .rotate(toAngle: -0.18, duration: 1.6)])
            sway.timingMode = .easeInEaseOut
            blade.run(.repeatForever(sway))
            n.addChild(blade)
        }
        return n
    }

    private func bubbleStream() -> SKNode {
        let n = SKNode()
        for i in 0..<18 {
            let b = SKShapeNode(circleOfRadius: 3 + CGFloat(i % 3))
            b.fillColor = SKColor(white: 1, alpha: 0.3); b.strokeColor = SKColor(white: 1, alpha: 0.5)
            b.position = CGPoint(x: size.width * (0.04 + 0.053 * CGFloat(i)), y: 0)
            let rise = SKAction.moveBy(x: 10, y: size.height, duration: 4 + Double(i % 3))
            b.run(.repeatForever(.sequence([rise, .move(to: CGPoint(x: b.position.x, y: 0), duration: 0)])))
            n.addChild(b)
        }
        return n
    }

    private func fishSchool() -> SKNode {
        let n = SKNode()
        for i in 0..<12 {
            let fish = SKLabelNode(text: ["🐠", "🐟", "🐡"][i % 3])
            fish.fontSize = 24
            // Patrol back and forth near home, always facing swim direction
            // (the emoji art faces left, so xScale -1 means heading right).
            fish.xScale = -1
            fish.position = CGPoint(x: size.width * (0.06 + 0.08 * CGFloat(i)),
                                    y: size.height * (0.38 + 0.05 * CGFloat(i % 7)))
            let span: CGFloat = 320 + CGFloat(i % 4) * 90
            let t = 3.5 + Double(i % 5) * 0.7
            fish.run(.repeatForever(.sequence([
                .moveBy(x: span, y: 14, duration: t),
                .run { fish.xScale = 1 },
                .moveBy(x: -span, y: -14, duration: t),
                .run { fish.xScale = -1 }])))
            n.addChild(fish)
        }
        return n
    }
}

// MARK: - Parallax depth layers (v2 "立体")

extension SceneryBuilder {
    /// Distant ridge line for a parallax layer, centered on x = 0 in world
    /// coordinates. `far` ranges are paler and taller (atmospheric depth).
    static func ridge(for location: Location, groundY: CGFloat, span: CGFloat, far: Bool) -> SKNode? {
        let color: UInt32
        switch (location, far) {
        case (.home, _): return nil
        case (.meadow, true), (.village, true): color = 0xB7D6DA
        case (.meadow, false), (.village, false): color = 0x8EC39A
        case (.beach, true): color = 0xA9CBE0
        case (.beach, false): color = 0x86B5A0
        case (.underseaTemple, true): color = 0x1D5A70
        case (.underseaTemple, false): color = 0x174A5C
        }
        let n = SKNode()
        var seed: UInt64 = far ? 41 : 97
        func rnd() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
        }
        let p = CGMutablePath()
        let base = groundY - 40
        p.move(to: CGPoint(x: -span / 2, y: base))
        var x = -span / 2
        // Beach: low islands on the horizon; elsewhere rolling peaks.
        let (minH, maxH): (CGFloat, CGFloat) = location == .beach
            ? (far ? (200, 240) : (180, 210))
            : (far ? (170, 240) : (110, 170))
        while x < span / 2 {
            let w = (far ? 520 : 420) + rnd() * 320
            let peak = minH + rnd() * (maxH - minH)
            p.addQuadCurve(to: CGPoint(x: x + w / 2, y: base + peak),
                           control: CGPoint(x: x + w * 0.25, y: base + peak))
            p.addQuadCurve(to: CGPoint(x: x + w, y: base + (location == .beach ? 90 : 40)),
                           control: CGPoint(x: x + w * 0.75, y: base + peak))
            x += w
        }
        p.addLine(to: CGPoint(x: span / 2, y: base))
        p.closeSubpath()
        let shape = SKShapeNode(path: p)
        shape.fillColor = hexColor(color)
        shape.strokeColor = .clear
        n.addChild(shape)
        return n
    }

    /// Slow-drifting day clouds for the far layer.
    static func clouds(groundY: CGFloat, span: CGFloat) -> SKNode {
        let n = SKNode()
        var x = -span / 2
        var i = 0
        while x < span / 2 {
            let c = SKNode()
            for (dx, dy, r) in [(0.0, 0.0, 30.0), (-32.0, -8.0, 22.0), (32.0, -6.0, 24.0), (12.0, 14.0, 22.0)] {
                let puff = SKShapeNode(circleOfRadius: r)
                puff.fillColor = SKColor(white: 1, alpha: 0.9)
                puff.strokeColor = .clear
                puff.position = CGPoint(x: dx, y: dy)
                c.addChild(puff)
            }
            c.position = CGPoint(x: x, y: groundY + 330 + CGFloat((i * 47) % 120))
            c.setScale(0.8 + CGFloat(i % 3) * 0.25)
            let drift = SKAction.sequence([.moveBy(x: 80, y: 0, duration: 14 + Double(i % 4) * 3),
                                           .moveBy(x: -80, y: 0, duration: 14 + Double(i % 4) * 3)])
            c.run(.repeatForever(drift))
            n.addChild(c)
            x += 520 + CGFloat((i * 131) % 300)
            i += 1
        }
        return n
    }

    /// Foreground grass/shells/seaweed along the bottom edge, drawn over the
    /// dogs and scrolled faster than the world so the field feels deep.
    static func foreground(for location: Location, bottomY: CGFloat, span: CGFloat) -> SKNode? {
        if location == .home { return nil }
        let n = SKNode()
        var seed: UInt64 = 5
        func rnd() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
        }
        var x = -span / 2
        while x < span / 2 {
            switch location {
            case .beach:
                let pebble = SKShapeNode(ellipseOf: CGSize(width: 18 + rnd() * 26, height: 10 + rnd() * 10))
                pebble.fillColor = SKColor(red: 0.78, green: 0.68, blue: 0.5, alpha: 1)
                pebble.strokeColor = .clear
                pebble.position = CGPoint(x: x, y: bottomY + rnd() * 20)
                n.addChild(pebble)
                if rnd() > 0.8 {
                    let shell = SKLabelNode(text: rnd() > 0.5 ? "🐚" : "⭐️")
                    shell.fontSize = 30
                    shell.position = CGPoint(x: x + 30, y: bottomY + 6)
                    n.addChild(shell)
                }
            default:
                let tuft = SKShapeNode()
                let p = CGMutablePath()
                let h = 34 + rnd() * 40
                for b in -2...2 {
                    let bx = CGFloat(b) * 7
                    p.move(to: CGPoint(x: bx - 5, y: 0))
                    p.addQuadCurve(to: CGPoint(x: bx + CGFloat(b) * 6, y: h * (1 - abs(CGFloat(b)) * 0.18)),
                                   control: CGPoint(x: bx, y: h * 0.5))
                    p.addQuadCurve(to: CGPoint(x: bx + 5, y: 0), control: CGPoint(x: bx + 3, y: h * 0.4))
                }
                tuft.path = p
                tuft.fillColor = location == .underseaTemple
                    ? SKColor(red: 0.12, green: 0.42, blue: 0.32, alpha: 1)
                    : SKColor(red: 0.22, green: 0.5, blue: 0.18, alpha: 1)
                tuft.strokeColor = .clear
                tuft.position = CGPoint(x: x, y: bottomY - 6)
                if location != .underseaTemple, rnd() > 0.85 {
                    let bloom = SKLabelNode(text: ["🌼", "🌸", "🌷"][Int(rnd() * 2.99)])
                    bloom.fontSize = 22
                    bloom.position = CGPoint(x: 0, y: h - 4)
                    tuft.addChild(bloom)
                }
                n.addChild(tuft)
            }
            x += 60 + rnd() * 90
        }
        return n
    }
}

// MARK: - Color helpers

private func hex(_ v: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255,
            green: CGFloat((v >> 8) & 0xFF) / 255,
            blue: CGFloat(v & 0xFF) / 255, alpha: 1)
}

private func hexColor(_ v: UInt32) -> SKColor {
    SKColor(red: CGFloat((v >> 16) & 0xFF) / 255,
            green: CGFloat((v >> 8) & 0xFF) / 255,
            blue: CGFloat(v & 0xFF) / 255, alpha: 1)
}
