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
    case building
    case planting
    case eating

    /// Busy behaviors play out a scripted animation and must finish before
    /// a new one starts; idle/walking can be interrupted by anything.
    var isInterruptible: Bool {
        switch self {
        case .idle, .walking: true
        case .chopping, .mining, .fighting, .fetching, .potty, .building, .planting, .eating: false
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
    case plantTree
    case feed
    case potty
    case house

    var id: String { rawValue }

    var name: String {
        switch self {
        case .axe: "斧头"
        case .sword: "宝剑"
        case .pickaxe: "镐子"
        case .frisbee: "飞盘"
        case .plantTree: "种树"
        case .feed: "吃饭"
        case .potty: "上厕所"
        case .house: "盖房子"
        }
    }

    var behavior: BehaviorState {
        switch self {
        case .axe: .chopping
        case .sword: .fighting
        case .pickaxe: .mining
        case .frisbee: .fetching
        case .plantTree: .planting
        case .feed: .eating
        case .potty: .potty
        case .house: .building
        }
    }

    /// Whether the tool works in the given location.
    func isAvailable(in location: Location) -> Bool {
        switch self {
        case .axe, .plantTree: location.hasTrees
        case .pickaxe: location.hasRocks
        case .sword, .frisbee, .feed, .potty, .house: true
        }
    }
}
