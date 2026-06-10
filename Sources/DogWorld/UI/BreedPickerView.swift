import SwiftUI
import SpriteKit

/// First-run flow: pick a breed from a grid of live dog previews, give it
/// a name, then start playing. Big, colorful, low-text.
struct BreedPickerView: View {
    @Bindable var state: GameState
    @State private var chosen: Breed?
    @State private var name: String = ""

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16)]

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.56, green: 0.82, blue: 0.95),
                                    Color(red: 0.74, green: 0.93, blue: 0.78)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                Text("选一只狗狗 🐾")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(red: 0.27, green: 0.2, blue: 0.12))
                    .padding(.top, 16)

                ScrollView {
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(Breed.all) { breed in
                            BreedCard(breed: breed, isChosen: chosen?.id == breed.id) {
                                chosen = breed
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                }

                if chosen != nil {
                    nameAndStart
                }
            }
        }
    }

    private var nameAndStart: some View {
        VStack(spacing: 10) {
            HStack {
                Text("名字：").font(.system(size: 20, weight: .bold, design: .rounded))
                TextField("给狗狗起个名字", text: $name)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(.white, in: Capsule())
                    .frame(maxWidth: 280)
            }

            Button {
                guard let breed = chosen else { return }
                let finalName = name.trimmingCharacters(in: .whitespaces)
                state.chooseDog(breed: breed, name: finalName.isEmpty ? breed.name : finalName)
            } label: {
                Text("开始玩！")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 40).padding(.vertical, 14)
                    .background(Color.orange.gradient, in: Capsule())
                    .shadow(radius: 4)
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 24)
    }
}

/// A card showing a single breed as a live SpriteKit dog on a soft tile.
private struct BreedCard: View {
    let breed: Breed
    let isChosen: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 4) {
                DogPreview(breed: breed)
                    .frame(height: 110)
                Text(breed.name)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.27, green: 0.2, blue: 0.12))
            }
            .padding(10)
            .background(.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20)
                .stroke(isChosen ? Color.orange : Color.white, lineWidth: isChosen ? 4 : 2))
            .scaleEffect(isChosen ? 1.04 : 1)
            .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.25), value: isChosen)
    }
}

/// Renders one breed standing/idling in a tiny SpriteKit scene.
private struct DogPreview: View {
    let breed: Breed

    var body: some View {
        SpriteView(scene: makeScene())
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func makeScene() -> SKScene {
        let scene = SKScene(size: CGSize(width: 200, height: 180))
        scene.backgroundColor = SKColor(red: 0.93, green: 0.97, blue: 1, alpha: 1)
        scene.scaleMode = .aspectFill
        let dog = DogNode(breed: breed)
        dog.hideName()
        dog.setScale(0.62 * breed.scale)
        dog.position = CGPoint(x: 100, y: 36)
        scene.addChild(dog)
        return scene
    }
}
