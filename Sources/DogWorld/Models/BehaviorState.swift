import Foundation

/// What the player dog is currently doing. Pure logic so it unit-tests
/// without SpriteKit; GameScene drives transitions through `canStart`.
enum BehaviorState: String, Sendable {
    case idle
    case walking
    case chopping
    case mining
    case fighting
    case fetching
    case potty

    /// Busy behaviors play out a scripted animation and must finish before
    /// a new one starts; idle/walking can be interrupted by anything.
    var isInterruptible: Bool {
        switch self {
        case .idle, .walking: true
        case .chopping, .mining, .fighting, .fetching, .potty: false
        }
    }

    func canStart(_ next: BehaviorState) -> Bool {
        isInterruptible || next == .idle
    }
}

/// Tools shown in the HUD toolbar, mapped to the behavior they trigger.
enum Tool: String, CaseIterable, Identifiable, Sendable {
    case axe
    case sword
    case pickaxe
    case frisbee
    case potty

    var id: String { rawValue }

    var name: String {
        switch self {
        case .axe: "斧头"
        case .sword: "宝剑"
        case .pickaxe: "镐子"
        case .frisbee: "飞盘"
        case .potty: "上厕所"
        }
    }

    var behavior: BehaviorState {
        switch self {
        case .axe: .chopping
        case .sword: .fighting
        case .pickaxe: .mining
        case .frisbee: .fetching
        case .potty: .potty
        }
    }

    /// Whether the tool works in the given location.
    func isAvailable(in location: Location) -> Bool {
        switch self {
        case .axe: location.hasTrees
        case .pickaxe: location.hasRocks
        case .sword, .frisbee, .potty: true
        }
    }
}
