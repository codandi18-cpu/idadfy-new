import Foundation
struct Track: Codable, Identifiable, Equatable {
    struct Artist: Codable, Equatable { let name: String }
    let id: String
    let title: String
    let user: Artist
    let artwork: [String:String?]?
    let duration: Double?
    let is_streamable: Bool?
    enum CodingKeys: String, CodingKey { case id,title,user,artwork,duration,is_streamable }
    private enum ArtworkKeys: String, CodingKey {
        case small = "150x150", medium = "480x480", large = "1000x1000"
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        guard !id.isEmpty else { throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Empty track ID") }
        title = (try? c.decode(String.self, forKey: .title)) ?? "Tanpa judul"
        user = (try? c.decode(Artist.self, forKey: .user)) ?? Artist(name: "Artis tidak diketahui")
        if let art = try? c.nestedContainer(keyedBy: ArtworkKeys.self, forKey: .artwork) {
            var images: [String:String?] = [:]
            for key in [ArtworkKeys.small, .medium, .large] {
                if let value = try? art.decode(String.self, forKey: key) { images[key.rawValue] = value }
            }
            artwork = images
        } else { artwork = nil }
        duration = (try? c.decode(Double.self, forKey: .duration)) ?? (try? c.decode(String.self, forKey: .duration)).flatMap(Double.init)
        is_streamable = try? c.decode(Bool.self, forKey: .is_streamable)
    }
    init(id: String, title: String, user: Artist, artwork: [String:String?]?, duration: Double?, is_streamable: Bool?) {
        self.id = id; self.title = title; self.user = user; self.artwork = artwork; self.duration = duration; self.is_streamable = is_streamable
    }
    var cover: URL? {
        for size in ["480x480", "150x150", "1000x1000"] {
            if let value = artwork?[size] ?? nil, let url = URL(string: value), url.scheme == "https" { return url }
        }
        return nil
    }
}
struct APIProblem: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
struct Catalog {
    let data: [Track]
    let skipped: Int
    static func parse(_ bytes: Data) throws -> Catalog {
        let root: Any
        do { root = try JSONSerialization.jsonObject(with: bytes, options: [.fragmentsAllowed]) }
        catch { throw APIProblem(message: "Respons bukan JSON (\(bytes.count) byte): \(String(decoding: bytes.prefix(140), as: UTF8.self))") }
        let rows: [Any]
        if let array = root as? [Any] { rows = array }
        else if let object = root as? [String: Any], let array = object["data"] as? [Any] { rows = array }
        else { throw APIProblem(message: "JSON tidak berisi daftar data. Field: \((root as? [String: Any])?.keys.sorted().joined(separator: ", ") ?? "bukan objek")") }
        var result: [Track] = []
        var seen = Set<String>()
        var skipped = 0
        for row in rows {
            guard let raw = row as? [String: Any], let id = raw["id"] as? String, !id.isEmpty else { skipped += 1; continue }
            let title = raw["title"] as? String ?? "Tanpa judul"
            let user = raw["user"] as? [String: Any]
            let artist = user?["name"] as? String ?? user?["handle"] as? String ?? "Artis tidak diketahui"
            let artwork = (raw["artwork"] as? [String: Any] ?? [:]).compactMapValues { $0 as? String }
            let duration = (raw["duration"] as? NSNumber)?.doubleValue ?? (raw["duration"] as? String).flatMap(Double.init)
            // Only list tracks explicitly marked streamable; exclude gated tracks.
            guard raw["is_streamable"] as? Bool == true, raw["is_stream_gated"] as? Bool != true else { skipped += 1; continue }
            guard seen.insert(id).inserted else { continue }
            result.append(Track(id: id, title: title, user: .init(name: artist), artwork: artwork.mapValues { Optional($0) }, duration: duration, is_streamable: true))
        }
        if !rows.isEmpty && result.isEmpty { throw APIProblem(message: "JSON valid: \(rows.count) entri, tetapi tidak ada lagu gratis dengan ID dan izin streaming valid.") }
        return Catalog(data: result, skipped: skipped)
    }
}
