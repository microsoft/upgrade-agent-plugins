# Entity Framework

**Category**: Modernization
**Plan impact**: No

**Applicable when**:
- Entity Framework 6.x is in use, AND
- Target TFM is `net5.0`+

**Not applicable when**:
- Already using EF Core (`Microsoft.EntityFrameworkCore` package reference)
- No Entity Framework detected at all

**Default logic**:
- Recommend **Keep EF6** always when applicable — EF6 6.3+ runs on .NET Core. A
  solution on EF6 below 6.3 still keeps EF6: the upgrade moves it to the latest 6.x
  package (6.5.x) as a package update.
  Migrating EF6 → EF Core simultaneously with the .NET upgrade introduces two
  sources of breaking changes (query behavior, lazy loading, LINQ translation,
  migration tooling). Sequencing .NET upgrade first, EF Core migration second
  is safer and easier to debug.
- Recommend **Migrate to EF Core** only if:
  - User explicitly requests simultaneous migration, AND
  - Data layer is small (≤ 5 `DbContext` classes, ≤ 20 entity types), AND
  - No complex EF6 features detected (EDMX models, ObjectContext API,
    `EntitySQL`, `Database.SqlQuery` with complex mappings)

**Options**:
- **Keep EF6** *(default when applicable)* — EF6 6.3+ is compatible with
  .NET Core. Complete the .NET version upgrade first, then evaluate EF Core
  migration as a separate follow-on effort. Lowest risk. It binds every data access
  the upgrade writes or ports, including a new side-by-side host: that code uses EF6,
  not EF Core. The exception is an ASP.NET Core Identity store, which needs its own EF
  Core context (`migrating-aspnet-identity`).
- **Migrate to EF Core** — migrates Entity Framework simultaneously with the
  .NET upgrade. Two sources of breaking changes at once. Only appropriate for
  small, simple data layers where the team accepts the additional risk.

**Stored as**: `Upgrade Options > Modernization > Entity Framework`

**Affects**: Whether EF migration tasks are added to the plan, execution
complexity and risk level.
