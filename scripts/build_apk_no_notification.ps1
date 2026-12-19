# Build APK phat hanh KHONG co quyen doc thong bao (an muc Gmail trong app).
$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$envFile = Join-Path $projectRoot '.env'

if (-not (Test-Path $envFile)) {
  throw "Khong tim thay $envFile. Copy .env.example thanh .env va dien gia tri that."
}
if (-not (Test-Path (Join-Path $projectRoot 'android/key.properties'))) {
  throw 'Thieu android/key.properties: APK se bi ky bang khoa debug. Dung build.'
}

Set-Location $projectRoot
flutter build apk --release "--dart-define-from-file=$envFile" --dart-define=NOTIFICATION_ACCESS=false @args
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$output = Join-Path $projectRoot 'build/app/outputs/flutter-apk'
$target = Join-Path $output 'QuanLiCaNhan-khong-doc-thong-bao.apk'
Copy-Item (Join-Path $output 'app-release.apk') $target -Force
Write-Host "Da tao $target"
