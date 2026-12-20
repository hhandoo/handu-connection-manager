# Starts the Windows build, closes it the two ways people do, and checks
# that the window goes at once and the process soon after:
#
#   - the app's own close button (the window frame the app draws), and
#   - the system's close message (Alt+F4, the taskbar's "Close window").
#
# Run from the repository root after `flutter build windows --release`:
#
#   pwsh tool/check_close_time.ps1
#
# Prints the times and the end of the app's log, and fails if the app does
# not exit cleanly or a close takes longer than -LimitMs.
param(
  [string]$Exe = 'build\windows\x64\runner\Release\handu_link.exe',
  [int]$Runs = 2,
  [int]$SettleSeconds = 8,
  [int]$LimitMs = 2000
)
$ErrorActionPreference = 'Stop'

Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class Win {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint dx, uint dy, uint data, UIntPtr extra);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
'@
[void][Win]::SetProcessDPIAware()

$exePath = (Resolve-Path $Exe).Path
$logFile = Join-Path $env:APPDATA 'Harsh Handoo\handuLINK\logs\handu-link.log'

function Start-App {
  $p = Start-Process -FilePath $exePath -PassThru
  $deadline = (Get-Date).AddSeconds(60)
  while ($p.MainWindowHandle -eq [IntPtr]::Zero) {
    if ($p.HasExited) { throw "The app exited at start with code $($p.ExitCode)" }
    if ((Get-Date) -gt $deadline) { $p.Kill(); throw 'The app showed no window within 60 s' }
    Start-Sleep -Milliseconds 100
    $p.Refresh()
  }
  Start-Sleep -Seconds $SettleSeconds
  if ($p.HasExited) { throw "The app exited after start with code $($p.ExitCode)" }
  return $p
}

# Polls until the window is gone and the process has exited.
function Measure-Close($p, $hwnd, [scriptblock]$close) {
  $sw = [Diagnostics.Stopwatch]::StartNew()
  & $close
  $hidden = $null
  while (-not $p.HasExited) {
    if ($null -eq $hidden -and -not ([Win]::IsWindow($hwnd) -and [Win]::IsWindowVisible($hwnd))) {
      $hidden = $sw.ElapsedMilliseconds
    }
    if ($sw.ElapsedMilliseconds -gt 30000) { $p.Kill(); break }
    Start-Sleep -Milliseconds 10
    $p.Refresh()
  }
  $exited = $sw.ElapsedMilliseconds
  if ($null -eq $hidden) { $hidden = $exited }
  return [pscustomobject]@{ WindowGoneMs = $hidden; ExitedMs = $exited }
}

$results = @()
for ($i = 1; $i -le $Runs; $i++) {
  foreach ($how in 'close button', 'WM_CLOSE') {
    $p = Start-App
    $hwnd = $p.MainWindowHandle
    if ($how -eq 'close button') {
      # A known size and place, so the button is where it is expected: the
      # rightmost 46 px of the 40 px top bar.
      [void][Win]::SetWindowPos($hwnd, [IntPtr]::Zero, 0, 0, 1000, 700, 0x0040)
      Start-Sleep -Milliseconds 800
      [void][Win]::SetForegroundWindow($hwnd)
      # The middle of the close button: 23 px in from the right of the
      # window's client area, 22 px down (the bar is 44 px tall).
      $r = New-Object Win+RECT
      [void][Win]::GetClientRect($hwnd, [ref]$r)
      $pt = New-Object Win+POINT
      $pt.X = $r.Right - 23
      $pt.Y = 22
      [void][Win]::ClientToScreen($hwnd, [ref]$pt)
      [void][Win]::SetCursorPos($pt.X, $pt.Y)
      Start-Sleep -Milliseconds 300
      $close = { [Win]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero); [Win]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero) }
    } else {
      $close = { [void][Win]::PostMessage($hwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) }
    }
    $m = Measure-Close $p $hwnd $close
    $results += [pscustomobject]@{ Run = $i; How = $how; WindowGoneMs = $m.WindowGoneMs; ExitedMs = $m.ExitedMs; ExitCode = $p.ExitCode }
  }
}

$results | Format-Table -AutoSize | Out-String | Write-Host
if (Test-Path $logFile) {
  Write-Host 'End of the app log:'
  Get-Content $logFile -Tail 12 | Write-Host
}
# A crash while shutting down (0xC000041D and the like) shows as a non-zero
# exit code; Windows reports it while the window hangs.
$crashed = @($results | Where-Object { $_.ExitCode -ne 0 })
$slow = @($results | Where-Object { $_.ExitedMs -gt $LimitMs })
if ($crashed.Count -gt 0) {
  Write-Error "The app did not exit cleanly in $($crashed.Count) of $($results.Count) runs (exit code $($crashed[0].ExitCode))"
}
if ($slow.Count -gt 0) {
  Write-Error "Closing took longer than $LimitMs ms in $($slow.Count) of $($results.Count) runs"
}
