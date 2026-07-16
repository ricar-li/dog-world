import XCTest
@testable import DogWorld

final class CatalogTests: XCTestCase {
    func testTenUniqueBreeds() {
        XCTAssertEqual(Breed.all.count, 10)
        XCTAssertEqual(Set(Breed.all.map(\.id)).count, 10)
        XCTAssertEqual(Set(Breed.all.map(\.name)).count, 10)
    }

    func testBreedLookup() {
        XCTAssertEqual(Breed.named("corgi")?.name, "柯基")
        XCTAssertNil(Breed.named("cat"))
    }

    func testRequestedBreedsPresent() {
        let ids = Set(Breed.all.map(\.id))
        for required in ["toy-poodle", "shiba", "border-collie", "corgi"] {
            XCTAssertTrue(ids.contains(required), "missing \(required)")
        }
    }

    func testSixUniqueOutfits() {
        XCTAssertEqual(Outfit.all.count, 6)
        XCTAssertEqual(Set(Outfit.all.map(\.id)).count, 6)
    }

    func testFiveLocations() {
        XCTAssertEqual(Location.allCases.count, 5)
        XCTAssertTrue(Location.underseaTemple.isUnderwater)
        XCTAssertFalse(Location.home.hasTrees, "no chopping trees in the living room")
        XCTAssertTrue(Location.underseaTemple.hasRocks, "temple ruins are minable")
    }

    func testCorgiSilhouetteIsCorgi() {
        let corgi = Breed.named("corgi")!
        XCTAssertLessThan(corgi.body.legLength, 0.7, "corgi legs must be short")
        XCTAssertGreaterThan(corgi.body.bodyLength, 1.1, "corgi body must be long")
        XCTAssertEqual(corgi.body.tailType, .stub)
    }

    func testTeddySilhouetteIsClassicCurlyPoodle() {
        let teddy = Breed.named("toy-poodle")!
        XCTAssertEqual(teddy.name, "灰泰迪")
        XCTAssertEqual(teddy.body.furStyle, .curly)
        XCTAssertEqual(teddy.body.tailType, .pompom)
        XCTAssertEqual(teddy.body.earType, .floppy)
        XCTAssertEqual(teddy.body.markings, .none)
        XCTAssertLessThan(teddy.body.headSize, 1.05, "classic teddy head is proportional")
        XCTAssertGreaterThan(teddy.body.snoutLength, 0.6, "classic teddy has a visible muzzle")
        XCTAssertLessThan(teddy.body.bodyBulk, 0.95, "classic teddy is lightly built")
    }
}
