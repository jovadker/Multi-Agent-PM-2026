<#
.SYNOPSIS
    Lists agents and tools (plugins, MCP servers, skills) in the organization catalog,
    the same inventory the Microsoft 365 admin center shows under Agents > All agents.

.DESCRIPTION
    Calls GET /beta/copilot/admin/catalog/packages (Package Management API).
    Requires an administrator account, the delegated CopilotPackages.Read.All permission
    and a Microsoft Agent 365 license. Read-only; nothing is changed.

    Sign-in uses the device code flow with the Microsoft Graph Command Line Tools client,
    so no module is needed. If your tenant has not consented to CopilotPackages.Read.All
    for that client, sign-in shows an admin-consent prompt; approve it as administrator.

.EXAMPLE
    .\Get-CopilotPackages.ps1
    .\Get-CopilotPackages.ps1 -Name '*' -Raw
#>
param(
    [string]$TenantId = 'e44c2ca4-6f98-4af5-8256-d71910cfce07',
    [string]$Name = '*MyIQ*',
    [switch]$Raw
)

$ErrorActionPreference = 'Stop'
$clientId = '14d82eec-204b-4c2f-b7e8-296a70dab67e' # Microsoft Graph Command Line Tools
$scope = 'https://graph.microsoft.com/CopilotPackages.Read.All offline_access'

$device = Invoke-RestMethod -Method Post -Uri "https://login.microsoftonline.com/$TenantId/oauth2/v2.0/devicecode" `
    -Body @{ client_id = $clientId; scope = $scope }
Write-Host $device.message -ForegroundColor Yellow

$token = $null
$deadline = (Get-Date).AddSeconds($device.expires_in)
while (-not $token -and (Get-Date) -lt $deadline) {
    Start-Sleep -Seconds $device.interval
    try {
        $token = Invoke-RestMethod -Method Post -Uri "https://login.microsoftonline.com/$TenantId/oauth2/v2.0/token" -Body @{
            grant_type  = 'urn:ietf:params:oauth:grant-type:device_code'
            client_id   = $clientId
            device_code = $device.device_code
        }
    }
    catch {
        $err = $_.ErrorDetails.Message | ConvertFrom-Json -ErrorAction SilentlyContinue
        if ($err.error -ne 'authorization_pending') { throw ($err.error_description ?? $_.Exception.Message) }
    }
}
if (-not $token) { throw 'Sign-in timed out.' }
$headers = @{ Authorization = "Bearer $($token.access_token)" }

function Get-Packages([string]$filter) {
    $uri = 'https://graph.microsoft.com/beta/copilot/admin/catalog/packages'
    if ($filter) { $uri += '?$filter=' + [uri]::EscapeDataString($filter) }
    while ($uri) {
        $page = Invoke-RestMethod -Method Get -Uri $uri -Headers $headers
        $page.value
        $uri = $page.'@odata.nextLink'
    }
}

# Default listing returns agents only; tools need an explicit elementTypes filter.
$packages = @()
$packages += Get-Packages $null
$packages += Get-Packages "elementTypes/any(e:e eq 'AgentConnectors' or e eq 'AgentSkills')"
$packages = $packages | Sort-Object id -Unique

Write-Host "Total packages in catalog: $(@($packages).Count)"
$matches = @($packages | Where-Object { $_.displayName -like $Name })
Write-Host "Matching '$Name': $($matches.Count)`n"

if ($Raw) { $matches | ConvertTo-Json -Depth 8; return }
$matches | Select-Object id, displayName, version, @{n = 'elementTypes'; e = { $_.elementTypes -join ',' } },
    lastModifiedDateTime, @{n = 'isBlocked'; e = { $_.isBlocked } }, @{n = 'availability'; e = { $_.availability } } |
    Format-List
