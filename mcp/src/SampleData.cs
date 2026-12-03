namespace GenericMcp;

public static class SampleData
{
    private static readonly string[] CustomerColumns = ["customer_id", "name", "country"];
    private static readonly object[][] Customers =
    [
        [1, "Example North", "Sweden"],
        [2, "Example South", "Italy"]
    ];

    private static readonly string[] OrderColumns = ["order_id", "customer_id", "amount", "currency"];
    private static readonly object[][] Orders =
    [
        [101, 1, 120.00m, "EUR"],
        [102, 1, 80.00m, "EUR"],
        [103, 2, 150.00m, "EUR"]
    ];

    public static object Schema => new
    {
        simulated = true,
        datasets = new[]
        {
            new { name = "Customers", columns = CustomerColumns, types = new[] { "integer", "string", "string" } },
            new { name = "Orders", columns = OrderColumns, types = new[] { "integer", "integer", "decimal", "string" } }
        },
        relationships = new[] { "Orders.customer_id -> Customers.customer_id" },
        queries = new[] { "list_customers", "list_orders", "sales_summary" }
    };

    public static object? Query(string? queryName)
    {
        (string[] Columns, object[][] Rows)? data = queryName switch
        {
            "list_customers" => (CustomerColumns, Customers),
            "list_orders" => (OrderColumns, Orders),
            "sales_summary" => (
                ["order_count", "total_amount", "currency"],
                [[Orders.Length, Orders.Sum(order => (decimal)order[2]), "EUR"]]),
            _ => null
        };

        return data is { } result ? new
        {
            query_name = queryName,
            columns = result.Columns,
            rows = result.Rows,
            row_count = result.Rows.Length,
            simulated = true
        } : null;
    }
}
