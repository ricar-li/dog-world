import SwiftUI

struct ContentView: View {
    @Bindable var state: GameState

    var body: some View {
        if state.hasChosenDog {
            GameContainerView(state: state)
        } else {
            BreedPickerView(state: state)
        }
    }
}
