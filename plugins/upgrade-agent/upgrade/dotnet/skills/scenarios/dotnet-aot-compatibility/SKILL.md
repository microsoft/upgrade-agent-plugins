---
name: dotnet-aot-compatibility
description: >
  Makes .NET projects compatible with Native AOT and trimming by enabling trim/AOT analyzers
  (IsAotCompatible, IsTrimmable, EnableTrimAnalyzer, EnableAotAnalyzer) and systematically
  resolving IL2xxx/IL3xxx warnings. Use when asked to "make this project AOT-compatible",
  "enable IsAotCompatible", "add Native AOT support", "make my library trim-safe", "fix
  trimming warnings", or "resolve IL2026/IL2067/IL2070/IL3050 warnings". Prerequisite: scoped
  projects must include at least one .NET 8 or later target framework.
requires-extension: upgrade-dotnet
metadata:
  discovery: scenario
  importance: medium
  weight: "5500"
  traits: .NET|CSharp|VisualBasic|DotNetCore
  scenarioTraitsSet: ".NET"
  post-completion-suggest-actions: "generate-report"
---

# .NET Native AOT & Trimming Compatibility Scenario

Make one or more .NET projects compatible with Native AOT and trimming by enabling the appropriate
analyzers and systematically resolving `IL2xxx`/`IL3xxx` warnings without unapproved suppressions.

## Scenario Overview

**Goal**: Enable Native AOT or trimming compatibility analysis on the user-scoped project(s), add
legacy target polyfills where multi-targeting requires them, resolve reflection and serialization
warnings cleanly, and verify all affected target frameworks build warning-free and pass tests.

This scenario is **user-initiated**. Act only on the project(s) the user scopes; never enable AOT
or trimming analyzers on unrelated projects, and never add `<PublishAot>true</PublishAot>`
unless the user explicitly requested a Native AOT deployment model as a separate decision.

## Workflow Stages

Run these stages in order:

0. **Pre-Initialization** — Confirm project scope, compatibility mode, flow mode, and source
   control; gate on `.NET 8+` target framework eligibility. Handled by the generic
   `ScenarioInitializer` gatherer.
1. **Assessment** — Inventory scoped projects, target frameworks, existing AOT/trim/publish
   settings, existing IL suppressions, and reflection/serialization hotspots into `assessment.md`.
2. **Planning** — Create a bottom-up task plan in `plan.md` (leaf libraries first, then
   consumers), tagging remediation tasks with `#skill:resolving-trim-aot-warnings`.
3. **Execution** — Apply analyzer opt-in, polyfills, and iterative warning remediation per task
   using `resolving-trim-aot-warnings`.
4. **Validation** — Run non-incremental builds across all affected target frameworks, run tests,
   run a local-only diagnostic publish only for projects already configured for trimmed/AOT
   publishing with a verified local-only path, and report the four-bucket summary.

## Pre-Initialization

Consumed by the generic `ScenarioInitializer` gatherer (read-only).

### Parameters to Confirm

1. **Project Scope**: Identify which project(s) or solution the user asked to make AOT- or
   trim-compatible. Inspect project files cheaply (read-only) to list candidate projects and their
   target frameworks. Do not expand scope to unrelated projects.
2. **Target Framework Gate**: Verify each scoped project includes at least one `net8.0` or later
   target framework (`IsAotCompatible` and `EnableAotAnalyzer` require `net8.0+`; multi-targeting
   projects such as `netstandard2.0;net10.0` qualify via TFM-conditioned properties).
   - **Mixed scope**: Exclude projects targeting only `.NET Framework` (`net4x`) or exclusively
     below `net8.0` from scope and note in confirmation that they require upgrading to `.NET 8+`
     first (via `dotnet-version-upgrade`).
   - **No scoped project qualifies**:
     - If other projects in the repository target `net8.0+`, return `STATUS: needs_input` asking
       whether to select eligible `net8.0+` project(s) instead, or stop and run
       `dotnet-version-upgrade` first. If the user selects eligible project(s), resume gathering
       with that updated scope. If they choose to upgrade first or cancel, end this scenario
       without calling `initialize_scenario` by returning `STATUS: blocked: no eligible .NET 8+
       projects in scope — run dotnet-version-upgrade first, then restart
       dotnet-aot-compatibility` so the orchestrator stops and hands off instead of re-looping
       the gatherer.
     - If no project in the repository targets `net8.0+`, stop immediately without initializing
       this scenario using that same `STATUS: blocked` handoff message so the orchestrator
       directs the user to `dotnet-version-upgrade` first.
3. **Compatibility Mode**: Confirm how each scoped project should opt in:
   - **Libraries**: `IsAotCompatible` (default — declares AOT + trim + single-file compatibility)
     or `IsTrimmable` (trimming compatibility only) or diagnostic analyzers only.
   - **Applications**: Diagnostic analyzers (`EnableTrimAnalyzer`, `EnableAotAnalyzer`,
     `EnableSingleFileAnalyzer`) without enabling `PublishAot` (which changes deployment).
   - Preserve any existing opt-in properties already configured on scoped projects.
4. **Flow Mode & Source Control**: Include standard `flowMode` and (in a git repo)
   `workingBranch` (suggested base `aot-compat`), `commitStrategy`, and `branchSync`.

## Stage 1: Assessment

Inspect the scoped project files, shared `.props`/`.targets`, `.editorconfig`/`.globalconfig`, and
source files (read-only) and write `assessment.md` in the workflow folder:

1. **Project Inventory**: For each scoped project, record project path, kind (library vs. app),
   all target frameworks (flagging legacy TFMs such as `netstandard2.0` or `net472` that will need
   annotation polyfills), and existing AOT/trim/publish settings (`IsAotCompatible`,
   `IsTrimmable`, `EnableTrimAnalyzer`, `EnableAotAnalyzer`, `EnableSingleFileAnalyzer`,
   `PublishAot`, `PublishTrimmed`, `.pubxml` profiles).
2. **Pre-existing Suppressions**: Scan scoped projects for existing `#pragma warning disable IL*`,
   `[SuppressMessage]` / `[UnconditionalSuppressMessage]` targeting IL codes, `<NoWarn>` IL codes,
   `SuppressTrimAnalysisWarnings`, `SuppressAotAnalysisWarnings`, and `.editorconfig` /
   `.globalconfig` IL severity rules. Record them so execution preserves them and reports them
   separately.
3. **Hotspots & Baseline Warnings**:
   - Note likely IL warning sources: `System.Text.Json` reflection overloads, `Newtonsoft.Json`,
     `XmlSerializer`, `Type.GetType`, reflection factories (`Activator.CreateInstance`,
     `GetMethod`/`GetProperty`), configuration binder calls, `Assembly.Location`, and shared
     `.projitems`.
   - If analyzers already run on a scoped project, note existing `IL2xxx`/`IL3xxx` counts.
     Do not treat skipped analysis as a zero-warning baseline or edit files during assessment.
4. **Dependency Order**: Record the project-reference graph among scoped projects so leaf
   libraries are remediated before dependent projects.

## Stage 2: Planning

Generate `plan.md` with dependency-ordered tasks:

1. **Bottom-up order**: Remediate leaf/shared libraries before projects that depend on them so
   caller annotations cascade cleanly without rework.
2. **Skill attachment**: Include `#skill:resolving-trim-aot-warnings` in every remediation task's
   description so `start_task` attaches the lazy skill deterministically in `<task_related_skills>`.
3. **Scoped boundaries**: Name the exact projects in each task and explicitly note any sibling
   projects that must remain untouched.
4. **Done-when criteria per task**:
   - Confirmed TFM-conditioned analyzer property present (no `PublishAot` added unless explicitly
     approved).
   - Non-incremental build succeeds on **every** target framework of the project with `0`
     unapproved `IL2xxx`/`IL3xxx` warnings and `0` `NETSDK1210`/`NETSDK1211`/`NETSDK1212`
     warnings. Verify analyzer execution as described in Stage 4.
   - No unapproved suppressions or unapproved public DAM/RUC/RDC/`RequiresAssemblyFiles` contracts.
   - Affected tests or runtime checks pass with preserved serialization and reflection behavior.
5. **Final Validation Task**: When multiple projects are in scope, include a final task verifying
   full-scope non-incremental builds across all target frameworks, test execution, and (where
   already configured with a safe local-only path) diagnostic publish verification.

## Stage 3: Execution

Execute each task following the attached **`resolving-trim-aot-warnings`** skill (read from the
forwarded `<task_related_skills>` path, or load once via
`get_instructions(kind='skill', query='resolving-trim-aot-warnings')`):

- Apply the confirmed TFM-conditioned opt-in property and only the target-conditional polyfills
  needed by shared source (`ref/polyfills.md`).
- Build non-incrementally, triage `IL2xxx`/`IL3xxx` warnings, and fix innermost-first in priority
  order: source-generated APIs → DAM type-flow annotations → refactor opaque reflection →
  last-resort RUC/RDC/`RequiresAssemblyFiles`.
- Stop and obtain recorded approval in `scenario-instructions.md` before adding any new public
  DAM/RUC/RDC/`RequiresAssemblyFiles` contract or any warning suppression.
- Record approved suppressions and four-bucket counts in `progress-details.md`.

## Stage 4: Validation

Before completing the final task, verify and report:

- Every affected target framework builds non-incrementally with `0` errors and `0` unapproved IL
  or `NETSDK1210`/`NETSDK1211`/`NETSDK1212` warnings. Follow `resolving-trim-aot-warnings` to verify
  the required analyzers ran; report **build-analyzer result not verified** rather than clean
  if they did not run or could not be confirmed.
- Affected unit tests and runtime behavior checks pass (preserving JSON round-trip shape/options
  and reflection semantics).
- Publish-verification status follows `resolving-trim-aot-warnings`: local-only diagnostic publish
  with `-p:TrimmerSingleWarn=false` only when the project already configures `PublishAot` or
  `PublishTrimmed` and a safe local-only publish path is established; otherwise report
  **publish not verified** with the reason, separately from the build-analyzer result.
- Four-bucket summary: **fixed**, **suppressed with approval**, **still emitted**, and
  **pre-existing suppressions found**.
