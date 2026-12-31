# Makes the package for the Microsoft Store out of the published app. Needs Windows with its SDK.
#   pack.ps1 -App out\app -Out out\Dayglim.msix
# identity.json holds what Partner Center shows under Product identity. The Store signs the package itself.
param([string]$App, [string]$Out)
$ErrorActionPreference = 'Stop'
$tools = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\makeappx.exe" | Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1 -ExpandProperty DirectoryName
if (-not $tools) { throw 'The Windows SDK is missing' }
$identity = Get-Content "$PSScriptRoot\identity.json" -Raw | ConvertFrom-Json
$version = ([xml](Get-Content "$PSScriptRoot\..\Directory.Build.props")).Project.PropertyGroup.Version

$files = Join-Path ([IO.Path]::GetTempPath()) "dayglim-store-$([guid]::NewGuid())"
New-Item -ItemType Directory $files | Out-Null
Copy-Item "$App\*" $files -Recurse -Exclude *.pdb
Copy-Item "$PSScriptRoot\Images" $files -Recurse
Copy-Item "$files\Dayglim.exe" "$files\DayglimAtSignIn.exe"
$manifest = Get-Content "$PSScriptRoot\AppxManifest.xml" -Raw -Encoding utf8
foreach ($word in @{ name = $identity.name; publisher = $identity.publisher; publisherName = $identity.publisherName; version = "$version" }.GetEnumerator()) {
  $manifest = $manifest.Replace("{$($word.Key)}", [Security.SecurityElement]::Escape($word.Value))
}
[IO.File]::WriteAllText("$files\AppxManifest.xml", $manifest)

# The list of pictures, so that Windows picks the right size for each screen.
& "$tools\makepri.exe" createconfig /cf "$files\priconfig.xml" /dq en-us /o | Out-Null
if ($LASTEXITCODE) { throw 'makepri createconfig failed' }
& "$tools\makepri.exe" new /pr $files /cf "$files\priconfig.xml" /mn "$files\AppxManifest.xml" /of "$files\resources.pri" /o | Out-Null
if ($LASTEXITCODE) { throw 'makepri new failed' }
Remove-Item "$files\priconfig.xml"

& "$tools\makeappx.exe" pack /d $files /p $Out /o | Select-Object -Last 3
if ($LASTEXITCODE) { throw 'makeappx failed' }
Write-Host "$Out, $([int]((Get-Item $Out).Length / 1MB)) MB, version $version.0, for $($identity.publisher)"
