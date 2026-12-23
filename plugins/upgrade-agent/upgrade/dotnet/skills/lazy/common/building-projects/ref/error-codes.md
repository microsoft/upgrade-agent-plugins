# Build Error Codes Reference

## Contents

- [MSBuild Errors (MSB\*)](#msbuild-errors-msb)
- [.NET SDK Errors (NETSDK\*)](#net-sdk-errors-netsdk)
- [C# Compilation Errors (CS\*)](#c-compilation-errors-cs) — out of scope, see note
- [NuGet Errors (NU\*)](#nuget-errors-nu)
- [WPF / XAML Errors](#wpf--xaml-errors)
- [Resource Generation Errors](#resource-generation-errors)

---

## How to Use This File

1. **Identify the error category** from the prefix (MSB, NETSDK, NU, MC, XDG, XLS, RG)
2. **Jump to that section** and find the specific error code
3. **If the code isn't listed**, search the [Microsoft .NET error documentation](https://learn.microsoft.com/en-us/dotnet/core/tools/sdk-errors/) for NETSDK errors or the [MSBuild error reference](https://learn.microsoft.com/en-us/visualstudio/msbuild/errors/msb3086) for MSB errors
4. **If the error is CS\***, the build tool is correct — the problem is in the code, not the build infrastructure
5. **Increase verbosity** on the next build attempt in the log file, not the console: set `verbosity=detailed` or `verbosity=diag` inside `-flp` (`/flp` for `msbuild.exe`) and keep `-v:q`
6. **Build the failing project in isolation** (not the full solution) to narrow the error surface

---

## MSBuild Errors (MSB\*)

| Error Code | Description | Common Cause | Recovery Action |
|------------|-------------|--------------|-----------------|
| MSB3086 | Task could not find resource generation tool | `dotnet build` using portable ResGen that can't handle image resources in `.resx` | Switch to `msbuild.exe` (full VS MSBuild) |
| MSB3552 | Resource file cannot be found | `.resx` references a file that's missing or has a wrong relative path | Verify the referenced file exists at the expected path; fix the `.resx` `<data>` entry |
| MSB4019 | Imported project was not found | Missing SDK, workload, targets file or build extension (e.g., `Microsoft.WinFX.targets`, `Microsoft.WebApplication.targets`) | **Diagnose before installing.** A searched path under `dotnet\sdk\<version>\` (either slash) means the wrong MSBuild ran when the project is not SDK-style (no `Sdk` attribute or `<Sdk>` element anywhere in the project file, or it imports `Microsoft.CSharp.targets` or `Microsoft.VisualBasic.targets` itself; for example a legacy project with a `$(MSBuildBinPath)\Microsoft.WinFX.targets` import), the path has a `Microsoft\VisualStudio\v*\` folder (such as `Microsoft.WebApplication.targets`), or the part after `sdk\<version>\` exists under `C:\Program Files (x86)\MSBuild`, which Visual Studio's MSBuild also searches: build with Visual Studio `msbuild.exe` from **Locating MSBuild** in SKILL.md, and report missing tooling only when that also fails (`MSB4019` or `MSB4226`), never from this error alone. Otherwise fix the owner of the import the error names, since the `dotnet\sdk` path alone does not make the SDK the owner: install or repair the SDK or workload, restore the package, or fix the path to, or install, a custom or third-party extension |
| MSB4236 | SDK could not be resolved | `global.json` pins an SDK version that isn't installed | Install the pinned SDK version or update `global.json` |
| MSB3644 | Reference assemblies for framework not found | Targeting a .NET Framework version without the targeting pack installed | Install the targeting pack, or add `Microsoft.NETFramework.ReferenceAssemblies` NuGet package |
| MSB3270 | Processor architecture mismatch | Mixed `AnyCPU` and `x86`/`x64` references | Align `PlatformTarget` across referencing projects |
| MSB3277 | Found conflicts between different versions of the same assembly | Transitive dependency version conflicts | Add explicit `<PackageReference>` or binding redirects for the conflicting assembly |

## .NET SDK Errors (NETSDK\*)

| Error Code | Description | Common Cause | Recovery Action |
|------------|-------------|--------------|-----------------|
| NETSDK1005 | Assets file doesn't have a target for the specified framework | Project targets a TFM that wasn't restored (e.g., `net472` without reference assemblies) | Run `dotnet restore` explicitly; add `Microsoft.NETFramework.ReferenceAssemblies` if targeting .NET Framework |
| NETSDK1045 | Current .NET SDK does not support targeting the specified framework | **Usually SDK *resolution*, not absence** — the required SDK is installed but the `dotnet` on PATH resolves to an older one (multiple installs, an inherited PATH, or a `global.json` pin). Genuine absence is the less common case | **Diagnose before installing.** Run `dotnet --list-sdks` and `dotnet --version`: if the required SDK is listed, this is a resolution problem — pin it with `global.json`, or invoke the SDK's absolute `dotnet` path (correct `DOTNET_ROOT`/PATH if the environment is at fault). Install only when `--list-sdks` genuinely does not list it. **Never report this as an application or migration defect** — the source is fine; the toolchain selection is wrong |
| NETSDK1064 | Package not compatible with target framework | A NuGet package doesn't support the project's TFM | Find a compatible package version or an alternative package |
| NETSDK1071 | PackageReference with explicit version found in project managed by central package management | Version specified in both the project file and `Directory.Packages.props` | Remove the `Version` attribute from the project's `<PackageReference>` |
| NETSDK1141 | Unable to resolve the .NET SDK version as specified in global.json | `global.json` `rollForward` policy is too restrictive | Relax the `rollForward` policy or install the exact SDK version |
| NETSDK1100 | Windows is required to build Windows desktop applications | Attempting to build WPF/WinForms on Linux/macOS | Build on Windows, or remove the Windows desktop SDK reference for cross-platform builds |
| NETSDK1223 | Targeting .NET 9.0 or higher in Visual Studio 2022 17.11 is not supported | VS 17.11 MSBuild building a `net9.0`+ project | Upgrade Visual Studio to 17.12+ or build with the matching .NET SDK |
| NETSDK1235 | `PackAsTool=true` combined with a custom `NuspecFile` | Custom `.nuspec` violates .NET Tool packaging requirements (.NET 11+) | Remove the custom `NuspecFile` when packing as a .NET Tool, or verify tool packaging layout |
| NETSDK1242 | `UseMonoRuntime` is not supported on .NET 11 mobile targets | Android/iOS/tvOS/Mac Catalyst project sets `<UseMonoRuntime>true</UseMonoRuntime>` on `net11.0-*` | Remove `UseMonoRuntime` (CoreCLR is mandatory on .NET 11 mobile; keep on `net10.0-*` if Mono is required) |
| XA4216 / XA1049 | Android minimum API level below 24, or `AndroidEnableMarshalMethods` combined with ReadyToRun (.NET 11+) | `SupportedOSPlatformVersion` / `minSdkVersion` < 24, or Mono marshal-methods setting left enabled | Confirm dropping Android 5/6 devices with the user before raising `SupportedOSPlatformVersion` to `24`; remove `AndroidEnableMarshalMethods` on `net11.0-android` |

## C# Compilation Errors (CS\*)

C# compilation errors (CS0246, CS0234, CS1061, etc.) indicate **code-level issues**,
not build tool or configuration problems. This skill does not cover their resolution —
they are handled by the migration skills and the agent's code editing capabilities.

If a build fails with ONLY CS\* errors and no MSB/NETSDK/NU errors, the build tool
selection is correct — the problem is in the code, not the build infrastructure.

## NuGet Errors (NU\*)

| Error Code | Description | Common Cause | Recovery Action |
|------------|-------------|--------------|-----------------|
| NU1100 | Unable to resolve package | Package doesn't exist in configured sources | Check NuGet source configuration; verify package name spelling |
| NU1101 | Package not found on any source | Package name is wrong or the source requires authentication | Verify package name; check `nuget.config` for source credentials |
| NU1102 | Package version not found | Specific version doesn't exist | Resolve the version with a tool — never assert one. See `recovering-from-blocked-dependency-resolution` |
| NU1202 | Package not compatible with target framework | Package doesn't support the project's TFM | Resolve a TFM-compatible version with a tool, or find an alternative — never assert one. See `recovering-from-blocked-dependency-resolution` |
| NU1301 | Unable to load the service index for a source | NuGet source is unreachable | Check network connectivity; verify the source URL in `nuget.config` |
| NU1605 | Detected package downgrade | A transitive dependency pulls in a higher version than explicitly referenced | Update the explicit `<PackageReference>` to at least the transitive version |
| NU1510 | Direct `PackageReference` pruned because the library is included in the shared framework | Explicit reference to a package now in the target TFM's shared framework (such as the nine `Microsoft.Extensions.*` packages in `net11.0`) | Remove the `<PackageReference>` for single-targeted projects, or condition it on older TFMs when multi-targeting |
| NU1703 | Package resolved to deprecated `MonoAndroid` framework assets | .NET 11+ Android project referencing a package without `net6.0-android`+ assets | Upgrade to a package version shipping `net6.0-android`+ assets, or confirm a replacement with the user |

## WPF / XAML Errors

| Error Code | Description | Common Cause | Recovery Action |
|------------|-------------|--------------|-----------------|
| MC1000 | Unknown build error in markup compilation | XAML parser failure, often from missing types or wrong namespaces | Verify XAML namespace declarations; ensure referenced types are available |
| XDG0008 | Unable to find type in XAML | Type referenced in XAML doesn't exist in the target TFM | Update the type reference or add the package containing the type |
| XLS0414 | Type not found in XAML namespace | Similar to XDG0008 — namespace mapping is wrong | Update `xmlns` declarations to point to the correct CLR namespace |

## Resource Generation Errors

| Error Code | Description | Common Cause | Recovery Action |
|------------|-------------|--------------|-----------------|
| MSB3086 | Resource generation task failed | `.resx` contains binary resources (images, icons) and `dotnet build`'s portable ResGen can't process them | Switch to `msbuild.exe`; or convert `.resx` to use `LogicalName` with precompiled resources |
| MSB3552 | Resource file not found | File path in `.resx` is wrong or the file was not included in the project | Fix the path in the `.resx` file; ensure the resource file is included |
| RG0000 | General ResGen failure | System.Drawing types in `.resx` that the .NET SDK ResGen doesn't understand | Switch to `msbuild.exe` which uses the full-framework ResGen |
