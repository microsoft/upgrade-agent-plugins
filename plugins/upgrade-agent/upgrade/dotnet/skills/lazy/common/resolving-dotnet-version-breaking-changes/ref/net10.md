# .NET 10 Non-API, Infrastructure, and Security Breaking Changes

Reference for upgrades crossing `.NET 9` to `.NET 10`. Complement to `API.0001`–`API.0003` findings
from assessment.

## Contents

- [Containers, Deployment, and Interop](#containers-deployment-and-interop)
- [SDK, MSBuild, and NuGet](#sdk-msbuild-and-nuget)
- [ASP.NET Core and Microsoft.OpenApi v2.x](#aspnet-core-and-microsoftopenapi-v2x)
- [Core Libraries and Desktop (WinForms / WPF)](#core-libraries-and-desktop-winforms--wpf)
- [Security-Critical Fix Rules](#security-critical-fix-rules)

## Containers, Deployment, and Interop

### Default container images moved from Debian to Ubuntu 24.04 (`noble`)

Debian-based .NET 10 images are no longer shipped; default tags (`mcr.microsoft.com/dotnet/*:10.0`)
are Ubuntu 24.04. Check `Dockerfile` `apt-get` package names/versions, Debian-specific tags, and
custom base layers.

### OpenSSL 1.1.1+ required on Unix and env var renames

- Unix deployments require OpenSSL 1.1.1 or later; OpenSSL primitives are not supported on macOS.
- Rename `CLR_OPENSSL_VERSION_OVERRIDE` to `DOTNET_OPENSSL_VERSION_OVERRIDE`, update ICU override
  to `DOTNET_ICU_VERSION_OVERRIDE`, and remove obsolete `NUGET_ENABLE_ENHANCED_HTTP_RETRY`.

### HTTP/3 disabled by default when trimming or NativeAOT

When `<PublishTrimmed>true</PublishTrimmed>` or `<PublishAot>true</PublishAot>` is enabled, the
trimmer strips HTTP/3 implementation code. Restore HTTP/3 support explicitly with
`<Http3Support>true</Http3Support>` in the project file.

### Interop and runtime layout

- **COM `IDispatchEx` to `IReflect`:** Casting an `IDispatchEx` COM object to `IReflect` fails; use
  `dynamic` or explicit COM interfaces.
- **`InlineArray` explicit `StructLayout.Size`:** Specifying an explicit `Size` on an `[InlineArray]`
  struct now fails type loading at run time.
- **Single-file native search paths:** P/Invokes specifying `[DefaultDllImportSearchPaths]` without
  `DllImportSearchPath.AssemblyDirectory` no longer search the executable directory.

## SDK, MSBuild, and NuGet

- **`NU1510` pruned direct references:** Remove explicit `<PackageReference>` items for packages
  pruned because they are included in the shared framework (or condition them for older TFMs).
- **`PackageReference` without `Version` errors:** Every non-CPM `<PackageReference>` must specify a
  `Version` attribute.
- **`DefineConstants` not available at evaluation time:** MSBuild conditions evaluated before targets
  run can no longer rely on SDK-added TFM `DefineConstants`; use `TargetFramework` or
  `TargetFrameworkIdentifier` conditions instead.
- **`dotnet new sln` defaults to `.slnx`:** Pass `--format sln` in automation scripts that expect
  classic `.sln`.
- **Other SDK/NuGet changes:** `dotnet restore` audits transitive packages; HTTP sources error in
  `dotnet package list`/`search`; `dotnet watch` and CLI diagnostics write to stderr; `--interactive`
  defaults to `true` in interactive sessions (pass `--interactive false` in scripts); `dnx.ps1` and
  `project.json` support removed; SHA-1 deprecated in `dotnet nuget sign`;
  `EnableDynamicNativeInstrumentation` defaults to `false` for code coverage.

## ASP.NET Core and Microsoft.OpenApi v2.x

### `Microsoft.OpenApi` v2.x API changes (not in BCL manifest)

`Microsoft.AspNetCore.OpenApi` 10 pulls in `Microsoft.OpenApi` 2.x, which breaks OpenAPI document
transformers and direct model manipulation:

- **Namespaces removed:** `Microsoft.OpenApi.Models` and `Microsoft.OpenApi.Any` are removed; all
  model types move to `using Microsoft.OpenApi;`.
- **`OpenApiString` / `OpenApiAny` removed:** Replace with `System.Text.Json.Nodes.JsonNode` (for
  example `JsonNode.Parse("\"1.0\"")`).
- **`OpenApiSecurityScheme.Reference` replaced:** Construct `new OpenApiSecuritySchemeReference("id", null)`
  and use `List<string>` (not `string[]`) for security requirement scopes.
- **Nullable collections & interfaces:** Null-check or initialize `operation.Responses`,
  `operation.Parameters`, `document.Components`, and `SecuritySchemes` (`IOpenApiSecurityScheme`).
- **`OpenApiSchema.Nullable` removed:** OpenAPI 3.1 uses JSON Schema type arrays; drop `.Nullable = false`.

### Deprecated OpenAPI MSBuild properties and packages

- Remove `<IncludeOpenAPIAnalyzers>` from project files.
- `Microsoft.Extensions.ApiDescription.Client` (`OpenApiReference` / `dotnet openapi`) is
  deprecated.

## Core Libraries and Desktop (WinForms / WPF)

- **`System.Linq.Async` vs built-in `System.Linq.AsyncEnumerable`:** Remove direct `System.Linq.Async`
  references (or upgrade to v7.0.0); if pulled in transitively, add
  `<ExcludeAssets>compile</ExcludeAssets>`, and rename `SelectAwait` calls to `Select` where
  applicable.
- **SIGTERM default handler removed:** Console/container apps without Generic Host or ASP.NET Core
  that rely on `AppDomain.ProcessExit` or `AssemblyLoadContext.Unloading` must register a
  `PosixSignalRegistration` and **retain it for the application's lifetime** (for example
  `using var sigterm = PosixSignalRegistration.Create(PosixSignal.SIGTERM, _ => Environment.Exit(0));`
  scoped to `Main`, disposed only on exit) — discarding the return value allows garbage collection
  to finalize and unregister the handler before shutdown.
- **WPF XAML breaking changes:** Remove empty `<Grid.ColumnDefinitions/>` and
  `<Grid.RowDefinitions/>` elements (now build errors). Audit `DynamicResource` references in XAML —
  invalid targets or non-dependency-property contexts now crash at run time instead of being ignored.
- **WinForms / `System.Drawing`:** Some GDI+ errors now throw `ExternalException` instead of
  `OutOfMemoryException` (catch `ExternalException` alongside `OutOfMemoryException`).

## Security-Critical Fix Rules

- **`SYSLIB0058` (`SslStream` cipher properties):** When migrating to `SslStream.NegotiatedCipherSuite`,
  preserve any weak-cipher rejection checks (such as RC4, 3DES, NULL) rather than deleting them.
- **`XmlSerializer` and `[Obsolete]` properties:** `[Obsolete]` properties are now serialized by
  default. Audit obsolete properties for secrets, credentials, or PII and add `[XmlIgnore]` where
  exclusion is required.
- **`Uri` length limits removed:** If `Uri` construction previously acted as an input-length gate on
  untrusted strings, add an explicit length check before constructing `Uri`.
- **`IExceptionHandler.TryHandleAsync` returning `true`:** Suppresses exception diagnostics
  middleware telemetry. Ensure handlers emit security-relevant audit/monitoring events (auth or
  authorization failures) before returning `true`.
- **`SYSLIB0058`–`SYSLIB0062`:** Replace `Rfc2898DeriveBytes` constructors with static
  `Rfc2898DeriveBytes.Pbkdf2(...)` (`SYSLIB0060`) and `SystemEvents.EventsThreadShutdown` with
  `AppDomain.ProcessExit` (`SYSLIB0059`).
