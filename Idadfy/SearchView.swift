import SwiftUI

struct SearchView: View {
    @State private var query = ""
    @State private var songs: [Song] = []
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                if let error { Text(error).foregroundColor(.red) }
                ForEach(songs) { s in
                    SongRow(song: s, list: songs).listRowBackground(Color.clear)
                }
                Color.clear.frame(height: 110).listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .overlay { if loading { ProgressView() } }
            .navigationTitle("Jelajah")
            .searchable(text: $query, prompt: "Cari lagu atau artis")
            .onSubmit(of: .search) { Task { await run() } }
        }
    }

    private func run() async {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        loading = true; error = nil
        defer { loading = false }
        do { songs = try await YouTubeService.shared.search(query) }
        catch { self.error = error.localizedDescription }
    }
}
