# Installs Dayglim-Setup.exe on this PC, uses it like a person would, and uninstalls it.
# Meant for a test machine: check.ps1 -Setup Dayglim-Setup.exe -Out pictures
param([string]$Setup, [string]$Out)
$ErrorActionPreference = 'Stop'
$app = "$env:LOCALAPPDATA\Programs\Dayglim\Dayglim.exe"
New-Item -ItemType Directory -Force $Out | Out-Null
Add-Type -AssemblyName System.Windows.Forms, System.Drawing, UIAutomationClient, UIAutomationTypes
Add-Type @'
using System; using System.Runtime.InteropServices; using System.Text;
public static class Desk {
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr w, StringBuilder t, int n);
  [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] static extern void mouse_event(uint f, uint x, uint y, uint d, UIntPtr e);
  public static string Front() { var t = new StringBuilder(200); GetWindowText(GetForegroundWindow(), t, 200); return t.ToString(); }
  public static void RightClick(int x, int y) { SetCursorPos(x, y); System.Threading.Thread.Sleep(300); mouse_event(8, 0, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(80); mouse_event(16, 0, 0, 0, UIntPtr.Zero); }
  public static void Click(int x, int y) { SetCursorPos(x, y); System.Threading.Thread.Sleep(300); mouse_event(2, 0, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(80); mouse_event(4, 0, 0, 0, UIntPtr.Zero); }
}
'@
function Shot($name) {
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $image = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  [System.Drawing.Graphics]::FromImage($image).CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
  $image.Save("$Out\$name.png")
  # In the log as well, for those who can read it but can't download files.
  $memory = New-Object IO.MemoryStream
  $image.Save($memory, [System.Drawing.Imaging.ImageFormat]::Jpeg)
  Write-Host "PICTURE $name $([Convert]::ToBase64String($memory.ToArray()))"
}
# Finds something on screen by the start of its name, and returns its middle.
function Find-OnScreen($name, $seconds) {
  $end = (Get-Date).AddSeconds($seconds)
  $buttons = New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::ControlTypeProperty), ([System.Windows.Automation.ControlType]::Button)
  $names = @()
  while ((Get-Date) -lt $end) {
    foreach ($window in [System.Windows.Automation.AutomationElement]::RootElement.FindAll('Children', [System.Windows.Automation.Condition]::TrueCondition)) {
      if ($window.Current.ClassName -notin 'Shell_TrayWnd', 'TopLevelWindowForOverflowXamlIsland', 'NotifyIconOverflowWindow') { continue }
      foreach ($button in $window.FindAll('Descendants', $buttons)) {
        $names += $button.Current.Name
        if ($button.Current.Name -like "$name*" -and $button.Current.ClassName -ne 'Taskbar.TaskListButtonAutomationPeer' -and $button.Current.BoundingRectangle.Width -gt 0) {
          $r = $button.Current.BoundingRectangle
          return @([int]($r.X + $r.Width / 2), [int]($r.Y + $r.Height / 2), $button.Current.Name)
        }
      }
    }
    Start-Sleep -Milliseconds 400
  }
  Write-Host "No '$name' in the taskbar, only: $(($names | Select-Object -Unique) -join ' | ')"
}
function Running { @(Get-Process Dayglim -ErrorAction SilentlyContinue).Count }
function Until($what, $seconds, $test) {
  $end = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $end) { if (& $test) { Write-Host "OK    $what"; return }; Start-Sleep -Milliseconds 300 }
  Shot 'failed'; Show-Problem; throw "Didn't happen: $what"
}
function Show-Problem { Get-ChildItem "$env:APPDATA\Dayglim\last-problem.txt", "$env:TEMP\Dayglim-check\last-problem.txt" -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "--- $_"; Get-Content $_ | Select-Object -First 25 } }

Write-Host "== Something left by the app under its old name"
$old = "$env:LOCALAPPDATA\Programs\DailyOS"; $run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
New-Item -ItemType Directory -Force $old, "$env:APPDATA\DailyOS" | Out-Null
Copy-Item "$env:WINDIR\System32\whoami.exe" "$old\DailyOS.exe" # Ends at once when it's asked to quit.
'kept' | Set-Content "$env:APPDATA\DailyOS\note.txt"
if (-not (Test-Path $run)) { New-Item $run | Out-Null }
Set-ItemProperty $run DailyOS "`"$old\DailyOS.exe`" --minimized"

Write-Host "== Install"
$watch = [Diagnostics.Stopwatch]::StartNew()
# (-Wait would also wait for Dayglim, when the installer opens it.)
$p = Start-Process $Setup '/S' -PassThru; $null = $p.Handle; $p.WaitForExit()
if ($p.ExitCode -ne 0) { throw "The installer ended with $($p.ExitCode)" }
Write-Host "Installed in $([int]$watch.Elapsed.TotalSeconds)s: $((Get-Item $app).VersionInfo.ProductVersion), $([int]((Get-ChildItem (Split-Path $app) -Recurse | Measure-Object Length -Sum).Sum / 1MB)) MB"

if (Test-Path $old) { throw 'The old copy is still there' }
$starts = Get-ItemProperty $run
if ($starts.DailyOS -or $starts.Dayglim -ne "`"$app`" --minimized") { throw "At sign-in: $($starts.DailyOS) $($starts.Dayglim)" }
Write-Host 'OK    the old copy is gone, and this one opens at sign-in instead'

Write-Host "== First launch"
Start-Process $app
Until 'the window opens' 40 { (Get-Process Dayglim -ErrorAction SilentlyContinue).MainWindowTitle -eq 'Dayglim' }
Start-Sleep 3; Shot '1-welcome'
if ((Get-Content "$env:APPDATA\Dayglim\note.txt" -ErrorAction SilentlyContinue) -ne 'kept' -or (Test-Path "$env:APPDATA\DailyOS")) { throw "The old data didn't move along" }
Write-Host 'OK    the old data moved along'
Start-Process $app; Start-Sleep 3
if ((Running) -ne 1) { throw "$(Running) copies are running" }
Write-Host "OK    opening it again keeps one copy"
Start-Process $app '--quit'
Until 'it quits when asked' 15 { (Running) -eq 0 }

Write-Host "== A reminder, with another app in front"
$notepad = Start-Process notepad -PassThru; Start-Sleep 3
(New-Object -ComObject WScript.Shell).AppActivate($notepad.Id) | Out-Null
$report = "$Out\report.txt"
Start-Process $app "--check `"$report`""
$seen = @{}
$end = (Get-Date).AddSeconds(280)
while ((Get-Date) -lt $end) {
  Start-Sleep -Milliseconds 250
  if (-not (Test-Path $report)) { continue }
  foreach ($line in @(Get-Content $report)) {
    if ($seen[$line]) { continue }
    $seen[$line] = $true
    Write-Host "      $line   [in front: $([Desk]::Front())]"
    $words = $line.Split(' ')
    switch ($words[1]) {
      'POPUP' { Shot '2-popup' }
      'CLICK' { [Desk]::Click([int]$words[2], [int]$words[3]) }
      'DONE' { Start-Sleep -Milliseconds 300; Shot '3-after-done' }
      'PIXEL' { Shot '3-pixel' }
      'ONTOP' { Shot '3-on-top' }
      'EDITOR' { Shot '3-editor' }
      'TRAY' {
        $arrow = Find-OnScreen 'Show Hidden Icons' 8
        if ($arrow) { [Desk]::Click($arrow[0], $arrow[1]); Start-Sleep 2 }
        Shot '4-tray'
        $icon = Find-OnScreen 'Dayglim,' 10
        if (-not $icon) { Shot 'failed'; throw "The Dayglim icon isn't in the tray" }
        Write-Host "OK    in the tray: $($icon[2] -replace "`n", ' / ')"
        [Desk]::Click($icon[0], $icon[1])
      }
      'PANEL' { Shot '4-panel' }
      'BREAK' { Shot '5-break' }
      'WINDOW' { Shot '6-window' }
      'FAIL' { Shot 'failed'; Show-Problem; throw $line }
    }
  }
  if ($line -like '*PASS') { break }
}
if ($line -notlike '*PASS') { Shot 'failed'; Show-Problem; throw 'The check never finished' }

Write-Host "== The tray icon's menu"
$icon = Find-OnScreen 'Dayglim,' 1
if (-not $icon) {
  $arrow = Find-OnScreen 'Show Hidden Icons' 5
  if ($arrow) { [Desk]::Click($arrow[0], $arrow[1]); Start-Sleep 2 }
  $icon = Find-OnScreen 'Dayglim,' 8
}
if (-not $icon) { Shot 'failed'; throw 'The tray icon is gone' }
[Desk]::RightClick($icon[0], $icon[1]); Start-Sleep 2; Shot '7-tray-menu'
[System.Windows.Forms.SendKeys]::SendWait('{ESC}')

Write-Host "== Update over a running copy"
$before = (Get-Process Dayglim).Id
(Start-Process $Setup '/S /RESTART' -PassThru).WaitForExit()
Until 'it closes, updates and opens again' 40 { $now = Get-Process Dayglim -ErrorAction SilentlyContinue; $now -and $now.Id -ne $before -and $now.MainWindowTitle -eq 'Dayglim' }

Write-Host "== Uninstall"
Start-Process "$(Split-Path $app)\Uninstall.exe" '/S'
Until 'it closes and is removed' 40 { (Running) -eq 0 -and -not (Test-Path $app) }
if (Test-Path "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Dayglim.lnk") { throw 'The Start menu shortcut is still there' }
if (-not (Test-Path "$env:APPDATA\Dayglim\settings.json")) { Write-Host 'Note: no settings file was written' } else { Write-Host 'OK    data is kept' }
Show-Problem
Stop-Process $notepad -ErrorAction SilentlyContinue
Write-Host 'Everything worked.'
