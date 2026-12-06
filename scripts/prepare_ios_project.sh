#!/usr/bin/env bash
set -euo pipefail

# Consistently generate the native iOS Runner from the tracked Flutter source.
# The repository originally contains no ios/ folder.
flutter create . --platforms=ios --project-name=blitz_app --org=de.walectra

project="ios/Runner.xcodeproj/project.pbxproj"
if [[ ! -f "$project" ]]; then
  echo "Flutter did not generate an Xcode project" >&2
  exit 1
fi

# The bundle identifier is a long-term public identifier; do not change after
# registering de.walectra.blitz in App Store Connect.
python3 - <<'PY'
from pathlib import Path
import plistlib
pbx = Path('ios/Runner.xcodeproj/project.pbxproj')
data = pbx.read_text()
data = data.replace('de.walectra.blitzApp', 'de.walectra.blitz')
# On some Flutter versions the generated product uses a lowercase app suffix.
data = data.replace('de.walectra.blitz_app', 'de.walectra.blitz')
if 'PRODUCT_BUNDLE_IDENTIFIER = de.walectra.blitz;' not in data:
    raise SystemExit('Expected iOS bundle id missing after configuration')
pbx.write_text(data)

path = Path('ios/Runner/Info.plist')
info = plistlib.loads(path.read_bytes())
info['CFBundleDisplayName'] = 'BLITZ'
info['CFBundleName'] = 'BLITZ'
info['NSBluetoothAlwaysUsageDescription'] = 'BLITZ verwendet Bluetooth zur lokalen Einrichtung deiner Wallbox.'
info['NSBluetoothPeripheralUsageDescription'] = 'BLITZ verwendet Bluetooth zur lokalen Einrichtung deiner Wallbox.'
info['NSCameraUsageDescription'] = 'BLITZ benötigt die Kamera, um den QR-Code deiner Wallbox einzulesen. In der Demo werden keine Codes übernommen.'
# Required by Apple for the photo-picker API referenced by the QR scanner dependency.
info['NSPhotoLibraryUsageDescription'] = 'BLITZ kann einen QR-Code aus einem gespeicherten Bild lesen, wenn du ein Bild auswählst. Im Demo-Modus werden keine Fotos ausgelesen oder übertragen.'
path.write_bytes(plistlib.dumps(info))
PY

echo "Prepared iOS bundle: de.walectra.blitz"
