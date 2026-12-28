#requires -Version 7.3
param(
    [Parameter(Mandatory)] [string] $SourceDir,
    [string] $PatchDir = "$PSScriptRoot/../patches"
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$patches = Get-ChildItem -LiteralPath $PatchDir -Recurse -File -Filter '*.patch' |
    Sort-Object FullName
foreach ($patch in $patches) {
    $module = $patch.Directory.Name
    $target = Join-Path $SourceDir $module
    if ($patch.Directory.Parent.FullName -ne (Get-Item -LiteralPath $PatchDir).FullName -or
        !(Test-Path -LiteralPath "$target/.git")) {
        throw "Expected patches/<checked-out module>/$($patch.Name)"
    }

    Write-Host "Applying $module/$($patch.Name)"
    git -C $target apply --check -- $patch.FullName
    git -C $target apply -- $patch.FullName
}
