# Planning Rules — Modern .NET Upgrade

Rules for generating top-level tasks when all projects are already on modern
.NET (net5.0+). These are simpler than Framework migration rules since no
SDK-style conversion, multi-targeting, or System.Web migration is needed.

---

## Task structure

Modern-to-modern upgrades (e.g., net6→net10, net8→net10) are typically
straightforward TFM bumps with package updates and minor API fixes. The plan
structure is usually:

1. **Prerequisites** — SDK verification, global.json update
2. **Upgrade projects** — update TFMs, bump packages, fix any breaking API changes

When the prerequisites are trivial (e.g. only a `global.json` update), merge them into the
upgrade task.

## When to split the upgrade task

Apply the generic **Task sizing** rule. The number of projects or packages is not a reason.

- **Risk**: isolate projects with confirmed high-impact runtime risks from lower-risk ones
  only when isolating them is worth a separate task.
  Behavioral notices alone do not justify a split.
- **Distinct kinds of change**: package replacements that each need their own API migration
  can be split by package group, each with all of its consuming code. Version bumps cannot.
- **Never** split by dependency tier, or separate the TFM change, package updates and code
  fixes: those intermediate states do not build and are not coherent PRs.

## What NOT to generate

- No SDK-style conversion tasks (projects are already SDK-style)
- No multi-targeting tasks (no Framework ↔ modern coexistence needed)
- No scaffold/migrate tasks (no System.Web migration)
- No upgrade options evaluation (classified as Simple in Step 1.5 — skipped)
