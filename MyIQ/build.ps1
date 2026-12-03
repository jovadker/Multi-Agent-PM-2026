param(
    [string]$OAuthReferenceId = 'ZTQ0YzJjYTQtNmY5OC00YWY1LTgyNTYtZDcxOTEwY2ZjZTA3IyNmNjQ5NWVhYi0wZThiLTQ0ZjMtYjliNS01MzdjZjVmMDNiOGI=',
    [string]$Suffix = (Get-Date -Format 'yyyyMMdd-HHmm'),
    [string]$OutputDirectory = (Join-Path $PSScriptRoot 'dist')
)

$ErrorActionPreference = 'Stop'
if ($OAuthReferenceId -notmatch '^[A-Za-z0-9_=+/.-]+$') { throw 'OAuthReferenceId contains unexpected characters.' }
if ($Suffix -notmatch '^[A-Za-z0-9._-]+$') { throw 'Suffix may contain only letters, digits, dot, underscore and hyphen.' }

$source = Join-Path $PSScriptRoot 'appPackage'
$version = (Get-Content -Raw (Join-Path $source 'manifest.json') | ConvertFrom-Json).version
$Output = Join-Path $OutputDirectory "MyIQ-v$version-$Suffix.zip"

$staging = Join-Path ([IO.Path]::GetTempPath()) ("myiq-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $staging | Out-Null
try {
    Copy-Item "$source\*" $staging
    $manifestPath = Join-Path $staging 'manifest.json'
    (Get-Content -Raw $manifestPath).Replace('{{OAUTH_REFERENCE_ID}}', $OAuthReferenceId) |
        Set-Content -NoNewline -Encoding utf8NoBOM $manifestPath
    Get-Content -Raw $manifestPath | ConvertFrom-Json | Out-Null

    New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
    if (Test-Path $Output) { Remove-Item $Output }
    Compress-Archive -Path "$staging\*" -DestinationPath $Output
    Write-Host "Created $Output"
}
finally {
    Remove-Item -Recurse -Force $staging
}
