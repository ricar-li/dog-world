import SwiftUI
import SpriteKit

/// Bridges SpriteKit world events into SwiftUI state for the HUD.
@MainActor
@Observable
final class GameBridge: NSObject, GameSceneDelegate {
    var gems: Int
    var puppyJustBorn = false
    var companionJustGrew = false
    var momJustAged = false
    /// Short kid-facing banner text (e.g. 「小狗还在哦」).
    var toastText: String?
    private var toastClearTask: Task<Void, Never>?

    init(gems: Int) { self.gems = gems }

    func gemsDidChange(to total: Int) { gems = total }
    func puppyWasBorn() {
        puppyJustBorn = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            self?.puppyJustBorn = false
        }
    }
    func companionGrewUp() {
        companionJustGrew = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            self?.companionJustGrew = false
        }
    }
    func momBecameElder() {
        momJustAged = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            self?.momJustAged = false
        }
    }

    func showToast(_ text: String, seconds: TimeInterval = 3.5) {
        toastClearTask?.cancel()
        toastText = text
        toastClearTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            toastText = nil
            toastClearTask = nil
        }
    }
}

struct GameContainerView: View {
    @Bindable var state: GameState
    @State private var bridge: GameBridge
    @State private var scene: GameScene
    @State private var showOutfits = false
    @State private var showRestartConfirm = false
    @State private var showChangeDogConfirm = false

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
                onChangeDog: { showChangeDogConfirm = true },
                onBirthPuppy: { scene.birthPuppy() },
                onGrowPuppy: { scene.growOldestPuppy() },
                onAgeMom: { scene.ageMomNow() },
                onRestart: { showRestartConfirm = true })

            if bridge.puppyJustBorn {
                ToastBanner(text: "🎉 小狗狗出生啦！🐶", tint: .pink)
            }
            if bridge.companionJustGrew {
                ToastBanner(text: "🌟 长大啦！还能一起盖狗窝 🏠", tint: .orange)
            }
            if bridge.momJustAged {
                ToastBanner(text: "💜 妈妈变老啦，还带着孩子们～", tint: .purple)
            }
            if let toast = bridge.toastText {
                ToastBanner(text: toast, tint: .mint)
            }
        }
        .onAppear {
            // After 换狗 → re-pick breed, show the pending litter toast.
            if let msg = state.consumePendingToast() {
                bridge.showToast(msg)
            }
            bridge.gems = state.gems
        }
        .sheet(isPresented: $showOutfits) {
            OutfitPickerView(state: state) { outfit in
                state.setOutfit(outfit)
                scene.reloadDog()
            }
        }
        .alert("重新开始？", isPresented: $showRestartConfirm) {
            Button("重新开始", role: .destructive) { state.resetAll() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("会清空你的狗狗、名字、小狗、宝石和装扮，回到选狗界面从头开始。")
        }
        .alert("换一只狗狗？", isPresented: $showChangeDogConfirm) {
            Button("换狗", role: .destructive) {
                // Keeps litter/gems/location; may queue pendingToast 「小狗还在哦」.
                state.resetDogChoice()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(state.puppyCount > 0
                 ? "可以重新选喜欢的狗狗。小狗还在哦，回来还能一起玩！"
                 : "可以重新选喜欢的狗狗。")
        }
    }
}

private struct ToastBanner: View {
    let text: String
    let tint: Color

    var body: some View {
        VStack {
            Text(text)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .padding(.horizontal, 28).padding(.vertical, 16)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(tint, lineWidth: 3))
                .shadow(radius: 8)
                // Clear of the top HUD bar so banners never cover buttons.
                .padding(.top, 130)
            Spacer()
        }
        .transition(.move(edge: .top).combined(with: .opacity))
        .allowsHitTesting(false)
    }
}
