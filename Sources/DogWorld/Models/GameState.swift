import Foundation
import Observation

/// Everything the game remembers between launches, saved as JSON in
/// Application Support. Mutations save immediately (tiny file).
@MainActor
@Observable
final class GameState {
    static let maxPuppies = 12

    private(set) var breedID: String?
    var dogName: String = ""
    var outfitID: String?
    private(set) var gems: Int = 0
    private(set) var totalPlaySeconds: TimeInterval = 0
    private(set) var puppyCount: Int = 0
    var location: Location = .meadow
    var isNight: Bool = false

    private let fileURL: URL

    var breed: Breed? { breedID.flatMap(Breed.named) }
    var outfit: Outfit? { outfitID.flatMap(Outfit.named) }
    var hasChosenDog: Bool { breed != nil && !dogName.isEmpty }

    var canBirthPuppy: Bool { puppyCount < Self.maxPuppies }

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("DogWorld", isDirectory: true)
                .appendingPathComponent("save.json")
        load()
    }

    func chooseDog(breed: Breed, name: String) {
        breedID = breed.id
        dogName = name
        save()
    }

    func resetDogChoice() {
        breedID = nil
        save()
    }

    func setOutfit(_ outfit: Outfit?) {
        outfitID = outfit?.id
        save()
    }

    func addGems(_ count: Int) {
        gems += count
        save()
    }

    /// Called by the scene clock roughly once per second.
    func accumulatePlayTime(_ seconds: TimeInterval) {
        totalPlaySeconds += seconds
        // Persist progress at a gentle pace; exact seconds aren't precious.
        if Int(totalPlaySeconds) % 10 == 0 { save() }
    }

    /// One more puppy joins the litter (button-driven, capped).
    func addPuppy() {
        guard canBirthPuppy else { return }
        puppyCount += 1
        save()
    }

    // MARK: - Persistence

    private struct Snapshot: Codable {
        var breedID: String?
        var dogName: String
        var outfitID: String?
        var gems: Int
        var totalPlaySeconds: TimeInterval
        var puppyCount: Int?
        var location: Location
        var isNight: Bool
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        breedID = snap.breedID
        dogName = snap.dogName
        outfitID = snap.outfitID
        gems = snap.gems
        totalPlaySeconds = snap.totalPlaySeconds
        puppyCount = snap.puppyCount ?? 0
        location = snap.location
        isNight = snap.isNight
    }

    func save() {
        let snap = Snapshot(
            breedID: breedID, dogName: dogName, outfitID: outfitID, gems: gems,
            totalPlaySeconds: totalPlaySeconds, puppyCount: puppyCount,
            location: location, isNight: isNight)
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(snap).write(to: fileURL, options: .atomic)
        } catch {
            // Saving is best-effort; never interrupt a kid's game over it.
        }
    }
}
