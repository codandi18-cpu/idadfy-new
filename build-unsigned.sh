#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
xcodegen generate
xcodebuild -project IDADFY.xcodeproj -scheme IDADFY -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath build MARKETING_VERSION=0.4.10 CURRENT_PROJECT_VERSION=18 CODE_SIGNING_ALLOWED=NO build
rm -rf output
mkdir -p output/Payload
cp -R build/Build/Products/Release-iphoneos/IDADFY.app output/Payload/
# Check the real metadata before packaging; do not publish a mislabeled app.
python3 - <<'VERIFY'
import plistlib
from pathlib import Path
p = Path('output/Payload/IDADFY.app/Info.plist')
info = plistlib.loads(p.read_bytes())
actual = (str(info.get('CFBundleShortVersionString')), str(info.get('CFBundleVersion')))
print('Actual IPA metadata:', actual, flush=True)
if actual != ('0.4.10', '18'):
    raise SystemExit(f'Unexpected metadata: {actual}; expected 0.4.10 / 18')
VERIFY
(cd output && zip -qr IDADFY-0.4.10-build18.ipa Payload)
echo 'Unsigned IPA: output/IDADFY-0.4.10-build18.ipa (requires signing before installation)'
