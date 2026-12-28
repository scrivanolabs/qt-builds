#requires -Version 7.3
param(
    [Parameter(Mandatory)] [string] $WorkDir,
    [switch] $ConfigureOnly
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

if ($env:VSCMD_ARG_TGT_ARCH -ne 'x64') {
    throw 'Run from an x64 Visual Studio developer shell.'
}

if (!$ConfigureOnly) {
    Get-Command 7z -CommandType Application | Out-Null
}

$version = (Get-Content -LiteralPath "$PSScriptRoot/../qt-version.txt" -Raw).Trim()
$modules = 'qtbase', 'qtdeclarative', 'qtshadertools', 'qtsvg', 'qt5compat'
$work = (New-Item -ItemType Directory -Path $WorkDir).FullName
$src = "$work/src"
$build = "$work/build"
$install = "$work/install"

git -c core.autocrlf=false clone --depth 1 --branch "v$version" https://github.com/qt/qt5.git $src
git -C $src -c core.autocrlf=false submodule update --init --depth 1 --jobs 5 -- @modules
& "$PSScriptRoot/apply-patches.ps1" -SourceDir $src

cmake -S $src -B $build -G Ninja `
    "-DCMAKE_INSTALL_PREFIX=$install" `
    "-DQT_BUILD_SUBMODULES=$($modules -join ';')" `
    -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON `
    -DQT_BUILD_TESTS=OFF -DQT_BUILD_EXAMPLES=OFF
if ($ConfigureOnly) { return }

cmake --build $build
cmake --install $build
& "$PSScriptRoot/package.ps1" -InstallDir $install -OutputDir "$work/dist"
