import Foundation

enum Location: String, CaseIterable, Identifiable, Codable, Sendable {
    case home
    case meadow
    case village
    case beach
    case underseaTemple

    var id: String { rawValue }

    var name: String {
        switch self {
        case .home: "家里"
        case .meadow: "草地"
        case .village: "村庄"
        case .beach: "沙滩"
        case .underseaTemple: "海底神殿"
        }
    }

    /// SF Symbol for the HUD location button.
    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .meadow: "leaf.fill"
        case .village: "building.2.fill"
        case .beach: "beach.umbrella.fill"
        case .underseaTemple: "water.waves"
        }
    }

    /// Underwater scenes change movement feel and add the bubble helmet.
    var isUnderwater: Bool { self == .underseaTemple }

    /// Trees the axe can chop exist outdoors on land.
    var hasTrees: Bool {
        switch self {
        case .meadow, .village, .beach: true
        case .home, .underseaTemple: false
        }
    }

    /// Rocks the pickaxe can mine.
    var hasRocks: Bool {
        switch self {
        case .meadow, .village, .beach, .underseaTemple: true
        case .home: false
        }
    }

    /// Soft soil for vegetable plots.
    var hasFarmland: Bool { self == .meadow || self == .village }

    /// Anywhere but the wooden floor at home can be dug.
    var hasDiggableGround: Bool { self != .home }

    /// Wild flowers to pick grow on land outdoors.
    var hasWildFlowers: Bool {
        switch self {
        case .meadow, .village, .beach: true
        case .home, .underseaTemple: false
        }
    }
}
