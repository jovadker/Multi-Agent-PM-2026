#requires -Version 7.0
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$node = Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1
if (!$node) {
    throw 'Install Node.js LTS with: winget install --id OpenJS.NodeJS.LTS --exact --source winget. Then restart your terminal and run this script again.'
}
$nodeVersionText = & $node.Source --version
if ($LASTEXITCODE -ne 0) {
    throw 'Node.js could not start. Repair your Node.js installation before continuing.'
}
$nodeVersion = [version]($nodeVersionText.Trim() -replace '^v', '')
if ($nodeVersion -lt [version]'24.15.0') {
    throw "Node.js $nodeVersion is too old; WIQD requires 24.15.0 or later. Run: winget upgrade --id OpenJS.NodeJS.LTS --exact --source winget. Then restart your terminal and retry."
}
if (!(Get-Command npm.cmd -CommandType Application -ErrorAction SilentlyContinue)) {
    throw 'npm.cmd was not found on PATH. Repair your Node.js installation, restart your terminal and retry.'
}

$installerPath = Join-Path ([IO.Path]::GetTempPath()) ("install-wiqd-" + [guid]::NewGuid() + '.ps1')
try {
    Write-Host 'Downloading the official Microsoft WIQD installer...'
    Invoke-WebRequest -Uri 'https://aka.ms/wiqd/install.ps1' -OutFile $installerPath
    & (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File $installerPath
    if ($LASTEXITCODE -ne 0) {
        throw "The official WIQD installer failed with exit code $LASTEXITCODE. See its output above."
    }
    Write-Host 'Official WIQD setup completed. Open a NEW PowerShell terminal, then run: wiqd --version'
    Write-Host 'From the MyIQ-wiqd folder, run: .\deploy.ps1'
}
finally {
    if (Test-Path -LiteralPath $installerPath) {
        Remove-Item -LiteralPath $installerPath
    }
}
