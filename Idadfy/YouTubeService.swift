import Foundation
import YouTubeKit

enum ServiceError: LocalizedError {
    case noAudio
    var errorDescription: String? {
        switch self {
        case .noAudio: return "Stream audio tidak ditemukan untuk lagu ini."
        }
    }
}

final class YouTubeService {
    static let shared = YouTubeService()
    private let model = YouTubeModel()

    func search(_ query: String) async throws -> [Song] {
        let response = try await SearchResponse.sendThrowingRequest(
            youtubeModel: model, data: [.query: query])
        return response.results.compactMap { item -> Song? in
            guard let v = item as? YTVideo else { return nil }
            return Song(
                id: v.videoId,
                title: v.title ?? "Tanpa judul",
                artist: v.channel?.name ?? "Unknown",
                thumbnail: v.thumbnails.last?.url
                    ?? URL(string: "https://i.ytimg.com/vi/\(v.videoId)/hqdefault.jpg"),
                duration: v.timeLength)
        }
    }

    /// Ambil URL audio yang sudah di-decipher oleh YouTubeKit.
    func audioURL(for videoId: String) async throws -> URL {
        let video = YTVideo(videoId: videoId)
        let info = try await video.fetchStreamingInfosWithDownloadFormatsThrowing(youtubeModel: model)
        let audios = info.downloadFormats
            .compactMap { $0 as? AudioOnlyFormat }
            .filter { $0.url != nil }
        // Utamakan m4a/AAC karena paling kompatibel dengan AVPlayer.
        let m4a = audios.filter { ($0.mimeType ?? "").contains("mp4") }
        let pool = m4a.isEmpty ? audios : m4a
        guard let best = pool.max(by: { ($0.averageBitrate ?? 0) < ($1.averageBitrate ?? 0) }),
              let url = best.url else { throw ServiceError.noAudio }
        return url
    }
}
