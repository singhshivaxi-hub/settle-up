# Windows version of setup_platforms.sh: generates android/ ios/ web/ (never overwrites
# existing files) and lets Android talk to the local http:// server. Safe to re-run.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

Write-Host '> flutter create (android, ios, web)'
flutter create --platforms=android,ios,web --org dev.settleup --project-name settle_up . | Out-Null

$manifest = 'android\app\src\main\AndroidManifest.xml'
$xml = Get-Content $manifest -Raw
if ($xml -notmatch 'android.permission.INTERNET') {
  $xml = $xml -replace '(<manifest[^>]*>)', "`$1`r`n    <uses-permission android:name=""android.permission.INTERNET""/>"
}
if ($xml -notmatch 'usesCleartextTraffic') {
  $xml = $xml -replace '<application', "<application`r`n        android:usesCleartextTraffic=""true"""
}
Set-Content $manifest $xml -NoNewline
Write-Host '  OK  Android: INTERNET permission + cleartext HTTP enabled'
Write-Host '  (iOS apps can only be built on a Mac; the ios folder is generated so the repo stays the same.)'

Write-Host '> flutter pub get'
flutter pub get | Out-Null
Write-Host 'Platforms ready. Try: flutter run -d chrome'
