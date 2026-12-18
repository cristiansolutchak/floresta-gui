<#
Builds the Windows x64 florestad release artifact from the PGP-verified
upstream tag, with the same checks as tool/release/build_florestad_artifact.sh:

  1. upstream tag signature: VALIDSIG by one of the pinned primary keys;
  2. tag -> pinned commit;
  3. build from a `git archive` export (no .git);
  4. x64 PE image importing only Windows system DLLs (static C runtime, so
     users need no Visual C++ redistributable);
  5. `--version` prints exactly "florestad v<version>".

Output: <OutDir>\florestad-v<version>-windows-x64.exe + .build-info.json.
Nothing is signed or published here; sign the manifest with
tool/release/release_tool.dart on the machine that holds the release key.

Prerequisites (as upstream's CI, .github/workflows/rust.yml at v0.9.1):
  - Git for Windows, Gpg4win (gpg.exe on PATH);
  - Rust via rustup: `rustup toolchain install 1.95.0` and
    `rustup target add x86_64-pc-windows-msvc --toolchain 1.95.0`;
  - Visual Studio 2022 Build Tools ("Desktop development with C++");
  - CMake; LLVM (for bindgen: set LIBCLANG_PATH to its bin folder);
  - Boost via vcpkg: `vcpkg install boost-system boost-filesystem
    boost-thread boost-multi-index --triplet x64-windows-static`, then
    BOOST_ROOT=<vcpkg>\installed\x64-windows-static.
Run from "x64 Native Tools Command Prompt for VS 2022" -> powershell.

  powershell -ExecutionPolicy Bypass -File tool\windows\build_florestad_artifact.ps1 [-OutDir <dir>]
    [-Tag v<x.y.z> -Commit <40-hex sha>]

-Tag and -Commit build another upstream release (both, from upstream's
release page); the tag must still resolve to that commit and be VALIDSIG by
one of the pinned keys. .github/workflows/florestad-artifacts.yml runs it
that way. The default is v0.10.0, the release this app's production builds
install (from the florestad/rpc-cookie manifest).

Written 2026-10-27 without a Windows machine: NOT yet run. Validate it on
Windows before publishing its output.
#>
param(
  [string]$OutDir = "$env:USERPROFILE\.cache\floresta-gui-tools\release-artifacts",
  [string]$Tag = 'v0.10.0',
  [string]$Commit = 'cff054c5d5eca0d703198ca5f3007c9edc7af664'
)
$ErrorActionPreference = 'Stop'

$FlorestaRepo = 'https://github.com/getfloresta/Floresta.git'
$FlorestaTag = $Tag
$FlorestaCommit = $Commit
if ($FlorestaTag -cnotmatch '^v\d+\.\d+\.\d+$') { Write-Error '-Tag must look like v1.2.3'; exit 1 }
if ($FlorestaCommit -cnotmatch '^[0-9a-f]{40}$') { Write-Error '-Commit must be a full sha'; exit 1 }
$FlorestaVersion = $FlorestaTag.TrimStart('v')
# Upstream signers whose primary keys are pinned (public keys in
# tool\release\keys), as in tool/release/build_florestad_artifact.sh:
#   - Davidson Souza; his tags are signed by subkey ABBB0415...F31869DC3DF97A86;
#   - Christian Guimaraes ("Chris G."), who signed v0.10.0 (2026-11-23).
$TagSignerPrimaries = @(
  '2C8E0F836FD7DBBBB9E9B2EF89964EC3AB22B2E3',
  'FD5F4F7E945FCB150B131ADB421710D4F343B287'
)
$RustVersion = '1.95.0'
$Target = 'x86_64-pc-windows-msvc'
$MinOs = '10.0.10240'   # Rust's MSVC target needs Windows 10
$Tools = "$env:USERPROFILE\.cache\floresta-gui-tools"
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$SignerKeys = @(Get-ChildItem (Join-Path $Here '..\release\keys') -Filter '*.asc' |
  ForEach-Object { $_.FullName })

function Log($m) { Write-Host "[artifact] $m" }
function Die($m) { Write-Error "[artifact] ERROR: $m"; exit 1 }
function Need($tool) {
  if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { Die "$tool not found" }
}
foreach ($t in 'git', 'gpg', 'cargo', 'rustup', 'cmake', 'tar') { Need $t }
if (-not $env:BOOST_ROOT) { Die 'BOOST_ROOT is not set (see the header)' }

$work = Join-Path ([System.IO.Path]::GetTempPath()) ("florestad-" + [guid]::NewGuid())
New-Item -ItemType Directory $work | Out-Null
try {
  # 1-2. Source: pinned commit, signed tag.
  $src = Join-Path $Tools 'src\floresta'
  if (-not (Test-Path "$src\.git")) {
    Log "cloning $FlorestaRepo"
    git clone --quiet --no-checkout $FlorestaRepo $src
    if ($LASTEXITCODE) { Die 'clone failed' }
  }
  # Isolated keyring: never touches the user's GnuPG state.
  $env:GNUPGHOME = Join-Path $work 'gnupg'
  New-Item -ItemType Directory $env:GNUPGHOME | Out-Null
  # Git for Windows' gpg (MSYS, the one CI uses) reads GNUPGHOME as a POSIX
  # path: C:\x\gnupg is relative to the working folder there, /c/x/gnupg is
  # not (seen 2026-12-18). Gpg4win's gpg takes the Windows path as it is.
  if ((gpg --version | Out-String) -match '(?m)^Home: /') {
    $env:GNUPGHOME = '/' + $env:GNUPGHOME.Substring(0, 1).ToLower() +
      ($env:GNUPGHOME.Substring(2) -replace '\\', '/')
  }
  # gpg and git verify-tag write to stderr, which Windows PowerShell 5.1
  # turns into terminating errors under 'Stop'; the checks below decide.
  $ErrorActionPreference = 'Continue'
  $gpgVersion = (gpg --version | Select-Object -First 1 | Out-String).Trim()
  $imports = foreach ($key in $SignerKeys) {
    "$(Split-Path -Leaf $key): $(gpg --batch --import $key 2>&1 | Out-String)"
  }
  git -C $src fetch --quiet --force origin "refs/tags/${FlorestaTag}:refs/tags/$FlorestaTag"
  $commit = (git -C $src rev-parse "$FlorestaTag^{commit}" | Out-String).Trim()
  $status = git -C $src verify-tag --raw $FlorestaTag 2>&1 | Out-String
  $ErrorActionPreference = 'Stop'
  if ($commit -ne $FlorestaCommit) { Die "$FlorestaTag points to $commit, expected $FlorestaCommit" }
  $valid = $status -split "`n" | Where-Object { $_ -match ' VALIDSIG ' } | Select-Object -First 1
  # VALIDSIG <sig-key-fpr> ... <primary-key-fpr> is the last field.
  $TagSigner = if ($valid) { ($valid.Trim() -split '\s+')[-1] } else { '' }
  if (-not $TagSigner -or $TagSignerPrimaries -cnotcontains $TagSigner) {
    # Say why: the import and verify output are otherwise not shown.
    Log "$gpgVersion, GNUPGHOME=$env:GNUPGHOME"
    Log "gpg --import:`n$($imports -join "`n")"
    Log "git verify-tag --raw $FlorestaTag`:`n$status"
    Die "$FlorestaTag is not validly signed by one of $($TagSignerPrimaries -join ', ')"
  }
  Log "$FlorestaTag signed by $TagSigner, commit $commit"

  # 3. Build from an export without .git.
  git -C $src archive --format=tar -o "$work\source.tar" $FlorestaTag
  $sourceSha = (Get-FileHash "$work\source.tar" -Algorithm SHA256).Hash.ToLower()
  New-Item -ItemType Directory "$work\src" | Out-Null
  tar -xf "$work\source.tar" -C "$work\src"
  if ($LASTEXITCODE) { Die 'could not unpack the source' }

  rustup target add $Target --toolchain $RustVersion | Out-Null
  # A short folder: libbitcoinkernel-sys builds Bitcoin Core with CMake and
  # MSBuild, whose FileTracker fails past MAX_PATH (260). Under the user's
  # .cache, with cargo adding the target name again, CMake's compiler check
  # already hit it ("FTK1011", then "No CMAKE_CXX_COMPILER", 2026-12-18).
  $targetDir = Join-Path $env:SystemDrive "fl-target\$FlorestaVersion"
  $env:CARGO_TARGET_DIR = $targetDir
  # Static C runtime: no vcruntime140.dll needed on users' machines.
  $env:RUSTFLAGS = '-C target-feature=+crt-static'
  # libbitcoinkernel-sys runs cmake itself with fixed arguments, so Bitcoin
  # Core came out with the DLL runtime (/MD) and florestad failed to link
  # (__imp_realloc unresolved, 2026-12-18). Bitcoin Core picks the runtime
  # from VCPKG_TARGET_TRIPLET (static for a "-static" triplet, as in its own
  # vs2022-static preset) and overrides CMAKE_MSVC_RUNTIME_LIBRARY. CMake
  # (3.21+) reads a default toolchain file from the environment; this one
  # names the static triplet, which our Boost is built with anyway. Build
  # options only: the upstream source is unchanged.
  $toolchain = Join-Path $work 'msvc-static-crt.cmake'
  @(
    'set(VCPKG_TARGET_TRIPLET "x64-windows-static" CACHE STRING "")'
    'set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded")'
  ) | Set-Content -Encoding ascii $toolchain
  $env:CMAKE_TOOLCHAIN_FILE = $toolchain -replace '\\', '/'
  Log "building florestad $FlorestaTag for $Target"
  Push-Location "$work\src"
  cargo "+$RustVersion" build --release --locked -p florestad --target $Target
  $built = $LASTEXITCODE
  Pop-Location
  if ($built) { Die 'cargo build failed' }
  $bin = Join-Path $targetDir "$Target\release\florestad.exe"
  if (-not (Test-Path $bin)) { Die 'build produced no binary' }

  # 4. x64 image, system DLLs only (dumpbin from the VS developer prompt).
  # dumpbin is on PATH in the VS developer prompt; otherwise ask vswhere.
  $dumpbin = (Get-Command dumpbin -ErrorAction SilentlyContinue).Source
  if (-not $dumpbin) {
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    if (Test-Path $vswhere) {
      $dumpbin = & $vswhere -latest -products * -find 'VC\Tools\MSVC\*\bin\HostX64\x64\dumpbin.exe' |
        Select-Object -First 1
    }
  }
  if ($dumpbin) {
    $headers = & $dumpbin /headers $bin | Out-String
    if ($headers -notmatch '8664 machine \(x64\)') { Die 'not an x64 image' }
    $deps = & $dumpbin /dependents $bin | Select-String '^\s+(\S+\.dll)\s*$' |
      ForEach-Object { $_.Matches[0].Groups[1].Value.ToLower() }
    # bcryptprimitives: Rust's std gets random numbers from ProcessPrng
    # there since 1.78 (Windows 10 and later ship it). combase: COM, for
    # the known-folder lookups (Windows 8 and later).
    $system = '^(kernel32|advapi32|ws2_32|bcrypt|bcryptprimitives|combase|ntdll|userenv|ole32|oleaut32|shell32|user32|secur32|crypt32|iphlpapi|dbghelp|powrprof|psapi|api-ms-win-.*)\.dll$'
    Log "imports: $($deps -join ', ')"
    foreach ($d in $deps) {
      if ($d -notmatch $system) { Die "non-system DLL dependency: $d" }
    }
  } else {
    Die 'dumpbin not found: run from the x64 Native Tools prompt'
  }

  # 5. Version probe.
  $reported = (& $bin --version | Out-String).Trim()
  if ($reported -ne "florestad $FlorestaTag") {
    Die "--version printed '$reported', expected 'florestad $FlorestaTag'"
  }

  # Output.
  New-Item -ItemType Directory -Force $OutDir | Out-Null
  $name = "florestad-$FlorestaTag-windows-x64.exe"
  $out = Join-Path $OutDir $name
  Copy-Item $bin $out -Force
  $sha = (Get-FileHash $out -Algorithm SHA256).Hash.ToLower()
  $size = (Get-Item $out).Length
  $rustc = (& rustc "+$RustVersion" --version | Out-String).Trim()
  $info = [ordered]@{
    artifact = $name; os = 'windows'; arch = 'x64'; rustTarget = $Target
    version = $FlorestaVersion; upstreamTag = $FlorestaTag
    upstreamRef = $FlorestaTag; upstreamCommit = $commit
    tagSigner = $TagSigner; sourceTarSha256 = $sourceSha
    rustc = $rustc; minOs = $MinOs; sha256 = $sha; size = $size
    builtAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
  }
  # release_tool.dart reads "<artifact>.build-info.json" next to the binary.
  $info | ConvertTo-Json | Set-Content -Encoding ascii "$out.build-info.json"
  Log "OK $out ($reported, min Windows $MinOs)"
} finally {
  Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
