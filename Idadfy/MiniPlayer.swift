import SwiftUI

struct MiniPlayer: View {
    @EnvironmentObject var player: AudioPlayerManager

    var body: some View {
        if let s = player.current {
            VStack(spacing: 6) {
                HStack(spacing: 12) {
                    Cover(url: s.thumbnail, size: 46)
                    VStack(alignment: .leading) {
                        Text(s.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(s.artist).font(.caption).foregroundColor(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button { player.previous() } label: { Image(systemName: "backward.fill") }
                    Button { player.toggle() } label: {
                        ZStack {
                            Circle().stroke(Theme.accent, lineWidth: 2).frame(width: 44, height: 44)
                            if player.isLoading { ProgressView() }
                            else { Image(systemName: player.isPlaying ? "pause.fill" : "play.fill") }
                        }
                    }
                    Button { player.next() } label: { Image(systemName: "forward.fill") }
                }
                .foregroundColor(Theme.accent)
                ProgressView(value: player.duration > 0 ? min(player.progress / player.duration, 1) : 0)
                    .tint(Theme.accent)
            }
            .padding(12)
            .background(.ultraThinMaterial)
            .background(Theme.card.opacity(0.9))
            .cornerRadius(22)
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Theme.stroke))
        }
    }
}
