Add-Type -AssemblyName System.Windows.Forms
Add-Type -Namespace Win -Name C -MemberDefinition '[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r); [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int hgt, bool repaint); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n); [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }'
$proc = Get-Process qemu-system-x86_64 -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like 'Android Emulator*' } | Select-Object -First 1
if (-not $proc) { Write-Output 'Chưa thấy cửa sổ máy ảo.'; exit 1 }
$h = $proc.MainWindowHandle
[Win.C]::ShowWindow($h, 9) | Out-Null
$r = New-Object Win.C+RECT
[Win.C]::GetWindowRect($h, [ref]$r) | Out-Null
$w = $r.Right - $r.Left; $ht = $r.Bottom - $r.Top
$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$x = $wa.Left + [int](($wa.Width - $w) / 2)
$y = $wa.Top + [int](($wa.Height - $ht) / 2)
[Win.C]::MoveWindow($h, $x, $y, $w, $ht, $true) | Out-Null