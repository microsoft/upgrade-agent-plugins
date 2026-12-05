# Unsupported Packages

**Category**: Compatibility
**Plan impact**: Yes — `What is NOT configurable`, `Package groups`

**Applicable when**:
- At least one package with no compatible version for the target TFM sorts into group 4
  (unknown) below

**Not applicable when**:
- All packages have compatible versions available for the target TFM
- Every incompatible package sorts into groups 1–3: nothing is left to decide. Omit the
  option from the form; the package task still handles them, and the plan Overview gives
  the group counts in one line

## What is NOT configurable

- **Multi-targeted projects**: Old TFM keeps old package reference via MSBuild
  `Condition`; the resolution choice below applies only to the new-TFM side.
  In practice this means "remove" becomes "condition out" — the package stays
  for `net48` and is excluded for `net10.0`.
- **Replace with known alternative**: When assessment identifies a direct replacement
  package (e.g., `System.Drawing` → `System.Drawing.Common`), that replacement is
  applied automatically — it is not a preference. One exception:
  `Microsoft.Owin.Security.OAuth` follows the bearer-token part of the sign-in trait
  ([framework-traits.md](../planning-rules/framework-traits.md)). Tokens used or unknown:
  keep its JwtBearer replacement. No tokens: the package task says "remove
  `Microsoft.Owin.Security.OAuth`; no bearer tokens, do not add JwtBearer".
- **Never-used packages** — where a usage trait shows the feature absent, e.g.
  external-login packages when sign-in uses no external provider (group 3 below) — are
  removed in the package task, whatever the choice; a wrong call breaks the build at once
  and is fixed inline.
- **Deprecated packages**: a package the assessment flags only as deprecated, not
  incompatible, still restores for the target. It is outside this option: no stub and no
  removal.

## Package groups

Before counting, sort each package with no known replacement into one group, using the
usage traits — never a per-package code search:

1. **Goes away with the old stack** — the replaced frameworks themselves and every add-on
   built for them: MVC, Web API, Web Pages, Web Forms, DynamicData, OWIN, System.Web
   routing, modules and handlers, WebActivator. Judge by package name or purpose (e.g.
   `Mvc`, `WebApi`, `Owin`, `DynamicData`, `WebActivator`, `System.Web` in the id, or a
   routing, output-cache, compression or bundling add-on for these stacks), never by
   whether the feature still matters: ASP.NET Core's built-in routing, output caching,
   response compression and static files cover it. A general-purpose library that merely
   runs on these stacks is not in this group.
2. **Known path through another option or a trait** — packages the DI, logging or Entity
   Framework option covers when shown; with the sign-in trait present, OWIN cookie and
   ASP.NET Identity packages (they move to ASP.NET Core Identity).
3. **Never used** — only where a trait shows the feature absent, e.g. external-login
   packages when sign-in uses no external provider.
4. **Unknown** — everything else. Only this group counts below, and only this group
   takes the confirmed choice; groups 1–3 are handled as their definitions say.

## The choice — default resolution when no known replacement exists

**Default logic**:
- Recommend **Defer Resolution** if:
  - > 3 unknown packages (too many to research in one pass), OR
  - Bottom-up strategy selected and an unknown package sits in a project other projects
    depend on (that tier must build before the next starts)
- Recommend **Resolve Inline** if:
  - 1-3 unknown packages, none in a depended-on project under Bottom-up — small enough to
    research inline
- Recommend **Compatibility Mode** only if:
  - Package is a transitive dependency not directly referenced, OR
  - Package is Windows-only and Windows Compatibility Pack already selected (Windows Native APIs option)

**Rationale**: give the group counts, e.g. "12 packages: 8 go with Web Forms, 3 covered by
other options, 1 unknown." The plan and `scenario-instructions.md` repeat these counts,
never the assessment's incompatible total, which also counts deprecated packages.

**Options**:
- **Resolve Inline** *(default for small count)* — research and resolve each
  incompatible package within the same task; no stubs and no deferred work. For single-TFM projects: removes old
  reference, adds replacement or rewrites consuming code. For multi-targeted
  projects: conditions the old reference to the old TFM and adds the replacement
  for the new TFM.
- **Defer Resolution** *(default for large count)* — make the project compile
  without the package by generating minimal type stubs, then create follow-up
  tasks for real replacements; costs a stub per missing type and a later task each. For single-TFM projects: removes incompatible
  package reference. For multi-targeted projects: conditions the package to the
  old TFM only. See `execution.md` Decomposition Rules for stub resolution
  task structure.
- **Compatibility Mode** — keeps .NET Framework reference, adds
  `Microsoft.NETFramework.ReferenceAssemblies` and suppresses `NU1701`.
  May cause runtime failures. Use only for transitive dependencies where consuming
  code does not call package APIs directly.

**Stored as**: `Upgrade Options > Compatibility > Unsupported Packages`

**Affects**: Task decomposition (stub resolution subtasks when deferred),
execution approach for package failures.
