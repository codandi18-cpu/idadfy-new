import SwiftUI

struct SettingsView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Tentang") {
                    LabeledContent("Versi", value: "0.1.0")
                    LabeledContent("Sumber", value: "YouTubeKit (on-device)")
                }
                Section {
                    Text("Aplikasi ini hanya untuk penggunaan pribadi. Sering rusak saat YouTube mengubah sistemnya; perbarui paket YouTubeKit bila lagu gagal diputar.")
                        .font(.footnote).foregroundColor(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Pengaturan")
        }
    }
}
