import SpriteKit

/// Spawns and animates the background pack: every breed the player did
/// NOT pick wanders, naps, hops, and chases on its own, drawn a bit
/// smaller than the hero dog so the player's choice stays the star.
/// Never does full-body 360° spins (those looked like cartwheels).
@MainActor
final class AmbientDogController {
    private weak var worldLayer: SKNode?
    private weak var scene: GameScene?
    private var dogs: [DogNode] = []
    private var nextTwitch: TimeInterval = 0

    /// Background dogs stay clearly smaller and dimmer than the hero dog.
    private let ambientScale: CGFloat = 0.52

    func populate(in layer: SKNode, scene: GameScene, excluding excludedBreedID: String?) {
        self.worldLayer = layer
        self.scene = scene
        spawn(excluding: excludedBreedID)
    }

    func repopulate(excluding excludedBreedID: String?) {
        dogs.forEach { $0.removeFromParent() }
        dogs = []
        spawn(excluding: excludedBreedID)
    }

    private func spawn(excluding excludedBreedID: String?) {
        guard let layer = worldLayer, let scene else { return }
        let width = GameScene.worldSize.width
        let groundY = scene.worldGroundY
        let breeds = Breed.all.filter { $0.id != excludedBreedID }
        for (i, breed) in breeds.enumerated() {
            let dog = DogNode(breed: breed)
            dog.hideName()
            dog.setScale(ambientScale * breed.scale)
            dog.standUpright()
            dog.setBubbleHelmet(false)
            // Spread across the field, a little depth via y + alpha.
            let fx = (CGFloat(i) + 0.5) / CGFloat(breeds.count)
            var x = (fx - 0.5) * width * 0.94
            if abs(x) < 280 { x += x >= 0 ? 320 : -320 }   // hero spawns at center
            let y = groundY - CGFloat((i * 53) % 130)
            dog.position = CGPoint(x: x, y: y)
            dog.zPosition = 20 - CGFloat(i) * 0.1   // always behind the hero dog
            dog.alpha = 0.88
            layer.addChild(dog)
            dogs.append(dog)
            startWandering(dog, groundY: groundY, width: width, phase: Double(i) * 0.4)
        }
    }

    func relocate(groundY: CGFloat, width: CGFloat) {
        for (i, dog) in dogs.enumerated() {
            dog.removeAllActions()
            dog.standUpright()
            dog.stopWalking()
            let fx = (CGFloat(i) + 0.5) / CGFloat(dogs.count)
            dog.position = CGPoint(x: (fx - 0.5) * width * 0.94, y: groundY - CGFloat((i * 53) % 130))
            startWandering(dog, groundY: groundY, width: width, phase: Double(i) * 0.3)
        }
    }

    private func startWandering(_ dog: DogNode, groundY: CGFloat, width: CGFloat, phase: Double) {
        // Each dog loops a random sequence of little activities forever.
        let activity = SKAction.run { [weak self, weak dog] in
            guard let self, let dog else { return }
            self.doRandomActivity(dog, groundY: groundY, width: width)
        }
        dog.run(.sequence([.wait(forDuration: phase), activity]))
    }

    private func doRandomActivity(_ dog: DogNode, groundY: CGFloat, width: CGFloat) {
        dog.standUpright()
        let choice = Int.random(in: 0..<5)
        let cooldown = SKAction.wait(forDuration: Double.random(in: 0.4...1.6))
        let again = SKAction.run { [weak self, weak dog] in
            guard let self, let dog else { return }
            self.doRandomActivity(dog, groundY: groundY, width: width)
        }
        switch choice {
        case 0, 1:
            // Stroll mostly horizontally so side-profile art never looks like
            // crab-walking / sliding diagonally ("歪着走").
            var tx = CGFloat.random(in: -width * 0.46...width * 0.46)
            // Stay well clear of mom + puppies (extra wide while she's protecting).
            let keepOut: CGFloat = (scene?.isProtecting == true) ? 420 : 300
            if let px = scene?.playerX, abs(tx - px) < keepOut {
                tx = px + (tx >= px ? keepOut : -keepOut)
                    + CGFloat.random(in: 0...200) * (tx >= px ? 1 : -1)
            }
            // Keep y on a narrow band near the dog's current depth lane.
            let ty = min(max(dog.position.y + CGFloat.random(in: -18...18),
                             groundY - 130), groundY)
            dog.face(right: tx >= dog.position.x)
            dog.walk()
            let dist = max(abs(tx - dog.position.x), 1)
            let walk = SKAction.moveTo(x: tx, duration: TimeInterval(dist / 150))
            walk.timingMode = .easeInEaseOut
            // Tiny depth drift is applied as a separate short ease so the body
            // stays upright facing left/right the whole time.
            let driftY = SKAction.moveTo(y: ty, duration: TimeInterval(dist / 150))
            driftY.timingMode = .easeInEaseOut
            dog.run(.sequence([
                .group([walk, driftY]),
                .run { dog.stopWalking(); dog.standUpright() },
                cooldown, again]))
        case 2:
            // Happy play: hops + wag only — never a 360° body flip.
            dog.happyPlay {
                dog.run(.sequence([cooldown, again]))
            }
        case 3:
            // Quick playful hop — vertical only, no body rotation.
            dog.standUpright()
            dog.wagTail(times: 3)
            dog.run(.sequence([
                .moveBy(x: 0, y: 22, duration: 0.16), .moveBy(x: 0, y: -22, duration: 0.16),
                .moveBy(x: 0, y: 14, duration: 0.12), .moveBy(x: 0, y: -14, duration: 0.12),
                .run { dog.standUpright() },
                cooldown, again]))
        default:
            // Brief nap: stand still, breathe — never squash or rotate the dog.
            dog.standUpright()
            dog.run(.sequence([
                .wait(forDuration: Double.random(in: 1.2...2.8)),
                .run { dog.standUpright() },
                cooldown, again]))
        }
    }

    func update(_ currentTime: TimeInterval) {
        // Periodically re-assert upright pose if anything left residual tilt.
        if currentTime >= nextTwitch {
            nextTwitch = currentTime + 2.5
            for dog in dogs where dog.action(forKey: "play") == nil {
                if abs(dog.zRotation) > 0.01 || abs(abs(dog.xScale) - dog.yScale) > 0.01 {
                    dog.standUpright()
                }
            }
        }
    }
}
