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
    func companionGrewUp()
    func momBecameElder()
}

/// One family dog in the scene (puppy or grown adult), paired with save data.
@MainActor
private final class CompanionSlot {
    let node: DogNode
    var isAdult: Bool
    init(node: DogNode, isAdult: Bool) {
        self.node = node
        self.isAdult = isAdult
    }
}

/// The play world: fixed 1200×750 design space, scaled .aspectFill so it
/// frames on Mac windows, iPad and iPhone. Owns the scenery, the player
/// dog, ambient dogs, tool behaviors, and the play-time clock.
@MainActor
final class GameScene: SKScene {
    static let designSize = CGSize(width: 1200, height: 750)
    /// The world is 8 screens wide (v2 doubled it); a camera follows the dog.
    static let worldSize = CGSize(width: designSize.width * 8, height: designSize.height)
    /// Scenery is painted per half-world; the right half is a mirrored copy
    /// so the doubled map keeps the same density of props.
    private static let sceneryHalf = CGSize(width: worldSize.width / 2, height: designSize.height)

    /// Scene-local scale multipliers on the breed base scale.
    private static let puppyScale: CGFloat = 0.42
    private static let adultCompanionScale: CGFloat = 0.88
    /// Hero mom is full size; elders shrink a little (still bigger than puppies).
    private static let elderMomScaleFactor: CGFloat = 0.82

    weak var gameDelegate: GameSceneDelegate?
    private let state: GameState

    private lazy var scenery = SceneryBuilder(size: Self.sceneryHalf)
    private lazy var sceneryMirror = SceneryBuilder(size: Self.sceneryHalf)
    private lazy var garden = GardenController(scene: self, state: state)
    /// Parallax depth: far ridge + clouds, a nearer ridge, and foreground grass.
    private let farLayer = SKNode()
    private let midLayer = SKNode()
    private let foreLayer = SKNode()
    private static let farFactor: CGFloat = 0.8
    private static let midFactor: CGFloat = 0.55
    private static let foreFactor: CGFloat = -0.25
    private var playerDog: DogNode?
    private var companions: [CompanionSlot] = []
    private let ambient = AmbientDogController()
    private var tools: ToolActions?

    private var selectedTool: Tool?
    private var lastUpdate: TimeInterval = 0
    private var playClock: TimeInterval = 0
    private var growthClock: TimeInterval = 0

    private let worldLayer = SKNode()
    private let cam = SKCameraNode()

    /// Standing trees the axe can chop; planted per location, regrow after
    /// being felled. Lives in its own layer so pending regrows cancel on
    /// location change (removeAllActions).
    private let treeLayer = SKNode()
    private var standingTrees: [SKNode] = []

    /// Dog houses for this location. Capacity grows with adult companions
    /// (hero house + one per grown dog, capped). Tap a house to nap.
    private var dogHouses: [SKNode] = []
    private var isResting = false
    /// True while a multi-dog house-building wave is in progress.
    private var isBuildingHouses = false
    /// True while mom is shielding the litter from a slime / danger.
    private(set) var isProtecting = false
    /// True while a tool animation/script is running — blocks new move/tool taps
    /// so kids don't stack chaotic actions. Cleared on complete or interrupt.
    private(set) var isBusy = false
    /// Bumped whenever family scripts are cancelled so late tool callbacks
    /// (house done, chop regrow, etc.) don't re-lock the world.
    private var activityGeneration = 0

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
        sceneryMirror.build(location: state.location, night: state.isNight)
        // Scenery is authored in bottom-left design space (0…half × 0…750);
        // shift it to match the scene's centered anchor, same as toWorld().
        // Left half as painted; right half mirrored so the seam is seamless.
        scenery.node.position = CGPoint(x: -Self.worldSize.width / 2,
                                        y: -Self.designSize.height / 2)
        sceneryMirror.node.position = CGPoint(x: Self.worldSize.width / 2,
                                              y: -Self.designSize.height / 2)
        sceneryMirror.node.xScale = -1
        worldLayer.addChild(scenery.node)
        worldLayer.addChild(sceneryMirror.node)

        // Sky is at -200 (scenery root -100 + sky -100); hills/props from -175.
        farLayer.zPosition = -190
        midLayer.zPosition = -180
        foreLayer.zPosition = 90
        worldLayer.addChild(farLayer)
        worldLayer.addChild(midLayer)
        worldLayer.addChild(foreLayer)
        buildDepthLayers()

        worldLayer.addChild(treeLayer)
        plantTrees()

        garden.gemsChanged = { [weak self] in
            guard let self else { return }
            self.gameDelegate?.gemsDidChange(to: self.state.gems)
        }
        worldLayer.addChild(garden.layer)
        garden.reset(for: state.location)

        spawnPlayerDog()
        ambient.populate(in: worldLayer, scene: self, excluding: state.breed?.id)
        tools = ToolActions(scene: self, worldLayer: worldLayer)

        for (i, rec) in state.companions.enumerated() {
            spawnCompanion(record: rec, index: i, animated: false)
        }
    }


    // MARK: - Dogs

    private func momTargetScale(breed: Breed) -> CGFloat {
        let base = CGFloat(breed.scale)
        return state.isMomElder ? base * Self.elderMomScaleFactor : base
    }

    private func spawnPlayerDog() {
        guard let breed = state.breed else { return }
        let dog = DogNode(breed: breed)
        dog.setName(state.dogName)
        dog.setOutfit(state.outfit)
        dog.setScale(momTargetScale(breed: breed))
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
        guard let rec = state.companions.last else { return }
        spawnCompanion(record: rec, index: companions.count, animated: true)
        gameDelegate?.puppyWasBorn()
    }

    /// Instantly grows the oldest puppy (HUD "长大" button).
    func growOldestPuppy() {
        // Wake the family first so a nap never leaves a grown pup invisible
        // with input still locked.
        if isResting { interruptFamilyActivity() }
        guard let idx = state.growOldestPuppy(), idx < companions.count else { return }
        animateGrowth(at: idx)
    }

    /// Instantly ages the hero mom (HUD "变老" button) — she shrinks a little.
    func ageMomNow() {
        if isResting { interruptFamilyActivity() }
        guard state.makeMomElder() else { return }
        animateMomAging()
    }

    private func companionTargetScale(isAdult: Bool, breed: Breed) -> CGFloat {
        (isAdult ? Self.adultCompanionScale : Self.puppyScale) * breed.scale
    }

    private func spawnCompanion(record: CompanionRecord, index: Int, animated: Bool) {
        guard let breed = state.breed, companions.count < GameState.maxPuppies,
              let mom = playerDog else { return }
        let dog = DogNode(breed: breed)
        dog.hideName()
        let targetScale = companionTargetScale(isAdult: record.isAdult, breed: breed)
        dog.setScale(targetScale)
        dog.standUpright()
        dog.setBubbleHelmet(state.location.isUnderwater)
        dog.position = CGPoint(x: mom.position.x - 70 - CGFloat(index) * 55,
                               y: worldGroundY - CGFloat(index % 2) * 14)
        dog.zPosition = 49 - CGFloat(index)
        worldLayer.addChild(dog)
        companions.append(CompanionSlot(node: dog, isAdult: record.isAdult))
        if animated {
            dog.setScale(0.01)
            dog.run(.sequence([
                .scale(to: targetScale, duration: 0.6),
                .run {
                    dog.setScaleMagnitude(targetScale)
                    dog.celebrate()
                    dog.standUpright()
                }]))
            emitHearts(at: dog.position)
            SoundFactory.shared.play(.happy)
        }
    }

    private func animateGrowth(at index: Int) {
        guard index < companions.count, let breed = state.breed else { return }
        let slot = companions[index]
        slot.isAdult = true
        let target = companionTargetScale(isAdult: true, breed: breed)
        let dog = slot.node
        // Waking up / interrupted sleep must not leave a grown dog invisible.
        dog.removeAction(forKey: "grow")
        dog.removeAction(forKey: "sleep")
        dog.removeAction(forKey: "trail")
        dog.alpha = 1
        dog.standUpright()
        // scale(to:) forces both axes positive; re-apply facing afterwards.
        dog.run(.sequence([
            .group([
                .scale(to: target, duration: 0.85),
                .sequence([
                    .moveBy(x: 0, y: 28, duration: 0.35),
                    .moveBy(x: 0, y: -28, duration: 0.35),
                ]),
            ]),
            .run {
                dog.setScaleMagnitude(target)
                dog.standUpright()
                dog.celebrate()
                SoundFactory.shared.play(.happy)
            },
        ]), withKey: "grow")
        emitHearts(at: dog.position)
        let label = SKLabelNode(text: "长大啦！🏠")
        label.fontName = "Arial Rounded MT Bold"
        label.fontSize = 22
        label.fontColor = SKColor(red: 0.95, green: 0.45, blue: 0.2, alpha: 1)
        label.position = CGPoint(x: dog.position.x, y: dog.aboveNameY)
        label.zPosition = 120
        worldLayer.addChild(label)
        label.run(.sequence([
            .group([.moveBy(x: 0, y: 40, duration: 1.4), .fadeOut(withDuration: 1.4)]),
            .removeFromParent()]))
        gameDelegate?.companionGrewUp()
    }

    private func animateMomAging() {
        guard let mom = playerDog, let breed = state.breed else { return }
        let target = momTargetScale(breed: breed)
        mom.removeAction(forKey: "age")
        mom.removeAction(forKey: "move")
        mom.alpha = 1
        mom.standUpright()
        mom.run(.sequence([
            .group([
                .scale(to: target, duration: 1.0),
                .sequence([
                    .moveBy(x: 0, y: 16, duration: 0.4),
                    .moveBy(x: 0, y: -16, duration: 0.4),
                ]),
            ]),
            .run {
                mom.setScaleMagnitude(target)
                mom.standUpright()
                mom.celebrate()
                SoundFactory.shared.play(.happy)
            },
        ]), withKey: "age")
        emitHearts(at: mom.position)
        let label = SKLabelNode(text: "妈妈变老啦 ✨")
        label.fontName = "Arial Rounded MT Bold"
        label.fontSize = 22
        label.fontColor = SKColor(red: 0.55, green: 0.4, blue: 0.75, alpha: 1)
        label.position = CGPoint(x: mom.position.x, y: mom.aboveNameY)
        label.zPosition = 120
        worldLayer.addChild(label)
        label.run(.sequence([
            .group([.moveBy(x: 0, y: 40, duration: 1.4), .fadeOut(withDuration: 1.4)]),
            .removeFromParent()]))
        gameDelegate?.momBecameElder()
    }

    /// Cancel nap / build / protect / tool scripts so location changes, outfit
    /// reloads, and tap-to-wake never leave dogs invisible or input locked.
    private func interruptFamilyActivity() {
        activityGeneration += 1
        removeAction(forKey: "protectTimeout")
        removeAction(forKey: "busyTimeout")
        isResting = false
        isBuildingHouses = false
        isProtecting = false
        isBusy = false

        // Drop temporary tool props (axe, hammer, slime, food, frisbee…).
        tools?.cancelAllProps()
        worldLayer.enumerateChildNodes(withName: "//toolProp") { node, _ in
            node.removeFromParent()
        }

        func resetDog(_ dog: DogNode, groundY: CGFloat) {
            for key in ["move", "sleep", "trail", "fetch", "protect", "watch",
                        "grow", "age", "cower", "play"] {
                dog.removeAction(forKey: key)
            }
            dog.enumerateChildNodes(withName: "carriedProp") { node, _ in
                node.removeFromParent()
            }
            dog.enumerateChildNodes(withName: "toolProp") { node, _ in
                node.removeFromParent()
            }
            dog.childNode(withName: "momShield")?.removeFromParent()
            dog.dropFromMouth()
            dog.alpha = 1
            dog.position.y = groundY
            dog.standUpright()
            dog.stopWalking()
        }

        if let mom = playerDog {
            resetDog(mom, groundY: worldGroundY)
        }
        for (i, slot) in companions.enumerated() {
            resetDog(slot.node, groundY: worldGroundY - CGFloat(i % 2) * 14)
        }
    }

    /// Marks the world busy for a tool script. Safety timeout clears the flag
    /// if a completion callback never fires (interrupted props, etc.).
    func beginBusy(timeout: TimeInterval = 6) {
        isBusy = true
        removeAction(forKey: "busyTimeout")
        let gen = activityGeneration
        run(.sequence([
            .wait(forDuration: timeout),
            .run { [weak self] in
                guard let self, self.activityGeneration == gen else { return }
                self.isBusy = false
            },
        ]), withKey: "busyTimeout")
    }

    func endBusy() {
        removeAction(forKey: "busyTimeout")
        isBusy = false
    }

    func reloadDog() {
        interruptFamilyActivity()
        playerDog?.removeFromParent()
        playerDog = nil
        companions.forEach { $0.node.removeFromParent() }
        companions = []
        spawnPlayerDog()
        for (i, rec) in state.companions.enumerated() {
            spawnCompanion(record: rec, index: i, animated: false)
        }
        ambient.repopulate(excluding: state.breed?.id)
    }

    // MARK: - Location / day-night

    func changeLocation(_ location: Location) {
        interruptFamilyActivity()
        state.location = location
        state.save()
        scenery.build(location: location, night: state.isNight)
        sceneryMirror.build(location: location, night: state.isNight)
        buildDepthLayers()
        plantTrees()
        garden.reset(for: location)
        clearHouses()
        playerDog?.setBubbleHelmet(location.isUnderwater)
        companions.forEach { $0.node.setBubbleHelmet(location.isUnderwater) }
        ambient.relocate(groundY: worldGroundY, width: Self.worldSize.width)
    }

    func setNight(_ night: Bool) {
        state.isNight = night
        state.save()
        scenery.setNight(night, location: state.location)
        sceneryMirror.setNight(night, location: state.location)
        applyDepthNight(night, animated: true)
        dayNightClock = 0
    }

    /// Rebuilds the parallax ridges, clouds and foreground for the location.
    private func buildDepthLayers() {
        for layer in [farLayer, midLayer, foreLayer] { layer.removeAllChildren() }
        let w = Self.worldSize.width
        let loc = state.location
        // Each layer only needs to cover what the camera can reach at its speed.
        if let far = SceneryBuilder.ridge(for: loc, groundY: worldGroundY,
                                          span: w * (1 - Self.farFactor) + 3000, far: true) {
            farLayer.addChild(far)
        }
        if loc != .home && loc != .underseaTemple {
            let clouds = SceneryBuilder.clouds(groundY: worldGroundY, span: w * (1 - Self.farFactor) + 3000)
            clouds.name = "clouds"
            farLayer.addChild(clouds)
        }
        if let mid = SceneryBuilder.ridge(for: loc, groundY: worldGroundY,
                                          span: w * (1 - Self.midFactor) + 3000, far: false) {
            midLayer.addChild(mid)
        }
        if let fore = SceneryBuilder.foreground(for: loc, bottomY: -Self.designSize.height / 2 + 14,
                                                span: w * (1 - Self.foreFactor) + 3000) {
            foreLayer.addChild(fore)
        }
        applyDepthNight(state.isNight, animated: false)
    }

    private func applyDepthNight(_ night: Bool, animated: Bool) {
        let dur = animated ? 0.6 : 0
        for layer in [farLayer, midLayer] {
            layer.run(.fadeAlpha(to: night ? 0.45 : 1, duration: dur))
        }
        foreLayer.run(.fadeAlpha(to: night ? 0.7 : 1, duration: dur))
        farLayer.childNode(withName: "clouds")?.run(.fadeAlpha(to: night ? 0 : 1, duration: dur))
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
        for fraction: CGFloat in [-0.9, -0.76, -0.62, -0.47, -0.3, -0.16, 0.12, 0.26,
                                  0.4, 0.55, 0.68, 0.8, 0.92] {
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
        guard let tree = nearestStandingTree(toX: target.x) else {
            endBusy()
            return
        }
        standingTrees.removeAll { $0 === tree }
        tools?.chop(dog: dog, tree: tree, onFelled: { [weak self] pos in
            // Regrow on the layer so a location change cancels it.
            self?.treeLayer.run(.sequence([
                .wait(forDuration: 18),
                .run { self?.plantTree(at: pos) }]))
        }, onDone: { [weak self] in
            self?.endBusy()
        })
    }

    /// The dog plants a brand-new tree at the tapped spot; it joins the
    /// chopable set so the axe can fell it later.
    private func plantSapling(near target: CGPoint, dog: DogNode) {
        let maxX = Self.worldSize.width / 2 - 80
        let x = min(max(target.x, -maxX), maxX)
        tools?.plantSapling(dog: dog, at: CGPoint(x: x, y: worldGroundY), onPlanted: { [weak self] pos in
            self?.plantTree(at: pos)
        }, onDone: { [weak self] in
            self?.endBusy()
        })
    }

    /// Family dogs (puppies + adults) as plain nodes, for tool helpers.
    private var companionNodes: [DogNode] { companions.map(\.node) }

    /// Babies only — always stay glued to mom (never trail ambient dogs or siblings).
    private var babySlots: [CompanionSlot] { companions.filter { !$0.isAdult } }
    private var adultSlots: [CompanionSlot] { companions.filter(\.isAdult) }

    /// Grown dogs (or mom) fetch the frisbee — babies never leave mom's side.
    private func nearestFetcher(toX x: CGFloat) -> DogNode? {
        let adults = adultSlots.map(\.node)
        guard !adults.isEmpty else { return nil }
        return adults.min { abs($0.position.x - x) < abs($1.position.x - x) }
    }

    // MARK: - Dog house (build / rest)

    private func clearHouses() {
        dogHouses.forEach { $0.removeFromParent() }
        dogHouses = []
        isBuildingHouses = false
    }

    private func registerHouse(_ house: SKNode) {
        dogHouses.append(house)
        // Drop the oldest houses if we somehow overshot capacity.
        while dogHouses.count > state.houseCapacity {
            let old = dogHouses.removeFirst()
            old.run(.sequence([
                .group([.scale(to: 0.01, duration: 0.3), .fadeOut(withDuration: 0.3)]),
                .removeFromParent()]))
        }
    }

    /// Hero builds at the tap; each grown adult then builds another house
    /// nearby until the location's capacity is filled.
    private func buildHouse(near target: CGPoint, dog: DogNode) {
        guard !isBuildingHouses else {
            endBusy()
            return
        }
        isBuildingHouses = true
        // House waves can run longer than a single tool script.
        beginBusy(timeout: 20)
        let gen = activityGeneration
        let maxX = Self.worldSize.width / 2 - 140
        let baseX = min(max(target.x, -maxX), maxX)

        // Queue of (builder, x). Hero first, then each free adult.
        var jobs: [(DogNode, CGFloat)] = [(dog, baseX)]
        let adults = companions.filter { $0.isAdult }.map(\.node)
        for (i, adult) in adults.enumerated() {
            if jobs.count >= state.houseCapacity { break }
            if adult.action(forKey: "fetch") != nil || adult.action(forKey: "grow") != nil { continue }
            let side: CGFloat = i % 2 == 0 ? 1 : -1
            let offset = 220 + CGFloat(i) * 200
            let x = min(max(baseX + side * offset, -maxX), maxX)
            jobs.append((adult, x))
        }

        // If capacity is full already, free slots by removing the oldest houses
        // so the family can keep building new ones (kids expect "再盖一座").
        let needed = jobs.count
        while dogHouses.count + needed > state.houseCapacity, !dogHouses.isEmpty {
            let old = dogHouses.removeFirst()
            old.run(.sequence([
                .group([.scale(to: 0.01, duration: 0.3), .fadeOut(withDuration: 0.3)]),
                .removeFromParent()]))
        }

        runHouseJobs(jobs, index: 0, generation: gen)
    }

    private func runHouseJobs(_ jobs: [(DogNode, CGFloat)], index: Int, generation: Int) {
        guard generation == activityGeneration else {
            isBuildingHouses = false
            endBusy()
            return
        }
        guard index < jobs.count else {
            isBuildingHouses = false
            endBusy()
            return
        }
        let (builder, x) = jobs[index]
        let spot = CGPoint(x: x, y: worldGroundY)
        tools?.buildHouse(dog: builder, at: spot, onBuilt: { [weak self] house in
            guard let self else { return }
            // Location/outfit interrupt invalidates this build wave.
            guard generation == self.activityGeneration else {
                house.removeFromParent()
                self.isBuildingHouses = false
                self.endBusy()
                return
            }
            self.registerHouse(house)
            // Stagger the next builder slightly so hammers don't pile up.
            self.run(.sequence([
                .wait(forDuration: 0.25),
                .run { self.runHouseJobs(jobs, index: index + 1, generation: generation) }]))
        }, onDone: { [weak self] in
            // Keep busy until the whole wave finishes (endBusy in runHouseJobs tail).
            guard let self else { return }
            if index + 1 >= jobs.count {
                self.endBusy()
            }
        })
    }

    /// True when an untargeted tap should count as "go to the house".
    private func tapHitsHouse(_ target: CGPoint) -> Bool {
        nearestHouse(to: target) != nil
    }

    private func nearestHouse(to target: CGPoint) -> SKNode? {
        dogHouses
            .filter { $0.parent != nil }
            .filter {
                abs(target.x - $0.position.x) < 110 &&
                target.y < $0.position.y + 200
            }
            .min { abs($0.position.x - target.x) < abs($1.position.x - target.x) }
    }

    /// Mom slips into the doorway; **puppies pile in and sleep with her**.
    /// Grown dogs stay outside and keep watch / romp — they don't wake the babies.
    private func restInHouse(dog: DogNode) {
        guard !isResting, let house = nearestHouse(to: dog.position) ?? dogHouses.last
        else { return }
        isResting = true
        let doorX = house.position.x
        dog.removeAction(forKey: "move")
        dog.face(right: doorX >= dog.position.x)
        dog.walk()
        let dist = abs(doorX - dog.position.x)
        // Babies trot to the door with mom and vanish into the house together.
        tuckBabiesIntoHouse(doorX: doorX)
        // Adults keep a quiet watch out front (never pull babies away).
        adultsKeepWatch(around: house)

        dog.run(.sequence([
            .move(to: CGPoint(x: doorX, y: worldGroundY), duration: TimeInterval(max(dist, 1) / 240)),
            .run { dog.stopWalking(); SoundFactory.shared.play(.pop) },
            .fadeOut(withDuration: 0.25),
            .run { [weak self] in
                self?.emitSleepZs(over: house, withPuppies: true)
            },
            // Slightly shorter nap; kids can also tap anywhere to wake early.
            .wait(forDuration: 3.5),
            .fadeIn(withDuration: 0.25),
            .run { [weak self] in
                guard let self, self.isResting else { return }
                dog.celebrate()
                SoundFactory.shared.play(.bark)
                self.emitHearts(at: dog.position)
                self.wakeBabiesWithMom(near: dog.position)
                self.isResting = false
            }]), withKey: "move")
    }

    /// Puppies run only to mom's door and sleep inside — never wander to other dogs.
    private func tuckBabiesIntoHouse(doorX: CGFloat) {
        for (i, slot) in babySlots.enumerated() {
            let pup = slot.node
            pup.removeAction(forKey: "fetch")
            pup.removeAction(forKey: "trail")
            pup.removeAction(forKey: "protect")
            pup.face(right: doorX >= pup.position.x)
            pup.walk()
            let stagger = 0.08 * Double(i)
            let dist = max(abs(doorX - pup.position.x), 1)
            pup.run(.sequence([
                .wait(forDuration: stagger),
                .move(to: CGPoint(x: doorX + CGFloat(i % 2 == 0 ? -8 : 8), y: worldGroundY),
                      duration: TimeInterval(dist / 220)),
                .run { pup.stopWalking(); SoundFactory.shared.play(.pop) },
                .fadeOut(withDuration: 0.22),
            ]), withKey: "sleep")
        }
    }

    private func wakeBabiesWithMom(near momPos: CGPoint) {
        for (i, slot) in babySlots.enumerated() {
            let pup = slot.node
            pup.removeAction(forKey: "sleep")
            pup.removeAction(forKey: "trail")
            // Pop out beside mom, still tightly clustered.
            let side: CGFloat = i % 2 == 0 ? -1 : 1
            pup.position = CGPoint(
                x: momPos.x + side * (36 + CGFloat(i) * 22),
                y: worldGroundY)
            pup.alpha = 0
            pup.standUpright()
            pup.run(.sequence([
                .fadeIn(withDuration: 0.25),
                .run { pup.celebrate(); pup.standUpright() },
            ]))
        }
        // Adults drop the "watch" lock so they resume trailing mom.
        for slot in adultSlots {
            slot.node.removeAction(forKey: "watch")
            slot.node.standUpright()
        }
    }

    private func emitSleepZs(over house: SKNode, withPuppies: Bool) {
        let count = withPuppies ? 5 : 4
        for i in 0..<count {
            let z = SKLabelNode(text: i == 0 && withPuppies && !babySlots.isEmpty ? "🐶💤" : "💤")
            z.fontSize = i == 0 ? 24 : 26
            z.position = CGPoint(
                x: house.position.x + 20 + CGFloat(i) * 8,
                y: house.position.y + 150)
            z.zPosition = 100
            z.alpha = 0
            worldLayer.addChild(z)
            z.run(.sequence([
                .wait(forDuration: Double(i) * 0.9),
                .fadeIn(withDuration: 0.2),
                .group([.moveBy(x: 26, y: 60, duration: 1.4), .fadeOut(withDuration: 1.4)]),
                .removeFromParent()]))
        }
    }

    /// Grown dogs only — quiet watch / soft romp outside while mom+babies sleep.
    private func adultsKeepWatch(around house: SKNode) {
        for (i, slot) in adultSlots.enumerated() {
            let dog = slot.node
            let side: CGFloat = i % 2 == 0 ? 1 : -1
            let spot = CGPoint(x: house.position.x + side * (150 + CGFloat(i) * 40),
                               y: worldGroundY)
            dog.face(right: spot.x >= dog.position.x)
            dog.walk()
            dog.run(.sequence([
                .move(to: spot, duration: 0.55),
                .run { dog.stopWalking(); dog.standUpright() },
            ]), withKey: "watch")
        }
        if !adultSlots.isEmpty {
            emitHearts(at: CGPoint(x: house.position.x, y: worldGroundY + 60))
        }
    }

    // MARK: - Mom protects puppies

    /// Called when a slime (or other danger) appears. Babies hide *behind*
    /// mom only — never run toward ambient dogs or the threat.
    func beginMomProtection(dangerX: CGFloat) {
        guard let mom = playerDog else { return }
        isProtecting = true
        // Face the danger; stand between it and the litter.
        mom.face(right: dangerX >= mom.position.x)
        mom.protectStance()
        SoundFactory.shared.play(.bark)

        // Soft shield bubble over mom.
        mom.childNode(withName: "momShield")?.removeFromParent()
        let shield = SKShapeNode(circleOfRadius: 52)
        shield.name = "momShield"
        shield.strokeColor = SKColor(red: 0.45, green: 0.75, blue: 1, alpha: 0.85)
        shield.lineWidth = 3
        shield.fillColor = SKColor(red: 0.55, green: 0.85, blue: 1, alpha: 0.18)
        shield.zPosition = 25
        shield.position = CGPoint(x: 0, y: 40)
        mom.addChild(shield)
        shield.run(.sequence([
            .group([
                .scale(to: 1.15, duration: 0.2),
                .fadeAlpha(to: 0.9, duration: 0.2),
            ]),
            .scale(to: 1.0, duration: 0.25),
            .wait(forDuration: 2.2),
            .fadeOut(withDuration: 0.35),
            .removeFromParent(),
        ]))

        // "妈妈保护你" floating label.
        let label = SKLabelNode(text: "🛡️ 妈妈保护你")
        label.fontName = "Arial Rounded MT Bold"
        label.fontSize = 20
        label.fontColor = SKColor(red: 0.2, green: 0.45, blue: 0.9, alpha: 1)
        label.position = CGPoint(x: mom.position.x, y: mom.aboveNameY)
        label.zPosition = 130
        worldLayer.addChild(label)
        label.run(.sequence([
            .group([.moveBy(x: 0, y: 36, duration: 1.6), .fadeOut(withDuration: 1.6)]),
            .removeFromParent()]))

        // Babies scramble *behind* mom (opposite side of danger).
        let dangerRight = dangerX >= mom.position.x
        let behindDir: CGFloat = dangerRight ? -1 : 1
        for (i, slot) in babySlots.enumerated() {
            let pup = slot.node
            pup.removeAction(forKey: "fetch")
            pup.removeAction(forKey: "trail")
            pup.removeAction(forKey: "sleep")
            let hideX = mom.position.x + behindDir * (48 + CGFloat(i) * 28)
            pup.face(right: dangerRight)   // peek toward threat from safety
            pup.walk()
            pup.run(.sequence([
                .moveTo(x: hideX, duration: 0.28),
                .run {
                    pup.stopWalking()
                    pup.standUpright()
                    pup.cower()
                },
            ]), withKey: "protect")
        }

        // Grown siblings form a loose second line with mom (optional backup).
        for (i, slot) in adultSlots.enumerated() {
            let adult = slot.node
            if adult.action(forKey: "fetch") != nil { continue }
            let guardX = mom.position.x + (dangerRight ? 1 : -1) * (40 + CGFloat(i) * 30)
            adult.face(right: dangerRight)
            adult.walk()
            adult.run(.sequence([
                .moveTo(x: guardX, duration: 0.35),
                .run { adult.stopWalking(); adult.standUpright(); adult.wagTail(times: 2) },
            ]), withKey: "protect")
        }

        emitHearts(at: CGPoint(x: mom.position.x, y: mom.position.y + 70))
        // Schedule clear if fight forgets to call end.
        run(.sequence([
            .wait(forDuration: 3.5),
            .run { [weak self] in self?.endMomProtection() },
        ]), withKey: "protectTimeout")
    }

    func endMomProtection() {
        removeAction(forKey: "protectTimeout")
        isProtecting = false
        playerDog?.childNode(withName: "momShield")?.removeFromParent()
        for slot in companions {
            let dog = slot.node
            dog.removeAction(forKey: "cower")
            dog.removeAction(forKey: "protect")
            dog.standUpright()
        }
        playerDog?.standUpright()
    }

    // MARK: - Input

    /// A tap/click at a design-space point.
    func handleTap(atDesign point: CGPoint) {
        guard let dog = playerDog else { return }

        // Tap-to-wake: cancel nap / scripts and restore the pack.
        if isResting {
            interruptFamilyActivity()
            SoundFactory.shared.play(.bark)
            dog.celebrate()
            return
        }

        // While a tool script runs, ignore new taps (avoids stacked chaos).
        if isBusy || isBuildingHouses || isProtecting {
            return
        }

        // Map through the camera: offset from screen center scales with zoom.
        let off = toWorld(point)
        let target = CGPoint(x: off.x * cam.xScale + cam.position.x,
                             y: off.y * cam.yScale + cam.position.y)

        if let tool = selectedTool, tool.isAvailable(in: state.location) {
            beginBusy()
            if tool == .frisbee {
                // Grown dogs (or mom) fetch — babies never leave mom's side.
                let fetcher = nearestFetcher(toX: target.x) ?? dog
                tools?.throwFrisbee(thrower: dog, fetcher: fetcher, to: target,
                                    groundY: worldGroundY, homeX: dog.position.x) { [weak self] in
                    self?.endBusy()
                }
            } else if tool == .axe {
                chopTree(near: target, dog: dog)
            } else if tool == .plantTree {
                plantSapling(near: target, dog: dog)
            } else if tool == .feed {
                // Adults may share a bite; babies only nibble right beside mom.
                tools?.feed(dog: dog, helpers: adultSlots.map(\.node), at: target) { [weak self] in
                    self?.endBusy()
                }
            } else if tool == .house {
                buildHouse(near: target, dog: dog)
            } else if tool.isGardenTool {
                // Garden scripts walk + dig, so allow a longer busy window.
                beginBusy(timeout: 12)
                let done: () -> Void = { [weak self] in self?.endBusy() }
                switch tool {
                case .farm: garden.farm(dog: dog, at: target.x, onDone: done)
                case .dig: garden.dig(dog: dog, at: target.x, onDone: done)
                case .buryBone: garden.buryBone(dog: dog, at: target.x, onDone: done)
                default: garden.pickFlower(dog: dog, near: target.x, onDone: done)
                }
            } else if tool == .sword {
                // Mom fights the slime while shielding her puppies.
                tools?.perform(tool, dog: dog, near: target, location: state.location,
                               reward: { _ in },
                               onDone: { [weak self] in self?.endBusy() })
            } else {
                tools?.perform(tool, dog: dog, near: target, location: state.location,
                               reward: { [weak self] gems in
                    if gems > 0 {
                        self?.state.addGems(gems)
                        self?.gameDelegate?.gemsDidChange(to: self?.state.gems ?? 0)
                    }
                }, onDone: { [weak self] in
                    self?.endBusy()
                })
            }
            // Tools are one-shot; deselect so taps move the dog again.
            selectedTool = nil
            return
        }

        // Empty paws on a ripe crop / sparkling treasure mound → go get it.
        beginBusy(timeout: 12)
        if garden.collect(dog: dog, at: target.x, onDone: { [weak self] in self?.endBusy() }) {
            return
        }
        endBusy()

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
        // Always walk along the ground line — straight, never crooked, and the
        // body never tilts or spins. Only the x-target matters.
        let destX = point.x
        dog.standUpright()
        dog.face(right: destX >= dog.position.x)
        dog.walk()
        SoundFactory.shared.play(.bark)
        let dist = abs(destX - dog.position.x)
        let speed: CGFloat = 240
        let move = SKAction.moveTo(x: destX, duration: TimeInterval(dist / speed))
        move.timingMode = .easeInEaseOut
        dog.run(.sequence([
            move,
            .run { dog.stopWalking(); dog.standUpright() },
        ]), withKey: "move")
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
        // Puppies grow into house-building adults; mom ages into a smaller elder.
        // Skip animations while napping/building so we never cancel those scripts
        // mid-way and leave isResting / isBuildingHouses stuck.
        growthClock += dt
        if growthClock >= 0.5 {
            let step = growthClock
            growthClock = 0
            if !isResting && !isBuildingHouses {
                let grown = state.ageCompanions(by: step)
                for idx in grown where idx < companions.count {
                    animateGrowth(at: idx)
                }
                if state.ageMom(by: step) {
                    animateMomAging()
                }
            }
        }
        // Day ↔ night flips by itself once a minute.
        dayNightClock += dt
        if dayNightClock >= 60 {
            setNight(!state.isNight)    // also resets dayNightClock
        }
        // Family trails **mom only** (never ambient dogs, never a sibling chain).
        // Babies glue tight; grown adults still stick close behind mom.
        // During danger, babies stay in their hide spots behind mom (protect key).
        if let mom = playerDog, !isResting, !isBuildingHouses,
           mom.action(forKey: "age") == nil {
            let momDir: CGFloat = mom.xScale >= 0 ? 1 : -1
            var babyIndex = 0
            var adultIndex = 0
            for slot in companions {
                let pup = slot.node
                // Busy dogs are left alone.
                if pup.action(forKey: "fetch") != nil { continue }
                if pup.action(forKey: "grow") != nil { continue }
                if pup.action(forKey: "move") != nil { continue }
                if pup.action(forKey: "sleep") != nil { continue }
                if pup.action(forKey: "protect") != nil { continue }
                if pup.action(forKey: "watch") != nil { continue }
                // Let the current trail finish so we don't restart every frame.
                if pup.action(forKey: "trail") != nil { continue }

                if isProtecting, !slot.isAdult {
                    // Keep re-snapping babies behind mom while danger is active.
                    let bi = babyIndex
                    babyIndex += 1
                    let behind = mom.position.x - momDir * (48 + CGFloat(bi) * 28)
                    if abs(pup.position.x - behind) > 20 {
                        pup.position.x += (behind - pup.position.x) * 0.25
                    }
                    continue
                }

                // Always target mom — grown pups still follow, just a step further.
                let spacing: CGFloat
                let followGap: CGFloat
                let trailDur: TimeInterval
                if slot.isAdult {
                    // Keep adults in the pack with mom (not a far loose orbit).
                    spacing = 58 + CGFloat(adultIndex % 3) * 16
                    followGap = 68
                    trailDur = 0.42
                    adultIndex += 1
                } else {
                    spacing = 38 + CGFloat(babyIndex) * 24
                    followGap = 50
                    trailDur = 0.35
                    babyIndex += 1
                }
                let followX = mom.position.x - momDir * spacing
                if abs(pup.position.x - followX) > followGap {
                    pup.face(right: followX >= pup.position.x)
                    pup.walk()
                    let trail = SKAction.moveTo(x: followX, duration: trailDur)
                    trail.timingMode = .easeInEaseOut
                    pup.run(.sequence([
                        trail,
                        .run {
                            pup.stopWalking()
                            pup.standUpright()
                        },
                    ]), withKey: "trail")
                }
            }
        }
        ambient.update(currentTime)

        // Camera trails the player, clamped to the world edges.
        if let dog = playerDog {
            let limit = (Self.worldSize.width - Self.designSize.width) / 2
            let targetX = min(max(dog.position.x, -limit), limit)
            cam.position.x += (targetX - cam.position.x) * 0.08
        }
        // Parallax: far layers lag behind the camera, the foreground runs ahead.
        farLayer.position.x = cam.position.x * Self.farFactor
        midLayer.position.x = cam.position.x * Self.midFactor
        foreLayer.position.x = cam.position.x * Self.foreFactor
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
        if isResting {
            interruptFamilyActivity()
            SoundFactory.shared.play(.bark)
            return
        }
        guard !isBusy, !isBuildingHouses, !isProtecting else { return }
        let step: CGFloat = 120
        var targetX = dog.position.x
        switch event.keyCode {
        case 123: targetX -= step      // left
        case 124: targetX += step      // right
        default: return                // no up/down — the dog stays on the ground
        }
        moveDog(dog, to: CGPoint(x: targetX, y: worldGroundY))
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
