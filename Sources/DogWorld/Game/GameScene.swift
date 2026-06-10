import SpriteKit

#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Receives world events the SwiftUI HUD needs to react to.
@MainActor
protocol GameSceneDelegate: AnyObject {
    func gemsDidChange(to total: Int)
    func puppyWasBorn()
}

/// The play world: fixed 1200×750 design space, scaled .aspectFill so it
/// frames on Mac windows, iPad and iPhone. Owns the scenery, the player
/// dog, ambient dogs, tool behaviors, and the play-time clock.
@MainActor
final class GameScene: SKScene {
    static let designSize = CGSize(width: 1200, height: 750)

    weak var gameDelegate: GameSceneDelegate?
    private let state: GameState

    private lazy var scenery = SceneryBuilder(size: Self.designSize)
    private var playerDog: DogNode?
    private var puppy: DogNode?
    private let ambient = AmbientDogController()
    private var tools: ToolActions?

    private var selectedTool: Tool?
    private var lastUpdate: TimeInterval = 0
    private var playClock: TimeInterval = 0

    private let worldLayer = SKNode()

    init(state: GameState) {
        self.state = state
        super.init(size: Self.designSize)
        scaleMode = .aspectFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // Convert a design-space point (origin bottom-left) to world-layer space
    // (centered anchor) used by all child nodes.
    private func toWorld(_ p: CGPoint) -> CGPoint {
        CGPoint(x: p.x - Self.designSize.width / 2, y: p.y - Self.designSize.height / 2)
    }

    var groundY: CGFloat { scenery.groundY }

    override func didMove(to view: SKView) {
        worldLayer.position = .zero
        addChild(worldLayer)

        scenery.build(location: state.location, night: state.isNight)
        // Scenery is authored in bottom-left design space (0…1200 × 0…750);
        // shift it to match the scene's centered anchor, same as toWorld().
        scenery.node.position = CGPoint(x: -Self.designSize.width / 2,
                                        y: -Self.designSize.height / 2)
        worldLayer.addChild(scenery.node)

        spawnPlayerDog()
        ambient.populate(in: worldLayer, scene: self, excluding: state.breed?.id)
        tools = ToolActions(scene: self, worldLayer: worldLayer)

        if state.puppyBorn { spawnPuppy(animated: false) }
    }

    // MARK: - Dogs

    private func spawnPlayerDog() {
        guard let breed = state.breed else { return }
        let dog = DogNode(breed: breed)
        dog.setName(state.dogName)
        dog.setOutfit(state.outfit)
        dog.setScale(1.0 * breed.scale)
        dog.setBubbleHelmet(state.location.isUnderwater)
        dog.position = toWorld(CGPoint(x: Self.designSize.width * 0.5, y: groundY))
        dog.zPosition = 50
        worldLayer.addChild(dog)
        playerDog = dog
    }

    private func spawnPuppy(animated: Bool) {
        guard let breed = state.breed, puppy == nil else { return }
        let pup = DogNode(breed: breed)
        pup.hideName()
        pup.setScale(0.5 * breed.scale)
        pup.setBubbleHelmet(state.location.isUnderwater)
        pup.position = toWorld(CGPoint(x: Self.designSize.width * 0.5 - 80, y: groundY))
        pup.zPosition = 49
        worldLayer.addChild(pup)
        puppy = pup
        if animated {
            pup.setScale(0.01)
            pup.run(.sequence([.scale(to: 0.5 * breed.scale, duration: 0.6)]))
            emitHearts(at: pup.position)
            pup.celebrate()
            SoundFactory.shared.play(.happy)
        }
    }

    func reloadDog() {
        playerDog?.removeFromParent()
        playerDog = nil
        puppy?.removeFromParent()
        puppy = nil
        spawnPlayerDog()
        if state.puppyBorn { spawnPuppy(animated: false) }
        ambient.repopulate(excluding: state.breed?.id)
    }

    // MARK: - Location / day-night

    func changeLocation(_ location: Location) {
        state.location = location
        state.save()
        scenery.build(location: location, night: state.isNight)
        playerDog?.setBubbleHelmet(location.isUnderwater)
        puppy?.setBubbleHelmet(location.isUnderwater)
        ambient.relocate(groundY: groundY, width: Self.designSize.width)
    }

    func setNight(_ night: Bool) {
        state.isNight = night
        state.save()
        scenery.setNight(night, location: state.location)
    }

    // MARK: - Tools

    func selectTool(_ tool: Tool?) {
        selectedTool = tool
    }

    // MARK: - Input

    /// A tap/click at a design-space point.
    func handleTap(atDesign point: CGPoint) {
        guard let dog = playerDog else { return }
        let target = toWorld(point)

        if let tool = selectedTool, tool.isAvailable(in: state.location) {
            if tool == .frisbee {
                tools?.throwFrisbee(dog: dog, to: target, groundY: worldGroundY)
            } else {
                tools?.perform(tool, dog: dog, near: target, location: state.location) { [weak self] gems in
                    if gems > 0 {
                        self?.state.addGems(gems)
                        self?.gameDelegate?.gemsDidChange(to: self?.state.gems ?? 0)
                    }
                }
            }
            // Tools are one-shot; deselect so taps move the dog again.
            selectedTool = nil
            return
        }

        // Plain move: walk the dog to the tapped spot, staying on the ground.
        let clampedY = min(max(target.y, worldGroundY - 30), worldGroundY + 120)
        moveDog(dog, to: CGPoint(x: target.x, y: clampedY))
    }

    var worldGroundY: CGFloat { toWorld(CGPoint(x: 0, y: groundY)).y }

    /// Maps a SwiftUI tap (top-left origin, view points) to design space
    /// (bottom-left origin, 0…1200 × 0…750), accounting for .aspectFill.
    func designPoint(fromViewPoint v: CGPoint, viewSize: CGSize) -> CGPoint {
        let design = Self.designSize
        guard viewSize.width > 0, viewSize.height > 0 else { return CGPoint(x: design.width / 2, y: design.height / 2) }
        let scale = max(viewSize.width / design.width, viewSize.height / design.height)
        let renderedW = design.width * scale, renderedH = design.height * scale
        let offsetX = (viewSize.width - renderedW) / 2
        let offsetY = (viewSize.height - renderedH) / 2
        let dx = (v.x - offsetX) / scale
        let dyTop = (v.y - offsetY) / scale
        return CGPoint(x: dx, y: design.height - dyTop)   // flip Y
    }

    private func moveDog(_ dog: DogNode, to point: CGPoint) {
        dog.removeAction(forKey: "move")
        dog.face(right: point.x >= dog.position.x)
        dog.walk()
        SoundFactory.shared.play(.bark)
        let dist = hypot(point.x - dog.position.x, point.y - dog.position.y)
        let speed: CGFloat = 240
        let move = SKAction.move(to: point, duration: TimeInterval(dist / speed))
        move.timingMode = .easeInEaseOut
        dog.run(.sequence([move, .run { dog.stopWalking() }]), withKey: "move")
    }

    // MARK: - Effects

    func emitHearts(at point: CGPoint) {
        for i in 0..<6 {
            let heart = SKLabelNode(text: "❤️")
            heart.fontSize = 22
            heart.position = point
            heart.zPosition = 100
            worldLayer.addChild(heart)
            let dx = CGFloat(i - 3) * 14
            heart.run(.sequence([
                .group([.moveBy(x: dx, y: 90, duration: 1.2), .fadeOut(withDuration: 1.2)]),
                .removeFromParent()]))
        }
    }

    // MARK: - Clock (play time → puppy)

    override func update(_ currentTime: TimeInterval) {
        if lastUpdate == 0 { lastUpdate = currentTime }
        let dt = currentTime - lastUpdate
        lastUpdate = currentTime
        guard dt < 1 else { return }    // ignore big gaps (tab switch)
        playClock += dt
        if playClock >= 1 {
            state.accumulatePlayTime(playClock)
            playClock = 0
            if state.puppyReady {
                state.markPuppyBorn()
                spawnPuppy(animated: true)
                gameDelegate?.puppyWasBorn()
            }
        }
        // Puppy trails the player.
        if let pup = puppy, let dog = playerDog {
            let follow = CGPoint(x: dog.position.x - 70 * (dog.xScale >= 0 ? 1 : -1), y: dog.position.y)
            let d = hypot(follow.x - pup.position.x, follow.y - pup.position.y)
            if d > 90 {
                pup.face(right: follow.x >= pup.position.x)
                pup.walk()
                pup.run(.move(to: follow, duration: 0.5)) { pup.stopWalking() }
            }
        }
        ambient.update(currentTime)
    }

    // MARK: - Platform input

    #if os(macOS)
    override func mouseDown(with event: NSEvent) {
        let p = event.location(in: self)
        handleTap(atDesign: CGPoint(x: p.x + Self.designSize.width / 2,
                                    y: p.y + Self.designSize.height / 2))
    }
    override func keyDown(with event: NSEvent) {
        guard let dog = playerDog else { return }
        let step: CGFloat = 120
        var target = dog.position
        switch event.keyCode {
        case 123: target.x -= step      // left
        case 124: target.x += step      // right
        case 125: target.y -= step / 2  // down
        case 126: target.y += step / 2  // up
        default: return
        }
        moveDog(dog, to: CGPoint(
            x: target.x,
            y: min(max(target.y, worldGroundY - 30), worldGroundY + 120)))
    }
    #else
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first else { return }
        let p = t.location(in: self)
        handleTap(atDesign: CGPoint(x: p.x + Self.designSize.width / 2,
                                    y: p.y + Self.designSize.height / 2))
    }
    #endif
}
