import SwiftUI
import AVFoundation
import MediaPlayer
import UniformTypeIdentifiers
import Network
import SmartTubeIOSCore

let lime = Color(red: 196/255, green: 1, blue: 50/255)
final class Music: NSObject, ObservableObject {
    @Published var offlineTracks: [Track] = []
    @Published var offlineMode = UserDefaults.standard.bool(forKey: "idadfy.offlineMode") {
        didSet { UserDefaults.standard.set(offlineMode, forKey: "idadfy.offlineMode") }
    }
    @Published var networkAvailable = true
    @Published var preparing = false
    @Published var importing = false
    private let store = OfflineStore()
    private let monitor = NWPathMonitor()
    private var watchdog: Task<Void, Never>?
    private var watchdogToken: UUID?
    private var wantsPlayback = false
    private var interruptionObserver: NSObjectProtocol?
    private var resumeAfterInterruption = false
    @Published var tracks: [Track] = []
    @Published var videoSelection: Track?
    @Published var authorizedNativeAudio = UserDefaults.standard.object(forKey: "idadfy.authorizedNativeAudio") as? Bool ?? true {
        didSet { UserDefaults.standard.set(authorizedNativeAudio, forKey: "idadfy.authorizedNativeAudio") }
    }
    private let smartTube = InnerTubeAPI()
    @Published var favorites: [Track] = []
    @Published var current: Track?
    @Published var playing = false
    @Published var elapsed = 0.0
    @Published var duration = 0.0
    @Published var busy = false
    @Published var error: String?
    @Published var catalogError: String?
    @Published var repeatOne = false
    @Published var shuffle = false
    private let player = AVPlayer()
    private var queue: [Track] = []
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var statusObserver: NSKeyValueObservation?
    private var itemObserver: NSKeyValueObservation?
    private var requestID = UUID()
    private var playbackRequest = UUID()
    private var resolutionTask: Task<Void, Never>?
    override init() {
        super.init()
        offlineTracks = store.load()
        monitor.pathUpdateHandler = { [weak self] path in DispatchQueue.main.async { self?.networkAvailable = path.status == .satisfied } }
        monitor.start(queue: DispatchQueue(label: "idadfy.network"))
        player.automaticallyWaitsToMinimizeStalling = true
        interruptionObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt, let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .began { self.resumeAfterInterruption = self.wantsPlayback; self.pause() }
            else if self.resumeAfterInterruption {
                self.resumeAfterInterruption = false
                let options = AVAudioSession.InterruptionOptions(rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
                if options.contains(.shouldResume) { self.resume() }
            }
        }
        favorites = (try? JSONDecoder().decode([Track].self, from: UserDefaults.standard.data(forKey:"youtubeFavorites") ?? Data())) ?? []
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds:0.5,preferredTimescale:600), queue:.main) { [weak self] time in
            guard let self else { return }; self.elapsed = time.seconds.isFinite ? max(0,time.seconds) : 0
            if let d = self.player.currentItem?.duration.seconds, d.isFinite && d > 0 { self.duration = d }
        }
        statusObserver = player.observe(\.timeControlStatus, options:[.new]) { [weak self] p,_ in DispatchQueue.main.async { guard let self else { return }; self.playing = self.wantsPlayback && p.timeControlStatus == .playing; if self.playing { self.preparing = false; self.cancelWatchdog() } else if self.wantsPlayback && p.timeControlStatus == .waitingToPlayAtSpecifiedRate { self.preparing = true; self.armWatchdog(self.playbackRequest) }; self.updateInfo() } }
        endObserver = NotificationCenter.default.addObserver(forName:.AVPlayerItemDidPlayToEndTime,object:nil,queue:.main) { [weak self] n in
            guard let self, let item = n.object as? AVPlayerItem, item === self.player.currentItem else { return }
            if self.repeatOne { self.seek(0); self.resume() } else { self.next() }
        }
        failObserver = NotificationCenter.default.addObserver(forName:.AVPlayerItemFailedToPlayToEndTime,object:nil,queue:.main) { [weak self] n in
            guard let self, self.wantsPlayback, let item = n.object as? AVPlayerItem, item === self.player.currentItem else { return }; self.failPlayback("Streaming terhenti. Coba putar ulang atau periksa internet.")
        }
        let remote = MPRemoteCommandCenter.shared()
        remote.playCommand.addTarget { [weak self] _ in DispatchQueue.main.async { self?.resume() }; return .success }
        remote.pauseCommand.addTarget { [weak self] _ in DispatchQueue.main.async { self?.pause() }; return .success }
        remote.togglePlayPauseCommand.addTarget { [weak self] _ in DispatchQueue.main.async { self?.toggle() }; return .success }
        remote.nextTrackCommand.addTarget { [weak self] _ in DispatchQueue.main.async { self?.next() }; return .success }
        remote.previousTrackCommand.addTarget { [weak self] _ in DispatchQueue.main.async { self?.previous() }; return .success }
        remote.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }; DispatchQueue.main.async { self?.seek(event.positionTime) }; return .success
        }
    }
    deinit { monitor.cancel(); watchdog?.cancel(); resolutionTask?.cancel(); if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }; if let timeObserver { player.removeTimeObserver(timeObserver) }; if let endObserver { NotificationCenter.default.removeObserver(endObserver) }; if let failObserver { NotificationCenter.default.removeObserver(failObserver) } }
    @MainActor func load(_ search: String) async {
        guard !offlineMode, networkAvailable else { return }
        let id = UUID(); requestID = id; busy = true; catalogError = nil
        defer { if requestID == id { busy = false } }
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let group = try await smartTube.search(query: q.isEmpty ? "musik Indonesia terbaru" : q)
            guard requestID == id, !Task.isCancelled else { return }
            var seen = Set<String>()
            tracks = group.videos.compactMap { video in
                guard !video.isLive, !video.isUpcoming, seen.insert(video.id).inserted,
                      video.id.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil else { return nil }
                return Track(id: "yt:" + video.id, title: video.title, user: .init(name: video.channelTitle), artwork: ["480x480": video.thumbnailURL?.absoluteString], duration: video.duration, is_streamable: true)
            }
        } catch {
            guard requestID == id, !Task.isCancelled else { return }
            tracks = []; catalogError = "SmartTube search: " + error.localizedDescription
        }
    }
    func play(_ track: Track, from list: [Track]? = nil) {
        resolutionTask?.cancel(); cancelWatchdog(); itemObserver?.invalidate(); error = nil; preparing = false; wantsPlayback = false; videoSelection = nil
        player.pause(); player.replaceCurrentItem(with: nil); playing = false
        let token = UUID(); playbackRequest = token
        current = track; elapsed = 0; duration = track.duration ?? 0; updateInfo()
        if let list { queue = list }; if queue.isEmpty { queue = [track] }
        guard track.is_streamable == true else { error = "Lagu tidak tersedia untuk streaming."; return }
        if track.id.hasPrefix("local:") {
            guard let url = store.url(for: track) else { failPlayback("File offline tidak ditemukan."); return }
            startAudio(track, url: url); return
        }
        guard !offlineMode, networkAvailable else { error = "Mode offline: pilih lagu dari Unduhan."; return }
        if track.id.hasPrefix("yt:") {
            if !authorizedNativeAudio {
                pause(); player.replaceCurrentItem(with: nil); current = nil
                MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
                videoSelection = track
                return
            }
            player.pause(); player.replaceCurrentItem(with: nil); playing = false
            current = track; elapsed = 0; duration = 0; preparing = true; wantsPlayback = true; armWatchdog(token); updateInfo()
            let videoID = String(track.id.dropFirst(3))
            resolutionTask = Task { @MainActor [weak self] in
                do {
                    guard let api = self?.smartTube else { return }
                    let info = try await api.fetchPlayerInfo(videoId: videoID)
                    guard let audioURL = info.bestAdaptiveAudioURL, audioURL.scheme == "https" else { throw APIProblem(message: "SmartTube tidak mengembalikan audio MP4 yang dapat diputar. Gunakan video resmi atau audio lokal berizin.") }
                    guard let self, self.playbackRequest == token, !Task.isCancelled else { return }
                    self.startAudio(track, url: audioURL)
                } catch {
                    guard let self, self.playbackRequest == token, !Task.isCancelled else { return }
                    self.openOfficialVideo()
                }
            }
            return
        }
        error = "Sumber lagu lama tidak tersedia pada versi YouTube ini."
    }
    func openOfficialVideo() {
        guard let track = current, track.id.hasPrefix("yt:"), !offlineMode, networkAvailable else { return }
        pause(); itemObserver?.invalidate(); player.replaceCurrentItem(with: nil)
        current = nil; error = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        videoSelection = track
    }
    private func startAudio(_ track: Track, url: URL) {
        do { try AVAudioSession.sharedInstance().setCategory(.playback,mode:.default); try AVAudioSession.sharedInstance().setActive(true) } catch { failPlayback(error.localizedDescription); return }
        cancelWatchdog(); player.pause(); current = track; elapsed = 0; duration = track.duration ?? 0
        let item = AVPlayerItem(url:url); player.replaceCurrentItem(with:item)
        itemObserver = item.observe(\.status,options:[.initial,.new]) { [weak self] item,_ in DispatchQueue.main.async { guard let self, self.wantsPlayback, self.player.currentItem === item else { return }; if item.status == .failed { self.failPlayback("Streaming gagal: " + (item.error?.localizedDescription ?? "Akses audio tidak tersedia.")) } } }
        wantsPlayback = true; preparing = true; player.play(); armWatchdog(playbackRequest); updateInfo()
    }
    private func cancelWatchdog() { watchdog?.cancel(); watchdog = nil; watchdogToken = nil }
    private func armWatchdog(_ token: UUID) {
        guard watchdogToken != token else { return }
        cancelWatchdog(); watchdogToken = token
        watchdog = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: 30_000_000_000) } catch { return }
            guard let self, self.playbackRequest == token, self.wantsPlayback, self.player.timeControlStatus != .playing else { return }
            self.cancelWatchdog(); self.failPlayback("Audio belum mulai setelah 30 detik. Periksa koneksi dan coba lagi.")
        }
    }
    private func failPlayback(_ message: String) {
        if let track = current, track.id.hasPrefix("yt:"), !offlineMode, networkAvailable { openOfficialVideo(); return }
        pause(); itemObserver?.invalidate(); player.replaceCurrentItem(with: nil); error = message
    }
    func resume() {
        guard let current, videoSelection == nil else { return }
        if player.currentItem == nil || player.currentItem?.status == .failed { play(current); return }
        do { try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default); try AVAudioSession.sharedInstance().setActive(true); wantsPlayback = true; preparing = true; player.play(); armWatchdog(playbackRequest); updateInfo() } catch { failPlayback(error.localizedDescription) }
    }
    func retryCurrent() { if let track = current { play(track) } }
    func pause() { resolutionTask?.cancel(); cancelWatchdog(); playbackRequest = UUID(); wantsPlayback = false; preparing = false; player.pause(); playing = false; updateInfo() }
    func toggle() { (playing || preparing) ? pause() : resume() }
    @MainActor func importAudio(_ urls: [URL]) async {
        guard !importing else { return }; importing = true; defer { importing = false }
        var failures: [String] = []
        for url in urls {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let asset = AVURLAsset(url: url)
                let playable = try await asset.load(.isPlayable)
                let audioTracks = try await asset.loadTracks(withMediaType: .audio)
                guard playable, !audioTracks.isEmpty else { throw APIProblem(message: "File tidak memiliki audio yang dapat diputar.") }
                let assetDuration = try await asset.load(.duration)
                let seconds = assetDuration.seconds
                offlineTracks = try store.add(file: url, title: url.deletingPathExtension().lastPathComponent, artist: "Koleksi offline", duration: seconds.isFinite ? seconds : nil)
            } catch { failures.append(url.lastPathComponent + ": " + error.localizedDescription) }
        }
        if !failures.isEmpty { error = failures.joined(separator: "\n") }
    }
    @MainActor func downloadAudio(_ address: String, title: String) async {
        guard !importing else { return }
        guard let url = URL(string: address.trimmingCharacters(in: .whitespacesAndNewlines)), url.scheme == "https", url.host != nil, url.user == nil, url.password == nil else { error = "Gunakan URL HTTPS langsung ke file audio berizin."; return }
        importing = true; defer { importing = false }
        do {
            var request = URLRequest(url: url); request.timeoutInterval = 60
            let (temporary, response) = try await URLSession.shared.download(for: request)
            defer { try? FileManager.default.removeItem(at: temporary) }
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), http.url?.scheme == "https", let mime = response.mimeType?.lowercased(), mime.hasPrefix("audio/") else { throw APIProblem(message: "Server tidak mengirim file audio langsung.") }
            let types = ["audio/mpeg":"mp3", "audio/mp4":"m4a", "audio/x-m4a":"m4a", "audio/aac":"aac", "audio/wav":"wav", "audio/x-wav":"wav", "audio/flac":"flac", "audio/x-flac":"flac", "audio/aiff":"aiff"]
            let ext = types[mime] ?? url.pathExtension.lowercased()
            guard OfflineStore.extensions.contains(ext) else { throw APIProblem(message: "Format audio belum didukung.") }
            let staged = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
            try FileManager.default.moveItem(at: temporary, to: staged)
            defer { try? FileManager.default.removeItem(at: staged) }
            let asset = AVURLAsset(url: staged)
            let playable = try await asset.load(.isPlayable)
            let tracks = try await asset.loadTracks(withMediaType: .audio)
            guard playable, !tracks.isEmpty else { throw APIProblem(message: "File unduhan tidak dapat diputar.") }
            let d = try await asset.load(.duration)
            let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            offlineTracks = try store.add(file: staged, title: cleanTitle.isEmpty ? (url.deletingPathExtension().lastPathComponent.isEmpty ? "Audio offline" : url.deletingPathExtension().lastPathComponent) : cleanTitle, artist: "Koleksi offline", duration: d.seconds.isFinite ? d.seconds : nil)
        } catch { self.error = error.localizedDescription }
    }
    func removeOffline(_ track: Track) {
        if current?.id == track.id { pause(); itemObserver?.invalidate(); player.replaceCurrentItem(with: nil); current = nil; MPNowPlayingInfoCenter.default().nowPlayingInfo = nil }
        queue.removeAll { $0.id == track.id }
        do { offlineTracks = try store.remove(track); if liked(track) { favorite(track) } } catch { offlineTracks = store.load(); self.error = error.localizedDescription }
    }
    func seek(_ value: Double) { let target = max(0,min(value,duration)); player.seek(to:CMTime(seconds:target,preferredTimescale:600)); elapsed = target; updateInfo() }
    func next() { guard !queue.isEmpty else { pause(); return }; if shuffle, let t = queue.filter({$0.id != current?.id}).randomElement() { play(t); return }; let i = queue.firstIndex(where:{$0.id == current?.id}) ?? -1; play(queue[(i+1)%queue.count]) }
    func previous() { if elapsed > 3 { seek(0); return }; guard !queue.isEmpty else { return }; let i = queue.firstIndex(where:{$0.id == current?.id}) ?? 0; play(queue[(i+queue.count-1)%queue.count]) }
    func favorite(_ t: Track) { if favorites.contains(where:{$0.id == t.id}) { favorites.removeAll{$0.id == t.id} } else { favorites.append(t) }; UserDefaults.standard.set(try? JSONEncoder().encode(favorites),forKey:"youtubeFavorites") }
    func liked(_ t: Track) -> Bool { favorites.contains{$0.id == t.id} }
    private func updateInfo() { guard let t = current else { return }; MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle:t.title, MPMediaItemPropertyArtist:t.user.name, MPMediaItemPropertyPlaybackDuration:duration, MPNowPlayingInfoPropertyElapsedPlaybackTime:elapsed, MPNowPlayingInfoPropertyPlaybackRate:playing ? 1.0 : 0.0] }
}
@main struct IDADFYApp: App { @StateObject private var music = Music(); var body: some Scene { WindowGroup { Root(m:music).preferredColorScheme(.dark).tint(lime) } } }
struct Cover: View {
    let track: Track?
    var body: some View { AsyncImage(url:track?.cover) { image in image.resizable().scaledToFill() } placeholder: { ZStack { Color(white:0.15); Image(systemName:"waveform").font(.title).foregroundStyle(lime) } }.clipped() }
}
struct NeonPanel: ViewModifier {
    var tint: Color = lime
    func body(content: Content) -> some View {
        content.background(LinearGradient(colors:[tint.opacity(0.16), Color(white:0.055), tint.opacity(0.07)], startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:20))
            .overlay(RoundedRectangle(cornerRadius:20).stroke(tint.opacity(0.35),lineWidth:0.8)).shadow(color:tint.opacity(0.09),radius:12)
    }
}
struct NeonBackdrop: View {
    var body: some View { GeometryReader { g in
        ZStack(alignment:.topLeading) {
            Color.black
            Circle().fill(RadialGradient(colors:[lime.opacity(0.28),.clear],center:.center,startRadius:10,endRadius:190)).frame(width:380,height:380).offset(x:-140,y:-190)
            Ellipse().stroke(lime.opacity(0.35),lineWidth:1).frame(width:440,height:230).rotationEffect(.degrees(36)).offset(x:-100,y:-90).shadow(color:lime,radius:12)
            Circle().fill(RadialGradient(colors:[lime.opacity(0.12),.clear],center:.center,startRadius:0,endRadius:150)).frame(width:300,height:300).offset(x:g.size.width-180,y:380)
        }
    }.ignoresSafeArea().allowsHitTesting(false) }
}
enum MusicSection: String, CaseIterable { case home = "Beranda", search = "Jelajah", library = "Koleksi", settings = "Pengaturan", youtube = "YouTube"
    var icon: String { switch self { case .home: return "house.fill"; case .search: return "safari"; case .library: return "heart"; case .settings: return "gearshape"; case .youtube: return "play.rectangle.fill" } }
}
struct Root: View {
    @ObservedObject var m: Music
    @State private var query = ""
    @State private var section: MusicSection = .home
    @State private var showPlayer = false
    @State private var showAll = false
    @State private var featuredIndex = 0
    @State private var downloads = false
    @State private var showImporter = false
    @State private var showDownload = false
    @State private var downloadURL = ""
    @State private var downloadTitle = ""
    @State private var downloadPermission = false
    private var offline: Bool { m.offlineMode || !m.networkAvailable }
    private var list: [Track] { section == .library ? ((downloads || offline) ? m.offlineTracks : m.favorites) : offline ? m.offlineTracks.filter { query.isEmpty || ($0.title + " " + $0.user.name).localizedCaseInsensitiveContains(query) } : m.tracks }
    private var visibleTracks: [Track] { section == .home && !showAll ? Array(list.prefix(5)) : list }
    var body: some View {
        VStack(spacing:0) {
            header.padding(.horizontal,16).padding(.vertical,10)
            if section == .settings { ScrollView { VStack(alignment:.leading,spacing:18) { Text("Sumber musik").font(.title2.bold()); Label("YouTube · SmartTube search & audio",systemImage:"play.rectangle.fill").padding(16).modifier(NeonPanel(tint:.red)); Toggle("Audio native (konten berizin)",isOn:$m.authorizedNativeAudio).padding(16).modifier(NeonPanel()); Toggle("Mode offline",isOn:$m.offlineMode).padding(16).modifier(NeonPanel()); Text("Pencarian tidak membutuhkan API key pribadi. Preferensi audio native disimpan otomatis. Mode ini hanya untuk konten yang mengizinkan pemutaran eksternal; background YouTube tidak dijamin. Jika audio gagal, pemutar video resmi dibuka otomatis tanpa mengubah preferensi audio native.").font(.footnote).foregroundStyle(.secondary) }.frame(maxWidth:.infinity,alignment:.leading).padding(16) } }
            else {
                ScrollView { VStack(alignment:.leading,spacing:16) {
                    if offline { Label("Mode offline · koleksi tersimpan", systemImage:"wifi.slash").font(.caption).foregroundStyle(lime) }
                    if section == .library || offline {
                        if section == .library { Picker("Koleksi", selection:$downloads) { Text("Favorit").tag(false); Text("Unduhan").tag(true) }.pickerStyle(.segmented).disabled(offline) }
                        Button { showImporter = true } label: { Label(m.importing ? "Menyimpan…" : "Tambah audio offline", systemImage:"square.and.arrow.down").frame(maxWidth:.infinity).padding(12).modifier(NeonPanel()) }.disabled(m.importing)
                        if m.networkAvailable && !m.offlineMode {
                            Button { downloadPermission = false; showDownload = true } label: { Label("Unduh dari URL audio berizin", systemImage:"arrow.down.circle").frame(maxWidth:.infinity).padding(12).modifier(NeonPanel()) }.disabled(m.importing)
                        }
                        Text("Simpan file musik milik sendiri atau yang boleh diunduh melalui aplikasi Files.").font(.caption2).foregroundStyle(.secondary)
                    }
                    if section != .library { searchBar }
                    if section == .home && query.isEmpty && !offline { hero; categories }
                    HStack { Image(systemName:section == .library ? "heart" : "chart.line.uptrend.xyaxis").foregroundStyle(lime); Text(section == .library ? ((downloads || offline) ? "Unduhan" : "Koleksi favorit") : section == .home && query.isEmpty ? "Pilihan Musik" : "Hasil pencarian").font(.title3.bold()); Spacer(); if section == .home { Button(showAll ? "Ringkas" : "Lihat Semua") { showAll.toggle() }.font(.caption) } }
                    if m.busy && section != .library && !offline { ProgressView().frame(maxWidth:.infinity) }
                    if let error = m.catalogError, section != .library, !offline { Text(error).font(.caption).foregroundStyle(.secondary); Button("Coba lagi") { Task { await m.load(query) } } }
                    if list.isEmpty && (offline || (!m.busy && (section == .library || m.catalogError == nil))) { Text(offline || (section == .library && downloads) ? "Belum ada audio offline." : section == .library ? "Belum ada favorit." : "Lagu tidak ditemukan.").foregroundStyle(.secondary) }
                    LazyVStack(spacing:0) { ForEach(Array(visibleTracks.enumerated()),id:\.element.id) { index,t in HStack(spacing:8) { if section == .home { Text("\(index+1)").font(.headline).foregroundStyle(lime).frame(width:22) }; trackRow(t) }.padding(.vertical,6); if index < visibleTracks.count-1 { Divider().opacity(0.4) } } }.padding(10).modifier(NeonPanel())
                    if section == .home && query.isEmpty && !offline { featured }
                }.padding(16) }
            }
            if let t = m.current { miniPlayer(t) }
            HStack(spacing:0) { ForEach([MusicSection.home,.search,.library,.settings],id:\.self) { tab in Button { section = tab; if tab == .home { query = "" } } label: { VStack(spacing:5) { Image(systemName:tab.icon).font(.system(size:22)); Text(tab.rawValue).font(.caption2.weight(.semibold)); Capsule().fill(section == tab ? lime : .clear).frame(width:26,height:2).shadow(color:lime,radius:5) }.foregroundStyle(section == tab ? lime : .gray).frame(maxWidth:.infinity).padding(.vertical,9) }.buttonStyle(.plain) } }.background(.black.opacity(0.75))
        }.background(NeonBackdrop()).task(id: section.rawValue + "|" + query + "|" + String(offline)) { guard !offline, section == .home || section == .search else { return }; do { try await Task.sleep(nanoseconds:500_000_000); await m.load(query) } catch {} }.fileImporter(isPresented:$showImporter, allowedContentTypes:[.audio], allowsMultipleSelection:true) { result in
            switch result { case .success(let urls): Task { await m.importAudio(urls); downloads = true; section = .library }; case .failure(let error): m.error = error.localizedDescription }
        }.sheet(isPresented:$showDownload) {
            NavigationStack { Form {
                Section("Audio berizin") {
                    TextField("URL HTTPS file audio", text:$downloadURL).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Judul lagu (opsional)", text:$downloadTitle)
                    Toggle("Saya memiliki izin mengunduh audio ini", isOn:$downloadPermission)
                    Text("Hanya URL file audio langsung. Link video YouTube tidak didukung.").font(.caption)
                }
                Button("Unduh dan simpan") { let url = downloadURL; let title = downloadTitle; showDownload = false; Task { await m.downloadAudio(url, title:title); downloads = true; section = .library } }.disabled(!downloadPermission || downloadURL.isEmpty)
            }.navigationTitle("Unduhan audio").toolbar { ToolbarItem(placement:.cancellationAction) { Button("Batal") { showDownload = false } } } }
        }.sheet(isPresented:$showPlayer) { Player(m:m).fullScreenCover(item:$m.videoSelection) { track in VideoPlayback(track:track) } }.fullScreenCover(item:Binding(get:{showPlayer ? nil : m.videoSelection},set:{m.videoSelection = $0})) { track in VideoPlayback(track:track) }.alert("IDADFY",isPresented:Binding(get:{m.error != nil},set:{if !$0 {m.error = nil}})) { Button("OK",role:.cancel) { m.error = nil }; if m.current != nil && !m.playing && !m.preparing { Button("Putar ulang") { m.retryCurrent() } } } message: { Text(m.error ?? "") }
    }
    private var header: some View { HStack(spacing:8) { Image(systemName:"waveform").font(.largeTitle.bold()).foregroundStyle(lime).shadow(color:lime.opacity(0.6),radius:8); Text("IDADFY").font(.system(size:29,weight:.heavy)); Spacer(); Button { section = .search } label: { VStack(spacing:2) { Text(offline ? "OFFLINE" : "YOUTUBE").font(.caption.bold()).foregroundStyle(lime); Text("v" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")).font(.caption2).foregroundStyle(.secondary) }.padding(8).modifier(NeonPanel()) }; Button { section = .settings } label: { Image(systemName:"gearshape").padding(9).modifier(NeonPanel()) } } }
    private var hero: some View { VStack(spacing:5) { if !m.tracks.isEmpty { TabView(selection:$featuredIndex) { ForEach(Array(m.tracks.prefix(3).enumerated()),id:\.element.id) { index,t in HStack(spacing:12) { Cover(track:t).frame(width:116,height:130).clipShape(RoundedRectangle(cornerRadius:18)).shadow(color:lime.opacity(0.4),radius:10); VStack(alignment:.leading,spacing:6) { Text("RILISAN PILIHAN").font(.caption2.bold()).tracking(1).foregroundStyle(lime); Text(t.title).font(.headline.bold()).lineLimit(3); Text(t.user.name).font(.caption).foregroundStyle(.secondary).lineLimit(1); Button { m.play(t,from:m.tracks) } label: { Label("Putar Sekarang",systemImage:"play.fill").font(.caption.bold()).foregroundStyle(.black).padding(9).background(lime,in:Capsule()) }; Button { m.favorite(t) } label: { Image(systemName:m.liked(t) ? "heart.fill":"heart") } }; Spacer(minLength:0) }.padding(12).tag(index) } }.tabViewStyle(.page(indexDisplayMode:.never)).frame(height:165); HStack(spacing:5) { ForEach(0..<min(3,m.tracks.count),id:\.self) { i in Capsule().fill(i == featuredIndex ? lime : .gray.opacity(0.4)).frame(width:i == featuredIndex ? 18 : 8,height:3) } } } else { Text("Temukan musik baru").font(.title2.bold()).padding(24) } }.padding(8).modifier(NeonPanel()) }
    private var categories: some View { HStack(spacing:8) { category("Favorit","headphones",lime) { section = .library }; category("Jelajah","bolt.fill",.purple) { section = .search }; category("Trending","flame",.orange) { showAll = true; query = ""; Task { await m.load("") } }; category("Unduhan","arrow.down.circle",.cyan) { downloads = true; section = .library } } }
    private func category(_ title:String,_ icon:String,_ color:Color,action:@escaping ()->Void) -> some View { Button(action:action) { VStack(spacing:6) { Image(systemName:icon).font(.title2).foregroundStyle(color); Text(title).font(.caption2.bold()).foregroundStyle(.white) }.frame(maxWidth:.infinity).padding(.vertical,13).modifier(NeonPanel(tint:color)) }.buttonStyle(.plain) }
    private var featured: some View { VStack(alignment:.leading,spacing:10) { HStack { Image(systemName:"square.stack").foregroundStyle(lime); Text("Mix Pilihan").font(.title3.bold()) }; ScrollView(.horizontal,showsIndicators:false) { HStack(spacing:10) { ForEach(Array(m.tracks.dropFirst().prefix(8))) { t in Button { m.play(t,from:m.tracks) } label: { ZStack(alignment:.bottomLeading) { Cover(track:t).frame(width:125,height:138); LinearGradient(colors:[.clear,.black.opacity(0.95)],startPoint:.center,endPoint:.bottom); VStack(alignment:.leading,spacing:4) { Image(systemName:"play.circle.fill").foregroundStyle(lime); Text(t.title).font(.caption.bold()).lineLimit(2); Text(t.user.name).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }.padding(9) }.frame(width:125,height:138).clipShape(RoundedRectangle(cornerRadius:15)).foregroundStyle(.white) }.buttonStyle(.plain) } } } } }
    private var searchBar: some View { HStack { Image(systemName:"magnifyingglass").foregroundStyle(lime); TextField("Cari lagu atau artis",text:$query).submitLabel(.search).onSubmit { Task { await m.load(query) } }; if !query.isEmpty { Button { query = "" } label: { Image(systemName:"xmark.circle.fill") } }; Button { section = .search } label: { Image(systemName:"slider.horizontal.3") } }.padding(13).modifier(NeonPanel()) }
    private func trackRow(_ t:Track) -> some View { HStack(spacing:8) { Button { m.play(t,from:list) } label: { HStack(spacing:8) { Cover(track:t).frame(width:42,height:42).clipShape(RoundedRectangle(cornerRadius:8)); VStack(alignment:.leading,spacing:3) { Text(t.title).font(.caption.bold()).lineLimit(2); Text(t.user.name).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }; Spacer(); Image(systemName:"play.fill").foregroundStyle(lime) }.foregroundStyle(.white) }.buttonStyle(.plain); Button { m.favorite(t) } label: { Image(systemName:m.liked(t) ? "heart.fill":"heart").foregroundStyle(m.liked(t) ? lime : .white) }.buttonStyle(.plain); if t.id.hasPrefix("local:") { Button(role:.destructive) { m.removeOffline(t) } label: { Image(systemName:"trash").foregroundStyle(.secondary) }.buttonStyle(.plain) } } }
    private func miniPlayer(_ t:Track) -> some View { VStack(spacing:6) { HStack(spacing:10) { Button { showPlayer = true } label: { HStack { Cover(track:t).frame(width:44,height:44).clipShape(RoundedRectangle(cornerRadius:9)); VStack(alignment:.leading,spacing:3) { Text(t.title).font(.caption.bold()).lineLimit(1); Text(t.user.name).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }; Spacer() }.foregroundStyle(.white) }.buttonStyle(.plain); Button { m.previous() } label: { Image(systemName:"backward.end.fill") }; Button { m.toggle() } label: { Image(systemName:m.preparing ? "hourglass" : m.playing ? "pause.fill":"play.fill").frame(width:40,height:40).overlay(Circle().stroke(lime,lineWidth:2)).foregroundStyle(lime).shadow(color:lime.opacity(0.6),radius:5) }; Button { m.next() } label: { Image(systemName:"forward.end.fill") } }; GeometryReader { g in ZStack(alignment:.leading) { Capsule().fill(.white.opacity(0.12)); Capsule().fill(lime).frame(width:g.size.width * CGFloat(min(1,max(0,m.elapsed / max(1,m.duration))))) } }.frame(height:3) }.padding(10).modifier(NeonPanel()).padding(.horizontal,10).padding(.bottom,5) }
}
struct Player: View {
    @ObservedObject var m: Music
    @Environment(\.dismiss) private var dismiss
    func time(_ s:Double) -> String { let n = Int(max(0,s)); return String(format:"%d:%02d",n/60,n%60) }
    var body: some View { VStack(spacing:22) {
        HStack { Button { dismiss() } label: { Image(systemName:"chevron.down") }; Spacer(); Text("NOW PLAYING").font(.caption.bold()); Spacer(); if let t = m.current { Button { m.favorite(t) } label: { Image(systemName:m.liked(t) ? "heart.fill":"heart") } } }
        Spacer(); Cover(track:m.current).aspectRatio(1,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:24))
        Text(m.current?.title ?? "").font(.title.bold()).multilineTextAlignment(.center); Text(m.current?.user.name ?? "").foregroundStyle(.secondary)
        Slider(value:Binding(get:{min(m.elapsed,max(m.duration,1))},set:{m.seek($0)}),in:0...max(m.duration,1)); HStack { Text(time(m.elapsed)); Spacer(); Text(time(m.duration)) }.font(.caption).foregroundStyle(.secondary)
        HStack { Button { m.shuffle.toggle() } label: { Image(systemName:"shuffle").foregroundStyle(m.shuffle ? lime : .gray) }; Spacer(); Button { m.previous() } label: { Image(systemName:"backward.end.fill") }; Spacer(); Button { m.toggle() } label: { Image(systemName:m.preparing ? "hourglass" : m.playing ? "pause.fill":"play.fill").foregroundStyle(.black).frame(width:72,height:72).background(lime,in:Circle()) }; Spacer(); Button { m.next() } label: { Image(systemName:"forward.end.fill") }; Spacer(); Button { m.repeatOne.toggle() } label: { Image(systemName:"repeat.1").foregroundStyle(m.repeatOne ? lime : .gray) } }.font(.title2)
        Spacer(); Text(m.current?.id.hasPrefix("local:") == true ? "Audio offline" : "YouTube · audio berizin").font(.caption).foregroundStyle(.secondary)
    }.padding(26).background(NeonBackdrop()) }
}
