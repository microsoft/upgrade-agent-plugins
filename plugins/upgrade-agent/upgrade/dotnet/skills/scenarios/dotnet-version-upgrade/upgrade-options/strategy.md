# Upgrade Strategy

**Category**: Strategy
**Plan impact**: Yes — `Strategy Interaction`, `What is NOT configurable`

**Applicable when**:
- Always — every upgrade needs a strategy

**Not applicable when**:
- Never — this option is always evaluated

This option determines how projects are ordered and grouped during the upgrade.
It appears **first** in the confirmation payload, before all other options.

## Options

- **All-at-Once** — Upgrade all projects simultaneously in a single atomic pass.
  Fastest approach, no multi-targeting overhead, but the solution may be
  temporarily broken until all projects are updated.

- **Bottom-Up** — Upgrade leaf-node libraries first, then work upward through
  the dependency graph tier by tier. Each tier is validated independently.
  Only applicable when crossing the .NET Framework → modern .NET boundary,
  where each layer has genuinely different upgrade mechanics.

- **Top-Down** — Upgrade entry-point applications first. Shared libraries stay
  on their current target (one is multi-targeted only when it must change while an
  old-target consumer remains), so the solution stays buildable throughout.
  Libraries move to the target in a second phase after all apps are upgraded.

## Default Logic

Evaluate in this order — **first match wins**:

### .NET Framework detected

| Condition | → Strategy | Rationale |
|-----------|-----------|-----------|
| Single project (1 total) | **All-at-Once** | No dependency graph to manage |
| Multiple projects (2+) | **Bottom-Up** (fixed — no alternatives shown) | Framework→Core boundary requires different upgrade mechanics per layer; tier-by-tier validation pays for itself |

> When Bottom-Up is fixed, show only one row in the values table with no
> alternative. The user cannot change this selection.

### All projects on `net6.0+`

| Condition | → Strategy | Rationale |
|-----------|-----------|-----------|
| The user asked for incremental landing: CI must stay green, separate PRs, specific apps first (security, perf, deployment deadline), or several teams working in the repo | **Top-Down** | Each application lands on its own while the rest keeps shipping |
| Several entry-point applications that build or deploy separately (separate pipelines, solutions or release cadences) | **Top-Down** (recommended; All-at-Once as the alternative) | The upgrade likely has to land app by app |
| Otherwise | **All-at-Once** | The upgrade lands as one change; task sizing handles its size |

Project count, dependency depth and the number of high-risk APIs do not choose the
strategy: they are the size of the work, which task sizing handles at any scale. The
strategy only decides whether the result lands as one change or app by app.

> **Why not Bottom-Up for modern-to-modern?** Bottom-Up's core value is between-tier
> validation: after upgrading Tier 1, verify Tier 2+ still builds on the old
> framework. When upgrading between modern versions (e.g., `net6.0` to a newer
> TFM), a Tier 1 library on the new TFM cannot be consumed by Tier 2 projects
> still on the old TFM — the solution is broken until all tiers complete.
> This eliminates the incremental safety benefit.

### Ambiguous signals

If it is unclear whether the result must land incrementally, select **All-at-Once**
and present **Top-Down** as the alternative in the values table so the user can
override.

## Strategy Interaction

- **Project Approach = Side-by-side** → injects scaffold/migrate tasks into
  whichever strategy is selected (modifier, not a strategy change)
- **Bottom-Up** is only available when .NET Framework projects are detected —
  do not show it as an alternative for modern-to-modern solutions

## What is NOT configurable

- Bottom-Up for .NET Framework 2+ project solutions is fixed — cannot be overridden
- The strategy modifiers (side-by-side web migration, pilot approach, group segmentation)
  are not part of this option — they're handled by other options or planning rules

**Stored as**: `Upgrade Options > Strategy > Upgrade Strategy`
