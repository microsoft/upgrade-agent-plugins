# Unsupported API Handling

**Category**: Compatibility
**Plan impact**: Yes — `What is NOT configurable`

**Applicable when**:
- Any BCL or framework API is flagged as removed or changed in the target TFM
  (binary or source incompatible)
- This covers .NET platform API changes, NOT package-sourced types (those are
  covered by the Unsupported Packages option)

**Not applicable when**:
- No API-level breaking changes identified
- Modern-to-modern upgrade (e.g., net8.0 → net10.0) with no flagged API changes —
  these upgrades rarely have breaking API changes

## What is NOT configurable

- **Simple replacements**: When a known replacement API exists and the change is
  mechanical (rename, namespace move, signature change), it is applied directly —
  not stubbed, not deferred, regardless of which option is selected
- **Multi-targeted projects**: `#if` directives are added mechanically where the old
  and new TFM need different API calls — this is not a preference, it is how
  multi-targeting works

## The choice — what to do when an API replacement is complex

A replacement is "complex" when it requires research, touches many files, has
behavioral differences, or needs architectural decisions (e.g., replacing
`AppDomain` usage, `Remoting` APIs, `CodeDom` compilation).

**Default logic**:
- Recommend **Fix Inline**. Stubs are never the default: select **Defer Complex Changes**
  only on the user's own request. Many (>5) complex API changes across projects, some in a
  depended-on project under Bottom-up, is a reason to mention it as the alternative, not to
  recommend it.

**Options**:
- **Fix Inline** *(default)* — resolve every API change in the same task, including
  complex ones. May take longer per task but leaves no deferred work. No stubs to
  clean up later.
- **Defer Complex Changes** *(only on the user's request)* — apply simple replacements inline. For complex changes,
  generate a minimal compilable stub, marked with the canonical `// STUB:api` form, to
  keep the project building; the task that creates stubs registers one follow-up
  subtask for all of them. See `execution.md`
  Stub Marker Format for the marker's exact shape, and Decomposition Rules for the
  stub resolution task structure.

**Stored as**: `Upgrade Options > Compatibility > Unsupported API Handling`

**Affects**: Whether complex API changes are resolved immediately or deferred to one
stub follow-up subtask per stub-creating task.
