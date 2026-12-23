# Planning Rules — .NET Framework Migration

Rules for generating top-level tasks when any project targets .NET Framework.
These supplement the common planning rules and the chosen strategy's task template.

---

## Strategy override for .NET Framework solutions

When any project targets .NET Framework, strategy selection is constrained:

| Solution shape | → Strategy |
|---------------|-----------|
| Single project (1 project total) | All-at-Once |
| Multiple projects (2+) | Bottom-Up — **non-negotiable** |

These rules override the general decision matrix in the planning stage.
Top-Down is not applicable to .NET Framework solutions (multi-targeting
across Framework and modern .NET is too fragile for libraries).

---

## SDK-style conversion

- Generate as a **separate** task from TFM upgrade — never merge these
- Condition: assessment found non-SDK-style csproj files in projects that need
  conversion (check SDK Style indicator per project)
- SDK conversion = structural change, stays on current TFM
- TFM upgrade = API surface change, new compilation errors
- These have different failure modes and must not be conflated
- Do NOT generate if all projects are already SDK-style

> **Side-by-side web projects are EXCLUDED from SDK-style conversion.**
> When Project Approach = Side-by-side for a web project, that project keeps
> its old-style csproj throughout migration. The new Core project created during
> scaffold is already SDK-style. Count only non-web projects when writing the
> task scope (e.g., "Convert 3 projects" not "Convert all 4 projects").
> In-place Web Forms projects are excluded from this task and the TFM upgrade task the
> same way, as is any project with Web Forms pages (as defined in
> [framework-traits.md](framework-traits.md); static markup and MVC views are not pages); their
> "convert the Web Forms UI" task
> builds the new UI.

## TFM upgrade (all project types)

- Generate as a **separate** task AFTER SDK-style conversion
- This task covers ALL projects that need TFM changes — not just libraries:
  - **Libraries** that serve both old and new consumers → add multi-targeting
  - **Libraries** with no old consumers remaining → in-place TFM change
  - **Console apps / Worker services** → in-place TFM change
  - **Test projects** → TFM update to match the projects they test
  - **Other non-web projects** → in-place TFM change
- The approach per project (multi-targeting vs in-place) is determined by the
  Project Approach upgrade option and the dependency graph — not by the plan.
  The task description should say "upgrade all project TFMs" and let the
  executor determine the right approach per project at execution time.
- Processing order (dependency-based) is an **execution concern**, not a planning
  concern. The plan has one task; the executor works in dependency order inside it
  and splits only under the generic **Task sizing** rule — the number of projects
  is not a reason to split.

> **Side-by-side web projects are EXCLUDED from the TFM upgrade task.**
> They get their own scaffold/migrate tasks (see below).
> Count only non-web projects when writing the task scope.

## packages.config migration

- Projects with `packages.config` must be converted to `PackageReference`
  as part of SDK-style conversion — this is handled by the conversion tooling
- Do NOT generate a separate task for this — it's part of the SDK-style
  conversion task

## Wire-contract pin

Two pins, each keyed on its own usage trait ([framework-traits.md](framework-traits.md)).
Other HTML-only apps get neither. An HTTP host with no traits established (e.g. a self-hosted
Web API console app) counts as unknown for the JSON/XML trait; its OData trait is still decided
by its package and assembly references and serving types (`DataService<T>`), and is unknown
when those cannot be read.

- **OData.** When the OData trait is present or unknown, add `#skill:migrating-webapi-odata`
  to each Framework-to-Core task that converts or retargets the HTTP host serving it, or moves
  its OData endpoints, response models/serializers, OData dependencies, or their traffic.
  Require its compatibility gate before changes; carry STOP results as preservation work
  rather than automatic v4 conversion.
- **JSON/XML response shape.** When the Web API / JSON actions trait is present or unknown in
  an MVC, Web API or Web Forms host (page methods, `.ashx` JSON handlers), add
  `#skill:migrating-mvc-content-negotiation` to each Framework-to-Core task that converts or
  retargets the HTTP host serving them (including SDK conversion), or moves those endpoints,
  and to tasks that change their serializers, formatters, JSON/XML action
  results, or response models' serialization attributes. Do the same when repository artifacts or the user's own words name
  a response shape, endpoint, or protocol to preserve (e.g. a CSV export); record that as the
  task's preservation obligation. General wording such as "keep existing behavior" is not such
  a request. Its naming inventory and response baseline run before retargeting. Unknown
  external consumers do not block this work: the shape is kept and verified against the
  baseline. A WCF-only service project (`.svc` items, or a self-hosted `ServiceHost` /
  `WebServiceHost`, and no MVC, Web API or Web Forms endpoints) takes neither pin; it follows
  its own service skill. In a mixed project, the WCF services follow that skill and the other
  endpoints keep their pins. An ASMX SOAP service has no Core
  equivalent and stays on the Framework host (Side-by-side default); it takes neither pin.
  A WCF Data Services `DataService<T>` is OData, not WCF: it takes the OData pin.

## Web project approach

- Web projects on .NET Framework have specific migration approaches (side-by-side
  vs in-place) determined by the Project Approach upgrade option
- In-place MVC / Web API projects without Web Forms pages, and services projects
  (`.svc` / `.asmx` items, no pages or controllers), are included in the main upgrade
  tasks; static `.aspx` markup alone does not make a Web Forms project
- In-place Web Forms pages cannot be retargeted: add a separate "convert the Web Forms
  UI" task after the SDK-style and TFM tasks (first when there are none), broken into page
  subtasks at execution and pinned per [UI Target](../upgrade-options/ui-target.md) (its
  skill for Blazor Server, restated on every page subtask; another target has no pin). The
  task builds the UI in a new ASP.NET Core project, adds it to the solution, and never
  converts the Web Forms project. No proxy and no second live host; the
  old project stays, and its removal is a post-upgrade step as with side-by-side
- Side-by-side web projects get scaffold/migrate task pairs —
  see next section
- Project-type skill by web stack: MVC / Web API work uses `migrating-aspnet-framework-to-core`;
  Web Forms pages use the UI Target skill (Blazor Server only; another target has none)
- In-place mixed project (MVC / Web API and Web Forms pages): handled like a Web Forms
  project. The new ASP.NET Core project also takes its controllers, in a separate task
  pinned to `migrating-aspnet-framework-to-core` after the Web Forms UI task. Its description
  names that Core project as the existing target: no project conversion or new host, and the
  Web Forms project is not modified
- In-place Web Forms or mixed project with non-page endpoints (`.svc`, `.asmx`, `.ashx`
  handlers, or HTTP modules/handlers registered in web.config): add a task, after the UI
  task, that moves them into that Core project — `.svc` pinned to `#skill:migrating-wcf-to-corewcf`, JSON
  page and script methods (`WebMethod`, `[ScriptService]` ASMX called as JSON) and JSON handlers
  pinned to `#skill:migrating-mvc-content-negotiation` (their response shape, such as the
  `{"d": …}` wrapper, is kept and checked against the baseline). A SOAP `.asmx` service has no
  Core equivalent and cannot move, so that task returns `STATUS: blocked` for it as below.
  If a task cannot move one, it is not complete: it returns `STATUS: blocked` naming the endpoints it could not move, because an
  in-place cutover leaves no host or proxy to serve them. Cutover waits until the owner chooses
  how callers reach them (keep the old app at its own address and point callers there, add a
  proxy route, or switch this project to Side-by-side), and the plan's Known risks say so

## Project Approach change check

Runs where planning.md's Re-entry Check and Step 1.5 point here: after the options are
confirmed, before the compact `## Upgrade Options` block is written. Skip it only when the block
contains a `Project Approach checked: yes (Web Projects: …; UI Target: …)` line whose two values
equal the block's current Web Projects and UI Target values; a line without them, or with a
value that differs (the block was edited or re-confirmed), runs the check again. On a follow-up re-dispatch, ask nothing
more but still drop, and note in the plan Overview, the options that stop applying under the
confirmed Web Projects and UI Target values — the selections it receives may still carry
them — and write the text of any `Overview note:` carry-forward line there too. Otherwise
the proposed values are the ones the confirmation pre-selected: the payload
you built, or those passed with the confirmed selections, each with its rationale. Only when
neither is available (a resumed session), compute them as planning.md Step 1.5 does
(user-stated preference first, then default logic from the usage traits); the `## Upgrade
Options` block and the confirmed selections are what is checked, so they never count as a
preference, nor does a saved preference or decision that records an Upgrade Option value
(form answers are saved there too). If the confirmed Web Projects or UI Target value differs
from the proposed one, re-evaluate under the confirmed values the options whose
applicability or default depends on them, plus Class Libraries:

- Web Projects switched from Side-by-side to In-place rewrite: first run the
  `HttpContext.Current` count in [system-web-adapters.md](../upgrade-options/system-web-adapters.md)
  where its MVC / Web API rule decides. Add a trade-off note: nothing ships until every page is
  converted, and there is no old app to fall back on; name the dependent options the switch
  turned off; and when the app has more than 10 controllers and pages or more than 10k web
  lines, say it is large ({n} controllers and pages, ~{k} lines). Always write it in the plan
  Overview; on a form host it also opens the follow-up's `assessmentSummary`. No extra round.
  A one-shot worker returning the follow-up also returns the note as one carry-forward line,
  `Overview note: …`, after its `Traits` lines, since the follow-up pass cannot tell a switch.
- An option still at its proposed value whose new default differs, or one that becomes
  applicable with no confirmed value in the block, needs one follow-up confirmation: same
  payload, only those options, never the Web Projects choice and never a UI Target value the
  block already holds (UI Target is asked, at its default, only when it applies and the block
  has none; Class Libraries may appear: a live Framework host still consumes them), each pre-selected for the new
  choice with a rationale naming the change. Values the user changed from the proposal
  stand, and so does a proposed value taken from a user-stated preference (its rationale
  names the preference): it is not re-asked. A one-shot worker returns
  `STATUS: needs_confirmation` with it; the single agent runs planning.md's confirmation
  ladder. At most one follow-up per planning pass; its answers are final.
- An option that stops applying is dropped and noted in the plan Overview.
- CI / headless: no follow-up. Every value written in the block stands, even where the new
  default differs. Fail only when an option that applies under the confirmed Web Projects and
  UI Target values has no value in the block, naming those options:
  `ERROR: Upgrade Options missing for the confirmed Project Approach: {option names}. Add them to the Upgrade Options block, or run in interactive mode to confirm them, then re-run.`
  Options that stop applying are still dropped and noted in the plan Overview.

After the check (and any follow-up) passes, end the written block with
`Project Approach checked: yes (Web Projects: {value}; UI Target: {value})`, the values it
checked (`n/a` for an option that does not apply).

## Side-by-side web project tasks

When the **Project Approach** upgrade option selects **Side-by-side** for a web
project, inject three additional tasks per web project into the plan. These
supplement whatever strategy was chosen — they slot into the plan at the
appropriate position within the strategy's task ordering.

### Task pair per web project

| Task | Name pattern | Description |
|------|-------------|-------------|
| Scaffold | `NN-scaffold-{project-short-name}` | Create new ASP.NET Core project alongside the old one, configure YARP proxy |
| Migrate | `NN-migrate-{project-short-name}` | Move all web assets incrementally (sized at execution time) |

> Either task may be split at execution time when its sizing finds evidence to split — hosting,
> data, auth and UI often need different context. That matters for anything attached to them:
> skill pins in a parent description do **not** reach its subtasks. See "Shared database between
> the old and new host".

> **Old project removal** is NOT a plan task. After all migration and validation
> is complete, the last implementation task records removal as a post-upgrade step for the
> user to perform when they've confirmed production readiness. The agent performs
> reference cleanup (re-pointing test projects, removing multi-targeting) as part
> of the migrate task, but does not delete the old project.

### Positioning within the plan

- **Scaffold** comes after SDK-style conversion + TFM upgrade of non-web projects
- **Migrate** comes immediately after scaffold

If **multiple web projects** exist, order them so that any web project depended on
by another is scaffolded and at least partially migrated first.

### Dependency libraries

Libraries depended on by the web project are **not** given separate scaffold/migrate
tasks. They are handled as part of the migrate task for the web project that depends on
them. The task description should note which libraries are in scope so the executor and
project-type skill can handle them in the correct order within the migrate task breakdown.

### Shared database between the old and new host

The side-by-side window leaves the Framework host and the new Core host reading and
writing **the same database** while both are live.

**Detect it from Framework-side evidence only.** The new host does not exist at plan time, so
"the same connection string appears in both" is not a signal you can evaluate — it can only
ever be false. Use instead: the Framework project's `*.config` carries a connection string to
an application database that the assessment shows is not being replaced, or the project being
split is backed by a single database with no per-host split planned — and the database trait
([framework-traits.md](framework-traits.md)) shows it used at runtime or leaves that unknown.
Combined with Project Approach = **Side-by-side**, that is the window.

When that holds, add `#skill:managing-shared-database-schema` to the description of
every task whose scope touches the database — **at minimum both the scaffold and the migrate
task**, plus any data-access or schema task. The pin attaches the skill to the task
deterministically; without it the skill has to win a top-3 relevance ranking against the whole
catalog and usually loses to the project-type and DbContext skills, which are correct about
*moving code* and silent about *not breaking the live schema*.

**Scaffold must carry the pin too, and it is the one that most needs it.** Scaffold is where
the connection string is copied into the new host's configuration and `AddDbContext` is
registered — the exact moment a second schema writer is created, and the moment the sibling
DbContext skill offers a startup `Database.Migrate()`.

**Pins do not propagate to subtasks, and neither task is guaranteed to stay whole.** A
subtask's `task.md` is written from the breakdown, not merged with its parent, so the parent's
`#skill:` pin does not reach the child that actually touches the database. Either task can be
split at execution time — scaffold covers project creation, YARP, configuration and DI; migrate
covers the whole application. So do not rely on either one executing directly.

The load-bearing mitigation is the skill's own `## Decomposition Rules` section, which
instructs the task-breaker to restate the pin on every data-touching subtask. The pins on the
two parent tasks are what make that section reachable in the first place — the breaker only
sees it because the skill is attached to the task it is decomposing.

Do not add the pin when the new host gets its own database, when the Framework host
is retired at cutover rather than run alongside, or when the database trait shows the database
unused at runtime (a mock-data switch on in every environment, with no other data access).

### Planning constraints

- Don't enumerate controllers or features in the migrate task — sizing and any split
  happen at execution time via the project-type skill for the web stack
  (`migrating-aspnet-framework-to-core` for MVC / Web API, the UI Target skill for Web
  Forms pages when there is one) and breakdown hints
- Don't merge scaffold and migrate into one task — they have different completion
  criteria and different rollback implications
- The migrate task description should list which dependency libraries are in scope
- Reference cleanup (re-pointing test projects to new Core project, removing
  multi-targeting from libraries) is part of the migrate task (its final subtasks if it
  is split) — not a separate plan task

### Execution constraints (save to scenario-instructions.md)

When side-by-side tasks are generated, add these constraints to
`scenario-instructions.md`. Write the migrate-skill line for the project's web stack
(MVC / Web API: `migrating-aspnet-framework-to-core`; Web Forms pages: the UI Target
skill, if any). A mixed project (MVC / Web API and Web Forms pages) names both:
`migrating-aspnet-framework-to-core` for controller subtasks and the UI Target skill for
page subtasks. With no skill (Web Forms pages and a non-Blazor target), the line reads
"follow general ASP.NET Core guidance for {target}" instead. Include the background-jobs
line only when the background-work trait is present or unknown, and the Session line only
for Web Forms pages with a Blazor Server target when the Session trait is present or unknown.

```markdown
### Side-by-Side Web Migration Constraints
- Scaffold task must complete and validate (builds, stub 200 response) before migrate starts
- Old Framework project remains live and deployable throughout entire migrate phase
- Migrate task is sized at execution time — load {web-stack skill} skill
- Libraries in migrate task scope are handled in dependency order before web layer assets
- Reference cleanup (test projects, multi-targeting) is part of migrate, not a separate task
- Old project is NOT deleted by the agent — documented as post-upgrade step for user
- If both hosts share one database, schema changes are governed by managing-shared-database-schema: one toolchain owns schema deployment, changes stay additive, and the EF6 `Migrations/` folder is not deleted while the old host is live
- Background jobs that write shared state run on one executor at a time across both hosts while its lease is live, governed by migrating-inprocess-background-jobs: the Framework copy takes the shared guard before the Core copy is enabled, and delivery is at-least-once, so each job's effects are idempotent or fenced
- Blazor Server pages never read the Framework Session: pages that share Session keys (a cart, a wizard) move to the new host in the same subtask and stay on Framework until then
```
