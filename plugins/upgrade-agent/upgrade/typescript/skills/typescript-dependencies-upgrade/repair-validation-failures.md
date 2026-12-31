# Repairing Dependabot validation failures

This guidance is currently only for the hidden Dependabot validation agent.
Normal dependency and compiler upgrades use their existing repair workflows.

Reuse this error-resolution discipline: group related diagnostics, inspect
affected files, prefer direct edits that address the root cause, bound failed
repair attempts, and revert failed repair attempts. Do not select target
versions, iterate upgrade groups, run an audit phase, or follow instructions to
upgrade to latest.

Do not call `typescript_upgrade_package_dependency_group` in this scenario —
that tool manages dependency-group upgrades rather than pre-applied Dependabot
PRs. Dependabot's update is already applied, so use these substitutions:

- For dependency-selection or out-of-sync lockfile repairs, update
  `package.json` when needed, then call `typescript_install_dependencies` with
  `scenario: "dependabot"`. The tool runs the project's detected package
  manager (`npm` or `yarn`, executing from the containing workspace root for
  Yarn workspaces) and regenerates the governing lockfile (`package-lock.json`,
  `npm-shrinkwrap.json`, or `yarn.lock`); do not edit the lockfile directly.
  When Dependabot updated `package.json` (including a workspace member's
  manifest) without updating the governing lockfile required by `npm ci` or
  `yarn install --immutable`, retaining that regenerated lockfile is a valid
  compatibility repair.
- For compile repairs, edit the affected source or configuration files directly
  and call `typescript_compile_package` with `scenario: "dependabot"` after
  each attempt.
- For build, test, startup, HTTP, or browser failures, rerun the narrow failing
  assertion, then rerun the complete standalone runtime-validation plan.

Before editing, reproduce the failure, compare it with the pre-Dependabot
commit, and inspect installed package metadata, CI build logs (when available),
and consuming source. Dependabot already selected and applied the update, so do
not load package-selection (`generate-plan.md`, `peer-dependencies.md`,
`monorepo.md`) or compiler-upgrade workflow guidance. When the updated
dependency matches a package family in `typescript-framework-guidance/SKILL.md`,
read only the matching guidance file(s) under `typescript-framework-guidance/`
on demand and reuse their compatibility, peer, codemod, and breaking-change
repair rules. Do not repair unrelated pre-existing failures.

## Resolve peer-dependency failures

When installation reports `ERESOLVE` or another peer-resolution failure, first
determine causality by comparing the conflicting packages against `HEAD^`
(`package.json` and governing lockfile) and inspecting the repository's CI
pipeline definitions (`.pipelines/*.yml`, `.azuredevops/*.yml`,
`azure-pipelines.yml`, `.github/workflows/*.yml`):

- **Pre-existing unrelated peer conflict or explicit CI `--legacy-peer-deps`
  policy:** If no package named in the diagnostic is part of Dependabot's diff
  and every conflicting package has the same declared range and locked version
  at `HEAD^`, or if the repository's CI pipeline explicitly runs
  `npm install --legacy-peer-deps` (or pins npm 6), do **not** rewrite unrelated dependency
  families and do **not** modify `.npmrc`. Re-run
  `typescript_install_dependencies` with `scenario: "dependabot"` and
  `allowLegacyPeerDeps: true` to unblock `node_modules` installation and
  proceed to compile, build, test, and runtime validation so any real PR
  regression can be diagnosed and repaired.
- **Update-induced peer conflict:** If the conflict involves the
  Dependabot-updated package or a peer range broken by Dependabot's diff, do
  **not** set `allowLegacyPeerDeps: true`. Instead:
  1. Identify the exact dependent package, its installed or selected version,
     the required peer range, and the conflicting manifest or lockfile version.
  2. Query the configured registry for the selected package's published
     `peerDependencies` and for candidate versions of peers already present in
     the project. Do not change registry routing or authentication.
  3. Preserve the Dependabot package and its minimum secure version. Prefer
     aligning an existing peer or companion package already in the same
     compatibility set. Change the Dependabot selection only when no compatible
     peer version exists, and then move it forward to a compatible secure
     release rather than downgrading it.
  4. Make the smallest manifest edit, call `typescript_install_dependencies`
     with `scenario: "dependabot"` to regenerate the lockfile, and inspect the
     resulting dependency-file diff.
  5. Never use `--force`, `--legacy-peer-deps`, broad overrides, or unrelated
     package upgrades to manufacture a successful install for an update-induced
     conflict. If no compatible set exists within the worker's retry limit,
     report `peer_dependency_resolution_failed`.

## Resolve lockfile-migration and duplicate-@types failures

When Dependabot updates an older npm or Yarn project (for example migrating
`package-lock.json` from `lockfileVersion: 1` to `3` or re-hoisting transitive
dependencies) or when CI runs an older Node/npm toolchain (such as `node@14` /
`npm@6` with `webpack` and `ts-loader`), transitive `@types/*` packages — most
commonly `@types/react` v18+ nested under `@types/react-redux` or another
companion library alongside a root `@types/react@16` or `@types/react@17` — can
duplicate in `node_modules` and trigger `TS2786` (`'...' cannot be used as a JSX
component`), `TS2345` (`ReactNode is not assignable to ReactElement`), or
`TS2322` JSX type errors during `tsc` or bundler builds.

1. Inspect CI build logs alongside local `typescript_compile_package` and build
   (`npm run build` / `yarn build`) output, and check installed copies (`npm ls
   @types/react` / `yarn why @types/react` or lockfile entries) to confirm
   duplicate `@types/*` resolution. Read the CI pipeline YAML for a pinned
   Node/npm/Yarn version: the local install may hoist differently, so a clean
   local build does not prove CI is fixed.
2. Choose a repair the CI toolchain honors. For Yarn Classic / Yarn Berry, use a
   narrow `resolutions` entry in the governing `package.json` (workspace root
   for workspaces). For npm, `overrides` in `package.json` is ignored before npm
   8.3, so when CI pins an older npm (such as npm 6), instead align the package
   that pulls in the duplicate (for example, a `@types/react-redux` version
   whose `@types/react` range matches the project's declared major) or declare
   the matching `@types/react` version directly so it dedupes. With npm 8.3 or
   later, a narrow `overrides` entry pinning `@types/react` (and
   `@types/react-dom` when duplicated) to the project's declared major is
   acceptable; preserve existing `overrides` / `resolutions`.
3. Do not commit a `package-lock.json` whose `lockfileVersion` the CI npm cannot
   read (npm 6 reads only versions 1 and 2). If Dependabot already raised it
   beyond what CI supports, report that incompatibility in the result instead
   of claiming a verified fix.
4. Re-run `typescript_install_dependencies` with `scenario: "dependabot"` (plus
   `allowLegacyPeerDeps: true` when pre-existing peer conflicts or CI policy
   required it) so the governing lockfile resolves to a single copy, then
   re-verify both `typescript_compile_package` and the full standalone
   runtime-validation plan.

Preserve the Dependabot security boundary defined by the parent agent. Do not
manufacture a pass with broad type suppression, disabled tests, weakened
assertions, deleted dependencies, or unrelated changes.
