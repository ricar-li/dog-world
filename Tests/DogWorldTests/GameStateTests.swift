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

    func testCorruptSaveFileStartsFresh() throws {
        try FileManager.default.createDirectory(
            at: tempFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: tempFile)
        let state = GameState(fileURL: tempFile)
        XCTAssertFalse(state.hasChosenDog)
    }
}
