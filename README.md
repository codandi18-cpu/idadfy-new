# IDADFY 0.4.10 (build 18)
Neon Glass UI retained. iOS 17+. SmartTube search and experimental direct audio for content permitting external playback; YouTubeKit dependency removed. Only a normal player-info request and direct audio MP4 URL are used; no additional token or restriction workarounds. Some or all streams may fail. Official visible video remains an option when native audio is off. Offline: Koleksi > Unduhan, import personal audio or authorized direct audio URLs. Native preference remains persisted. No automatic YouTube downloads.

Windows: install Git for Windows if needed. Run UPDATE-GITHUB.bat from extracted folder. It clones the existing main branch into a temporary folder, replaces only the app source, vendor, tests, project config and iOS workflow, shows the diff, asks confirmation before commit/push. Other repository files are left alone. Then run the new Build IDADFY 0.4.10 (clean) workflow on main; download IDADFY-v0.4.10-unsigned, containing IDADFY-0.4.10-build18.ipa. CI checks version and build number. Sign with authorized credentials. No private credentials included.

Bundled SmartTube core GPL-3.0: retain license and meet distribution obligations. Linux checks are not an iOS build or playback test.

0.4.10: if native stream resolution or playback fails, the official video player opens automatically without changing the persistent native preference. No decryption support added. Official video requires foreground playback and a user tap.

0.4.10: watchdog uses one deadline per playback attempt rather than resetting on repeated buffering notifications; resets when native audio starts, ignores failures after pause, clears stale video selection when a new track is selected, and sets current metadata before validation. No stream decryption or access-restriction workaround added. Official player may require a tap and foreground playback.

Build metadata fix: explicit Info.plist version fields and Xcode build settings; update script replaces both ios.yml and build-final.yml. Run only IDADFY FINAL BUILD - 0.4.10 FIX, not build-v047. Verify checks the metadata inside the ZIP and the executable, with explicit errors. No playback changes. Windows updater and macOS build not tested here.
