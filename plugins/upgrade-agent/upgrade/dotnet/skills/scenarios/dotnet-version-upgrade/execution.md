# Execution Stage Instructions

Scenario-specific execution guidance for .NET version upgrade tasks.
Supplements the executor's core task-execution steps — does not replace them.

> **This file covers 7 sections.**
>
> | # | Section | Key Content |
> |---|---------|-------------|
> | 0 | Assessment Consultation | Reading and querying per-project assessment data during task research |
> | 1 | SDK-Style Conversion | Converting old-style csproj projects before TFM upgrade |
> | 2 | Stub Marker Format | Consistent comment format for all generated stubs |
> | 3 | Decomposition Rules | Stub discovery, stub resolution, package replacement research |
> | 4 | Multi-Targeting Mechanics | MSBuild conditions for package references and API calls |
> | 5 | Tasks Breakdown Hints | Per-flavor hints that inform task sizing |
> | 6 | Test Baseline Tasks | (Optional) Driving pre/post-upgrade test safety-net via dotnet-test |

---

## Section 0: Assessment Consultation

During the **Research** step (research and enrich task.md, before making code changes),
consult the assessment for each project in the task's scope. The task description
contains a summary, but it does not contain the full per-project issue and
feature data. You must retrieve this yourself.

The assessment does not stop being useful when planning ends, and it has two surfaces you
may need together. Follow `assessment.md` to the project's own document under
`assessment/projects/` (on a large repository the root reaches these through the project
inventory) for its narrative: current and proposed TFM, packages, API issues, and the
reasoning behind them. Call `query_dotnet_assessment` for the detail no document carries —
every rule instance with its file, line, and snippet, filtered by the scope you name.

### When to query

Query assessment data for every task that modifies projects — SDK-style
conversion, TFM upgrade, scaffold, migrate, and remaining project tasks.
Skip only for prerequisites and final validation. In a subtask whose `task.md` has an
`## Inherited from split` section, query only what those findings do not already cover.

### What to query

For each project in the task's scope, run:

```json
{ "query": "summary", "scope": "global/project", "params": { "projectPath": "{path}" } }
```

This returns: issue counts by severity, affected features, package details,
and technologies detected. Then for any project with issues:

```json
{ "query": "list_issues", "scope": "global/project", "params": { "projectPath": "{path}" } }
```

This returns findings to triage: breaking API changes, incompatible packages,
deprecated patterns, and behavioral notices.

### What to record

Enrich `task.md` with per-project findings:

- **Issues and dispositions** — relevant findings, required fixes, and advisory
  review items; distinguish behavioral notices using the policy below
- **Features detected** — technologies the assessment flagged for this project
  (e.g., EF6, Autofac, OWIN, System.Web usage patterns) that affect how
  the work should be done
- **Package actions** — packages that need version bumps, replacements, or
  removal, with the assessment's recommended target versions. Take versions the user chose
  (recorded in `plan.md`, the confirmed upgrade options or `task.md`) first, then the
  assessment's; for one neither resolves, or that restore rejects, call
  `get_supported_package_version`. Never query feed REST endpoints by hand or read versions
  or support dates from web pages.
- **Project settings** — keep explicit project and build properties as they are (for example
  `LangVersion`, `AnalysisLevel`, `Nullable`, `TreatWarningsAsErrors`, analyzer and warning
  settings) unless a confirmed upgrade option changes them. Change one only
  when the new target framework does not build without it, and record why.
- **Container images** — when the task updates a Dockerfile's .NET base-image tags, use only
  tags confirmed to exist (`https://mcr.microsoft.com/v2/<repository>/tags/list`); never
  construct one from a pattern. If the registry cannot be reached, keep the variant the file
  already uses and change only the version.
- **Modern .NET version breaking changes** — when upgrading a project already on .NET Core or
  .NET 5+ to `net9.0`, `net10.0`, or `net11.0` (not `.NET Framework` migrations), load
  `resolving-dotnet-version-breaking-changes` (`get_instructions(kind='skill', query='resolving-dotnet-version-breaking-changes')`)
  to check non-API, silent-runtime, hardware, container, SDK, and security-critical changes for
  the crossed major versions alongside the assessment (plus `upgrading-ef-core-versions` when EF
  Core or `Microsoft.Data.Sqlite` packages are present, and `modernizing-csharp-version` on C#
  compiler errors).

### Why this matters

The assessment supplies findings to triage, not a list of mandatory edits.
Record why relevant findings do or do not require work; compilation alone
cannot settle runtime behavior.

### Behavioral API review

`Api.0003` describes a potential runtime difference, not a compilation failure.
It is advisory by default; this does not relax required compatibility fixes or
regression checks.

Start from existing review notes. Research each distinct change once and group
its call sites; reuse notes across tasks and retries. Check differing configurations separately.
Read the change's conditions in authoritative documentation and compare with
the affected code and configuration before choosing a disposition:

| Disposition | Evidence and action |
|---|---|
| Not applicable | The documented trigger is absent in the affected configuration; cite local evidence. No code change or extra test for this notice. |
| Applicable, low impact | Explain the expected effect; reuse existing coverage and record a focused user check for unverified behavior. No automatic code change or new test infrastructure. |
| Uncertain | If documentation or local evidence does not settle applicability or impact, record what is unknown and a concrete follow-up rather than repeatedly broadening research. Credible high-consequence risk belongs in the next row. |
| Significant risk | Concrete or credible high-consequence impact on security, authorization, data integrity, or external contracts requires targeted action. Block completion until a targeted fix/check settles the risk or an explicit user decision is recorded. A passing build does not settle it. |

Record a `## Behavioral API review` section in `task.md`: underlying change and affected scope,
documentation link, local evidence, disposition, checks actually performed, and
any remaining user check (what changes and why it matters). Append final entries
under `## Behavioral API review` in `progress-details.md` for review, reporting,
and resume. Keep ordinary advisories in these records for the optional final report,
not in the compact return. Escalate significant risks or required user decisions during the task,
not at upgrade completion. Never describe an unperformed check as verified.

---

## Section 1: SDK-Style Conversion

When the solution contains non-SDK-style projects (old-style csproj with
`<Project ToolsVersion=...>`, `packages.config`, or `<Import Project=...Microsoft.CSharp.targets>`),
these must be converted to SDK-style **before** any TFM changes, package upgrades,
or multi-targeting modifications. SDK-style conversion is a mechanical, low-risk
transformation that makes all subsequent upgrade steps possible.

### Which projects to convert

| Project type | Convert? |
|---|---|
| Class libraries (no System.Web) | **Yes** — always, these are safe to convert |
| Test projects | **Yes** — convert alongside or before the libraries they test |
| Console / Worker apps | **Yes** — straightforward conversion |
| Web projects (MVC/WebAPI with System.Web) where **in-place rewrite** selected | **Yes** — convert as part of the rewrite preparation, unless the project also has Web Forms pages (next row) |
| Web Forms or mixed projects (any Web Forms page per `planning-rules/framework-traits.md`; static `.aspx` markup and MVC views under `Views/` are not pages) where **in-place rewrite** selected | **No** — the "convert the Web Forms UI" task builds a new project per UI Target; the old project stays until its post-upgrade removal |
| Web projects where **side-by-side** selected | **No** — the old project stays as-is; the new ASP.NET Core project is scaffolded SDK-style |
| Projects using WCF server-side hosting | **Yes with caution** — may need manual review of service configuration |

### Using the `convert_project_to_sdk_style` tool

Each project conversion should use the `convert_project_to_sdk_style` tool, which:
- Converts old-style csproj to SDK-style format
- Migrates `packages.config` to `PackageReference`
- Removes redundant imports, assembly references covered by the SDK
- Preserves project-specific MSBuild properties and custom targets

> **Sequential only**: Always call this tool one project at a time and wait for
> each call to complete before starting the next. Never invoke multiple conversions
> in parallel — the underlying MSBuild engine uses shared global state that is not
> safe for concurrent access.

### Conversion ordering

Convert projects **bottom-up in dependency order**:
1. Leaf libraries first (no project-to-project references)
2. Libraries that depend on already-converted projects
3. Test projects (after the projects they test)
4. Entry-point applications last

After each project conversion:
- Build the solution to verify no regressions
- If the project used `packages.config`, verify restored packages match

### Sizing SDK-style conversion

SDK-style conversion is tool-driven and repeats one mechanical change per project, with a build
after each, so the number of projects is not a reason to split: convert them all in one task, in
the order above. A project whose conversion needs its own design — WCF service hosting, custom
imports or targets, an in-place web project — can be evidence for "mostly different context"
or "a risky part" under the generic **Task sizing** rule.

### Validation after SDK-style conversion

Before proceeding to TFM upgrade tasks:
1. All converted projects build successfully on their **original** target framework
2. All tests pass (the SDK-style conversion must be behavior-preserving)
3. No leftover `packages.config` files in converted projects
4. Solution file references are intact

> **Important**: SDK-style conversion does NOT change the target framework.
> A `net472` project remains `net472` after conversion — it's just in SDK-style format.
> TFM changes happen in subsequent upgrade tasks.

---

## Section 2: Stub Marker Format

All generated stub files and stub classes **must** use a standardized comment header
so they can be reliably discovered later via grep.

### Format

```csharp
// STUB:package {PackageName} | types: {Type1}, {Type2}, ... | task: {taskId}
```
```csharp
// STUB:api {OriginalApiName} | replacement: {unknown|ApiName} | task: {taskId}
```

- `STUB:package` — stub generated for a missing NuGet package (Unsupported Packages option)
- `STUB:api` — stub generated for a changed/removed BCL API (Unsupported API Handling option)
- `types:` — lists the stubbed types in this file
- `replacement:` — `unknown` if no replacement identified yet, or the target API name
- `task:` — the task that resolves the stub: the `{taskId}.NN-resolve-stubs` follow-up its creating
  task registers (see Stubs this task creates), or the creating task for a stub left as open
  follow-up work

Place the marker as the **first line** of each stub file. If adding stub types
inline within an existing file, place the marker directly above the stub class/method.

### What is not a stub

A stub is a placeholder this upgrade writes. Code the source app already contains is existing
behavior, even when it is named or described as a mock, fake, in-memory, sample-data or demo
implementation. When existing configuration selects it (for example a `UseMockData` flag choosing
between a real and an in-memory service), migrate the selector with it: the config key, the value
it selects in each environment, and every branch. Removing a branch, hard-wiring the real
implementation, or changing the value the key selects is a behavior change that
needs a recorded user decision explicitly allowing that branch removal or selection change in
`scenario-instructions.md`. An agent-written plan, research note or review assertion is not user
authorization. A "no stubs", "use real data access", "keep EF6" or "preserve working functionality"
constraint does not authorize it. Without that decision, preserve the source selection even when
the plan calls for the real implementation.

For a migrated selector, check the resolved implementation and representative behavior for the
source default, each branch, and environment overrides. An unavailable real database blocks only
that branch's runtime check; it does not waive an existing database-free mode. Record checks
actually run; a build or HTTP success code alone does not establish preservation.

### Example

```csharp
// STUB:package OldLib.Compression | types: FastCompressor, CompressionOptions | task: 02-leaf-libs.01-resolve-stubs
namespace OldLib.Compression;

/// <summary>Stub — provides compilable surface for FastCompressor while replacement is researched.</summary>
public class FastCompressor
{
    public byte[] Compress(byte[] data) => throw new NotImplementedException("STUB");
}
```

### Discovery

To find all stubs in a project or solution, grep for `// STUB:`:

```
grep -r "// STUB:" --include="*.cs" {projectPath}
```

This is the **only** tracking mechanism for stubs — no separate registry file.
The source code is the source of truth.

---

## Section 3: Decomposition Rules

Supplement the generic **Task sizing** rule with these scenario rules. What must stay together, the
order of the work and the skills to pin bind whether the task runs whole or splits; evidence a rule
describes feeds the sizing decision and splits nothing on its own.

### Stub Discovery at Task Start

**When**: During the "Research and enrich task.md" step, before making any code changes.

**Action**: For each project in the current task's scope, grep for `// STUB:`:

```
grep -r "// STUB:" --include="*.cs" {projectPath}
```

If stubs are found in any affected project:
1. List them in `task.md` under a `## Stubs Found` heading (file path, marker line)
2. These stubs become part of the task's scope
3. Resolve them as described below

### Stub Resolution

**Trigger**: A task's scope includes projects containing `// STUB:` markers
(discovered via grep above), OR a task was explicitly created to resolve stubs.

Resolve stubs inside the task that finds them. For each stub, or group of stubs from the same
package or API surface:
- Identify the replacement package or API (see **Package Replacement Research**) and evaluate
  its API surface against the stubbed interface; record the approach in `task.md`
- Remove the stub file, add the replacement package reference or implement the replacement code
- Update all files that consumed the stubbed types — this may touch multiple projects if the
  stub was in a shared library
- Build the affected project(s) and all dependents, run the tests covering the replaced
  functionality, and confirm no references to the stub remain
- If no viable replacement is found, report to the user — do not guess

**Stubs this task creates.** Under a confirmed *Defer Resolution* or *Defer Complex Changes*
option, finish and review the task's own work, then have one follow-up subtask registered —
`{taskId}.NN-resolve-stubs` — that lists every stub this task created (file, marker, missing package
or API, what it waits on), and set each marker's `task:` field to that subtask. Never one subtask per
stub. Leave out a stub that waits on something outside the repo, such as a package with no release
for the target yet: record it in `progress-details.md` as open follow-up work, and keep it in the
final report.

A stub group whose replacement bounded research cannot identify is evidence for "scope you
cannot list" — split off the discovery for that group only. A user choice between replacements
that changes what must be done is an open decision. Never create a subtask that only builds or
tests another subtask's work.
### Package Replacement Research

**Trigger**: the **Package actions** recorded during Research (Section 0) list a
package as needing a *replacement* or *removal* rather than a version bump — or
you hit a build error from a package the assessment did not flag. A version bump
that restores compatibility needs none of this.

For each such package, before researching anything, call:

```
get_instructions(kind='skill', query='<package id>')
```

**This search is required, not a judgement call.** A shipped skill carries the
full API mapping; research rediscovers it at far greater cost. Knowing the
replacement package is not a substitute — that tells you what to reference,
never how to port the call sites.

Use the **package id verbatim**, not a description of what it does: skill
descriptions name the packages they migrate, so a paraphrase may fall below the
match threshold. If the id returns nothing, query the types the code uses — a
skill may cover the same API under a successor package's name.

Research the replacement yourself only when nothing matches. The ranker returns its best
candidate whenever one clears the threshold, so confirm the result names the
package in hand before treating it as a hit. Then:
1. Search NuGet for packages providing the same namespace/types
2. Check the original package's repository for migration guidance or successors
3. Evaluate whether built-in .NET APIs cover the functionality
4. If several candidates exist, record the trade-offs in `task.md` and take the
   closest API-compatible one (or ask the user in Guided mode)

On a match, write the skill's name as a `#skill:` pin in `task.md` instead. A pin
attaches to the task it is written on and nothing below it, so if the task is split,
restate it on every subtask touching the replaced package's call sites.

---

## Section 4: Multi-Targeting Mechanics

When Project Approach selects multi-targeting, package references and
API calls for the old TFM must coexist with the new TFM in a single project file.

### Conditioned Package References

For packages that are incompatible with the new TFM but needed by the old TFM:

```xml
<!-- Old TFM keeps old package -->
<ItemGroup Condition="'$(TargetFramework)' == 'net472'">
  <PackageReference Include="OldPackage" Version="1.0.0" />
</ItemGroup>

<!-- New TFM uses replacement (if any) -->
<ItemGroup Condition="'$(TargetFramework)' == '{targetTfm}'">
  <PackageReference Include="NewPackage" Version="2.0.0" />
</ItemGroup>
```

If no replacement package exists for the new TFM, omit the new-TFM `ItemGroup`
entirely — the code path for that TFM uses stubs or rewritten code instead.

### Conditioned API Calls

For BCL APIs that differ between TFMs:

```csharp
#if NET472
    var result = LegacyApi.DoSomething();
#else
    var result = ModernApi.DoSomething();
#endif
```

This is mechanical — applied automatically for multi-targeted projects regardless
of the Unsupported API Handling selection. That option only controls what happens when the modern
replacement is *complex* (requires research or architectural changes).

---

## Section 5: Breakdown Hints

Breakdown hints are read at **execution time**, when the task is sized. Each names the
**Task sizing** criterion it can be evidence for (or none), where to cut if a split is
justified, what stays together, and ordering inside a task. A hint never splits a task on
its own.

**Progressive disclosure**: Hints are organized by project flavor. Only load
the hint file(s) relevant to the current task's scope.

### Flavor Index

| Flavor | Load when | File |
|--------|-----------|------|
| Common | Always | [breakdown-hints/common.md](breakdown-hints/common.md) |
| .NET Framework migration | Task scope includes projects migrating from .NET Framework | [breakdown-hints/framework-migration.md](breakdown-hints/framework-migration.md) |
| ASP.NET Framework web migration | Task scope includes ASP.NET Framework web projects (System.Web, MVC, WebAPI) | [breakdown-hints/framework-web-migration.md](breakdown-hints/framework-web-migration.md) |
| Test | Task scope includes test projects or task modifies projects with test dependents | [breakdown-hints/test.md](breakdown-hints/test.md) |

### How to Use

1. During research, identify which project flavors are in the current task's scope
2. Load only the matching hint files from the table above
3. Check each hint's detection conditions against your research
4. Use matching hints as evidence and cut guidance for the sizing decision

**Tool**: Use `get_code_dependencies(projectPath, filePath)` during task research
to get a Roslyn-based dependency graph for any controller, class, or view.
This is especially useful when sizing web migration tasks — it reveals
what each controller depends on (DI services, views, packages, project references),
which shows where context actually diverges.

Custom skills can contribute additional hints using the `provides: task-breakdown-hints`
protocol — read by `TaskExecutor` and `TaskBreaker`, or by the `task-execution` skill on
single-agent hosts that ship it instead.

---

## Section 6: Test Baseline Tasks

**Gate:** only when `scenario-instructions.md` contains `## Test Baseline` with `Status: enabled`.
Otherwise this section does not apply.

The planning stage injects two safety-net tasks:

- **`generate-test-baseline`** (before upgrade changes): load `generating-upgrade-test-baseline` and
  follow it. The external generator owns test creation and pre-upgrade build/test validation.
- **`validate-test-baseline`** (after all upgrade tasks): read the test projects from
  `scenario-instructions.md`, then:
  1. Run all recorded baseline test projects on the upgraded code.
  2. If all pass, complete the task.
  3. For failures, distinguish an unintended upgrade regression from an intended behavior change:
     - Regression: fix production code, then re-run the tests.
     - Intended change: update the affected test and record the rationale in `progress-details.md`.
     - Ambiguous: ask the user.
  4. If failures remain unresolved, follow the normal task-execution failure and escalation handling.

Do not rewrite behavior-locking tests merely to make the suite pass.
