import XCTest
@testable import DogWorld

@MainActor
final class GameStateTests: XCTestCase {
    private var tempFile: URL!

    override func setUp() {
        super.setUp()
        tempFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("dogworld-tests-\(UUID().uuidString)")
            .appendingPathComponent("save.json")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempFile.deletingLastPathComponent())
        super.tearDown()
    }

    func testFreshStateNeedsDogChoice() {
        let state = GameState(fileURL: tempFile)
        XCTAssertFalse(state.hasChosenDog)
        XCTAssertEqual(state.gems, 0)
        XCTAssertTrue(state.canBirthPuppy)
    }

    func testSaveAndReloadRoundTrip() {
        let state = GameState(fileURL: tempFile)
        state.chooseDog(breed: Breed.named("shiba")!, name: "豆豆")
        state.setOutfit(Outfit.named("scarf"))
        state.addGems(7)
        state.location = .beach
        state.isNight = true
        state.save()

        let reloaded = GameState(fileURL: tempFile)
        XCTAssertEqual(reloaded.breed?.id, "shiba")
        XCTAssertEqual(reloaded.dogName, "豆豆")
        XCTAssertEqual(reloaded.outfit?.id, "scarf")
        XCTAssertEqual(reloaded.gems, 7)
        XCTAssertEqual(reloaded.location, .beach)
        XCTAssertTrue(reloaded.isNight)
    }

    func testPuppyButtonBirthsUpToTwelve() {
        let state = GameState(fileURL: tempFile)
        XCTAssertTrue(state.canBirthPuppy)
        for expected in 1...GameState.maxPuppies {
            state.addPuppy()
            XCTAssertEqual(state.puppyCount, expected)
        }
        XCTAssertFalse(state.canBirthPuppy)
        state.addPuppy()
        XCTAssertEqual(state.puppyCount, GameState.maxPuppies, "capped at max")

        let reloaded = GameState(fileURL: tempFile)
        XCTAssertEqual(reloaded.puppyCount, GameState.maxPuppies, "litter survives relaunch")
    }

    func testPuppiesGrowIntoAdultsAndRaiseHouseCapacity() {
        let state = GameState(fileURL: tempFile)
        XCTAssertEqual(state.houseCapacity, 1, "hero alone can build one house")
        state.addPuppy()
        state.addPuppy()
        XCTAssertEqual(state.babyCompanionCount, 2)
        XCTAssertEqual(state.adultCompanionCount, 0)
        XCTAssertEqual(state.houseCapacity, 1)

        // Half the grow time — still babies.
        let half = GameState.growUpSeconds / 2
        XCTAssertTrue(state.ageCompanions(by: half).isEmpty)
        XCTAssertEqual(state.babyCompanionCount, 2)

        // Cross the threshold — both grow (same age cohort).
        let grown = state.ageCompanions(by: half + 1)
        XCTAssertEqual(grown.count, 2)
        XCTAssertEqual(state.adultCompanionCount, 2)
        XCTAssertEqual(state.babyCompanionCount, 0)
        XCTAssertEqual(state.houseCapacity, 3, "1 hero + 2 adults")

        let reloaded = GameState(fileURL: tempFile)
        XCTAssertEqual(reloaded.adultCompanionCount, 2, "adults survive relaunch")
        XCTAssertEqual(reloaded.houseCapacity, 3)
    }

    func testGrowOldestPuppyButton() {
        let state = GameState(fileURL: tempFile)
        state.addPuppy()
        state.addPuppy()
        XCTAssertEqual(state.growOldestPuppy(), 0)
        XCTAssertEqual(state.adultCompanionCount, 1)
        XCTAssertEqual(state.babyCompanionCount, 1)
        XCTAssertEqual(state.houseCapacity, 2)
    }

    func testMomAgesIntoElderAndPersists() {
        let state = GameState(fileURL: tempFile)
        state.chooseDog(breed: Breed.named("toy-poodle")!, name: "灰灰")
        XCTAssertTrue(state.canAgeMom)
        XCTAssertFalse(state.isMomElder)

        // Half the age time — still young.
        let half = GameState.momAgeSeconds / 2
        XCTAssertFalse(state.ageMom(by: half))
        XCTAssertFalse(state.isMomElder)

        // Cross the threshold — mom becomes elder (scene will shrink her).
        XCTAssertTrue(state.ageMom(by: half + 1))
        XCTAssertTrue(state.isMomElder)
        XCTAssertFalse(state.canAgeMom)
        XCTAssertFalse(state.ageMom(by: 10), "already elder")

        let reloaded = GameState(fileURL: tempFile)
        XCTAssertTrue(reloaded.isMomElder, "elder status survives relaunch")
        XCTAssertFalse(reloaded.canAgeMom)
    }

    func testMakeMomElderButton() {
        let state = GameState(fileURL: tempFile)
        state.chooseDog(breed: Breed.named("shiba")!, name: "豆豆")
        XCTAssertTrue(state.makeMomElder())
        XCTAssertTrue(state.isMomElder)
        XCTAssertFalse(state.makeMomElder(), "idempotent")
    }

    func testGrownPuppiesRemainCompanionsWithElderMom() {
        let state = GameState(fileURL: tempFile)
        state.chooseDog(breed: Breed.named("shiba")!, name: "豆豆")
        state.addPuppy()
        state.addPuppy()
        _ = state.growOldestPuppy()
        _ = state.growOldestPuppy()
        XCTAssertEqual(state.adultCompanionCount, 2)
        XCTAssertTrue(state.makeMomElder())
        // Grown litter stays in the pack (still follow mom in the scene).
        XCTAssertEqual(state.puppyCount, 2)
        XCTAssertEqual(state.adultCompanionCount, 2)
        XCTAssertTrue(state.isMomElder)
    }

    func testLegacyPuppyCountMigratesToCompanions() throws {
        // Write an old-format save that only had puppyCount.
        struct Legacy: Codable {
            var breedID: String?
            var dogName: String
            var outfitID: String?
            var gems: Int
            var totalPlaySeconds: TimeInterval
            var puppyCount: Int?
            var location: Location
            var isNight: Bool
        }
        try FileManager.default.createDirectory(
            at: tempFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        let legacy = Legacy(
            breedID: "shiba", dogName: "豆豆", outfitID: nil, gems: 0,
            totalPlaySeconds: 0, puppyCount: 3, location: .meadow, isNight: false)
        try JSONEncoder().encode(legacy).write(to: tempFile)

        let state = GameState(fileURL: tempFile)
        XCTAssertEqual(state.puppyCount, 3)
        XCTAssertEqual(state.babyCompanionCount, 3)
        XCTAssertEqual(state.adultCompanionCount, 0)
    }

    func testCorruptSaveFileStartsFresh() throws {
        try FileManager.default.createDirectory(
            at: tempFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: tempFile)
        let state = GameState(fileURL: tempFile)
        XCTAssertFalse(state.hasChosenDog)
    }
    func testEveryFifthFlowerMakesABouquetAndPersists() {
        let state = GameState(fileURL: tempFile)
        let bouquets = (1...10).map { _ in state.pickFlower() }
        XCTAssertEqual(bouquets, [false, false, false, false, true,
                                  false, false, false, false, true])
        XCTAssertEqual(GameState(fileURL: tempFile).flowersPicked, 10)
        state.resetAll()
        XCTAssertEqual(state.flowersPicked, 0)
    }

    func testV1SaveWithoutFlowersStillLoads() throws {
        // The kid's real iPad save from v1.0 (no flowersPicked field).
        let v1 = #"{"isNight":false,"heroAgeSeconds":60,"dogName":"比格","gems":0,"companions":[{"ageSeconds":40,"isAdult":true}],"location":"home","totalPlaySeconds":121,"isMomElder":false,"breedID":"beagle","puppyCount":1}"#
        try FileManager.default.createDirectory(at: tempFile.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data(v1.utf8).write(to: tempFile)
        let state = GameState(fileURL: tempFile)
        XCTAssertEqual(state.dogName, "比格")
        XCTAssertEqual(state.puppyCount, 1)
        XCTAssertEqual(state.flowersPicked, 0)
    }
}
