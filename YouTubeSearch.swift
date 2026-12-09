import SwiftUI
import WebKit

struct EmbeddedVideo: UIViewRepresentable {
    let videoID: String
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.allowsPictureInPictureMediaPlayback = false
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.scrollView.isScrollEnabled = false
        let origin = "https://\(Bundle.main.bundleIdentifier ?? "com.idadfy.music")"
        if videoID.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil,
           URL(string: origin) != nil {
            let html = """
            <!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="referrer" content="strict-origin-when-cross-origin"></head><body style="margin:0;background:#000"><div id="player"></div><script src="https://www.youtube.com/iframe_api"></script><script>function onYouTubeIframeAPIReady(){new YT.Player('player',{width:'100%',height:230,videoId:'\(videoID)',playerVars:{playsinline:1,autoplay:0,origin:'\(origin)'}});}</script></body></html>
            """
            view.loadHTMLString(html, baseURL: URL(string: origin))
        }
        return view
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    static func dismantleUIView(_ uiView: WKWebView, coordinator: ()) { uiView.stopLoading(); uiView.loadHTMLString("", baseURL: nil) }
}


struct VideoPlayback: View {
    let track: Track
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    var body: some View {
        VStack(spacing: 16) {
            HStack { Text(track.title).font(.headline); Spacer(); Button("Tutup") { dismiss() } }
            if phase == .active { EmbeddedVideo(videoID: String(track.id.dropFirst(3))).aspectRatio(16/9,contentMode:.fit) }
            Text(track.user.name).foregroundStyle(.secondary)
            Text("Pemutaran video resmi YouTube; iklan dan pembatasan platform tetap berlaku.").font(.caption).foregroundStyle(.secondary)
            Spacer()
        }.padding(20).background(NeonBackdrop())
    }
}
