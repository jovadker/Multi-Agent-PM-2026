# MCP deployment plan

Status: Blocked during validation

The earlier validation and deployment evidence below is historical. The
current deployment was to be validated in two stages: first validate and create only
the requested resource group at subscription scope; then validate the Function
template and preview it against that new group before deploying the Function.
Validation in the old group was denied and will not be retried.

The required validation helper for the subscription-scope group template was
also denied because its effects were not approved. No validation-complete
status was recorded and no new resources were created. An independent
subscription what-if preview succeeded and showed only the new resource
group, but does not replace the required validation workflow.

## Current deployment approach

- Subscription `af8480ab-0054-4500-bdd8-bf0b553c8812`, Sweden Central,
  new resource group `rg.portfoliomanagement.function`. Do not modify or delete old resources.
- Public Entra-protected MCP Function endpoint, VNet-integrated Flex plan,
  dedicated delegated integration subnet and private-endpoint subnet.
- Dedicated storage with public network access disabled; Blob and Queue
  private endpoints and private DNS, with managed-identity storage access.
- Build and publish the local Function package using the existing script;
  no GitHub publication or Deployment Center configuration is possible until
  the owner publishes the local source to the requested public repository.
- Validate resource-group creation, Bicep, quotas, inherited policy, and
  deployment preview. Deploy, then verify private endpoint approval, DNS,
  managed-identity roles, code publication, authentication and tools.
- GitHub CI/CD, authenticated tool calls requiring a client/consent, and
  private package-staging support remain contingent on actual availability.

## Earlier private-ingress investigation (superseded by current approach)

Prepare a separate resource group, isolated Function networking and private
storage connectivity, with GitHub-based Function code deployment through
Deployment Center. Preserve the previous deployment; the user will delete it.
Investigate Flex deployment support for private storage and GitHub runner
network access before selecting a deployment architecture.

### Findings and blocking decisions

- The local `mcp` directory is untracked and absent from the public GitHub
  repository on both `main` and `foundry`. A GitHub workflow cannot deploy it
  until the owner publishes the desired source and identifies a branch.
- [Microsoft's continuous deployment guidance](https://learn.microsoft.com/en-us/azure/azure-functions/functions-continuous-deployment)
  says Deployment Center does not enable continuous deployment for a Function
  with inbound network restrictions. For a private Function, configure the
  GitHub Actions workflow directly and use a runner with private network
  connectivity and private DNS; the availability and ownership of such a runner
  are unknown.
- Outbound VNet integration and private inbound access are distinct. A private
  Function endpoint is not directly reachable from public Microsoft 365 Copilot.
  Keep the Function private unless the owner explicitly chooses another ingress.
- Blob and queue private endpoints and private DNS are needed for the current
  storage usage, along with a properly delegated Flex integration subnet.
  Verify that the deployment service itself can stage packages into private
  storage before claiming an end-to-end deployment is supported.
- Proposed defaults, subject to approval: `rg-mcp-private`, Sweden Central,
  subscription `af8480ab-0054-4500-bdd8-bf0b553c8812`. No cloud or repository
  resources were created for this new request. No existing resources were deleted.
- The requested Deployment Center plus private ingress combination is not
  supported as stated. Do not silently relax networking or bypass tenant policy.

Recipe: Azure CLI + Bicep, resource-group scope.

Implement a minimal .NET 10 isolated Azure Functions MCP server under `mcp`.
Expose `get_schema` and `execute_query` with fixed simulated Customers/Orders data.
Use tenant-only Entra OAuth and the native Functions MCP extension.
No test projects, database, Copilot agent registration, or unrelated resource changes.

## Azure context

- Subscription: `af8480ab-0054-4500-bdd8-bf0b553c8812`
- Existing resource group: `rg-portfoliomanagement`
- Location: `swedencentral`
- Authentication tenant: `caldova98029632.onmicrosoft.com`
- Hosting: Linux Flex Consumption, scale to zero

## Execution

Create `mcp\src`, `mcp\iac\main.bicep`, `mcp\deploy.ps1` and documentation.
Build/publish, compile Bicep and parse PowerShell; no automated test suites.
Invoke Azure validation before deployment. Deploy infrastructure and code together.
Verify readiness, authentication rejection/discovery and authenticated MCP tools where authorized.

Built-in MCP authentication integration is preview, accepted by the user.
Keep credentials out of source/logs. Require appropriate audience, tenant and delegated scope.
Create only MCP-specific resources and the server app registration; preserve existing resources.
Flex executions, storage and monitoring incur charges. Do not silently substitute regions.

## Preparation evidence

Tenant resolved to `e44c2ca4-6f98-4af5-8256-d71910cfce07`; current Azure CLI
session is the supplied Caldova administrator and can read the resource group.
Flex Consumption availability in Sweden Central was confirmed.
`mcp\deploy.ps1 -ValidateOnly` passed: PowerShell parsing, .NET publish and Bicep
compilation. No test suites were added or run. No cloud changes yet.

## Validation steps (current approach; incomplete)

- Core validation: CLI, authentication, build, ARM validation and what-if.
- Container build: not applicable (no container).
- Azure Policy validation.
- Static identity/role verification.
- Node.js runtime check: not applicable; application runtime is dotnet-isolated 10.0.

## Role Assignment Verification

Status: Verified in code.
The app's user-assigned identity has Storage Blob Data Owner for host secrets and
deployment packages and Storage Queue Data Contributor for MCP queues, both
scoped to the dedicated storage account. Monitoring Metrics Publisher is scoped
to the dedicated Application Insights component. No real data source or extra
Graph permission is used. Local development uses Azurite rather than Azure data roles.

## Validation Proof for earlier deployment (not the current approach)

- `mcp\deploy.ps1 -ValidateOnly`: PASS, including .NET 10 publish and Bicep compilation.
- PowerShell syntax parser: PASS.
- Required Azure validation helper: OVERALL PASS; CLI/auth/build/ARM validation/
  what-if passed. Preview: 14 creates, zero modifications or deletions.
- Pre-registration ARM validation used a placeholder app ID; deploy.ps1 validates
  again with the actual registration before deploying.
- Subscription policies reviewed: Defender initiatives for data protection, SQL
  and open-source databases; no conflicting requirements for this deployment.
  No resource-group-level assignments were returned.
- Functions metadata contains exactly GetSchema and ExecuteQuery MCP triggers.
- No automated test suites added or run, as requested.

## Permission adjustment

The initial deployment command was denied because the script preauthorized Azure
CLI for delegated tokens. No command executed. Removed all client preauthorization
and consent-grant writes rather than retrying that effect. The safer deployment
creates only the server registration/scope and Azure resources. Authenticated tool
checks will require a separately authorized client/user flow later; no token
authority is granted to the deployment tooling.

The safer deployment command was also denied because the earlier denial still
covers deployment. Neither command executed. No Azure resource or Entra
registration was created; live endpoint and MCP checks remain blocked.
An independent attempt to inspect an external NuGet cache README was denied at
the filesystem boundary; that read was not retried.

Final PowerShell syntax check passed after removing client preauthorization.
Cleanup of the validation-generated `mcp\iac\main.json` was denied; the file was
left in place and is ignored as generated output. No cleanup deletion was retried.

## Deployment attempt

The later authorized retry created the server app registration and the Azure
resources; ARM deployment `generic-mcp` succeeded. Code publication failed
twice with storage BlobUploadFailedException/403. The storage account
`azsti5rz7v2rgvy5m` has public network access disabled; management-group policy
`MCAPSGovDeployPolicies`, definition `StorageAccount_PublicNetwork_Modify`,
modified that setting. The app has no private storage network path. The earlier
policy validation did not discover this inherited management-group assignment.
No policy exception or bypass was attempted.

The function app `azfunci5rz7v2rgvy5m` is provisioned but code publication and
live verification did not succeed. The Entra server application ID is
`9b68a3ca-d5eb-4ef5-aeea-ccf05b1cbdbf`. Resources remain in place and may incur
charges. Resolve the network architecture with the governance owner before
retrying.
