#requires -Version 7.0
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [ValidatePattern('^[A-Za-z0-9_=+/.-]+$')]
    [string]$OAuthReferenceId = 'ZTQ0YzJjYTQtNmY5OC00YWY1LTgyNTYtZDcxOTEwY2ZjZTA3IyMxZDVjZTgxNi0zY2Y3LTRlNDUtOTY5Ni00MThiOTkzNWNmNjQ=',

    [string]$WiqdPath = 'wiqd'
)

$ErrorActionPreference = 'Stop'
$tenantId = 'e44c2ca4-6f98-4af5-8256-d71910cfce07'
$originalAppId = '162a5002-a624-4f49-a929-c36eb5d715c7'
$manifestPath = Join-Path $PSScriptRoot 'appPackage\manifest.json'
$environmentPath = Join-Path $PSScriptRoot 'env\.env.dev'
$manifestText = Get-Content -LiteralPath $manifestPath -Raw
$manifest = $manifestText | ConvertFrom-Json
$environmentText = Get-Content -LiteralPath $environmentPath -Raw

if ($manifest.id -ne '${{TEAMS_APP_ID}}') {
    throw 'Expected a TEAMS_APP_ID manifest placeholder. Refusing to deploy a hard-coded app ID.'
}
if ($environmentText -match "(?im)^\s*TEAMS_APP_ID\s*=\s*[`"']?$originalAppId[`"']?\s*$") {
    throw 'The dev environment points to the original MyIQ app. Refusing to overwrite it.'
}
if ($environmentText -notmatch '(?m)^AGENT_SCOPE=shared\s*$') {
    throw 'Expected AGENT_SCOPE=shared in env\.env.dev. Review deployment scope before continuing.'
}
if ($environmentText -notmatch "(?m)^M365_TENANT_ID=$tenantId\s*$") {
    throw 'The dev environment tenant does not match the intended deployment tenant.'
}
$connectors = @($manifest.agentConnectors)
if ($connectors.Count -ne 1 -or
    $connectors[0].toolSource.remoteMcpServer.authorization.type -ne 'OAuthPluginVault') {
    throw 'Expected exactly one OAuthPluginVault MCP connector.'
}
$referencePattern = [regex]::new('("referenceId"\s*:\s*")[^"]*(")')
if ($referencePattern.Matches($manifestText).Count -ne 1) {
    throw 'Expected exactly one OAuth reference ID in the manifest.'
}

if (!$PSCmdlet.ShouldProcess(
    "MyIQ-wiqd dev in tenant $tenantId",
    'Sign in, save the supplied OAuth reference, provision a separate app, package, validate and submit it to the organization catalog'
)) {
    return
}

$wiqdCommand = Get-Command -Name $WiqdPath -CommandType Application, ExternalScript -ErrorAction SilentlyContinue |
    Select-Object -First 1
if (!$wiqdCommand) {
    throw "WIQD was not found. Add WIQD and its supported Node.js runtime to PATH, or supply -WiqdPath with the full launcher path. See README.md for task-local setup."
}
$wiqd = $wiqdCommand.Source
function Invoke-Wiqd {
    param([string[]]$Arguments)
    & $wiqd @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "WIQD '$($Arguments -join ' ')' failed with exit code $LASTEXITCODE. Deployment stopped; earlier steps may have completed."
    }
}

Push-Location $PSScriptRoot
try {
    Write-Host "Sign in to Microsoft 365 tenant $tenantId. Choose 'Skip Marketplace setup' if prompted; Partner Center is not needed for organization catalog publishing."
    # The aggregate --tenant option targets Marketplace setup, not the Core provider.
    Invoke-Wiqd -Arguments @('auth', 'login', '--interactive')
    Invoke-Wiqd -Arguments @('auth', 'status')
    Write-Warning "Verify that the Microsoft 365 account belongs to tenant $tenantId before continuing; the environment tenant value does not enforce interactive sign-in. OAuth registration access must cover the new app ID."
    if ((Read-Host "Confirm Microsoft 365 is signed in to tenant $tenantId (type YES)") -cne 'YES') {
        throw 'Tenant confirmation was not provided. Deployment stopped before changing the manifest or provisioning.'
    }

    $updatedManifest = $referencePattern.Replace($manifestText, {
        param($match)
        $match.Groups[1].Value + $OAuthReferenceId + $match.Groups[2].Value
    })
    Set-Content -LiteralPath $manifestPath -Value $updatedManifest -NoNewline -Encoding utf8NoBOM

    Invoke-Wiqd -Arguments @('plugin', 'validate', '--mode', 'source', '--env', 'dev')
    Invoke-Wiqd -Arguments @('plugin', 'provision', '--env', 'dev')
    Invoke-Wiqd -Arguments @('plugin', 'package', '--env', 'dev')
    $packagePath = Join-Path $PSScriptRoot 'appPackage\build\appPackage.dev.zip'
    if (!(Test-Path -LiteralPath $packagePath -PathType Leaf)) {
        throw "Expected package was not created: $packagePath"
    }
    Invoke-Wiqd -Arguments @('plugin', 'validate', '--mode', 'package', '--env', 'dev', '--package-file', $packagePath)
    Invoke-Wiqd -Arguments @('plugin', 'publish', '--env', 'dev')
    Write-Host "Deployment, package validation and organization catalog submission completed. Package: $packagePath"
    Write-Host 'Review the submission in Microsoft 365 Admin Center > Agents. Admin approval and assignment may still be required.'
}
finally {
    Pop-Location
}
