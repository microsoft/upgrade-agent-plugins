---
name: migrating-aspnet-identity
description: >
  Migrates ASP.NET MVC Identity to ASP.NET Core Identity, updating IdentityDbContext, UserManager,
  SignInManager, authentication middleware, and OWIN cleanup. Use when upgrading ASP.NET MVC
  projects that use Identity authentication, migrating Identity-based login systems, or converting
  OWIN-based auth to ASP.NET Core middleware. Triggers for Identity migration, auth upgrade,
  UserManager refactor, IdentityDbContext conversion, and OWIN removal.
metadata:
  traits: .NET|CSharp|VisualBasic|DotNetCore
  discovery: lazy
---

# ASP.NET Identity to ASP.NET Core Identity Migration

## Overview

Migrates ASP.NET MVC Identity to ASP.NET Core Identity: DbContext conversion, service registration, namespace updates, API changes, and OWIN cleanup.

## Prerequisite

Verify the project uses ASP.NET Identity (e.g., references `Microsoft.AspNet.Identity` or `IdentityDbContext`). If not, skip and inform the user there is nothing to do.

## Workflow

```
Migration Progress:
- [ ] Step 1: Install required packages
- [ ] Step 2: Update IdentityDbContext
- [ ] Step 3: Register DbContext and Identity in Program.cs
- [ ] Step 4: Add Identity middleware
- [ ] Step 5: Update Identity API usage
- [ ] Step 6: Update AccountController
- [ ] Step 7: Clean up OWIN identity code
```

### Step 1: Install Required Packages

Ensure these NuGet packages are installed in the project (version major should match project's target framework):
- `Microsoft.AspNetCore.Identity.EntityFrameworkCore`
- `Microsoft.EntityFrameworkCore.SqlServer`
- `Microsoft.AspNetCore.Identity.UI`
- `Microsoft.AspNetCore.Authentication.Cookies` (latest version)

### Step 2: Update IdentityDbContext

Find the DbContext class inheriting `IdentityDbContext` and:
- Determine its connection string name. If undeterminable, ask the user.
- If the connection string name is known, find it in `web.config` or `app.config` and add it to `appsettings.json` under `ConnectionStrings` with the same name (if not already present).
- Replace old identity namespaces (`Microsoft.AspNet.Identity`, `System.Web.Identity`) with `Microsoft.AspNetCore.Identity`.
- Convert the constructor to accept `DbContextOptions` instead of a connection string.

When refactoring DbContext and related models, only change types that differ in ASP.NET Core Identity. Preserve all business logic unrelated to the identity system — removing it would break application behavior that has nothing to do with the migration.

When the **Entity Framework** upgrade option is **Keep EF6** and this class also holds business `DbSet`s, split it, because ASP.NET Core Identity needs an EF Core store. A new EF Core class, `AppIdentityDbContext : IdentityDbContext<ApplicationUser>`, holds only the Identity tables; the constructor conversion above and the **After** example apply to it (with `AppIdentityDbContext` in place of `ApplicationDbContext`, and no other `DbSet`s), and Step 3 registers it in place of `ApplicationDbContext` (in both `AddDbContext` and `AddEntityFrameworkStores`). The existing class keeps its name and business `DbSet`s, skips the `DbContextOptions` conversion and stays an EF6 `DbContext`, so business queries do not change. Both use the same connection string. EF6 cannot read `Web.config` on .NET, so give the EF6 class a constructor that takes the connection string, and create it with `builder.Configuration.GetConnectionString(...)` wherever it was created with `new` (a registered service in MVC, the EF6 factory in Blazor). Call `Database.SetInitializer<TContext>(null)` for the EF6 class. The existing Identity tables lack what ASP.NET Core Identity reads: `NormalizedUserName`, `NormalizedEmail` and `ConcurrencyStamp` on `AspNetUsers`, `NormalizedName` and `ConcurrencyStamp` on `AspNetRoles`, `ProviderDisplayName` on `AspNetUserLogins`, and the `AspNetRoleClaims` and `AspNetUserTokens` tables. Add only those, as one schema change made by whoever owns the schema. When both hosts share the database, that is the owner `managing-shared-database-schema` records: by default the Framework host's EF6 migrations, so add the migration to the Framework project, whose EF6 model still holds the Identity tables, and never add or run an EF6 migration from the new project. Otherwise it is EF6 in this project when the EF6 class has Code First migrations (a `Migrations` folder with a `Configuration` class), and a SQL script when it has none. The Identity context never generates a migration: a new context's first migration creates every Identity table whole, including the columns that already exist. As an EF6 migration, create it in the owning project with `ef6 migrations add AddCoreIdentitySchema --ignore-changes` (the `ef6` tool ships in the EntityFramework package; in Visual Studio, `Add-Migration AddCoreIdentitySchema -IgnoreChanges`) and write its `Up` by hand with `AddColumn`, `CreateTable` and `Sql(...)`. When the owner is this project, create it right after the split: ignoring changes also removes the Identity tables from the EF6 model snapshot, and without that the next EF6 migration would drop them. When the owner is EF Core or SQL-first, write the same operations by hand as an EF Core migration or a SQL script. In each, fill the normalized columns with the upper-cased user name, email and role name, and make the reverse step remove only what it added. With Side-by-side the Framework host keeps creating and renaming users and roles without filling those columns, and ASP.NET Core Identity finds users by name or email, and roles by name, only through them. So write the fill to update only rows whose normalized value is missing or differs, and name it in the task's Known risks as a step to run again at cutover, once the Framework host stops writing users and roles. When the new host also finds users by name or email while the Framework host still writes them (for example sign-in, registration or password reset on the new host), add a database trigger on `AspNetUsers` and `AspNetRoles` that fills a normalized column when it is missing or differs, as part of the same schema change, and declare it in the Identity context's model with `ToTable(t => t.HasTrigger("{trigger name}"))` on the user and role entities (EF Core on SQL Server otherwise fails to save to a table that has a trigger). Map `LockoutEnd` to the existing `LockoutEndDateUtc` column with a value conversion instead of adding a column. Never rename, drop or retype anything: with Side-by-side the Framework host still reads these tables. The Identity store fails on the missing columns until the change has run, so applying it is a prerequisite of deploying this host: name it in the task's Known risks so it is reviewed and run first. If the tool or the database cannot be reached, do not hand-write the EF6 migration: put the command and the operations in the task's Known risks as a step that blocks deploying this host until it has run. Remove navigation properties between business entities and `ApplicationUser` in both directions, keeping only the user ID foreign-key property, so the EF Core context maps no business entity; the EF6 class also calls `modelBuilder.Ignore<ApplicationUser>()`. Replace each read of a removed navigation (such as `order.User` or `Include(o => o.User)`) with a lookup by that ID through `UserManager` or the Identity context, and each write with setting the ID. A navigation from the user to business entities (such as `user.Orders`) becomes a query of the EF6 context filtered on the user ID, and adding to it becomes setting the user ID on the new entity and adding that entity through the EF6 context.

**Before:**
```csharp
public class ApplicationDbContext : IdentityDbContext<ApplicationUser>
{
    public ApplicationDbContext() : base("DefaultConnection")
    {
    }
}
```

**After:**
```csharp
public class ApplicationDbContext : IdentityDbContext<ApplicationUser>
{
    public ApplicationDbContext(DbContextOptions<ApplicationDbContext> options)
        : base(options)
    {
    }
    
    // ... other DbSets and configuration
}
```

### Step 3: Register DbContext and Identity in Program.cs

Register the DbContext in the `Program.cs` file using connection string name you discovered earlier and correct model class names:

```csharp
builder.Services.AddDbContext<ApplicationDbContext>(options =>
    options.UseSqlServer(builder.Configuration.GetConnectionString("ConnectionStringName")));

builder.Services.AddIdentity<ApplicationUser, IdentityRole>()
    .AddEntityFrameworkStores<ApplicationDbContext>()
    .AddDefaultTokenProviders();
```

Add necessary `using` statements (e.g., `using Microsoft.Extensions.Configuration;`) as needed. After a Keep EF6 split (Step 2), use `AppIdentityDbContext` in both places instead.

### Step 4: Add Identity Middleware

Ensure `Program.cs` contains the Identity middleware in the correct order:

```csharp
app.UseAuthentication();
app.UseAuthorization();
```

### Step 5: Update Identity API Usage

Update identity API calls across all `.cs` and `.cshtml` files:
- Replace old identity namespaces (`Microsoft.AspNet.Identity`, `System.Web.Identity`) with `Microsoft.AspNetCore.Identity`.
- Replace `User.Identity.GetUserId()` with `UserManager.GetUserId(User)`.
- Replace `Html.BeginForm("Login", "Account", FormMethod.Post)` with tag helpers: `<form asp-action="Login" asp-controller="Account" method="post">` in Razor views under `Views/Account`.

### Step 6: Update AccountController

Update the `AccountController` constructor to inject `UserManager<ApplicationUser>` and `SignInManager<ApplicationUser>` (use the project's actual `IdentityUser` subclass as the generic parameter).

If the old constructor had legacy identity-related parameters (e.g., `ApplicationUserManager`), replace them with the new types and update all corresponding properties and references.

### Step 7: Clean Up OWIN Identity Code

Remove any OWIN code that registered identity classes. If `Startup.cs` and `Startup.Auth.cs` are empty or have no remaining non-identity configuration, delete them. If other OWIN configuration remains, propose migrating it to ASP.NET Core middleware and call the feature instructions tool for OWIN removal guidance if the user agrees.


