---
name: upgrading-ef-core-versions
description: >
  Moves an app that already uses EF Core to a new EF Core major version, such as 8 to 9, 10, or 11,
  together with its database providers and EF extensions. Use when upgrading
  Microsoft.EntityFrameworkCore, .Relational, .Sqlite, .SqlServer, .Cosmos, .Design, .Tools,
  Microsoft.Data.Sqlite, or providers such as Npgsql or Pomelo; when restore reports NU1608; when
  Database.Migrate() throws PendingModelChangesWarning or MigrationsUserTransactionWarning; when
  Cosmos sync calls throw, unmapped properties or id escaping break, SqlClient 7.0 needs Entra auth,
  SQLite DateTimeOffset/SQLitePCLRaw changes hit, or ExecuteUpdateAsync lambdas fail. Not for EF6 to
  EF Core migration.
metadata:
  traits: .NET|CSharp|VisualBasic|DotNetCore
  discovery: lazy
---

# Upgrading EF Core Versions

## Package set

- EF Core, its providers and its extensions move together, to one major version. Use the versions
  the assessment suggests, or the confirmed **Package Family Versions** option. When the assessment
  holds EF Core below the target framework's version, a provider has no release for the newer one.
- Check every provider and extension, not only the ones restore warns about. Some declare no upper
  bound on EF Core (Npgsql 6.x and 8.x), so an old major restores without NU1608 and fails at run
  time. Move each to its release for the EF Core major in use.
- A provider with no release for the major you want caps EF Core at its highest major. Replacing it
  with another vendor's provider is the user's decision.

## PendingModelChangesWarning (EF Core 9 and later)

From EF Core 9, `Database.Migrate()` throws when the model differs from the latest migration
snapshot. Earlier versions only logged it, so drift the app always had fails for the first time
after the upgrade. Decide what to do from evidence, not from the error:

1. **Measure before and after.** In a throwaway worktree of the pre-upgrade commit — the commit
   HEAD was on after source control setup and before the upgrade's first edit: HEAD itself if the
   upgrade has not committed yet, otherwise the parent of its first commit — and a throwaway copy
   of the current working tree (uncommitted and untracked changes included), list the differences
   for each context and each provider configuration the logging setting would cover (switch the
   design-time provider for each one): `dotnet ef migrations add UpgradeProbe` and read the operations it generates (`has-pending-model-changes` says only
   whether differences exist, not which). Compare the two operation lists, then discard both
   worktrees: the probe also rewrites the model snapshot, so it must never run in the working
   tree. When a difference exists only at run time, such as
   provider-specific configuration the design-time factory skips, compare the runtime model with
   the snapshot through `IMigrationsModelDiffer` instead. If the diff traces to non-deterministic
   values in `HasData(...)` (such as `DateTime.Now`, `DateTime.UtcNow`, or `Guid.NewGuid()`),
   pin them to the values already recorded in the latest migration snapshot/database — or obtain
   the user's decision before introducing new seed-data changes — rather than substituting
   arbitrary constants.
2. **Act on the comparison:**

   | Before → after | Cause | Action |
   |---|---|---|
   | Same differences | Drift the app already had, which the old EF version only logged | Log it, as below |
   | New differences, alone or beside the old ones | A changed type mapping or convention in the new EF or provider version | Fix only the new differences in the model configuration so it matches the existing snapshot and database, then compare again; what remains is decided by the first row |
   | No differences before, a real model change after | A schema change | A new migration is the user's decision, not part of the upgrade |

**Logging is allowed only when all of these hold:** EF Core moves from 8 or earlier to 9 or later;
the before-and-after comparison shows the same differences; and the configuration is
`ConfigureWarnings(w => w.Log(RelationalEventId.PendingModelChangesWarning))`, on the affected
contexts only, with a comment saying why. Record the differences in `progress-details.md` and
suggest the repair — matching the snapshot to the history, or a snapshot per provider through a
custom `IMigrationsAssembly` — as follow-up work. If the app is already on EF Core 9 or later, or the
pre-upgrade commit cannot be established or the comparison cannot be run (for example a folder
without Git), do not log it: record the differences and report them as a
blocker for the user.

## Existing migrations must produce the same schema

When EF Core or a provider moves to a new major version, generate each provider's migration script
before and after the change — `dotnet ef migrations script` against each provider's configuration;
no database is needed — and compare the schema and data each existing migration produces,
ignoring formatting, equivalent SQL and the EF version written to `__EFMigrationsHistory`. A
difference in an existing migration is a regression the
upgrade introduced: fix it for that provider only and keep the migration id. SQL that was already
wrong before the upgrade is not the upgrade's job: record it as follow-up work.

## Never, to make the error go away

- `Ignore` the event, or log it outside the conditions above.
- Downgrade EF Core to a version that does not check.
- Hand-edit a snapshot that several providers share to suit one of them.
- Regenerate or squash the migration history, or change what a migration creates on a provider
  where it has already run.

## Version breaking-change references

For upgrades, load only the available reference file(s) for major versions `M` in `{9, 10, 11}`
strictly crossed during the upgrade (`currentMajor < M <= targetMajor`), and check only the
provider sections matching the project's packages — evaluating EF Core's source and target majors
for EF Core sections and `Microsoft.Data.Sqlite`'s own source and target majors for SQLite driver
sections even when EF Core is also present (for example, EF Core 9 to 10 loads only
`ref/efcore-10.md`, never `ref/efcore-9.md`; EF Core 6 to 10 loads `ref/efcore-9.md` and
`ref/efcore-10.md` — earlier EF Core majors are not covered by these `ref/` files). For
troubleshooting a reported provider error on an already-upgraded project (no major-version jump),
load only the `ref/efcore-<M>.md` introducing that change. Many high-impact provider changes
compile cleanly and surface only against existing data at run time.

| Target major crossed | Reference | Highlights |
|---|---|---|
| EF Core 9 | [ref/efcore-9.md](ref/efcore-9.md) | Explicit migration transactions, `.Design` publish metadata, Cosmos `$type` discriminator / compound `id` / `HasIndex` / sync I/O |
| EF Core 10 | [ref/efcore-10.md](ref/efcore-10.md) | Multi-target `dotnet ef --framework`, SQL Server `json` column type & `Application Name`, parameterized collections, `ExecuteUpdateAsync` lambda, complex type column names, `Microsoft.Data.Sqlite` UTC `DateTimeOffset` |
| EF Core 11 | [ref/efcore-11.md](ref/efcore-11.md) | Cosmos sync I/O removed (always throws), unmapped JSON properties dropped (data loss), unescaped `id` chars, undefined projections; SQL Server compat 160, `SqlClient` 7.0 Entra package, `SqlVector<T>`; SQLite `SQLitePCLRaw` 3.x bundles & .NET Framework drop; Tools dropping `.Design`, `EFOptimizeContext` |
