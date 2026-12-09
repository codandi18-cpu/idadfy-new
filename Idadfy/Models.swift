import Foundation

struct Song: Identifiable, Codable, Hashable {
    let id: String          // YouTube videoId
    let title: String
    let artist: String
    let thumbnail: URL?
    let duration: String?
}
