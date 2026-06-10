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
        XCTAssertFalse(state.puppyReady)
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

    func testPuppyArrivesAfterFifteenMinutes() {
        let state = GameState(fileURL: tempFile)
        state.accumulatePlayTime(14 * 60)
        XCTAssertFalse(state.puppyReady)
        state.accumulatePlayTime(61)
        XCTAssertTrue(state.puppyReady)

        state.markPuppyBorn()
        XCTAssertFalse(state.puppyReady, "birth scene plays only once")

        let reloaded = GameState(fileURL: tempFile)
        XCTAssertTrue(reloaded.puppyBorn, "puppy survives relaunch")
        XCTAssertGreaterThan(reloaded.totalPlaySeconds, 14 * 60, "play time persists")
    }

    func testCorruptSaveFileStartsFresh() throws {
        try FileManager.default.createDirectory(
            at: tempFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: tempFile)
        let state = GameState(fileURL: tempFile)
        XCTAssertFalse(state.hasChosenDog)
    }
}
