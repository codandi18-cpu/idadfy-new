import SwiftUI

struct HomeView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @State private var songs: [Song] = []
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Image(systemName: "waveform").font(.largeTitle).foregroundColor(Theme.accent)
                        Text("IDADFY").font(.system(size: 36, weight: .heavy))
                    }
                    if let f = songs.first { featured(f) }
                    Text("Pilihan Untukmu").font(.title2.bold())
                    if loading { ProgressView().frame(maxWidth: .infinity) }
                    if let error { Text(error).foregroundColor(.red).font(.footnote) }
                    VStack(spacing: 14) {
                        ForEach(Array(songs.enumerated()), id: \.element.id) { i, s in
                            SongRow(song: s, list: songs, rank: i + 1)
                        }
                    }
                    .padding().background(Theme.card).cornerRadius(24)
                    .overlay(RoundedRectangle(cornerRadius: 24).stroke(Theme.stroke))
                    Color.clear.frame(height: 130)
                }
                .padding()
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationBarHidden(true)
            .task { if songs.isEmpty { await load() } }
            .refreshable { await load() }
        }
    }

    private func featured(_ s: Song) -> some View {
        HStack(spacing: 16) {
            Cover(url: s.thumbnail, size: 120)
            VStack(alignment: .leading, spacing: 8) {
                Text("RILISAN PILIHAN").font(.caption.bold()).foregroundColor(Theme.accent)
                Text(s.title).font(.headline).lineLimit(2)
                Text(s.artist).font(.caption).foregroundColor(.secondary)
                Button { player.play(s, in: songs) } label: {
                    Label("Putar Sekarang", systemImage: "play.fill")
                        .font(.subheadline.bold()).foregroundColor(.black)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Theme.accent).clipShape(Capsule())
                }
            }
        }
        .padding().frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card).cornerRadius(24)
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Theme.stroke))
    }

    private func load() async {
        loading = true; error = nil
        defer { loading = false }
        do { songs = try await YouTubeService.shared.search("lagu indonesia terbaru 2026") }
        catch { self.error = error.localizedDescription }
    }
}
