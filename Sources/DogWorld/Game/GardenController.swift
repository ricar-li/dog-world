import SpriteKit

/// Garden play added in v2: pick wild flowers, dig holes, bury a bone and
/// dig it back up later (it turns into treasure after a while), and farm
/// little vegetable plots that grow while you play elsewhere on the map.
///
/// Everything lives in `layer` (a child of the world layer) and is reset on
/// location change, like dog houses. Temporary effects are tagged
/// `toolProp` so the scene's interrupt clears them; the dog's scripted runs
/// use the "move" key so an interrupt cancels them too.
@MainActor
final class GardenController {
    private unowned let scene: GameScene
    private unowned let state: GameState
    let layer = SKNode()
    /// Called after gems change so the HUD counter updates.
    var gemsChanged: () -> Void = {}

    private var flowers: [SKNode] = []
    private var plots: [Plot] = []
    private var mounds: [SKNode] = []
    private var location: Location = .meadow

    static let maxPlots = 5
    static let maxMounds = 6
    /// Seconds a buried bone needs before it digs up as treasure.
    static let treasureSeconds: TimeInterval = 25
    /// Seconds per crop growth stage (seed → sprout → ripe).
    static let growStageSeconds: TimeInterval = 7

    init(scene: GameScene, state: GameState) {
        self.scene = scene
        self.state = state
    }

    private var groundY: CGFloat { scene.worldGroundY }
    private var halfWidth: CGFloat { GameScene.worldSize.width / 2 }

    // MARK: - Location

    func reset(for location: Location) {
        self.location = location
        layer.removeAllActions()
        layer.removeAllChildren()
        flowers = []
        plots = []
        mounds = []
        guard location.hasWildFlowers else { return }
        for _ in 0..<30 {
            plantFlower(at: .random(in: -halfWidth + 120 ... halfWidth - 120))
        }
    }

    // MARK: - Flowers

    private var flowerKinds: [String] {
        location == .beach ? ["🌺", "🌼", "🌸", "🌺"] : ["🌷", "🌼", "🌻", "🌹", "🌸", "🪻"]
    }

    private func plantFlower(at x: CGFloat) {
        let f = SKLabelNode(text: flowerKinds.randomElement()!)
        f.fontSize = .random(in: 30...38)
        f.verticalAlignmentMode = .bottom
        f.position = CGPoint(x: x, y: groundY - .random(in: 6...20))
        // In front of the hero's paws: the dog walks "through" the flowers.
        f.zPosition = 52
        f.setScale(0.01)
        layer.addChild(f)
        f.run(.scale(to: 1, duration: 0.35))
        let sway = SKAction.sequence([.rotate(toAngle: 0.08, duration: 1.2),
                                      .rotate(toAngle: -0.08, duration: 1.2)])
        sway.timingMode = .easeInEaseOut
        f.run(.sequence([.wait(forDuration: .random(in: 0...1.2)), .repeatForever(sway)]))
        flowers.append(f)
    }

    func pickFlower(dog: DogNode, near x: CGFloat, onDone: @escaping () -> Void) {
        guard let flower = flowers.min(by: { abs($0.position.x - x) < abs($1.position.x - x) }) else {
            onDone(); return
        }
        flowers.removeAll { $0 === flower }
        let fx = flower.position.x
        runTo(dog, x: fx - 48) { [self] in
            dog.face(right: true)
            dog.nibble()
            let text = (flower as? SKLabelNode)?.text ?? "🌸"
            flower.run(.sequence([.scale(to: 0.01, duration: 0.2), .removeFromParent()]))
            let held = SKLabelNode(text: text)
            held.fontSize = 44
            held.verticalAlignmentMode = .center
            held.zRotation = -0.5
            dog.carryInMouth(held)
            SoundFactory.shared.play(.chomp)
            dog.celebrate()

            let bouquet = state.pickFlower()
            if bouquet {
                state.addGems(5)
                SoundFactory.shared.play(.treasure)
                floatText("💐 一束花！+5💎", over: dog, color: .systemPink, size: 26)
                scene.emitHearts(at: CGPoint(x: dog.position.x, y: dog.position.y + 80))
            } else {
                state.addGems(1)
                SoundFactory.shared.play(.sparkle)
                let n = state.flowersPicked % GameState.flowersPerBouquet
                floatText("🌸 \(n)/\(GameState.flowersPerBouquet)  +1💎", over: dog, color: .systemPink)
            }
            gemsChanged()
            // The flower stays in the mouth a while, then a new one blooms somewhere.
            dog.run(.sequence([.wait(forDuration: 3.5), .run {
                if (dog.mouthItem as? SKLabelNode)?.text == text { dog.dropFromMouth() }
            }]), withKey: "mouthTimer")
            layer.run(.sequence([.wait(forDuration: 10), .run { [weak self] in
                guard let self else { return }
                self.plantFlower(at: .random(in: -self.halfWidth + 120 ... self.halfWidth - 120))
            }]))
            onDone()
        }
    }

    // MARK: - Bury a bone

    func buryBone(dog: DogNode, at x: CGFloat, onDone: @escaping () -> Void) {
        let spot = clampX(x)
        let bone = SKLabelNode(text: "🦴")
        bone.fontSize = 46
        bone.verticalAlignmentMode = .center
        bone.zRotation = 0.15
        dog.carryInMouth(bone)
        SoundFactory.shared.play(.chomp)

        runTo(dog, x: spot - 52) { [self] in
            dog.face(right: true)
            dog.digPaws(times: 3)
            SoundFactory.shared.play(.dig)
            dirtSpray(at: spot)
            let hole = makeHole(at: spot)
            hole.name = "toolProp"
            dog.run(.sequence([
                .wait(forDuration: 0.95),
                .run { [self] in
                    // Bone drops from the mouth into the hole.
                    dog.dropFromMouth()
                    let falling = SKLabelNode(text: "🦴")
                    falling.fontSize = 30
                    falling.verticalAlignmentMode = .center
                    falling.name = "toolProp"
                    falling.position = CGPoint(x: dog.position.x + 50, y: dog.position.y + 50)
                    falling.zPosition = 47
                    layer.addChild(falling)
                    falling.run(.sequence([
                        .move(to: CGPoint(x: spot, y: groundY - 4), duration: 0.3),
                        .scale(to: 0.3, duration: 0.2), .removeFromParent()]))
                    SoundFactory.shared.play(.pop)
                },
                .wait(forDuration: 0.5),
                .run { [self] in
                    dog.digPaws(times: 2)
                    SoundFactory.shared.play(.dig)
                    dirtSpray(at: spot)
                },
                .wait(forDuration: 0.65),
                .run { [self] in
                    hole.removeFromParent()
                    addMound(at: spot)
                    SoundFactory.shared.play(.sparkle)
                    dog.celebrate()
                    floatText("埋好啦！等一会儿再挖 ✨", over: dog, color: .brown)
                    onDone()
                }]), withKey: "move")
        }
    }

    private func addMound(at x: CGFloat) {
        let m = SKNode()
        m.position = CGPoint(x: x, y: groundY - 6)
        m.zPosition = 46
        let dirt = SKShapeNode(ellipseOf: CGSize(width: 64, height: 22))
        dirt.fillColor = SKColor(red: 0.5, green: 0.34, blue: 0.2, alpha: 1)
        dirt.strokeColor = SKColor(red: 0.38, green: 0.25, blue: 0.14, alpha: 1)
        dirt.lineWidth = 2
        dirt.position = CGPoint(x: 0, y: 6)
        m.addChild(dirt)
        // A little paw-print marker so kids remember where the bone is.
        let mark = SKLabelNode(text: "🐾")
        mark.fontSize = 16
        mark.verticalAlignmentMode = .center
        mark.position = CGPoint(x: 0, y: 8)
        m.addChild(mark)
        m.userData = ["treasure": false]
        m.setScale(0.01)
        layer.addChild(m)
        m.run(.scale(to: 1, duration: 0.25))
        // After a while the bone ripens into treasure: the mound sparkles.
        m.run(.sequence([.wait(forDuration: Self.treasureSeconds), .run { [weak m] in
            guard let m else { return }
            m.userData?["treasure"] = true
            let glow = SKLabelNode(text: "✨")
            glow.fontSize = 26
            glow.position = CGPoint(x: 0, y: 22)
            glow.run(.repeatForever(.sequence([
                .group([.scale(to: 1.3, duration: 0.6), .fadeAlpha(to: 0.5, duration: 0.6)]),
                .group([.scale(to: 1.0, duration: 0.6), .fadeAlpha(to: 1, duration: 0.6)])])))
            m.addChild(glow)
        }]))
        mounds.append(m)
        while mounds.count > Self.maxMounds {
            mounds.removeFirst().run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()]))
        }
    }

    // MARK: - Dig

    func dig(dog: DogNode, at x: CGFloat, onDone: @escaping () -> Void) {
        if let mound = mounds.min(by: { abs($0.position.x - x) < abs($1.position.x - x) }),
           abs(mound.position.x - x) < 110 {
            digUp(mound, dog: dog, onDone: onDone)
            return
        }
        let spot = clampX(x)
        runTo(dog, x: spot - 52) { [self] in
            dog.face(right: true)
            dog.digPaws(times: 4)
            SoundFactory.shared.play(.dig)
            dirtSpray(at: spot)
            let hole = makeHole(at: spot)
            hole.run(.sequence([.wait(forDuration: 25), .fadeOut(withDuration: 1), .removeFromParent()]))
            dog.run(.sequence([
                .wait(forDuration: 0.6),
                .run { [self] in
                    SoundFactory.shared.play(.dig)
                    dirtSpray(at: spot)
                },
                .wait(forDuration: 0.6),
                .run { [self] in
                    revealFind(at: spot, dog: dog)
                    onDone()
                }]), withKey: "move")
        }
    }

    private func digUp(_ mound: SKNode, dog: DogNode, onDone: @escaping () -> Void) {
        let spot = mound.position.x
        runTo(dog, x: spot - 52) { [self] in
            dog.face(right: true)
            dog.digPaws(times: 3)
            SoundFactory.shared.play(.dig)
            dirtSpray(at: spot)
            dog.run(.sequence([
                .wait(forDuration: 0.9),
                .run { [self] in
                    let treasure = mound.userData?["treasure"] as? Bool == true
                    mounds.removeAll { $0 === mound }
                    mound.run(.sequence([.fadeOut(withDuration: 0.2), .removeFromParent()]))
                    let hole = makeHole(at: spot)
                    hole.run(.sequence([.wait(forDuration: 12), .fadeOut(withDuration: 1), .removeFromParent()]))
                    popOut(treasure ? "💰" : "🦴", at: spot) { [self] in
                        let bone = SKLabelNode(text: "🦴")
                        bone.fontSize = 46
                        bone.verticalAlignmentMode = .center
                        dog.carryInMouth(bone)
                        SoundFactory.shared.play(.chomp)
                        dog.celebrate()
                        let gems = treasure ? 6 : 1
                        state.addGems(gems)
                        gemsChanged()
                        if treasure {
                            SoundFactory.shared.play(.treasure)
                            burstSparkles(at: CGPoint(x: spot, y: groundY + 30))
                            floatText("挖到宝藏啦！+\(gems)💎", over: dog, color: .systemOrange, size: 26)
                        } else {
                            floatText("骨头找回来啦 +1💎", over: dog, color: .brown)
                        }
                        dog.run(.sequence([.wait(forDuration: 3), .run {
                            dog.dropFromMouth()
                        }]), withKey: "mouthTimer")
                        onDone()
                    }
                }]), withKey: "move")
        }
    }

    private struct Find {
        let emoji: String
        let gems: Int
        let text: String
        /// Critters scurry away instead of going in the mouth.
        let runsAway: Bool
    }

    private var finds: [Find] {
        switch location {
        case .beach:
            [Find(emoji: "🐚", gems: 1, text: "挖到贝壳", runsAway: false),
             Find(emoji: "🦀", gems: 0, text: "小螃蟹跑掉啦", runsAway: true),
             Find(emoji: "⭐️", gems: 2, text: "挖到海星", runsAway: false),
             Find(emoji: "🪙", gems: 2, text: "挖到金币", runsAway: false),
             Find(emoji: "💎", gems: 3, text: "挖到宝石", runsAway: false)]
        case .underseaTemple:
            [Find(emoji: "🐚", gems: 1, text: "挖到贝壳", runsAway: false),
             Find(emoji: "🦪", gems: 2, text: "挖到珍珠贝", runsAway: false),
             Find(emoji: "🦐", gems: 0, text: "小虾游走啦", runsAway: true),
             Find(emoji: "🪙", gems: 2, text: "挖到金币", runsAway: false),
             Find(emoji: "💎", gems: 3, text: "挖到宝石", runsAway: false)]
        default:
            [Find(emoji: "🪱", gems: 0, text: "小蚯蚓爬走啦", runsAway: true),
             Find(emoji: "🥔", gems: 1, text: "挖到土豆", runsAway: false),
             Find(emoji: "🦴", gems: 1, text: "挖到旧骨头", runsAway: false),
             Find(emoji: "🪙", gems: 2, text: "挖到金币", runsAway: false),
             Find(emoji: "💎", gems: 3, text: "挖到宝石", runsAway: false)]
        }
    }

    private func revealFind(at x: CGFloat, dog: DogNode) {
        let find = finds.randomElement()!
        popOut(find.emoji, at: x) { [self] in
            if find.runsAway {
                let critter = SKLabelNode(text: find.emoji)
                critter.fontSize = 28
                critter.name = "toolProp"
                critter.position = CGPoint(x: x, y: groundY)
                critter.zPosition = 53
                critter.xScale = -1   // emoji art faces left; head right
                layer.addChild(critter)
                critter.run(.sequence([
                    .group([.moveBy(x: 220, y: 0, duration: 1.6), .sequence([
                        .wait(forDuration: 1.2), .fadeOut(withDuration: 0.4)])]),
                    .removeFromParent()]))
                SoundFactory.shared.play(.pop)
                dog.celebrate()
            } else {
                let item = SKLabelNode(text: find.emoji)
                item.fontSize = 44
                item.verticalAlignmentMode = .center
                dog.carryInMouth(item)
                SoundFactory.shared.play(find.gems >= 2 ? .ding : .chomp)
                dog.celebrate()
                dog.run(.sequence([.wait(forDuration: 3), .run {
                    dog.dropFromMouth()
                }]), withKey: "mouthTimer")
            }
            if find.gems > 0 {
                state.addGems(find.gems)
                gemsChanged()
            }
            floatText(find.gems > 0 ? "\(find.text) +\(find.gems)💎" : find.text, over: dog, color: .brown)
        }
    }

    // MARK: - Farm

    private final class Plot {
        let node: SKNode
        let crop: SKLabelNode
        /// 0 empty soil, 1 seed, 2 sprout, 3 ripe.
        var stage = 0
        var produce = "🥕"
        init(node: SKNode, crop: SKLabelNode) {
            self.node = node
            self.crop = crop
        }
    }

    private static let produceKinds = ["🥕", "🍓", "🌽", "🍅", "🥬", "🎃", "🍉"]

    func farm(dog: DogNode, at x: CGFloat, onDone: @escaping () -> Void) {
        if let plot = plots.min(by: { abs($0.node.position.x - x) < abs($1.node.position.x - x) }),
           abs(plot.node.position.x - x) < 100 {
            switch plot.stage {
            case 3: harvest(plot, dog: dog, onDone: onDone)
            case 0: sow(plot, dog: dog, onDone: onDone)
            default: water(plot, dog: dog, onDone: onDone)
            }
            return
        }
        let spot = clampX(x)
        runTo(dog, x: spot - 70) { [self] in
            dog.face(right: true)
            dog.digPaws(times: 3)
            SoundFactory.shared.play(.dig)
            dirtSpray(at: spot)
            let plot = makePlot(at: spot)
            plots.append(plot)
            while plots.count > Self.maxPlots {
                plots.removeFirst().node.run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()]))
            }
            dog.run(.sequence([
                .wait(forDuration: 0.9),
                .run { [self] in
                    floatText("开了一块菜地 🌱", over: dog, color: .systemGreen)
                    sow(plot, dog: dog, onDone: onDone)
                }]), withKey: "move")
        }
    }

    /// Free tap (no tool armed) on a ripe crop or a sparkling mound: the dog
    /// goes and gets it. Returns false when there's nothing to collect there.
    func collect(dog: DogNode, at x: CGFloat, onDone: @escaping () -> Void) -> Bool {
        if let plot = plots.first(where: { $0.stage == 3 && abs($0.node.position.x - x) < 80 }) {
            harvest(plot, dog: dog, onDone: onDone)
            return true
        }
        if let mound = mounds.first(where: {
            $0.userData?["treasure"] as? Bool == true && abs($0.position.x - x) < 80
        }) {
            digUp(mound, dog: dog, onDone: onDone)
            return true
        }
        return false
    }

    private func makePlot(at x: CGFloat) -> Plot {
        clearFlowers(near: x, radius: 85)
        let n = SKNode()
        n.position = CGPoint(x: x, y: groundY - 10)
        n.zPosition = 46
        let soil = SKShapeNode(rect: CGRect(x: -60, y: -8, width: 120, height: 26), cornerRadius: 10)
        soil.fillColor = SKColor(red: 0.45, green: 0.3, blue: 0.18, alpha: 1)
        soil.strokeColor = SKColor(red: 0.32, green: 0.2, blue: 0.11, alpha: 1)
        soil.lineWidth = 2
        n.addChild(soil)
        for fx in stride(from: -44.0, through: 44.0, by: 22.0) {
            let furrow = SKShapeNode(rect: CGRect(x: fx - 6, y: 2, width: 12, height: 4), cornerRadius: 2)
            furrow.fillColor = SKColor(red: 0.33, green: 0.21, blue: 0.12, alpha: 1)
            furrow.strokeColor = .clear
            n.addChild(furrow)
        }
        let crop = SKLabelNode(text: "")
        crop.verticalAlignmentMode = .bottom
        crop.position = CGPoint(x: 0, y: 8)
        crop.zPosition = 1
        n.addChild(crop)
        n.alpha = 0
        layer.addChild(n)
        n.run(.fadeIn(withDuration: 0.3))
        return Plot(node: n, crop: crop)
    }

    private func sow(_ plot: Plot, dog: DogNode, onDone: @escaping () -> Void) {
        runTo(dog, x: plot.node.position.x - 70) { [self] in
            dog.face(right: true)
            dog.nibble()
            plot.produce = Self.produceKinds.randomElement()!
            setStage(plot, 1)
            SoundFactory.shared.play(.pop)
            dog.celebrate()
            floatText("种下种子啦～点它浇水长得快", over: dog, color: .systemGreen)
            onDone()
        }
    }

    private func water(_ plot: Plot, dog: DogNode, onDone: @escaping () -> Void) {
        runTo(dog, x: plot.node.position.x - 70) { [self] in
            dog.face(right: true)
            let can = SKLabelNode(text: "🚿")
            can.fontSize = 30
            can.name = "toolProp"
            can.position = CGPoint(x: plot.node.position.x - 20, y: groundY + 60)
            can.zPosition = 60
            layer.addChild(can)
            can.run(.sequence([.wait(forDuration: 1.1), .fadeOut(withDuration: 0.3), .removeFromParent()]))
            for i in 0..<6 {
                let drop = SKLabelNode(text: "💧")
                drop.fontSize = 16
                drop.name = "toolProp"
                drop.position = CGPoint(x: plot.node.position.x - 30 + CGFloat(i) * 12, y: groundY + 50)
                drop.zPosition = 59
                layer.addChild(drop)
                drop.run(.sequence([
                    .wait(forDuration: Double(i) * 0.08),
                    .group([.moveBy(x: 0, y: -50, duration: 0.45), .fadeOut(withDuration: 0.45)]),
                    .removeFromParent()]))
            }
            SoundFactory.shared.play(.water)
            dog.celebrate()
            dog.run(.sequence([.wait(forDuration: 0.6), .run { [self] in
                // Watering hurries the crop to its next stage.
                setStage(plot, min(plot.stage + 1, 3))
                onDone()
            }]), withKey: "move")
        }
    }

    private func harvest(_ plot: Plot, dog: DogNode, onDone: @escaping () -> Void) {
        runTo(dog, x: plot.node.position.x - 58) { [self] in
            dog.face(right: true)
            dog.digPaws(times: 2)
            dog.run(.sequence([
                .wait(forDuration: 0.6),
                .run { [self] in
                    let produce = plot.produce
                    setStage(plot, 0)
                    popOut(produce, at: plot.node.position.x) { [self] in
                        let held = SKLabelNode(text: produce)
                        held.fontSize = 46
                        held.verticalAlignmentMode = .center
                        dog.carryInMouth(held)
                        SoundFactory.shared.play(.harvest)
                        dog.celebrate()
                        state.addGems(2)
                        gemsChanged()
                        floatText("丰收啦！\(produce) +2💎", over: dog, color: .systemOrange, size: 24)
                        scene.emitHearts(at: CGPoint(x: dog.position.x, y: dog.position.y + 60))
                        dog.run(.sequence([.wait(forDuration: 3), .run {
                            dog.dropFromMouth()
                        }]), withKey: "mouthTimer")
                        onDone()
                    }
                }]), withKey: "move")
        }
    }

    /// Shows the crop for a stage and schedules the next one.
    private func setStage(_ plot: Plot, _ stage: Int) {
        plot.stage = stage
        plot.node.removeAction(forKey: "grow")
        plot.crop.removeAllActions()
        plot.crop.childNode(withName: "ripeGlow")?.removeFromParent()
        plot.crop.setScale(1)
        switch stage {
        case 1: plot.crop.text = "🌱"; plot.crop.fontSize = 24
        case 2: plot.crop.text = "🌿"; plot.crop.fontSize = 34
        case 3: plot.crop.text = plot.produce; plot.crop.fontSize = 44
        default: plot.crop.text = ""; return
        }
        plot.crop.setScale(0.4)
        plot.crop.run(.scale(to: 1, duration: 0.3))
        if stage == 3 {
            // Ripe: a gentle bounce + sparkle says "tap me".
            let glow = SKLabelNode(text: "✨")
            glow.name = "ripeGlow"
            glow.fontSize = 22
            glow.position = CGPoint(x: 26, y: 34)
            glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.3, duration: 0.5),
                                               .fadeAlpha(to: 1, duration: 0.5)])))
            plot.crop.addChild(glow)
            plot.crop.run(.sequence([.wait(forDuration: 0.3), .repeatForever(.sequence([
                .moveBy(x: 0, y: 6, duration: 0.35), .moveBy(x: 0, y: -6, duration: 0.35),
                .wait(forDuration: 0.8)]))]))
        } else {
            plot.node.run(.sequence([
                .wait(forDuration: Self.growStageSeconds),
                .run { [weak self, weak plot] in
                    guard let self, let plot, plot.node.parent != nil else { return }
                    self.setStage(plot, stage + 1)
                    SoundFactory.shared.play(.grow)
                }]), withKey: "grow")
        }
        if stage > 1 { SoundFactory.shared.play(.grow) }
    }

    // MARK: - Shared bits

    private func clampX(_ x: CGFloat) -> CGFloat {
        min(max(x, -halfWidth + 140), halfWidth - 140)
    }

    private func runTo(_ dog: DogNode, x: CGFloat, then: @escaping () -> Void) {
        let target = CGPoint(x: min(max(x, -halfWidth + 80), halfWidth - 80), y: groundY)
        dog.removeAction(forKey: "move")
        dog.face(right: target.x >= dog.position.x)
        dog.walk()
        let dist = abs(target.x - dog.position.x)
        dog.run(.sequence([
            .move(to: target, duration: TimeInterval(max(dist, 1) / 260)),
            .run { dog.stopWalking(); then() }]), withKey: "move")
    }

    /// Wild flowers step aside for a plot / hole and bloom again elsewhere.
    private func clearFlowers(near x: CGFloat, radius: CGFloat) {
        for f in flowers where abs(f.position.x - x) < radius {
            flowers.removeAll { $0 === f }
            f.run(.sequence([.scale(to: 0.01, duration: 0.2), .removeFromParent()]))
            plantFlower(at: .random(in: -halfWidth + 120 ... halfWidth - 120))
        }
    }

    private func makeHole(at x: CGFloat) -> SKNode {
        clearFlowers(near: x, radius: 55)
        let hole = SKShapeNode(ellipseOf: CGSize(width: 62, height: 18))
        hole.fillColor = SKColor(red: 0.2, green: 0.13, blue: 0.08, alpha: 1)
        hole.strokeColor = SKColor(red: 0.52, green: 0.36, blue: 0.22, alpha: 1)
        hole.lineWidth = 4
        hole.position = CGPoint(x: x, y: groundY - 6)
        hole.zPosition = 45
        hole.setScale(0.2)
        layer.addChild(hole)
        hole.run(.scale(to: 1, duration: 0.4))
        return hole
    }

    /// Clods of dirt fly up out of the hole.
    private func dirtSpray(at x: CGFloat) {
        for i in 0..<8 {
            let clod = SKShapeNode(circleOfRadius: .random(in: 3...6))
            clod.fillColor = location == .beach
                ? SKColor(red: 0.86, green: 0.74, blue: 0.48, alpha: 1)
                : SKColor(red: 0.45, green: 0.3, blue: 0.17, alpha: 1)
            clod.strokeColor = .clear
            clod.name = "toolProp"
            clod.position = CGPoint(x: x, y: groundY)
            clod.zPosition = 58
            layer.addChild(clod)
            let dx = CGFloat.random(in: -70...20), dy = CGFloat.random(in: 40...90)
            let arc = CGMutablePath()
            arc.move(to: clod.position)
            arc.addQuadCurve(to: CGPoint(x: x + dx, y: groundY - 4),
                             control: CGPoint(x: x + dx / 2, y: groundY + dy))
            clod.run(.sequence([
                .wait(forDuration: Double(i) * 0.05),
                .follow(arc, asOffset: false, orientToPath: false, duration: 0.45),
                .fadeOut(withDuration: 0.3), .removeFromParent()]))
        }
    }

    /// An item jumps up out of the ground, then `then` runs.
    private func popOut(_ emoji: String, at x: CGFloat, then: @escaping () -> Void) {
        let item = SKLabelNode(text: emoji)
        item.fontSize = 34
        item.verticalAlignmentMode = .center
        item.name = "toolProp"
        item.position = CGPoint(x: x, y: groundY)
        item.zPosition = 60
        item.setScale(0.3)
        layer.addChild(item)
        SoundFactory.shared.play(.pop)
        item.run(.sequence([
            .group([.moveBy(x: 0, y: 80, duration: 0.35), .scale(to: 1.3, duration: 0.35)]),
            .wait(forDuration: 0.25),
            .removeFromParent(),
            .run(then)]))
    }

    private func burstSparkles(at p: CGPoint) {
        for i in 0..<8 {
            let s = SKLabelNode(text: i % 2 == 0 ? "✨" : "💎")
            s.fontSize = 20
            s.name = "toolProp"
            s.position = p
            s.zPosition = 71
            layer.addChild(s)
            let a = CGFloat(i) / 8 * .pi * 2
            s.run(.sequence([
                .group([.moveBy(x: cos(a) * 70, y: sin(a) * 70 + 20, duration: 0.6),
                        .fadeOut(withDuration: 0.6)]),
                .removeFromParent()]))
        }
    }

    private func floatText(_ text: String, over dog: DogNode, color: SKColor, size: CGFloat = 20) {
        let label = SKLabelNode(text: text)
        label.fontName = "Arial Rounded MT Bold"
        label.fontSize = size
        label.fontColor = color
        label.name = "toolProp"
        // Start above the name tag; stack over any message still floating.
        let live = layer.children.filter { $0.userData?["float"] != nil && $0.alpha > 0.3 }.count
        label.userData = ["float": true]
        label.position = CGPoint(x: dog.position.x, y: dog.aboveNameY + CGFloat(live) * (size + 22))
        label.zPosition = 120
        // Soft white backing so text reads over any scenery.
        let back = SKShapeNode(rectOf: CGSize(width: label.frame.width + 24, height: size + 16),
                               cornerRadius: (size + 16) / 2)
        back.fillColor = SKColor(white: 1, alpha: 0.85)
        back.strokeColor = .clear
        back.position = CGPoint(x: 0, y: size * 0.35)
        back.zPosition = -1
        label.addChild(back)
        layer.addChild(label)
        label.run(.sequence([
            .group([.moveBy(x: 0, y: 40, duration: 1.8),
                    .sequence([.wait(forDuration: 1.2), .fadeOut(withDuration: 0.6)])]),
            .removeFromParent()]))
    }
}
