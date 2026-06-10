import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct DogWorldApp: App {
    @State private var state = GameState()

    init() {
        #if os(macOS)
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
        #endif
    }

    var body: some Scene {
        WindowGroup("狗狗世界") {
            ContentView(state: state)
                #if os(macOS)
                .frame(minWidth: 1000, minHeight: 640)
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 1280, height: 800)
        #endif
    }
}
