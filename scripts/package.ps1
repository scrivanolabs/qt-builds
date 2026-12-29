#requires -Version 7.3
param(
    [ValidateSet('x64', 'arm64')] [string] $Arch = 'x64',
    [Parameter(Mandatory)] [string] $InstallDir,
    [Parameter(Mandatory)] [string] $OutputDir
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

# Inspect the target DLL without executing ARM64 code on the build host.
$core = Get-Item -LiteralPath "$InstallDir/bin/Qt6Core.dll"
$reader = [System.Reflection.PortableExecutable.PEReader]::new($core.OpenRead())
try {
    $machine = $reader.PEHeaders.CoffHeader.Machine
    $expectedMachine = if ($Arch -eq 'arm64') { 'Arm64' } else { 'Amd64' }
    if ($machine.ToString() -ne $expectedMachine) { throw "Expected $Arch, found $machine" }
} finally {
    $reader.Dispose()
}

$version = $core.VersionInfo.FileVersionRaw.ToString(3)
$expected = (Get-Content -LiteralPath "$PSScriptRoot/../qt-version.txt" -Raw).Trim()
if ($version -ne $expected) { throw "Expected Qt $expected, found $version" }

if ($Arch -eq 'arm64') {
    # Qt generates absolute paths to the host tools. Keep both SDKs relocatable.
    foreach ($tool in 'qtpaths', 'qmake') {
        $wrapper = @(
            '@echo off'
            ('"%~dp0..\..\x64\bin\{0}.exe" -qtconf "%~dp0target_qt.conf" %*' -f $tool)
        )
        $wrapper | Set-Content "$InstallDir/bin/$tool.bat" -Encoding ascii
        $wrapper | Set-Content "$InstallDir/bin/host-$tool.bat" -Encoding ascii
    }
}

$dist = (New-Item -ItemType Directory -Path $OutputDir).FullName
$name = "qt-$version-msvc2022-$Arch-release.7z"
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
$tools = $check
$qtpaths = "$check/bin/qtpaths.exe"
if ($Arch -eq 'arm64') {
    $tools = Join-Path (Split-Path $dist) 'x64'
    $qtpaths = "$check/bin/host-qtpaths.bat"
}
$prefix = & $qtpaths --query QT_INSTALL_PREFIX
if ([IO.Path]::GetFullPath($prefix) -ne $check) {
    throw "Extracted Qt reports prefix $prefix instead of $check"
}
& "$tools/bin/windeployqt.exe" --version
$hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  $name" | Set-Content -LiteralPath "$dist/SHA256SUMS" -Encoding ascii
