import Foundation
import Combine

@MainActor
final class FavoritesStore: ObservableObject {
    static let shared = FavoritesStore()
    @Published private(set) var songs: [Song] = []
    private let key = "favorites.v1"

    private init() {
        if let d = UserDefaults.standard.data(forKey: key),
           let s = try? JSONDecoder().decode([Song].self, from: d) { songs = s }
    }

    func contains(_ s: Song) -> Bool { songs.contains(where: { $0.id == s.id }) }

    func toggle(_ s: Song) {
        if let i = songs.firstIndex(where: { $0.id == s.id }) { songs.remove(at: i) }
        else { songs.insert(s, at: 0) }
        if let d = try? JSONEncoder().encode(songs) { UserDefaults.standard.set(d, forKey: key) }
    }
}
