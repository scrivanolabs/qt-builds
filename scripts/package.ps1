#requires -Version 7.3
param(
    [Parameter(Mandatory)] [string] $InstallDir,
    [Parameter(Mandatory)] [string] $OutputDir
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$version = (& "$InstallDir/bin/qtpaths.exe" --qt-version).Trim()
$expected = (Get-Content -LiteralPath "$PSScriptRoot/../qt-version.txt" -Raw).Trim()
if ($version -ne $expected) { throw "Expected Qt $expected, found $version" }

$dist = (New-Item -ItemType Directory -Path $OutputDir).FullName
$name = "qt-$version-msvc2022-x64-release.7z"
$archive = Join-Path $dist $name
Push-Location -LiteralPath $InstallDir
try {
    7z a -t7z -mx=3 $archive '.\*'
} finally {
    Pop-Location
}

$check = Join-Path (Split-Path $dist) 'verify'
if (Test-Path -LiteralPath $check) { throw "Directory already exists: $check" }
7z x $archive "-o$check"
$prefix = & "$check/bin/qtpaths.exe" --query QT_INSTALL_PREFIX
if ([IO.Path]::GetFullPath($prefix) -ne $check) {
    throw "Extracted Qt reports prefix $prefix instead of $check"
}
& "$check/bin/windeployqt.exe" --version
$hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  $name" | Set-Content -LiteralPath "$dist/SHA256SUMS" -Encoding ascii
