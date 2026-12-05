# Package Family Versions

**Category**: Compatibility
**Plan impact**: Yes — `What is NOT configurable`

**Applicable when**:
- `assessment.md` reports **Held package versions**: a package family, such as Entity Framework
  Core, is suggested below the major version the target framework uses, because a package that
  depends on it has no release for that version

**Not applicable when**:
- The assessment reports no held package versions

## What is NOT configurable

- The family, the packages that depend on it, and the packages that follow it move as one set, on
  one major version. NU1608 on any of them is a failure, not a warning to accept.
- Carry the held major's support status from the assessment into the confirmed value, in `plan.md`
  and the compact block.

## The choice

**Default logic**:
- Recommend **Keep every package** always: it replaces, removes and suppresses nothing.
- Select **Move to the latest major** only on the user's own request. Replacing a package with
  another vendor's package is their decision.

**Options**:
- **Keep every package** *(default)* — use the assessment's suggested versions: the family stays
  on the highest major version every package supports, even when that version is out of support.
- **Move to the latest major** — move the family to the version the target framework uses and
  replace each blocking package with another vendor's package that supports it. The replacement
  needs research and can change runtime behavior.

**Stored as**: `Upgrade Options > Compatibility > Package Family Versions`

**Affects**: Package versions for the family and the packages that depend on it; replacement
research tasks when **Move to the latest major** is selected.
