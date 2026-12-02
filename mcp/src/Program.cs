using Microsoft.Azure.Functions.Worker;
using Microsoft.Azure.Functions.Worker.Builder;
using Microsoft.Extensions.Hosting;

var builder = FunctionsApplication.CreateBuilder(args);
builder.ConfigureFunctionsWebApplication();

builder.ConfigureMcpTool("execute_query").WithInputSchema("""
    {
      "type": "object",
      "properties": {
        "query_name": {
          "type": "string",
          "description": "A fixed sample query name, not SQL.",
          "enum": ["list_customers", "list_orders", "sales_summary"]
        }
      },
      "required": ["query_name"],
      "additionalProperties": false
    }
    """);

builder.Build().Run();
