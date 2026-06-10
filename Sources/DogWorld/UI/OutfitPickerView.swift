import SwiftUI
import SpriteKit

/// A sheet for dressing the dog. Shows the player's breed wearing each
/// outfit option (plus a "take off" choice). Tapping applies immediately.
struct OutfitPickerView: View {
    @Bindable var state: GameState
    let onPick: (Outfit?) -> Void
    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.adaptive(minimum: 130), spacing: 16)]

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.98, green: 0.92, blue: 0.78),
                                    Color(red: 0.96, green: 0.82, blue: 0.86)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                Text("给 \(state.dogName) 换装 👕")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(red: 0.27, green: 0.2, blue: 0.12))
                    .padding(.top, 18)

                ScrollView {
                    LazyVGrid(columns: columns, spacing: 16) {
                        // Take-off option first.
                        OutfitCard(breed: state.breed, outfit: nil,
                                   label: "不穿", isChosen: state.outfitID == nil) {
                            onPick(nil); dismiss()
                        }
                        ForEach(Outfit.all) { outfit in
                            OutfitCard(breed: state.breed, outfit: outfit,
                                       label: outfit.name, isChosen: state.outfitID == outfit.id) {
                                onPick(outfit); dismiss()
                            }
                        }
                    }
                    .padding(20)
                }

                Button("完成") { dismiss() }
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 36).padding(.vertical, 12)
                    .background(Color.orange.gradient, in: Capsule())
                    .buttonStyle(.plain)
                    .padding(.bottom, 20)
            }
        }
        #if os(macOS)
        .frame(minWidth: 600, minHeight: 460)
        #endif
    }
}

private struct OutfitCard: View {
    let breed: Breed?
    let outfit: Outfit?
    let label: String
    let isChosen: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 4) {
                if let breed {
                    DressedDogPreview(breed: breed, outfit: outfit)
                        .frame(height: 100)
                }
                Text(label)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.27, green: 0.2, blue: 0.12))
            }
            .padding(10)
            .background(.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18)
                .stroke(isChosen ? Color.orange : Color.white, lineWidth: isChosen ? 4 : 2))
        }
        .buttonStyle(.plain)
    }
}

private struct DressedDogPreview: View {
    let breed: Breed
    let outfit: Outfit?

    var body: some View {
        SpriteView(scene: makeScene())
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func makeScene() -> SKScene {
        let scene = SKScene(size: CGSize(width: 200, height: 170))
        scene.backgroundColor = SKColor(red: 1, green: 0.97, blue: 0.93, alpha: 1)
        scene.scaleMode = .aspectFill
        let dog = DogNode(breed: breed)
        dog.hideName()
        dog.setOutfit(outfit)
        dog.setScale(0.6 * breed.scale)
        dog.position = CGPoint(x: 100, y: 34)
        scene.addChild(dog)
        return scene
    }
}
