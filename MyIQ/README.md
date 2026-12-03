# MyIQ private Microsoft 365 Copilot plugin

MyIQ is a standalone plugin for a private tenant, not a public Partner Center
listing or a declarative agent. It connects to the existing sample MCP server.
The package was authored by hand from Microsoft's documented
[remote MCP app-manifest format](https://learn.microsoft.com/en-us/plugins/configure-plugin-mcp-servers)
because the WIQD CLI is unavailable (see the end of this file).

## Package contents

| File | Purpose |
| --- | --- |
| [appPackage/manifest.json](./appPackage/manifest.json) | Microsoft 365 app manifest v1.29 (same as the [microsoft-learn-plugin sample](https://github.com/microsoft/plugins/tree/main/samples/plugins/microsoft-learn-plugin)) with one `agentConnectors` entry for the MCP endpoint. App ID `162a5002-a624-4f49-a929-c36eb5d715c7`. |
| [appPackage/toolDescription.json](./appPackage/toolDescription.json) | Packaged tool definitions for `get_schema` and `execute_query`, required by Cowork. Written from [McpTools.cs](../mcp/src/McpTools.cs) and the input schema in [Program.cs](../mcp/src/Program.cs), not captured from a live `tools/list` call. |
| `appPackage/color.png`, `appPackage/outline.png` | Generated placeholder icons (192x192 and 32x32). Replace with real branding if desired. |
| [build.ps1](./build.ps1) | Inserts the OAuth reference ID (default: the registered ID, which is not a secret) and zips the package to `dist/MyIQ-v<manifest version>-<suffix>.zip`. The suffix defaults to a timestamp; override with `-Suffix`. |

The manifest validated against the v1.30 Teams schema with no errors. It contains
the placeholder `{{OAUTH_REFERENCE_ID}}`, so the source folder is not uploadable
directly. Developer, privacy and terms URLs point at the Function App host as
private-use placeholders.

## Build and upload

1. Complete the OAuth configuration below and note its reference ID.
2. Build: `pwsh .\MyIQ\build.ps1` (optional: `-Suffix <text>`, `-OAuthReferenceId <id>`)
3. Upload the newest `MyIQ\dist\MyIQ-v<version>-<suffix>.zip` as a custom app: Teams **Apps > Manage your apps >
   Upload an app**, or the Microsoft 365 admin center **Agents > Upload custom agent**.
   Custom app upload must be enabled for your account.

## Existing MCP server

- Subscription: `af8480ab-0054-4500-bdd8-bf0b553c8812`
- Resource group: `rg.portfoliomanagement.function`
- Tenant: `e44c2ca4-6f98-4af5-8256-d71910cfce07`
- Function App: `azfunc4oyl72fqi4key` (Azure reported it as running)
- Expected endpoint: `https://azfunc4oyl72fqi4key.azurewebsites.net/runtime/webhooks/mcp`
- Server application ID: `d3746b8b-0dda-4d9f-b932-68277fd26ec7`
- Delegated scope: `api://d3746b8b-0dda-4d9f-b932-68277fd26ec7/mcp.access`

The endpoint above combines the observed Function App host with the webhook path
documented in [the MCP server README](../mcp/README.md). An authenticated
end-to-end call has not been verified as part of this plugin work.

The server provides `get_schema` and `execute_query` over simulated customer and
order data. It requires a delegated user token; it does not support application-only
access.

## OAuth client and configuration

A separate single-tenant app registration named `MyIQ Copilot Client` was
created and verified with the Teams OAuth redirect URI and a request for the
server's delegated `mcp.access` permission:

- Client application ID: `6317c327-c8b8-411a-bd6e-2482e7667933`
- Client object ID: `49c49912-ffc3-4000-a7fb-8ae49a3907c1`
- Requested delegated scope ID: `31d0d3ab-c104-48b8-91b0-01cf1ea30749`

Tenant-wide admin consent for `mcp.access` was granted to this client and verified
(`AllPrincipals`). The client has no secret yet; the user chose to create it
themselves.

To complete authentication:

1. Create a client secret for `MyIQ Copilot Client` in the Entra admin center
   (**App registrations > Certificates & secrets**) and keep it out of this
   repository and chat. Use a short expiry.
2. Register the OAuth configuration in
   [Teams Developer Portal](https://dev.teams.microsoft.com/tools/oauth-configuration),
   restricted to the intended organization, and record its generated reference ID.
   The authorization endpoint is
   `https://login.microsoftonline.com/e44c2ca4-6f98-4af5-8256-d71910cfce07/oauth2/v2.0/authorize`;
   the token and refresh endpoint is
   `https://login.microsoftonline.com/e44c2ca4-6f98-4af5-8256-d71910cfce07/oauth2/v2.0/token`.
   Request the delegated scope above and `offline_access`. Suggested form values:
   registration name `MyIQ MCP`, base URL
   `https://azfunc4oyl72fqi4key.azurewebsites.net`, **My organization only**, and
   **Existing Teams app** with the manifest ID `162a5002-a624-4f49-a929-c36eb5d715c7`,
   or **Any Teams app (for testing)**.
3. Do not place client secrets, tokens, or credentials in this repository or chat.

## Status and troubleshooting

Done: OAuth client created and consented, client secret created on the client app,
Developer Portal OAuth registration saved, package built (`dist/MyIQ-v<version>-<suffix>.zip`) and
uploaded, plugin visible in Copilot Cowork, Entra token exchange succeeding.

Open: re-test the plugin in Cowork. The earlier "Access to MyIQ Sample Data was
denied" was reproduced directly against the server: with a valid delegated token
(audience = server app, `scp` = `mcp.access`, correct tenant) every MCP call returned
HTTP 403 with an empty body and the function never ran. Cause: the Function App's
Easy Auth `allowedApplications` list was empty, so no client application was accepted.
After adding `MyIQ Copilot Client` to the list, `initialize`, `tools/list`,
`get_schema` and `execute_query` (`sales_summary`) all returned HTTP 200 with data
(tested with a device-code token for that client). The allowlist is now set by
`mcp/deploy.ps1` (`-AllowedClientAppIds`, default: the MyIQ client) through the
`allowedClientApplications` Bicep parameter. The change was applied to the live app
manually; the updated template has not been deployed yet.

Cowork may have two MyIQ packages (`T_242e82b8-…` 1.0.0 and `T_dd863c13-…` 1.0.2),
because uploading a second package does not update the first. No supported API or admin
center action deleted them; use the 1.0.2 entry. `Get-CopilotPackages.ps1` lists them.

Diagnostics: the diagnostic setting `myiq-auth-logs` sends
`AppServiceAuthenticationLogs` from the Function App to the Log Analytics
workspace `azlog4oyl72fqi4key`. It never showed a row, even for the 403s, so it did
not help; delete it to avoid cost. Lessons learned: the client secret must be created
on `MyIQ Copilot Client`, not on the server app; Entra sign-in logs (interactive and
non-interactive) show token exchange errors such as `AADSTS7000215`; the function
execution count metric (`OnDemandFunctionExecutionCount`) shows whether any tool ran.

The WIQD plugin is available, but its CLI was not found on PATH and its
compatibility check did not find an eligible version through the configured
corporate npm registry. The user reported that direct npm installation is denied
by their company. No installation was attempted.

Microsoft documents the
[remote MCP app-manifest configuration](https://learn.microsoft.com/en-us/plugins/configure-plugin-mcp-servers)
and [OAuth client registration](https://learn.microsoft.com/en-us/microsoftteams/platform/messaging-extensions/api-based-oauth#configure-oauth-in-developer-portal).
