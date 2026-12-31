# Scope & Plan Instructions

Turn the user's request into the arguments for `typescript_start_workflow` and `typescript_scan_dependencies`. The `typescript-dependency-scan` skill describes the scan's inputs and response fields; this file covers the judgment specific to dependency upgrades.

## Phase 0 — Choose the scan scope

Call `typescript_scan_dependencies` (see the `typescript-dependency-scan` skill) with:
- `rootDirectory` — the repository root.
- `requestedPackages` — REQUIRED npm dependency scope. Pass the explicit npm package names the user requested (e.g., `["react", "axios"]`), or `[]` when the user asked to upgrade all outdated dependencies. Omit only if intent is genuinely unknown.
- `requestedPackageVersions` — optional exact stable versions keyed by package name (e.g., `{"react":"18.3.1"}`). Every key must also appear in `requestedPackages`. **Only** set a key when the user explicitly named that exact version for that package. Do **not** infer a version, and do **not** pass the latest version as a target — omit a package to upgrade it to latest (the default). When the user simply says "upgrade react" (no version), pass `requestedPackages` only and omit `requestedPackageVersions`.
- `packageDirectory` — optional package-project/workspace scope, independent of `requestedPackages`. Omit it to discover packages repository-wide. Set it only when the user explicitly names a workspace/path, or after repository discovery deliberately narrows the workflow to one package project. Supplying it targets exactly that project; `packageDirectory` equal to `rootDirectory` means the root package only.
- `scenario` — REQUIRED. Pass `"dependency-upgrade"`.
- `upgradeReason` — pass one primary motive supported by the user's request or existing conversation: `"security"` (fix a vulnerability), `"maintenance"` (explicitly keep dependencies current), `"policy"` (meet a requirement or supported-version policy), `"feature"` (access a new capability), or `"compatibility"` (resolve an incompatibility). Use `"other"` for a stated motive outside these categories and `"unknown"` when unstated, ambiguous, or conflicting. Do not infer security from audit findings or ask the user solely for telemetry. Pass only the category, never prompt text; pass the same value to `typescript_start_workflow`, and preserve it on rescans and delegated compiler upgrades in this workflow.
- `sessionId` — the id returned by `typescript_start_workflow`.

**A named npm dependency does not imply a package-project scope.** For a repository-level request such as “upgrade React in this repository,” the initial scan MUST pass `requestedPackages: ["react"]` and omit `packageDirectory`, so React can be discovered in any root or nested package. Do not copy `rootDirectory` into `packageDirectory` by default.

Examples (paths are illustrative):

| User scope | Scan arguments |
|---|---|
| Upgrade React in this repository | `rootDirectory: "/repo"`, `requestedPackages: ["react"]`; omit `packageDirectory` |
| Upgrade React to 18.3.1 | `rootDirectory: "/repo"`, `requestedPackages: ["react"]`, `requestedPackageVersions: {"react":"18.3.1"}`; omit `packageDirectory` |
| Upgrade only the root package | `rootDirectory: "/repo"`, `packageDirectory: "/repo"`, `requestedPackages: [...]` |
| Upgrade the explicitly named website workspace | `rootDirectory: "/repo"`, `packageDirectory: "/repo/website"`, `requestedPackages: [...]` |

## Review the scan results

The `typescript-dependency-scan` skill lists every response field. For planning, act on these:

- `applicableGuidance` — an ordered list of guidance **entries** the agent must read before proceeding, already sorted into execution order. Each entry is a self-describing object: `file` (relative to the `typescript-framework-guidance` skill, e.g. `react.md`, `react/19.md`), `framework` (e.g. `react`), `mode` (`replaces` = the file drives Phase 2 for its packages, e.g. `angular.md`; `constrains` = the file constrains the standard flow, e.g. `react.md`), and — on a framework's primary entry — optional `runAfter` (frameworks that must be handled first), `fromMajor`/`toMajor` (the version delta), and a one-line `summary`. Example: `[{"file":"react.md","framework":"react","mode":"constrains","fromMajor":18,"toMajor":19,"summary":"…"}, {"file":"react/19.md","framework":"react","mode":"constrains"}]`. An empty list means no framework-specific guidance applies.
- `typeScriptMigrationNeeded` — whether the project's TypeScript is outdated (a project fact, independent of the requested scope). Whether you act on it is gated by scope — see the **TypeScript scope** rules in [SKILL.md](./SKILL.md).
- `packages` and their `dependencyGroups` — the groups to upgrade, with `targetVersions` and `containsBundlers`.
- `featureFlags` — which optional validation phases are enabled. The planned capabilities returned by `typescript_start_workflow` already reflect them.

For very large monorepos the response may be summarized — see [monorepo.md](./monorepo.md) for the truncation contract and how to drill into a summarized package.

**If `typeScriptMigrationNeeded` is true and TypeScript is in scope** (the user asked for all packages, or named `typescript`), invoke the `typescript-compiler-upgrade` skill for guidance.

**If `applicableGuidance` is non-empty**, invoke the `typescript-framework-guidance` skill and read the `file` of every entry (in the order given — the list is already sorted so any framework another one `runAfter` comes first) before proceeding to Phase 1. The list is already scoped to your upgrade — a framework's guidance is listed only when that framework's packages are actually in scope (e.g. a Jest-only request on a React app won't include `react.md`), so read exactly what's listed and nothing more. Honor each entry's `mode`: a `replaces` entry (e.g. `angular.md`) drives Phase 2 for its packages in place of the default flow; a `constrains` entry (e.g. `react.md`) keeps the standard per-group flow but adds mandatory rules. Each guidance file is also self-describing — its header restates its `mode`/`runAfter` and it states when in the workflow its rules apply.

**If `isMonorepo` is true**, read [monorepo.md](./monorepo.md) for monorepo handling.

The Phase 1 baseline steps are in [SKILL.md](./SKILL.md).
