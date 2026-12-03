# Generic sample MCP server

Small C#/.NET 10 isolated Azure Functions app with two tools and no database:

| Tool | Input | Result |
| --- | --- | --- |
| `get_schema` | `{}` | Customers/Orders columns, types, relationship and query names |
| `execute_query` | `{"query_name":"list_customers"}` | Two simulated customers |
| `execute_query` | `{"query_name":"list_orders"}` | Three simulated orders |
| `execute_query` | `{"query_name":"sales_summary"}` | Three orders totaling EUR 350 |

Query results contain `query_name`, `columns`, `rows`, `row_count` and
`simulated: true`. Rows are arrays in column order. Invalid query names produce
an MCP tool error (`isError: true`). This server does **not** execute SQL.

## Files

- [src](./src): tool functions, sample data and Functions configuration.
- [iac/main.bicep](./iac/main.bicep): Linux Flex Consumption hosting, VNet
  integration, private storage endpoints and DNS, identity and monitoring.
- [deploy.ps1](./deploy.ps1): builds, provisions the server registration and
  infrastructure, and deploys the code together.

The transport and JSON-RPC implementation come from the native Functions MCP
extension. The MCP SDK bridge and built-in MCP OAuth integration currently use
preview features. The infrastructure follows the
[official Functions MCP sample](https://github.com/Azure-Samples/remote-mcp-functions-dotnet).

## Deploy

Prerequisites: PowerShell 7, .NET 10 SDK, Azure CLI with Bicep, permission to
create resources and role assignments in the resource group, and permission to
create/update app registrations in the Caldova directory.

Sign in interactively as an authorized Caldova administrator. No password is
stored or accepted by the script.

```powershell
az login --tenant caldova98029632.onmicrosoft.com
.\mcp\deploy.ps1 -ValidateOnly
.\mcp\deploy.ps1
```

Defaults:

- Subscription: `af8480ab-0054-4500-bdd8-bf0b553c8812`
- New resource group: `rg.portfoliomanagement.function`
- Region: `swedencentral`
- Sign-in tenant: `caldova98029632.onmicrosoft.com`

The script uses explicit subscription arguments, does not change CLI defaults,
and does not touch existing Foundry or Power Platform resources. It previews
infrastructure changes before applying them. Flex executions, storage and
monitoring incur charges; scale-to-zero can introduce cold starts.

The script creates/reuses a marked single-tenant **server** app registration,
exposing `api://<server-app-id>/mcp.access`. Its non-secret ID is saved in the
ignored `.deployment-<resource-group>.json`. Reruns preserve scope IDs and existing permissions.
Use `-ServerAppId <id>` to explicitly authorize reuse of an existing
single-tenant registration. The script does not preauthorize clients or grant
delegated consent. No new client secret is needed for the server.

Build output and the ZIP are ignored under `.build`. Failed deployments stop
with an error; they are not automatically rolled back or deleted. Fix the
reported issue and rerun. Readiness checks use bounded retries.

## Authentication

The public HTTPS endpoint is:

```text
https://<actual-function-host>/runtime/webhooks/mcp
```

Azure Easy Auth requires a valid Entra bearer token with the server API's
audience and the Caldova tenant's issuer. Tools additionally require the
`mcp.access` delegated scope from the platform-injected authenticated principal.
Tokens for Azure Resource Manager or Microsoft Graph are not valid here.
Application-only access is not supported.

The Functions webhook itself is configured `Anonymous` **only because mandatory
Easy Auth protects the entire Azure app**. Do not deploy the code to an
unprotected Function App. OAuth resource metadata is available at
`/.well-known/oauth-protected-resource`; unauthorized requests return HTTP 401
with a bearer challenge.

Authenticated tool checks require a separately authorized OAuth client and user
sign-in/consent. Configure that client using the later integration steps below.
The deployment script verifies anonymous rejection and OAuth metadata only;
it does not grant itself token authority. Do not substitute a management token,
Function key, or anonymous access.

## Run locally

Install Functions Core Tools v4 and start Azurite. From `mcp\src`:

```powershell
Copy-Item .\local.settings.json.example .\local.settings.json
func start --port 7071
```

Connect an MCP HTTP client to
`http://localhost:7071/runtime/webhooks/mcp`. Keep development access restricted
to the local machine. Local Core Tools does not run Azure Easy Auth.
`MCP_LOCAL_DEVELOPMENT=true` explicitly bypasses tool authorization locally;
the bypass is disabled when Azure's `WEBSITE_INSTANCE_ID` is present.
Never configure the local development flag on a hosted server.

No test project or automated test suite is included. Build and direct deployed
MCP/authentication smoke checks are the intended verification path. The current
implementation has passed build and Bicep compilation. The revised private
network deployment has not yet been deployed or verified: the required
pre-deployment validation command was denied. An earlier deployment in
`rg-portfoliomanagement` created infrastructure and a server app registration,
but code publication failed after inherited policy disabled public storage
access. Those older resources remain in place and can incur charges.

The Function endpoint remains public and Entra-protected. Its storage account
has public network access disabled and is reached through private endpoints.
The earlier storage restriction came from `MCAPSGovDeployPolicies`, definition
`StorageAccount_PublicNetwork_Modify`; it is not bypassed.
The deployment script publishes a local package; GitHub Deployment Center is
not configured because this local source has not been published to the public
repository. Private deployment-package staging still requires live verification.

## Connect a Copilot agent later with WIQD

The server is not itself a Copilot agent. Create/add an MCP **action** to a
Microsoft 365 declarative-agent project later:

1. Register a separate single-tenant OAuth client in Caldova. Configure the Web
   redirect URI `https://teams.microsoft.com/api/platform/v1.0/oAuthRedirect`.
2. Grant it the server API's delegated `mcp.access` permission and obtain the
   tenant consent required by your policies.
3. Configure authorization-code OAuth using:
   - Authorization: `https://login.microsoftonline.com/e44c2ca4-6f98-4af5-8256-d71910cfce07/oauth2/v2.0/authorize`
   - Token: `https://login.microsoftonline.com/e44c2ca4-6f98-4af5-8256-d71910cfce07/oauth2/v2.0/token`
   - Scopes: `api://<server-app-id>/mcp.access offline_access`
4. In your agent project, use the installed WIQD version's OAuth options:

   ```powershell
   wiqd agent add action --mcp-server-url "https://<actual-function-host>/runtime/webhooks/mcp" `
       --mcp-auth-type oauth --mcp-client-id "<copilot-oauth-client-id>" `
       --mcp-scopes "api://<server-app-id>/mcp.access offline_access"
   wiqd agent validate --mode source
   ```

   Supply the confidential client's secret using the supported secure
   credential workflow for your WIQD version; avoid shell history and logs.
   The supported flag is `--mcp-client-secret` if required by that version.
   Store credentials in Microsoft's OAuth token store, never in this repository.
5. Provision the intended agent environment and package using the same `--env`
   value, following `wiqd agent --help`. Sideload/publish only when ready.

`wiqd plugin add connector` is a different route for standalone plugin packages,
not an action in a declarative-agent project. No agent/client registration or
publishing is performed by this deployment.

See [Microsoft's MCP plugin guide](https://learn.microsoft.com/en-us/plugins/build-mcp-plugins)
and [OAuth configuration](https://learn.microsoft.com/en-us/plugins/plugin-authentication-oauth).
