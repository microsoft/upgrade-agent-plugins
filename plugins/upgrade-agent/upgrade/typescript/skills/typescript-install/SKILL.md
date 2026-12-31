---
name: typescript-install
jsts-upgrade:
  kind: capability
  mcp-tools:
    - typescript_install_dependencies
description: Install a JavaScript or TypeScript project's npm dependencies with the project's own package manager (npm, yarn, or pnpm) through the JSTSUpgradeAssistant MCP server. Use this when a JavaScript or TypeScript project needs its dependencies installed or its lockfile restored, or when a Modernizer scenario delegates its install step.
---

Install dependencies with `typescript_install_dependencies`. The tool detects the package manager from the lockfile or the `packageManager` field and keeps the project's registry configuration.

## Use when

- The user asks to install or restore a JavaScript or TypeScript project's dependencies.
- Before compiling, building, or validating a project, so the results reflect the lockfile. Run it even when `node_modules` already exists; an existing tree may not match the lockfile.
- After you edit `package.json` to add or change a dependency and need the lockfile and `node_modules` to match.
- After you revert a failed package upgrade and need to restore the lockfile.

## Inputs

- `rootDirectory` — the repository root.
- `packageDirectory` — the directory containing the `package.json` to install. In a monorepo, call once per package directory in scope.
- `sessionId` — optional. Pass the active session id, when one exists; it only guards against using a superseded session.

## Prerequisites

None. Install is not a check, so it never records a baseline or a post-upgrade result.

## Steps

1. Choose the package directories to install: the one the user named, or each package directory the current task covers.
2. Call `typescript_install_dependencies` for each directory, one at a time. The tool picks the package manager from the lockfile or `packageManager` field, which avoids installing with the wrong one and rewriting the lockfile. When a workflow is active, install through this tool rather than the package manager directly: the workflow summary counts only installs made through it, and a scenario may forbid direct installs (dependency upgrade does).
3. Report whether each install succeeded. On failure, follow "Failure and skip reporting" below.

## Evidence

The call is recorded against the active workflow session, when one exists. The response reports whether the install succeeded and includes the package manager's error output when it did not.

## Failure and skip reporting

- If the install fails or hangs because of a package-manager or toolchain problem (missing or wrong-versioned `npm`/`yarn`/`pnpm`/`corepack`, lockfile or integrity mismatch), stop and report the blocker (in the workflow summary when a workflow is active, otherwise to the user). Repairing the toolchain (`corepack enable`/`corepack prepare`, `nvm install`, `volta install`, `asdf install`, `npm i -g <package-manager>`) changes machine-wide state:
  - When a workflow is active, do not do it. A scenario may grant a narrower, explicit exception (for example, Angular guidance); follow only what it states.
  - Otherwise, suggest the repair and run it only if the user approves.
- **Authentication failures:** use the repository's documented login or credential helper, if it has one, and retry. Get the user's approval before installing a global helper or changing user-level configuration. Never print or paste credentials, and never replace the configured registry. If there is no supported flow, report the blocker.
- Never remove a declared dependency to make an install succeed.
