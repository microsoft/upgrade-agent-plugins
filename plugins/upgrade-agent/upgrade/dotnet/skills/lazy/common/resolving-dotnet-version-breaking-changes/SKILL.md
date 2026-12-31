---
name: resolving-dotnet-version-breaking-changes
description: >
  Resolves non-API, silent-runtime, infrastructure, SDK, ASP.NET Core, desktop, mobile, and
  security-critical breaking changes when upgrading modern .NET projects across .NET 8 to 9, 9 to
  10, or 10 to 11. Use when upgrading to net9.0, net10.0, or net11.0; checking x86-64-v2 hardware
  requirements, SYSLIB0054-SYSLIB0066, EditContext.Validate/ValidateAsync, Blazor BL0011-BL0016,
  automatic CSRF protection middleware, QuickGrid or Virtualize changes, Microsoft.OpenApi v2 or
  v3, double-to-decimal rounding or saturating casts, NU1510 shared-framework pruning, VSTest
  Newtonsoft.Json removal, Terminal Logger, zlib or Debian-to-Ubuntu container images, WFO1000,
  WPF XAML errors, or .NET 11 mobile CoreCLR/Android API 24 changes. Not for .NET Framework
  migrations.
metadata:
  traits: .NET|CSharp|VisualBasic|DotNetCore
  discovery: lazy
---

# Resolving .NET 9, 10, and 11 Breaking Changes

Handles breaking changes introduced in `.NET 9`, `.NET 10`, and `.NET 11` that Roslyn API-catalog
scanning cannot detect (hardware baselines, container images, SDK/MSBuild behavior, XAML/Blazor
analyzers, raw numeric casts, and security-sensitive fix constraints).

## Related Skills

- Entity Framework Core 9, 10, and 11 provider/migration changes (Cosmos, SQL Server, SQLite):
  load with `get_instructions(kind='skill', query='upgrading-ef-core-versions')`
- C# 13, 14, and 15 Roslyn compiler breaking changes (`CS9258`, `CS9259`, `CS9272`, `CS9370`,
  `CS9380`, `CS7083`, `field`/`extension`/`closed`/`union`, Span overloads, `with()`):
  load with `get_instructions(kind='skill', query='modernizing-csharp-version')`

## Workflow

1. **Select only the available version reference(s) crossed.** For upgrades, load `ref/net<M>.md`
   for every available major version `M` in `{9, 10, 11}` where `currentMajor < M <= targetMajor`.
   Do not request or load references outside that set (for example, `net10.0` to `net11.0` loads
   only `ref/net11.md`; `net6.0` to `net10.0` loads `ref/net9.md` and `ref/net10.md` — earlier
   majors `.NET 6`–`.NET 8` are not covered by this skill's reference files, so rely on assessment
   `API.0001`–`API.0003` findings for them). For standalone diagnostic-repair or advisory requests
   on an already-retargeted project (no major-version jump), load the `ref/net<M>.md` introducing
   the reported diagnostic or behavior directly.

| Major version crossed | Reference | Key non-API and high-impact areas |
|---|---|---|
| .NET 9 (`net8.0` -> `net9.0`) | [ref/net9.md](ref/net9.md) | `zlib` container removal, env-var precedence over `runtimeconfig.json`, Intel CET, Terminal Logger, `WFO1000`, `BinaryFormatter` and `HttpClientFactory` security rules |
| .NET 10 (`net9.0` -> `net10.0`) | [ref/net10.md](ref/net10.md) | Debian-to-Ubuntu containers, OpenSSL 1.1.1+, `Http3Support` when trimming, `NU1510` / `DefineConstants` / `.slnx`, `Microsoft.OpenApi` v2.x, `System.Linq.Async`, WPF XAML, `SYSLIB0058` / `XmlSerializer` / `Uri` security rules |
| .NET 11 (`net10.0` -> `net11.0`) | [ref/net11.md](ref/net11.md) | `x86-64-v2` hardware baseline, `SYSLIB0063`–`SYSLIB0066`, `double`/`float` to `decimal` rounding (`G15`/`G7`) & saturating casts, `EditContext.ValidateAsync`, `BL0011`–`BL0016`, automatic CSRF middleware, `QuickGrid`/`Virtualize`, `Microsoft.OpenApi` v3 / 3.2, `NU1510` (nine `Microsoft.Extensions.*` packages), `VSTest` `Newtonsoft.Json`, Mobile CoreCLR / Android API 24 |

2. **Check only the technology sections matching the project** (SDK attribute, `PackageReference`
   items, target framework platform suffix, `Dockerfile`, `runtimeconfig.json`, CI scripts, and
   target deployment hardware).
3. **Preserve security controls.** Never re-enable `BinaryFormatter`, globally disable
   `HttpClientFactory` header redaction, clear `ForwardedHeaders` allowlists, globally suppress
   `WFO1000`, drop TLS cipher checks when migrating `SYSLIB0058`, or blindly re-enable server-side
   AIA certificate downloads.
4. **Record unverified deployment checks.** Requirements that depend on target infrastructure
   (such as `x86-64-v2` CPU support, SQL Server compatibility level, or reverse-proxy headers)
   cannot be verified by compilation alone; record concrete verification checks in `task.md` and
   `progress-details.md` for the user.
