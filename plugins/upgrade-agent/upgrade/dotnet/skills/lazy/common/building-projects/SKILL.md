---
name: building-projects
description: >
  Build tool selection and orchestration for .NET projects during modernization upgrades.
  Use this skill whenever the agent modifies code files, project files, packages, or
  configuration and needs to validate the build — which is virtually every upgrade task.
  Covers: choosing between `dotnet build` and `msbuild.exe`, restore strategy, targeted vs
  solution builds, resolving MSBuild errors (MSB3086, MSB4019, NETSDK1005, etc.), handling
  multi-targeting scenarios, resource generation failures with .resx files, WPF/WinForms/XAML
  compilation issues, SDK-style vs legacy csproj differences, and recovering when a build fails.
  Also use when diagnosing why a project compiles under one tool but not another, or when
  deciding build scope (single project vs full solution) during iterative migration work.
metadata:
  traits: .NET|CSharp|VisualBasic|DotNetCore
  discovery: lazy
  autoMatch: "true"
---

# Building Projects

## Overview

During .NET modernization, the choice of build tool is not trivial. `dotnet build` and `msbuild.exe`
are not interchangeable — they have different capabilities, different SDK resolution paths, and
different behavior with legacy project features. This skill encodes the expert decision logic so
the agent picks the right tool on the first attempt and recovers intelligently when a build fails.

## Related Skills

| Action | Skill |
|--------|-------|
| Convert legacy project files to SDK-style format | **converting-to-sdk-style** |
| Add/update/remove target frameworks | **managing-target-frameworks** |
| Add/update package references or resolve NuGet version conflicts | **managing-package-references** |
| Modify project properties | **modifying-project-properties** |
| Triage `IL2xxx`/`IL3xxx` diagnostics (including warnings promoted to errors), or enable trim/AOT analysis on request | **resolving-trim-aot-warnings**: read its forwarded `skill.md` or load it once via `get_instructions(kind='skill', query='resolving-trim-aot-warnings')`; do not reload it |

Defer to these skills for project format conversion, TFM changes, package management, and property edits.

## Repo-Level Build Skills Take Priority

If the repository contains a custom build skill (e.g., in `.github/skills/`, `.copilot/skills/`,
or a project-level `BUILD.md` with build instructions), defer to that skill for project-specific
build decisions. This skill provides general .NET modernization build logic and should serve as
a fallback when no repo-specific guidance exists.

## IDE Build Tools Take Preference When Available

If the agent is running inside an IDE (Visual Studio, VS Code, Rider) that exposes build-related
tools — such as `build_project`, `build_solution` or similar MCP/Copilot tools —
prefer those over shelling out to the command line. IDE build tools respect the user's local
configuration and surface diagnostics where the user can click-to-navigate.

Fall back to this skill's CLI patterns when the IDE doesn't expose a build tool, the IDE build
tool fails with insufficient error output, the agent needs fine-grained control (targeting a
specific TFM, adjusting verbosity, choosing between `dotnet build` and `msbuild.exe`), or the
agent needs to capture structured build output for automated validation.

## Workflow

Track progress using this checklist:

```
Task Progress:
- [ ] Step 1: Determine the right build tool
- [ ] Step 2: Execute the build
- [ ] Step 3: Diagnose and recover from failures (if any)
- [ ] Step 4: Validate the build output
```

### Step 1: Determine the Right Build Tool

#### Default: Start with `dotnet build`

For SDK-style projects targeting modern .NET only, `dotnet build` is the correct default. It
ships with the .NET SDK, handles NuGet restore implicitly, and works cross-platform.

#### When to switch to `msbuild.exe`

Escalate to the full Visual Studio MSBuild (`msbuild.exe`) when ANY of these conditions apply:

1. **The project has `.resx` files containing images, icons, or binary resources.**
   `dotnet build` uses a portable resource generator that cannot process embedded images.
   Symptom: `MSB3086`, `MSB3552`, or `LC.exe` errors.

2. **The project is WPF or targets `net*-windows` with XAML.**
   WPF's markup compiler requires the full Windows SDK targets that only ship with VS MSBuild.
   Symptom: `MC1000`, `XDG0008`, or missing `Microsoft.WinFX.targets`.

3. **The project is WinForms with designer-generated resources.**
   The `ResGen.exe` that ships with the .NET SDK may lack support for System.Drawing types
   referenced in `.resx` files.

4. **The project multi-targets and includes a `net472` (or any `netXXX` <= `net48`) TFM.**
   Building classic .NET Framework TFMs requires reference assemblies and the full MSBuild
   toolset. `dotnet build` can handle this IF `Microsoft.NETFramework.ReferenceAssemblies`
   is in the project or `Directory.Build.props`, but frequently fails with `NETSDK1005`.

5. **The project uses COM references, VSIX packaging, or T4 templates.**
   These rely on VS-specific targets/tasks that the .NET SDK MSBuild doesn't include.

6. **The solution contains C++/CLI (`vcxproj`) projects.**
   The .NET CLI cannot build these at all.

7. **Legacy (non-SDK-style) project file that hasn't been converted yet.**
   If the project still uses `<Import Project="$(MSBuildToolsPath)\Microsoft.CSharp.targets">`
   rather than `<Project Sdk="Microsoft.NET.Sdk">`, only `msbuild.exe` will work. A project
   file with a top-level `<Sdk Name="…" />` element or `<Import … Sdk="…" />` instead of the
   `Sdk` attribute is SDK-style too, unless it also imports `Microsoft.CSharp.targets` or
   `Microsoft.VisualBasic.targets` itself.

#### Build tool decision guide

- **Is the project file SDK-style?**
  - **No** → use `msbuild.exe` (full VS). Stop.
  - **Yes** → does it target any net4xx TFM?
    - **Yes** → is `Microsoft.NETFramework.ReferenceAssemblies` present?
      - **Yes** → try `dotnet build` first, fall back to `msbuild.exe` on failure.
      - **No** → use `msbuild.exe` (or add the ReferenceAssemblies package first).
    - **No** → use `msbuild.exe` if ANY of the following apply, otherwise use `dotnet build`:
      - `.resx` with embedded images/icons
      - WPF / has XAML pages
      - COM references / VSIX / T4 / vcxproj

### Step 2: Execute the Build

#### Restore When Inputs Require It

Restore after dependency, build-configuration or toolchain changes; stale
`obj/project.assets.json` can cause phantom build failures.

- For `dotnet build`: restore runs by default.
- For `msbuild.exe`: use `msbuild /restore` (or `/r`) to run NuGet restore before building.
  Do not mix a different toolchain's restore with the build.

An existing successful restore may be reused for the same scope/configuration if
no dependency, build-configuration or toolchain inputs changed afterward. Then
`dotnet build --no-restore` is appropriate; a new worker or phase is not a reason to
restore again. If the evidence or asset validity is uncertain, restore.

#### Build Scope: Targeted vs Full Solution

First check successful validation for the same scope, configuration and build-relevant state.
Reuse its recorded commands, toolchain/environment and results. Do not repeat a build just
because a task or phase ended.

**Targeted project build (default during iterative work):**
When the agent modifies a project or its files, build that project and affected dependents:

```sh
dotnet build <specific-project.csproj>
msbuild.exe <specific-project.csproj> /restore /t:Build /p:Configuration=Release
```

This gives fast feedback (seconds, not minutes) on whether the migration change compiled.
The agent is iterating — it needs signal on its change, not the entire dependency graph.

**Full solution build (phase/final gate):**
If the full solution has not been successfully built in its final state, build it.
This covers combined migration work and cross-project effects of shared interfaces,
build configuration or package changes; project-only checks do not establish it.

```sh
dotnet build <solution.sln>
msbuild.exe <solution.sln> /restore /t:Build /p:Configuration=Release
```

Do NOT default to solution builds for every change. Reserve them as a gate check.

#### Build Patterns

**Simple SDK build (happy path):**

```sh
dotnet build <project.csproj>
```

**Clean build (when incremental build is suspect):** at most once to list every warning, then
incremental. Changing `global.json` is not a reason when `dotnet --version` resolves the same SDK.
Trim/AOT diagnosis and validation are exempt from the "at most once" clean-build limit: keep
every trim/AOT rebuild non-incremental so analyzers inspect unchanged files too.

```sh
dotnet build <project.csproj> --no-incremental
```

Or for MSBuild:

```sh
msbuild.exe <project.csproj> /restore /t:Clean;Build /p:Configuration=Release
```

**Debugging restore failures in isolation:**
When restore itself needs diagnosing, run it separately, with detail in the log, not the console
(`$logs` as in **Build and test to a log** below):

```sh
dotnet restore <project.csproj> -v:q "-flp:logfile=$logs/restore-<project>.log;verbosity=detailed"
```

Then build without restore to isolate the compilation phase:

```sh
dotnet build <project.csproj> --no-restore
```

This is a diagnostic pattern only — not the default workflow.

**Avoid locked files:** add `-nodeReuse:false` (`/nodeReuse:false` for `msbuild.exe`) to builds
during an upgrade. Lingering MSBuild nodes otherwise hold output files open; do not kill them by
name instead. `dotnet test` rejects the switch under Microsoft.Testing.Platform, so test
commands set `MSBUILDDISABLENODEREUSE=1` instead, as in the patterns below.

**Build and test to a log (never trim):** never pipe build or test output through `tail` or
`Select-Object -Last` — the result line is easy to cut off. Full output goes to the log
folder (`$logs`) you were given, or the one your agent instructions' lookup command prints.
With neither, use `<system temp>/UA/upgrades/validation-fallback/<your role>-<UTC timestamp>/`;
do not search for a folder. A new shell does not keep `$logs`: start the command with
`$logs='<folder>'; ` (bash: `logs='<folder>'; `) unless it is already set in that shell.
`<project>` in a log name is the project's file name without extension, so each project
keeps its own log.

Builds: do not redirect build output (`*>`, `>`); use MSBuild's file logger with a quiet console.
The console then shows only errors, `Build succeeded.` / `Build FAILED.` and the
`N Warning(s)` / `N Error(s)` counts, and the full log lands in `build-<project>.log` (MSBuild
creates the folder). Keep the build its own statement, followed by the `EXIT=` line exactly as shown.

```powershell
dotnet build <project.csproj> -nodeReuse:false -v:q "-flp:logfile=$logs/build-<project>.log;verbosity=normal"; "EXIT=$LASTEXITCODE"
```

```bash
dotnet build <project.csproj> -nodeReuse:false -v:q "-flp:logfile=$logs/build-<project>.log;verbosity=normal"; echo "EXIT=$?"
```

With `msbuild.exe`, use `/nodeReuse:false /v:q /clp:Summary "/flp:logfile=$logs/build-<project>.log;verbosity=normal"`
(`/clp:Summary` adds the result line and counts, which `msbuild.exe` omits at `/v:q`). Under
WSL, `msbuild.exe` cannot open a Linux path: convert it first in its own statement,
`winlogs=$(wslpath -w "$logs");`, then use `$winlogs` in place of `$logs`. Never put `$(...)`
inside the build command itself; build tracking skips a combined command that does.

Tests: redirect to `test-<project>.log`, then print the exit code and the summary. The pattern
matches both the VSTest line (`Passed!  - Failed: 0, Passed: 12, Skipped: 0, ...`) and the
Microsoft.Testing.Platform summary (`total:` / `failed:` / `succeeded:` / `skipped:`). If
`global.json` sets the test runner to `Microsoft.Testing.Platform`, pass the project as
`--project <testProject>`.

```powershell
$log = Join-Path $logs 'test-<project>.log'; New-Item -ItemType Directory -Force $logs | Out-Null; $env:MSBUILDDISABLENODEREUSE = '1'; dotnet test <testProject> *> $log; "exit=$LASTEXITCODE log=$log"; Select-String -Path $log -Pattern '^\s*(Passed!|Failed!)|Test run summary|^\s+(total|failed|succeeded|skipped):' | ForEach-Object Line
```

```bash
log="$logs/test-<project>.log"; mkdir -p "$logs"; MSBUILDDISABLENODEREUSE=1 dotnet test <testProject> > "$log" 2>&1; echo "exit=$? log=$log"; grep -E '^\s*(Passed!|Failed!)|Test run summary|^\s+(total|failed|succeeded|skipped):' "$log"
```

Trust the exit code and these lines; open the log only on failure, and read only the failing part.
Zero tests run is not a pass: if the test baseline also had none, report "no tests"; otherwise
treat it as a failure (the filter or test discovery broke).
While a command runs, judge progress by the log growing, not by console output.

#### Caching Build Tool Decisions

After determining the right build tool for a project, save the decision to
`scenario-instructions.md` so it doesn't need to be re-derived on every build.

Add or update a `## Build Tool Decisions` section:

```markdown
## Build Tool Decisions
- **MyWebApp.csproj**: msbuild.exe (non-SDK-style, System.Web references)
- **Common.csproj**: dotnet build (SDK-style, no special requirements)
- **Tests.csproj**: dotnet build (SDK-style after conversion)
```

Record the tool, never the `msbuild.exe` path: this file is committed, and the path differs per
machine and changes when Visual Studio updates. Resolve it each session with **Locating MSBuild**.

On subsequent builds, check this section first:
- If the project is listed → use the cached decision
- If not listed or the project changed → re-read this skill and determine the right tool

### Step 3: Diagnose and Recover from Failures

When a build fails, analyze the error codes and take targeted action rather than blindly retrying.

For `IL2xxx`/`IL3xxx` failures, use the trim/AOT skill in **Related Skills**. For other failures,
**load [ref/error-codes.md](ref/error-codes.md)** for the full error catalog
with specific recovery actions per error code.

Key recovery principles:

- Capture full build output: on retry, raise the file logger's verbosity (`verbosity=detailed` or
  `verbosity=diag` inside `-flp`) and keep the console quiet
- Parse for specific error codes, not just "build failed"
- Distinguish between compilation errors (CS\*), MSBuild errors (MSB\*), SDK errors (NETSDK\*),
  and NuGet errors (NU\*)
- Report which project within a solution failed (not just "the solution failed")

Do NOT:
- Retry the same command more than once without changing something
- Switch tools without understanding why the first tool failed
- Suppress warnings with `/nowarn` without the user's explicit approval
- Downgrade `TreatWarningsAsErrors` without flagging it

### Step 4: Validate the Build Output

After a successful build during migration, verify:

1. **All warnings fixed** — fix all warnings in the projects being built, not just new ones introduced by this step
2. **Output assembly exists** in the expected `bin/` path
3. **Target framework is correct** — the output folder should match the target TFM (e.g.,
   `net10.0/`), not the old TFM
4. **No implicit fallbacks** — if the project was supposed to drop a TFM, confirm it's gone

## Locating MSBuild

When the decision is `msbuild.exe`, the agent must locate it reliably.

### On Windows

> **Write every command on one line, and never assume a shell.** The commands below run in
> the *user's* shell, which is frequently Git Bash or WSL rather than PowerShell or cmd.
> `%VAR%` stays a literal string under bash, a trailing `^` is not a line continuation, and a
> trailing backtick opens command substitution — see **Shell portability** below before
> adapting any of these.

Stop at the first priority that gives a path; each later one is only a fallback.

**Priority 1 — `VSINSTALLDIR` environment variable:**
If the agent is running inside Visual Studio or was launched from a VS Developer Command
Prompt, the `VSINSTALLDIR` environment variable is already set and points to the correct
VS installation. Read it in a way the active shell understands:

| Shell | How to read it |
|---|---|
| cmd | `"%VSINSTALLDIR%\MSBuild\Current\Bin\MSBuild.exe"` |
| PowerShell | `& "$env:VSINSTALLDIR\MSBuild\Current\Bin\MSBuild.exe"` |
| bash | `"$VSINSTALLDIR/MSBuild/Current/Bin/MSBuild.exe"` |

This is the preferred approach — it matches the user's active VS context and avoids
picking a different installation than the one they're working with. If the variable expands
to nothing (it is unset outside a VS context), fall through to Priority 2 rather than
building a path from an empty value. If it is set but that file does not exist, try
`MSBuild\15.0\Bin\MSBuild.exe` under it (Visual Studio 2017), and fall through if neither exists.

**Priority 2 — `validate_dotnet_sdk_installation` output:**
On Windows this tool also reports `Visual Studio MSBuild: <path>` — the instance the upgrade
engine itself loads: the newest with MSBuild that is complete, or registered and needing no
reboot, including Preview, Insiders, Canary and Build Tools. Use that path when Priority 1 gave
none and the output is in your context or you can call the tool with a valid target framework
(an unparseable one returns only a format error). `none found` is not proof that Visual Studio
is missing; continue to Priority 3.

**Priority 3 — `vswhere.exe`:**
Keep it on one line — no `^`, no backtick, no backslash continuations — and pick the form for
your shell. **A quoted path is not a command in PowerShell**: it is just a string expression,
so the next token fails with `Unexpected token '-latest'`. PowerShell needs the call operator `&`:

| Shell | Command |
|---|---|
| PowerShell | `& "C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe" -latest -prerelease -products "*" -requires Microsoft.Component.MSBuild -find "MSBuild\**\Bin\MSBuild.exe"` |
| cmd | `"C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe" -latest -prerelease -products "*" -requires Microsoft.Component.MSBuild -find "MSBuild\**\Bin\MSBuild.exe"` |
| Git Bash | `"/c/Program Files (x86)/Microsoft Visual Studio/Installer/vswhere.exe" -latest -prerelease -products "*" -requires Microsoft.Component.MSBuild -find "MSBuild/**/Bin/MSBuild.exe"` |

Under WSL, use `/mnt/c/` where Git Bash uses `/c/`, here and in the web-targets query below,
and convert the Windows path vswhere prints with `wslpath -u` before running it.
Never drop `-prerelease` or `-products "*"`: without them vswhere skips Preview, Insiders,
Canary and Build Tools, and prints nothing on a machine that has only those. Keep `"*"` quoted —
unquoted, bash expands it to file names, and vswhere prints nothing and exits 0.

The same `&` rule applies to any quoted executable path you invoke from PowerShell, including
the `powershell -File` form used elsewhere in these skills.

**Priority 4 — install folders:**
List the `<version>\<edition>` folders under `C:\Program Files\Microsoft Visual Studio` and
`C:\Program Files (x86)\Microsoft Visual Studio` (editions include Preview, Insiders, Canary
and BuildTools) and use one that contains `MSBuild\Current\Bin\MSBuild.exe` (Visual Studio
2017: `MSBuild\15.0\Bin\MSBuild.exe`).

**Legacy web projects need the web targets too.** A project that imports
`Microsoft.WebApplication.targets` builds only with an instance that has
`MSBuild\Microsoft\VisualStudio\v*\WebApplications\Microsoft.WebApplication.targets`, and the
newest instance may not (Priority 2 reports whether it does). If the chosen instance lacks it,
list the instances that have it, newest first, and use `MSBuild\Current\Bin\MSBuild.exe`
(2017: `MSBuild\15.0\Bin\MSBuild.exe`) under the first result's instance folder (the part before
`\MSBuild\`):

| Shell | Command |
|---|---|
| PowerShell | `& "C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe" -sort -prerelease -products "*" -requires Microsoft.Component.MSBuild -find "MSBuild\Microsoft\VisualStudio\v*\WebApplications\Microsoft.WebApplication.targets"` |
| cmd | `"C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe" -sort -prerelease -products "*" -requires Microsoft.Component.MSBuild -find "MSBuild\Microsoft\VisualStudio\v*\WebApplications\Microsoft.WebApplication.targets"` |
| Git Bash | `"/c/Program Files (x86)/Microsoft Visual Studio/Installer/vswhere.exe" -sort -prerelease -products "*" -requires Microsoft.Component.MSBuild -find "MSBuild/Microsoft/VisualStudio/v*/WebApplications/Microsoft.WebApplication.targets"` |

If it prints nothing, MSBuild is installed but no instance has the web targets. Stop retrying and
tell the user to add the **ASP.NET and web development** workload (Build Tools: **Web development
build tools**) to the instance you found.

**If every priority comes up empty,** report that no Visual Studio MSBuild was found and list
what you checked. Do not substitute `dotnet build` for a project the decision guide sent to
`msbuild.exe`: the SDK has no Visual Studio targets, so it fails with `MSB4019` and hides the
real cause.

### Shell portability (read before writing any command)

The `execute` tool runs in the shell the **user** configured, and nothing detects which one
it is. A command written for one shell fails — sometimes silently — in another.

| Construct | cmd | PowerShell | bash (Git Bash / WSL) |
|---|---|---|---|
| `%VAR%` | expands | literal | **literal** |
| `$env:VAR` | literal | expands | literal |
| `$VAR` | literal | **expands to a PowerShell variable — empty unless you set one** (env vars need `$env:VAR`) | expands |
| `^` at end of line | continuation | literal | **not a continuation — command fragments** |
| `` ` `` at end of line | literal | continuation | **opens command substitution** |

Note the `$VAR` row: in PowerShell it does **not** stay literal, and it does **not** read the
environment. It resolves to an unset PowerShell variable and expands to **nothing**, so
`$VSINSTALLDIR/MSBuild/...` silently becomes `/MSBuild/...` — a broken path with no error,
which is the failure this section exists to prevent.

The backtick case is the dangerous one and it is **parity-dependent**:

- An **odd** number of trailing backticks fails loudly — `unexpected EOF while looking for
  matching`, exit 2.
- An **even** number pairs up, the arguments run as commands, the intended program never
  runs, and the shell **exits 0**. A build/test verdict that trusts the exit code will report
  success for work that never happened.

**Rules:**

1. Write every command on a single line. If it is too long to read, keep it long — a wrapped
   command that breaks in the user's shell is worse than an unwrapped one.
2. To run a shipped `.ps1`, invoke PowerShell explicitly rather than relying on the shell to
   execute it by path — this works from any shell:
   `powershell -NoProfile -ExecutionPolicy Bypass -File <script.ps1> -Arg value`
   (use `pwsh` instead of `powershell` on non-Windows hosts).
3. Never leave a command running in the background or without captured output. A child that
   inherits stdin (for example `powershell -Command -`) blocks forever emitting nothing, and
   there is no timeout that will rescue it.

### On CI / Linux / macOS

Full `msbuild.exe` is generally not available outside Windows+VS. If the project requires it,
flag it as a Windows-only build requirement or suggest restructuring to remove the dependency
(e.g., convert `.resx` to use `LogicalName` with precompiled resources, or extract the WPF layer).

## Multi-Targeting Considerations

Projects that multi-target (e.g., `<TargetFrameworks>net472;net10.0</TargetFrameworks>`) during
a transitional migration phase need special handling:

- `dotnet build` builds ALL TFMs by default. To build just one:

  ```sh
  dotnet build -f net10.0
  ```

- Build the NEW target first to validate migration changes, then optionally build the old target
  to confirm backward compatibility.
- If the old TFM build is no longer needed (migration complete), recommend removing it from
  `<TargetFrameworks>` — defer to the **managing-target-frameworks** skill for the actual edit.

## Anti-Patterns

- ❌ Retrying the same build command without changing anything — wastes time and produces identical errors
- ❌ Switching from `dotnet build` to `msbuild.exe` (or vice versa) without understanding the root cause of the failure
- ❌ Suppressing warnings with `/nowarn` or downgrading `TreatWarningsAsErrors` without explicit user approval
- ❌ Batching all build validation at the end of a migration — invoke this skill after EVERY discrete change that needs build validation; catching failures early keeps the error surface small
- ❌ Running a full solution build when only one project changed — use targeted project builds for faster feedback
- ❌ Ignoring which project within a solution failed — always report the specific project name

## Success Criteria

- [ ] Correct build tool selected based on project characteristics (SDK-style, TFMs, resource types)
- [ ] Build executed with appropriate configuration and verbosity
- [ ] Build errors diagnosed by error code category (CS\*, MSB\*, NETSDK\*, NU\*)
- [ ] Recovery actions targeted to root cause, not blind retries
- [ ] Output assembly exists in the correct TFM-specific `bin/` path
- [ ] All warnings fixed in touched projects — not just new ones, all of them
- [ ] Multi-target builds validated per-TFM when applicable

## Resources

- [dotnet build command](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-build)
- [MSBuild command-line reference](https://learn.microsoft.com/en-us/visualstudio/msbuild/msbuild-command-line-reference)
- [SDK-style project overview](https://learn.microsoft.com/en-us/dotnet/core/project-sdk/overview)
- [Multi-targeting](https://learn.microsoft.com/en-us/dotnet/standard/library-guidance/cross-platform-targeting)
