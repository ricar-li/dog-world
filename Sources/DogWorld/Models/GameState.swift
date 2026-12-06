import Foundation
import Observation

/// One family dog beyond the player hero: starts as a puppy and can grow up.
struct CompanionRecord: Codable, Hashable, Sendable {
    /// Accumulated play-seconds since birth (only advances while the game runs).
    var ageSeconds: TimeInterval
    var isAdult: Bool

    static func newborn() -> CompanionRecord {
        CompanionRecord(ageSeconds: 0, isAdult: false)
    }
}

/// Everything the game remembers between launches, saved as JSON in
/// Application Support. Mutations save immediately (tiny file).
@MainActor
@Observable
final class GameState {
    static let maxPuppies = 12
    /// Real play time before a puppy grows into an adult who can build houses.
    static let growUpSeconds: TimeInterval = 40
    /// Real play time before the hero mom becomes an elder (a bit smaller).
    static let momAgeSeconds: TimeInterval = 70
    /// One house for the hero + one per adult, hard-capped for readability.
    static let maxHousesPerLocation = 6

    private(set) var breedID: String?
    var dogName: String = ""
    var outfitID: String?
    private(set) var gems: Int = 0
    /// Flowers picked so far; every `flowersPerBouquet` makes a bouquet.
    private(set) var flowersPicked: Int = 0
    static let flowersPerBouquet = 5
    private(set) var totalPlaySeconds: TimeInterval = 0
    /// Accumulated play-seconds toward mom becoming an elder.
    private(set) var heroAgeSeconds: TimeInterval = 0
    /// Elder moms shrink a little and keep the grown litter following them.
    private(set) var isMomElder: Bool = false
    /// Family pack: puppies + adults (excludes the player hero).
    private(set) var companions: [CompanionRecord] = []
    var location: Location = .meadow
    var isNight: Bool = false

    private let fileURL: URL

    var breed: Breed? { breedID.flatMap(Breed.named) }
    var outfit: Outfit? { outfitID.flatMap(Outfit.named) }
    var hasChosenDog: Bool { breed != nil && !dogName.isEmpty }

    /// Total family size (puppies + adults). Kept as the birth-cap counter.
    var puppyCount: Int { companions.count }
    var adultCompanionCount: Int { companions.filter(\.isAdult).count }
    var babyCompanionCount: Int { companions.filter { !$0.isAdult }.count }

    var canBirthPuppy: Bool { companions.count < Self.maxPuppies }
    var canAgeMom: Bool { hasChosenDog && !isMomElder }

    /// How many dog houses this location may hold (grows as puppies mature).
    var houseCapacity: Int {
        min(1 + adultCompanionCount, Self.maxHousesPerLocation)
    }

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("DogWorld", isDirectory: true)
                .appendingPathComponent("save.json")
        load()
    }

    /// Non-persisted banner for the next time the game world appears
    /// (e.g. after 换狗: 「小狗还在哦」). Consumed by `GameContainerView`.
    private(set) var pendingToast: String?

    func chooseDog(breed: Breed, name: String) {
        breedID = breed.id
        dogName = name
        save()
    }

    /// Clears breed + name so the breed picker returns, but **keeps** the
    /// litter, gems, outfit, location, and day/night. Call only after a UI
    /// confirm. If puppies exist, queues toast 「小狗还在哦」 for when play resumes.
    func resetDogChoice() {
        let hadLitter = !companions.isEmpty
        breedID = nil
        dogName = ""
        if hadLitter {
            pendingToast = "🐶 小狗还在哦"
        }
        save()
    }

    /// Returns and clears any pending toast for the HUD to display.
    @discardableResult
    func consumePendingToast() -> String? {
        let msg = pendingToast
        pendingToast = nil
        return msg
    }

    /// "重新开始": wipe everything and return to the breed picker for a
    /// fresh start (dog, name, outfit, gems, puppies, location, day/night).
    func resetAll() {
        breedID = nil
        dogName = ""
        outfitID = nil
        gems = 0
        flowersPicked = 0
        totalPlaySeconds = 0
        heroAgeSeconds = 0
        isMomElder = false
        companions = []
        location = .meadow
        isNight = false
        save()
    }

    func setOutfit(_ outfit: Outfit?) {
        outfitID = outfit?.id
        save()
    }

    /// Counts one picked flower. Returns true when it completes a bouquet.
    @discardableResult
    func pickFlower() -> Bool {
        flowersPicked += 1
        save()
        return flowersPicked % Self.flowersPerBouquet == 0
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
        companions.append(.newborn())
        save()
    }

    /// Ages every puppy by `seconds` of play time. Returns indices that
    /// just crossed the grow-up threshold (for celebration animations).
    @discardableResult
    func ageCompanions(by seconds: TimeInterval) -> [Int] {
        guard seconds > 0, !companions.isEmpty else { return [] }
        var grown: [Int] = []
        for i in companions.indices where !companions[i].isAdult {
            companions[i].ageSeconds += seconds
            if companions[i].ageSeconds >= Self.growUpSeconds {
                companions[i].isAdult = true
                companions[i].ageSeconds = Self.growUpSeconds
                grown.append(i)
            }
        }
        if !grown.isEmpty { save() }
        return grown
    }

    /// Force-grow the oldest puppy (HUD shortcut / testing). Returns its index.
    @discardableResult
    func growOldestPuppy() -> Int? {
        guard let i = companions.firstIndex(where: { !$0.isAdult }) else { return nil }
        companions[i].isAdult = true
        companions[i].ageSeconds = Self.growUpSeconds
        save()
        return i
    }

    /// Ages the hero mom by `seconds` of play time. Returns true if she just
    /// crossed the elder threshold (for the shrink animation).
    @discardableResult
    func ageMom(by seconds: TimeInterval) -> Bool {
        guard canAgeMom, seconds > 0 else { return false }
        let bucketBefore = Int(heroAgeSeconds / 10)
        heroAgeSeconds += seconds
        if heroAgeSeconds >= Self.momAgeSeconds {
            isMomElder = true
            heroAgeSeconds = Self.momAgeSeconds
            save()
            return true
        }
        // Persist progress every ~10s so a relaunch doesn't reset the clock.
        if Int(heroAgeSeconds / 10) != bucketBefore { save() }
        return false
    }

    /// Force-age the hero mom (HUD "变老" button).
    @discardableResult
    func makeMomElder() -> Bool {
        guard canAgeMom else { return false }
        isMomElder = true
        heroAgeSeconds = Self.momAgeSeconds
        save()
        return true
    }

    // MARK: - Persistence

    private struct Snapshot: Codable {
        var breedID: String?
        var dogName: String
        var outfitID: String?
        var gems: Int
        var flowersPicked: Int?
        var totalPlaySeconds: TimeInterval
        var heroAgeSeconds: TimeInterval?
        var isMomElder: Bool?
        /// Legacy field (pre-growth). Migrated into `companions` on load.
        var puppyCount: Int?
        var companions: [CompanionRecord]?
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
        flowersPicked = snap.flowersPicked ?? 0
        totalPlaySeconds = snap.totalPlaySeconds
        heroAgeSeconds = snap.heroAgeSeconds ?? 0
        isMomElder = snap.isMomElder ?? false
        if isMomElder { heroAgeSeconds = max(heroAgeSeconds, Self.momAgeSeconds) }
        if let list = snap.companions {
            companions = list
        } else {
            // Old saves only had a litter size — spawn them all as puppies.
            let n = min(snap.puppyCount ?? 0, Self.maxPuppies)
            companions = (0..<n).map { _ in .newborn() }
        }
        location = snap.location
        isNight = snap.isNight
    }

    func save() {
        let snap = Snapshot(
            breedID: breedID, dogName: dogName, outfitID: outfitID, gems: gems,
            flowersPicked: flowersPicked,
            totalPlaySeconds: totalPlaySeconds,
            heroAgeSeconds: heroAgeSeconds,
            isMomElder: isMomElder,
            puppyCount: companions.count,
            companions: companions,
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
