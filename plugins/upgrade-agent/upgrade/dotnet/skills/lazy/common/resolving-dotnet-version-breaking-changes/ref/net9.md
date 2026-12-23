# .NET 9 Non-API, Infrastructure, and Security Breaking Changes

Reference for upgrades crossing `.NET 8` to `.NET 9`. Complement to `API.0001`–`API.0003` findings
from assessment.

## Contents

- [Containers, Deployment, and Runtime](#containers-deployment-and-runtime)
- [SDK, MSBuild, and CI Tooling](#sdk-msbuild-and-ci-tooling)
- [Windows Forms and WPF](#windows-forms-and-wpf)
- [Security-Critical Fix Rules](#security-critical-fix-rules)

## Containers, Deployment, and Runtime

### Container images no longer install `zlib`

.NET 9 container images statically link `zlib-ng` and omit the system `zlib` package. Apps with
native dependencies that link against system `zlib` fail at run time.

**Fix:** Install `zlib1g` in the `Dockerfile` when native libraries require system `zlib`:

```dockerfile
FROM mcr.microsoft.com/dotnet/aspnet:9.0
RUN apt-get update && apt-get install -y zlib1g
```

### `.NET Monitor` container image tags simplified

`.NET Monitor` images use version-only tags. Update orchestration manifests referencing legacy
multi-part tag suffixes.

### Environment variables take precedence over `runtimeconfig.json`

When both a `DOTNET_*` environment variable and a `runtimeconfig.json` `configProperties` entry
set the same knob (for example `DOTNET_gcServer=0` vs `"System.GC.Server": true`), the environment
variable now wins. Audit deployment manifests and Kubernetes configs so environment variables do
not silently invert GC or runtime settings.

### Intel CET (`/CETCOMPAT`) enabled by default

`apphost` and `singlefilehost` are built with `/CETCOMPAT`. Non-CET-compatible native P/Invoke
libraries can terminate the process.

**Fix:** Prefer updating the native library or applying a per-application OS opt-out. Only as a
verified last resort, opt out in the project file (`<CETCompat>false</CETCompat>`) and document the
reduced ROP/JOP protection for the user.

### Desktop MonoVM runtime packages deprecated

`Microsoft.NETCore.App.Runtime.Mono.*` desktop packages are deprecated; move desktop apps to
CoreCLR.

## SDK, MSBuild, and CI Tooling

- **Visual Studio 17.12+ required (`NETSDK1223`):** VS 17.11 cannot target `net9.0`.
- **Terminal Logger enabled by default:** Interactive `dotnet build` output format changed. CI
  scripts parsing MSBuild console text should pass `--tl:off` or set `MSBUILDTERMINALLOGGER=off`.
- **Deprecated target warnings:** Projects targeting `netstandard1.x` or `net7.0` now emit SDK
  warnings.
- **Dev cert export:** `dotnet dev-certs https --export-path` no longer creates missing parent
  directories automatically.
- **Other tooling:** `dotnet workload` output format changed; `dotnet watch` Hot Reload is not
  compatible with older target frameworks; `dotnet sln add` rejects invalid file names; check
  `global.json` `rollForward` (prefer `latestFeature` when updating `sdk.version`).

## Windows Forms and WPF

- **`WFO1000` security analyzer (WinForms):** Control and `UserControl` properties without explicit
  designer serialization configuration produce an error. Add `[DesignerSerializationVisibility]`,
  `[DefaultValue]`, or a `ShouldSerialize<Property>` method. **Never suppress `WFO1000` globally** —
  it mitigates insecure designer deserialization; mark individual non-serialized properties with
  `[DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]`.
- **`IMsoComponent` opt-in (WinForms):** Restore automatic registration only if needed via
  `<RuntimeHostConfigurationOption Include="Switch.System.Windows.Forms.EnableMsoComponentManager" Value="true" />`.
- **WPF `XmlAttributeProperties.XmlNamespaceMaps`:** Backing type and `Get`/`SetXmlNamespaceMaps`
  changed from `string` to `Hashtable`.

## Security-Critical Fix Rules

- **`BinaryFormatter` always throws (`NotSupportedException`):** `EnableUnsafeBinaryFormatterSerialization`
  is removed. **Do not add or suggest `System.Runtime.Serialization.Formatters`** (unsupported and
  vulnerable to deserialization RCE). Stop and ask the user which serializer to adopt
  (`System.Text.Json`, MessagePack, protobuf-net, `XmlSerializer`, or `DataContractSerializer`).
- **`HttpClientFactory` header redaction:** Trace logs now redact all header values by default.
  **Do not disable redaction globally** (`RedactLoggedHeaders(_ => false)` leaks `Authorization`
  tokens and cookies); allowlist only specific non-sensitive header names.
- **`ForwardedHeadersMiddleware` unknown proxies:** Ignores `X-Forwarded-*` headers from unlisted
  proxies. Add the specific trusted proxy IPs/networks to `KnownProxies`/`KnownNetworks` — **do not
  clear those lists** to trust arbitrary sources.
- **`SYSLIB0054`–`SYSLIB0057`:** Custom diagnostic IDs are not suppressed by `CS0618`. Replace
  `Thread.VolatileRead`/`Write` with `Volatile.Read`/`Write` (`SYSLIB0054`) and legacy
  `X509Certificate`/`X509Certificate2` file/byte constructors and `Import` with
  `X509CertificateLoader` (`SYSLIB0057`).
