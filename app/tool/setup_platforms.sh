#!/usr/bin/env bash
# Generates the android/ ios/ web/ folders (flutter create never overwrites existing
# files) and applies the tweaks a local-HTTP + image-picker app needs. Safe to re-run.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "▶ flutter create (android, ios, web)"
flutter create --platforms=android,ios,web --org dev.settleup --project-name settle_up . >/dev/null

# ---------- Android: allow http:// to the local server ----------
MANIFEST=android/app/src/main/AndroidManifest.xml
if ! grep -q 'android.permission.INTERNET' "$MANIFEST"; then
  sed -i.bak 's#<manifest xmlns:android="http://schemas.android.com/apk/res/android">#<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n    <uses-permission android:name="android.permission.INTERNET"/>#' "$MANIFEST"
fi
if ! grep -q 'usesCleartextTraffic' "$MANIFEST"; then
  sed -i.bak 's#<application#<application\n        android:usesCleartextTraffic="true"#' "$MANIFEST"
fi
rm -f "$MANIFEST.bak"
echo "  ✓ Android: INTERNET permission + cleartext HTTP enabled"

# ---------- iOS: photo/camera permissions + local HTTP ----------
PLIST=ios/Runner/Info.plist
if [ -f "$PLIST" ] && command -v /usr/libexec/PlistBuddy >/dev/null 2>&1; then
  PB=/usr/libexec/PlistBuddy
  $PB -c "Print :NSPhotoLibraryUsageDescription" "$PLIST" >/dev/null 2>&1 || \
    $PB -c "Add :NSPhotoLibraryUsageDescription string 'Attach receipt photos to expenses'" "$PLIST"
  $PB -c "Print :NSCameraUsageDescription" "$PLIST" >/dev/null 2>&1 || \
    $PB -c "Add :NSCameraUsageDescription string 'Take photos of receipts'" "$PLIST"
  $PB -c "Print :NSAppTransportSecurity" "$PLIST" >/dev/null 2>&1 || {
    $PB -c "Add :NSAppTransportSecurity dict" "$PLIST"
    # Local development only: allows http:// to localhost and your Mac's LAN IP
    $PB -c "Add :NSAppTransportSecurity:NSAllowsArbitraryLoads bool true" "$PLIST"
    $PB -c "Add :NSAppTransportSecurity:NSAllowsLocalNetworking bool true" "$PLIST"
  }
  echo "  ✓ iOS: photo/camera usage strings + local HTTP allowed"
fi

echo "▶ flutter pub get"
flutter pub get >/dev/null
echo "✓ Platforms ready. Try: flutter run -d chrome"
