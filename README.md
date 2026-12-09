# IDADFY

Pemutar musik iOS (SwiftUI) dengan stream audio YouTube langsung di perangkat lewat
[YouTubeKit](https://github.com/b5i/YouTubeKit). Tanpa server, tanpa API key, ada background playback
dan kontrol di lock screen.

> **Hanya untuk pemakaian pribadi.** Mengambil stream dari YouTube melanggar ToS YouTube dan app
> seperti ini tidak bisa masuk App Store. Sering rusak saat YouTube berubah; bila lagu gagal diputar,
> perbarui YouTubeKit.

## Cara build tanpa Mac (GitHub Actions)
1. Upload semua isi folder ini ke repo GitHub (branch `main`).
2. Tab **Actions** -> workflow **Build IPA** jalan otomatis (atau *Run workflow*).
3. Setelah selesai, unduh artifact **Idadfy-ipa** -> ekstrak `Idadfy.ipa`.
4. Install ke iPhone dengan **Sideloadly**, **AltStore** atau **SideStore** (Apple ID gratis, berlaku 7 hari).

## Cara build dengan Mac
```
brew install xcodegen
xcodegen generate
open Idadfy.xcodeproj
```
Pilih Team di *Signing & Capabilities*, lalu Run.

## Struktur
- `YouTubeService.swift` pencarian + resolve URL audio
- `AudioPlayerManager.swift` AVPlayer, antrean, background audio, remote command
- `*View.swift` UI bertema hijau IDADFY

## Paket perbaikan build
- Ekstrak ZIP dan upload `project.yml`, folder `Idadfy/`, dan `.github/workflows/build.yml` langsung pada root repo `codandi18-cpu/idadfy-new`. Jangan upload folder pembungkus atau gabungkan dengan proyek IDADFY lama.
- Ganti isi workflow lama dengan workflow pada paket ini. Jalankan `IDADFY NEW - Clean Build` secara manual dari branch main.
- Artifact `IDADFY-NEW-IPA` berisi `Idadfy.ipa`. Artifact `IDADFY-build-logs` berisi log diagnostik.
- Perbaikan terbatas pada konfigurasi build dan import Combine; desain dan layanan streaming asli tidak diubah. Kompilasi Xcode dan pemutaran belum diuji.
