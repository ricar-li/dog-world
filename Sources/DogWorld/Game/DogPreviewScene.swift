import SpriteKit

#if DEBUG
/// Debug-only: lays out every breed in a grid so we can eyeball the art.
/// Activated by setting `DOGWORLD_PREVIEW=1` in the environment.
final class DogPreviewScene: SKScene {
    override func didMove(to view: SKView) {
        backgroundColor = SKColor(red: 0.55, green: 0.78, blue: 0.92, alpha: 1)
        let cols = 5
        let cellW = size.width / CGFloat(cols)
        let cellH = size.height / 2
        for (i, breed) in Breed.all.enumerated() {
            let dog = DogNode(breed: breed)
            dog.setName(breed.name)
            let col = i % cols, row = i / cols
            dog.position = CGPoint(
                x: cellW * (CGFloat(col) + 0.5),
                y: size.height - cellH * (CGFloat(row) + 0.5) + 20)
            dog.setScale(0.92 * breed.scale)
            if i % 3 == 1 { dog.walk() }
            if i % 3 == 2 { dog.setOutfit(Outfit.all[i % Outfit.all.count]) }
            addChild(dog)
        }
    }
}
#endif
