# Breakdown Hints — Common

Hints that apply to any project flavor during .NET version upgrade tasks.
Always load this file when sizing a task.

Each hint is input to the generic **Task sizing** rule. **Supports** names the
criterion the hint can be evidence for once your own assessment confirms it; a
hint never splits a task on its own. **Recommendation** says where to cut if a
split is justified, what stays together, and the order inside a task.

---

### hint: multi-project-dependency-ordering
**Applies to task types**: TFM upgrade, multi-targeting, package migration
**Condition**: Task affects multiple projects with dependencies between them
**Detection**:
- Task scope includes 2+ projects
- Projects have inter-project references (dependency chain)
- Task involves TFM change, multi-targeting, or significant package updates
**Supports**: none. The number of projects and the dependency chain are not
reasons to split.
**Recommendation**: Work in dependency order inside the task (leaf → root), so
each project builds on the new TFM before its dependents are updated. In a
modern .NET → modern .NET upgrade, never split by dependency tier: a library
retargeted ahead of its consumers breaks them until a later sibling runs.

---

### hint: large-package-replacement-batch
**Applies to task types**: package migration, TFM upgrade
**Condition**: Task replaces incompatible packages that have no compatible
version for the target TFM
**Detection**:
- Assessment shows packages with no compatible version for the target TFM
- Whether each package has a migration skill or a known replacement mapping
**Supports**: "more distinct kinds of change than one focused effort can
reason about", when the replacements are each a different API migration rather
than version bumps. A missing mapping is research input, not evidence.
**Recommendation**: If a split is justified, cut by package group, each with
all of its consuming code. Load each package's migration skill
(`get_instructions(kind='skill', query='<package id>')`) before deciding.