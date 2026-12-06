import SpriteKit

/// Scripts the cute tool behaviors. Each runs the dog through a little
/// performance, spawns props/effects, then returns the dog to idle.
@MainActor
final class ToolActions {
    private unowned let scene: GameScene
    private unowned let worldLayer: SKNode

    init(scene: GameScene, worldLayer: SKNode) {
        self.scene = scene
        self.worldLayer = worldLayer
    }

    private var groundY: CGFloat { scene.worldGroundY }

    /// Removes temporary props tagged `toolProp` (axes, food, slimes…).
    /// Called by the scene on interrupt so nothing sticks around.
    func cancelAllProps() {
        worldLayer.enumerateChildNodes(withName: "//toolProp") { node, _ in
            node.removeAllActions()
            node.removeFromParent()
        }
    }

    private func tag(_ node: SKNode) {
        if node.name == nil || node.name?.isEmpty == true {
            node.name = "toolProp"
        }
    }

    // MARK: - Dispatch (non-frisbee tools)

    func perform(
        _ tool: Tool, dog: DogNode, near target: CGPoint,
        location: Location, reward: @escaping (Int) -> Void,
        onDone: (() -> Void)? = nil
    ) {
        switch tool {
        case .axe: onDone?()   // axe is routed through chop(dog:tree:) by the scene
        case .pickaxe: mine(dog: dog, at: target, reward: reward, onDone: onDone)
        case .sword: fight(dog: dog, at: target, onDone: onDone)
        case .potty: potty(dog: dog, at: target, onDone: onDone)
        case .frisbee: onDone?()    // handled by throwFrisbee
        case .plantTree: onDone?()  // routed through plantSapling by the scene
        case .feed: onDone?()       // routed through feed by the scene
        case .house: onDone?()      // routed through buildHouse(dog:at:) by the scene
        case .farm, .dig, .buryBone, .pickFlower: onDone?()  // GardenController
        }
    }

    private func runTo(_ dog: DogNode, x: CGFloat, then: @escaping () -> Void) {
        let target = CGPoint(x: x, y: groundY)
        dog.face(right: target.x >= dog.position.x)
        dog.walk()
        let dist = abs(target.x - dog.position.x)
        dog.run(.sequence([
            .move(to: target, duration: TimeInterval(dist / 240)),
            .run { dog.stopWalking(); then() }]), withKey: "move")
    }

    // MARK: - Axe → chop a tree

    /// Chops a standing tree from the scenery; `onFelled` lets the scene
    /// schedule a regrow at the same spot. `onDone` fires after the log fetch.
    func chop(dog: DogNode, tree: SKNode, onFelled: @escaping (CGPoint) -> Void,
              onDone: (() -> Void)? = nil) {
        let treeX = tree.position.x
        runTo(dog, x: treeX - 70) {
            dog.face(right: true)
            let axe = SKLabelNode(text: "🪓"); axe.fontSize = 34
            axe.name = "toolProp"
            axe.position = CGPoint(x: dog.position.x + 30, y: dog.position.y + 50)
            axe.zPosition = 60
            self.worldLayer.addChild(axe)

            var chops = SKAction.sequence([
                .rotate(toAngle: -0.9, duration: 0.18),
                .run { SoundFactory.shared.play(.thunk)
                       tree.run(.sequence([.rotate(toAngle: 0.06, duration: 0.05),
                                           .rotate(toAngle: -0.06, duration: 0.05),
                                           .rotate(toAngle: 0, duration: 0.05)]))
                       self.dropLeaves(from: tree) },
                .rotate(toAngle: 0, duration: 0.18),
                .wait(forDuration: 0.1)])
            chops = SKAction.repeat(chops, count: 3)
            axe.run(.sequence([chops, .run {
                axe.removeFromParent()
                self.fellTree(tree, dropLogAt: treeX, dog: dog, onDone: onDone)
                onFelled(CGPoint(x: treeX, y: self.groundY))
            }]))
        }
    }

    static func makeTree(at pos: CGPoint) -> SKNode {
        let n = SKNode(); n.position = pos
        n.zPosition = 45
        n.addChild(groundShadow(width: 120))
        let trunk = SKShapeNode(rect: CGRect(x: -10, y: 0, width: 20, height: 90), cornerRadius: 4)
        trunk.fillColor = SKColor(red: 0.55, green: 0.38, blue: 0.22, alpha: 1); trunk.strokeColor = .clear
        n.addChild(trunk)
        for (dx, dy, r) in [(0.0, 120.0, 46.0), (-30.0, 100.0, 36.0), (30.0, 100.0, 36.0)] {
            let crown = SKShapeNode(circleOfRadius: r)
            crown.fillColor = SKColor(red: 0.27, green: 0.6, blue: 0.32, alpha: 1); crown.strokeColor = .clear
            crown.position = CGPoint(x: dx, y: dy)
            n.addChild(crown)
        }
        n.setScale(0.01)
        n.run(.scale(to: 1, duration: 0.3))
        return n
    }

    /// Soft oval shadow so trees and houses sit on the ground (depth).
    static func groundShadow(width: CGFloat) -> SKNode {
        let shadow = SKShapeNode(ellipseOf: CGSize(width: width, height: 18))
        shadow.fillColor = SKColor(white: 0, alpha: 0.16)
        shadow.strokeColor = .clear
        shadow.position = CGPoint(x: 0, y: 2)
        shadow.zPosition = -1
        return shadow
    }

    private func dropLeaves(from tree: SKNode) {
        for _ in 0..<3 {
            let leaf = SKLabelNode(text: "🍃"); leaf.fontSize = 20
            leaf.name = "toolProp"
            leaf.position = CGPoint(x: tree.position.x + CGFloat.random(in: -30...30),
                                    y: tree.position.y + 110)
            leaf.zPosition = 55
            worldLayer.addChild(leaf)
            leaf.run(.sequence([
                .group([.moveBy(x: CGFloat.random(in: -20...20), y: -110, duration: 1),
                        .rotate(byAngle: 3, duration: 1), .fadeOut(withDuration: 1)]),
                .removeFromParent()]))
        }
    }

    private func fellTree(_ tree: SKNode, dropLogAt x: CGFloat, dog: DogNode,
                          onDone: (() -> Void)? = nil) {
        tree.run(.sequence([
            .rotate(toAngle: -1.3, duration: 0.5),
            .fadeOut(withDuration: 0.3), .removeFromParent()]))
        let log = SKLabelNode(text: "🪵"); log.fontSize = 30
        log.name = "toolProp"
        log.position = CGPoint(x: x, y: groundY + 10); log.zPosition = 55
        worldLayer.addChild(log)
        // Dog fetches the log proudly.
        runTo(dog, x: x) {
            dog.celebrate()
            SoundFactory.shared.play(.bark)
            log.run(.sequence([.move(to: CGPoint(x: dog.position.x, y: dog.position.y + 30), duration: 0.3),
                               .wait(forDuration: 1), .fadeOut(withDuration: 0.4), .removeFromParent(),
                               .run { onDone?() }]))
        }
    }

    // MARK: - House → build a dog house

    /// The dog trots over, hammers for a bit, and a dog house grows out of
    /// the ground. `onBuilt` hands the finished house to the scene.
    func buildHouse(dog: DogNode, at target: CGPoint,
                    onBuilt: @escaping (SKNode) -> Void,
                    onDone: (() -> Void)? = nil) {
        let houseX = target.x
        runTo(dog, x: houseX - 95) {
            dog.face(right: true)
            let hammer = SKLabelNode(text: "🔨"); hammer.fontSize = 34
            hammer.name = "toolProp"
            hammer.position = CGPoint(x: dog.position.x + 32, y: dog.position.y + 50)
            hammer.zPosition = 60
            self.worldLayer.addChild(hammer)

            // The house frames up while the hammer swings.
            let house = Self.makeDogHouse(at: CGPoint(x: houseX, y: self.groundY))
            house.setScale(0.01)
            self.worldLayer.addChild(house)
            house.run(.scale(to: 1, duration: 1.6))

            var swing = SKAction.sequence([
                .rotate(toAngle: -0.9, duration: 0.16),
                .run { SoundFactory.shared.play(.thunk)
                       self.puffDust(at: CGPoint(x: houseX, y: self.groundY + 30)) },
                .rotate(toAngle: 0, duration: 0.16),
                .wait(forDuration: 0.1)])
            swing = SKAction.repeat(swing, count: 4)
            hammer.run(.sequence([swing, .run {
                hammer.removeFromParent()
                SoundFactory.shared.play(.sparkle)
                house.run(.sequence([.scale(to: 1.06, duration: 0.12),
                                     .scale(to: 1, duration: 0.12)]))
                dog.celebrate()
                onBuilt(house)
                onDone?()
            }]))
        }
    }

    /// A cozy code-drawn dog house: red gable roof, cream body, dark arched
    /// doorway with a bone over it. Sized so the hero dog fits the door.
    static func makeDogHouse(at pos: CGPoint) -> SKNode {
        let n = SKNode(); n.position = pos
        n.zPosition = 44
        n.addChild(groundShadow(width: 210))

        let body = SKShapeNode(rect: CGRect(x: -80, y: 0, width: 160, height: 105), cornerRadius: 6)
        body.fillColor = SKColor(red: 0.93, green: 0.84, blue: 0.66, alpha: 1)
        body.strokeColor = SKColor(red: 0.62, green: 0.46, blue: 0.28, alpha: 1)
        body.lineWidth = 3
        n.addChild(body)

        let roof = CGMutablePath()
        roof.move(to: CGPoint(x: -98, y: 100))
        roof.addLine(to: CGPoint(x: 0, y: 168))
        roof.addLine(to: CGPoint(x: 98, y: 100))
        roof.closeSubpath()
        let roofNode = SKShapeNode(path: roof)
        roofNode.fillColor = SKColor(red: 0.78, green: 0.25, blue: 0.22, alpha: 1)
        roofNode.strokeColor = SKColor(red: 0.5, green: 0.15, blue: 0.13, alpha: 1)
        roofNode.lineWidth = 3
        n.addChild(roofNode)

        let door = CGMutablePath()
        door.move(to: CGPoint(x: -34, y: 0))
        door.addLine(to: CGPoint(x: -34, y: 48))
        door.addQuadCurve(to: CGPoint(x: 34, y: 48), control: CGPoint(x: 0, y: 96))
        door.addLine(to: CGPoint(x: 34, y: 0))
        door.closeSubpath()
        let doorNode = SKShapeNode(path: door)
        doorNode.fillColor = SKColor(red: 0.22, green: 0.15, blue: 0.1, alpha: 1)
        doorNode.strokeColor = SKColor(red: 0.62, green: 0.46, blue: 0.28, alpha: 1)
        doorNode.lineWidth = 3
        doorNode.name = "door"
        n.addChild(doorNode)

        let bone = SKLabelNode(text: "🦴"); bone.fontSize = 20
        bone.position = CGPoint(x: 0, y: 108)
        n.addChild(bone)
        return n
    }

    private func puffDust(at pos: CGPoint) {
        for _ in 0..<2 {
            let puff = SKLabelNode(text: "💨"); puff.fontSize = 18
            puff.name = "toolProp"
            puff.position = CGPoint(x: pos.x + .random(in: -50...50),
                                    y: pos.y + .random(in: -20...20))
            puff.zPosition = 58
            worldLayer.addChild(puff)
            puff.run(.sequence([
                .group([.moveBy(x: .random(in: -16...16), y: 24, duration: 0.6),
                        .fadeOut(withDuration: 0.6)]),
                .removeFromParent()]))
        }
    }

    // MARK: - Pickaxe → mine gems

    private func mine(dog: DogNode, at target: CGPoint, reward: @escaping (Int) -> Void,
                      onDone: (() -> Void)? = nil) {
        let rockX = target.x
        let rock = SKShapeNode(ellipseOf: CGSize(width: 70, height: 50))
        rock.name = "toolProp"
        rock.fillColor = SKColor(white: 0.55, alpha: 1); rock.strokeColor = SKColor(white: 0.35, alpha: 1)
        rock.lineWidth = 3
        rock.position = CGPoint(x: rockX, y: groundY + 6); rock.zPosition = 45
        worldLayer.addChild(rock)

        runTo(dog, x: rockX - 60) {
            dog.face(right: true)
            let pick = SKLabelNode(text: "⛏️"); pick.fontSize = 32
            pick.name = "toolProp"
            pick.position = CGPoint(x: dog.position.x + 28, y: dog.position.y + 46); pick.zPosition = 60
            self.worldLayer.addChild(pick)
            var swing = SKAction.sequence([
                .rotate(toAngle: -0.8, duration: 0.16),
                .run { SoundFactory.shared.play(.thunk)
                       rock.run(.sequence([.moveBy(x: 4, y: 0, duration: 0.04),
                                           .moveBy(x: -4, y: 0, duration: 0.04)])) },
                .rotate(toAngle: 0, duration: 0.16), .wait(forDuration: 0.08)])
            swing = SKAction.repeat(swing, count: 3)
            pick.run(.sequence([swing, .run {
                pick.removeFromParent()
                let count = Int.random(in: 2...4)
                SoundFactory.shared.play(.ding)
                self.burstGems(count, at: rock.position)
                rock.run(.sequence([.fadeOut(withDuration: 0.4), .removeFromParent()]))
                dog.celebrate()
                reward(count)
                onDone?()
            }]))
        }
    }

    private func burstGems(_ count: Int, at pos: CGPoint) {
        let gems = ["💎", "💚", "💙", "❤️", "🟡"]
        for i in 0..<count {
            let gem = SKLabelNode(text: gems[i % gems.count]); gem.fontSize = 24
            gem.name = "toolProp"
            gem.position = pos; gem.zPosition = 70
            worldLayer.addChild(gem)
            let dx = CGFloat(i - count / 2) * 26
            gem.run(.sequence([
                .group([.moveBy(x: dx, y: 60, duration: 0.4),
                        .scale(to: 1.3, duration: 0.4)]),
                .moveBy(x: 0, y: -10, duration: 0.2),
                .wait(forDuration: 0.5),
                .fadeOut(withDuration: 0.3), .removeFromParent()]))
        }
    }

    // MARK: - Sword → bonk a slime (mom protects puppies)

    private func fight(dog: DogNode, at target: CGPoint, onDone: (() -> Void)? = nil) {
        let slimeX = target.x
        let slime = makeSlime(at: CGPoint(x: slimeX, y: groundY + 4))
        slime.name = "toolProp"
        worldLayer.addChild(slime)

        // Mom immediately shields the litter — babies hide behind her, not
        // near the slime or ambient pack dogs.
        scene.beginMomProtection(dangerX: slimeX)

        runTo(dog, x: slimeX - 64) {
            dog.face(right: true)
            dog.protectStance()
            let sword = SKLabelNode(text: "⚔️"); sword.fontSize = 32
            sword.name = "toolProp"
            sword.position = CGPoint(x: dog.position.x + 30, y: dog.position.y + 44); sword.zPosition = 60
            self.worldLayer.addChild(sword)
            // Dash + bonk while puppies stay safe behind mom.
            dog.run(.sequence([
                .moveBy(x: 30, y: 0, duration: 0.15),
                .run {
                    SoundFactory.shared.play(.pop)
                    slime.run(.sequence([.scaleX(to: 1.3, y: 0.7, duration: 0.08),
                                         .scale(to: 1, duration: 0.08)]))
                    self.poofStars(at: slime.position)
                },
                .wait(forDuration: 0.2),
                .run {
                    sword.removeFromParent()
                    // Slime turns to stars and flees (scared of protective mom).
                    slime.run(.sequence([
                        .group([.moveBy(x: 120, y: 60, duration: 0.6), .fadeOut(withDuration: 0.6)]),
                        .removeFromParent()]))
                    dog.celebrate()
                    SoundFactory.shared.play(.bark)
                },
                .moveBy(x: -30, y: 0, duration: 0.2),
                .run {
                    dog.stopWalking()
                    self.scene.endMomProtection()
                    onDone?()
                }]))
        }
    }

    private func makeSlime(at pos: CGPoint) -> SKNode {
        let n = SKNode(); n.position = pos; n.zPosition = 46
        let body = SKShapeNode(ellipseOf: CGSize(width: 56, height: 46))
        body.fillColor = SKColor(red: 0.5, green: 0.85, blue: 0.6, alpha: 0.9)
        body.strokeColor = SKColor(red: 0.3, green: 0.7, blue: 0.45, alpha: 1); body.lineWidth = 2
        n.addChild(body)
        for dx in [-12.0, 12.0] {
            let eye = SKShapeNode(circleOfRadius: 5)
            eye.fillColor = .white; eye.strokeColor = .clear
            eye.position = CGPoint(x: dx, y: 6)
            let pupil = SKShapeNode(circleOfRadius: 2.5); pupil.fillColor = .black; pupil.strokeColor = .clear
            eye.addChild(pupil)
            n.addChild(eye)
        }
        n.run(.repeatForever(.sequence([
            .moveBy(x: 0, y: 8, duration: 0.4), .moveBy(x: 0, y: -8, duration: 0.4)])))
        return n
    }

    private func poofStars(at pos: CGPoint) {
        for i in 0..<5 {
            let star = SKLabelNode(text: "⭐️"); star.fontSize = 18
            star.name = "toolProp"
            star.position = pos; star.zPosition = 71
            worldLayer.addChild(star)
            let a = CGFloat(i) / 5 * .pi * 2
            star.run(.sequence([
                .group([.moveBy(x: cos(a) * 50, y: sin(a) * 50, duration: 0.5),
                        .fadeOut(withDuration: 0.5)]),
                .removeFromParent()]))
        }
    }

    // MARK: - Potty

    private func potty(dog: DogNode, at target: CGPoint, onDone: (() -> Void)? = nil) {
        let spotX = target.x
        let hydrant = SKLabelNode(text: "🚰"); hydrant.fontSize = 30
        hydrant.name = "toolProp"
        hydrant.position = CGPoint(x: spotX, y: groundY + 16); hydrant.zPosition = 45
        worldLayer.addChild(hydrant)

        runTo(dog, x: spotX - 44) {
            dog.face(right: true)
            // A little squat (no spinning/tilting) then a flower grows.
            // Use magnitude so a mid-anim interrupt can't leave uneven x/y scale.
            let base = max(abs(dog.xScale), abs(dog.yScale), 0.01)
            dog.run(.sequence([
                .run { dog.setScaleMagnitude(base * 0.9) },
                .wait(forDuration: 0.3),
                .run { dog.setScaleMagnitude(base) },
                .wait(forDuration: 0.2),
                .run {
                    let bubble = SKLabelNode(text: "💧"); bubble.fontSize = 18
                    bubble.name = "toolProp"
                    bubble.position = CGPoint(x: dog.position.x + 20, y: dog.position.y + 10)
                    bubble.zPosition = 60
                    self.worldLayer.addChild(bubble)
                    bubble.run(.sequence([.fadeOut(withDuration: 0.8), .removeFromParent()]))
                },
                .wait(forDuration: 0.6),
                .run {
                    let flower = SKLabelNode(text: "🌸"); flower.fontSize = 10
                    flower.name = "toolProp"
                    flower.position = CGPoint(x: spotX, y: self.groundY + 4); flower.zPosition = 55
                    self.worldLayer.addChild(flower)
                    SoundFactory.shared.play(.sparkle)
                    flower.run(.scale(to: 2.4, duration: 0.5))
                    hydrant.run(.sequence([.wait(forDuration: 1), .fadeOut(withDuration: 0.4), .removeFromParent()]))
                    dog.setScaleMagnitude(base)
                    dog.celebrate()
                    onDone?()
                }]), withKey: "move")
        }
    }

    // MARK: - Frisbee → throw & fetch

    /// `thrower` (the hero dog) tosses the frisbee; `fetcher` (a puppy when
    /// the litter exists, otherwise the hero) sprints after it and carries
    /// it back to `homeX`. The fetcher's run is keyed "fetch" so the puppy
    /// follow-logic leaves it alone until it's done.
    func throwFrisbee(thrower: DogNode, fetcher: DogNode, to target: CGPoint,
                      groundY: CGFloat, homeX: CGFloat,
                      onDone: (() -> Void)? = nil) {
        let frisbee = SKShapeNode(ellipseOf: CGSize(width: 30, height: 12))
        frisbee.name = "carriedProp"
        frisbee.fillColor = SKColor(red: 0.95, green: 0.4, blue: 0.5, alpha: 1)
        frisbee.strokeColor = .white
        frisbee.lineWidth = 2
        frisbee.position = CGPoint(x: thrower.position.x, y: thrower.position.y + 40)
        frisbee.zPosition = 60
        worldLayer.addChild(frisbee)
        // Safety net: a frisbee never lingers even if a dog is interrupted.
        frisbee.run(.sequence([
            .wait(forDuration: 14), .fadeOut(withDuration: 0.3), .removeFromParent()]))

        let landing = CGPoint(x: target.x, y: groundY + 14)
        thrower.face(right: landing.x >= thrower.position.x)
        thrower.celebrate()    // the hero gives it a happy toss
        SoundFactory.shared.play(.whoosh)

        let peak = CGPoint(x: (thrower.position.x + landing.x) / 2,
                           y: max(thrower.position.y, landing.y) + 130)
        let arc = CGMutablePath()
        arc.move(to: frisbee.position)
        arc.addQuadCurve(to: landing, control: peak)
        let fly = SKAction.follow(arc, asOffset: false, orientToPath: false, duration: 0.7)
        frisbee.run(.group([fly, .repeatForever(.rotate(byAngle: .pi * 2, duration: 0.25))])) {
            // The puppy (or hero) sprints to the frisbee, grabs it, trots back.
            fetcher.removeAction(forKey: "fetch")
            fetcher.face(right: landing.x >= fetcher.position.x)
            fetcher.walk()
            let dist = abs(landing.x - fetcher.position.x)
            fetcher.run(.sequence([
                .move(to: CGPoint(x: landing.x - 26, y: groundY), duration: TimeInterval(max(dist, 1) / 340)),
                .run {
                    // Into the mouth: ride along as a child of the fetcher.
                    frisbee.removeAllActions()
                    frisbee.removeFromParent()
                    frisbee.position = CGPoint(x: 42, y: 34)
                    frisbee.zRotation = 0.35
                    fetcher.addChild(frisbee)
                    SoundFactory.shared.play(.pop)
                },
                .run { fetcher.face(right: homeX >= fetcher.position.x) },
                .move(to: CGPoint(x: homeX, y: groundY),
                      duration: TimeInterval(abs(homeX - landing.x) / 280)),
                .run {
                    fetcher.stopWalking()
                    fetcher.celebrate()
                    SoundFactory.shared.play(.bark)
                    frisbee.run(.sequence([
                        .wait(forDuration: 0.6), .fadeOut(withDuration: 0.5), .removeFromParent()]))
                    onDone?()
                }]), withKey: "fetch")
        }
    }

    // MARK: - Plant a tree

    /// The dog trots over, digs a little, and a sapling springs up into a
    /// full tree. `onPlanted` hands the spot to the scene so the new tree
    /// joins the chopable set.
    func plantSapling(dog: DogNode, at target: CGPoint,
                      onPlanted: @escaping (CGPoint) -> Void,
                      onDone: (() -> Void)? = nil) {
        let x = target.x
        runTo(dog, x: x - 56) {
            dog.face(right: true)
            let seed = SKLabelNode(text: "🌱"); seed.fontSize = 26
            seed.name = "toolProp"
            seed.position = CGPoint(x: x, y: self.groundY + 8); seed.zPosition = 46
            seed.setScale(0.01)
            self.worldLayer.addChild(seed)
            seed.run(.scale(to: 1, duration: 0.2))
            let base = max(abs(dog.xScale), abs(dog.yScale), 0.01)
            dog.run(.sequence([
                // little digging squats (uniform scale so facing never shears)
                .run { dog.setScaleMagnitude(base * 0.9) },
                .wait(forDuration: 0.18),
                .run { dog.setScaleMagnitude(base) },
                .wait(forDuration: 0.18),
                .run { dog.setScaleMagnitude(base * 0.9) },
                .wait(forDuration: 0.18),
                .run { dog.setScaleMagnitude(base) },
                .run { SoundFactory.shared.play(.thunk)
                       self.puffDust(at: CGPoint(x: x, y: self.groundY + 10)) },
                .wait(forDuration: 0.4),
                .run {
                    seed.run(.sequence([.scale(to: 1.5, duration: 0.18),
                                        .fadeOut(withDuration: 0.25), .removeFromParent()]))
                    SoundFactory.shared.play(.sparkle)
                    dog.setScaleMagnitude(base)
                    dog.celebrate()
                    onPlanted(CGPoint(x: x, y: self.groundY))
                    onDone?()
                }]), withKey: "move")
        }
    }

    // MARK: - Feed → scatter food, dogs eat

    /// Scatters a handful of food on the ground; the hero dog trots in and
    /// gobbles it up, and up to two puppies come over to share. Puppy runs
    /// are keyed "fetch" so the follow-logic leaves them be while they eat.
    func feed(dog: DogNode, helpers: [DogNode], at target: CGPoint,
              onDone: (() -> Void)? = nil) {
        let x = target.x
        let foods = ["🍖", "🦴", "🍗", "🥩", "🍖"]
        var bits: [SKLabelNode] = []
        for i in 0..<foods.count {
            let bit = SKLabelNode(text: foods[i]); bit.fontSize = 22
            bit.name = "toolProp"
            bit.position = CGPoint(x: x + CGFloat(i - 2) * 26 + .random(in: -6...6),
                                   y: groundY + 8)
            bit.zPosition = 47
            bit.setScale(0.01)
            worldLayer.addChild(bit)
            bit.run(.scale(to: 1, duration: 0.2))
            bits.append(bit)
        }
        SoundFactory.shared.play(.pop)

        runTo(dog, x: x - 36) {
            dog.face(right: true)
            self.consume(bits: bits, eater: dog, interval: 0.4, onDone: onDone)
        }
        // One or two helpers wander over to nibble alongside.
        for (i, pup) in helpers.prefix(2).enumerated() {
            let px = x + (i == 0 ? 54 : -54)
            pup.removeAction(forKey: "fetch")
            pup.face(right: px >= pup.position.x)
            pup.walk()
            pup.run(.sequence([
                .move(to: CGPoint(x: px, y: self.groundY), duration: 0.6),
                .run { pup.stopWalking() },
                .run { pup.nibble() },
                .wait(forDuration: 0.5), .run { pup.nibble() },
                .wait(forDuration: 0.5), .run { pup.nibble() }]), withKey: "fetch")
        }
    }

    /// Eats the nearest remaining food bit, then schedules the next bite
    /// until the plate is clear.
    private func consume(bits: [SKLabelNode], eater: DogNode, interval: TimeInterval,
                         onDone: (() -> Void)? = nil) {
        let alive = bits.filter { $0.parent != nil }
        guard let bit = alive.min(by: {
            abs($0.position.x - eater.position.x) < abs($1.position.x - eater.position.x)
        }) else {
            eater.celebrate(); SoundFactory.shared.play(.happy)
            onDone?()
            return
        }
        eater.face(right: bit.position.x >= eater.position.x)
        eater.run(.sequence([
            .run {
                eater.nibble()
                SoundFactory.shared.play(.pop)
                bit.run(.sequence([.scale(to: 0.01, duration: 0.18), .removeFromParent()]))
            },
            .wait(forDuration: interval),
            .run { [weak self] in self?.consume(bits: bits, eater: eater, interval: interval, onDone: onDone) }])
        )
    }

}
