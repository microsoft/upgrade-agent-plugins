---
name: typescript-framework-guidance
jsts-upgrade:
  kind: capability
  mcp-tools: []
description: Reference library of static migration knowledge, breaking changes, and codemods for JavaScript/TypeScript frameworks, libraries, and TypeScript compiler major-version transitions.
---

Look up static migration knowledge when moving a package or the TypeScript compiler from version A to version B: what broke, which codemods exist, and how to fix version-specific build, type, test, or runtime regressions.

## Inputs

- The package(s) or compiler being upgraded and their source → target major versions.
- When called from a dependency scan (`typescript_scan_dependencies`), the `applicableGuidance` entries returned for the project (each `file` is relative to this skill directory, e.g. `angular.md`, `react.md`, `react/19.md`, `radix.md`), or the specific compile, test, or runtime errors encountered after a version bump.

## How to run it

This capability is **reference-only** — it defines no workflow steps and makes no MCP tool calls. Read only the reference files that match the packages and version transitions in scope:

### Framework and library guidance

- **Angular (`@angular/*`, `@angular-devkit/*`):** [angular.md](./angular.md)
- **React (`react`, `react-dom`, `@types/react`, `@types/react-dom`):**
  - [react.md](./react.md) — shared React upgrade rules, codemod execution, companion libraries, and cross-version patterns
  - [react/17.md](./react/17.md) — React 16 → 17 migration reference
  - [react/18.md](./react/18.md) — React 17 → 18 migration reference
  - [react/19.md](./react/19.md) — React 18 → 19 migration reference
- **Material UI (`@material-ui/*`, `@mui/*`):** [mui.md](./mui.md)
- **Radix UI (`radix-ui`, `@radix-ui/*`):** [radix.md](./radix.md)
- **TanStack (`react-query`, `@tanstack/*`, `react-table`):** [tanstack.md](./tanstack.md)
- **i18next (`i18next`, `react-i18next`):** [i18next.md](./i18next.md)
- **Karma / Jasmine (`karma`, `karma-*`, `jasmine`, `jasmine-core`):** [karma-jasmine.md](./karma-jasmine.md)
- **React Hook Form (`react-hook-form`, `@hookform/resolvers`):** [react-hook-form.md](./react-hook-form.md)

### TypeScript compiler major-version guidance

- **TypeScript 4.x → 5.x:** [4to5.md](./4to5.md)
- **TypeScript 5.x → 6.x:** [5to6.md](./5to6.md)
- **TypeScript 6.x → 7.x:** [6to7.md](./6to7.md)
- **Diagnostic-specific compiler errors:** [diagnostic-migration.md](./diagnostic-migration.md) — type-safe config and source repairs; use only recipes matching the reported error and established runtime contract.

## Outputs

- Applicable codemod commands, API migration patterns, companion-package alignment rules, and targeted fixes for the version transition in scope.

## Boundaries

- Does **not** orchestrate an upgrade workflow, mutate files directly, or invoke MCP tools.
- Callers (`typescript-dependencies-upgrade`, `typescript-compiler-upgrade`, `jsts-framework-migration`, or `jsts-dependabot-validator`) own workflow sequencing, package installation, source edits, and validation.
