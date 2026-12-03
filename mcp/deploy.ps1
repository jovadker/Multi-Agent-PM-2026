#requires -Version 7.0
[CmdletBinding()]
param(
    [string]$SubscriptionId = "af8480ab-0054-4500-bdd8-bf0b553c8812",
    [string]$ResourceGroup = "rg.portfoliomanagement.function",
    [string]$Location = "swedencentral",
    [string]$Tenant = "caldova98029632.onmicrosoft.com",
    [string]$ServerAppId,
    [string[]]$AllowedClientAppIds = @("6317c327-c8b8-411a-bd6e-2482e7667933"),
    [switch]$ValidateOnly
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

function Invoke-Az {
    param([string[]]$Arguments)
    $result = & az @Arguments --only-show-errors --output json
    if ($LASTEXITCODE -ne 0) { throw "az $($Arguments[0..1] -join ' ') failed (exit $LASTEXITCODE)." }
    if ($result) { ($result -join "`n") | ConvertFrom-Json }
}

foreach ($tool in "az", "dotnet") {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "Install '$tool' before deployment." }
}
$build = Join-Path $PSScriptRoot ".build"
$publish = Join-Path $build "publish"
$statePath = Join-Path $PSScriptRoot ".deployment-$ResourceGroup.json"
$template = Join-Path $PSScriptRoot "iac\main.bicep"
$metadata = Invoke-RestMethod "https://login.microsoftonline.com/$Tenant/v2.0/.well-known/openid-configuration"
$tenantId = ([uri]$metadata.issuer).Segments[1].Trim("/")
$account = Invoke-Az @("account", "show", "--subscription", $SubscriptionId)
if ($account.tenantId -ne $tenantId) {
    throw "Sign in to the target directory first: az login --tenant $tenantId. The subscription must be accessible in that session."
}
$regions = Invoke-Az @("functionapp", "list-flexconsumption-locations", "--subscription", $SubscriptionId)
if ($Location -notin @($regions.name)) { throw "Flex Consumption is not available in '$Location'." }

$null = New-Item -ItemType Directory -Force -Path $build
& dotnet publish (Join-Path $PSScriptRoot "src\GenericMcp.csproj") --configuration Release --output $publish
if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed." }
$null = Invoke-Az @("bicep", "build", "--file", $template, "--outfile", (Join-Path $build "main.json"))
if ($ValidateOnly) {
    Write-Host "Preflight, build and Bicep compilation succeeded. No cloud changes made."
    return
}

$groupExists = Invoke-Az @("group", "exists", "--subscription", $SubscriptionId, "--name", $ResourceGroup)
if ($groupExists) {
    $group = Invoke-Az @("group", "show", "--subscription", $SubscriptionId, "--name", $ResourceGroup)
    if ($group.tags.component -ne "generic-mcp" -or $group.location -ne $Location) {
        throw "Resource group '$ResourceGroup' already exists but is not the expected MCP group in $Location."
    }
}
else {
    $null = Invoke-Az @("group", "create", "--subscription", $SubscriptionId, "--name", $ResourceGroup,
        "--location", $Location, "--tags", "component=generic-mcp")
}

$marker = "generic-mcp:$SubscriptionId/$ResourceGroup"
$displayName = "Generic MCP ($ResourceGroup)"
if (-not $ServerAppId -and (Test-Path -LiteralPath $statePath)) {
    $state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
    if ($state.subscriptionId -ne $SubscriptionId -or $state.resourceGroup -ne $ResourceGroup -or $state.tenantId -ne $tenantId) {
        throw "Saved deployment context differs. Supply -ServerAppId explicitly for the intended context."
    }
    $ServerAppId = $state.serverAppId
}
if ($ServerAppId) {
    $application = Invoke-Az @("ad", "app", "show", "--id", $ServerAppId)
}
else {
    $matches = @(Invoke-Az @("ad", "app", "list", "--display-name", $displayName) | Where-Object { $_.displayName -eq $displayName })
    if ($matches.Count -gt 1) { throw "Ambiguous app registrations. Supply -ServerAppId." }
    if ($matches.Count -eq 1) {
        $application = $matches[0]
        if ($application.notes -ne $marker) { throw "Existing app is not owned by this deployment. Supply its ID explicitly to authorize reuse." }
    }
    else {
        $bodyPath = Join-Path $build "registration.json"
        @{ displayName = $displayName; signInAudience = "AzureADMyOrg"; notes = $marker } |
            ConvertTo-Json | Set-Content -LiteralPath $bodyPath -Encoding utf8
        $application = Invoke-Az @("rest", "--method", "POST", "--url", "https://graph.microsoft.com/v1.0/applications", "--body", "@$bodyPath")
    }
    $ServerAppId = $application.appId
}
if ($application.signInAudience -ne "AzureADMyOrg") { throw "The server app must be single-tenant." }
@{ subscriptionId = $SubscriptionId; resourceGroup = $ResourceGroup; tenantId = $tenantId; serverAppId = $ServerAppId } |
    ConvertTo-Json | Set-Content -LiteralPath $statePath -Encoding utf8

$scopes = @($application.api.oauth2PermissionScopes)
$scope = $scopes | Where-Object value -eq "mcp.access"
if (-not $scope) {
    $scope = @{
        id = [guid]::NewGuid().ToString()
        value = "mcp.access"
        type = "User"
        isEnabled = $true
        adminConsentDisplayName = "Access the simulated MCP tools"
        adminConsentDescription = "Read simulated Customers and Orders as the signed-in user."
        userConsentDisplayName = "Access the simulated MCP tools"
        userConsentDescription = "Read simulated Customers and Orders on your behalf."
    }
    $scopes += $scope
}
if (-not $scope.isEnabled) { throw "The existing mcp.access scope is disabled." }
$patch = @{
    identifierUris = @(@($application.identifierUris) + "api://$ServerAppId" | Select-Object -Unique)
    api = @{
        requestedAccessTokenVersion = 2
        oauth2PermissionScopes = $scopes
    }
}
$patchPath = Join-Path $build "registration-update.json"
$patch | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $patchPath -Encoding utf8
$null = Invoke-Az @("rest", "--method", "PATCH", "--url", "https://graph.microsoft.com/v1.0/applications/$($application.id)", "--body", "@$patchPath")
$principals = @(Invoke-Az @("ad", "sp", "list", "--filter", "appId eq '$ServerAppId'"))
if ($principals.Count -eq 0) { $null = Invoke-Az @("ad", "sp", "create", "--id", $ServerAppId) }

$clientParametersPath = Join-Path $build "allowed-clients.parameters.json"
@{
    '$schema'      = "https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#"
    contentVersion = "1.0.0.0"
    parameters     = @{ allowedClientApplications = @{ value = @($AllowedClientAppIds) } }
} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $clientParametersPath -Encoding utf8
$deploymentArguments = @(
    "--subscription", $SubscriptionId, "--resource-group", $ResourceGroup,
    "--template-file", $template,
    "--parameters", "location=$Location", "tenantId=$tenantId", "serverAppId=$ServerAppId", "@$clientParametersPath"
)
$null = Invoke-Az (@("deployment", "group", "validate") + $deploymentArguments)
& az deployment group what-if @deploymentArguments --only-show-errors
if ($LASTEXITCODE -ne 0) { throw "Infrastructure preview failed." }
$deployment = Invoke-Az (@("deployment", "group", "create", "--name", "generic-mcp") + $deploymentArguments)
$outputs = $deployment.properties.outputs
$functionName = $outputs.functionName.value
$endpoint = $outputs.mcpEndpoint.value

$zip = Join-Path $build "app.zip"
Add-Type -AssemblyName System.IO.Compression.FileSystem
if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
[System.IO.Compression.ZipFile]::CreateFromDirectory($publish, $zip)
$null = Invoke-Az @(
    "functionapp", "deployment", "source", "config-zip",
    "--subscription", $SubscriptionId, "--resource-group", $ResourceGroup,
    "--name", $functionName, "--src", $zip, "--build-remote", "false", "--timeout", "600"
)

$ready = $false
for ($attempt = 0; $attempt -lt 24; $attempt++) {
    $response = Invoke-WebRequest -Uri $endpoint -SkipHttpErrorCheck
    if ([int]$response.StatusCode -eq 401 -and $response.Headers["WWW-Authenticate"]) {
        $functions = @(Invoke-Az @(
            "functionapp", "function", "list", "--subscription", $SubscriptionId,
            "--resource-group", $ResourceGroup, "--name", $functionName
        ))
        $names = @($functions | ForEach-Object { ($_.name -split "/")[-1] })
        if ("GetSchema" -in $names -and "ExecuteQuery" -in $names) { $ready = $true; break }
    }
    Start-Sleep -Seconds 10
}
if (-not $ready) { throw "The MCP endpoint did not become ready with mandatory OAuth authentication: $endpoint" }
$origin = ([uri]$endpoint).GetLeftPart([System.UriPartial]::Authority)
$resourceMetadata = Invoke-RestMethod "$origin/.well-known/oauth-protected-resource"
if (-not $resourceMetadata.authorization_servers) { throw "OAuth protected-resource discovery is missing." }

Write-Host "Deployed MCP endpoint: $endpoint"
Write-Host "Tenant ID: $tenantId"
Write-Host "Server application ID: $ServerAppId"
Write-Host "Delegated scope: api://$ServerAppId/mcp.access"
Write-Host "Anonymous rejection and OAuth discovery verified. Perform authenticated MCP calls using this delegated scope."
