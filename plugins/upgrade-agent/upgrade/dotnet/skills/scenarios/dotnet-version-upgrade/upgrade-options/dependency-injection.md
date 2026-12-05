# Dependency Injection

**Category**: Modernization
**Plan impact**: No

**Applicable when**:
- A third-party IoC container is in use:
  - Autofac
  - Unity / Microsoft.Unity
  - Ninject
  - Castle Windsor
  - StructureMap
  - Simple Injector
- OR: custom `IDependencyResolver` (MVC) or `IHttpControllerActivator` (WebAPI) detected

**Not applicable when**:
- No DI container detected (using `new`, service locator, or static factories)
- Already using `Microsoft.Extensions.DependencyInjection`
- Container is only used for a small number of registrations with no
  container-specific features (decorators, named registrations, lifetime scopes, etc.)

**Default logic**:
- Recommend **Keep Existing** when the container's own features are used heavily, any of:
  - Decorators
  - Child/nested lifetime scopes
  - More than 10 keyed or named registrations
  - Property injection into more than 10 types, not counting Web Forms pages and user
    controls: the framework creates those, so the container can only fill their
    properties, and after the upgrade they take services through `@inject` or the
    constructor either way

  Moving these rewrites the service wiring, which reaching the target does not need. A
  container module (Autofac `Module`, `RegisterModule`) only groups registrations and is
  not heavy use by itself; count only the features above that its registrations use.
  Evidence: the assessment does not flag container APIs, so run one text search of the
  solution's source for `RegisterDecorator`, `RegisterGenericDecorator`, `BeginLifetimeScope`,
  `.Keyed<`, `.Keyed(`, `.Named<`, `.Named(` and `PropertiesAutowired` (Autofac; for another
  container, its equivalents, e.g. StructureMap `DecorateAllWith` and `GetNestedContainer`,
  Unity `CreateChildContainer`, Ninject `[Inject]` properties; when its equivalents are not
  known, the counts are unknown), reading only `.cs`/`.vb` files, skipping `bin`, `obj`, `packages` and
  `node_modules`, and returning per-file counts of matching lines, not the lines. Only when it finds
  `PropertiesAutowired`, or 1 to 10 keyed or named lines, run one more search of the same
  files for the matched terms that, unlike other planning searches, returns the matching
  lines with the two lines before each: one line can register a whole assembly. A scan of controllers
  (`RegisterControllers`, `RegisterApiControllers`) does not count, since each controller is
  ported anyway; any other assembly scan (`RegisterAssemblyTypes` and the like), a keyed,
  named or property-injection registration inside a loop, or a match whose registration call
  is not in view, makes
  that count unknown, which recommends **Keep Existing** with a rationale saying the
  registrations or injected types were not counted.
- Otherwise recommend **Migrate to Built-in DI** — .NET Core's built-in DI is the
  standard, and a container used for plain registrations is replaced without major
  effort, removing a dependency.

**Options**:
- **Migrate to Built-in DI Container** *(default without heavy container use)* — migrates to
  `Microsoft.Extensions.DependencyInjection`. Standard for .NET Core. Seamless
  framework integration.
- **Keep Existing IoC Container** — retains current container with adapter package
  for .NET Core integration. Preserves container-specific features.

**Stored as**: `Upgrade Options > Modernization > Dependency Injection`

**Affects**: Phase 4 approach in `migrating-aspnet-framework-to-core` skill, which
`aspnet-di-migration` satellite mode is used during execution.
