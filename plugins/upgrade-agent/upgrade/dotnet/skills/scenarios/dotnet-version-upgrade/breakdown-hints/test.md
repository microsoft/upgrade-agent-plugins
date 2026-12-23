# Breakdown Hints — Test

Hints for tasks that involve test projects or modify projects with test dependents.
Load this file when test projects are in scope or when modified projects have
test projects referencing them. See `common.md` for how hints are used.

---

### hint: test-project-lifecycle
**Applies to task types**: any task that moves code between projects or modifies
project references
**Condition**: Test projects exist that reference projects being modified in
the current task
**Detection**:
- Find test projects (xUnit, NUnit, MSTest references or `<IsTestProject>true</IsTestProject>`)
- Check if they reference any project being modified in current task scope
**Supports**: none. Tests share files and verification with the code they cover.
**Recommendation**: Update test references and tests in the same task as the
code they cover, never deferred to a later one. Do not leave test projects in
a broken state between tasks.

---

### hint: test-framework-upgrade
**Applies to task types**: TFM upgrade, multi-targeting
**Condition**: Test project targets a framework that doesn't support the test
framework version in use
**Detection**:
- Test project references old test framework packages (e.g., MSTest V1,
  old xUnit/NUnit versions)
- Test runner adapter packages need upgrading for the new TFM
**Supports**: none. This is mechanical work on the same project.
**Recommendation**: Upgrade the test framework packages alongside or before the
TFM change, in the project's own task.