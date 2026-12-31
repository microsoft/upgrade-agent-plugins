# Trim and Native AOT Annotation Polyfills

## Contents

- [When to add polyfills](#when-to-add-polyfills)
- [DAM (`DynamicallyAccessedMembersAttribute`)](#dam-dynamicallyaccessedmembersattribute)
- [RUC (`RequiresUnreferencedCodeAttribute`)](#ruc-requiresunreferencedcodeattribute)
- [RDC (`RequiresDynamicCodeAttribute`)](#rdc-requiresdynamiccodeattribute)
- [Single-file (`RequiresAssemblyFilesAttribute`)](#single-file-requiresassemblyfilesattribute)
- [Approved suppression (`UnconditionalSuppressMessageAttribute`)](#approved-suppression-unconditionalsuppressmessageattribute)

## When to add polyfills

Add a polyfill only for an annotation that shared source actually uses and only for target
frameworks that do not ship that type in the BCL. Keep every polyfill `internal` and guarded by
its target-framework symbol so it never shadows the framework type on newer targets:

- `DynamicallyAccessedMembersAttribute`, `RequiresUnreferencedCodeAttribute`, and
  `UnconditionalSuppressMessageAttribute` shipped in **.NET 5.0** — guard them with
  `#if !NET5_0_OR_GREATER` (covers `netstandard2.0`, `netstandard2.1`, `net462`, `net472`,
  `net48`, `netcoreapp3.1`).
- `RequiresAssemblyFilesAttribute` shipped in **.NET 6.0** — guard it with
  `#if !NET6_0_OR_GREATER` (covers `net5.0` as well as `netstandard2.0` and `.NET Framework`).
- `RequiresDynamicCodeAttribute` shipped in **.NET 7.0** — guard it with `#if !NET7_0_OR_GREATER`
  (covers `net5.0` and `net6.0` as well as `netstandard2.0` and `.NET Framework`).

Omit `ExcludeStatics` from shared RUC/RDC annotations; the framework properties are available
only under `NET10_0_OR_GREATER`. If needed, use the named argument only under that guard.

The `#nullable enable` directives and `?` annotations below require C# 8.0 or later. For projects
compiling with C# 7.3 or earlier, remove the `#nullable` directives and nullable `?` modifiers.
Compile every target framework after adding polyfills.

## DAM (`DynamicallyAccessedMembersAttribute`)

```csharp
#if !NET5_0_OR_GREATER
namespace System.Diagnostics.CodeAnalysis
{
    [System.AttributeUsage(
        System.AttributeTargets.Class |
        System.AttributeTargets.Struct |
        System.AttributeTargets.Method |
        System.AttributeTargets.Property |
        System.AttributeTargets.Field |
        System.AttributeTargets.Interface |
        System.AttributeTargets.Parameter |
        System.AttributeTargets.ReturnValue |
        System.AttributeTargets.GenericParameter,
        Inherited = false)]
    internal sealed class DynamicallyAccessedMembersAttribute : System.Attribute
    {
        public DynamicallyAccessedMembersAttribute(DynamicallyAccessedMemberTypes memberTypes)
        {
            MemberTypes = memberTypes;
        }

        public DynamicallyAccessedMemberTypes MemberTypes { get; }
    }

    [System.Flags]
    internal enum DynamicallyAccessedMemberTypes
    {
        None = 0,
        PublicParameterlessConstructor = 0x0001,
        PublicConstructors = 0x0002 | PublicParameterlessConstructor,
        NonPublicConstructors = 0x0004,
        PublicMethods = 0x0008,
        NonPublicMethods = 0x0010,
        PublicFields = 0x0020,
        NonPublicFields = 0x0040,
        PublicNestedTypes = 0x0080,
        NonPublicNestedTypes = 0x0100,
        PublicProperties = 0x0200,
        NonPublicProperties = 0x0400,
        PublicEvents = 0x0800,
        NonPublicEvents = 0x1000,
        Interfaces = 0x2000,
        All = ~None,
    }
}
#endif
```

## RUC (`RequiresUnreferencedCodeAttribute`)

```csharp
#if !NET5_0_OR_GREATER
#nullable enable
namespace System.Diagnostics.CodeAnalysis
{
    [System.AttributeUsage(
        System.AttributeTargets.Class |
        System.AttributeTargets.Constructor |
        System.AttributeTargets.Method,
        Inherited = false)]
    internal sealed class RequiresUnreferencedCodeAttribute : System.Attribute
    {
        public RequiresUnreferencedCodeAttribute(string message)
        {
            Message = message;
        }

        public string Message { get; }

        public string? Url { get; set; }
    }
}
#nullable restore
#endif
```

## RDC (`RequiresDynamicCodeAttribute`)

```csharp
#if !NET7_0_OR_GREATER
#nullable enable
namespace System.Diagnostics.CodeAnalysis
{
    [System.AttributeUsage(
        System.AttributeTargets.Class |
        System.AttributeTargets.Constructor |
        System.AttributeTargets.Method,
        Inherited = false)]
    internal sealed class RequiresDynamicCodeAttribute : System.Attribute
    {
        public RequiresDynamicCodeAttribute(string message)
        {
            Message = message;
        }

        public string Message { get; }

        public string? Url { get; set; }
    }
}
#nullable restore
#endif
```

## Single-file (`RequiresAssemblyFilesAttribute`)

```csharp
#if !NET6_0_OR_GREATER
#nullable enable
namespace System.Diagnostics.CodeAnalysis
{
    [System.AttributeUsage(
        System.AttributeTargets.Constructor |
        System.AttributeTargets.Event |
        System.AttributeTargets.Method |
        System.AttributeTargets.Property,
        Inherited = false,
        AllowMultiple = false)]
    internal sealed class RequiresAssemblyFilesAttribute : System.Attribute
    {
        public RequiresAssemblyFilesAttribute()
        {
        }

        public RequiresAssemblyFilesAttribute(string message)
        {
            Message = message;
        }

        public string? Message { get; }

        public string? Url { get; set; }
    }
}
#nullable restore
#endif
```

## Approved suppression (`UnconditionalSuppressMessageAttribute`)

Add this polyfill only when a scoped, user-approved suppression uses
`[UnconditionalSuppressMessage]` in shared source targeting frameworks below .NET 5.0:

```csharp
#if !NET5_0_OR_GREATER
#nullable enable
namespace System.Diagnostics.CodeAnalysis
{
    [System.AttributeUsage(System.AttributeTargets.All, Inherited = false, AllowMultiple = true)]
    internal sealed class UnconditionalSuppressMessageAttribute : System.Attribute
    {
        public UnconditionalSuppressMessageAttribute(string category, string checkId)
        {
            Category = category;
            CheckId = checkId;
        }

        public string Category { get; }

        public string CheckId { get; }

        public string? Scope { get; set; }

        public string? Target { get; set; }

        public string? MessageId { get; set; }

        public string? Justification { get; set; }
    }
}
#nullable restore
#endif
```
