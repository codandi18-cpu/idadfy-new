import SwiftUI

enum Theme {
    static let accent = Color(red: 0.55, green: 0.80, blue: 0.10)
    static let accentBright = Color(red: 0.72, green: 1.0, blue: 0.20)
    static let card = Color(white: 0.09)
    static let stroke = accent.opacity(0.25)
    static let bg = LinearGradient(
        colors: [Color(red: 0.08, green: 0.12, blue: 0.02), .black],
        startPoint: .topLeading, endPoint: .center)
}

struct Cover: View {
    let url: URL?
    var size: CGFloat = 52
    var body: some View {
        AsyncImage(url: url) { img in
            img.resizable().scaledToFill()
        } placeholder: {
            ZStack {
                Color(white: 0.1)
                Image(systemName: "waveform").foregroundColor(Theme.accent)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.2))
    }
}
