import SwiftUI

struct NowPlayingView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @EnvironmentObject var favs: FavoritesStore
    @State private var scrub: Double = 0
    @State private var scrubbing = false

    var body: some View {
        if let s = player.current {
            VStack(spacing: 24) {
                Spacer()
                Cover(url: s.thumbnail, size: 300)
                VStack(spacing: 6) {
                    Text(s.title).font(.title3.bold()).multilineTextAlignment(.center).lineLimit(3)
                    Text(s.artist).foregroundColor(.secondary)
                }
                VStack {
                    Slider(value: Binding(
                        get: { scrubbing ? scrub : player.progress },
                        set: { scrub = $0 }),
                        in: 0...max(player.duration, 1),
                        onEditingChanged: { editing in
                            scrubbing = editing
                            if !editing { player.seek(to: scrub) }
                        }).tint(Theme.accent)
                    HStack {
                        Text(fmt(player.progress)); Spacer(); Text(fmt(player.duration))
                    }.font(.caption).foregroundColor(.secondary)
                }
                HStack(spacing: 44) {
                    Button { player.previous() } label: { Image(systemName: "backward.fill").font(.title) }
                    Button { player.toggle() } label: {
                        Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 72))
                    }
                    Button { player.next() } label: { Image(systemName: "forward.fill").font(.title) }
                }.foregroundColor(Theme.accent)
                Button { favs.toggle(s) } label: {
                    Image(systemName: favs.contains(s) ? "heart.fill" : "heart").font(.title2)
                        .foregroundColor(Theme.accentBright)
                }
                Spacer()
            }
            .padding(24)
            .background(Theme.bg.ignoresSafeArea())
        }
    }

    private func fmt(_ t: Double) -> String {
        guard t.isFinite, t >= 0 else { return "0:00" }
        return String(format: "%d:%02d", Int(t) / 60, Int(t) % 60)
    }
}
