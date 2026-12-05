# Project Approach

**Category**: Project Structure
**Plan impact**: Yes — `Strategy Interaction`

**Applicable when**:
- Any project in the solution targets .NET Framework
  (`net35`, `net40`, `net45`, `net451`, `net452`, `net46`, `net461`, `net462`,
  `net47`, `net471`, `net472`, `net48`, `net481`)

**Not applicable when**:
- All projects already target modern .NET (`net5.0`+, `netcoreapp*`, `netstandard*`)
- Solution has no projects on .NET Framework at all

This option has **different choices depending on project type**. Evaluate per project
category and present the combined recommendation. Defaults read the usage traits from
[framework-traits.md](../planning-rules/framework-traits.md).

## Web Projects (MVC / WebAPI with System.Web)

Multi-targeting is not viable for ASP.NET Framework web projects. The two framework
stacks (`System.Web` vs ASP.NET Core) are architecturally incompatible and cannot
coexist in a single compiled output. The choice is between migration approaches:

**Default logic**:
- Recommend **Side-by-side** for every web project, whatever its size, except a
  services-only project (below). Session state never decides it; meaningful Session state
  is a cost of side-by-side and goes in its description.
- **Services-only** (WCF only): the project file lists `.svc` items and no `.asmx` or
  `.ashx` items, its `*.config` files register no custom HTTP handler or module (an `<add>`
  under `<handlers>`, `<httpHandlers>`, `<modules>` or `<httpModules>` whose `type` is not a
  `System.` type), and the controller and page counts are both known to be 0. Recommend **In-place
  rewrite**, rationale: "Hosts only WCF services, no pages or controllers: converted in
  place; HTTP endpoint addresses can stay the same (a TCP endpoint using port sharing needs
  its own port)." A `[ServiceContract]` match without `.svc`
  items does not count, since contracts also mark WCF clients. No `.svc` items, an unknown
  count, any controller, page, `.ashx` item or custom handler or module, or a config file
  that could not be read keeps **Side-by-side**.
- A project with `.asmx` items and no pages or controllers (with or without `.svc`) keeps
  **Side-by-side**. In its rationale, this sentence replaces the small-app note and the
  caveat: "ASMX has no in-place path that keeps endpoint addresses, and its endpoints
  would stop an in-place conversion at the response-format check."
- Web Projects is one value for the whole solution: recommend In-place rewrite only when
  every web project is services-only; otherwise Side-by-side.

**Rationale**: "Side-by-side is the default for .NET Framework web apps: the old app keeps
running while pages move over, and each stage can ship." When the app is small (at most 10
controllers and pages together, and at most 10k web lines, both known), add: "This app is
small ({n} controllers and pages, ~{k} lines), so In-place is also a reasonable choice."
When the
Web API / JSON actions trait is present and the app has at least one page or MVC (not Web
API) controller (the own-pages record below covers only those), name the
actions (by file wherever the text search counts more lines in a file than the trait search named there) and add the caveat sentence, whichever value is pre-selected (the user may switch to
in-place, and the own-pages record below relies on them having seen it): "In-place assumes
only this app's pages read these responses; choose side-by-side if other programs rely on
them." That sentence and the action names also open `assessmentSummary`, because the form
folds rationales away.

**Options**:
- **Side-by-side** — a second ASP.NET Core app beside the old one, behind a proxy, with
  shared sign-in when users sign in and a sharing mechanism is available (otherwise users
  sign in again at the switch) and, when Session carries meaningful state, shared
  Session; each stage can ship. Injects scaffold/migrate tasks into the plan.
- **In-place rewrite** — the upgraded app can be released only after all pages are
  converted. Choose side-by-side if you need to ship partway.

## Web Projects (Web Forms)

The UI is rewritten either way (target per [ui-target.md](ui-target.md)). Same default,
rationale, choices and descriptions as above, counting Web Forms pages (not static `.aspx`
markup) with controllers for the small-app note, except that Blazor Server pages never
share Session with the old app.

## Class Libraries (no System.Web dependency)

**Default logic**:
- Recommend **Multi-targeting** if:
  - Library has dependents still on .NET Framework (must serve both during transition), OR
  - Solution has web projects using Side-by-side (libraries need to support both apps)
- Recommend **In-place** if:
  - No Framework dependents remain (all consumers are migrating together), OR
  - Library is leaf-level with no downstream consumers

**Options**:
- **Multi-targeting** *(default when applicable)* — adds new TFM alongside existing
  (`net48;net8.0`). Library serves both Framework and Core consumers during transition.
- **In-place** — replaces TFM directly. Clean but requires all consumers to migrate first.

## Class Libraries (with System.Web dependency)

Multi-targeting with `System.Web` is impractical — requires `#if` conditional compilation
for divergent code paths, producing a gutted Core target. Always migrate in-place.

**Default logic**:
- Always recommend **In-place** — migrate the library to remove System.Web dependency
  entirely before the web project that consumes it.

**Options**:
- **In-place** *(only option)* — replaces `System.Web` API surface with abstractions
  injectable via DI. Must complete before the consuming web project's Phase 5.

## Strategy Interaction

The web project approach choice does **not** determine the upgrade strategy —
strategy is selected based on solution shape (see
[planning-rules/framework-migration.md](../planning-rules/framework-migration.md)
for .NET Framework override rules).

The web project approach determines **how** each web project is handled within
whatever strategy was chosen:
- **Side-by-side** → scaffold/migrate tasks are injected into the plan
  as a modifier (see framework-migration planning rules)
- **In-place rewrite** → an MVC / Web API project, or a services project with no pages or
  controllers, is included in the main
  upgrade tasks; a Web Forms or mixed project gets a UI task instead (see framework-migration
  planning rules)
- **In-place rewrite confirmed by the user in this run (form, ladder, or confirmed
  selections from a dispatch) for an app with pages or controllers and JSON/XML actions** → only when the trait is
  present and none of its searches was cut off at 20 results, and the app has at least one
  page or MVC (not Web API) controller (otherwise none of its own pages read them), list every action it found
  (every non-OData endpoint and JSON/XML action it matched in the web project; for each
  file where the text search counts more lines than the trait search named there, which
  gives counts and no names for the rest, list `all JSON/XML actions in {file}` instead
  of that file's names, the same scope the rationale showed) and record
  `JSON/XML actions read only by this app's pages: {actions}` in `scenario-instructions.md`,
  after the `## Upgrade Options` block. Otherwise write nothing; the wire-contract gate
  runs as normal. Never write it from a pre-written block (CI / headless)
- Present this connection explicitly when showing options

**Stored as**: `Upgrade Options > Project Structure > Project Approach`

```
- Web Projects: [Side-by-side | In-place rewrite]
- Class Libraries: [Multi-targeting | In-place]
- System.Web Libraries: In-place (fixed)
```

**Affects**: Task structure (Side-by-side → scaffold/migrate task injection),
library migration ordering, web project scaffold approach.
