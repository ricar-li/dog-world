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
    case farming
    case digging
    case burying
    case picking

    /// Busy behaviors play out a scripted animation and must finish before
    /// a new one starts; idle/walking can be interrupted by anything.
    var isInterruptible: Bool {
        switch self {
        case .idle, .walking: true
        case .chopping, .mining, .fighting, .fetching, .potty, .building, .planting, .eating,
             .farming, .digging, .burying, .picking: false
        }
    }

    func canStart(_ next: BehaviorState) -> Bool {
        isInterruptible || next == .idle
    }
}

/// Tools shown in the HUD toolbar, mapped to the behavior they trigger.
enum Tool: String, CaseIterable, Identifiable, Sendable {
    // Garden tools (v2) lead the toolbar so kids find the new play first.
    case farm
    case dig
    case buryBone
    case pickFlower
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
        case .farm: "种地"
        case .dig: "挖洞"
        case .buryBone: "埋骨头"
        case .pickFlower: "摘花"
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
        case .farm: .farming
        case .dig: .digging
        case .buryBone: .burying
        case .pickFlower: .picking
        }
    }

    /// Whether the tool works in the given location.
    func isAvailable(in location: Location) -> Bool {
        switch self {
        case .axe, .plantTree: location.hasTrees
        case .pickaxe: location.hasRocks
        case .sword, .frisbee, .feed, .potty, .house: true
        case .farm: location.hasFarmland
        case .dig, .buryBone: location.hasDiggableGround
        case .pickFlower: location.hasWildFlowers
        }
    }

    /// Garden tools get their own group in the toolbar.
    var isGardenTool: Bool {
        switch self {
        case .farm, .dig, .buryBone, .pickFlower: true
        default: false
        }
    }

    /// One-line kid hint shown while the tool is armed.
    var hint: String {
        switch self {
        case .farm: "点草地开一块菜地，菜熟了点它收菜"
        case .dig: "点地面挖个洞，埋过骨头的小土包也能挖开"
        case .buryBone: "点地面，狗狗叼着骨头去埋起来"
        case .pickFlower: "点花附近，狗狗去摘一朵叼回来"
        case .axe: "点一棵树砍树"
        case .sword: "点地面打史莱姆"
        case .pickaxe: "点地面挖宝石"
        case .frisbee: "点远处扔飞盘"
        case .plantTree: "点地面种一棵树"
        case .feed: "点地面撒狗粮"
        case .potty: "点地面上厕所"
        case .house: "点地面盖狗窝"
        }
    }
}
