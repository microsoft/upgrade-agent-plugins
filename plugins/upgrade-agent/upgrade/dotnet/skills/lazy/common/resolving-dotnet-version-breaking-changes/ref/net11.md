# .NET 11 Non-API, Silent-Runtime, Infrastructure, and Mobile Breaking Changes

Reference for upgrades crossing `.NET 10` to `.NET 11`. Complement to `API.0001`–`API.0003` and
`NuGet.0003` findings from assessment.

## Contents

- [Hardware Baseline and Runtime / JIT](#hardware-baseline-and-runtime--jit)
- [Silent Numeric Conversions (Raw Casts)](#silent-numeric-conversions-raw-casts)
- [Obsoletions (SYSLIB0063–SYSLIB0066)](#obsoletions-syslib0063syslib0066)
- [ASP.NET Core, Blazor, and OpenAPI](#aspnet-core-blazor-and-openapi)
- [SDK, NuGet, Tests, and Cryptography](#sdk-nuget-tests-and-cryptography)
- [Mobile Platforms (Android, iOS, tvOS, Mac Catalyst, MAUI)](#mobile-platforms-android-ios-tvos-mac-catalyst-maui)

## Hardware Baseline and Runtime / JIT

### Minimum hardware requirements updated (`x86-64-v2`)

- **x86/x64 (Windows, Linux, macOS):** Baseline raised from `x86-64-v1` to **`x86-64-v2`** (adds
  `CX16`, `POPCNT`, `SSE3`, `SSSE3`, `SSE4.1`, `SSE4.2`, roughly 2013+ CPUs). Older CPUs **fail at
  startup** with `The current CPU is missing one or more of the baseline instruction sets.`
  ReadyToRun (R2R) targets Windows/Linux `x86-64-v3` (older `x86-64-v2` CPUs still run with extra
  startup JIT overhead).
- **Arm64:** Minimum hardware is **unchanged** (`armv8.0-a` / Apple M1). R2R targets updated to
  `armv8.0-a + LSE` (Linux) and `armv8.2-a + RCPC` (Windows); devices without those extensions fall
  back to JIT at startup.
- **Action:** Cannot be verified from source alone. Record an explicit deployment-target verification
  check for x86/x64 hosts/VMs in `task.md` and `progress-details.md` whenever upgrading to `net11.0`.

### NativeAOT Unix native-library `lib` prefix

NativeAOT shared/native library outputs on Linux and macOS now include a `lib` prefix (for example
`libMyLib.so` instead of `MyLib.so`). Update P/Invoke names, build scripts, and packaging steps.

### Unchecked floating-point casts to small integer types saturate

Unchecked casts from `float`, `double`, or `Half` to `sbyte`, `byte`, `short`, `ushort`, or `char`
now saturate at target bounds (`NaN` -> `0`) instead of truncating via `int`. Raw C# cast operators
are not flagged by API-catalog scanning — audit unchecked casts in pixel, audio, or offset math.
Use `unchecked((ushort)(int)x)` when the old two-step wraparound/truncation behavior was intended,
or explicit clamping/validation only when a saturating contract is required (clamping does not
preserve wraparound).

## Silent Numeric Conversions (Raw Casts)

### `double` / `float` to `decimal` conversions are correctly rounded

`(decimal)1.23` (from `double`) was `1.23` in .NET 10 and is `1.229999999999999982236431606` in
.NET 11. Because raw C# `(decimal)` casts do not hit method-call API scanning, search source and
tests for `(decimal)` casts, `new decimal(...)`, and `Convert.ToDecimal(...)` on `double`/`float`
inputs (especially currency, pricing, scale/precision checks, and serialized fixtures) alongside
`Math.Round(value, digits)` (which also now returns exact rounded results).

**Fix:**
- Use `m` decimal literals (`123.45m`) in code and test data instead of casting floating-point
  literals.
- Where business contracts require the .NET 10 15-digit (`double`) or 7-digit (`float`) result,
  round through invariant `"G15"` (for `double`) or `"G7"` (for `float` — never `"G15"` for
  `float`):

```csharp
static decimal ToDecimalLikeNet10(double value) =>
    !double.IsFinite(value)
        ? throw new OverflowException("Value was either too large or too small for a Decimal.")
        : decimal.Parse(value.ToString("G15", CultureInfo.InvariantCulture), NumberStyles.Float, CultureInfo.InvariantCulture);

static decimal ToDecimalLikeNet10(float value) =>
    !float.IsFinite(value)
        ? throw new OverflowException("Value was either too large or too small for a Decimal.")
        : decimal.Parse(value.ToString("G7", CultureInfo.InvariantCulture), NumberStyles.Float, CultureInfo.InvariantCulture);
```

- Do not silently change expected values on business-sensitive tests without confirming intent.

## Obsoletions (SYSLIB0063–SYSLIB0066)

All four use custom diagnostic IDs (`CS0618` does not suppress them) and fail builds with
`TreatWarningsAsErrors`:

| Diagnostic | Obsolete API | Fix |
|---|---|---|
| `SYSLIB0063` | `NamedPipeClientStream(PipeDirection, bool isAsync, bool isConnected, SafePipeHandle)` | Remove the `isConnected` argument and call the 3-parameter constructor `NamedPipeClientStream(PipeDirection, bool isAsync, SafePipeHandle)` |
| `SYSLIB0064` | `RSACryptoServiceProvider.Encrypt(byte[], bool)` and `Decrypt(byte[], bool)` | Call the overloads accepting `RSAEncryptionPadding` (`OaepSHA1` for `true`, `Pkcs1` for `false` — prefer OAEP when interoperability permits) |
| `SYSLIB0065` | `AsnEncodedData.RawData` setter | Decode via the appropriate constructor, or call `AsnEncodedData.CopyFrom(AsnEncodedData)` for mutable updates |
| `SYSLIB0066` | `Microsoft.Extensions.Options.IStartupValidator` | Implement and register `IAsyncStartupValidator` instead; do not register the same implementation under both interfaces |

## ASP.NET Core, Blazor, and OpenAPI

### `EditContext.Validate()` obsolete (`CS0618`) -> `await ValidateAsync()`

`EditContext.Validate()` runs synchronous validators only and throws `InvalidOperationException` if
a validator registers async work via `ValidationRequestedEventArgs.AddAsyncValidator(...)`.

**Fix pitfalls:**
- Make callers `async` and replace `editContext.Validate()` with `await editContext.ValidateAsync()`.
- **Null-conditional trap:** `editContext?.Validate() is false` cannot become
  `editContext?.ValidateAsync() is false` (a `Task<bool>` is never `false`). Rewrite as
  `editContext is not null && !await editContext.ValidateAsync()`.
- **Sync event handlers:** Do not make `EditContext.OnFieldChanged` `async void`; validate on submit
  or call `ValidateAsync()` from an awaited input handler (`@onchange`, `@bind:after`).

### New Blazor analyzers `BL0011`–`BL0016`

Enabled as warnings by default (break `TreatWarningsAsErrors`):

- `BL0011`: `<Virtualize>` with `ItemsProvider` missing `ItemComparer`.
- `BL0012`: Unnecessary `StateHasChanged()` in `ComponentBase` lifecycle/event handlers — **check
  all callers first** (`BL0012` ignores calls from `OnAfterRenderAsync`, `@ref`, timers, or
  `[JSInvokable]` paths that still require `StateHasChanged()`).
- `BL0013`: `AuthenticationStateProvider` used without subscribing to `AuthenticationStateChanged`.
- `BL0014`: `for` loop variable captured in Razor markup closure/event/fragment (copy to loop local
  or use `foreach`).
- `BL0015`: Non-public `[JSInvokable]` method.
- `BL0016`: JS interop (`IJSRuntime`, `IJSObjectReference`, etc.) outside `try`/`catch` (enclosing
  `try` does not cross lambda/local-function boundaries; shared guarded extension helpers satisfy it,
  and test projects may suppress `BL0016` when `IsTestProject` is `true`).

### Automatic cross-origin CSRF protection middleware & Blazor SSR antiforgery

- `WebApplication.CreateBuilder` adds automatic CSRF protection middleware checking `Sec-Fetch-Site`
  and `Origin` on unsafe form-bound requests (Blazor static SSR, form-bound Minimal APIs, MVC
  actions with `[ValidateAntiForgeryToken]`/`[AutoValidateAntiforgeryToken]`). JSON endpoints are
  unaffected.
- If `app.UseAntiforgery()` runs, token validation takes precedence (unchanged from .NET 10). Keep
  `app.UseAntiforgery()` if older browsers without `Sec-Fetch-Site`, `IAntiforgeryAdditionalDataProvider`,
  or JS reading antiforgery tokens are needed (Blazor SSR defers antiforgery validation to
  middleware and omits tokens unless `UseAntiforgery()` ran).
- Allow legitimate cross-origin form POSTs via a CORS policy that specifies the origin **and**
  `.AllowCredentials()` (`AllowAnyOrigin` is not honored). Opt out non-browser/bearer endpoints per
  endpoint (`.DisableAntiforgery()`, `[IgnoreAntiforgeryToken]`,
  `@attribute [RequireAntiforgeryToken(false)]`). Behind a TLS-terminating or host-rewriting
  reverse proxy, ensure `UseForwardedHeaders` is active. Do not set `DisableCsrfProtection=true`
  without calling `app.UseAntiforgery()`, or form endpoints throw at run time.

### Blazor SSR, `QuickGrid`, `Virtualize`, Kestrel, and OpenAPI v3

- **Static SSR `.validation-message`:** Valid fields now render an empty `<div class="validation-message" ... hidden>`.
  Update JS/CSS/UI test selectors from `.validation-message` to `.validation-message:not([hidden])`.
- **`QuickGrid` URL pagination/sorting:** Stores state in query strings and renders controls as
  `<a>` (`aria-disabled="true"`) instead of `<button>` (`disabled`). Give multiple grids on one page
  distinct `QueryParameterNameOptions` and separate `PaginationState` instances, and update CSS/UI
  selectors.
- **`Virtualize<T>` default `OverscanCount`:** Changed from `3` to `15` — set explicitly on
  performance-sensitive lists.
- **Third-party Blazor component libraries:** Libraries compiled against older ASP.NET Core calling
  removed obsolete Blazor APIs compile cleanly in your app but throw `TypeLoadException` /
  `MissingMethodException` at render time. Upgrade component libraries to .NET 11 builds and run
  render/UI tests.
- **Blazor enhanced nav & custom events:** Framework preload links are omitted during enhanced
  navigation (add explicit `<HeadContent>` preloads if needed); custom event names matching built-in
  browser events now throw.
- **Kestrel strict HTTP/2 and HTTP/3:** Rejects connection-specific headers (`Connection`,
  `Keep-Alive`, `Transfer-Encoding`, `Upgrade`, invalid `TE`); closes HTTP/1.1 connections when both
  `Content-Length` and `Transfer-Encoding` are sent.
- **OpenAPI v3 and 3.2 default:** `Microsoft.AspNetCore.OpenApi` 11 upgrades to `Microsoft.OpenApi`
  3.x (update direct OpenAPI object-model code per the v3 guide) and defaults documents to OpenAPI
  `3.2` (set `options.OpenApiVersion = Microsoft.OpenApi.OpenApiSpecVersion.OpenApi3_1` if
  downstream consumers require 3.1).
- **`Microsoft.AspNetCore.ConcurrencyLimiter` removed:** Migrate to built-in rate limiting
  (`AddRateLimiter(o => o.AddConcurrencyLimiter(...))`, `app.UseRateLimiter()`,
  `.RequireRateLimiting(...)`).

## SDK, NuGet, Tests, and Cryptography

- **Nine `Microsoft.Extensions.*` packages moved to base shared framework (`NU1510`):** Remove
  explicit `PackageReference` items in `net11.0`-only projects (`Caching.Abstractions`,
  `Configuration.Abstractions`, `DependencyInjection.Abstractions`, `Diagnostics.Abstractions`,
  `FileProviders.Abstractions`, `Hosting.Abstractions`, `Logging.Abstractions`, `Options`,
  `Primitives`) and `System.IO.Compression.Zstandard`; condition them on older TFMs in
  multi-targeted projects.
- **`VSTest` (`Microsoft.NET.Test.Sdk`) drops transitive `Newtonsoft.Json`:** Add an explicit
  `PackageReference` to `Newtonsoft.Json` in test projects that use it, without
  `ExcludeAssets="runtime"`.
- **SDK/NuGet tooling:** `NETSDK1235` (`PackAsTool` + custom `NuspecFile`); `dotnet publish --self-contained false`
  now honors `false`; restore no longer picks a higher version from the global packages folder;
  `dnx` scripts bypass `global.json` (invoke `dotnet dnx` when pinning matters); Mono launch target
  no longer auto-set for .NET Framework apps; multi-targeted libraries bumping `Microsoft.Extensions.*`
  / `System.*` to 11.x require .NET Framework consumers to use automatic binding redirects (check
  for `MSB3276`/`MSB3277`).
- **Cryptography (AIA & macOS DSA):** Server-side client-certificate validation disables AIA
  certificate downloads by default (have clients send full chains or supply intermediates via
  store/`ExtraStore` with `DisableCertificateDownloads = true`; do not re-enable downloads except as
  a verified last resort). DSA is removed on macOS (`PlatformNotSupportedException`): use ECDSA/RSA
  for new signatures, and keep verification of existing DSA signatures on Windows/Linux (ECDSA/RSA
  cannot verify DSA signatures).

## Mobile Platforms (Android, iOS, tvOS, Mac Catalyst, MAUI)

- **CoreCLR replaces Mono (`NETSDK1242`):** Remove `<UseMonoRuntime>true</UseMonoRuntime>` (no
  opt-out on .NET 11; keep on .NET 10 if Mono is required). `RuntimeInformation.FrameworkDescription`
  now reports `.NET`.
- **Android minimum API level raised to 24 (`XA4216`):** Raising `SupportedOSPlatformVersion` /
  `android:minSdkVersion` from 21 to 24 drops Android 5.x/6.x devices — confirm with the user first.
- **`android-x86` (32-bit) removed:** Move emulator tests and RIDs to `android-x64`.
- **`MarshalManagedExceptionMode=UnwindNativeCode` removed on Apple targets (error 0185):** Catch
  managed exceptions before crossing native boundaries or use an abort policy.
- **`NU1703` for `MonoAndroid` package assets:** Upgrade packages to `net6.0-android`+ builds.
- **Obsolete Mono properties and env vars:** Remove or condition on `net10.0-*` Mono AOT/interpreter
  properties (`RunAOTCompilation`, `AotAssemblies`, `EnableLLVM`, `AndroidUseInterpreter`,
  `UseInterpreter`, `Mtouch*`, `AndroidEnableMarshalMethods` which conflicts with R2R via `XA1049`)
  and `MONO_*` / `debug.mono.*` settings. Update custom diagnostics/interop for CoreCLR trace events
  (`EnableDiagnostics=true`), `ICorDebug`, and `UnmanagedCallersOnlyAttribute` (replacing `mono_*`
  embedding APIs).
