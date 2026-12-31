---
name: migrating-webapi-odata
description: >
  Migrates ASP.NET Web API OData services (Microsoft.AspNet.WebApi.OData,
  Microsoft.AspNet.OData) and WCF Data Services (DataService<T>) to
  Microsoft.AspNetCore.OData, after a gate that stops when existing callers need
  Atom, OData v1-v3, or a custom ODataEntityTypeSerializer. Use when the project
  serves OData: ODataController or EntitySetController, $metadata routes, Atom
  feeds. Not for Web API or MVC JSON/XML endpoints without OData
  (migrating-mvc-content-negotiation), OData client code, version bumps that keep
  the existing stack, or apps already on ASP.NET Core.
metadata:
  discovery: lazy
  traits: .NET|CSharp|VisualBasic|DotNetCore
---

# ASP.NET Web API OData Migration Compatibility Gate

## Overview

Run this gate before changing OData packages, formatters, serializers, models,
or route ownership in a scope that serves OData. Start with the applicability
check, not a full endpoint census. An externally-consumed wire contract includes
callers outside the coordinated migration, even on a private network. No in-repo
client does not mean no external consumer.

`Microsoft.AspNet.WebApi.OData` 5.x serves OData v3;
`Microsoft.AspNet.OData` serves OData v4. `Microsoft.AspNetCore.OData` is v4-only,
and ODataLib 7 dropped Atom support. An API rename or matching EDM model cannot
preserve a v3/Atom protocol contract.

This gate covers OData only. JSON/XML responses without OData are not a STOP
signal: `migrating-mvc-content-negotiation` preserves their shape through its
Serialization Naming Inventory and response baseline.

## Workflow

- [ ] Check whether the scope serves OData
- [ ] Inventory the OData endpoints and their consumers
- [ ] Record a PASS or STOP for the intended migration scope
- [ ] Choose preservation on STOP; load the v4 recipe only after PASS
- [ ] Verify wire conformance before moving traffic

## Applicability Check

Reuse the task's project/usage inventory, including dependent Framework hosts
when changing a library. The gate applies when the affected scope, or a host it
serves, serves OData: a reference to `Microsoft.AspNet.WebApi.OData`,
`Microsoft.AspNet.OData`, `Microsoft.Data.Services` (not `.Client`) or
`System.Data.Services`; an `ODataController`, `EntitySetController`, or WCF Data
Services `DataService<T>`; an OData route or `$metadata` endpoint; an Atom
formatter; or an `ODataEntityTypeSerializer` subclass. `Microsoft.Data.OData`
alone is not a serving signal: OData clients and older Azure SDKs (e.g.
`WindowsAzure.Storage`) bring it in. When it is the only OData reference, look
for the serving signals above and for an `ODataMessageWriter` writing an HTTP
response (e.g. in an `IHttpHandler` or action), which serves OData without a
route or formatter; with none, record NOT APPLICABLE as client or transitive use.
An explicit OData hint (Step 2) also makes the gate apply, even without these
signals.

When package and project evidence shows none of these, record NOT APPLICABLE
with that evidence and return to the calling workflow without the inventory or
v4 recipe. JSON/XML actions, WCF (other than WCF Data Services) or ASMX services,
Razor views, and unknown
external consumers of non-OData endpoints do not make this gate apply; hand
JSON/XML responses to `migrating-mvc-content-negotiation`. Unknown OData evidence,
such as package references or formatter registration inside a library you cannot
read, requires the full gate.

## Step 1: Inventory OData Contracts

Inspect the Framework host and its referenced response-model/serialization
libraries, configuration, tests, API documentation, and repository hints for
the OData scope. Include C# and Visual Basic registrations and inherited
serializers.

Record the current Project Approach and which runnable Framework host will
retain protected endpoints. Run the inventory before retargeting the project;
if the approach or retained host is unknown, STOP and resolve that evidence.

Extend the calling Framework migration's Baseline Capture instead of making a
second endpoint list. Keep its status codes, auth rules, and custom headers
for final verification; add the fields below for the gate decision. Reuse a
current baseline with evidence, filling gaps rather than replacing it.

For each affected OData endpoint, record method/URL, consumers, protocol version,
negotiated media types, formatter and serializer registration paths, and
baseline evidence with source locations. Trace registration helpers and
environment conditions to the effective configuration; a text search is only
discovery, not proof of absence. Treat incomplete registration or protocol
evidence as unknown, not compatible.

## Step 2: Apply the Mandatory Compatibility Gate

Evaluate every signal below independently for the OData scope.
Any present signal means STOP automated migration for that scope.

| Signal | Detection evidence | Decision |
| --- | --- | --- |
| Atom formatters | The effective formatter set is Atom-only (including when clearing/replacing defaults leaves only Atom-capable formatters), or consumers require `application/atom+xml`; trace `ODataMediaTypeFormatters.Create()`, `SupportedMediaTypes`, and registration helpers. Clearing defaults then registering JSON-only formatters is not an Atom signal. | STOP |
| Custom OData serializer | A direct or indirect `ODataEntityTypeSerializer` subclass, or a serializer-provider registration selecting one, customizes the existing response. Inspect overrides and registration even if the CLR model is unchanged. | STOP |
| Required v1-v3 protocol | An endpoint serves OData v1-v3 (for example `Microsoft.AspNet.WebApi.OData` 5.x or `Microsoft.Data.OData`), including JSON-only feeds, and any of its consumers is outside the coordinated migration or unknown. The target serves only v4. | STOP |
| Explicit OData hint | Repository documentation, contract tests, client bindings, or the user's own words name an OData endpoint, feed, protocol version, or format to preserve. General wording such as "keep existing behavior", and text written by the plan itself, is not a hint. | STOP |

STOP also when OData evidence is unknown. Absence of Atom is not evidence that
v3 JSON can become v4 JSON. A pinned non-OData JSON/XML shape is not a signal
here; `migrating-mvc-content-negotiation` preserves and verifies it.

Record PASS only when all four signals are absent, the inventory is complete,
and the source protocol and required response contract are supported by the
target. Persist the scope, each signal's present/absent/unknown result, evidence
locations, unresolved questions, decision, and preservation choice as described
in Gate Records below. An obsolete-package warning, a successful build, or owner approval to
investigate is not a PASS.

OData endpoints are never covered by an own-pages record (`JSON/XML actions read
only by this app's pages` in `scenario-instructions.md`), even when listed: they
take this gate as normal.

## Gate Records

In a managed task, write the inventory and per-scope evidence under
`## Wire Compatibility` in `progress-details.md`; put the verdict and a relative
link to that section in `task.md`. Keep the executor return compact: decision,
blocked scope, and record path, not the full inventory.

Record the owner's preservation choice and approved Project Approach changes
immediately in `scenario-instructions.md` through the existing workflow, with
the affected scope and evidence link. Do not imply approval that was not given.
For a direct invocation without task state, use
`.github/upgrades/wire-compatibility.md` for the scoped evidence and decisions;
link that record when a managed scenario is later created.

On resume, read these records first; reuse still-current evidence and the
recorded owner decision. Re-evaluate only changed or unresolved scope, and ask
again only when the required decision changes, was never recorded, or present
evidence contradicts it. Re-evaluate a recorded STOP whose only evidence was a
non-OData response, unknown consumers of a non-OData endpoint, or general
preservation wording by rerunning the Applicability Check: record NOT APPLICABLE
only for scope shown not to serve OData, and take any OData scope it still covers
through the full gate.

## Step 3: Preserve or Migrate

On STOP, do not remove the OData v3 packages or their shared/transitive
dependencies. Keep the live host's formatter, serializer, model, and route
registrations intact. Do not install a v4 replacement or change response
serialization as an automatic fix.

For an **in-place** plan, STOP the entire host conversion before retargeting,
SDK conversion, package replacement, or endpoint edits. Preserving a route
inside the same project being converted does not preserve a runnable Framework
host. Request owner-approved replanning to a separately hosted side-by-side
preservation scope before proceeding, whether the chosen path is YARP or raw
MVC. Do not silently change confirmed options. Through the existing planning
workflow, update the Project Approach, task scopes, and dependencies so the
original Framework host remains runnable while the Core candidate is built.
A PASS for another endpoint in that host does not authorize in-place conversion.
If conversion already started, pause further changes and request an approved
recovery plan for the original host; do not claim the preservation path is ready.

Recommend keeping the endpoint on the Framework host behind YARP by default.
Alternatively, agree a separately scoped hand-rewrite as raw ASP.NET Core MVC
returning the original content shape, status, content type, headers, and query
behavior; do not substitute an OData v4 controller. Raw MVC is not an automatic
protocol emulator: preserve metadata, paging/continuation links, errors, and
batch semantics if consumers use them, or keep those operations proxied.
Ask the owner to choose the preservation path before implementation.
Keep the Framework endpoint and its dependencies until the replacement is proven
and cutover is separately approved; choosing MVC does not turn STOP into PASS.

On PASS with OData usage, read [the v4 migration recipe](ref/v4-migration.md)
and apply it only to that scope. On PASS without OData usage, return the gate
result to the calling migration task; do not add an OData package.
If a protected endpoint shares packages or configuration with another endpoint,
split the migration scope rather than using the other's PASS to remove them.

## Step 4: Verify Before Moving Traffic

Compare the same representative requests against the original endpoint and
the candidate, not two URLs that both proxy to the original. Require matching
status, contract-relevant headers (including content type), and structural and
semantic JSON/XML bodies: names, types, namespaces, meaningful element order,
metadata, paging links, errors, and supported query/batch behavior. Document
any normalization for nondeterministic values; never normalize away shape drift.
Do not replay mutating requests against live state without side-effect isolation.

Dual-host response conformance complements this pre-migration gate: it catches
shape drift the inventory misses, but cannot waive a STOP or make OData v4
support a v3/Atom contract. Keep traffic on the original endpoint if conformance
is missing or fails. Route ownership alone does not establish wire compatibility.

## Decomposition Rules

Pins do not propagate to subtasks. Add `#skill:migrating-webapi-odata` only to
a child task that converts or retargets the HTTP host project serving an OData
scope, or touches an OData endpoint, its response model/serializer, a shared
OData dependency, or its traffic cutover. Give every other child the one-line
note `OData gate: not applicable to this child (no OData endpoint or dependency) — <link to the record>`
instead of the pin.
Carry the scoped gate result, evidence link, and recorded preservation decision
into each pinned child `task.md`; children reuse the recorded verdict and rerun
the gate if evidence or scope changes.

## Acceptance Examples

Use [the generic compatibility examples](ref/compatibility-examples.md) to
check the four independent stop signals, unknown evidence, NOT APPLICABLE
hand-offs, and a valid PASS.
