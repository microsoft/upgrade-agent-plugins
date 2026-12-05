# UI Target

**Category**: Project Structure
**Plan impact**: Yes — `Task Shape`

**Applicable when**:
- The web-stack trait ([framework-traits.md](../planning-rules/framework-traits.md)) shows
  Web Forms pages in a .NET Framework web project, alone or mixed with MVC / Web API

**Not applicable when**:
- No Web Forms pages anywhere in the solution; static `.aspx` markup is not a page (see
  the definitions in framework-traits.md)

**Default logic**:
- The target is locked to **Blazor Server**, the only target with full, validated support
  for Web Forms pages. Its `choices` hold that one entry: the user sees the value and has
  nothing to pick.
- Only when the user explicitly asks in the request or `scenario-instructions.md` for a
  non-Blazor target (Razor Pages, ASP.NET Core MVC, Minimal APIs, Web API or another),
  honor it: add it as a second choice, pre-selected, with **Blazor Server** as the
  alternative. Never offer a non-Blazor target the user did not ask for.
- An answer recorded in `scenario-instructions.md` (a saved reply to the warning below, or
  a confirmed `UI Target:` line) wins over the request: "switch to Blazor Server" means the
  single Blazor Server choice. With no recorded answer, the warning is the rationale and
  also opens `assessmentSummary`, because the form folds rationales away; the confirmed
  value is the user's answer.

**Options**:
- **Blazor Server** — the only target with full, validated support for Web Forms pages.
- **{user's choice}** (only when the user asked for it, as above) — requested by you; no
  first-class support for Web Forms pages, so expect more manual work.

Warning for a user-named target, delivered once:

> This scenario is designed and validated for migrating Web Forms projects to Blazor Server.
> There is no first-class support for {user's choice}: expect reduced guidance, more manual
> decisions, and a higher chance of incomplete or incorrect transformations. Assessment and
> high-level planning still work, but execution relies on general .NET knowledge. Proceed
> with {user's choice}, or switch to the recommended Blazor Server?

**Stored as**: `Upgrade Options > Project Structure > UI Target`

## Task Shape

- Pin the UI target's skill (`#skill:migrating-webforms-to-blazor-server` for Blazor Server)
  only on tasks that convert Web Forms pages. The compact block carries no `Skill:` line for
  this option, so the pin is the only thing that loads it; the skill's Decomposition Rules
  restate it on every page subtask. In a mixed project, MVC / Web API work keeps `migrating-aspnet-framework-to-core`.
  Any other target carries no skill pin: the page task names the target and follows general
  ASP.NET Core guidance, and `migrating-aspnet-framework-to-core` does not cover Web Forms
  pages, even for an MVC target.
- Project Approach, not the UI-target skill, decides whether both hosts run live. The task
  tells the skill where the converted files go: side-by-side uses the scaffolded Core project;
  in-place uses a new ASP.NET Core project and never converts the Web Forms project (see
  [framework-migration.md](../planning-rules/framework-migration.md)).
