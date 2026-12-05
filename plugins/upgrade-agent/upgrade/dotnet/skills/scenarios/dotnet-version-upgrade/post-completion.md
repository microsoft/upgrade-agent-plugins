# Post-Completion Suggestions — .NET Version Upgrade

This file defines **scenario-specific next-step candidates** for the .NET version upgrade scenario. The `post-scenario-completion` system skill controls the overall format and generic actions (generate report, discover more opportunities) — do NOT duplicate those here.

Each suggestion below has an **applicability check** you MUST perform. Only include suggestions whose conditions are met. If none apply, return nothing — the system skill handles the generic items.

**Prefer signals over file scanning.** When `detectedSignals` is available in the `complete_task` response, use those to evaluate applicability. Only fall back to reading project files or assessment.md when no matching signal exists. Never mention signals or their absence to the user — this is an internal optimization.

---

## Candidate 1: Add Aspire (emoji: 🚀)

**Signal-based check:** If signals do NOT include `HasAspire`, Aspire is not present — suggest adding it.
**Fallback check (no signals):** Look at the upgraded project files for an `Aspire.AppHost.Sdk` reference (`<Sdk Name="Aspire.AppHost.Sdk" .../>` or `<Project Sdk="Aspire.AppHost.Sdk/...">`) or an `Aspire.Hosting*` package reference.

**If Aspire is NOT present:**
- **Title:** Add Aspire for better development experience
- **Description:** Your solution doesn't use Aspire yet. Aspire can improve your inner-loop development experience with a unified dashboard for logs, traces, and metrics across all services — and it also provides an optional deployment story to Azure Container Apps or AKS.
- **CTA:** Would you like me to integrate Aspire into your solution?

**If Aspire IS present:**
Read the current version from the AppHost's `Aspire.AppHost.Sdk` reference — the `Version` attribute of `<Sdk Name="Aspire.AppHost.Sdk" Version="..."/>`, or the suffix of `<Project Sdk="Aspire.AppHost.Sdk/...">`. If neither is present, use the `Aspire.Hosting*` package version (check `Directory.Packages.props` when the reference has no version). Only read files here: do not run any `aspire` or `dotnet package search` command, and do not look up the latest version. The Aspire upgrade scenario checks that only if the user picks this suggestion, and reports when the app is already current.
- **Title:** Upgrade Aspire to the latest version
- **Description:** Your solution uses Aspire {current version}. Upgrading Aspire to the latest version will give you the latest dashboard improvements and component APIs.
- **CTA:** Would you like me to upgrade Aspire to the latest version?

## Candidate 2: Migrate to EF Core (emoji: 🗄️)

**Suppression rule (check this FIRST, before the signal check below):** This rule decides only what *not* to offer. Read both confirmed upgrade options from `scenario-instructions.md`. Do **not** offer the EF Core migration if **either** of the following holds:

- `Upgrade Options > Modernization > Entity Framework` is **Keep EF6** — the user has already declined the EF Core migration for this solution, and re-offering it contradicts their confirmed choice.
- `Upgrade Options > Project Structure > Project Approach` is **Side-by-side** and the Framework host is still live against the same database — accepting the suggestion leads into a destructive teardown against a live shared schema.

These two conditions are independent, and they very commonly hold together: **Keep EF6** with **Side-by-side** is the default shared-database configuration. So this rule never ends Candidate 2 and never means "skip the rest of this section" — whichever condition fired, continue to the redirect rule below, which decides what to offer *instead*.

**Redirect rule (evaluated after the suppression rule, still before the signal check):** This rule decides what to offer in place of a suppressed suggestion. If `Upgrade Options > Project Structure > Project Approach` is **Side-by-side** and the Framework host is still live against the same database, do **not** fall silent. Both hosts are now running against one live schema, and this is the moment that window opens. Replace the suppressed suggestion with:

- **Title:** Manage schema changes across both hosts
- **Description:** Your .NET Framework host and your new .NET host are now both running against the same database. Until you retire the old host, a schema change made by either one can break the other — and the usual EF migration workflow assumes a single owner. There's a governed path for this: pick one toolchain to own schema deployment, keep changes additive with expand-then-contract, and leave the existing EF6 `Migrations/` folder in place while the old host is live.
- **CTA:** Would you like me to set up shared-database schema governance for the side-by-side window?

If the user accepts, load `managing-shared-database-schema`. Offer this instead of the EF Core migration regardless of which ORM the new host uses — the hazard comes from two live hosts sharing one schema, not from which ORM is on either side. Once the Framework host is retired, this redirect no longer applies and the EF Core suggestion below becomes appropriate again.

**Signal-based check:** If signals include `HasEntityFramework` AND do NOT include `HasEfCore`, suggest EF Core migration. If `HasEfCore` is present, the migration has already happened — skip. If neither `HasEntityFramework` nor `HasEfCore` is in signals, the project doesn't use EF — skip.

**Fallback check (no signals):**

1. Read `assessment.md` and check whether Entity Framework 6 was detected in the solution. If EF6 was not listed, skip this suggestion entirely — the project doesn't use EF6.

2. If EF6 was detected, check whether EF Core is already present. Look for `Microsoft.EntityFrameworkCore` package references in the affected project files (or in `assessment.md` if it lists current packages). If EF Core is already present, the migration has already happened — skip.

**If EF6 was detected AND EF Core is not present:**
- **Title:** Migrate from Entity Framework 6 to EF Core
- **Description:** Your projects still use Entity Framework 6. Now that the .NET upgrade is complete, migrating to EF Core is a natural next step — it gives you better performance, LINQ improvements, and first-class support for modern .NET features.
- **CTA:** Would you like me to start the EF Core migration?

---

## Candidate 3: Adopt Modern WinForms Features (emoji: 🎨)

**Signal-based check:** If signals include `HasWinForms` AND target TFM is >= net9.0, WinForms projects can use modern features.
**Fallback check (no signals):** Look for `<UseWindowsForms>true</UseWindowsForms>` in upgraded project files AND verify target framework is net9.0 or higher.

**If WinForms detected AND upgraded to .NET 9+:**
- **Title:** Adopt modern WinForms features (dark mode, async APIs, MVVM)
- **Description:** Your WinForms projects are now on .NET 9+, which unlocks dark mode support, modern async APIs with cancellation token support, and improved data binding for MVVM patterns. These features can enhance your desktop applications with better user experience and code quality.
- **CTA:** Would you like me to modernize your WinForms UI code with these features?

**If WinForms detected AND upgraded to .NET 8:**
- **Title:** Adopt MVVM pattern for better testability
- **Description:** Your WinForms projects are now on .NET 8+, which includes improved data binding support. You can adopt the MVVM pattern to separate business logic from UI, making your application more testable and maintainable.
- **CTA:** Would you like me to refactor your WinForms code to use MVVM?

If WinForms is not detected or TFM is below .NET 8, skip this suggestion.

---

## Candidate 4: Migrate to ARM64 (emoji: 💪)

ARM64 has no dedicated `detectedSignals` entry, so evaluate this candidate from the upgraded
project files (fallback check only).

**Fallback check:**

1. Confirm the upgrade landed the affected projects on **modern .NET (net8.0 or higher)** — arm64
   is fully supported there. If the projects are still on .NET Framework, skip (arm64 on Framework
   is a narrower, gated path the dedicated scenario handles directly).

2. Confirm the projects produce a **deployable/runnable output** (an executable, service, container
   app, or a library that ships native assets) — skip pure source-only analyzer/tooling libraries
   where an arm64 target adds no value.

3. Confirm the projects do **not already** declare an arm64 runtime identifier (`win-arm64`,
   `linux-arm64`, `linux-musl-arm64`, or `osx-arm64`) in `<RuntimeIdentifier(s)>`. If arm64 is
   already targeted, the migration has effectively happened — skip.

**If on modern .NET AND deployable AND not already targeting arm64:**
- **Title:** Migrate to ARM64 (Graviton / Ampere / Apple Silicon)
- **Description:** Now that your projects are on modern .NET, they can target ARM64 — unlocking
  cheaper cloud compute (AWS Graviton, Azure Ampere) and native Apple Silicon / Windows-on-ARM
  support. The ARM64 migration scenario checks your RID/platform settings, native NuGet assets, and
  x86 hardware-intrinsic usage, applies the mechanical fixes, and cross-compiles a validation gate.
- **CTA:** Would you like me to assess your solution for ARM64 migration?

---

## Candidate 5: Move held packages to a supported version (emoji: ⚠️)

**Check:** `Upgrade Options > Compatibility > Package Family Versions` in `scenario-instructions.md`
is **Keep every package**, and its stored support status says the held major version is out of
support. Otherwise skip.

- **Title:** Move {family} to a supported version
- **Description:** {family} stayed on {major}.x, out of support since {date}, because
  {blocking packages} has no release for the newer version. Move it when that package ships one,
  or replace that package.
- **CTA:** Would you like me to check whether {blocking packages} now supports the newer version?

---

## What NOT to suggest

Do not suggest other signals from `assessment.md` (Newtonsoft.Json, WCF, ADO.NET, OWIN, etc.) — these should have been addressed during the upgrade tasks. Only suggest Aspire, EF6, WinForms, ARM64 migration and held packages as described above.
