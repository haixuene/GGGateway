param(
    [string]$RepoRoot = (Get-Location).Path
)

$ErrorActionPreference = 'Stop'
$pluginDir = Join-Path $PSScriptRoot 'NanoBananaPlugin'
$targetDir = Join-Path $RepoRoot 'iOS\Sources\NanoBananaPlugin'

Write-Host "[NanoBananaPlugin] Copying plugin sources into $targetDir ..."
if (Test-Path $targetDir) { Remove-Item -Recurse -Force $targetDir }
Copy-Item -Recurse -Force $pluginDir $targetDir

Write-Host "[NanoBananaPlugin] Applying minimal hooks.patch ..."
git -C $RepoRoot apply --3way (Join-Path $PSScriptRoot 'hooks.patch')
if ($LASTEXITCODE -ne 0) { throw "git apply failed with exit code $LASTEXITCODE" }

Write-Host "[NanoBananaPlugin] Done!"
