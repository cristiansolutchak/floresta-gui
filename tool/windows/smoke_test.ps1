<#
Opens the packaged Windows app the way a user would (unzip, run
floresta_gui.exe), checks that it starts and shows a window, saves a
screenshot, then closes the window and checks that the app exits.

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
