import SwiftUI
import SpriteKit

/// Bridges SpriteKit world events into SwiftUI state for the HUD.
@MainActor
@Observable
final class GameBridge: NSObject, GameSceneDelegate {
    var gems: Int
    var puppyJustBorn = false

    init(gems: Int) { self.gems = gems }

    func gemsDidChange(to total: Int) { gems = total }
    func puppyWasBorn() {
        puppyJustBorn = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            self?.puppyJustBorn = false
        }
    }
}

struct GameContainerView: View {
    @Bindable var state: GameState
    @State private var bridge: GameBridge
    @State private var scene: GameScene
    @State private var showOutfits = false

    init(state: GameState) {
        self.state = state
        let b = GameBridge(gems: state.gems)
        let s = GameScene(state: state)
        s.gameDelegate = b
        _bridge = State(initialValue: b)
        _scene = State(initialValue: s)
    }

    var body: some View {
        #if DEBUG
        if ProcessInfo.processInfo.environment["DOGWORLD_PREVIEW"] == "1" {
            SpriteView(scene: {
                let s = DogPreviewScene(size: CGSize(width: 1280, height: 760))
                s.scaleMode = .aspectFit
                return s
            }())
            .ignoresSafeArea()
        } else {
            gameBody
        }
        #else
        gameBody
        #endif
    }

    private var gameBody: some View {
        ZStack {
            SpriteView(scene: scene, preferredFramesPerSecond: 60)
                .ignoresSafeArea()

            // Transparent tap catcher between the scene and the HUD. SwiftUI
            // delivers taps here reliably (SKScene.mouseDown does not fire
            // through SpriteView), and HUD bars above consume their own taps
            // while the empty middle passes through to this layer.
            GeometryReader { geo in
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture(coordinateSpace: .local).onEnded { value in
                            let p = scene.designPoint(fromViewPoint: value.location, viewSize: geo.size)
                            scene.handleTap(atDesign: p)
                        })
            }
            .ignoresSafeArea()

            HUDView(
                state: state, bridge: bridge,
                onLocation: { scene.changeLocation($0) },
                onNight: { scene.setNight($0) },
                onTool: { scene.selectTool($0) },
                onOutfits: { showOutfits = true },
                onChangeDog: { state.resetDogChoice() },
                onBirthPuppy: { scene.birthPuppy() })

            if bridge.puppyJustBorn {
                PuppyBanner()
            }
        }
        .sheet(isPresented: $showOutfits) {
            OutfitPickerView(state: state) { outfit in
                state.setOutfit(outfit)
                scene.reloadDog()
            }
        }
    }
}

private struct PuppyBanner: View {
    var body: some View {
        VStack {
            Text("🎉 小狗狗出生啦！🐶")
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .padding(.horizontal, 28).padding(.vertical, 16)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.pink, lineWidth: 3))
                .shadow(radius: 8)
                .padding(.top, 60)
            Spacer()
        }
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}
