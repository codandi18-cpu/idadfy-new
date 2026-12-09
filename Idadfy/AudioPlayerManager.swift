import Foundation
import AVFoundation
import MediaPlayer
import Combine

@MainActor
final class AudioPlayerManager: ObservableObject {
    static let shared = AudioPlayerManager()

    @Published var current: Song?
    @Published var queue: [Song] = []
    @Published var isPlaying = false
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var progress: Double = 0
    @Published var duration: Double = 0

    private var player = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var loadTask: Task<Void, Never>?
    private var index = 0

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        setupRemote()
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main
        ) { [weak self] t in
            Task { @MainActor in
                guard let self else { return }
                self.progress = t.seconds.isFinite ? t.seconds : 0
                if let d = self.player.currentItem?.duration.seconds, d.isFinite { self.duration = d }
                self.isPlaying = self.player.timeControlStatus == .playing
            }
        }
    }

    func play(_ song: Song, in list: [Song]? = nil) {
        if let list { queue = list; index = list.firstIndex(of: song) ?? 0 }
        else if let i = queue.firstIndex(of: song) { index = i }
        else { queue = [song]; index = 0 }
        load(song)
    }

    private func load(_ song: Song, retry: Bool = true) {
        loadTask?.cancel()
        current = song
        isLoading = true
        errorMessage = nil
        progress = 0; duration = 0
        loadTask = Task {
            do {
                let url = try await YouTubeService.shared.audioURL(for: song.id)
                if Task.isCancelled { return }
                let item = AVPlayerItem(url: url)
                if let o = endObserver { NotificationCenter.default.removeObserver(o) }
                endObserver = NotificationCenter.default.addObserver(
                    forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
                ) { [weak self] _ in Task { @MainActor in self?.next() } }
                player.replaceCurrentItem(with: item)
                player.play()
                isLoading = false
                updateNowPlaying()
            } catch {
                if Task.isCancelled { return }
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
    }

    func retry() { if let s = current { load(s) } }

    func toggle() {
        if player.timeControlStatus == .playing { player.pause(); isPlaying = false }
        else { player.play(); isPlaying = true }
        updateNowPlaying()
    }

    func next() {
        guard !queue.isEmpty else { return }
        index = (index + 1) % queue.count
        load(queue[index])
    }

    func previous() {
        guard !queue.isEmpty else { return }
        if progress > 5 { seek(to: 0); return }
        index = (index - 1 + queue.count) % queue.count
        load(queue[index])
    }

    func seek(to seconds: Double) {
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
    }

    private func updateNowPlaying() {
        guard let s = current else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: s.title,
            MPMediaItemPropertyArtist: s.artist,
            MPNowPlayingInfoPropertyPlaybackRate: player.rate
        ]
    }

    private func setupRemote() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.player.play(); self?.isPlaying = true }; return .success }
        c.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.player.pause(); self?.isPlaying = false }; return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }; return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }; return .success }
    }
}
