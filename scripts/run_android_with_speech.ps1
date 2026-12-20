$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$backendRoot = Join-Path $projectRoot 'backend'
$python = Join-Path $backendRoot '.venv\Scripts\python.exe'
$deviceId = 'R58RC4K4DFE'
$healthUrl = 'http://127.0.0.1:8000/health'

if (-not (Test-Path $python)) {
  throw "Khong tim thay Python backend: $python"
}

$ready = $false
try {
  $health = Invoke-RestMethod $healthUrl -TimeoutSec 3
  $ready = $health.ready -eq $true
} catch {
  $ready = $false
}

if (-not $ready) {
  $stdoutLogPath = Join-Path $backendRoot 'speech-api.stdout.log'
  $stderrLogPath = Join-Path $backendRoot 'speech-api.stderr.log'
  Start-Process `
    -FilePath $python `
    -ArgumentList '-u -m uvicorn main:app --host 0.0.0.0 --port 8000 --log-level info' `
    -WorkingDirectory $backendRoot `
    -RedirectStandardOutput $stdoutLogPath `
    -RedirectStandardError $stderrLogPath | Out-Null

  Write-Host 'Dang khoi dong Speech API va nap model PhoWhisper...'
  for ($attempt = 0; $attempt -lt 180; $attempt++) {
    Start-Sleep -Seconds 1
    try {
      $health = Invoke-RestMethod $healthUrl -TimeoutSec 3
      if ($health.ready -eq $true) {
        $ready = $true
        break
      }
    } catch {
      # Backend is still starting.
    }
  }
}

if (-not $ready) {
  throw "Speech API chua san sang. Xem log: $backendRoot\speech-api.stderr.log"
}

# Cổng trên điện thoại trùng cổng backend (8000) để dễ đối chiếu với báo cáo.
adb reverse --remove tcp:8000 2>$null
adb reverse tcp:8000 tcp:8000 | Out-Null
Write-Host 'Speech API san sang. Dang chay Flutter tren dien thoai...'

Set-Location $projectRoot
flutter run -d $deviceId
