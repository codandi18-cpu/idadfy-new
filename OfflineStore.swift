import Foundation

struct OfflineStore {
    let directory: URL
    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("OfflineAudio", isDirectory: true)
    }
    private var manifest: URL { directory.appendingPathComponent("library.json") }
    static let extensions = Set(["mp3", "m4a", "aac", "wav", "aiff", "aif", "caf", "flac", "mp4"])
    func url(for track: Track) -> URL? {
        guard track.id.hasPrefix("local:"), let name = track.id.split(separator: ":", maxSplits: 1).last,
              !name.contains("/"), !name.contains("\\"), name != ".", name != ".." else { return nil }
        let url = directory.appendingPathComponent(String(name))
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
    func load() -> [Track] {
        guard let data = try? Data(contentsOf: manifest), let tracks = try? JSONDecoder().decode([Track].self, from: data) else { return [] }
        return tracks.filter { url(for: $0) != nil }
    }
    func save(_ tracks: [Track]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(tracks).write(to: manifest, options: .atomic)
    }
    func add(file: URL, title: String, artist: String, duration: Double?) throws -> [Track] {
        let ext = file.pathExtension.lowercased()
        guard Self.extensions.contains(ext) else { throw APIProblem(message: "Format audio tidak didukung.") }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = UUID().uuidString + "." + ext
        let destination = directory.appendingPathComponent(name)
        try FileManager.default.copyItem(at: file, to: destination)
        let track = Track(id: "local:" + name, title: title, user: .init(name: artist), artwork: nil, duration: duration, is_streamable: true)
        let updated = load() + [track]
        do { try save(updated) } catch { try? FileManager.default.removeItem(at: destination); throw error }
        return updated
    }
    func remove(_ track: Track) throws -> [Track] {
        let updated = load().filter { $0.id != track.id }
        try save(updated)
        if let file = url(for: track) { try FileManager.default.removeItem(at: file) }
        return updated
    }
}
