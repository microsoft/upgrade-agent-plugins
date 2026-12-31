---
name: typescript-build
jsts-upgrade:
  kind: capability
  mcp-tools:
    - typescript_build_package
description: Run a JavaScript or TypeScript package's own build script with its package manager through the JSTSUpgradeAssistant MCP server, and compare the result against a pre-change baseline when a workflow is active. Use this to check that a JavaScript or TypeScript project's bundler build still works, or when a Modernizer scenario delegates its build check.
---

Run the package's `build` script with `typescript_build_package`. This is a **check**: run it once before a change and again after it. The server decides which mode applies.

## Use when

- The user asks whether a JavaScript or TypeScript project's build (for example its bundler) still works.
- Before and after a change to bundlers or build tools, to catch build breaks the compiler misses. In a workflow, run it only when the planned capabilities include `typescript-build` **and** a dependency group being changed has `containsBundlers: true` (webpack, vite, esbuild, rollup, tsup, and similar). The `--validate-bundler-changes` flag adds `typescript-build` to the dependency-upgrade and compiler-upgrade scenarios; the start tool and scan return the expanded list.

`typescript_build_package` is available only when the server runs with `--validate-bundler-changes`. If the tool is not available, tell the user build checks are not enabled; in a workflow, skip the build check.

## Inputs

- `rootDirectory` — the repository root.
- `packageDirectory` — the directory containing the `package.json` whose `build` script should run.
- `sessionId` — optional. Pass the active session id, when one exists; it only guards against using a superseded session.

## Prerequisites

- Dependencies should be installed first (see the `typescript-install` skill).
- Inside a workflow, a post-upgrade comparison needs a build baseline for the same package in that session. Without one, the result is absolute and marked `noBaseline: true`.

## Steps

1. If dependencies are not installed, use the `typescript-install` skill first.
2. Call `typescript_build_package` for the package directory.
3. Read the mode at the start of the result and act on it as described in "Modes" below.
4. Report whether the build passed, or hand the result back to the scenario step that asked for it.

## Modes

The result starts with `[mode: standalone|baseline|post-upgrade]`, followed by `; noBaseline: true` when a post-upgrade run has no baseline. You do not choose the mode.

- **`standalone`** — no active workflow. Report whether the build passed.
- **`baseline`** — a workflow is active and nothing has upgraded a dependency yet. Run it before the first change so later runs have something to compare against.
- **`post-upgrade`** — the manifest or its lockfile differs from the baseline after an upgrade: the workflow ran a package upgrade or npm audit, or an already-declared dependency's version changed or was removed (for example by `ng update` or a manual `typescript` bump). Run it after each change that touches a bundler or build tool (in the dependency-upgrade scenario, each dependency group with `containsBundlers: true`), before the next change. A failure that the baseline did not have means the change broke the build; fix it before continuing.

## Evidence

The response reports whether the build passed, failed, or was skipped. When a workflow is active, each call also records a build result for the package and mode in the session. The workflow summary reports build as ran, skipped, failed, or incomplete from those records. Standalone calls record nothing.

## Failure and skip reporting

- **No `build` script** — the tool reports the build as skipped. Report that; do not add a build script.
- Report a build failure you cannot fix (in the workflow summary when a workflow is active, otherwise to the user). If a change you made caused it, revert that change rather than leaving the build broken.
