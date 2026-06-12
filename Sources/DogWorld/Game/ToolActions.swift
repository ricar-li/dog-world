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

    // MARK: - Dispatch (non-frisbee tools)

    func perform(
        _ tool: Tool, dog: DogNode, near target: CGPoint,
        location: Location, reward: @escaping (Int) -> Void
    ) {
        switch tool {
        case .axe: break   // axe is routed through chop(dog:tree:) by the scene
        case .pickaxe: mine(dog: dog, at: target, reward: reward)
        case .sword: fight(dog: dog, at: target)
        case .potty: potty(dog: dog, at: target)
        case .frisbee: break    // handled by throwFrisbee
        case .house: break      // routed through buildHouse(dog:at:) by the scene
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
    /// schedule a regrow at the same spot.
    func chop(dog: DogNode, tree: SKNode, onFelled: @escaping (CGPoint) -> Void) {
        let treeX = tree.position.x
        runTo(dog, x: treeX - 70) {
            dog.face(right: true)
            let axe = SKLabelNode(text: "🪓"); axe.fontSize = 34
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
                self.fellTree(tree, dropLogAt: treeX, dog: dog)
                onFelled(CGPoint(x: treeX, y: self.groundY))
            }]))
        }
    }

    static func makeTree(at pos: CGPoint) -> SKNode {
        let n = SKNode(); n.position = pos
        n.zPosition = 45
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

    private func dropLeaves(from tree: SKNode) {
        for _ in 0..<3 {
            let leaf = SKLabelNode(text: "🍃"); leaf.fontSize = 20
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

    private func fellTree(_ tree: SKNode, dropLogAt x: CGFloat, dog: DogNode) {
        tree.run(.sequence([
            .rotate(toAngle: -1.3, duration: 0.5),
            .fadeOut(withDuration: 0.3), .removeFromParent()]))
        let log = SKLabelNode(text: "🪵"); log.fontSize = 30
        log.position = CGPoint(x: x, y: groundY + 10); log.zPosition = 55
        worldLayer.addChild(log)
        // Dog fetches the log proudly.
        runTo(dog, x: x) {
            dog.celebrate()
            SoundFactory.shared.play(.bark)
            log.run(.sequence([.move(to: CGPoint(x: dog.position.x, y: dog.position.y + 30), duration: 0.3),
                               .wait(forDuration: 1), .fadeOut(withDuration: 0.4), .removeFromParent()]))
        }
    }

    // MARK: - House → build a dog house

    /// The dog trots over, hammers for a bit, and a dog house grows out of
    /// the ground. `onBuilt` hands the finished house to the scene.
    func buildHouse(dog: DogNode, at target: CGPoint, onBuilt: @escaping (SKNode) -> Void) {
        let houseX = target.x
        runTo(dog, x: houseX - 95) {
            dog.face(right: true)
            let hammer = SKLabelNode(text: "🔨"); hammer.fontSize = 34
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
            }]))
        }
    }

    /// A cozy code-drawn dog house: red gable roof, cream body, dark arched
    /// doorway with a bone over it. Sized so the hero dog fits the door.
    static func makeDogHouse(at pos: CGPoint) -> SKNode {
        let n = SKNode(); n.position = pos
        n.zPosition = 44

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

    private func mine(dog: DogNode, at target: CGPoint, reward: @escaping (Int) -> Void) {
        let rockX = target.x
        let rock = SKShapeNode(ellipseOf: CGSize(width: 70, height: 50))
        rock.fillColor = SKColor(white: 0.55, alpha: 1); rock.strokeColor = SKColor(white: 0.35, alpha: 1)
        rock.lineWidth = 3
        rock.position = CGPoint(x: rockX, y: groundY + 6); rock.zPosition = 45
        worldLayer.addChild(rock)

        runTo(dog, x: rockX - 60) {
            dog.face(right: true)
            let pick = SKLabelNode(text: "⛏️"); pick.fontSize = 32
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
            }]))
        }
    }

    private func burstGems(_ count: Int, at pos: CGPoint) {
        let gems = ["💎", "💚", "💙", "❤️", "🟡"]
        for i in 0..<count {
            let gem = SKLabelNode(text: gems[i % gems.count]); gem.fontSize = 24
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

    // MARK: - Sword → bonk a slime

    private func fight(dog: DogNode, at target: CGPoint) {
        let slimeX = target.x
        let slime = makeSlime(at: CGPoint(x: slimeX, y: groundY + 4))
        worldLayer.addChild(slime)

        runTo(dog, x: slimeX - 64) {
            dog.face(right: true)
            let sword = SKLabelNode(text: "⚔️"); sword.fontSize = 32
            sword.position = CGPoint(x: dog.position.x + 30, y: dog.position.y + 44); sword.zPosition = 60
            self.worldLayer.addChild(sword)
            // Dash + bonk.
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
                    // Slime turns to stars and flees.
                    slime.run(.sequence([
                        .group([.moveBy(x: 120, y: 60, duration: 0.6), .fadeOut(withDuration: 0.6)]),
                        .removeFromParent()]))
                    dog.celebrate()
                },
                .moveBy(x: -30, y: 0, duration: 0.2),
                .run { dog.stopWalking() }]))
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

    private func potty(dog: DogNode, at target: CGPoint) {
        let spotX = target.x
        let hydrant = SKLabelNode(text: "🚰"); hydrant.fontSize = 30
        hydrant.position = CGPoint(x: spotX, y: groundY + 16); hydrant.zPosition = 45
        worldLayer.addChild(hydrant)

        runTo(dog, x: spotX - 44) {
            dog.face(right: true)
            // Shy circle then a flower grows.
            dog.run(.sequence([
                .rotate(toAngle: 0.3, duration: 0.3), .rotate(toAngle: -0.3, duration: 0.3),
                .rotate(toAngle: 0, duration: 0.2),
                .run {
                    let bubble = SKLabelNode(text: "💧"); bubble.fontSize = 18
                    bubble.position = CGPoint(x: dog.position.x + 20, y: dog.position.y + 10)
                    bubble.zPosition = 60
                    self.worldLayer.addChild(bubble)
                    bubble.run(.sequence([.fadeOut(withDuration: 0.8), .removeFromParent()]))
                },
                .wait(forDuration: 0.6),
                .run {
                    let flower = SKLabelNode(text: "🌸"); flower.fontSize = 10
                    flower.position = CGPoint(x: spotX, y: self.groundY + 4); flower.zPosition = 55
                    self.worldLayer.addChild(flower)
                    SoundFactory.shared.play(.sparkle)
                    flower.run(.scale(to: 2.4, duration: 0.5))
                    hydrant.run(.sequence([.wait(forDuration: 1), .fadeOut(withDuration: 0.4), .removeFromParent()]))
                    dog.celebrate()
                }]))
        }
    }

    // MARK: - Frisbee → throw & fetch

    func throwFrisbee(dog: DogNode, to target: CGPoint, groundY: CGFloat) {
        let frisbee = SKShapeNode(ellipseOf: CGSize(width: 30, height: 12))
        frisbee.fillColor = SKColor(red: 0.95, green: 0.4, blue: 0.5, alpha: 1)
        frisbee.strokeColor = .white
        frisbee.lineWidth = 2
        frisbee.position = CGPoint(x: dog.position.x, y: dog.position.y + 40)
        frisbee.zPosition = 60
        worldLayer.addChild(frisbee)
        // Safety net: a frisbee never lingers even if the dog is interrupted.
        frisbee.run(.sequence([
            .wait(forDuration: 12), .fadeOut(withDuration: 0.3), .removeFromParent()]))

        let throwOrigin = dog.position.x
        let landing = CGPoint(x: target.x, y: groundY + 14)
        dog.face(right: landing.x >= dog.position.x)
        SoundFactory.shared.play(.whoosh)

        let peak = CGPoint(x: (dog.position.x + landing.x) / 2,
                           y: max(dog.position.y, landing.y) + 130)
        let arc = CGMutablePath()
        arc.move(to: frisbee.position)
        arc.addQuadCurve(to: landing, control: peak)
        let fly = SKAction.follow(arc, asOffset: false, orientToPath: false, duration: 0.7)
        frisbee.run(.group([fly, .repeatForever(.rotate(byAngle: .pi * 2, duration: 0.25))])) {
            // Sprint to the frisbee, pick it up in the mouth, trot back.
            dog.face(right: landing.x >= dog.position.x)
            dog.walk()
            let dist = abs(landing.x - dog.position.x)
            dog.run(.sequence([
                .move(to: CGPoint(x: landing.x - 26, y: groundY), duration: TimeInterval(max(dist, 1) / 320)),
                .run {
                    // Into the mouth: ride along as a child of the dog.
                    frisbee.removeAllActions()
                    frisbee.removeFromParent()
                    frisbee.position = CGPoint(x: 52, y: 42)
                    frisbee.zRotation = 0.35
                    dog.addChild(frisbee)
                    SoundFactory.shared.play(.pop)
                },
                .run { dog.face(right: throwOrigin >= dog.position.x) },
                .move(to: CGPoint(x: throwOrigin, y: groundY),
                      duration: TimeInterval(abs(throwOrigin - landing.x) / 260)),
                .run {
                    dog.stopWalking()
                    dog.celebrate()
                    SoundFactory.shared.play(.bark)
                    frisbee.run(.sequence([
                        .wait(forDuration: 0.6), .fadeOut(withDuration: 0.5), .removeFromParent()]))
                }]), withKey: "move")
        }
    }

}
