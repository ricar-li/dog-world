import Foundation

// MARK: - Body building blocks consumed by DogPainter

enum EarType: String, Codable, Sendable {
    /// Pointy and standing up (shiba, husky, samoyed, corgi).
    case erect
    /// Hanging down (golden, lab, beagle, dalmatian, poodle).
    case floppy
    /// Semi-erect with a folded tip (border collie).
    case folded
}

enum TailType: String, Codable, Sendable {
    /// Curled over the back (shiba, samoyed).
    case curl
    /// Gentle upward sweep (husky, beagle).
    case saber
    /// Long with feathered fur (golden, border collie).
    case plume
    /// Tiny nub (corgi).
    case stub
    /// Thin and straight-ish (lab, dalmatian).
    case whip
    /// Round pompom (poodle).
    case pompom
}

enum FurStyle: String, Codable, Sendable {
    case smooth
    case curly
    /// Long, soft outline (golden, border collie).
    case feathered
    /// Thick standing coat drawn as a cloud outline (samoyed, husky).
    case fluffy
}

enum CoatMarkings: String, Codable, Sendable {
    case none
    /// Cream cheeks, brows, chest, belly, leg fronts (shiba).
    case creamPoints
    /// White blaze on face, chest, paws, tail tip (border collie, corgi).
    case whiteTrim
    /// White face mask + underside (husky).
    case huskyMask
    /// Random black spots all over (dalmatian).
    case spots
    /// White base, tan head/ears, dark saddle on the back (beagle).
    case tricolor
}

/// Plain RGB so the model layer stays UI-framework free and testable.
struct CoatColor: Codable, Hashable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    init(hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }
}

struct CoatPalette: Codable, Hashable, Sendable {
    /// Main coat.
    let base: CoatColor
    /// Belly / chest / cheeks.
    let light: CoatColor
    /// Shading, ear interiors, back saddle.
    let dark: CoatColor
    /// Marking color (spots, saddle); equals base when unused.
    let accent: CoatColor
    let eye: CoatColor
    let nose: CoatColor
}

/// Proportions are multipliers on the painter's reference skeleton (1.0 = a
/// generic medium dog), tuned per breed so silhouettes read true to life.
struct BodySpec: Codable, Hashable, Sendable {
    let legLength: Double
    let legThickness: Double
    let bodyLength: Double
    let bodyBulk: Double
    let neckLength: Double
    let headSize: Double
    let snoutLength: Double
    let earSize: Double
    let earType: EarType
    let tailType: TailType
    let furStyle: FurStyle
    let markings: CoatMarkings
}

// MARK: - Breed

struct Breed: Identifiable, Hashable, Sendable {
    let id: String
    /// Kid-facing name (Chinese).
    let name: String
    /// Overall size relative to the pack (corgi small, golden big).
    let scale: Double
    let body: BodySpec
    let palette: CoatPalette

    static func named(_ id: String) -> Breed? {
        all.first { $0.id == id }
    }

    static let all: [Breed] = [
        // Modeled on the owner's dog (IMG_9715): silver-gray teddy-cut toy
        // poodle — pale silver round face, darker gray curly ears, near-black
        // round eyes, big black button nose, short fluffy muzzle.
        Breed(
            id: "toy-poodle", name: "灰泰迪", scale: 0.8,
            body: BodySpec(
                legLength: 0.88, legThickness: 0.85, bodyLength: 0.88, bodyBulk: 0.95,
                neckLength: 0.95, headSize: 1.1, snoutLength: 0.55, earSize: 1.05,
                earType: .floppy, tailType: .pompom, furStyle: .curly, markings: .creamPoints),
            palette: CoatPalette(
                base: CoatColor(hex: 0x9C9C9E), light: CoatColor(hex: 0xC9C9CC),
                dark: CoatColor(hex: 0x6F6F74), accent: CoatColor(hex: 0x9C9C9E),
                eye: CoatColor(hex: 0x1F1A16), nose: CoatColor(hex: 0x1C1A1A))),
        Breed(
            id: "shiba", name: "柴犬", scale: 0.92,
            body: BodySpec(
                legLength: 0.95, legThickness: 0.95, bodyLength: 0.95, bodyBulk: 1.0,
                neckLength: 0.9, headSize: 1.0, snoutLength: 0.95, earSize: 0.95,
                earType: .erect, tailType: .curl, furStyle: .smooth, markings: .creamPoints),
            palette: CoatPalette(
                base: CoatColor(hex: 0xD0843B), light: CoatColor(hex: 0xF4E7CD),
                dark: CoatColor(hex: 0xA8642B), accent: CoatColor(hex: 0xD0843B),
                eye: CoatColor(hex: 0x33231A), nose: CoatColor(hex: 0x231F1D))),
        Breed(
            id: "border-collie", name: "边境牧羊犬", scale: 1.0,
            body: BodySpec(
                legLength: 1.05, legThickness: 0.9, bodyLength: 1.05, bodyBulk: 0.95,
                neckLength: 1.05, headSize: 0.95, snoutLength: 1.1, earSize: 0.95,
                earType: .folded, tailType: .plume, furStyle: .feathered, markings: .whiteTrim),
            palette: CoatPalette(
                base: CoatColor(hex: 0x2C2B2E), light: CoatColor(hex: 0xF5F3EF),
                dark: CoatColor(hex: 0x191920), accent: CoatColor(hex: 0x2C2B2E),
                eye: CoatColor(hex: 0x4A3422), nose: CoatColor(hex: 0x1C1A19))),
        Breed(
            id: "corgi", name: "柯基", scale: 0.82,
            body: BodySpec(
                legLength: 0.5, legThickness: 1.0, bodyLength: 1.2, bodyBulk: 1.05,
                neckLength: 0.85, headSize: 1.0, snoutLength: 0.95, earSize: 1.35,
                earType: .erect, tailType: .stub, furStyle: .smooth, markings: .whiteTrim),
            palette: CoatPalette(
                base: CoatColor(hex: 0xD89251), light: CoatColor(hex: 0xF7F0E2),
                dark: CoatColor(hex: 0xB06F33), accent: CoatColor(hex: 0xD89251),
                eye: CoatColor(hex: 0x3B2A1E), nose: CoatColor(hex: 0x26211F))),
        Breed(
            id: "golden", name: "金毛", scale: 1.12,
            body: BodySpec(
                legLength: 1.05, legThickness: 1.05, bodyLength: 1.1, bodyBulk: 1.1,
                neckLength: 1.0, headSize: 1.05, snoutLength: 1.05, earSize: 1.0,
                earType: .floppy, tailType: .plume, furStyle: .feathered, markings: .none),
            palette: CoatPalette(
                base: CoatColor(hex: 0xC79A55), light: CoatColor(hex: 0xE2C291),
                dark: CoatColor(hex: 0x9C7335), accent: CoatColor(hex: 0xC79A55),
                eye: CoatColor(hex: 0x3F2D1D), nose: CoatColor(hex: 0x2A2522))),
        Breed(
            id: "husky", name: "哈士奇", scale: 1.05,
            body: BodySpec(
                legLength: 1.1, legThickness: 1.0, bodyLength: 1.0, bodyBulk: 1.05,
                neckLength: 1.0, headSize: 1.0, snoutLength: 1.0, earSize: 1.05,
                earType: .erect, tailType: .saber, furStyle: .fluffy, markings: .huskyMask),
            palette: CoatPalette(
                base: CoatColor(hex: 0x5B6671), light: CoatColor(hex: 0xF2F2F0),
                dark: CoatColor(hex: 0x3D454E), accent: CoatColor(hex: 0x5B6671),
                eye: CoatColor(hex: 0x7FB6D9), nose: CoatColor(hex: 0x1E1C1B))),
        Breed(
            id: "black-lab", name: "黑色拉布拉多", scale: 1.08,
            body: BodySpec(
                legLength: 1.05, legThickness: 1.05, bodyLength: 1.05, bodyBulk: 1.1,
                neckLength: 0.95, headSize: 1.05, snoutLength: 1.0, earSize: 1.0,
                earType: .floppy, tailType: .whip, furStyle: .smooth, markings: .none),
            palette: CoatPalette(
                base: CoatColor(hex: 0x26262A), light: CoatColor(hex: 0x3C3C42),
                dark: CoatColor(hex: 0x121216), accent: CoatColor(hex: 0x26262A),
                eye: CoatColor(hex: 0x5A4128), nose: CoatColor(hex: 0x141312))),
        Breed(
            id: "dalmatian", name: "大麦町", scale: 1.06,
            body: BodySpec(
                legLength: 1.15, legThickness: 0.9, bodyLength: 1.05, bodyBulk: 0.9,
                neckLength: 1.1, headSize: 0.95, snoutLength: 1.1, earSize: 0.95,
                earType: .floppy, tailType: .whip, furStyle: .smooth, markings: .spots),
            palette: CoatPalette(
                base: CoatColor(hex: 0xF3F0EA), light: CoatColor(hex: 0xFFFFFF),
                dark: CoatColor(hex: 0xCFCBC2), accent: CoatColor(hex: 0x232326),
                eye: CoatColor(hex: 0x42301F), nose: CoatColor(hex: 0x1E1B1A))),
        Breed(
            id: "beagle", name: "比格", scale: 0.85,
            body: BodySpec(
                legLength: 0.85, legThickness: 0.95, bodyLength: 1.0, bodyBulk: 1.0,
                neckLength: 0.9, headSize: 1.05, snoutLength: 1.0, earSize: 1.3,
                earType: .floppy, tailType: .saber, furStyle: .smooth, markings: .tricolor),
            palette: CoatPalette(
                base: CoatColor(hex: 0xF2EDE3), light: CoatColor(hex: 0xFBF8F1),
                dark: CoatColor(hex: 0xD9D2C4), accent: CoatColor(hex: 0xB5762F),
                eye: CoatColor(hex: 0x3C2B1B), nose: CoatColor(hex: 0x211D1B))),
        Breed(
            id: "samoyed", name: "萨摩耶", scale: 1.08,
            body: BodySpec(
                legLength: 1.05, legThickness: 1.05, bodyLength: 1.0, bodyBulk: 1.15,
                neckLength: 0.95, headSize: 1.0, snoutLength: 0.9, earSize: 0.9,
                earType: .erect, tailType: .curl, furStyle: .fluffy, markings: .none),
            palette: CoatPalette(
                base: CoatColor(hex: 0xF6F3EC), light: CoatColor(hex: 0xFFFFFF),
                dark: CoatColor(hex: 0xD8D2C5), accent: CoatColor(hex: 0xF6F3EC),
                eye: CoatColor(hex: 0x35261A), nose: CoatColor(hex: 0x232020))),
    ]
}
