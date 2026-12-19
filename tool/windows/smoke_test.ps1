<#
Opens the packaged Windows app the way a user would (unzip, run
floresta_gui.exe), checks that it starts and shows a window, that opening it
again while it is minimized brings that window back instead of starting a
second copy, saves a screenshot, then closes the window and checks that the
app exits.

  powershell -ExecutionPolicy Bypass -File tool\windows\smoke_test.ps1 `
    -Zip dist\floresta-gui-<version>-windows-x64.zip -Shot shot.png

App data goes to a temporary folder (FLORESTA_GUI_DATA_ROOT), so the
first-launch screens show. Used by .github/workflows/app-packages.yml.
#>
param(
  [Parameter(Mandatory)] [string]$Zip,
  [Parameter(Mandatory)] [string]$Shot,
  [int]$Seconds = 25
)
$ErrorActionPreference = 'Stop'
function Die([string]$m) { Write-Error "smoke_test: $m"; exit 1 }

$work = Join-Path ([System.IO.Path]::GetTempPath()) "floresta-smoke-$PID"
Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
Expand-Archive -Path $Zip -DestinationPath (Join-Path $work 'app')
$exe = Get-ChildItem (Join-Path $work 'app') -Recurse -Filter 'floresta_gui.exe' | Select-Object -First 1
if (-not $exe) { Die "no floresta_gui.exe in $Zip" }
$env:FLORESTA_GUI_DATA_ROOT = Join-Path $work 'data'

$p = Start-Process -FilePath $exe.FullName -WorkingDirectory $exe.DirectoryName -PassThru
Start-Sleep -Seconds $Seconds
$p.Refresh()
if ($p.HasExited) { Die "the app exited after start (code $($p.ExitCode))" }
if ($p.MainWindowHandle -eq 0) { Die 'the app is running but shows no window' }
Write-Host "smoke_test: running, window '$($p.MainWindowTitle)'"

# Opening the app again (a pinned taskbar icon, a shortcut) must bring the
# open window back and exit, not open a second one: two windows would
# control the same florestad.
Add-Type -Namespace SmokeTest -Name User32 -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
[DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
'@
$window = $p.MainWindowHandle
[void][SmokeTest.User32]::ShowWindow($window, 6)  # SW_MINIMIZE
Start-Sleep -Seconds 1
if (-not [SmokeTest.User32]::IsIconic($window)) { Die 'could not minimize the window' }
$second = Start-Process -FilePath $exe.FullName -WorkingDirectory $exe.DirectoryName -PassThru
if (-not $second.WaitForExit(10000)) {
  Stop-Process -Id $second.Id -Force
  Die 'a second launch kept running instead of handing over to the open app'
}
if ($second.ExitCode -ne 0) { Die "a second launch exited with code $($second.ExitCode)" }
$deadline = (Get-Date).AddSeconds(5)
while ([SmokeTest.User32]::IsIconic($window) -and (Get-Date) -lt $deadline) {
  Start-Sleep -Milliseconds 200
}
if ([SmokeTest.User32]::IsIconic($window)) { Die 'a second launch did not bring the window back' }
$p.Refresh()
if ($p.HasExited) { Die "the app exited after a second launch (code $($p.ExitCode))" }
$running = @(Get-Process -Name floresta_gui -ErrorAction SilentlyContinue |
  Where-Object { $_.Path -eq $exe.FullName })
if ($running.Count -ne 1) { Die "$($running.Count) copies of the app are running after a second launch" }
Write-Host 'smoke_test: a second launch restored the window and exited (code 0)'

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$bitmap = New-Object System.Drawing.Bitmap $bounds.Width, $bounds.Height
$graphics = [System.Drawing.Graphics]::FromImage($bitmap)
$graphics.CopyFromScreen($bounds.Location, [System.Drawing.Point]::Empty, $bounds.Size)
$bitmap.Save($Shot, [System.Drawing.Imaging.ImageFormat]::Png)
$graphics.Dispose(); $bitmap.Dispose()
Write-Host "smoke_test: screenshot $Shot"

# Closing the window is how users quit: the app must exit on its own.
[void]$p.CloseMainWindow()
if (-not $p.WaitForExit(20000)) {
  Stop-Process -Id $p.Id -Force
  Die 'the app did not exit within 20 s of closing its window'
}
Write-Host "smoke_test: closed, exit code $($p.ExitCode)"
Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
