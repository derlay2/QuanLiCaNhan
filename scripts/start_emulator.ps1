# Start the Android emulator so its window always fits on screen.
#
# Root cause: the emulator picks a window scale from the device resolution
# (2992 px tall). That window is ~863 px tall, but the Windows work area is
# ~816 px (taskbar excluded), and the saved window position can be off-screen.
# The emulator reads window.* from emulator-user.ini at launch, but rewrites
# that file when it exits, so this script writes the file while the emulator
# is stopped and then launches it.
#
# Usage: powershell -ExecutionPolicy Bypass -File scripts/start_emulator.ps1
param(
    [string]$Avd = 'Pixel_8_Pro',
    [double]$Scale = 0.2
)

$ErrorActionPreference = 'Stop'

if (Get-Process qemu-system-x86_64 -ErrorAction SilentlyContinue) {
    Write-Output 'Emulator is running. Close it first: it rewrites its settings on exit.'
    exit 1
}

Add-Type -AssemblyName System.Windows.Forms
$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk\emulator\emulator.exe'
$iniPath = Join-Path $env:USERPROFILE ('.android\avd\' + $Avd + '.avd\emulator-user.ini')

# Window is about 2992 * scale + 115 px tall (toolbar). Center it in the work area.
$height = [int](2992 * $Scale) + 115
$width = [int](1344 * $Scale)
$x = $wa.Left + [int](($wa.Width - $width) / 2)
$y = $wa.Top + [int](($wa.Height - $height) / 2)

$lines = @()
if (Test-Path $iniPath) {
    $lines = @(Get-Content $iniPath | Where-Object { $_ -notmatch '^window\.(x|y|scale) =' })
}
$lines += ('window.x = ' + $x)
$lines += ('window.y = ' + $y)
$lines += ('window.scale = ' + $Scale.ToString('0.000000', [System.Globalization.CultureInfo]::InvariantCulture))
Set-Content -Path $iniPath -Value $lines -Encoding ascii

Start-Process -FilePath $sdk -ArgumentList @('-avd', $Avd)
Write-Output ('Started ' + $Avd + ' at scale ' + $Scale + ', position (' + $x + ',' + $y + '), height about ' + $height + ' px.')
