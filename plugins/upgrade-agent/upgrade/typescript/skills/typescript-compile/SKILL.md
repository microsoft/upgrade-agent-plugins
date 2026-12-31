---
name: typescript-compile
jsts-upgrade:
  kind: capability
  mcp-tools:
    - typescript_compile_package
description: Type-check a JavaScript or TypeScript package with the TypeScript compiler through the JSTSUpgradeAssistant MCP server, and compare the errors against a pre-change baseline when a workflow is active. Use this to check whether a JavaScript or TypeScript project compiles, or when a Modernizer scenario delegates its compile check.
---

Compile a package with `typescript_compile_package`. This is a **check**: run it once before a change and again after it. The server decides which mode applies.

## Use when

- The user asks whether a JavaScript or TypeScript project compiles, or what its type errors are.
- Before and after a change to dependencies or source, to measure which errors the change introduced (a scenario's baseline and validation steps).

## Inputs

- `rootDirectory` — the repository root.
- `packageDirectory` — the directory containing the `package.json` to compile. In a monorepo, call once per package directory in scope.
- `sessionId` — optional. Pass the active session id, when one exists; it only guards against using a superseded session.

## Prerequisites

- Dependencies should be installed first (see the `typescript-install` skill).
- Inside a workflow, a post-upgrade comparison needs a compile baseline for the same package in that session. Without one, the result is absolute and marked `noBaseline: true`.

## Steps

1. If dependencies are not installed, use the `typescript-install` skill first.
2. Call `typescript_compile_package` for each package directory in scope.
3. Read the mode at the start of the result and act on it as described in "Modes" below.
4. Report the errors to the user, or hand the result back to the scenario step that asked for it.

## Modes

The result starts with `[mode: standalone|baseline|post-upgrade]`, followed by `; noBaseline: true` when a post-upgrade run has no baseline. You do not choose the mode.

- **`standalone`** — no active workflow. The result lists every current compile error. Report it; nothing is compared.
- **`baseline`** — a workflow is active and nothing has upgraded a dependency yet. The result is recorded as the pre-change baseline. Pre-existing errors are expected here; do not fix them unless the user asked. Calling it again before any upgrade replaces the baseline, including after setup changes such as adding a test runner.
- **`post-upgrade`** — the manifest or its lockfile differs from the baseline after an upgrade: the workflow ran a package upgrade or npm audit, or an already-declared dependency's version changed or was removed (for example by `ng update` or a manual `typescript` bump). The result reports only **new** errors compared with the baseline. Fix those, or revert the change that caused them. With `noBaseline: true`, the counts are absolute; say so when you report the result instead of claiming no regressions.

Framework migration changes manifests directly: once its source runtime baseline exists, manifest/lockfile changes produce `post-upgrade` without a package-upgrade or audit call. Its compile checks still compare against the source compile baseline.

**JavaScript-only projects (no `tsconfig.json`).** The tool runs an advisory `checkJs` pass using a temporary config that is never written to the repository. If no TypeScript compiler is installed, the tool uses a temporary one; the Dependabot scenario instead reports that `checkJs` was unavailable and leaves project dependencies unchanged. Post-upgrade runs report only new errors, with implicit-any noise filtered out. Treat these results as advisory: the project's own build, tests, and runtime validation are the deciding checks. When fixing errors, keep the code valid JavaScript (do not introduce TypeScript syntax).

## Evidence

The response lists the compile errors (only new ones in `post-upgrade` mode). When a workflow is active, each call also records a compile result for the package and mode in the session: baseline counts first, then post-upgrade counts and new errors. The workflow summary reports compile as ran, skipped, failed, or incomplete from those records. Standalone calls record nothing.

## Failure and skip reporting

- **`typescript_not_installed`** — the project has no TypeScript compiler. The response lists options for the user (temporary install, add to `devDependencies`, or skip). Ask the user, act on the answer, then call the tool again. If they choose to skip, report that compile was skipped and why.
- Report errors you cannot fix (in the workflow summary when a workflow is active, otherwise to the user); do not hide them. Do not weaken compiler options or add broad suppressions to make the result pass.
- If a workflow requires compile and you never ran it, the summary reports it as missing. Run it rather than explain the gap.
