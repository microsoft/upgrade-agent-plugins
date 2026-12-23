# Breakdown Hints — .NET Framework Migration

Hints for tasks involving .NET Framework → modern .NET migration.
Load this file when the task scope includes projects migrating from .NET Framework.
See `common.md` for how hints are used.

---

### hint: system-web-dependency
**Applies to task types**: TFM upgrade, multi-targeting, project migration
**Condition**: A non-web project has System.Web references
**Detection**:
- Project references System.Web assembly
- Code uses `HttpContext.Current`, `HttpRequest`, `HttpResponse` from System.Web
- Project is NOT a web project (it's a class library, console app, or service consumed by a web project)
**Supports**: "parts that need mostly different context", when replacing the
System.Web surface means designing new abstractions injected via DI rather than
a mechanical substitution.
**Recommendation**: Projects with System.Web dependencies cannot be multi-targeted
in the traditional way; the System.Web API surface must be replaced with
abstractions injectable via DI before the project can support .NET Core. Do that
replacement before the TFM change. If a split is justified, cut the abstraction
work from the rest of the TFM update.

---

### hint: windows-api-isolation
**Applies to task types**: TFM upgrade, multi-targeting, API migration
**Condition**: Project uses Windows-specific APIs that are not available on all platforms
**Detection**:
- Code: `DllImport`, `RegistryKey`, `Registry`, `System.Drawing` (non-Common),
  `System.Windows.Forms`
- Packages: Windows-only packages without cross-platform equivalents
- P/Invoke declarations targeting Windows DLLs
**Supports**: "an open decision that changes the scope", only when neither the
upgrade options nor `scenario-instructions.md` record whether to keep Windows-only
APIs (Windows Compatibility Pack, `-windows` TFM) or replace them, and the options
differ in what has to change.
**Recommendation**: General API changes first, Windows compatibility second. Once
the choice is recorded, apply it in the same task unless another criterion holds.

---

### hint: inprocess-background-jobs
**Applies to task types**: web layer migration, startup migration, service migration, console app migration
**Condition**: A .NET Framework web project starts background work, or a .NET Framework console project in
scope runs scheduled work
**Detection**:
- Packages: WebBackgrounder
- Code: `JobManager`, `IJob`, `IJobCoordinator`, `HostingEnvironment.QueueBackgroundWorkItem`,
  `IRegisteredObject`, `HostingEnvironment.RegisterObject`, timers or `Task.Run` loops started from
  `Application_Start`, `PostApplicationStartMethod` or OWIN `Startup`
- Console projects whose `Main` loops with a sleep, or runs once per external trigger
**Supports**: "a risky or irreversible part worth isolating" when the Framework copy stays live — Project
Approach **Side-by-side**, or a legacy console job still scheduled — and any job writes shared state: two
copies running at once can corrupt that state. Otherwise none.
**Recommendation**: Load `#skill:migrating-inprocess-background-jobs` before porting any detected job,
whole or split. If a split is justified, cut background jobs out of controller, middleware and other
migration work into their own subtasks, and add the same pin to every one — pins do not propagate from
the parent. In any case, order the work: inventory and classify every job first;
then, for each job that writes shared state, add the duplicate-execution guard to the Framework copy before
the new copy is enabled. A subtask that creates the guard's schedule table also carries
`#skill:managing-shared-database-schema`. Do not create a subtask that enables a shared-state job in the
new host, or schedules a ported console job, while the Framework copy still runs unguarded.