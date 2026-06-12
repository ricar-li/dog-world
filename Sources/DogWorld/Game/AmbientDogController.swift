import SpriteKit

/// Spawns and animates the background pack: every breed the player did
/// NOT pick wanders, naps, spins, and chases on its own, drawn a bit
/// smaller than the hero dog so the player's choice stays the star.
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
        let choice = Int.random(in: 0..<5)
        let cooldown = SKAction.wait(forDuration: Double.random(in: 0.4...1.6))
        let again = SKAction.run { [weak self, weak dog] in
            guard let self, let dog else { return }
            self.doRandomActivity(dog, groundY: groundY, width: width)
        }
        switch choice {
        case 0, 1:
            // Stroll somewhere on the field — but give the hero dog space so
            // the screen around the player never gets crowded.
            var tx = CGFloat.random(in: -width * 0.46...width * 0.46)
            if let px = scene?.playerX, abs(tx - px) < 280 {
                tx = px + (tx >= px ? 280 : -280) + CGFloat.random(in: 0...200) * (tx >= px ? 1 : -1)
            }
            let ty = groundY - CGFloat.random(in: 0...130)
            dog.face(right: tx >= dog.position.x)
            dog.walk()
            let dist = hypot(tx - dog.position.x, ty - dog.position.y)
            dog.run(.sequence([
                .move(to: CGPoint(x: tx, y: ty), duration: TimeInterval(dist / 150)),
                .run { dog.stopWalking() }, cooldown, again]))
        case 2:
            // Spin in a happy circle.
            dog.wagTail(times: 4)
            dog.run(.sequence([.rotate(byAngle: .pi * 2, duration: 0.8), cooldown, again]))
        case 3:
            // Quick playful hop.
            dog.run(.sequence([
                .moveBy(x: 0, y: 26, duration: 0.18), .moveBy(x: 0, y: -26, duration: 0.18),
                .moveBy(x: 0, y: 18, duration: 0.14), .moveBy(x: 0, y: -18, duration: 0.14),
                cooldown, again]))
        default:
            // Brief nap (lie back, breathe).
            dog.run(.sequence([
                .scaleY(to: dog.yScale * 0.92, duration: 0.3),
                .wait(forDuration: Double.random(in: 1...2.5)),
                .scaleY(to: dog.yScale, duration: 0.3), cooldown, again]))
        }
    }

    func update(_ currentTime: TimeInterval) {
        // Reserved for future flocking; activities are self-scheduling.
    }
}
