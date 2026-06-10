import SwiftUI
import SpriteKit

struct GameContainerView: View {
    @Bindable var state: GameState

    var body: some View {
        #if DEBUG
        if ProcessInfo.processInfo.environment["DOGWORLD_PREVIEW"] == "1" {
            SpriteView(scene: previewScene)
                .ignoresSafeArea()
        } else {
            gameBody
        }
        #else
        gameBody
        #endif
    }

    private var gameBody: some View {
        Text("🐶 \(state.dogName)")
            .font(.largeTitle)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    #if DEBUG
    private var previewScene: SKScene {
        let scene = DogPreviewScene(size: CGSize(width: 1280, height: 760))
        scene.scaleMode = .aspectFit
        return scene
    }
    #endif
}
