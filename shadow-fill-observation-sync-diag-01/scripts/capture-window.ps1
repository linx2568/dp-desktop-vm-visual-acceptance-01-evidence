param(
    [Parameter(Mandatory=$true)][int]$ProcId,
    [Parameter(Mandatory=$true)][string]$Out
)

# Isolated window capture helper (proven GPUI route). PrintWindow flag 3 =
# PW_CLIENTONLY(1) | PW_RENDERFULLCONTENT(2); rect scaled by the window DPI so
# the bitmap matches the physical GPUI client. Runs as its own short-lived
# process; the caller enforces a timeout.
Add-Type -AssemblyName System.Drawing
$proc = Get-Process -Id $ProcId -ErrorAction Stop
$hwnd = $proc.MainWindowHandle
if ($hwnd -eq [IntPtr]::Zero) { throw "no main window handle for pid $ProcId" }
Add-Type -TypeDefinition @'
using System;using System.Runtime.InteropServices;
public class WC3 {
 [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
 [DllImport("user32.dll")] public static extern IntPtr GetWindowDC(IntPtr h);
 [DllImport("user32.dll")] public static extern int ReleaseDC(IntPtr h, IntPtr dc);
 [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
 [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
 public struct RECT{public int L,T,R,B;}
}
'@
$r = New-Object WC3+RECT
[WC3]::GetWindowRect($hwnd,[ref]$r) | Out-Null
$dpi = [WC3]::GetDpiForWindow($hwnd)
$scale = $dpi / 96.0
$w = [int][Math]::Round(($r.R - $r.L) * $scale)
$h = [int][Math]::Round(($r.B - $r.T) * $scale)
$bmp = New-Object System.Drawing.Bitmap $w,$h
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.ScaleTransform($scale,$scale)
$dc = $g.GetHdc()
[WC3]::PrintWindow($hwnd,$dc,3) | Out-Null
$g.ReleaseHdc($dc)
$dir = Split-Path $Out -Parent
if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
$bmp.Save($Out,[System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose();$bmp.Dispose()
"saved=$Out size=${w}x${h} dpi=$dpi scale=$scale"
