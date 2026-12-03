using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Azure.Functions.Worker.Extensions.Mcp;
using Microsoft.Extensions.Logging;
using ModelContextProtocol.Protocol;

namespace GenericMcp;

public class McpTools(ILogger<McpTools> logger)
{
    [Function(nameof(GetSchema))]
    public CallToolResult GetSchema(
        [McpToolTrigger("get_schema", "Describe the simulated Customers and Orders data and available fixed queries.")]
        ToolInvocationContext context)
    {
        if (!HasAccess(context))
            return Error("Access denied: an authenticated user with the mcp.access delegated scope is required.");

        return Success(SampleData.Schema);
    }

    [Function(nameof(ExecuteQuery))]
    public CallToolResult ExecuteQuery(
        [McpToolTrigger("execute_query", "Run list_customers, list_orders or sales_summary against simulated data. Does not execute SQL.")]
        ToolInvocationContext context)
    {
        if (!HasAccess(context))
            return Error("Access denied: an authenticated user with the mcp.access delegated scope is required.");

        var argument = context.Arguments?.GetValueOrDefault("query_name");
        var queryName = argument switch
        {
            string value => value,
            JsonElement { ValueKind: JsonValueKind.String } value => value.GetString(),
            _ => null
        };

        var result = SampleData.Query(queryName);
        return result is null
            ? Error("Invalid query_name. Use list_customers, list_orders or sales_summary. SQL is not supported.")
            : Success(result);
    }

    private bool HasAccess(ToolInvocationContext context)
    {
        // Easy Auth validates tokens and replaces this header before forwarding to Functions.
        // Core Tools has no Easy Auth; permit only an explicit local development opt-in.
        if (string.IsNullOrEmpty(Environment.GetEnvironmentVariable("WEBSITE_INSTANCE_ID"))
            && Environment.GetEnvironmentVariable("MCP_LOCAL_DEVELOPMENT") == "true")
            return true;

        if (!context.TryGetHttpTransport(out var transport)
            || transport is null
            || !transport.Headers.TryGetValue("X-MS-CLIENT-PRINCIPAL", out var principal))
            return false;

        try
        {
            using var document = JsonDocument.Parse(Convert.FromBase64String(principal));
            var claims = document.RootElement.GetProperty("claims").EnumerateArray().ToArray();
            var tenant = Environment.GetEnvironmentVariable("MCP_TENANT_ID");
            return !string.IsNullOrEmpty(tenant)
                && claims.Any(c => IsClaim(c, "tid", "http://schemas.microsoft.com/identity/claims/tenantid")
                    && c.GetProperty("val").GetString() == tenant)
                && claims.Any(c => IsClaim(c, "scp", "http://schemas.microsoft.com/identity/claims/scope")
                    && (c.GetProperty("val").GetString() ?? "").Split(' ').Contains("mcp.access", StringComparer.Ordinal));
        }
        catch (Exception ex) when (ex is FormatException or JsonException or KeyNotFoundException or InvalidOperationException)
        {
            logger.LogWarning("Rejected malformed authenticated principal ({ErrorType}).", ex.GetType().Name);
            return false;
        }
    }

    private static bool IsClaim(JsonElement claim, string shortName, string fullName) =>
        claim.GetProperty("typ").GetString() is { } type && (type == shortName || type == fullName);

    private CallToolResult Error(string message)
    {
        logger.LogWarning("{ToolError}", message);
        return new CallToolResult { IsError = true, Content = [new TextContentBlock { Text = message }] };
    }

    private static CallToolResult Success(object value)
    {
        var json = JsonSerializer.Serialize(value);
        return new CallToolResult
        {
            Content = [new TextContentBlock { Text = json }],
            StructuredContent = JsonNode.Parse(json)!.AsObject()
        };
    }
}
