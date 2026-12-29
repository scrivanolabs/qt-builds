#requires -Version 7.3
param(
    [Parameter(Mandatory)] [string] $WorkDir,
    [string] $HostArchive,
    [switch] $ConfigureOnly
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$arch = if ($HostArchive) { 'arm64' } else { 'x64' }
if ($env:VSCMD_ARG_TGT_ARCH -ne $arch) {
    throw "Run from a Visual Studio developer shell targeting $arch."
}

if (!$ConfigureOnly -or $HostArchive) {
    Get-Command 7z -CommandType Application | Out-Null
}

$version = (Get-Content -LiteralPath "$PSScriptRoot/../qt-version.txt" -Raw).Trim()
$modules = 'qtbase', 'qtdeclarative', 'qtshadertools', 'qtsvg', 'qt5compat'
$work = (New-Item -ItemType Directory -Path $WorkDir).FullName
$src = "$work/src"
$build = "$work/build"
$install = "$work/install"

$targetOptions = @()
if ($HostArchive) {
    $hostDir = "$work/x64"
    7z x $HostArchive "-o$hostDir"
    if ((& "$hostDir/bin/qtpaths.exe" --qt-version).Trim() -ne $version) {
        throw "The x64 host SDK must match Qt $version."
    }
    $targetOptions = @(
        '-DCMAKE_SYSTEM_NAME=Windows'
        '-DCMAKE_SYSTEM_PROCESSOR=ARM64'
        '-DQT_QMAKE_TARGET_MKSPEC=win32-arm64-msvc'
        # The Windows runner's PostgreSQL client library is x64 only.
        '-DFEATURE_sql_psql=OFF'
        "-DQT_HOST_PATH=$hostDir"
        "-DQT_HOST_PATH_CMAKE_DIR=$hostDir/lib/cmake"
    )
}

git -c core.autocrlf=false clone --depth 1 --branch "v$version" https://github.com/qt/qt5.git $src
git -C $src -c core.autocrlf=false submodule update --init --depth 1 --jobs 5 -- @modules
& "$PSScriptRoot/apply-patches.ps1" -SourceDir $src

cmake -S $src -B $build -G Ninja `
    "-DCMAKE_INSTALL_PREFIX=$install" `
    "-DQT_BUILD_SUBMODULES=$($modules -join ';')" `
    -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON `
    -DQT_BUILD_TESTS=OFF -DQT_BUILD_EXAMPLES=OFF @targetOptions
if ($ConfigureOnly) { return }

cmake --build $build
cmake --install $build
& "$PSScriptRoot/package.ps1" -Arch $arch -InstallDir $install -OutputDir "$work/dist"
