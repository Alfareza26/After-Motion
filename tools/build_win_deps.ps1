# Build dependencies for Windows D3D12 build
# Usage: .\build_win_deps.ps1 [-SkiaOutputDir out/win-x64]

param(
    [string]$SkiaOutputDir = "out/win-x64"
)

$ErrorActionPreference = 'Stop'
$ROOT = Resolve-Path "$PSScriptRoot\.."
$SKIA = Join-Path $ROOT "third_party\skia"
$GN_SRC = Join-Path $ROOT "third_party\gn-src"
$GN_PREBUILT = Join-Path $ROOT "third_party\gn-prebuilt.exe"

Write-Host "=== Setting up MSVC environment ==="

# Set up MSVC environment
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if (Test-Path $vswhere) {
    $vs = & $vswhere -latest -products * -require Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($vs) {
        $env:PATH = (Split-Path -Parent $vswhere) + ';' + $env:PATH
        $vcvars = Join-Path $vs 'VC\Auxiliary\Build\vcvars64.bat'
        cmd /c "`"$vcvars`" && set" | ForEach-Object {
            if ($_ -match '^([^=]+)=(.*)$') { [Environment]::SetEnvironmentVariable($matches[1], $matches[2], 'Process') }
        }
        Write-Host "MSVC environment set from VS at $vs"
    }
}

# Find or build gn
$gnExe = $null
if (Test-Path $GN_PREBUILT) {
    # Check if it's executable
    try {
        $testResult = & $GN_PREBUILT --version 2>$null
        if ($LASTEXITCODE -eq 0) {
            $gnExe = $GN_PREBUILT
            Write-Host "Using prebuilt gn from $GN_PREBUILT"
        }
    } catch {}
}

# Check if gn-src has a working build
if (-not $gnExe) {
    $gnSrcOut = Join-Path $GN_SRC "out"
    if (Test-Path $gnSrcOut) {
        # Try to find gn.exe in various possible locations
        $possibleLocations = @(
            Join-Path $GN_SRC "out\obj\gn.exe",
            Join-Path $GN_SRC "out\gn.exe",
            Join-Path $GN_SRC "out\src\gn.exe"
        )
        
        foreach ($loc in $possibleLocations) {
            if (Test-Path $loc) {
                $gnExe = $loc
                Write-Host "Found gn at $loc"
                break
            }
        }
    }
}

# Build gn if needed
if (-not $gnExe) {
    Write-Host "Building gn from source..."
    
    if (-not (Test-Path $GN_SRC)) {
        git clone https://gn.googlesource.com/gn $GN_SRC
    }
    
    Push-Location $GN_SRC
    git fetch --depth 1 origin b2afae122eeb6ce09c52d63f67dc53fc517dbdc8
    git checkout -q FETCH_HEAD
    
    # Build gn with ninja  
    python3 build/gen.py --no-last-commit-position
    ninja -C out gn
    
    if ($LASTEXITCODE -ne 0) {
        Pop-Location
        throw "Failed to build gn"
    }
    
    $gnExe = Join-Path $GN_SRC "out\obj\gn.exe"
    if (-not (Test-Path $gnExe)) {
        $gnExe = Join-Path $GN_SRC "out\gn.exe"
    }
    Pop-Location
}

if (-not (Test-Path $gnExe)) {
    throw "Could not find gn binary at $gnExe"
}

Write-Host "Using gn: $gnExe"
$gnExe = Get-Item $gnExe | Select-Object -ExpandProperty FullName

# Create Skia output directory
$outPath = Join-Path $SKIA $SkiaOutputDir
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

# Disable unused backends
skia_use_daw = false
skia_enable_tools = false
skia_enable_pdf = false

# Skia features
skia_use_system_expat = false
skia_use_system_freetype2 = false
skia_use_system_harfbuzz = false
skia_use_system_icu = false
skia_use_system_libjpeg_turbo = false
skia_use_system_libpng = false
skia_use_system_libwebp = false
skia_use_system_zlib = false
skia_use_system_spirv = false

# Optional features disabled for desktop
skia_use_piex = false
skia_use_libavif = false
skia_use_libjxl_decode = false
skia_use_perfetto = false
skia_enable_skottie = false
skia_use_icu = true
skia_use_harfbuzz = true
skia_enable_skshaper = true
skia_enable_skparagraph = true
skia_enable_threadlocal_strikecache = true

# D3D12 specific
skia_enable_d3d12_ma = true
skia_enable_direct3d_debug_layer = false

# Compiler flags for AMD Zen 2
extra_cflags = [ "/O2", "/arch:AVX2", "/favor:AMD64", "/GL", "/Gy" ]
extra_cflags_cc = [ "/O2", "/arch:AVX2", "/favor:AMD64", "/GL", "/Gy" ]
extra_asmflags = [ "/O2" ]

# Linker flags
linker_flags = [ "/LTCG", "/OPT:REF", "/OPT:ICF" ]

# MSVC runtime
use_multi_threaded_dll = true

# Windows SDK detection
win_sdk_version = ""
win_vc = ""
"@ | Set-Content $argsPath

Write-Host "Generated args at $argsPath"

# Generate build files
Push-Location $SKIA
& $gnExe gen $SkiaOutputDir
if ($LASTEXITCODE -ne 0) {
    Pop-Location
    throw "gn gen failed"
}

# Build Skia
Write-Host "Building Skia with ninja..."
$ninjaExe = Get-Command ninja -ErrorAction SilentlyContinue
if (-not $ninjaExe) {
    $ninjaExe = "ninja"
}
& $ninjaExe -C $SkiaOutputDir skia skparagraph skshaper skunicode_core skunicode_icu
if ($LASTEXITCODE -ne 0) {
    Pop-Location
    throw "ninja build failed"
}

Pop-Location

# Copy icudtl.dat
$icudtlDest = Join-Path $ROOT "pc\build\native\win-x64\icudtl.dat"
$icudtlSrc = Join-Path $SKIA "$SkiaOutputDir\icudtl.dat"
if (Test-Path $icudtlSrc) {
    New-Item -ItemType Directory -Force (Split-Path $icudtlDest) | Out-Null
    Copy-Item $icudtlSrc $icudtlDest -Force
    Write-Host "Copied icudtl.dat to $icudtlDest"
}

Write-Host "=== Skia build complete ==="