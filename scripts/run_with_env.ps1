$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$envFile = Join-Path $projectRoot '.env'

if (-not (Test-Path $envFile)) {
  throw "Khong tim thay $envFile. Copy .env.example thanh .env va dien gia tri that."
}

$defines = @()
foreach ($line in Get-Content $envFile) {
  $trimmed = $line.Trim()
  if ($trimmed -eq '' -or $trimmed.StartsWith('#')) { continue }
  $parts = $trimmed -split '=', 2
  if ($parts.Count -ne 2) { continue }
  $defines += "--dart-define=$($parts[0].Trim())=$($parts[1].Trim())"
}

Set-Location $projectRoot
flutter run @defines @args
