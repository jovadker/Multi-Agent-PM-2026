# MyIQ WIQD plugin

Created with the official Microsoft WIQD CLI 1.2.0 using `wiqd plugin create`,
then `wiqd plugin add connector`. The connector, tool descriptions and
plugin metadata come from [MyIQ](../MyIQ/README.md), which remains unchanged.
The plugin is named **MyIQ-wiqd**, with a purple/teal color icon labeled
**MyIQ / wiqd** and a white **W** outline icon to distinguish this version.
This is a private-tenant plugin, not a public Marketplace listing or a
declarative agent.

## Contents

- [appPackage/manifest.json](./appPackage/manifest.json): WIQD manifest template
  with an OAuth MCP connector. `TEAMS_APP_ID` is intentionally unassigned so
  this project does not overwrite the original MyIQ app.
- [appPackage/toolDescription.json](./appPackage/toolDescription.json):
  `get_schema` and `execute_query` definitions copied from MyIQ.
- [m365agents.yml](./m365agents.yml) and
  [m365agents.local.yml](./m365agents.local.yml): official lifecycle definitions.
- [env/.env.dev](./env/.env.dev): shared development environment.
  The generated local environment is also shared; its name does not imply
  personal deployment.

## Authentication

For a normal installation, run [install-wiqd.ps1](./install-wiqd.ps1) in
PowerShell 7. It checks Node.js 24.15+ and npm, then runs Microsoft's official
installer for the CLI and its standard integrations. It does not use or add
the session-local tooling to `PATH`. If Node.js needs installation or an upgrade,
the script stops with the appropriate `winget` command. Restart the terminal
after updating Node.js and after installing WIQD.

```powershell
.\install-wiqd.ps1
# In a new terminal:
wiqd --version
```

Install the [WIQD CLI](https://microsoft.github.io/wiqd/getting-started/installation/)
with a supported Node.js runtime before running these commands. From this folder:

```powershell
wiqd auth login --interactive
wiqd auth status
```

The tenant is recorded as `M365_TENANT_ID` in the environment files for reference.
It is not a sign-in enforcement mechanism: verify the Microsoft 365 account's
tenant before online operations. Choose **Skip Marketplace setup** during login.
The aggregate login's `--tenant` flag targets supported runtime providers such as
Marketplace setup; it does not pin the Core Microsoft 365 provider to that tenant.
Microsoft 365 sign-in was completed during creation with user approval.
The login command requested the tenant above, but `wiqd auth status` reported
`tenant-1` rather than its GUID, so the effective tenant remains unverified.
Optional Marketplace/Partner Center sign-in failed; it was not needed for local
creation. No provisioning, publishing or sharing was performed.

The MCP endpoint remains:

```text
https://azfunc4oyl72fqi4key.azurewebsites.net/runtime/webhooks/mcp
```

The connector and deployment script default to the supplied MyIQ-wiqd
`OAuthPluginVault` registration reference:

```text
ZTQ0YzJjYTQtNmY5OC00YWY1LTgyNTYtZDcxOTEwY2ZjZTA3IyMxZDVjZTgxNi0zY2Y3LTRlNDUtOTY5Ni00MThiOTkzNWNmNjQ=
```

This reference is not a secret. Before provisioning, verify that the OAuth
registration allows this plugin's new Teams app ID.

See [MyIQ authentication details](../MyIQ/README.md#oauth-client-and-configuration)
for the existing client, delegated scope and tenant-specific OAuth endpoints.
Do not store secrets or tokens in this project. The tool descriptions were copied,
not refreshed from a live MCP call. Developer/privacy/terms URLs retain the
original private-use placeholders and must be reviewed before broader distribution.

## Validate and deploy later

### Deployment script

Run [deploy.ps1](./deploy.ps1) in PowerShell 7 with `wiqd` and a supported Node.js
runtime on `PATH`. The MyIQ-wiqd OAuth reference above is used by default:

```powershell
.\deploy.ps1 -WhatIf
.\deploy.ps1
```

Override it with `-OAuthReferenceId '<oauth-configuration-reference-id>'` when
needed. This parameter is not a client secret or an Entra application ID.

If needed, pass `-WiqdPath 'C:\path\to\wiqd.cmd'`. For the task-local installation
created in this session, enable its runtime and launcher first:

```powershell
$tools = "$env:USERPROFILE\.copilot\session-state\49332e77-72fa-4c83-a704-1beecca392c6\files\wiqd-tools"
$env:PATH = "$tools\node-v24.23.0-win-arm64;$tools\cli\node_modules\.bin;$env:PATH"
```

The script requests confirmation, runs interactive sign-in, asks you to confirm
the Microsoft 365 account's tenant by typing `YES`, saves the
selected OAuth reference in this project's manifest, then provisions, packages
and uploads the ZIP for validation in `dev`. After validation succeeds, it runs
`wiqd plugin publish --env dev` to submit the plugin to the organization catalog.
Review it in Microsoft 365 Admin Center > Agents; approval and assignment may
still be required. It stops on any CLI error, including
an optional Partner Center sign-in failure. Choose **Skip Marketplace setup**
in the interactive flow: private organization catalog publishing does not need
a Partner Center seller account. Failed later steps do not undo resources
created by earlier steps.

WIQD creates a new Teams app ID on first provisioning and saves it in
`env/.env.dev`; later runs update that app. Do not copy the original MyIQ app ID.
The script rejects that original ID. It does not create or alter an OAuth
registration, consent permissions or share with users.
The OAuth configuration must permit the new app ID; configure that association
in Developer Portal as needed. Explicitly supplying the original reference
still shares the original OAuth configuration.

### Manual commands

Offline inspection and source validation:

```powershell
wiqd plugin show --path . --env dev
wiqd plugin validate --mode source --path . --env dev
```

WIQD source validation only checks an embedded declarative agent, if present.
This connector-only plugin has none, so a skipped source check is not package
validation or an end-to-end authentication test.
The manifest was separately validated against Microsoft's v1.29 JSON schema
using a test-only app ID; tool descriptions match the original file exactly.
The replacement icons retain the required 192x192 color and 32x32 transparent
outline PNG formats.

Only when ready to create tenant resources:

```powershell
wiqd plugin provision --env dev
wiqd plugin package --env dev
wiqd plugin validate --mode package --env dev --package-file "<returned-zip-path>"
wiqd plugin publish --env dev
```

Provisioning registers and publishes the app to the configured scope; it is not
an offline build. Provision before packaging so WIQD writes the generated IDs.
Package validation uploads the ZIP to Microsoft's validation service.
No deployable ZIP has been generated as part of this local-only migration.
