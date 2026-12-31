---
name: typescript-dependency-scan
jsts-upgrade:
  kind: capability
  mcp-tools:
    - typescript_scan_dependencies
description: Scan a JavaScript or TypeScript repository for outdated npm dependencies through the JSTSUpgradeAssistant MCP server, returning dependency groups, package manager, monorepo layout, TypeScript migration status, and the framework guidance that applies. Use this when the user asks which dependencies are outdated or what an upgrade would involve, before bumping packages, or when a Modernizer scenario delegates its dependency scan.
---

Scan dependencies with `typescript_scan_dependencies`. It only reads the repository; nothing is changed.

## Use when

- The user asks which dependencies are outdated, or what an upgrade would involve, without changing anything yet.
- Before bumping packages, to learn which packages must move together, their target versions, and which framework guidance applies.
- A step that needs the scanned package graph (for example npm audit in the dependency-upgrade scenario).

## Inputs

- `rootDirectory` — the repository root.
- `requestedPackages` — the npm package names the user asked for (for example `["react", "axios"]`), or `[]` for all outdated dependencies. Always pass it; omit it only if intent is genuinely unknown.
- `requestedPackageVersions` — optional exact stable versions keyed by package name (for example `{"react":"18.3.1"}`). Every key must also be in `requestedPackages`. Set a key **only** when the user named that exact version. Never pass the latest version as a target; omitting a package upgrades it to latest.
- `packageDirectory` — optional package-project or workspace scope, independent of `requestedPackages`. Omit it to discover packages repository-wide. Set it only for an explicitly named workspace or path, or after repository discovery deliberately narrows the work to one package project. `packageDirectory` equal to `rootDirectory` means the root package only. Do not copy `rootDirectory` into it by default.
- `scenario` — the scenario you are following, for example `"dependency-upgrade"`. Omit it outside a scenario.
- `upgradeReason` — the user's primary motive (`security`, `maintenance`, `policy`, `feature`, `compatibility`, `other`, or `unknown` when unstated). Pass the same value on rescans.
- `sessionId` — pass the id returned by the start tool when a workflow was started explicitly. It only guards against using a superseded session.

## Prerequisites

None. When a workflow was started with `typescript_start_workflow`, the scan joins that session. Otherwise it runs standalone: it does not start a workflow or establish scenario requirements. Passing a caller-supplied `sessionId` alone does not create a session.

## Steps

1. Turn the request into `requestedPackages`, optional `requestedPackageVersions`, and optional `packageDirectory` as described in "Inputs".
2. Call `typescript_scan_dependencies`.
3. Report the outdated packages by group, with their target versions, plus `typeScriptMigrationNeeded` and any `applicableGuidance`. Outside a scenario, do not change anything unless the user asks; to upgrade packages, use the `typescript-dependencies-upgrade` skill.

## Evidence

When a workflow is active, the scan stores its scope signals (requested packages, monorepo and JavaScript-only flags, TypeScript migration status) in the session. Later steps such as npm audit rely on that session's scan record; the workflow summary reports the scope signals. Standalone scans return their findings without workflow records or events.

The response is structured JSON:

- `sessionId` — the active workflow session, or the legacy caller's correlation id when supplied outside a workflow; null when neither exists. An id alone is not evidence that a workflow started.
- `packageManager` — `npm`, `yarn`, or `pnpm`.
- `isMonorepo` — whether the repository is a monorepo. Very large monorepos may return a partial response with `truncated: true`, where some packages are summarized without `dependencyGroups`. To get a summarized package's groups, scan again with `packageDirectory` set to its `directory`; a single-package response is never truncated.
- `applicableGuidance` — an ordered list of guidance **entries**, already sorted into execution order. Each entry has a `file` (relative to the `typescript-framework-guidance` skill, for example `react.md` or `react/19.md`), a `framework`, and a `mode` (`replaces` or `constrains`). A framework's primary entry may also have `runAfter`, `fromMajor`/`toMajor`, and a one-line `summary`. An empty list means no framework-specific guidance applies.
- `typeScriptMigrationNeeded` — whether the project's TypeScript is outdated. This is a project fact, independent of the requested scope. When true, `currentTypeScriptVersion` and `targetTypeScriptVersion` are also returned.
- `featureFlags` — optional phases that are enabled: `validateBundlerChanges`, `runNpmAudit`.
- `packages` — each package project's `directory` and its `dependencyGroups`. Each group has:
  - `packages` — package names to upgrade together, in order;
  - `targetVersions` — exact requested versions for packages in this group; omitted when the whole group upgrades to latest;
  - `containsBundlers` — true if any package in the group is a bundler or build tool.

## Failure and skip reporting

- **`invalid_upgrade_reason`** or other argument errors — fix the argument and scan again.
- **Superseded session** — a newer workflow replaced the session id you passed. Do not keep using the old id: inside a scenario, start the workflow again; otherwise, scan again without `sessionId`.
- If the scan reports no outdated packages in scope, report that (in the workflow summary when a workflow is active, otherwise to the user) rather than inventing work.
