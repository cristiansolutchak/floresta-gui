<#
Packages the Windows release build (tool\windows\build_app.ps1) as a .zip
with the licences, plus SHA-256 checksums, like package_macos.sh and
package_linux.sh. Nothing is signed (no Authenticode certificate), so
Windows SmartScreen warns on first launch: "More info" -> "Run anyway".

  powershell -ExecutionPolicy Bypass -File tool\windows\package_windows.ps1 [-Out dist]

The app is built against the dynamic Visual C++ runtime (MSVCP140,
VCRUNTIME140, VCRUNTIME140_1), which a fresh Windows does not have, so the
runtime's DLLs from Visual Studio's redistributable folder go next to the
.exe, as Flutter's Windows deployment guide says. The package is then
checked: every DLL any .exe or .dll in it imports must be in the package or
be part of Windows.

Runs in CI (.github/workflows/app-packages.yml); needs Visual Studio 2022
with the C++ workload (vswhere finds it).
#>
param([string]$Out)
$ErrorActionPreference = 'Stop'
function Die([string]$m) { Write-Error "package_windows: $m"; exit 1 }
$root = Resolve-Path (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) '..\..')
if (-not $Out) { $Out = Join-Path $root 'dist' }
$release = Join-Path $root 'build\windows\x64\runner\Release'
if (-not (Test-Path (Join-Path $release 'floresta_gui.exe'))) {
  Die "no release build at $release (run build_app.ps1 first)"
}
$version = (Select-String -Path (Join-Path $root 'pubspec.yaml') -Pattern '^version:\s*([^+\s]+)').Matches[0].Groups[1].Value
$name = "floresta-gui-$version-windows-x64"
New-Item -ItemType Directory -Force $Out | Out-Null
$stage = Join-Path ([System.IO.Path]::GetTempPath()) $name
Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue
Copy-Item -Recurse $release $stage
foreach ($f in 'LICENSE-MIT', 'LICENSE-APACHE', 'README.md') {
  Copy-Item (Join-Path $root $f) $stage
}

# The Visual C++ runtime, from the newest MSVC redistributable folder.
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (-not (Test-Path $vswhere)) { Die "no vswhere at $vswhere (install Visual Studio 2022)" }
$vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vs) { Die 'no Visual Studio with the C++ x64 tools' }
$crt = Get-ChildItem (Join-Path $vs 'VC\Redist\MSVC') -Directory |
  Where-Object { $_.Name -match '^\d+(\.\d+)+$' } |
  Sort-Object { [version]$_.Name } -Descending |
  ForEach-Object { Get-ChildItem (Join-Path $_.FullName 'x64') -Directory -Filter 'Microsoft.VC*.CRT' -ErrorAction SilentlyContinue } |
  Select-Object -First 1
if (-not $crt) { Die "no Microsoft.VC*.CRT folder under $vs\VC\Redist\MSVC" }
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
  Copy-Item (Join-Path $crt.FullName $dll) $stage
}
Write-Host "package_windows: Visual C++ runtime from $($crt.FullName)"

# Every import is in the package or is Windows' own. The Visual C++ runtime
# never counts as Windows', even where Visual Studio put a copy in System32
# (as on CI runners): a user's PC may not have it.
$dumpbin = & $vswhere -latest -products * -find 'VC\Tools\MSVC\*\bin\HostX64\x64\dumpbin.exe' | Select-Object -First 1
if (-not $dumpbin) { Die 'no dumpbin (Visual Studio C++ tools)' }
$bundled = Get-ChildItem $stage -Recurse -File -Include *.dll | ForEach-Object { $_.Name.ToLower() }
$system32 = Join-Path $env:SystemRoot 'System32'
$redist = '^(msvcp|vcruntime|concrt|vccorlib|vcomp|mfc)\d'
$missing = @()
foreach ($pe in Get-ChildItem $stage -Recurse -File -Include *.exe, *.dll) {
  $deps = & $dumpbin /nologo /dependents $pe.FullName | Select-String '^\s+(\S+\.dll)\s*$' |
    ForEach-Object { $_.Matches[0].Groups[1].Value.ToLower() }
  Write-Host "package_windows: $($pe.Name) imports $($deps -join ', ')"
  foreach ($d in $deps) {
    if ($bundled -contains $d) { continue }
    if ($d -match '^(api|ext)-ms-win-') { continue }
    if ($d -notmatch $redist -and (Test-Path (Join-Path $system32 $d))) { continue }
    $missing += "$($pe.Name) -> $d"
  }
}
if ($missing) { Die "imports neither bundled nor part of Windows: $($missing -join '; ')" }

$zip = Join-Path $Out "$name.zip"
Remove-Item -Force $zip -ErrorAction SilentlyContinue
Compress-Archive -Path $stage -DestinationPath $zip
Remove-Item -Recurse -Force $stage
$hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
# LF line ending, so `shasum -a 256 -c` reads it on macOS and Linux too.
[System.IO.File]::WriteAllText((Join-Path $Out 'SHA256SUMS-windows-x64'), "$hash  $name.zip`n")
Write-Host "package_windows: wrote $zip ($hash)"
