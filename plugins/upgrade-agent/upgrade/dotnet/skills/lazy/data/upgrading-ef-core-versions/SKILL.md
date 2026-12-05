---
name: upgrading-ef-core-versions
description: >
  Moves an app that already uses EF Core to a new EF Core major version, such as 6 to 9 or 10,
  together with its database providers and EF extensions. Use when upgrading
  Microsoft.EntityFrameworkCore, Microsoft.EntityFrameworkCore.Relational, .Sqlite, .SqlServer,
  .Design or .Tools, or a provider such as Npgsql.EntityFrameworkCore.PostgreSQL or
  Pomelo.EntityFrameworkCore.MySql; when restore reports NU1608 for an EF package; when
  Database.Migrate() throws PendingModelChangesWarning ("The model for context has pending
  changes"); or when one migration history serves several database providers. Not for EF6 to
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
after the upgrade. Find the cause before changing anything:

1. List the differences: `dotnet ef migrations has-pending-model-changes`. When the difference exists
   only at run time, such as provider-specific configuration the design-time factory skips, compare
   the runtime model with the snapshot through `IMigrationsModelDiffer`.
2. Fix by cause:
   - **The snapshot lacks what the migration history creates**, such as hand-written migrations or
     configuration only the runtime applies: bring the snapshot in line with the history.
   - **One migration history serves several providers**: the snapshot describes one of them. Give
     each provider a snapshot that matches what its migrations created, for example through a
     custom `IMigrationsAssembly` that tells the snapshot which provider is active.
   - **A real model change**: a new migration changes the database schema, so it is the user's
     decision.

## Migrations shared across providers

Column types in a shared migration must be valid on every provider. MySQL cannot key or index a
`TEXT` column, so no MySQL database has applied a migration that does; give that column a bounded
type such as `varchar(255)` for MySQL only, and leave the other providers' types unchanged.

## Never, to make the error go away

- Suppress it: `ConfigureWarnings` with `Ignore` or `Log` for
  `RelationalEventId.PendingModelChangesWarning`, or any other suppression.
- Downgrade EF Core to a version that does not check.
- Regenerate or squash the migration history, or change what a migration creates on a provider
  where it has already run.
