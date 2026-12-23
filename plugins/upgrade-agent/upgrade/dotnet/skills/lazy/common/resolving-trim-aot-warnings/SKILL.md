---
name: resolving-trim-aot-warnings
description: >
  Resolves .NET trimming, Native AOT, and single-file analyzer warnings (IL2xxx, IL3xxx) and
  guides Native AOT and trimming compatibility adoption. Use when a build or publish emits IL2026,
  IL2050, IL2057, IL2067, IL2070, IL2072, IL2075, IL2080, IL2087, IL2091, IL2104, IL3000, or
  IL3050 diagnostics, when asked to make a .NET project AOT-compatible, enable IsAotCompatible
  or trim/AOT analyzers, add DynamicallyAccessedMembers annotations, or fix reflection and
  serialization code for trimming. Not for binary-size tuning, performance profiling, or
  publishing native deployment artifacts.
metadata:
  traits: .NET|CSharp|VisualBasic|DotNetCore
  discovery: lazy
---

# Resolving Trim and Native AOT Warnings

Resolve trimming (`IL2xxx`), Native AOT (`IL305x`), and single-file (`IL300x`) analyzer warnings
within the requested projects, APIs, or active upgrade task. Do not chase warnings originating in
third-party dependencies or rewrite unrelated subsystems.

## Opt in only when requested or scoped

During a general upgrade, do not add trim or AOT analyzer properties unless the user explicitly
requested compatibility analysis or the active scenario is AOT adoption. Preserve existing opt-ins
and analyzer settings unless a change is separately approved.

Select the property that matches the project role:

- **Library declaring compatibility**: `<IsAotCompatible>true</IsAotCompatible>` declares Native
  AOT compatibility and enables `IsTrimmable`, `EnableTrimAnalyzer`, `EnableAotAnalyzer`, and
  `EnableSingleFileAnalyzer`. Use `<IsTrimmable>true</IsTrimmable>` when only trim compatibility
  is requested.
- **Application or diagnostic-only analysis**: Use `<EnableTrimAnalyzer>true</EnableTrimAnalyzer>`,
  `<EnableAotAnalyzer>true</EnableAotAnalyzer>`, or
  `<EnableSingleFileAnalyzer>true</EnableSingleFileAnalyzer>` to surface diagnostics without
  declaring library compatibility.
- **Never set `<PublishAot>true</PublishAot>`** merely to turn on analyzers — `PublishAot` is a
  deployment decision, not an analyzer switch.

Condition analyzer properties on supported target frameworks (`net7.0+`, or `net8.0+` for current
non-EOL targets, for `IsAotCompatible` and `EnableAotAnalyzer` — avoids `NETSDK1210`; `net6.0+`
for `EnableSingleFileAnalyzer` — avoids `NETSDK1211`, and for `IsTrimmable` and
`EnableTrimAnalyzer` — avoids `NETSDK1212`):

```xml
<PropertyGroup>
  <IsAotCompatible Condition="$([MSBuild]::IsTargetFrameworkCompatible('$(TargetFramework)', 'net8.0'))">true</IsAotCompatible>
</PropertyGroup>
```

For multi-targeting projects that include legacy targets (`netstandard2.0`, `net472`, `net5.0`,
`net6.0`), add only the internal target-conditional annotation polyfills shared source uses — see
[annotation polyfills](ref/polyfills.md) — and compile every target framework.

## Diagnose and iterate

1. Build each affected target framework **non-incrementally** using the build tool
   `building-projects` selected (`dotnet build <project> -f <tfm> --no-incremental`, or
   `msbuild /restore /t:Rebuild` for Visual Studio MSBuild) and collect all `IL2xxx`/`IL3xxx`
   diagnostics with source locations, including warnings promoted to errors. Incremental builds
   can skip analyzers on unchanged files and appear falsely clean; keep every later rebuild and
   validation build non-incremental too.
2. Inspect affected source and project configuration for pre-existing IL suppressions (`#pragma`,
   `[SuppressMessage]`, `[UnconditionalSuppressMessage]`, `<NoWarn>`,
   `SuppressTrimAnalysisWarnings`, `SuppressAotAnalysisWarnings`, `.editorconfig`,
   `.globalconfig`), because suppressed sites may not appear in build output.
3. Group diagnostics by code, fix the innermost source of each warning pattern in small batches,
   and rebuild non-incrementally so cascading caller warnings surface early. Repeat until no
   fixable IL warnings remain or remaining sites require a decision.
4. If a warning originates inside a third-party dependency you cannot edit, identify the package
   and report the blocker rather than editing vendor code or counting the warning as fixed.

| Warning | Triage |
|---|---|
| `IL2026`, `IL3050` | Caller invokes an API marked `RequiresUnreferencedCode` (RUC) or `RequiresDynamicCode` (RDC). |
| `IL2067`, `IL2070`, `IL2072`, `IL2075`, `IL2080`, `IL2087` | A `Type` or type-name flow lacks the required `DynamicallyAccessedMembers` (DAM) annotation. |
| `IL2091` | A generic type argument's DAM flags must be a superset of the callee's constraint. |
| `IL2057` | `Type.GetType` receives a string the trimmer cannot statically resolve. |
| `IL2050` | COM marshalling on a P/Invoke cannot be verified trim-safe. |
| `IL3000` | `Assembly.Location` returns empty in single-file deployments; use a deployment-safe alternative or `RequiresAssemblyFiles`. |
| `IL2104` | Assembly-level publish summary; expand individual sites with `-p:TrimmerSingleWarn=false`. |

## Fix strategies (in priority order)

### 1. Source-generated APIs

Prefer `System.Text.Json` source generation over reflection-based overloads. Derive a partial
class from `JsonSerializerContext` and register each model with `[JsonSerializable(typeof(...))]`
(`JsonSerializerContext` is a base class, never an attribute). Copy existing options before
configuring or locking them. Keep caller resolvers that are trim/AOT-safe, including their
modifiers. If a resolver depends on reflection, port its customizations to generated metadata
or report a blocker; never silently replace it with the generated context. The example requires
`System.Text.Json` 8.0 or later (inbox on `net8.0+`, otherwise the package). With an older
serializer, use the generated `context.<Type>` overloads only when callers supply no resolver
customizations; otherwise report a blocker or get approval for a package upgrade.

```csharp
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Text.Json.Serialization.Metadata;

internal sealed record Weather(string City, int TemperatureC);

[JsonSerializable(typeof(Weather))]
internal partial class AppJsonContext : JsonSerializerContext
{
}

internal static class WeatherJson
{
    internal static Weather? RoundTrip(Weather weather, JsonSerializerOptions existingOptions)
    {
        var options = new JsonSerializerOptions(existingOptions);
        options.TypeInfoResolver ??= AppJsonContext.Default;
        options.MakeReadOnly();
        var typeInfo = (JsonTypeInfo<Weather>)options.GetTypeInfo(typeof(Weather));
        var json = JsonSerializer.Serialize(weather, typeInfo);
        return JsonSerializer.Deserialize(json, typeInfo);
    }
}
```

Accessible external types with compatible metadata can be registered on the context. For external
types that do not source-generate cleanly (for example Azure SDK `ResponseError`), prefer
`IJsonModel<T>` when the package implements it, or write a custom `JsonConverter<T>` registered
via `[JsonSourceGenerationOptions]`. Always compare a representative round trip against original
behavior (options, naming policy, converters, polymorphism, serialized shape, and deserialized
values); a clean compile alone does not prove equivalence.

For supported C# configuration binding sites, enable
`<EnableConfigurationBindingGenerator>true</EnableConfigurationBindingGenerator>` and verify the
generator intercepts those calls and preserves bound values (not every binding call shape is
intercepted). Use `LoggerMessage` or `GeneratedRegex` source generators when those APIs emit IL
warnings.

**Visual Basic note**: The `System.Text.Json`, configuration-binding, `LoggerMessage`, and
`GeneratedRegex` source generators are C#-only, and Visual Basic cannot consume `ref struct`
types such as `Utf8JsonReader` (including overriding `JsonConverter<T>.Read`). In Visual Basic
projects, prefer `JsonDocument`/`JsonNode` deserialization with `Utf8JsonWriter` serialization
(or a small C# helper library for source-generated contexts and converters), explicit
configuration key reads, and `[DynamicallyAccessedMembers]` annotations (translating needed
legacy polyfills from `ref/polyfills.md` to Visual Basic syntax).

### 2. Annotate type flows

Apply `[DynamicallyAccessedMembers]` with the narrowest `DynamicallyAccessedMemberTypes` flags
actually reflected (avoid `All` by default) across parameters, returns, fields, properties, and
generic parameters. Propagate annotations outward to callers so each caller's flags are a superset
of the callee's. External types cannot be annotated directly. Before a new DAM requirement reaches
a **public** API, apply the public-contract approval rule in strategy 4.

### 3. Refactor opaque reflection

Prefer statically known types, generic constraints, or explicit construction/dispatch over
`Type.GetType` string lookup and unconstrained reflection. Break flows that drop annotations
through boxing — `object[]` parameter bags, untyped dictionaries/lists, interface indirection, or
boxing getters — by passing a dedicated typed, annotated parameter or field while keeping
behavior identical. Leave out-of-scope APIs unchanged.

### 4. Propagate incompatibility only as a last resort

When no compatible implementation exists, annotate the method with the matching contract and an
actionable message: `[RequiresUnreferencedCode]` for trimming hazards, `[RequiresDynamicCode]` for
dynamic-code/AOT hazards, or `[RequiresAssemblyFiles]` for single-file `Assembly.Location`
hazards. These are distinct contracts, not fixes or substitutes for one another.

Before adding any new **public** DAM, RUC, RDC, or `RequiresAssemblyFiles` contract, stop and get
user approval — it imposes new requirements or warnings on downstream callers. In an upgrade
scenario, record that approval in `scenario-instructions.md`; outside a scenario, confirm
explicitly with the user before applying it.

## Suppression and approval

Do not suppress IL warnings on your own initiative. Exhaust strategies 1–4 first, including the
public-contract decision. If only suppression remains, report the warning code, site, and why it
cannot be fixed, and ask for a decision.

All of these mechanisms count as suppressions and require scoped approval:

- `#pragma warning disable`, `<NoWarn>`, `[SuppressMessage]`, `[UnconditionalSuppressMessage]`
- `<SuppressTrimAnalysisWarnings>true</SuppressTrimAnalysisWarnings>`,
  `<SuppressAotAnalysisWarnings>true</SuppressAotAnalysisWarnings>`
- Lowering IL rule, category, or analyzer severity (for example to `none`, `silent`, or
  `suggestion`) in `.editorconfig` or `.globalconfig`
- Removing or setting `IsAotCompatible`, `IsTrimmable`, `EnableTrimAnalyzer`,
  `EnableAotAnalyzer`, `EnableSingleFileAnalyzer`, `RunAnalyzers`, or `RunAnalyzersDuringBuild`
  to `false`

Proceed only with approval scoped to the specific IL codes, sites, or trim/AOT hazard — recorded
in `scenario-instructions.md` when running in an upgrade scenario, or explicitly confirmed by the
user otherwise. Generic consent to suppress unfixable warnings, or approval for unrelated codes,
does not identify trim/AOT hazards and is insufficient. Before acting, confirm once with these
consequences:

- `#pragma` and `[SuppressMessage]` hide build diagnostics, but the trimmer/AOT compiler re-emits
  them at publish; a library's `<NoWarn>` does not silence a consuming app's publish.
- An app's `<NoWarn>`, `SuppressTrimAnalysisWarnings`, `SuppressAotAnalysisWarnings`, and
  `[UnconditionalSuppressMessage]` can hide real hazards at publish and from consumers if the
  safety invariant is wrong.

For a **verified-safe** site, recommend `[UnconditionalSuppressMessage]` on the narrowest member
with a `Justification` stating the invariant that makes the site safe. For a known hazard, prefer
an honest RUC/RDC contract; offer suppression only if the user explicitly accepts that hazard,
with a `Justification` stating the accepted hazard rather than a false safety claim.

Use the exact approved mechanism without switching it, and leave pre-existing suppressions as-is.
Record every new approved suppression (code, site, mechanism, and safety invariant or accepted
hazard) as **suppressed with approval** in the task's `progress-details.md` (or in the final
summary when running outside an upgrade scenario). Never count an approved suppression as fixed.

## Upgrade-specific checks

- **.NET 8+**: Reflection-based `System.Text.Json` is disabled by default under `PublishTrimmed`
  and `PublishAot`.
- **.NET 10**: DAM annotations were removed from some configuration binder and
  `DefaultValueAttribute` paths; prefer `<EnableConfigurationBindingGenerator>true</EnableConfigurationBindingGenerator>`
  where supported.
- **Reflection serializers and shared source**: `Newtonsoft.Json` and `XmlSerializer` are not
  generally trim/AOT-safe. Edits to shared `.projitems` files affect every importing project —
  verify all consumers build cleanly.

## Validate and report

Build **all** affected target frameworks non-incrementally and run affected tests. Before counting
zero warnings as clean, verify the required analyzers ran for each target being analyzed. Check
effective MSBuild settings for the build configuration and target framework, including imports:
`RunAnalyzers` and `RunAnalyzersDuringBuild` must not disable analysis, and the required trim/AOT
analyzer switches must be enabled. If the required analyzers were skipped or their execution
cannot be confirmed, report **build-analyzer result not verified** with the reason. Do not override
existing settings without approval. Every build IL diagnostic must be fixed, covered by a
recorded scoped approval, or reported as blocked.

If the project **already** configures `PublishAot` or `PublishTrimmed`, run a local-only
diagnostic publish for each applicable target framework and runtime identifier using its
configured settings, passing `-p:TrimmerSingleWarn=false` on the command line (without altering
saved project or profile files) so `IL2104` expands individual warnings:

```sh
dotnet publish <project> -f <tfm> -r <rid> -c <configuration> -p:TrimmerSingleWarn=false
```

This publish exists solely to collect warnings: never invoke a publish profile, target, or custom
publish hook that may deploy externally or whose side effects are unknown. Select a `.pubxml`
profile with `-p:PublishProfile=<name>` only when it is established as local-only (writes solely
to a local folder). If no safe local-only publish path is established, or tooling/restore prevents
publishing, skip publishing and report **publish not verified** with the reason. Treat
first-party warnings that appear only at publish like build warnings: remediate them under the
strategies and approval rules above, then rebuild and republish.

If the project uses neither `PublishAot` nor `PublishTrimmed`, report
**publish not verified** separately from the build-analyzer result — build analyzers do not
establish whole-program or dependency trim/AOT safety.

In every case, a warning re-emitted under an approved build-only mechanism remains
**still emitted**; do not hide it by changing the approved mechanism. Report four separate
buckets: **fixed**, **suppressed with approval**, **still emitted** (with reason), and
**pre-existing suppressions found**. In a task executor return, keep the trim/AOT inventory to
bucket counts, pending decisions, publish-verification status, and the `progress-details.md` path
(alongside the executor's required return fields) rather than repeating every site inline. Never
claim the result is clean while any bucket other than **fixed** is non-empty.
