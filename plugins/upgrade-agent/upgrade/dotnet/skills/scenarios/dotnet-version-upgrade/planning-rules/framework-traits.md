# Usage Traits — .NET Framework Web Projects

Option defaults for Framework web projects rest on what the app **uses**, not on which
packages it references. Establish these traits per web project in Step 1, before Step 1.5.
The list is what we know today; add to it as new app shapes surface.

Answer each trait from `query_dotnet_assessment` searches (scope the web project; filter
`searchQuery` with the terms below and pass `limit` 20, its maximum, rather than rely on the default;
a search is cut off when its `Total matching issues` exceeds its `Returned number of issues`)
plus packages and
project files already read. The search
takes one term per call: send every term's search, and the always-run text searches below,
together in one turn as parallel calls, never one at a time. Do not
open source files to establish a trait; the exceptions are the three text searches below
(page markers in the definitions, the JSON/XML trait's search, and the database trait's
connection-string search; System.Web Adapters defines its own count). A text search reads only
`.cs`/`.vb` files (`.aspx`, `.ascx` and `.master` for page markers; the JSON/XML search
also reads `.aspx`, `.asmx` and `.ashx`, plus `Web.config` for the sign-in mode; the
connection-string search also reads `*.config`),
skips `bin`, `obj`, `packages` and `node_modules`,
and asks for per-file counts of matching lines (each line is one place), never the lines
(the OWIN sign-in names and the sign-in mode in the Evidence rule return the matched names
instead).

## Evidence rule

Search covers only code the assessment flagged, so no match does not mean not used.
Record each trait as **present** (with its count), **absent**, or **unknown**:

- **Absent** only when the trait's APIs are ones the assessment flags (System.Web, OWIN,
  Web API, OData) or a package or config file proves it (e.g. a mock-data
  switch meeting the database trait's conditions).
- MVC action results and the XML serializers are not reliably returned by the trait search,
  so always run one text search of the source, counting per file and per term, for
  `\bJson\s*\(`, `JsonResult`, `XmlSerializer`, `DataContractSerializer`, `WebMethod`,
  `(^|[^.\w]|\b(this|Me)\.)Content\s*\(`, `ContentResult`, `Response\.ContentType` (the
  `Content(` term skips member calls such as `Url.Content(` but keeps `this.` and `Me.`;
  `WebMethod` catches methods written inline in `.aspx`/`.asmx`, and `Response.ContentType`
  handlers inline in `.ashx`, which the assessment does not read). A match on the
  first five makes the trait present and adds that count; a match on only the last three
  makes it unknown unless another match makes it present, since a count shows no content
  type. The trait is absent only when this search and the trait search both find none.
- OWIN incidents carry no code, so the assessment cannot show which sign-in an OWIN app
  uses. The same JSON/XML text search, in the same call, also returns per file the distinct
  names matching `\bUse\w*Authentication\b`, `\bCookieAuthenticationOptions\b`, `\w+Bearer\w*`
  and `\bUseOAuthAuthorizationServer\b` (the names only, never the lines), sorted into kinds
  by the sign-in trait. An OWIN sign-in kind is present when a name of its kind matches and
  absent only when none does; these names take no assessment search.
- Sign-in set up only in configuration (e.g. Forms authentication behind an `<asp:Login>`
  control, or Windows authentication) has no code for the assessment to flag. The same text
  search, in the same call, also reads the web project's `Web.config` and returns the value
  of `<authentication mode="…">` (the value only). `Forms` makes cookie sign-in present and
  `Windows` makes Windows sign-in present; sign-in is absent only when this value is `None`
  or missing and nothing else makes sign-in present or unknown.
- Timers, Hangfire, Quartz and EF6 `DbContext` are not flagged: present on package or
  config evidence, otherwise unknown.
- The assessment does not read `<script runat="server">` blocks in pages, user controls or
  master pages: when the page-marker search's first term matches, Session and sign-in are
  unknown, never absent.

An unknown trait keeps the option's heavier default, and that option's rationale names what
could not be confirmed and which choice to pick if it is not used. Never ask a separate
question; the options form is the only route to the user.

Definitions: **Controllers** derive from `Controller` or `ApiController`; **pages** are
`.aspx` files. A `.aspx` under `Views/` or `Areas/{area}/Views/` is an MVC view (Web Forms
view engine), not a page, when the project references `System.Web.Mvc` and the project file
lists no code-behind for it: it counts toward MVC and moves with the views work. A `.aspx`
with no code-behind (`.aspx.cs` / `.aspx.vb`, listed in the
project file) and no page marker is static markup, such as an error page: it is not a page
and moves to the new host as static content served as `text/html` at its original URL
(ASP.NET Core's static files have no content type for `.aspx` and return 404 without one:
add the `.aspx` mapping, or map the URL to the file); remove its `<%@ … %>` directives and
`<%-- … --%>` comments from the copy, since nothing on the new host processes them; only an error page becomes
a status-code page. When an `<authorization>` rule covers it (in a `web.config` in its folder or
a parent folder, or under a `<location>` whose `path` covers it), it moves behind the same
sign-in rule on the new host, never through the static-file middleware (which runs before
authorization), and the plan's Known risks names the file and its rule.
Page markers come from one case-insensitive search of the `.aspx`, `.ascx` and `.master` files,
counting per file and per term, for `<script[^>]*runat`, `runat`, `Inherits\s*=`, `<%([^@-]|$)`,
`MasterPageFile\s*=`, `#include`:
server controls and `<script runat="server">`, a compiled base
class, inline code (`<%=`, `<%:`, `<%#`, `<% ... %>`, or a `<%` ending its line;
directives `<%@` and comments `<%--` run nothing, except a directive naming a master page), a
master page that renders around the page, and a server-side include (`<!-- #include file="…" -->`); only `.aspx` matches count as page
markers. Call a `.aspx` static only after both checks ran and found nothing; a
file not checked is a page. **Web lines** is the
assessment's LOC for the web project.

## Traits

| Trait | Evidence | Feeds |
|-------|----------|-------|
| Web stack: MVC, Web API, Web Forms, mixed, or services only; controller + page count; web lines | Project kind, `System.Web.Mvc`, `ApiController`, `System.Web.UI`, `.aspx` pages per the definitions above; a services project needs `.svc` (WCF) or `.asmx` (ASMX) items in the project file (`ServiceContract`, `WebMethod` alone may be clients or page methods); a WCF-only project also has no `.ashx` items and no custom HTTP handler or module registered in its `*.config` files (see project-approach.md); record which kinds are present | Project Approach (WCF-only default, ASMX note, small-app note), UI Target, MVC vs Web Forms skill loads |
| Session carries meaningful state (cart, wizard) vs. diagnostics only | `Session`, `HttpSessionState` | Side-by-side cost text; never picks an option |
| Users sign in, and how: cookie, external providers, bearer tokens, Windows | Middleware and login flow, not a package: `<authentication mode="Windows">` is Windows sign-in (present, never cookie); `<authentication mode="Forms">`, `FormsAuthentication`, ASP.NET Identity cookie sign-in, a `<machineKey>`-protected authentication cookie. OWIN sign-in comes from the text search's sign-in names (Evidence rule): cookie is `UseCookieAuthentication` or `CookieAuthenticationOptions`; bearer tokens are `UseOAuthAuthorizationServer` and any OWIN call or type whose name contains `Bearer` (e.g. `UseOAuthBearerTokens`, `UseOAuthBearerAuthentication`, `OAuthBearerAuthenticationOptions`, `UseJwtBearerAuthentication`, `UseWindowsAzureActiveDirectoryBearerAuthentication`, `UseActiveDirectoryFederationServicesBearerAuthentication`); any other `Use…Authentication` name is an external provider (e.g. `UseFacebookAuthentication`, `UseOpenIdConnectAuthentication`) | Cross-App Cookie Authentication, Unsupported Packages, System.Web Adapters (Web Forms) |
| Web API / OData endpoints, or actions returning JSON/XML, listed by name (by file wherever the text search counts more lines in a file than the trait search named there) | `ApiController`, `ODataController`, `WebMethod` (ASMX services and page methods), `Json(`, `JsonResult`, `Content(`, `ContentResult`, `Response.ContentType`, `XmlSerializer`, `DataContractSerializer`; a `Content(`, `ContentResult` or `Response.ContentType` match counts only with a JSON or XML content type, and makes the trait unknown (unless another match makes it present) when the snippet does not show the content type | Wire-contract pin (JSON/XML response shape), Project Approach rationale |
| OData: an OData or Atom endpoint | Packages `Microsoft.AspNet.WebApi.OData`, `Microsoft.AspNet.OData`, `Microsoft.Data.Services` (not `Microsoft.Data.Services.Client`), or a `System.Data.Services` reference; `ODataController`, `EntitySetController`, a `DataService<T>` subclass (WCF Data Services), `ODataConventionModelBuilder`, `ODataMediaTypeFormatters`, an `ODataEntityTypeSerializer` subclass. `Microsoft.Data.OData` alone does not count, since OData clients and older Azure SDKs (e.g. `WindowsAzure.Storage`) bring it in; it counts only beside one of these types, and `ODataMessageWriter` in the web project's source makes the trait unknown (a handler can write OData responses with it; clients also use it). Absent when the web project and the libraries it references carry none of these packages, references or types | Wire-contract pin (OData) |
| Background work: Hangfire, Quartz, queued work items, timers | Hangfire or Quartz packages, `QueueBackgroundWorkItem` | Background-jobs constraint |
| Database used at runtime vs. a connection string beside mock data | Data-access packages and connection strings. A mock-data switch such as `UseMockData` shows the database unused only when it is on in every environment (no config file or transform, e.g. `Web.Release.config`, turns it off) and nothing else (ASP.NET Identity, another `DbContext` or repository) uses that connection string, per one per-file count search of the source and `*.config` files for its name (in config, a match outside the `<connectionStrings>` entries counts as a use, e.g. a membership, role or session-state provider's `connectionStringName`), and no other connection string in use names the same server and database (compare the config values); otherwise unknown | Shared-database pin |

## Carrying traits to the re-dispatch

A one-shot worker that returns `STATUS: needs_confirmation` also returns one carry-forward
line per web project, `Traits ({project}): …`, holding every trait above with its count,
the JSON/XML names (or `all JSON/XML actions in {file}`) and whether any search was cut off
at 20 results. When the dispatch carries these lines, take the traits from them and run no
trait search; establish traits only for a web project without a line.

A bare `Microsoft.Owin.Security.*` or `Microsoft.AspNet.Identity.*` package reference is a
hint to note rather than proof — those also appear in bearer-token-only apps. A hint alone
leaves cookie sign-in unknown. A `<machineKey>` entry on its own is not even a hint: it
commonly protects only ViewState or anti-forgery tokens, so with nothing else sign-in is
absent.
