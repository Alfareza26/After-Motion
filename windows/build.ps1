$ErrorActionPreference = 'Stop'
if (-not $env:JAVA_HOME) { throw 'JAVA_HOME must point to JDK 21' }
if (-not (Select-String -Path (Join-Path $env:JAVA_HOME 'release') -Pattern '^IMPLEMENTOR="JetBrains' -Quiet -ErrorAction SilentlyContinue)) { Write-Warning 'JAVA_HOME is not the JetBrains Runtime 21, so the app falls back to the system title bar' }
$root = Split-Path -Parent $PSScriptRoot
if (-not $env:SKIA_DIR) { $env:SKIA_DIR = Join-Path $root 'third_party/skia' }
if (-not $env:FFAMP_DEPS) { $env:FFAMP_DEPS = Join-Path $root 'third_party/FFamp/third_party/win' }
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vs) { throw 'Visual C++ Build Tools were not found' }
$env:PATH = (Split-Path -Parent $vswhere) + ';' + $env:PATH
$vcvars = Join-Path $vs 'VC/Auxiliary/Build/vcvars64.bat'
cmd /c "`"$vcvars`" >nul && set" | ForEach-Object {
    if ($_ -match '^([^=]+)=(.*)$') { [Environment]::SetEnvironmentVariable($matches[1], $matches[2], 'Process') }
}
# Keep the same compiler as pc/build/configure_and_build.bat (cl.exe): a different
# compiler would flip CMake's MSVC option branches and invalidate the build cache.
cmake -S "$root/pc/native" -B "$root/pc/build/native-win" -G Ninja -DCMAKE_C_COMPILER=cl -DCMAKE_CXX_COMPILER=cl -DCMAKE_BUILD_TYPE=Release "-DFFAMP_DEPS=$env:FFAMP_DEPS"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
cmake --build "$root/pc/build/native-win" --parallel 6
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$native = "$root/pc/build/native"
function Place($from, $name) {
    $to = Join-Path $native $name
    $old = Get-Item $to -ErrorAction SilentlyContinue
    if (-not $old -or $old.Length -ne $from.Length -or $old.LastWriteTimeUtc -ne $from.LastWriteTimeUtc) { Copy-Item $from.FullName $to -Force }
}
$icudtl = Join-Path $env:SKIA_DIR 'win-x64/icudtl.dat'
if (-not (Test-Path $icudtl)) { $icudtl = Join-Path $env:SKIA_DIR 'out/win-x64/icudtl.dat' }
Place (Get-Item $icudtl) 'icudtl.dat'
exit 0
