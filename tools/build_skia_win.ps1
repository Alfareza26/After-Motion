# Skia Windows D3D12/GL build script
# Usage: .\build_skia_win.ps1
param(
    [string]$OutputDir = "out/win-x64"
)

$ErrorActionPreference = 'Stop'
$ROOT = Resolve-Path "$PSScriptRoot/.."
$SKIA = Join-Path $ROOT "third_party\skia"

# Set up environment
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if (Test-Path $vswhere) {
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($vs) {
        $env:PATH = (Split-Path -Parent $vswhere) + ';' + $env:PATH
        $vcvars = Join-Path $vs 'VC\Auxiliary\Build\vcvars64.bat'
        cmd /c "`"$vcvars`" && set" | ForEach-Object {
            if ($_ -match '^([^=]+)=(.*)$') { [Environment]::SetEnvironmentVariable($matches[1], $matches[2], 'Process') }
        }
    }
}

# Get or build gn
$gnSrc = Join-Path $ROOT "third_party\gn-src"
$gnExe = Join-Path $gnSrc "out\gn.exe"

if (-not (Test-Path $gnExe)) {
    Write-Host "Building gn..."
    New-Item -ItemType Directory -Force $gnSrc | Out-Null
    Push-Location $gnSrc
    git init -q . 2>$null
    git remote add origin https://gn.googlesource.com/gn 2>$null
    git fetch -q --depth 1 origin b2afae122eeb6ce09c52d63f67dc53fc517dbdc8
    git checkout -q FETCH_HEAD
    
    # Build gn with ninja (use build_gn.sh logic)
    python build/gen.py --no-last-commit-position
    ninja -C out gn
    Pop-Location
}

if (-not (Test-Path $gnExe)) {
    # Try .exe extension
    $gnExe = Join-Path $gnSrc "out\gn.exe"
    if (-not (Test-Path $gnExe)) {
        Write-Error "gn not found at $gnExe"
        exit 1
    }
}

Write-Host "Using gn: $gnExe"

# Create output directory
$outPath = Join-Path $SKIA $OutputDir
New-Item -ItemType Directory -Force $outPath | Out-Null

# Generate args.gn
$argsPath = Join-Path $outPath "args.gn"
@"
target_os = "win"
target_cpu = "x64"
is_debug = false
is_official_build = true
is_component_build = false

# GPU backends: D3D12 primary, GL fallback
skia_use_direct3d = true
skia_use_opengl = true
skia_use_vulkan = false
skia_use_dawn = false

# Enable Ganesh but not Graphite
skia_enable_ganesh = true
skia_enable_graphite = false

# Compiler flags for AMD Zen 2
extra_cflags = [ "/O2", "/arch:AVX2", "/favor:AMD64", "/GL", "/Gy" ]
extra_cflags_cc = [ "/O2", "/arch:AVX2", "/favor:AMD64", "/GL", "/Gy" ]
linker_flags = [ "/LTCG", "/OPT:REF", "/OPT:ICF" ]
"@ | Set-Content $argsPath

Write-Host "Generated args at $argsPath"

# Generate build files
Push-Location $SKIA
& $gnExe gen $OutputDir
if ($LASTEXITCODE -ne 0) {
    Write-Error "gn gen failed"
    Pop-Location
    exit 1
}

# Build Skia
Write-Host "Building Skia..."
ninja -C $OutputDir skia skparagraph skshaper skunicode_core skunicode_icu
if ($LASTEXITCODE -ne 0) {
    Write-Error "ninja build failed"
    Pop-Location
    exit 1
}

Pop-Location

# Copy icudtl.dat
$icudtlDest = Join-Path $ROOT "pc\build\native\win-x64\icudtl.dat"
$icudtlSrc = Join-Path $SKIA "$OutputDir\icudtl.dat"
if (Test-Path $icudtlSrc) {
    New-Item -ItemType Directory -Force (Split-Path $icudtlDest) | Out-Null
    Copy-Item $icudtlSrc $icudtlDest -Force
    Write-Host "Copied icudtl.dat to $icudtlDest"
}

Write-Host "Skia build complete at $outPath"