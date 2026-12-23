# EF Core 9 Breaking Changes

Reference for upgrades crossing EF Core 8 to EF Core 9. Source:
https://learn.microsoft.com/en-us/ef/core/what-is-new/ef-core-9.0/breaking-changes

## Contents

- [All Providers](#all-providers)
- [Azure Cosmos DB Provider](#azure-cosmos-db-provider)

## All Providers

### Explicit transaction around `Migrate()` throws (`MigrationsUserTransactionWarning`)

`Migrate()` and `MigrateAsync()` now manage their own transactions and execution strategy. Calling
them inside a user-started transaction throws.

**Fix:** Remove the surrounding `BeginTransaction` / `BeginTransactionAsync` wrapper so EF Core
manages the migration transaction directly. Only if an explicit outer transaction is genuinely
required, document why and configure
`options.ConfigureWarnings(w => w.Ignore(RelationalEventId.MigrationsUserTransactionWarning))`.

### `Microsoft.EntityFrameworkCore.Design` not found with .NET SDK 9.0.200+

EF CLI tools may fail with `Could not load file or assembly 'Microsoft.EntityFrameworkCore.Design'`
when private assets are excluded from `.deps.json`.

**Fix:** Add `<Publish>true</Publish>` to the `Microsoft.EntityFrameworkCore.Design` package
reference when EF tools fail to locate it.

### Low-impact core changes

- **Compiled models:** Value converter methods referenced by compiled models must be `public` or
  `internal` (not `private`).
- **`EF.Functions.Unhex()`:** Return type changed to `byte[]?` (nullable).
- **`SqlFunctionExpression`:** Argument and nullability-propagation counts must match.
- **`ToString()` on null value types in queries:** Returns `""` consistently.

## Azure Cosmos DB Provider

Several EF Core 9 Cosmos changes break reads against existing documents without any compile error.

### Discriminator property renamed to `$type` (high impact)

The default JSON discriminator property changed from `Discriminator` to `$type`. Existing documents
stored by EF Core 8 still use `Discriminator`.

**Fix (existing data):** Preserve the legacy JSON property name unless migrating stored documents:

```csharp
// EF Core 9 / 10: sets both model and JSON discriminator name
modelBuilder.Entity<Session>().HasDiscriminator<string>("Discriminator");

// EF Core 11+ (e.g., 8 -> 11 jump, where model and JSON names are configured separately):
modelBuilder.HasEmbeddedDiscriminatorName("Discriminator");
// Or per entity: modelBuilder.Entity<Session>().Property<string>("Discriminator").ToJsonProperty("Discriminator");
```

### `id` property no longer contains the discriminator (high impact)

`id` now stores only the key value (`123`) instead of `EntityType|KeyValue` (`Product|123`, or
`SpecialProduct|123` for derived types in an inheritance hierarchy). `FindAsync` and point reads
miss existing EF Core 8 documents, and direct SQL queries matching `c.id` can break.

**Fix (existing data):** Preserve the legacy EF Core 8 per-entity compound `id` format using
`HasDiscriminatorInJsonId()` (do **not** use `HasRootDiscriminatorInJsonId()` for EF Core 8
hierarchies, because it uses the root discriminator instead of each derived entity's discriminator):

```csharp
modelBuilder.Entity<Product>().HasDiscriminatorInJsonId();
```

(If upgrading from EF Core 9 RC1/RC2 code that called `IncludeRootDiscriminatorInJsonId`, rename it
to `HasRootDiscriminatorInJsonId`.)

### `HasIndex` throws on Cosmos entity types

Calling `HasIndex(...)` on a Cosmos entity now throws `InvalidOperationException` at startup instead
of being silently ignored.

**Fix:** Remove `HasIndex` calls for Cosmos entities; manage Cosmos DB indexing through the
container's indexing policy.

### Other Cosmos provider changes

- **Sync I/O unsupported:** Synchronous calls (`SaveChanges()`, `ToList()`, etc.) throw by default
  (and are removed completely in EF Core 11). Convert to async equivalents.
- **JSON `id` mapped directly to key:** Review entities with custom `id` property mappings.
- **Raw SQL queries:** Must project JSON values directly using `VALUE`.
- **Undefined results & invalid query translations:** Undefined results are filtered out; queries
  that previously translated incorrectly now throw `InvalidOperationException`.
