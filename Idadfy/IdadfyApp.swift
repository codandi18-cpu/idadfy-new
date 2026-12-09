import SwiftUI

@main
struct IdadfyApp: App {
    @StateObject private var player = AudioPlayerManager.shared
    @StateObject private var favs = FavoritesStore.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(player)
                .environmentObject(favs)
                .preferredColorScheme(.dark)
        }
    }
}
