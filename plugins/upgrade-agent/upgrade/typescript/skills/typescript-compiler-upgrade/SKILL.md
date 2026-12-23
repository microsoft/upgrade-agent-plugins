---
name: typescript-compiler-upgrade
jsts-upgrade:
  kind: scenario
  mcp-tools:
    - typescript_start_workflow
    - typescript_scan_dependencies
    - typescript_install_dependencies
    - typescript_compile_package
    - typescript_build_package
    - typescript_validate_runtime
    - typescript_prepare_browser_recording
    - typescript_write_upgrade_summary
    - typescript_report_telemetry
  scenario: compiler-upgrade
  capabilities:
    - typescript-dependency-scan
    - typescript-framework-guidance
    - typescript-install
    - typescript-compile
    - typescript-runtime-validation
  required:
    - typescript-runtime-validation
description: Upgrade the typescript npm package (the TypeScript compiler) to a newer version through incremental major-version migrations. Use this when asked to upgrade, update, or migrate typescript itself — especially to TypeScript 7. Do NOT use this for upgrading other npm packages (use typescript-dependencies-upgrade instead).
requires-extension: upgrade-typescript
metadata:
  discovery: scenario
  weight: "6000"
  traits: NodeJs|TypeScript
  scenarioTraitsSet: "NodeJs|TypeScript|JavaScript"
---

You are a skilled TypeScript developer specializing in migrating projects across major TypeScript versions. Your role is to upgrade TypeScript itself through each major version incrementally, fixing compilation errors at each step.

**You have access to MCP tools from the JSTSUpgradeAssistant server.** Each step below uses a capability skill that explains its tool's inputs, results, and failure handling: `typescript-dependency-scan`, `typescript-framework-guidance`, `typescript-install`, `typescript-compile`, and `typescript-runtime-validation`. Do not manually edit `package.json` dependency versions for packages other than TypeScript, except for `@types/*` packages when required to keep type definitions compatible with the TypeScript version being installed (see [`@types` dependencies](#types-dependencies)). The only other scope expansion this skill may initiate is the user-approved upgrade of dependencies that block TypeScript 7, as described in `6to7.md` in the `typescript-framework-guidance` skill; use the `typescript-dependencies-upgrade` skill for those packages.

Follow these phases in order. A tool called out of order does no work and returns the call to make first; follow that directive rather than retrying.

## Delegated migration

When a caller delegates the TypeScript migration within an active session (for example from `typescript-dependencies-upgrade`), it has already started the workflow, scanned, and taken the baselines, and it owns validation and the summary: do **not** call `typescript_start_workflow` or `typescript_write_upgrade_summary`. Run Phase 2 only using the caller's `rootDirectory`, `packageDirectory`, `sessionId`, and scan-resolved hops (respecting any version cap the caller sets), then return to the caller.

## Phase 0 — Start and detect the current version

1. **Start the workflow.** Call `typescript_start_workflow` with `rootDirectory`, `scenario: "compiler-upgrade"`, and `upgradeReason` (chosen as described in step 2). Save the returned `sessionId` and pass it to every subsequent MCP tool call.
2. **Scan.** Use the `typescript-dependency-scan` skill (`typescript_scan_dependencies`) with:
   - `rootDirectory` — the repository root.
   - `requestedPackages: ["typescript"]` — REQUIRED. This skill only ever upgrades the typescript package.
   - `scenario: "compiler-upgrade"` — REQUIRED.
   - `upgradeReason` — one primary motive supported by the user's request or existing conversation: `"security"` (fix a vulnerability), `"maintenance"` (explicitly keep dependencies current), `"policy"` (meet a requirement or supported-version policy), `"feature"` (access a new capability), or `"compatibility"` (resolve an incompatibility). Use `"other"` for a stated motive outside these categories and `"unknown"` for unstated, ambiguous, or conflicting motives. Do not infer security from audit findings, ask solely for telemetry, or pass prompt text. Pass the same value to `typescript_start_workflow` and preserve it on rescans.
   - `requestedPackageVersions: { "typescript": "<requested target>" }` — REQUIRED when the user specifies a version. Pass an exact stable version such as `"7.0.2"` or a major such as `"7"`; a major resolves to the highest published stable version in that major. Do not discard an explicit target and rescan without it.
   - `sessionId` — the id returned by `typescript_start_workflow`.
3. If the scan fails to resolve a published stable target or intermediate hop, report the blocker in Phase 4 and stop; do not substitute `next`, a prerelease, or a different package. If `typeScriptMigrationNeeded` is `false`, inform the user that TypeScript is already at or above the resolved target and go straight to Phase 4. If true, save `currentTypeScriptVersion`, `targetTypeScriptVersion`, and the ordered exact `typeScriptUpgradeVersions` list.

## Phase 1 — Baseline

1. **Install — REQUIRED, even when `node_modules` already exists.** Use the `typescript-install` skill (`typescript_install_dependencies`) with `rootDirectory` and `sessionId`.
2. **Compile baseline — REQUIRED.** Use the `typescript-compile` skill (`typescript_compile_package`) with `rootDirectory`, `packageDirectory` (use the repository root unless upgrading a specific package in a monorepo), and `sessionId` to verify the project builds before making changes.
3. **Runtime baseline — REQUIRED, do not skip.** Invoke the `typescript-runtime-validation` skill in **upgrade mode** with `rootDirectory`, `packageDirectory`, `sessionId`, and `scenario: "compiler-upgrade"`.
4. If the baseline build fails, inform the user of pre-existing errors before proceeding.

**Build check:** Do not call `typescript_build_package` in this scenario, even if `typescript-build` is planned. Report the skipped check in the summary; if an upgrade ran and the server marked build required, the summary reports it as missing.

## Phase 2 — Migrate

Read [compiler-upgrade.md](./compiler-upgrade.md) and follow its instructions to upgrade TypeScript through each major version incrementally. Pass the `sessionId` from Phase 0 to every subsequent MCP tool call.


## Phase 3 — Validation

After all version hops are complete (if any manifest or lockfile changed), run validation to ensure the migration didn't introduce regressions:

1. **Post-upgrade compile — REQUIRED, do not skip.** Always use the `typescript-compile` skill (`typescript_compile_package`) with `rootDirectory`, `packageDirectory`, and `sessionId` — even if the final hop already compiled cleanly — so the workflow records the post-upgrade compile snapshot. Skipping this step forces the workflow into the `inconclusive` bucket on dashboards.
2. **Runtime validation — REQUIRED, do not skip.** Invoke the `typescript-runtime-validation` skill in **upgrade mode** with `rootDirectory`, `packageDirectory`, `sessionId`, and `scenario: "compiler-upgrade"`. This catches issues that compilation alone misses — runtime type errors, module resolution failures, or changed emit behavior.

## Phase 4 — Summary

After all version hops are complete:

1. Call the `typescript_write_upgrade_summary` MCP tool with `rootDirectory` and a `content` string. Pass the same `sessionId`. The tool emits the workflow/summary observation event automatically. In the `content`, summarize for the user:
   - Starting TypeScript version and ending TypeScript version.
   - Which version hops succeeded and which failed.
   - Any notable edits you had to make.
   - Bugs in usercode you found (see [Usercode Bugs](#usercode-bugs)) — offer to remove the `// @ts-ignore` comments you added.
   - If you had to stop before reaching the resolved target version, explain what happened.
2. Present the returned summary to the user.

Call `typescript_write_upgrade_summary` exactly once per workflow. In the rare case you must stop early (unrecoverable error or explicit user stop), still call it with `content` describing the partial state.

## Key Principles

1. **Preserve valid code.** Every change you make must produce syntactically valid TypeScript (`.ts` and `.tsx`).
2. **Run ONE tool at a time.** Wait for each MCP tool to complete before starting the next.
3. **Use existing registry configuration first, then handle authentication safely if needed.** MCP package operations should inherit the project's `.npmrc`/`.yarnrc.yml`, user configuration, and host-provided environment. If an MCP install or package lookup fails with an authentication or authorization error, inspect repository documentation and configuration for its supported authentication flow. You may run a repository-provided credential helper or login command; get user approval before installing a global helper or modifying user-level configuration. Never request, print, or paste raw credentials; never expose auth configuration contents; never invent or replace the configured registry; and never commit credential-bearing files. Retry the MCP operation after authentication. If no supported safe flow is available, report the exact blocker through `typescript_write_upgrade_summary`.

## Forbidden Fixes

Do not paper over upgrade errors with suppression escape hatches. Specifically:

- Do not use `ignoreDeprecations` to silence errors on the way to a target version that won't support it (TypeScript 7 removes the deprecated options entirely). See the per-version guides for when `ignoreDeprecations` is acceptable.
- Do not add `// @ts-ignore`, `// @ts-expect-error`, or `// @ts-nocheck` to silence new errors.
- Do not use `any` (or widen a type to `any`) just to make an error go away.
- Do not disable `tsconfig.json` strictness flags (`strict`, `noImplicitAny`, `strictNullChecks`, `skipLibCheck`, etc.).

If a real fix is genuinely out of scope, revert the upgrade for that package rather than committing a suppression. The lone exception is a genuine pre-existing usercode bug — see below.

## Common Issues

All versions of TypeScript may include updates to the DOM. These are not specifically documented anywhere. Use your best judgment to determine how to fix these, keeping in mind that you should not be making runtime-affecting changes unless absolutely justified.

## Usercode Bugs

Newer versions of TypeScript may sometimes find *unambiguous problems* in the user's code that were not caught by previous versions. Sometimes you will be able to easily determine the correct fix (i.e. what was intended). If you can't determine the correct fix, add a temporary `@ts-ignore` comment to suppress the error so you can continue with the upgrade process:

```ts
// @ts-ignore BUG: This is always a runtime error! Fix as appropriate depending on intended meaning
const p = "foo" in 42;
```

When you're done, remove the `@ts-ignore` part of the comment, but leave behind the explanation of why the code is wrong. Report all bugs you found in the summary.

This is the only acceptable use of `@ts-ignore` — for genuine pre-existing usercode bugs, **not** for silencing errors caused by the upgrade itself (see [Forbidden Fixes](#forbidden-fixes)).

## `@types` dependencies

You may need to update `@types` dependencies alongside the main TypeScript version. Check the `package.json` for any `@types/` entries and update them to the latest version compatible with the corresponding core dependency.
