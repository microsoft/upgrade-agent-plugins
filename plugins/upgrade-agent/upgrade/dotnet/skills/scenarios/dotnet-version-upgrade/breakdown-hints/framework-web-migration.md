# Breakdown Hints — Web (ASP.NET Framework)

Hints for tasks that involve ASP.NET Framework web projects (System.Web, MVC, WebAPI).
Load this file when the task scope includes web projects being migrated.
See `common.md` for how hints are used.

Hosting, auth, data and UI are *candidate* areas of different context or risk in a
web migration. Split along them only when your assessment shows their files and
knowledge actually diverge, or that isolating one is worth a full task lifecycle.

**Tool tip**: Use `get_code_dependencies(projectPath, filePath)` on individual
controllers or views to get their full dependency graph before deciding where
to cut migration work.

---

### hint: web-wire-contract-preservation
**Applies to task types**: HTTP host project conversion or retargeting, response serialization or formatter changes, OData dependency changes, traffic cutover
**Condition**: The parent task carries a wire-contract pin from the planning rules. Not for other HTML-only apps
**Supports**: "a risky or irreversible part worth isolating", when the gate finds a contract that changes
or needs a risky conversion to preserve.
**Recommendation**: Pins do not propagate. Restate a parent pin only on children
that change what that pin's skill protects; children that convert or retarget the
HTTP host or move traffic take every parent pin. Give a child that takes none of
the parent's pins, or drops its OData pin, one line instead, linking the parent's
`## Wire Compatibility` record:
`OData gate: not applicable to this child (no OData endpoint or dependency) — <link>`.
If no record exists yet, the earliest child that changes protected scope records the
source host's inventory and baseline before its changes, keeping dependency-tier
order. Children link and reuse that record until scope or evidence changes.

---

### hint: web-controller-migration-units
**Applies to task types**: web layer migration, controller migration
**Condition**: Web project has controllers that need migrating to ASP.NET Core
**Detection**:
- Task scope includes migrating controllers from old web project to new Core project
- Multiple controllers exist in the project
**Supports**: with Project Approach **Side-by-side**, "a user-requested checkpoint" per
controller — each controller cuts over through the proxy and is tested and released on its
own, so each is its own subtask (see the skill's `side-by-side.md`). In place, none by itself:
the number of controllers is not a reason to split, and controllers whose dependencies diverge
can be evidence of "mostly different context".
**Recommendation**: Triage controllers by reading each file — note constructor
parameter count, [Authorize] attributes, action count — and use
`get_code_dependencies` to see what each one needs (services, models, views,
packages). Side-by-side: one subtask per controller, grouping only controllers that
cannot be routed separately. In place: controllers sharing dependencies stay in one
task, and a justified split cuts along shared dependencies (feature folder or area).
Either way: simplest first, auth-dependent last.

---

### hint: web-di-container-migration
**Applies to task types**: web layer migration, dependency injection migration
**Condition**: Web project uses a third-party DI container
**Detection**:
- Packages: Autofac, Ninject, StructureMap, Unity, SimpleInjector, Castle.Windsor, DryIoc
- Code patterns: `ContainerBuilder`, `IKernel`, `IContainer`, `IUnityContainer`
- Global.asax or Startup.cs has container configuration
**Supports**: "parts that need mostly different context", when registrations use
container-specific features (decorators, interceptors, child containers, modules)
that need redesigning for MS DI. A mechanical port of plain registrations is not.
**Recommendation**: Migrate the container before the controllers and views that
resolve services from it:
1. Map all registrations from old container to MS DI equivalents
2. Identify registrations using container-specific features
3. Migrate registrations and check that every service resolves

---

### hint: web-auth-migration-isolation
**Applies to task types**: web layer migration, auth migration
**Condition**: Web project uses ASP.NET Identity, OWIN auth, Forms Authentication,
or custom auth middleware
**Detection**:
- Packages: Microsoft.AspNet.Identity.*, Microsoft.Owin.Security.*, Owin, Microsoft.Owin
- Files: Startup.Auth.cs, IdentityConfig.cs, ApplicationUserManager
- Web.config sections: `<authentication>`, `<authorization>`, `<membership>`, `<roleManager>`
**Supports**: "a risky or irreversible part worth isolating" for Identity, OWIN,
Forms or custom auth, where user data or sign-in flows can break. Windows
authentication alone is configuration, not a reason.
**Recommendation**: If isolated, the auth task covers:
1. Scaffold Core Identity with equivalent user/role model
2. Migrate user store and data (if applicable)
3. Configure auth middleware pipeline
4. Migrate auth-dependent controllers
5. Verify login/logout/role-check flows

---

### hint: web-config-to-appsettings
**Applies to task types**: web layer migration, configuration migration
**Condition**: Web project uses Web.config for app settings, connection strings,
or custom config sections
**Detection**:
- Web.config contains `<appSettings>`, `<connectionStrings>`, or custom `<configSections>`
- Code: `ConfigurationManager.AppSettings`, `ConfigurationManager.ConnectionStrings`,
  `WebConfigurationManager`, custom `ConfigurationSection` classes
**Supports**: "parts that need mostly different context" only for custom
`ConfigurationSection` classes that need an `IOptions<T>` design. Moving settings
and connection strings is mechanical.
**Recommendation**: Migrate configuration early, since DI registrations and other
components depend on it. Include environment-specific transforms
(Web.Debug.config, Web.Release.config).

---

### hint: web-bundling-and-static-assets
**Applies to task types**: web layer migration, view migration
**Condition**: Web project uses System.Web.Optimization bundling or custom asset pipeline
**Detection**:
- Packages: Microsoft.AspNet.Web.Optimization, BundleTransformer.*
- Files: BundleConfig.cs, App_Start/BundleConfig.cs
- View references: `@Scripts.Render`, `@Styles.Render`
- No wwwroot folder (assets in Content/, Scripts/ folders)
**Supports**: none. Bundling references live in the views that use them.
**Recommendation**: Keep with the views that reference the assets:
1. Set up wwwroot structure and copy static files
2. Configure static file middleware
3. Replace bundling references in views

---

### hint: web-middleware-pipeline
**Applies to task types**: web layer migration
**Condition**: Web project uses OWIN middleware or HTTP modules/handlers
**Detection**:
- OWIN: Startup.cs with `IAppBuilder`, `app.Use*` patterns
- HTTP Modules: `<httpModules>` or `<modules>` in Web.config,
  classes implementing `IHttpModule`
- HTTP Handlers: `<httpHandlers>` or `<handlers>` in Web.config,
  classes implementing `IHttpHandler`, `.ashx` files
**Supports**: "parts that need mostly different context", when custom modules or
handlers must be redesigned as middleware rather than mapped one-to-one.
**Recommendation**: Set up the middleware pipeline before migrating controllers,
since controllers depend on it. Map each OWIN middleware or HTTP module to its
ASP.NET Core equivalent.

---

### hint: system-messaging-replacement
**Applies to task types**: web layer migration, service migration
**Condition**: Project uses System.Messaging (MSMQ)
**Detection**:
- References: System.Messaging
- Code: `MessageQueue`, `Message`, `MessageQueueTransaction`
- Config: MSMQ queue names in config
**Supports**: "an open decision that changes the scope" until the replacement
technology (RabbitMQ, Azure Service Bus, etc.) is recorded; once chosen, "parts
that need mostly different context" if the messaging code is substantial.
**Recommendation**: System.Messaging is Windows-only with no direct .NET Core
equivalent. Surface the technology decision before any messaging code changes.

---

### hint: ef6-initialization-for-core
**Applies to task types**: data access migration, web layer migration
**Condition**: Project uses Entity Framework 6.x with database initializers or migrations
**Detection**:
- Packages: EntityFramework (6.x)
- Code: `Database.SetInitializer`, `DbMigrationsConfiguration`,
  `IDatabaseInitializer`, `CreateDatabaseIfNotExists`, `MigrateDatabaseToLatestVersion`
- Config: `<entityFramework>` section in app.config/web.config
**Supports**: "a risky or irreversible part worth isolating" when both hosts share
one database (the shared-database gate below). Otherwise none.
**Recommendation**: EF6 can run on .NET Core but initialization patterns differ.
The `<entityFramework>` config section doesn't work — initialization must move
to code, alongside the data-access and startup work that uses it.
**Shared-database gate**: if Project Approach is **Side-by-side** and both hosts run against one
database, moving initialization to code must **not** carry a migration-applying initializer
across. `MigrateDatabaseToLatestVersion` calls `DbMigrator.Update()` on first context use, so
porting it makes the new host a second, uncoordinated schema writer that deploys on process
start rather than on a schedule. Port it as `Database.SetInitializer<TContext>(null)` instead,
and add `#skill:managing-shared-database-schema` to the subtask description — that skill decides
which toolchain applies migrations during the window.