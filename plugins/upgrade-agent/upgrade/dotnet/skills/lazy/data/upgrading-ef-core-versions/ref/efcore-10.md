# EF Core 10 and Microsoft.Data.Sqlite 10 Breaking Changes

Reference for upgrades crossing EF Core 9 to EF Core 10. Source:
https://learn.microsoft.com/en-us/ef/core/what-is-new/ef-core-10.0/breaking-changes

## Contents

- [All Providers](#all-providers)
- [Azure Cosmos DB Provider](#azure-cosmos-db-provider)
- [SQL Server and Azure SQL Provider](#sql-server-and-azure-sql-provider)
- [Microsoft.Data.Sqlite (High Impact)](#microsoftdatasqlite-high-impact)

## All Providers

### `dotnet ef` requires `--framework` on multi-targeted projects

Projects declaring `<TargetFrameworks>` (plural) fail EF CLI commands unless `--framework <tfm>` is
passed explicitly (for example `dotnet ef migrations script --framework net10.0`).

### `ExecuteUpdateAsync` accepts a regular `Action` lambda (source break)

`ExecuteUpdateAsync` now takes `Action<UpdateSettersBuilder<T>>` instead of
`Expression<Func<SetPropertyCalls<T>, SetPropertyCalls<T>>>`. Static call sites continue to compile,
but code that constructs `Expression` trees dynamically for conditional setters fails to compile and
should be rewritten as a normal lambda with `if` statements:

```csharp
await context.Blogs.ExecuteUpdateAsync(s =>
{
    s.SetProperty(b => b.Views, 8);
    if (nameChanged)
    {
        s.SetProperty(b => b.Name, "foo");
    }
});
```

### Complex type column names changed

- Properties with the same name across multiple complex types are now uniquified with numeric
  suffixes.
- Nested complex type columns now use the full path (`Complex_NestedComplex_Property` instead of
  `NestedComplex_Property`).

**Fix:** Call `HasColumnName(...)` explicitly when preserving existing database schemas so an
upgrade does not generate unexpected column renames.

### Provider and custom convention signature changes

- **`IDiscriminatorPropertySetConvention`:** Parameter changed from `IConventionEntityTypeBuilder` to
  `IConventionTypeBaseBuilder`.
- **`IRelationalCommandDiagnosticsLogger`:** Methods such as `CommandReaderExecuting` and
  `CommandReaderExecuted` add a trailing `string logCommandText` parameter (redacted SQL for logs;
  keep using `command.CommandText` for execution).

## Azure Cosmos DB Provider

### Single-value JSON IDs are no longer escaped (high impact for existing data)

Previously, the Cosmos DB provider escaped `|`, `/`, `\`, `?`, and `#` in single-value JSON `id`
values (for example `a^|b`). Starting in EF Core 10, single-value JSON IDs are no longer escaped:
existing escaped documents are looked up under the unescaped ID (`a|b`), so point reads miss
documents and existence checks followed by inserts can create duplicate documents. Values
containing characters Cosmos DB forbids in IDs are also rejected instead of escaped. Note that the
EF Core 11 `EscapeIllegalCosmosIdCharacters` switch applies only to composite IDs and does **not**
restore single-value escaping.

**Fix:** Before upgrading, audit existing Cosmos documents for escaped single-value IDs. If any
exist, plan a verified data migration (for example via `CosmosClient`) — Cosmos DB cannot mutate an
existing document's `id` in place, so create the new document with the migrated ID and delete the
old document (resolving any collisions with existing unescaped IDs). If the container's partition
key path is `/id`, create with the new unescaped ID as the partition key and delete with the old
escaped ID; for any other partition key path, preserve the existing partition key value and
application data. If domain keys can contain Cosmos-disallowed characters, configure an explicit
valid encoding in the model.

## SQL Server and Azure SQL Provider

### `Application Name` injected into connection strings

EF Core now appends an `Application Name` containing EF Core and `SqlClient` version strings when
the connection string does not specify one. This can split connection pools when mixing EF with
Dapper/ADO.NET, trigger distributed transaction escalation in `TransactionScope`, and expose stack
version strings in `sys.dm_exec_sessions` and server logs.

**Fix:** Set an explicit `Application Name` in the connection string that does not reveal version
metadata.

### SQL Server `json` data type default on Azure SQL / compatibility level 170+

`UseAzureSql` and SQL Server compatibility level 170+ now map JSON columns to the native `json`
type instead of `nvarchar(max)`. Existing columns generate an `AlterColumn` migration, and
`DISTINCT` over JSON arrays is unsupported on SQL Server.

**Fix (preserve existing schema):** Set `o => o.UseCompatibilityLevel(160)` on `UseAzureSql` /
`UseSqlServer`, or pin `.HasColumnType("nvarchar(max)")` per affected property.

### Parameterized collections default to multiple scalar parameters

`.Contains(...)` on in-memory collections now translates to `WHERE x IN (@p1, @p2, ...)` instead of
`OPENJSON`, which can regress plan caching or performance for large collections.

**Fix (when needed):** Restore JSON array translation globally with
`o => o.UseParameterizedCollectionMode(ParameterTranslationMode.Parameter)` or per query via
`EF.Parameter(ids).Contains(b.Id)`.

## Microsoft.Data.Sqlite (High Impact)

Three breaking timezone changes compile cleanly and alter persisted or read timestamps at run time:

1. **`GetDateTimeOffset` without an offset** now assumes UTC instead of local time.
2. **Writing `DateTimeOffset` into a `REAL` column** now converts to UTC instead of ignoring the
   offset.
3. **`GetDateTime` on a timestamp with an offset** now returns UTC (`DateTimeKind.Utc`) instead of
   local time (`DateTimeKind.Local`).

**Fix:** Audit code reading or writing SQLite date/time values against existing databases. Only as a
temporary compatibility bridge when preserving legacy local-time semantics is verified necessary:

```csharp
AppContext.SetSwitch("Microsoft.Data.Sqlite.Pre10TimeZoneHandling", true);
```
