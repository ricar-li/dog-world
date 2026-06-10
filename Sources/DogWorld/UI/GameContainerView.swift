import SwiftUI

// Placeholder; replaced by the SpriteKit container as the game lands.
struct GameContainerView: View {
    @Bindable var state: GameState

    var body: some View {
        Text("🐶 \(state.dogName)")
            .font(.largeTitle)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
