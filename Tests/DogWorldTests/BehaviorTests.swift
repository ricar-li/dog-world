import XCTest
@testable import DogWorld

final class BehaviorTests: XCTestCase {
    func testBusyBehaviorsCannotBeInterruptedExceptByIdle() {
        for busy: BehaviorState in [.chopping, .mining, .fighting, .fetching, .potty] {
            XCTAssertFalse(busy.canStart(.walking), "\(busy) must finish first")
            XCTAssertTrue(busy.canStart(.idle), "\(busy) must be able to finish")
        }
    }

    func testIdleAndWalkingAcceptAnything() {
        for next: BehaviorState in [.walking, .chopping, .mining, .fighting, .fetching, .potty] {
            XCTAssertTrue(BehaviorState.idle.canStart(next))
            XCTAssertTrue(BehaviorState.walking.canStart(next))
        }
    }

    func testEveryToolMapsToABusyBehavior() {
        for tool in Tool.allCases {
            XCTAssertFalse(tool.behavior.isInterruptible)
        }
    }

    func testToolAvailabilityFollowsLocation() {
        XCTAssertFalse(Tool.axe.isAvailable(in: .home))
        XCTAssertFalse(Tool.axe.isAvailable(in: .underseaTemple))
        XCTAssertTrue(Tool.axe.isAvailable(in: .meadow))
        XCTAssertFalse(Tool.pickaxe.isAvailable(in: .home))
        XCTAssertTrue(Tool.pickaxe.isAvailable(in: .underseaTemple))
        for location in Location.allCases {
            XCTAssertTrue(Tool.frisbee.isAvailable(in: location))
            XCTAssertTrue(Tool.potty.isAvailable(in: location))
        }
    }
    func testGardenToolsFollowLocation() {
        XCTAssertTrue(Tool.farm.isAvailable(in: .meadow))
        XCTAssertFalse(Tool.farm.isAvailable(in: .beach))
        XCTAssertFalse(Tool.dig.isAvailable(in: .home))
        XCTAssertTrue(Tool.dig.isAvailable(in: .underseaTemple))
        XCTAssertTrue(Tool.buryBone.isAvailable(in: .beach))
        XCTAssertTrue(Tool.pickFlower.isAvailable(in: .village))
        XCTAssertFalse(Tool.pickFlower.isAvailable(in: .underseaTemple))
        XCTAssertEqual(Tool.allCases.filter(\.isGardenTool).count, 4)
        for tool in Tool.allCases { XCTAssertFalse(tool.hint.isEmpty) }
    }
}
