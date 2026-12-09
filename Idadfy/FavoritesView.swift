import SwiftUI

struct FavoritesView: View {
    @EnvironmentObject var favs: FavoritesStore

    var body: some View {
        NavigationStack {
            List {
                if favs.songs.isEmpty {
                    Text("Belum ada favorit. Tekan ♥ pada lagu.").foregroundColor(.secondary)
                        .listRowBackground(Color.clear)
                }
                ForEach(favs.songs) { s in
                    SongRow(song: s, list: favs.songs).listRowBackground(Color.clear)
                }
                Color.clear.frame(height: 110).listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Koleksi")
        }
    }
}
