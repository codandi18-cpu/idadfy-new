import SwiftUI

struct RootView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @State private var showNowPlaying = false

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView {
                HomeView()
                    .tabItem { Label("Beranda", systemImage: "house.fill") }
                SearchView()
                    .tabItem { Label("Jelajah", systemImage: "safari") }
                FavoritesView()
                    .tabItem { Label("Koleksi", systemImage: "heart") }
                SettingsView()
                    .tabItem { Label("Pengaturan", systemImage: "gearshape") }
            }
            .tint(Theme.accent)

            if player.current != nil {
                MiniPlayer()
                    .padding(.horizontal, 10)
                    .padding(.bottom, 58)
                    .onTapGesture { showNowPlaying = true }
            }
        }
        .sheet(isPresented: $showNowPlaying) { NowPlayingView() }
        .alert("Gagal memutar", isPresented: Binding(
            get: { player.errorMessage != nil },
            set: { if !$0 { player.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
            Button("Putar ulang") { player.retry() }
        } message: { Text(player.errorMessage ?? "") }
    }
}
