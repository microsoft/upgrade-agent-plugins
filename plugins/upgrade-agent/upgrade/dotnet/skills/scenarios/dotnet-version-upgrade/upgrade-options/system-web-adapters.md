# System.Web Adapters

**Category**: Compatibility
**Plan impact**: No

**Applicable when**:
- Any of the following detected:
  - `System.Web` assembly references
  - ASP.NET Framework MVC project
  - ASP.NET Framework WebAPI project
  - `HttpContext.Current` usage
  - `HttpModule` or `HttpHandler` registrations

**Not applicable when**:
- No `System.Web` references anywhere in the solution
- Projects are already ASP.NET Core

**Default logic** (traits per [framework-traits.md](../planning-rules/framework-traits.md)):
- One value covers the whole solution: apply the rules below per web project and recommend
  **Use System.Web Adapters** when any project's rule recommends it; the rationale names
  that project.
- MVC / Web API: with **Side-by-side**, recommend **Use System.Web Adapters** (both hosts
  share state through it); no count runs. With **In-place rewrite**, the planning Project
  Approach change check, after a switch from Side-by-side, counts `HttpContext.Current`
  places outside startup (any file other than `Global.asax*`, `Startup*.cs`, `Startup*.vb`
  and `App_Start/`): more than 10 places → **Use**; otherwise **Direct Migration**. A count is
  places, not issues: `Total matching issues` counts every flagged API on a matching line,
  so one `HttpContext.Current.Request.Url` line is several issues. Count distinct file +
  line locations in the returned issues (`limit` 20, its maximum; there is no paging) and
  cite it as "{n} places in {m} files". When fewer issues come back than the total and the
  places are still under the threshold, count places with one text search of the project's
  source for `HttpContext.Current` instead, scoped as framework-traits.md says for text
  searches; if that cannot run, the count is unknown. An unknown count, or In-place proposed
  before the form (a stated preference; no count runs then), keeps
  the adapters; the rationale says the count is unknown or was not run, and to pick **Direct
  Migration** if few places outside startup use `HttpContext.Current`.
- Web Forms with UI Target **Blazor Server**: recommend **Use System.Web Adapters** only
  with **Side-by-side** and when users sign in (present or unknown), to share sign-in
  between the hosts. Windows sign-in alone does not count: on a host with no cookie sign-in
  of its own, the Core host uses Negotiate and there is no sign-in to share. Session does
  not count either: Blazor moves it into circuit or database state, which never reads the
  Framework Session. The `HttpContext.Current` count does not
  apply, because Blazor components have no `HttpContext` and their calls are rewritten.
  Otherwise recommend **Direct Migration**; with side-by-side, the rationale says there is
  nothing to share between the two apps.
- Web Forms with another UI Target, or a mixed MVC / Web API and Web Forms project: the MVC
  / Web API rule decides, because the new pages keep `HttpContext`.
- WCF-only project (per framework-traits.md; any other services project, such as one with
  `.asmx` or `.ashx` items, follows the MVC / Web API rule): recommend **Direct Migration**
  with either Project Approach; no count runs. CoreWCF service code reads
  `OperationContext`, not `HttpContext`, and there is no web app to share sign-in or session
  with. The rationale says to pick **Use** if the service code reads `HttpContext.Current`.

**Options**:
- **Use System.Web Adapters** — adds `Microsoft.AspNetCore.SystemWebAdapters`, with
  shims for `HttpContext.Current`, `HttpRequest`, `HttpResponse` so code moves in stages;
  costs a cleanup pass to remove the shims afterwards.
- **Direct Migration to ASP.NET Core APIs** — no adapter shims. All `System.Web`
  usage replaced immediately with native ASP.NET Core equivalents. More upfront
  work, cleaner result, no compatibility layer to remove later.

**Stored as**: `Upgrade Options > Compatibility > System.Web Adapters`

**Skill**: `migrating-mvc-system-web-adapters`
The skill is a **standing context skill** — loaded before Phase 0 and active for the
entire scaffold + migrate task duration, not pre-matched per task. It overrides three
feature satellites during those phases:
`migrating-mvc-httpcontext`, `migrating-mvc-http-pipeline`, `migrating-mvc-session-state`.
During the final cleanup subtasks of the migrate task it remains loaded alongside those
feature satellites, providing the shim → native mapping. Most upgrade options change
task structure or executor behavior only and carry no skill ID; an option that does have
one names it on a `**Skill**:` line in its own file, and the compact block in
[upgrade-options-index.md](upgrade-options-index.md) carries the matching `Skill:`
sub-line that loads it.

**Interactions**:
- **Cross-App Cookie Authentication**: [cross-app-cookie-auth.md](cross-app-cookie-auth.md)
  chooses how the Framework and Core hosts share an authenticated user during a
  side-by-side migration. Its **Remote Authentication** value is delivered by this skill and
  carries no binding of its own, so that guidance reaches the user only while this option is
  **Use System.Web Adapters** — not because Remote Authentication technically requires the
  shim overlay. The remote-app packages are separable from the compatibility shims, so
  **Direct Migration to ASP.NET Core APIs** does not rule that mechanism out; it only means
  the wiring is not walked through step by step. **That pairing is valid and must not be
  adjusted** — do not switch this option to **Use System.Web Adapters** merely to deliver the
  walkthrough, which would impose the whole shim overlay on a user who declined it. The same
  holds for **No cookie sign-in** on a Framework host with a custom identity provider, which
  also uses remote authentication.
- **Suppress the remote authentication client under shared cookies**: when
  Cross-App Cookie Authentication is **Shared Cookie (Data Protection interop)**, the
  remote-app wiring in this skill's side-by-side step must omit its authentication client.
  The shared cookie already authenticates the request, so registering the remote client on
  top authenticates every request twice and risks a redirect loop behind the reverse proxy.
  The shared-session client is a separate concern and stays. **This pairing is valid and must
  not be adjusted.** It is a wiring instruction, not a conflict between two selected values:
  do not "resolve" it by moving either option to another value. The client is also omitted
  under **No cookie sign-in** when the Framework host has no custom identity provider, since
  there is no identity to carry; a host with one keeps it. A host on Windows authentication
  with no cookie sign-in of its own omits it too, whatever Cross-App Cookie Authentication
  says: remote authentication does not support Windows authentication, so the Core host uses
  Negotiate instead. A Windows host that also signs users in with a cookie follows that
  option like any other host.

**Affects**: Standing skill load at Phase 0, scaffold task for web projects,
`migrating-mvc-httpcontext` / `migrating-mvc-http-pipeline` / `migrating-mvc-session-state`
override behavior during migrate phases, cleanup subtasks within migrate task.
