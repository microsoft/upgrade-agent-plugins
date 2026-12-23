# Changelog

All notable changes to the upgrade-agent plugin are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [1.1.1061] - 2026-12-22

### Added

- **Skills**: Added a Native AOT and trimming compatibility scenario for .NET 8 and later, with a supporting skill for resolving trim and AOT warnings.
- **Skills**: Added a skill that covers the breaking changes between .NET 8, 9, 10 and 11, and extended the EF Core (9 to 11) and C# (13 to 15) upgrade guidance to match.
- The upgrade tools now work with MCP clients that use the 2026-07-28 protocol, including MCP Apps and repository discovery.

### Changed

- **Skills**: Updated the TypeScript and JavaScript extender to 0.2.0, which reorganizes its upgrade skills and adds dedicated install, compile, build, dependency scan and framework guidance skills.
- **Skills**: OData wire-format checks now apply only to projects that use OData, so JSON-only web apps are no longer held up by them.
- Tasks are now sized once and split only when there is evidence for it. Upgrades between modern .NET versions default to the All-at-Once strategy.
- Validation scripts are now reusable, report a clear pass, fail or blocked result, and keep logs and scratch files out of the repository.
- The agent enters the upgrade workflow more reliably in autopilot mode, and no longer overrides the model for its sub-agents unless you ask it to.
- .NET assessments use refreshed API and package data for .NET 9, 10 and 11.
- HTML analysis reports now bundle their scripts and styles instead of loading them from public CDNs.
- The plugin manifest now points to the Microsoft pre-release license terms in `LICENSE.md` instead of declaring MIT.

### Fixed

- The MCP servers no longer fail to start when `APPMOD_DISABLE_TELEMETRY` is set to a value such as `1` or `yes`.
- The project dependency order is now built from the project files on disk, so projects no longer go missing from it partway through an upgrade.
- An interrupted save no longer corrupts the scenario state file.
- Fixed color contrast, keyboard navigation and screen reader labels in the upgrade dashboard.

### Security

- Repository revisions, NuGet feed URLs and other untrusted input are now validated before being passed to Git and other child processes.
## [1.1.946] - 2026-12-04

### Added

- **Skills**: Added a skill for upgrading across EF Core major versions, and new .NET upgrade option guidance for UI targets and package family versions.

### Changed

- **Skills**: .NET Framework web upgrade options (MVC, Web API, Web Forms) now default from how the app actually uses each feature, so small apps no longer get side-by-side hosts, System.Web Adapters, cross-app cookie sharing or JwtBearer they do not need.
- EF Core upgrades now stay at the highest major version that every database provider in the solution supports, instead of mixing provider versions.
- Copilot CLI skill and build telemetry is now observed from CLI events instead of per-tool shell hooks; the hooks remain as a fallback for other hosts.
- The integrity reviewer now verifies only what changed on follow-up rounds instead of re-reviewing everything.
- The upgrade dashboard canvas derives the current phase from the scenario's artifacts and task states, shows clearer task details, states and execution times, uses Git-derived change totals, and does less background timer work.

### Fixed

- Model calls from the MCP server now work in VS Code again; it previously reported "No LLM client available".
- Assessment queries now accept absolute and repository-relative project paths, including absolute Windows paths.
- Dashboard Git totals are correct in sparse checkouts.
- Build telemetry correlation and timestamps are fixed.

## [1.1.866] - 2026-11-26

### Added

- The orchestrator MCP server now ships as platform-specific packages that bundle the Copilot CLI it uses for internal model calls, so it no longer depends on a separately installed CLI.

### Changed

- **Skills**: Reworked the Aspire scenarios to use the Aspire CLI and current documentation, and updated .NET upgrade guidance to preserve configuration-selected implementations (for example, dependency injection and data-access choices) when migrating a legacy host.
- In VS Code, the upgrade dashboard now opens in the integrated browser.

### Removed

- Removed the pre-execution token usage estimation feature, including the `predict_token_usage` tool and the `dotnet-version-estimator` agent.

### Fixed

- .NET assessment now restores NuGet packages for `packages.config` projects before analysis, so it no longer reports 0 APIs when packages are missing.
- The dashboard no longer shows Assess and Plan as complete before those stages actually finish.

## [1.1.816] - 2026-11-12

### Changed

- **Skills**: Updated WinForms guidance, test-baseline integration, and .NET version-upgrade follow-up recommendations.
- Reduced the overhead of skill-read and build telemetry hooks, and improved how observed build outcomes are recorded.
- Updated the bundled TypeScript extender to 0.1.18.

### Fixed

- Scenario discovery now reports when it cannot determine a match rather than incorrectly reporting no applicable scenarios.
- Package and ARM64 assessment queries now retain project and dependency data when the repository has no solution file.
- Removing subtasks during task breakdown no longer leaves stale task states.
- Cached skills retain their extender requirements.
- YARP proxy scaffolding now links both projects correctly in `.slnx` solutions.

### Security

- MCP tools that can execute code or change project state are no longer marked read-only, allowing clients to apply appropriate permission checks.

## [1.1.784] - 2026-11-05

### Fixed

- Generated plugins now pin the orchestrator MCP server, .NET MCP server, and repository-facts hook to the plugin's package version, so installing a release no longer silently runs a newer package.

## [1.1.777] - 2026-11-02

### Changed

- .NET 11 is now treated as a Standard Term Support (STS) release, and .NET 10 remains the default target for .NET version upgrades. The upgrade options and user guidance reflect this.

### Fixed

- Upgrade hooks now start correctly on Windows when their launcher (such as `npx` or `dnx`) must be found through `PATH` and `PATHEXT`.
- The Copilot CLI is now found in runtime-only GitHub Copilot App sessions, and failures to start it are reported clearly.
- Dependency discovery now attributes source types to the correct project in multi-project solutions.
- Framework assessment no longer reports false positives for async LINQ usage, and WCF-to-CoreWCF feature detection now resolves catalog feature IDs correctly.
- Assessment insights now compare NuGet packages by explicit identity, which removes mismatched or duplicated package results.

## [1.1.757] - 2026-10-27

### Added

- Project edits, builds, and restores are now reported as activity even when no upgrade task is running.

### Changed

- Behavioral API notices (`Api.0003`) are now treated as evidence-based advisories during upgrade tasks. Each distinct change is researched once and given a recorded disposition, and only significant risks to security, authorization, data integrity, or external contracts block task completion. Ordinary follow-ups go to the optional final report.
- The dashboard's current-task previews render richer content, and task-details navigation is improved.

### Fixed

- Interactive confirmation and option-selection tools no longer hang when a host advertises MCP Apps but never shows the card. After 15 seconds they fall back to a text prompt.
- The dashboard now finds the repository when a session starts in a subfolder.
- Expanded activity details in the dashboard now have correct text contrast in every theme.
- Extension watching and scenario artifact deduplication now follow each operating system's path-case rules, so extenders are no longer missed or duplicated.

## [1.1.718] - 2026-10-20

### Added

- New skill for migrating Enterprise Library Transient Fault Handling to Microsoft.Extensions.Resilience and Polly v8, including retry policies, SQL helpers, and legacy Azure companion packages.
- Modernization questions and standalone assessments now have a read-only advisory path that does not start an upgrade or change application source.

### Changed

- Upgrade tasks now require a review of both code quality and execution integrity before completion, including resumed work and build repairs. The review checks for unverified dependencies, unauthorized stand-in code, scope drift, and suppressed failures.
- Package replacement and missing-API fixes now look up migration guidance by the original package ID before researching alternatives or changing call sites.
- New dependency-recovery guidance distinguishes feed and authentication failures from unavailable package versions. When recovery cannot establish a required version or API, the agent reports the blocker rather than guessing or writing substitute dependencies.

## [1.1.685] - 2026-10-09

### Added

- New skill for moving ASP.NET Framework background work (WebBackgrounder, `HostingEnvironment.QueueBackgroundWorkItem` and `IRegisteredObject`, console job runners) to ASP.NET Core, with a guard against the same job running in both apps during a side-by-side migration.

### Changed

- ASP.NET Framework-to-Core migration guidance now preserves the JSON property naming of existing responses across MVC, Web API, Minimal API, and manual serialization, so clients do not see renamed fields after the move.
- Route-ownership analysis keeps more of each Framework route in its report: HTTP verb constraints, controller and action defaults, and every route expansion.
- Route-ownership analysis now finds routes registered through renamed or compiled route-wrapper helpers instead of missing them.
- Migration confirmation options are now shown inside the confirmation question, so they stay visible in every client, including the GitHub App.

### Fixed

- Route-ownership analysis no longer marks a Framework route as removable while it can still be reached through a YARP path transform, a CORS preflight a YARP forwarder carries, or a method body that runs through interface or virtual dispatch. Ignored routes behind a forwarder now report that they are still forwarded, and a regex constraint ending in `?` is no longer read as an optional parameter.
- Assessment queries return fresh results after an assessment is rerun.
- Project caching now tracks NuGet-generated imports correctly for C#, Visual Basic, and F# projects.
- The canvas At a glance, Repository summary, and Execution > Repository views now agree on changed files and commits, and list uncommitted changes.

## [1.1.652] - 2026-10-02

### Changed

- Route-ownership analysis is stricter about when a Framework route can be removed. It now reads the content types an ASP.NET Core endpoint accepts, keeps Framework URL space it cannot prove is covered (unseen controllers, unresolved symbols, unbound ASP.NET Core attributes) from licensing a deletion, and accepts uses of the MVC global filter collection only in an exact list of recognized forms.
- Project analysis is faster: MSBuild projects are loaded once and reused across analysis steps instead of being re-evaluated for each one.
- Extenders can declare upgrade hooks in `upgrade-extension.json`. The .NET extender now supplies repository facts for scenario discovery through a `collect_facts` hook.
- Extenders now read orchestrator session events from a per-session journal, so an extender that starts late still sees the session's earlier events.
- Updated the bundled TypeScript extender to 0.1.15.

### Fixed

- Builds of legacy ASP.NET Web Application projects now find Visual Studio MSBuild on machines that have only a Preview, Insiders, Canary, or Build Tools edition installed, instead of reporting the tooling as missing.
- .NET assessments of a folder without a solution file now load every discovered project, so they no longer report zero projects.
- The dashboard now distinguishes "no assessment data yet" from "the assessment found nothing", so a missing assessment no longer reads as an all-clear.
- When given a solution path that does not exist, the upgrade workflow now stores its plan and assessment under the real containing folder, so the dashboard and resume can find them.
- When two installed copies of an extender have the same version, the copy in the plugin root selected by the Copilot CLI or Agency is now used.
- NuGet package IDs and target framework prefixes are now compared case-insensitively when checking package compatibility and replacements.
- Razor view discovery and other identifier comparisons no longer depend on the machine's culture settings.
- The canvas side panel now lays out correctly at narrow widths in the Activity Log, By File, Assessment, Dependencies, and Options views.
- Canvas empty states now say whether data is not available yet or was not produced at all, instead of naming internal files such as `tasks.md`.

## [1.1.612] - 2026-09-29

### Changed

- Route-ownership guidance now covers endpoint ordering, fallback routing, and configuration-read failures when deciding whether ASP.NET Core owns a route.
- Updated the bundled TypeScript extender to 0.1.14.

### Fixed

- Binary API scanning uses less memory during analysis without changing its results.
- The dashboard activity list and recent commits now use native button controls for keyboard and assistive-technology access.

## [1.1.596] - 2026-09-27

### Added

- New `analyze_route_ownership` tool and cross-host route-ownership skill for side-by-side ASP.NET Framework and ASP.NET Core migrations behind a YARP proxy. It works out which host owns each route, so Framework code is only removed once ASP.NET Core provably serves that traffic.

### Changed

- The MVC filters skill now covers migrating custom `AuthorizeAttribute` subclasses to ASP.NET Core authorization policies and filters.
- The Razor views skill now covers custom view-location precedence.
- The OData and ASP.NET Framework-to-Core migration skills now check for externally consumed wire contracts before changing serialization, so clients outside the migration keep working.
- API compatibility lookups during assessment are faster.
- Updated the bundled TypeScript extender to 0.1.13, which renames its skills to `jsts-dependabot` and `jsts-framework-migration`.
- Clarified the privacy disclosures; diagnostic telemetry now sends only failure IDs and exception types.
- Refreshed bundled front-end dependencies in the dashboard and the VS Code extension.

### Fixed

- Under Agency, the bundled extenders and skills are now discovered when the Upgrade agent is launched with `--agent`, so .NET and TypeScript scenarios are offered.
- Bundled extenders are now discovered from the running plugin's own folder.
- The .NET MCP server no longer crashes at startup on machines where the ONNX runtime fails to load; the embedding model now loads on first use.
- The .NET assessment now reports compiler-specific breaking changes only for projects written in the affected language, so F#-only issues are no longer reported against C# projects.
- A `global.json` that pins an uninstalled .NET SDK now produces a clear error instead of a crash.
- Route-ownership analysis is more conservative: it no longer reports a Framework route as handled by ASP.NET Core while middleware, forwarders or unproven Core builders could still send its traffic to Framework.
- `analyze_route_ownership` no longer requires `proxyProjectPath`, and returns compact JSON.
- The dashboard no longer hangs when a request fails, and the Current task card updates correctly after an upgrade completes.
- The dashboard now shows loading and reconnecting states instead of a blank or stale view while live updates reconnect.
- PowerShell compatibility validation results are no longer stale after a profile is regenerated.
- Fixed two MCP tool-dispatch defects.

### Security

- The dashboard server now sanitizes request-derived values before logging them, preventing forged log entries.

## [1.1.539] - 2026-09-15

### Added

- New library migration skills: moving Azure SDK code from Track 1 to Track 2, and migrating to federated OIDC token exchange.
- The .NET assessment now writes a discoverable `assessment/` folder alongside a bounded index, so a large assessment stays navigable instead of collapsing into one oversized document.

### Changed

- Updated the bundled TypeScript extender to 0.1.12.
- Oversized skills now load their deeper guidance from conditional reference files, so the up-front instructions stay small and the detail is pulled in only when it applies.
- The OWIN OAuth-to-JWT skill now covers Entra ID token validation and preserving bypass guards.
- Clarified the Current task file footer in the dashboard activity view.

### Fixed

- The PowerShell 5.1-to-7 upgrade scenario now resolves correctly as a skill.
- PowerShell compatibility scans now report accurate diagnostics and guidance when a PSSA profile fails.

## [1.1.514] - 2026-09-09

### Added

- Extenders can now extend a scenario they do not own, by contributing `scenarioExtension` skills to it.
- Extender sub-agents now ship inside the CLI plugin and the VS Code extension, so extender-contributed workers are available without a separate install.

### Changed

- Refreshed bundled front-end and tooling dependencies across the VS Code extension and the dashboard.

### Fixed

- MCP sampling is now bounded, so a host that never answers no longer stalls the request indefinitely.
- Cache-root failures are now attributed correctly when locating the Copilot CLI.
- Inputs to the dependency explanation relay are now validated.
- The YARP scaffold now uses aligned package versions and initializes its launch settings correctly.
- Plugin version lookup now works for the Agency plugin layout.
- Arrow-key handling in the dashboard's canvas sub-tabs now works as expected.

### Removed

- Reverted the pre-assessment build baseline added in 1.1.485; pre-existing build failures are no longer separated from upgrade failures.
- Reverted running batched review and the solution sweep outside the per-task loop; both run inside the loop again.

## [1.1.485] - 2026-09-03

### Added

- New PowerShell 5.1 to 7 upgrade scenario, backed by eight new skills covering compatibility scanning, analyzer-finding triage, Windows-only modules, removed snap-ins, WMI to CIM, Exchange Management Shell, event log to `Get-WinEvent`, and mechanical fixups.
- New `migrating-owin-authentication-handler-to-core` skill for porting custom OWIN authentication handlers to ASP.NET Core.
- The agent now captures a build baseline before assessment, so pre-existing build failures are no longer attributed to the upgrade.
- The PowerShell 5.1 to 7 scenario is now listed on the VS Code Marketplace listing.

### Changed

- Updated the embedded skills: shell-neutral command snippets and clearer NETSDK1045 guidance, a refreshed .NET version upgrade scenario, updates to the OWIN cookie, OAuth-to-JWT, and OpenID Connect migration skills, refreshed PowerShell SDK and MVC guidance, and clearer project build and SDK-style conversion steps.
- The Upgrade Dashboard now renders from a single React root, and its primary tab strip implements the full ARIA tabs pattern.
- Batched review and the solution sweep now run outside the per-task loop.
- Worker command execution is now bounded, and the orchestrator no longer re-waits indefinitely.
- The PostToolUse hook now matches only read tools.
- Updated the bundled TypeScript extender to 0.1.11 and the GitHub Copilot SDK to 1.0.11.

### Removed

- The `show_scenario_links` MCP App.

### Fixed

- Internal LLM calls now work in the GitHub Copilot App, so task start, scenario discovery, and skill ranking behave correctly there.
- Package-backed DLL references are now detected when the reference path is supplied through an MSBuild property indirection.
- packages.config to PackageReference conversion now preserves package consumption semantics.
- Task progress now counts every row in `tasks.md`, not just leaf rows.
- The Overview's task-breakdown note no longer reappears once a run has finished.
- The plugin PostToolUse hook no longer fires against a relative path outside the CLI.

## [1.1.441] - 2026-08-20

### Added

- New `managing-shared-database-schema` skill governing a SQL database that a legacy .NET Framework app and a new .NET app read and write at the same time during a side-by-side migration, covering schema ownership, expand-then-contract evolution, dual-write and backfill ordering, deployment ordering, and rollback.
- Cross-app cookie authentication upgrade option for side-by-side ASP.NET MVC migrations, offering both a shared-cookie and a remote-authentication path.
- The YARP proxy scaffold now wires up either auth-interop path, including Azure Data Protection key-ring packages, hardened proxy settings, and generated setup guidance.
- Cutover and teardown guidance for completing an EF6 Code First to EF Core migration.
- The VS Code extension now checks TypeScript extender prerequisites and reports what is missing.

### Changed

- Refreshed the .NET version upgrade scenario's planning rules, task breakdown hints, and post-completion guidance.
- Updated the data migration skills (EDMX to Code First, EF DbContext, EF6 Code First to EF Core) and the C# nullable-references skill.

### Fixed

- Hovered rows in the Live activity view are now readable under the host theme.
- Build failure state is now decided by a single predicate, so it is consistent everywhere the dashboard reports it.

## [1.1.404] - 2026-08-17

### Added

- Update .NET 11 breaking-change API compatibility.
- New Katana shared-cookie interoperability guidance for ASP.NET MVC migrations.
- Upgrade Dashboard now opens automatically in Copilot CLI and VS Code with a live overview, activity timeline, builds, Git details, rendered plan/task markdown, and durations.

### Changed

- The agent workflow now uses dedicated workers for scenario discovery, task breakdown, branch sync, and task reconciliation.
- YARP proxy scaffolding now enables forwarded headers, TLS-aware settings, and request limits by default.

### Fixed

- Canvas dashboard over-rendering, repeated filesystem rescans, ignored app theme, scenario metadata parsing, and journal ordering.
- MVC/Razor modernization missing application-relative views, splitting Razor tokens incorrectly, or misclassifying controllers in dependency graphs.
- Project and package conversion dropping assembly identity metadata or package version pins, and corrupting source during SDK-style conversion.
- Package and target-framework assessment losing package insights, suggesting downgrades for mixed-TFM solutions, or labeling unsupported packages as Unified.
- API and code dependency analysis missing moved/generic/multi-target API changes, mishandling Visual Basic dependencies, or reporting breaking changes from inactive `#if` regions.
- Windows and test migrations emitting invalid WinForms DPI settings, WinUI ContentDialog/CsWinRT changes, or non-atomic xUnit/MTP package replacements.
- Orchestrator state and MCP tool issues with stale repo facts, numeric task IDs, and lost ProjectUpgraded telemetry.

### Removed

- System skills superseded by dedicated agents: `branch-sync`, `plan-generation`, `scenario-discovery`, `state-management`, `task-execution`, `tasks-consistency`, and `token-usage-prediction`.

## [1.1.290] - 2026-08-03

### Added

- Suppport for modernization of JS/TS projects alongside .NET.
- New ARM64 migration scenario to assess, fix, and validate .NET projects for ARM64.

### Changed

- The plugin now retries MCP server launches instead of failing permanently, bounds its initialize handshake with a time budget, and terminates the full process tree when a MCP is abandoned.

### Fixed

- Project assessment returning empty when the common root is the filesystem root.
- Scenario filtering when a solution contains WebForms projects.
- Non-numeric task IDs being silently dropped from `tasks.md`.
- Improved assessment accuracy with fixes to API graph type indexing, `[Bind]` attribute token trimming, Django trait detection, and Azure Functions upgrade risk evaluation.

### Removed

- Deprecated `sub-agent-delegation` system skill (superseded by sub-agent token optimization).
- Unsupported Azure migration documentation.

## [1.1.247] - 2026-07-22

### Changed

- Increased the Upgrade MCP server startup timeout so its tools load reliably when the server is slow to start.

### Fixed

- Fixed an inverted SDK-style project guard that caused the Azure Functions upgrade analysis rule (`AzureFunctionsUpgrade.0001`) to be skipped.
- Fixed invalid JSON in the YARP scaffold `launchSettings.json` templates.

## [1.1.222] - 2026-07-16

### Changed

- **Skills**: Shortened the bundled .NET migration skill file paths to fit the plugin's 150-character path limit, and reorganized the task-execution system skill into reference files to satisfy skill-linting limits. Skill guidance and behavior are unchanged.

## Baseline 1.1.202 - 2026-07-15

This is the initial published baseline. It enumerates the skills and scenarios
shipping in this version; subsequent releases list changes relative to this baseline.

### Existing Skills

#### Cloud

- migrating-azure-functions-startup — Migrates Azure Functions projects from in-process Startup hooks (FunctionsStartup, IFunctionsHostBuilder) to the isolated worker model with Program.cs service registration.
- migrating-azure-functions-to-v2 — Migrates Azure Functions projects from legacy HostBuilder or in-process model to the modern Version 2.x pattern using IHostApplicationBuilder and Application Insights.

#### Common

- building-projects — Build tool selection and orchestration for .NET projects during modernization upgrades.
- converting-to-cpm — Converts .NET projects and solutions to NuGet Central Package Management (CPM) with Directory.Packages.props.
- converting-to-sdk-style — Converts legacy non-SDK-style .NET project files (.csproj, .vbproj, .fsproj) to modern SDK-style format while preserving target frameworks, dependencies, and build behavior.
- managing-legacy-dotnet-packages — Manages NuGet packages in old-style .NET Framework projects (.NET Framework 4.x).
- managing-package-references — Manages .NET package references and dependencies in project files.
- managing-target-frameworks — Manages target frameworks in .NET project files (.csproj, .vbproj, .fsproj).
- migrating-csharp-nullable-references — Enable nullable reference types in a C# project and systematically resolve all warnings.
- modernizing-csharp-version — Upgrade C# code to use newer C# language features.
- modifying-project-properties — Modifies .NET project properties in PropertyGroup elements within .csproj, .vbproj, and Directory.Build.props files.

#### Data

- migrating-edmx-to-code-first — Migrates Entity Framework 6 EDMX-based models (Database-First/Model-First) to EF Core Code-First.
- migrating-ef-dbcontext — Migrates Entity Framework DbContext registration from Global.asax/Startup to ASP.NET Core dependency injection in Program.cs.
- migrating-ef6-code-first-to-ef-core — Migrates Entity Framework 6 Code-First projects to EF Core.
- migrating-linq-to-sql-to-ef-core — Migrates LINQ to SQL (System.Data.Linq) data access layer to Entity Framework Core during .NET Framework to modern .NET upgrades.
- migrating-to-microsoft-data-sqlclient — Migrates .NET projects from System.Data.SqlClient to Microsoft.Data.SqlClient, handling package references, namespace updates, connection string encryption changes, and behavioral differences.

#### Desktop › WinForms

- building-winforms-applications — Structures WinForms applications with Designer-compatible patterns, proper code organization, and build/runtime compatibility.
- creating-winforms-custom-controls — Creates custom controls and UserControls for modern WinForms (.NET 6+).
- managing-winforms-async-apis — Adopts modern WinForms async APIs (.NET 9/10) including Control.InvokeAsync, Form.ShowAsync/ShowDialogAsync, and TaskDialog.ShowDialogAsync.
- managing-winforms-data-binding — Implements WinForms data binding patterns with BindingSource, INotifyPropertyChanged, validation, and master-detail scenarios.
- managing-winforms-designer-code — Governs WinForms Designer-generated code structure and InitializeComponent patterns.
- managing-winforms-high-dpi-layout — Implements WinForms high-DPI fluent layouts using TableLayoutPanel, FlowLayoutPanel, and DPI-aware design patterns.
- managing-winforms-mvvm — Implements MVVM pattern in WinForms applications (.NET 8+) with ViewModels, Commands, and DataContext.
- managing-winforms-rendering — Implements custom painting and rendering in WinForms using GDI and GDI+.

#### Libraries

- integrating-autofac-with-dotnet — Migrates Autofac dependency injection configuration from ASP.NET Framework to ASP.NET Core's hosting model while keeping Autofac as the DI container.
- migrating-adal-to-msal — Migrates deprecated ADAL (Microsoft.IdentityModel.Clients.ActiveDirectory) to MSAL (Microsoft.Identity.Client) for Azure AD authentication.
- migrating-aspnet-signalr — Migrates the obsolete ASP.NET SignalR (Microsoft.AspNet.SignalR) to ASP.NET Core SignalR (Microsoft.AspNetCore.SignalR) for real-time communication.
- migrating-autofac-to-dotnet-di — Removes Autofac entirely and migrates to ASP.NET Core built-in DI by mapping container registrations, lifetimes, and module patterns.
- migrating-azure-keyvault — Migrates from the deprecated Microsoft.Azure.KeyVault SDK to the modern Azure.Security.KeyVault client libraries (Secrets, Keys, Certificates).
- migrating-azure-servicebus — Migrates the deprecated WindowsAzure.ServiceBus to Azure.Messaging.ServiceBus for Azure Service Bus messaging.
- migrating-azure-storage — Migrates the deprecated WindowsAzure.Storage to the modern Azure SDK storage libraries (Azure.Storage.Blobs, Azure.Storage.Queues, Azure.Storage.Files.Shares, Azure.Data.Tables).
- migrating-bond-interfaces — Migrates from the obsolete Microsoft.Bond.Interfaces package to the unified Bond.CSharp SDK for Bond serialization.
- migrating-cosmosdb-bulk-executor — Migrates from the deprecated Microsoft.Azure.CosmosDB.BulkExecutor library to the built-in bulk execution support in Microsoft.Azure.Cosmos SDK.
- migrating-cryptography-namespaces — Migrates System.Security.Cryptography namespace usage from .NET Framework to modern .NET.
- migrating-data-edm-to-odata — Migrates the obsolete Microsoft.Data.Edm (OData v1–v3 EDM types) to Microsoft.OData.Edm for OData v4.
- migrating-data-odata-to-odata-core — Migrates the obsolete Microsoft.Data.OData (OData v1–v3) to Microsoft.OData.Core for OData v4 serialization.
- migrating-data-services-client — Migrates the obsolete Microsoft.Data.Services.Client (WCF Data Services) to Microsoft.OData.Client for OData v4 client access.
- migrating-documentdb-to-cosmos — Migrates from the deprecated Microsoft.Azure.DocumentDB SDK (V2) to the modern Microsoft.Azure.Cosmos SDK (V3) for Azure Cosmos DB.
- migrating-newtonsoft-to-system-text-json — Migrates .NET projects from Newtonsoft.Json to System.Text.Json, updating package references, code files, and handling API differences.
- migrating-owin-cookie-auth — Migrates legacy OWIN cookie authentication (Microsoft.Owin.Security.Cookies) to ASP.NET Core cookie authentication (Microsoft.AspNetCore.Authentication.Cookies).
- migrating-owin-oauth-to-jwt — Migrates legacy OWIN OAuth bearer authentication (Microsoft.Owin.Security.OAuth) to ASP.NET Core JWT Bearer authentication (Microsoft.AspNetCore.Authentication.JwtBearer).
- migrating-owin-openid-connect — Migrates legacy OWIN OpenID Connect authentication (Microsoft.Owin.Security.OpenIdConnect) to ASP.NET Core OpenID Connect (Microsoft.AspNetCore.Authentication.OpenIdConnect).
- migrating-powershell-sdk — Migrates the legacy System.Management.Automation (PowerShell SDK) references from obsolete .NET Framework (Windows PowerShell 5.1) to modern .NET (PowerShell 7+).
- migrating-razorengine-to-razorlight — Migrates the deprecated RazorEngine to RazorLight for Razor template rendering outside of MVC.
- migrating-semantic-kernel-to-agents — Migrates .NET projects from Microsoft Semantic Kernel Agents (Microsoft.SemanticKernel.Agents) to Microsoft Agent Framework (Microsoft.Agents.AI).
- migrating-spa-services-to-spa-proxy — Migrates ASP.NET Core projects from the obsolete Microsoft.AspNetCore.SpaServices.Extensions to Microsoft.AspNetCore.SpaProxy for Angular and React SPAs.
- migrating-system-spatial — Migrates the obsolete System.Spatial (OData v1–v3 spatial types) to Microsoft.Spatial for OData v4.
- migrating-to-msmq-messaging — Migrates .NET projects from System.Messaging to MSMQ.Messaging for .NET Core compatibility.
- migrating-webapi-cors — Migrates legacy ASP.NET Web API CORS (Microsoft.AspNet.WebApi.Cors) to ASP.NET Core CORS (Microsoft.AspNetCore.Cors).
- migrating-webapi-odata — Migrates legacy ASP.NET Web API OData (Microsoft.AspNet.WebApi.OData) to ASP.NET Core OData (Microsoft.AspNetCore.OData).

#### Testing

- generating-upgrade-test-baseline — Generates behavior-locking tests before a .NET upgrade using the external dotnet-test plugin.
- managing-dotnet-test-installation — Installs the external dotnet-test plugin when its test-generation agent is unavailable.

#### Web › ASP.NET

- migrating-global-asax — Migrates Global.asax application lifecycle events to ASP.NET Core middleware, startup configuration, and Program.cs.

#### Web › MVC

- migrating-aspnet-framework-to-core — Orchestrates migration of ASP.NET Framework (System.Web) MVC and WebAPI projects to ASP.NET Core.
- migrating-aspnet-identity — Migrates ASP.NET MVC Identity to ASP.NET Core Identity, updating IdentityDbContext, UserManager, SignInManager, authentication middleware, and OWIN cleanup.
- migrating-mvc-authentication — Migrates ASP.NET MVC and Web API authentication and authorization to ASP.NET Core, covering Forms Authentication, Membership providers, Windows Authentication, token-based auth, authorization rules, and anti-forgery tokens.
- migrating-mvc-bundling — Migrates ASP.NET MVC bundling and minification from System.Web.Optimization to direct script/link tags in ASP.NET Core Razor views.
- migrating-mvc-configuration — Migrates ASP.NET Framework Web.config configuration to ASP.NET Core appsettings.json and IConfiguration/IOptions patterns.
- migrating-mvc-content-negotiation — Migrates ASP.NET Web API content negotiation and formatters to ASP.NET Core equivalents.
- migrating-mvc-controllers — Migrates ASP.NET Framework controllers and action results to ASP.NET Core equivalents, covering both MVC (Controller) and WebAPI (ApiController) patterns.
- migrating-mvc-dependency-injection — Migrates dependency injection configuration from ASP.NET Framework MVC and WebAPI projects to ASP.NET Core built-in DI or modernized third-party container integration.
- migrating-mvc-filters — Migrates ASP.NET MVC global filters (GlobalFilterCollection, HandleErrorAttribute, FilterConfig) to ASP.NET Core exception handling middleware and filter pipeline.
- migrating-mvc-http-pipeline — Migrates ASP.NET Framework HttpModules, HttpHandlers, and Global.asax events to ASP.NET Core middleware and endpoints.
- migrating-mvc-httpcontext — Migrates ASP.NET Framework HttpContext, Request, and Response usage to ASP.NET Core equivalents.
- migrating-mvc-logging — Migrates ASP.NET Framework logging and diagnostics to ASP.NET Core built-in logging abstractions, error handling middleware, and health checks.
- migrating-mvc-model-binding — Migrates ASP.NET Framework model binding to ASP.NET Core, including binding source attributes, custom model binders, value providers, and over-posting protection.
- migrating-mvc-razor-views — Migrates ASP.NET MVC Razor views to ASP.NET Core by converting HtmlHelpers to TagHelpers, child actions to ViewComponents, and updating layout infrastructure.
- migrating-mvc-routing — Converts ASP.NET MVC RouteCollection-based routing to ASP.NET Core endpoint routing with MapControllerRoute in Program.cs.
- migrating-mvc-session-state — Migrates ASP.NET Framework session state, TempData, and application state to ASP.NET Core equivalents.
- migrating-mvc-static-files — Migrates ASP.NET MVC static file serving and virtual path providers to ASP.NET Core conventions.
- migrating-mvc-system-web-adapters — Provides System.Web Adapters overlay guidance for incremental ASP.NET Framework to ASP.NET Core migration.
- migrating-mvc-validation — Migrates ASP.NET Framework validation to ASP.NET Core including data annotations, custom ValidationAttribute classes, ModelState handling, client-side unobtrusive validation, and FluentValidation integration.
- migrating-owin-to-aspnet-core — Migrates OWIN/Katana middleware, authentication, pipeline components, and SignalR 2.x to native ASP.NET Core equivalents.
- scaffolding-yarp-proxy-project — Scaffolds a new ASP.NET Core project with YARP reverse proxy alongside an existing .NET Framework MVC or WebAPI project for incremental side-by-side migration.

#### Web › WCF

- migrating-wcf-to-corewcf — Migrates server-side WCF services from .NET Framework to CoreWCF for .NET 6+.

#### Web › Web Forms

- managing-blazor-server-authentication — Manages authentication in Blazor Server applications with ASP.NET Core Identity.
- managing-blazor-server-data-access — Manages data access and state in Blazor Server applications.
- migrating-webforms-to-blazor-server — Migrates ASP.NET Web Forms applications to Blazor Server using Blazor patterns.

### Existing Scenarios

- .NET Framework Version Upgrade — Upgrade .NET Framework projects to .NET Framework 4.8.1 (net481), staying on full .NET Framework without migrating to modern .NET (net8.0+).
- .NET Version Upgrade — Upgrade .NET projects to newer .NET versions, including guidance on current release status, support lifecycle (LTS/STS), and recommended upgrade targets.
- Aspire Integration — Adds Aspire orchestration to an existing repository for inner-loop development and optional Azure deployment readiness.
- Aspire Version Upgrade — Upgrade existing Aspire projects to a newer Aspire version.
- Azure Functions Upgrade — Upgrade Azure Functions project from in-process model to isolated worker model.
- Azure Migrate — Migrates applications to Azure cloud services by starting an app modernization migration session.
- Newtonsoft.Json Migration — Migrates .NET projects from Newtonsoft.Json to System.Text.Json.
- NuGet Package Upgrade — Upgrade one or more NuGet packages from their current version to a target version across a project, several projects, a folder, a solution, or the whole repository.
- SDK-Style Conversion — Converts legacy .NET projects to SDK-style project format.
- Semantic Kernel to Agents Framework — Migrates .NET projects from Semantic Kernel to the Microsoft Agents Framework.
- SqlClient Migration — Migrates .NET projects from System.Data.SqlClient to Microsoft.Data.SqlClient.
- Web Forms to Blazor Upgrade — Upgrade ASP.NET Web Forms projects to modern .NET.
- WinForms Feature Adoption — Adopts modern WinForms features in .NET 8+ applications including dark mode (Application.SetColorMode, SystemColors), async APIs (Control.InvokeAsync, Form.ShowDialogAsync, TaskDialog.ShowDialogAsync), and MVVM patterns (ViewModels, INotifyPropertyChanged, Commands, DataContext).
