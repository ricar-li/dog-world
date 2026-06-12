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
    /// The world is 4 screens wide; a camera follows the player dog.
    static let worldSize = CGSize(width: designSize.width * 4, height: designSize.height)

    weak var gameDelegate: GameSceneDelegate?
    private let state: GameState

    private lazy var scenery = SceneryBuilder(size: Self.worldSize)
    private var playerDog: DogNode?
    private var puppies: [DogNode] = []
    private let ambient = AmbientDogController()
    private var tools: ToolActions?

    private var selectedTool: Tool?
    private var lastUpdate: TimeInterval = 0
    private var playClock: TimeInterval = 0

    private let worldLayer = SKNode()
    private let cam = SKCameraNode()

    /// Standing trees the axe can chop; planted per location, regrow after
    /// being felled. Lives in its own layer so pending regrows cancel on
    /// location change (removeAllActions).
    private let treeLayer = SKNode()
    private var standingTrees: [SKNode] = []

    /// The dog house (one per location, rebuilt on demand). Tapping it with
    /// no tool selected sends the dog inside for a nap.
    private var dogHouse: SKNode?
    private var isResting = false

    /// Day and night swap automatically once a minute; a manual toggle
    /// restarts the countdown.
    private var dayNightClock: TimeInterval = 0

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
        addChild(cam)
        camera = cam
        cam.position = .zero
        applyPortraitZoom(viewSize: view.bounds.size)

        scenery.build(location: state.location, night: state.isNight)
        // Scenery is authored in bottom-left design space (0…1200 × 0…750);
        // shift it to match the scene's centered anchor, same as toWorld().
        scenery.node.position = CGPoint(x: -Self.worldSize.width / 2,
                                        y: -Self.designSize.height / 2)
        worldLayer.addChild(scenery.node)

        worldLayer.addChild(treeLayer)
        plantTrees()

        spawnPlayerDog()
        ambient.populate(in: worldLayer, scene: self, excluding: state.breed?.id)
        tools = ToolActions(scene: self, worldLayer: worldLayer)

        for _ in 0..<state.puppyCount { spawnOnePuppy(animated: false) }
    }

    // MARK: - Dogs

    private func spawnPlayerDog() {
        guard let breed = state.breed else { return }
        let dog = DogNode(breed: breed)
        dog.setName(state.dogName)
        dog.setOutfit(state.outfit)
        dog.setScale(1.0 * breed.scale)
        dog.setBubbleHelmet(state.location.isUnderwater)
        dog.position = CGPoint(x: 0, y: worldGroundY)
        dog.zPosition = 50
        worldLayer.addChild(dog)
        playerDog = dog
    }

    /// The HUD button births one puppy per press, up to the cap.
    func birthPuppy() {
        guard state.canBirthPuppy, state.breed != nil else { return }
        state.addPuppy()
        spawnOnePuppy(animated: true)
    }

    private func spawnOnePuppy(animated: Bool) {
        guard let breed = state.breed, puppies.count < GameState.maxPuppies,
              let mom = playerDog else { return }
        let j = puppies.count
        let pup = DogNode(breed: breed)
        pup.hideName()
        pup.setScale(0.42 * breed.scale)
        pup.setBubbleHelmet(state.location.isUnderwater)
        pup.position = CGPoint(x: mom.position.x - 70 - CGFloat(j) * 55,
                               y: worldGroundY - CGFloat(j % 2) * 14)
        pup.zPosition = 49 - CGFloat(j)
        worldLayer.addChild(pup)
        puppies.append(pup)
        if animated {
            pup.setScale(0.01)
            pup.run(.sequence([
                .scale(to: 0.42 * breed.scale, duration: 0.6),
                .run { pup.celebrate() }]))
            emitHearts(at: pup.position)
            SoundFactory.shared.play(.happy)
        }
    }

    func reloadDog() {
        playerDog?.removeFromParent()
        playerDog = nil
        puppies.forEach { $0.removeFromParent() }
        puppies = []
        spawnPlayerDog()
        for _ in 0..<state.puppyCount { spawnOnePuppy(animated: false) }
        ambient.repopulate(excluding: state.breed?.id)
    }

    // MARK: - Location / day-night

    func changeLocation(_ location: Location) {
        state.location = location
        state.save()
        scenery.build(location: location, night: state.isNight)
        plantTrees()
        dogHouse?.removeFromParent()
        dogHouse = nil
        playerDog?.setBubbleHelmet(location.isUnderwater)
        puppies.forEach { $0.setBubbleHelmet(location.isUnderwater) }
        ambient.relocate(groundY: worldGroundY, width: Self.worldSize.width)
    }

    func setNight(_ night: Bool) {
        state.isNight = night
        state.save()
        scenery.setNight(night, location: state.location)
        dayNightClock = 0
    }

    // MARK: - Tools

    func selectTool(_ tool: Tool?) {
        selectedTool = tool
    }

    // MARK: - Trees (axe targets)

    /// Re-plants the location's chopable trees, cancelling pending regrows.
    private func plantTrees() {
        treeLayer.removeAllActions()
        treeLayer.removeAllChildren()
        standingTrees = []
        guard state.location.hasTrees else { return }
        let half = Self.worldSize.width / 2
        for fraction: CGFloat in [-0.82, -0.55, -0.3, 0.18, 0.45, 0.7, 0.88] {
            let x = half * fraction + .random(in: -40...40)
            plantTree(at: CGPoint(x: x, y: worldGroundY))
        }
    }

    private func plantTree(at pos: CGPoint) {
        let tree = ToolActions.makeTree(at: pos)
        treeLayer.addChild(tree)
        standingTrees.append(tree)
    }

    private func nearestStandingTree(toX x: CGFloat) -> SKNode? {
        standingTrees.min { abs($0.position.x - x) < abs($1.position.x - x) }
    }

    private func chopTree(near target: CGPoint, dog: DogNode) {
        guard let tree = nearestStandingTree(toX: target.x) else { return }
        standingTrees.removeAll { $0 === tree }
        tools?.chop(dog: dog, tree: tree) { [weak self] pos in
            // Regrow on the layer so a location change cancels it.
            self?.treeLayer.run(.sequence([
                .wait(forDuration: 18),
                .run { self?.plantTree(at: pos) }]))
        }
    }

    // MARK: - Dog house (build / rest)

    /// Builds the location's dog house at the tapped spot; a previous house
    /// poofs away first so there's always exactly one.
    private func buildHouse(near target: CGPoint, dog: DogNode) {
        let maxX = Self.worldSize.width / 2 - 140
        let spot = CGPoint(x: min(max(target.x, -maxX), maxX), y: worldGroundY)
        if let old = dogHouse {
            dogHouse = nil
            old.run(.sequence([
                .group([.scale(to: 0.01, duration: 0.35), .fadeOut(withDuration: 0.35)]),
                .removeFromParent()]))
        }
        tools?.buildHouse(dog: dog, at: spot) { [weak self] house in
            self?.dogHouse = house
        }
    }

    /// True when an untargeted tap should count as "go to the house".
    private func tapHitsHouse(_ target: CGPoint) -> Bool {
        guard let house = dogHouse, house.parent != nil else { return false }
        return abs(target.x - house.position.x) < 110 &&
               target.y < house.position.y + 200
    }

    /// The dog slips in through the doorway, naps with floating 💤 while the
    /// puppies play around the house, then pops back out refreshed.
    private func restInHouse(dog: DogNode) {
        guard !isResting, let house = dogHouse else { return }
        isResting = true
        let doorX = house.position.x
        dog.removeAction(forKey: "move")
        dog.face(right: doorX >= dog.position.x)
        dog.walk()
        let dist = abs(doorX - dog.position.x)
        dog.run(.sequence([
            .move(to: CGPoint(x: doorX, y: worldGroundY), duration: TimeInterval(max(dist, 1) / 240)),
            .run { dog.stopWalking(); SoundFactory.shared.play(.pop) },
            .fadeOut(withDuration: 0.25),
            .run { [weak self] in
                self?.emitSleepZs(over: house)
                self?.puppiesPlay(around: house)
            },
            .wait(forDuration: 5),
            .fadeIn(withDuration: 0.25),
            .run { [weak self] in
                dog.celebrate()
                SoundFactory.shared.play(.bark)
                self?.emitHearts(at: dog.position)
                self?.isResting = false
            }]), withKey: "move")
    }

    private func emitSleepZs(over house: SKNode) {
        for i in 0..<4 {
            let z = SKLabelNode(text: "💤"); z.fontSize = 26
            z.position = CGPoint(x: house.position.x + 30, y: house.position.y + 150)
            z.zPosition = 100
            z.alpha = 0
            worldLayer.addChild(z)
            z.run(.sequence([
                .wait(forDuration: Double(i) * 1.1),
                .fadeIn(withDuration: 0.2),
                .group([.moveBy(x: 26, y: 60, duration: 1.4), .fadeOut(withDuration: 1.4)]),
                .removeFromParent()]))
        }
    }

    /// While mom naps, the litter romps in front of the house.
    private func puppiesPlay(around house: SKNode) {
        for (i, pup) in puppies.enumerated() {
            let side: CGFloat = i % 2 == 0 ? 1 : -1
            let spot = CGPoint(x: house.position.x + side * (130 + CGFloat(i) * 40),
                               y: worldGroundY)
            pup.face(right: spot.x >= pup.position.x)
            pup.walk()
            pup.run(.sequence([
                .move(to: spot, duration: 0.6),
                .run { pup.stopWalking(); pup.celebrate() }]))
        }
        if !puppies.isEmpty {
            emitHearts(at: CGPoint(x: house.position.x, y: worldGroundY + 60))
        }
    }

    // MARK: - Input

    /// A tap/click at a design-space point.
    func handleTap(atDesign point: CGPoint) {
        guard let dog = playerDog else { return }
        guard !isResting else { return }    // napping dogs stay napping
        // Map through the camera: offset from screen center scales with zoom.
        let off = toWorld(point)
        let target = CGPoint(x: off.x * cam.xScale + cam.position.x,
                             y: off.y * cam.yScale + cam.position.y)

        if let tool = selectedTool, tool.isAvailable(in: state.location) {
            if tool == .frisbee {
                tools?.throwFrisbee(dog: dog, to: target, groundY: worldGroundY)
            } else if tool == .axe {
                chopTree(near: target, dog: dog)
            } else if tool == .house {
                buildHouse(near: target, dog: dog)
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

        // Tapping the dog house with empty paws → go in for a nap.
        if tapHitsHouse(target) {
            restInHouse(dog: dog)
            return
        }

        // Plain move: keep the dog on the grass, never up in the sky.
        let clampedY = min(max(target.y, worldGroundY - 150), worldGroundY)
        let maxX = Self.worldSize.width / 2 - 80
        moveDog(dog, to: CGPoint(x: min(max(target.x, -maxX), maxX), y: clampedY))
    }

    var worldGroundY: CGFloat { toWorld(CGPoint(x: 0, y: groundY)).y }

    /// The hero dog's x, for ambient dogs to keep polite distance.
    var playerX: CGFloat { playerDog?.position.x ?? 0 }

    /// On narrow portrait screens (iPhone) aspectFill crops the world to a
    /// ~345pt slice that makes dogs look huge and crowded. Zoom the camera
    /// out so more of the field is visible; scenery over-draws sky above and
    /// soil below so no void shows.
    func applyPortraitZoom(viewSize: CGSize) {
        guard viewSize.width > 0, viewSize.height > 0 else { return }
        let isPortrait = viewSize.height > viewSize.width
        let zoom: CGFloat = isPortrait ? 1.35 : 1.0
        cam.setScale(zoom)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        if let view { applyPortraitZoom(viewSize: view.bounds.size) }
    }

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
        }
        // Day ↔ night flips by itself once a minute.
        dayNightClock += dt
        if dayNightClock >= 60 {
            setNight(!state.isNight)    // also resets dayNightClock
        }
        // The litter trails mom in a little line (free to romp while she naps).
        if let dog = playerDog, !isResting {
            var leader: DogNode = dog
            for pup in puppies {
                let dir: CGFloat = leader.xScale >= 0 ? 1 : -1
                let follow = CGPoint(x: leader.position.x - 62 * dir, y: leader.position.y)
                let d = hypot(follow.x - pup.position.x, follow.y - pup.position.y)
                if d > 80 {
                    pup.face(right: follow.x >= pup.position.x)
                    pup.walk()
                    pup.run(.move(to: follow, duration: 0.5)) { pup.stopWalking() }
                }
                leader = pup
            }
        }
        ambient.update(currentTime)

        // Camera trails the player, clamped to the world edges.
        if let dog = playerDog {
            let limit = (Self.worldSize.width - Self.designSize.width) / 2
            let targetX = min(max(dog.position.x, -limit), limit)
            cam.position.x += (targetX - cam.position.x) * 0.08
        }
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
            y: min(max(target.y, worldGroundY - 150), worldGroundY)))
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
