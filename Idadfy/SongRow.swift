import SwiftUI

struct SongRow: View {
    let song: Song
    let list: [Song]
    var rank: Int? = nil
    @EnvironmentObject var player: AudioPlayerManager
    @EnvironmentObject var favs: FavoritesStore

    var body: some View {
        HStack(spacing: 12) {
            if let rank { Text("\(rank)").font(.title3.bold()).foregroundColor(Theme.accent).frame(width: 26) }
            Cover(url: song.thumbnail)
            VStack(alignment: .leading, spacing: 3) {
                Text(song.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text(song.artist).font(.caption).foregroundColor(.secondary).lineLimit(1)
            }
            Spacer()
            Button { player.play(song, in: list) } label: {
                Image(systemName: player.current == song && player.isLoading ? "hourglass" : "play.fill")
                    .foregroundColor(Theme.accent)
            }.buttonStyle(.plain)
            Button { favs.toggle(song) } label: {
                Image(systemName: favs.contains(song) ? "heart.fill" : "heart")
                    .foregroundColor(favs.contains(song) ? Theme.accentBright : .white)
            }.buttonStyle(.plain)
        }
        .contentShape(Rectangle())
        .onTapGesture { player.play(song, in: list) }
    }
}
