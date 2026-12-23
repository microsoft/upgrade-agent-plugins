# EF Core 11 Breaking Changes

Reference for upgrades crossing EF Core 10 to EF Core 11. Source:
https://learn.microsoft.com/en-us/ef/core/what-is-new/ef-core-11.0/breaking-changes

Several high-impact changes compile without warnings and fail or lose data only against real
databases. Check every provider referenced by the solution.

## Contents

- [Azure Cosmos DB Provider](#azure-cosmos-db-provider)
- [SQL Server Provider](#sql-server-provider)
- [SQLite Provider](#sqlite-provider)
- [All Providers](#all-providers)

## Azure Cosmos DB Provider

### Synchronous I/O has been fully removed (always throws, no opt-in)

In EF Core 10, synchronous Cosmos I/O could still be re-enabled. In EF Core 11, every synchronous
Cosmos query and save API (`ToList()`, `First()`, `Single()`, `Count()`, `Any()`, `SaveChanges()`,
and related sync operators) **always throws**, with no opt-in switch.

**Fix:** Convert every synchronous Cosmos query and save call to its async counterpart
(`ToListAsync()`, `FirstAsync()`, `SingleAsync()`, `CountAsync()`, `AnyAsync()`, `SaveChangesAsync()`)
and propagate `async`/`await` (passing `CancellationToken` where available).

### Unmapped JSON properties are no longer preserved (high impact — silent data loss)

In EF Core 10, JSON document properties absent from the EF model were preserved in the `__jObject`
shadow property and written back on `SaveChanges`. In EF Core 11 they are ignored on read, so a
load-modify-save cycle **silently deletes** unmapped properties written by other services or older
schemas. Nothing fails at compile or run time.

**Fix:**
- Audit Cosmos collections for documents containing properties not mapped on the EF entity.
- Map every property that must survive in the EF model, or read/write those documents directly with
  `context.Database.GetCosmosClient()`.
- Record a load-modify-save verification check against realistic sample documents before deployment.

### Illegal `id` characters are no longer escaped

Composite `id` generation no longer escapes `/`, `\`, `?`, and `#` (previously `^2F`, `^5C`, `^3F`,
`^23`); `|` is still escaped. Existing EF Core 10 documents stored with escaped IDs (such as
`Post|1|^2F`) will not match lookups using the unescaped ID (`Post|1|/`).

**Fix (existing databases with escaped composite IDs):** The legacy scheme never escaped `^`, so
re-enabling it keeps a silent collision where literal `^2F` and `/` in distinct keys map to the
same document ID. Audit existing and possible new keys for `^`-collision risk first, prefer a
verified migration to collision-free Cosmos-valid IDs where feasible, and enable the compatibility
switch only with an explicit compatibility decision:

```csharp
AppContext.SetSwitch("Microsoft.EntityFrameworkCore.EscapeIllegalCosmosIdCharacters", true);
```

### Undefined projections throw

A query projection evaluating to `undefined` in Cosmos now throws instead of returning a default
value.

**Fix:** Guard queries with `EF.Functions.IsDefined(...)` in `Where`, or use
`EF.Functions.CoalesceUndefined(..., defaultValue)` in projections.

### Other Cosmos changes

- **`__jObject` shadow property removed:** Accessing it throws `InvalidOperationException`; use
  `context.Database.GetCosmosClient()` with `ReadItemAsync<JsonElement>`.
- **Empty owned collections:** Return an empty collection instead of `null`; replace `is null`
  checks with `is { Count: 0 }`.
- **Default model discriminator property name:** Now `Discriminator` in the EF model while the JSON
  property name stays `$type` by default. Update `EF.Property<string>(e, "$type")` and
  `FindDiscriminatorProperty()` name checks to `"Discriminator"`. When preserving legacy EF Core 8
  JSON documents that still store `"Discriminator"` in JSON, configure the JSON name explicitly via
  `modelBuilder.HasEmbeddedDiscriminatorName("Discriminator")` (or
  `.Property<string>("Discriminator").ToJsonProperty("Discriminator")`) rather than relying on
  `HasDiscriminator<string>("Discriminator")` alone.
- **Floating-point to fixed-point materialization:** Values are truncated instead of rounded.

## SQL Server Provider

### Compatibility level defaults to 160 (SQL Server 2022)

`UseSqlServer(...)` without an explicit compatibility level now targets 160 instead of 150. Queries
using `Math.Min`, `Math.Max`, or certain `Take`/`Skip` patterns can translate to `LEAST`/`GREATEST`,
which fail at run time against SQL Server 2019 or databases with compatibility level below 160.

**Fix:** Match the oldest database compatibility level the application supports:

```csharp
optionsBuilder.UseSqlServer(connectionString, o => o.UseCompatibilityLevel(150));
```

### `Microsoft.Data.SqlClient` updated to 7.0 (Entra ID authentication package split)

`Microsoft.Data.SqlClient` 7.0 removes `Azure.Core`, `Azure.Identity`, and `Microsoft.Identity.Client`
from the core package.

**Fix:** If the app uses any driver-provided Entra ID authentication mode (`ActiveDirectoryDefault`,
`ActiveDirectoryInteractive`, `ActiveDirectoryManagedIdentity`, `ActiveDirectoryServicePrincipal`,
`ActiveDirectoryWorkloadIdentity`, `ActiveDirectoryIntegrated`, or
`ActiveDirectoryDeviceCodeFlow`), add a package reference to
`Microsoft.Data.SqlClient.Extensions.Azure`. It is versioned independently of `SqlClient` (there is
no `7.0.0` version — resolve a compatible published version such as `1.x` with
`get_supported_package_version`). Applications that supply tokens directly via
`SqlConnection.AccessToken` / `AccessTokenCallback` or use a custom authentication provider do not
need this extension solely for that path. `SqlAuthenticationMethod.ActiveDirectoryPassword` is
obsolete, but do **not** swap it unconditionally to `ActiveDirectoryDefault` or
`ActiveDirectoryInteractive`: `ActiveDirectoryDefault` ignores the configured username/password and
authenticates via ambient or managed identity, and `ActiveDirectoryInteractive` requires interactive
sign-in (failing on headless services). Escalate for an explicit user authentication migration
decision (such as managed identity, service principal, or interactive sign-in) before changing the
auth mode.

### `SqlVector<T>` properties are not loaded by default

`SqlVector<T>` columns are omitted from default `SELECT` lists (`null` on materialized entities)
while remaining usable in `WHERE` and `ORDER BY` (`VectorDistance()`, `VectorSearch()`).

**Fix:** Project vector properties explicitly (`.Select(b => new { b.Id, b.Embedding })`) when
reading their values.

## SQLite Provider

### Unmaintained `SQLitePCLRaw` bundles conflict with `SQLitePCLRaw.Core` 3.x

`Microsoft.Data.Sqlite` 11 depends on `SQLitePCLRaw` 3.x. Legacy bundles
(`SQLitePCLRaw.bundle_e_sqlcipher`, `bundle_sqlite3`, `bundle_winsqlite3`, `bundle_green`,
`bundle_e_sqlite3mc`) are unmaintained and conflict with 3.x.

**Fix:**
- **Encrypted databases (SQLCipher):** Move to `SQLite3MC.PCLRaw.bundle`, SQLite Encryption
  Extension, or Zetetic SQLCipher. With `SQLite3MC.PCLRaw.bundle`, reference
  `Microsoft.EntityFrameworkCore.Sqlite.Core` (or `Microsoft.Data.Sqlite.Core`) instead of the main
  package so the default bundle is not loaded alongside it, and configure the URI cipher parameters
  matching the database's SQLCipher version (for example
  `Data Source=file:example.db?cipher=sqlcipher&legacy=4`) so existing encrypted files stay readable.
- **`bundle_sqlite3` / `bundle_winsqlite3`:** Use `SQLitePCLRaw.provider.sqlite3` or
  `provider.winsqlite3` and call `SQLitePCL.raw.SetProvider(...)` at startup.
- **`bundle_green`:** Switch to `SQLitePCLRaw.bundle_e_sqlite3`.

### `Microsoft.Data.Sqlite` 11 drops .NET Framework

`Microsoft.Data.Sqlite` 11 targets `net10.0` and later only (no .NET Framework, UWP, or classic
Xamarin). Multi-targeted projects supporting .NET Framework must keep `10.0.x` conditionally for
those targets.

## All Providers

- **Tools packages no longer reference Design:** `Microsoft.EntityFrameworkCore.Tools` and `.Tasks`
  no longer pull in `Microsoft.EntityFrameworkCore.Design`. Add an explicit
  `Microsoft.EntityFrameworkCore.Design` reference with `PrivateAssets="all"` when needed.
- **`EFOptimizeContext` removed:** Replace with `<EFScaffoldModelStage>` and
  `<EFPrecompileQueriesStage>` (`build` or `publish`; automatic on `PublishAot=true`).
- **`Migrate()` with no migrations throws:** Configure
  `options.ConfigureWarnings(w => w.Ignore(RelationalEventId.MigrationsNotFound))` only when an empty
  migration assembly is intentional.
- **Scaffolded migration class names include the migration ID** (e.g., `_20261118152232_AddBlog`),
  which can trigger `CA1707`; suppress `CA1707` on `Migrations/*.cs` in `.editorconfig` if needed.
- **Owned JSON collections without explicit keys are obsolete** (`OwnedEntityMappedToJsonCollectionWarning`):
  move to `ComplexCollection(b => b.Posts, b => b.ToJson())` or add a key.
- **`Property(...)` no longer configures primitive collections:** Use `PrimitiveCollection(...)`.
- **Split queries throw `DbQueryConcurrencyException` on concurrent changes:** Retry, use a
  serializable/snapshot transaction, or switch to `AsSingleQuery()`.
- **Assigning the same owned instance to multiple navigations throws `InvalidOperationException`:**
  Use distinct instances per navigation or switch to a complex type.
