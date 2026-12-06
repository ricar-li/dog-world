import SwiftUI

/// The kid-facing controls overlaid on the game: locations + day/night up
/// top, tools along the bottom, gem count and menu in the corners. Big
/// round buttons, icons over text.
struct HUDView: View {
    @Bindable var state: GameState
    var bridge: GameBridge
    let onLocation: (Location) -> Void
    let onNight: (Bool) -> Void
    let onTool: (Tool?) -> Void
    let onOutfits: () -> Void
    let onChangeDog: () -> Void
    let onBirthPuppy: () -> Void
    let onGrowPuppy: () -> Void
    let onAgeMom: () -> Void
    let onRestart: () -> Void

    @State private var activeTool: Tool?
    /// Single disarm handle — cancelled when arming a new tool so we never
    /// clear a freshly-selected tool early, and always call `onTool(nil)` too.
    @State private var disarmTask: Task<Void, Never>?
    @State private var showMenu = false
    @AppStorage("dogworld.muted") private var isMuted = false
    @AppStorage("dogworld.hasSeenCoach") private var hasSeenCoach = false
    /// One-time intro to the v2 garden tools for kids who already played.
    @AppStorage("dogworld.hasSeenGardenCoach") private var hasSeenGardenCoach = false
    /// "新" badges on garden tools until the first one is used.
    @AppStorage("dogworld.hasTriedGarden") private var hasTriedGarden = false

    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.verticalSizeClass) private var vSize
    /// True on any iPhone orientation (portrait: compact width; landscape:
    /// compact height). iPad stays regular in both, keeping full-size HUD.
    private var compact: Bool { hSize == .compact || vSize == .compact }
    /// iPhone held sideways: vertical space is scarce, HUD hugs the edges.
    private var landscapePhone: Bool { vSize == .compact }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                VStack(spacing: 0) {
                    topBar
                    Spacer(minLength: 0)
                    if let tool = activeTool {
                        toolHint(tool)
                            .padding(.bottom, 8)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    bottomBar
                }
                .animation(.spring(duration: 0.25), value: activeTool)
                .padding(.horizontal, compact ? 8 : 14)
                .padding(.top, max(geo.safeAreaInsets.top, 4) + (compact ? 4 : 8))
                .padding(.bottom, max(geo.safeAreaInsets.bottom, 4) + (compact ? 4 : 8))

                if !hasSeenCoach {
                    coachOverlay
                } else if !hasSeenGardenCoach {
                    gardenCoachOverlay
                }
            }
        }
        .sheet(isPresented: $showMenu) {
            menuSheet
        }
        .onDisappear {
            disarmTask?.cancel()
            disarmTask = nil
        }
    }

    // MARK: - Top

    private var topBar: some View {
        Group {
            if compact {
                // One row: locations left, gems centered, play actions right.
                HStack(alignment: .center, spacing: 4) {
                    locationCluster
                    Spacer(minLength: 2)
                    gemCounter
                    Spacer(minLength: 2)
                    playActionCluster
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    locationCluster
                    Spacer()
                    gemCounter
                    Spacer()
                    playActionCluster
                }
            }
        }
    }

    private var locationCluster: some View {
        HStack(spacing: compact ? 4 : 8) {
            ForEach(Location.allCases) { loc in
                RoundIconButton(
                    symbol: loc.symbol, label: loc.name,
                    isOn: state.location == loc, tint: .green, compact: compact) {
                    onLocation(loc)
                }
            }
        }
        .padding(compact ? 4 : 8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: compact ? 16 : 22))
    }

    private var gemCounter: some View {
        HStack(spacing: compact ? 4 : 8) {
            Label("\(bridge.gems)", systemImage: "diamond.fill")
                .padding(.horizontal, compact ? 10 : 16)
                .padding(.vertical, compact ? 8 : 10)
                .background(Color.cyan.gradient, in: Capsule())
            if state.flowersPicked > 0 {
                // Flowers toward the next bouquet (every 5 → 💐 +5 gems).
                Text("🌸\(state.flowersPicked % GameState.flowersPerBouquet)/\(GameState.flowersPerBouquet)")
                    .padding(.horizontal, compact ? 8 : 14)
                    .padding(.vertical, compact ? 8 : 10)
                    .background(Color.pink.gradient, in: Capsule())
            }
        }
        .font(.system(size: compact ? 15 : 22, weight: .heavy, design: .rounded))
        .foregroundStyle(.white)
        .shadow(radius: 3)
        .contentTransition(.numericText())
        .animation(.spring(duration: 0.3), value: bridge.gems)
    }

    private func toolHint(_ tool: Tool) -> some View {
        Text("👆 " + tool.hint)
            .font(.system(size: compact ? 15 : 20, weight: .bold, design: .rounded))
            .padding(.horizontal, compact ? 14 : 20)
            .padding(.vertical, compact ? 8 : 10)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(Color.orange, lineWidth: 2))
            .allowsHitTesting(false)
    }

    /// Day/night + family play actions stay on the HUD; meta lives in 菜单.
    private var playActionCluster: some View {
        HStack(spacing: compact ? 4 : 8) {
            RoundIconButton(
                symbol: state.isNight ? "moon.stars.fill" : "sun.max.fill",
                label: state.isNight ? "夜晚" : "白天",
                isOn: false, tint: state.isNight ? .indigo : .orange, compact: compact) {
                onNight(!state.isNight)
            }
            RoundIconButton(
                symbol: "heart.fill",
                label: litterLabel(compact: compact),
                isOn: false, tint: .red, compact: compact, action: onBirthPuppy)
                .disabled(!state.canBirthPuppy)
                .opacity(state.canBirthPuppy ? 1 : 0.4)
            RoundIconButton(
                symbol: "arrow.up.heart.fill",
                label: compact ? "长大" : "长大 \(state.babyCompanionCount)",
                isOn: false, tint: .orange, compact: compact, action: onGrowPuppy)
                .disabled(state.babyCompanionCount == 0)
                .opacity(state.babyCompanionCount > 0 ? 1 : 0.35)
            RoundIconButton(
                symbol: "leaf.fill",
                label: state.isMomElder ? (compact ? "已老" : "妈妈已老") : (compact ? "变老" : "妈妈变老"),
                isOn: state.isMomElder, tint: .purple, compact: compact, action: onAgeMom)
                .disabled(!state.canAgeMom)
                .opacity(state.canAgeMom ? 1 : 0.4)
            RoundIconButton(
                symbol: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                label: isMuted ? "声音关" : "声音开",
                isOn: !isMuted, tint: .teal, compact: compact, action: toggleSound)
            RoundIconButton(
                symbol: "ellipsis.circle.fill",
                label: "菜单",
                isOn: false, tint: .blue, compact: compact) {
                SoundFactory.shared.play(.click)
                showMenu = true
            }
        }
        .padding(compact ? 4 : 8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: compact ? 16 : 22))
    }

    private func toggleSound() {
        isMuted.toggle()
        SoundFactory.shared.isMuted = isMuted
        SoundFactory.shared.play(.click)   // audible only when turning on
    }

    /// e.g. "小狗 2·大1" so kids see babies vs grown house-builders.
    private func litterLabel(compact: Bool) -> String {
        let total = "\(state.puppyCount)/\(GameState.maxPuppies)"
        if state.adultCompanionCount > 0 {
            return "\(state.babyCompanionCount)幼\(state.adultCompanionCount)大"
        }
        return "小狗 " + total
    }

    // MARK: - Menu sheet (meta actions)

    private var menuSheet: some View {
        NavigationStack {
            List {
                Button {
                    showMenu = false
                    // Slight delay so the sheet dismisses before the outfit sheet.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        onOutfits()
                    }
                } label: {
                    Label("换装", systemImage: "tshirt.fill")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                }

                Button {
                    showMenu = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        onChangeDog()
                    }
                } label: {
                    Label("换狗", systemImage: "pawprint.fill")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                }

                Button {
                    toggleSound()
                } label: {
                    Label(isMuted ? "取消静音" : "静音",
                          systemImage: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                }

                Button(role: .destructive) {
                    showMenu = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        onRestart()
                    }
                } label: {
                    Label("重来", systemImage: "arrow.clockwise")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                }
            }
            .navigationTitle("菜单")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { showMenu = false }
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Coach (first run)

    private var coachOverlay: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                Text("怎么玩")
                    .font(.system(size: compact ? 26 : 32, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 12) {
                    coachStep("1️⃣", "点地面走路")
                    coachStep("2️⃣", "选工具")
                    coachStep("3️⃣", "盖房子")
                    coachStep("4️⃣", "生小狗")
                    coachStep("5️⃣", "种地、挖洞、埋骨头、摘花")
                }
                .padding(20)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))

                Button {
                    hasSeenCoach = true
                    // New players already met the garden tools here.
                    hasSeenGardenCoach = true
                } label: {
                    Text("知道啦")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(minWidth: 160, minHeight: 48)
                        .padding(.horizontal, 28)
                        .background(Color.pink.gradient, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .padding(24)
        }
        .transition(.opacity)
    }

    private var gardenCoachOverlay: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                Text("🎉 新玩法")
                    .font(.system(size: compact ? 26 : 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 12) {
                    coachStep("🥕", "种地：开菜地、浇水、收菜")
                    coachStep("🕳️", "挖洞：挖出宝贝和小虫子")
                    coachStep("🦴", "埋骨头：等它发光再挖出来")
                    coachStep("🌷", "摘花：摘 5 朵变一束花")
                    coachStep("🗺️", "地图变大啦，走远点看看")
                }
                .padding(20)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))

                Button {
                    SoundFactory.shared.play(.happy)
                    hasSeenGardenCoach = true
                } label: {
                    Text("去玩！")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(minWidth: 160, minHeight: 48)
                        .padding(.horizontal, 28)
                        .background(Color.green.gradient, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .padding(24)
        }
        .transition(.opacity)
    }

    private func coachStep(_ num: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Text(num)
                .font(.system(size: compact ? 22 : 26))
            Text(text)
                .font(.system(size: compact ? 20 : 24, weight: .bold, design: .rounded))
            Spacer(minLength: 0)
        }
    }

    // MARK: - Bottom

    /// Garden tools, a divider, then the classic tools. Scrolls sideways
    /// when 12 buttons don't fit (iPhone, iPad portrait).
    private var bottomBar: some View {
        ViewThatFits(in: .horizontal) {
            toolRow
            ScrollView(.horizontal, showsIndicators: false) { toolRow }
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: compact ? 18 : 28))
    }

    private var toolRow: some View {
        HStack(spacing: compact ? 4 : 10) {
            ForEach(Tool.allCases.filter(\.isGardenTool)) { toolButton($0) }
            RoundedRectangle(cornerRadius: 2)
                .fill(.secondary.opacity(0.4))
                .frame(width: 3, height: compact ? 34 : 50)
                .padding(.horizontal, compact ? 2 : 4)
            ForEach(Tool.allCases.filter { !$0.isGardenTool }) { toolButton($0) }
        }
        .padding(compact ? 8 : 12)
    }

    private func toolButton(_ tool: Tool) -> some View {
        ToolButton(tool: tool, isActive: activeTool == tool,
                   enabled: tool.isAvailable(in: state.location),
                   isNew: tool.isGardenTool && !hasTriedGarden,
                   compact: compact, small: landscapePhone) {
            SoundFactory.shared.play(.click)
            if tool.isGardenTool { hasTriedGarden = true }
            armTool(activeTool == tool ? nil : tool)
        }
    }

    /// Arms or clears the tool in both HUD highlight and the scene.
    /// Always cancels any previous auto-disarm so a new pick isn't wiped early.
    private func armTool(_ tool: Tool?) {
        disarmTask?.cancel()
        disarmTask = nil
        activeTool = tool
        onTool(tool)
        guard tool != nil else { return }
        disarmTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            activeTool = nil
            onTool(nil)
            disarmTask = nil
        }
    }
}

// MARK: - Buttons

private struct RoundIconButton: View {
    let symbol: String
    let label: String
    let isOn: Bool
    let tint: Color
    var compact: Bool = false
    let action: () -> Void

    /// Kid-friendly: at least 44×44 on compact phones.
    private var side: CGFloat { compact ? 44 : 56 }
    private var iconSize: CGFloat { compact ? 16 : 22 }
    private var labelSize: CGFloat { compact ? 9 : 11 }
    private var corner: CGFloat { compact ? 14 : 16 }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol)
                    .font(.system(size: iconSize, weight: .bold))
                Text(label)
                    .font(.system(size: labelSize, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            }
            .frame(width: side, height: side)
            .foregroundStyle(isOn ? .white : tint)
            .background(isOn ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(.white.opacity(0.6)),
                        in: RoundedRectangle(cornerRadius: corner))
            .overlay(RoundedRectangle(cornerRadius: corner).stroke(tint, lineWidth: isOn ? 0 : 1.5))
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
    }
}

private struct ToolButton: View {
    let tool: Tool
    let isActive: Bool
    let enabled: Bool
    var isNew: Bool = false
    var compact: Bool = false
    var small: Bool = false
    let action: () -> Void

    private var emoji: String {
        switch tool {
        case .farm: "🥕"
        case .dig: "🕳️"
        case .buryBone: "🦴"
        case .pickFlower: "🌷"
        case .axe: "🪓"
        case .sword: "⚔️"
        case .pickaxe: "⛏️"
        case .frisbee: "🥏"
        case .plantTree: "🌳"
        case .feed: "🍖"
        case .potty: "🚽"
        case .house: "🏠"
        }
    }

    /// Landscape phone still ≥44pt for little fingers; compact portrait a bit taller.
    private var side: CGFloat {
        if small { return 44 }
        return compact ? 48 : 70
    }
    private var emojiSize: CGFloat {
        if small { return 18 }
        return compact ? 22 : 34
    }
    private var nameSize: CGFloat {
        if small { return 8 }
        return compact ? 10 : 12
    }
    private var corner: CGFloat { compact ? 14 : 20 }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(emoji).font(.system(size: emojiSize))
                Text(tool.name)
                    .font(.system(size: nameSize, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            }
            .frame(width: side, height: side)
            .background(isActive ? AnyShapeStyle(Color.yellow.opacity(0.85)) : AnyShapeStyle(.white.opacity(0.7)),
                        in: RoundedRectangle(cornerRadius: corner))
            .overlay(RoundedRectangle(cornerRadius: corner)
                .stroke(isActive ? Color.orange : Color.white, lineWidth: compact ? 2.5 : 3))
            .overlay(alignment: .topTrailing) {
                if isNew && enabled {
                    Text("新")
                        .font(.system(size: compact ? 9 : 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Color.red, in: Capsule())
                        .offset(x: 6, y: -6)
                }
            }
            .scaleEffect(isActive ? 1.08 : 1)
            .opacity(enabled ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .disabled(!enabled)
        .animation(.spring(duration: 0.2), value: isActive)
    }
}
