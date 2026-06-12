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

    @State private var activeTool: Tool?
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.verticalSizeClass) private var vSize
    /// True on any iPhone orientation (portrait: compact width; landscape:
    /// compact height). iPad stays regular in both, keeping full-size HUD.
    private var compact: Bool { hSize == .compact || vSize == .compact }
    /// iPhone held sideways: vertical space is scarce, HUD hugs the edges.
    private var landscapePhone: Bool { vSize == .compact }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Spacer()
            bottomBar
        }
        .padding(compact ? 8 : 14)
    }

    // MARK: - Top

    private var topBar: some View {
        Group {
        if compact {
            VStack(spacing: 5) {
                if landscapePhone {
                    // Landscape: everything grouped on the right.
                    HStack(alignment: .top, spacing: 6) { Spacer(); locationCluster; actionCluster }
                } else {
                    HStack(alignment: .top) { locationCluster; Spacer(); actionCluster }
                }
                HStack { Spacer(); gemCounter }
            }
        } else {
            HStack(alignment: .top) { locationCluster; Spacer(); gemCounter; Spacer(); actionCluster }
        }
        }
    }

    private var locationCluster: some View {
        HStack(alignment: .top) {
            // Locations
            HStack(spacing: compact ? 3 : 8) {
                ForEach(Location.allCases) { loc in
                    RoundIconButton(
                        symbol: loc.symbol, label: loc.name,
                        isOn: state.location == loc, tint: .green, compact: compact) {
                        onLocation(loc)
                    }
                }
            }
            .padding(compact ? 4 : 8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: compact ? 14 : 22))
        }
    }

    private var gemCounter: some View {
            Label("\(bridge.gems)", systemImage: "diamond.fill")
                .font(.system(size: compact ? 14 : 22, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, compact ? 10 : 16).padding(.vertical, compact ? 6 : 10)
                .background(Color.cyan.gradient, in: Capsule())
                .shadow(radius: 3)
    }

    private var actionCluster: some View {
            HStack(spacing: compact ? 3 : 8) {
                RoundIconButton(
                    symbol: state.isNight ? "moon.stars.fill" : "sun.max.fill",
                    label: state.isNight ? "夜晚" : "白天",
                    isOn: false, tint: state.isNight ? .indigo : .orange, compact: compact) {
                    onNight(!state.isNight)
                }
                RoundIconButton(symbol: "tshirt.fill", label: "换装", isOn: false, tint: .pink, compact: compact, action: onOutfits)
                RoundIconButton(
                    symbol: "heart.fill",
                    label: (compact ? "小狗" : "生小狗") + " \(state.puppyCount)/\(GameState.maxPuppies)",
                    isOn: false, tint: .red, compact: compact, action: onBirthPuppy)
                    .disabled(!state.canBirthPuppy)
                    .opacity(state.canBirthPuppy ? 1 : 0.4)
                RoundIconButton(symbol: "pawprint.fill", label: "换狗", isOn: false, tint: .brown, compact: compact, action: onChangeDog)
            }
            .padding(compact ? 4 : 8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: compact ? 14 : 22))
    }

    // MARK: - Bottom

    private var bottomBar: some View {
        HStack(spacing: compact ? 7 : 14) {
            ForEach(Tool.allCases) { tool in
                let enabled = tool.isAvailable(in: state.location)
                ToolButton(tool: tool, isActive: activeTool == tool, enabled: enabled,
                           compact: compact, small: landscapePhone) {
                    if activeTool == tool {
                        activeTool = nil; onTool(nil)
                    } else {
                        activeTool = tool; onTool(tool)
                    }
                }
            }
        }
        .padding(compact ? 7 : 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: compact ? 18 : 28))
        // A tool stays "armed" only until the next world tap; reflect that by
        // clearing the highlight shortly after selection.
        .onChange(of: activeTool) { _, newValue in
            guard newValue != nil else { return }
            Task {
                try? await Task.sleep(for: .seconds(3))
                activeTool = nil
            }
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

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Image(systemName: symbol)
                    .font(.system(size: compact ? 15 : 22, weight: .bold))
                Text(label).font(.system(size: compact ? 7.5 : 10, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: compact ? 35 : 52, height: compact ? 35 : 52)
            .foregroundStyle(isOn ? .white : tint)
            .background(isOn ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(.white.opacity(0.6)),
                        in: RoundedRectangle(cornerRadius: compact ? 11 : 16))
            .overlay(RoundedRectangle(cornerRadius: compact ? 11 : 16).stroke(tint, lineWidth: isOn ? 0 : 1.5))
        }
        .buttonStyle(.plain)
    }
}

private struct ToolButton: View {
    let tool: Tool
    let isActive: Bool
    let enabled: Bool
    var compact: Bool = false
    var small: Bool = false
    let action: () -> Void

    private var emoji: String {
        switch tool {
        case .axe: "🪓"
        case .sword: "⚔️"
        case .pickaxe: "⛏️"
        case .frisbee: "🥏"
        case .potty: "🚽"
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text(emoji).font(.system(size: small ? 15 : compact ? 22 : 34))
                Text(tool.name).font(.system(size: small ? 6.5 : compact ? 8 : 11, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: small ? 35 : compact ? 48 : 70, height: small ? 35 : compact ? 48 : 70)
            .background(isActive ? AnyShapeStyle(Color.yellow.opacity(0.85)) : AnyShapeStyle(.white.opacity(0.7)),
                        in: RoundedRectangle(cornerRadius: compact ? 13 : 20))
            .overlay(RoundedRectangle(cornerRadius: compact ? 13 : 20)
                .stroke(isActive ? Color.orange : Color.white, lineWidth: compact ? 2 : 3))
            .scaleEffect(isActive ? 1.08 : 1)
            .opacity(enabled ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .animation(.spring(duration: 0.2), value: isActive)
    }
}
