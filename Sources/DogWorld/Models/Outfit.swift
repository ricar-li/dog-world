import Foundation

struct Outfit: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    /// SF Symbol used on the picker button.
    let symbol: String

    static func named(_ id: String) -> Outfit? {
        all.first { $0.id == id }
    }

    static let all: [Outfit] = [
        Outfit(id: "scarf", name: "红围巾", symbol: "scarf"),
        Outfit(id: "raincoat", name: "黄雨衣", symbol: "cloud.rain"),
        Outfit(id: "harness", name: "蓝背带", symbol: "figure.walk"),
        Outfit(id: "crown", name: "小皇冠", symbol: "crown"),
        Outfit(id: "detective", name: "侦探帽", symbol: "magnifyingglass"),
        Outfit(id: "cape", name: "彩虹披风", symbol: "wind"),
    ]
}
