# Installs the Store's package on this PC and uses it. Meant for a test machine: it trusts a certificate made here.
#   check.ps1 -Package Dayglim.msix -Out pictures
param([string]$Package, [string]$Out)
$ErrorActionPreference = 'Stop'
$identity = Get-Content "$PSScriptRoot\identity.json" -Raw | ConvertFrom-Json
New-Item -ItemType Directory -Force $Out | Out-Null
$Out = (Resolve-Path $Out).Path
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
function Shot($name) {
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $image = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  [System.Drawing.Graphics]::FromImage($image).CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
  $image.Save("$Out\$name.png")
  $memory = New-Object IO.MemoryStream
  $image.Save($memory, [System.Drawing.Imaging.ImageFormat]::Jpeg)
  Write-Host "PICTURE $name $([Convert]::ToBase64String($memory.ToArray()))"
}
function Running { @(Get-Process Dayglim, DayglimAtSignIn -ErrorAction SilentlyContinue).Count }
function Until($what, $seconds, $test) {
  $end = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $end) { if (& $test) { Write-Host "OK    $what"; return }; Start-Sleep -Milliseconds 300 }
  Shot 'store-failed'
  Get-ChildItem "$data\last-problem.txt", "$env:TEMP\Dayglim-check\last-problem.txt" -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "--- $_"; Get-Content $_ | Select-Object -First 25 }
  throw "Didn't happen: $what"
}

Write-Host '== Sign it as the Store would, with a certificate only this PC trusts'
$signtool = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\signtool.exe" | Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1
$certificate = New-SelfSignedCertificate -Type Custom -Subject $identity.publisher -KeyUsage DigitalSignature -CertStoreLocation Cert:\CurrentUser\My -TextExtension '2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}'
$public = Join-Path ([IO.Path]::GetTempPath()) 'dayglim-test.cer'
Export-Certificate -Cert $certificate -FilePath $public | Out-Null
Import-Certificate $public -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Out-Null
$signed = Join-Path ([IO.Path]::GetTempPath()) 'dayglim-signed.msix'
Copy-Item $Package $signed -Force # The one for the Store stays as it is.
& $signtool.FullName sign /fd SHA256 /sha1 $certificate.Thumbprint $signed
if ($LASTEXITCODE) { throw 'signtool failed' }

Write-Host '== Install, for someone who used the copy from the website'
New-Item -ItemType Directory -Force "$env:APPDATA\Dayglim" | Out-Null
'kept' | Set-Content "$env:APPDATA\Dayglim\note.txt"
Add-AppxPackage $signed
$installed = Get-AppxPackage $identity.name
$family = $installed.PackageFamilyName
$data = "$env:LOCALAPPDATA\Packages\$family\LocalState\Dayglim"
Write-Host "OK    installed $($installed.PackageFullName)"

Write-Host '== First launch, as from Start'
Start-Process "shell:AppsFolder\$family!Dayglim"
Until 'the window opens' 40 { (Get-Process Dayglim -ErrorAction SilentlyContinue).MainWindowTitle -eq 'Dayglim' }
Start-Sleep 3; Shot 'store-welcome'
if ((Get-Content "$data\note.txt" -ErrorAction SilentlyContinue) -ne 'kept') { throw "The old data didn't come along to $data" }
Write-Host 'OK    the old data came along'
Start-Process "shell:AppsFolder\$family!Dayglim"; Start-Sleep 3
if ((Running) -ne 1) { throw "$(Running) copies are running" }
Write-Host 'OK    opening it again keeps one copy'
Invoke-CommandInDesktopPackage -PackageFamilyName $family -AppId Dayglim -Command "$($installed.InstallLocation)\Dayglim.exe" -Args '--quit'
Until 'it quits when asked' 20 { (Running) -eq 0 }

Write-Host '== What only the Store''s copy does'
$report = "$Out\store-report.txt"
Invoke-CommandInDesktopPackage -PackageFamilyName $family -AppId Dayglim -Command "$($installed.InstallLocation)\Dayglim.exe" -Args "--check-store `"$report`""
Until 'its own check ends' 60 { (Test-Path $report) -and (Get-Content $report | Select-Object -Last 1) -match 'PASS|FAIL' }
Get-Content $report | ForEach-Object { Write-Host "      $_" }
Shot 'store-settings'
if ((Get-Content $report | Select-Object -Last 1) -notlike '*PASS') { throw 'The check failed' }
Invoke-CommandInDesktopPackage -PackageFamilyName $family -AppId Dayglim -Command "$($installed.InstallLocation)\Dayglim.exe" -Args '--quit'
Until 'it quits again' 20 { (Running) -eq 0 }

Write-Host '== As Windows opens it at sign-in'
Invoke-CommandInDesktopPackage -PackageFamilyName $family -AppId Dayglim -Command "$($installed.InstallLocation)\DayglimAtSignIn.exe"
Until 'it runs' 20 { (Running) -eq 1 }
Start-Sleep 6
if ((Get-Process DayglimAtSignIn).MainWindowTitle) { Shot 'store-failed'; throw 'It opened its window instead of staying in the tray' }
Write-Host 'OK    it stays in the tray'

Write-Host '== Uninstall'
Remove-AppxPackage $installed.PackageFullName
Until 'it closes and is removed' 30 { (Running) -eq 0 -and -not (Get-AppxPackage $identity.name) }
if ((Get-Content "$env:APPDATA\Dayglim\note.txt") -ne 'kept') { throw 'The other copy lost its data' }
Write-Host 'Everything worked.'
