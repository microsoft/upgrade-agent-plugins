# Generic Wire-Compatibility Acceptance Examples

Each case is an independent synthetic application. All unspecified signals
are absent with a complete inventory, except in the explicitly unknown cases.
For every STOP, retain the original packages and registrations and recommend
YARP or a separately agreed raw MVC preservation task, not automatic OData v4.
Every NOT APPLICABLE case returns to the caller without installing OData; any
JSON/XML responses it names go to `migrating-mvc-content-negotiation`, which
keeps their names, types, and structure and verifies them against a baseline.

| Case | Original evidence | Expected decision |
| --- | --- | --- |
| Atom-only feed | `/inventory/feed` registers only formatters selected by `SupportedMediaTypes` containing `application/atom+xml`; deployed clients request Atom. No custom serializer or OData hint exists. | STOP |
| Custom serializer | `/inventory/items` serves OData v4 JSON, but `InventorySerializer` indirectly inherits `ODataEntityTypeSerializer` and overrides `CreateEntry` to append a property. No Atom formatter or OData hint exists. | STOP |
| JSON-only v3 feed | `/inventory/v3` has external clients requiring OData v3 JSON and no Atom formatter or custom serializer. The target offers only v4. | STOP |
| v3 feed with unknown consumers | `/catalog/v3` is served by `Microsoft.AspNet.WebApi.OData` 5.x. No client exists in the repository and no document lists consumers. Unknown consumers of an OData v3 endpoint keep the v1-v3 protocol signal open. | STOP |
| OData repository hint | `api-contract.md` states: "Partner integrations read the `/inventory/feed` OData feed; preserve it." No Atom or customization is found; the hint alone blocks automatic conversion. | STOP |
| Unknown registration | An OData feed's effective formatter registration is inside an unavailable shared library. A local search found no Atom references, but cannot establish absence. | STOP |
| In-place Atom feed | Project Approach is In-place. `/inventory/feed` still serves external Atom clients from the project about to be retargeted. Keep that Framework host runnable and request owner-approved side-by-side replanning before any project conversion. | STOP |
| Compatible v4 service | `/internal/catalog` uses `Microsoft.AspNet.OData`, stock OData v4 JSON formatters/serializers, and a complete consumer and schema inventory. All callers are in the coordinated upgrade and the target supports the required contract. | PASS |
| JSON-only formatter replacement | A stock OData v4 service clears defaults then registers JSON-only formatters. Its complete inventory confirms no Atom clients, custom serializers, v1-v3 consumers, or OData hints; the target supports its contract. Clearing defaults alone is not an Atom signal. | PASS |
| Pinned JSON response | `/api/stock` is non-OData; a client schema requires `{"item_code":"B7","units_available":4}`. A naive candidate emits `{"itemCode":"B7","unitsAvailable":"4"}`. No OData package, controller, or route exists. The schema becomes the content-negotiation baseline obligation, not a STOP. | NOT APPLICABLE |
| Pinned XML response | `/api/stock.xml` is non-OData; a contract test pins `<stock xmlns="urn:inventory"><code>B7</code><units>4</units></stock>` and that child order. Content negotiation keeps the namespace and child order and runs that test against the candidate. | NOT APPLICABLE |
| JSON API, unknown consumers | `/api/orders` returns JSON from an `ApiController`. No OData package, controller, or route exists, and nobody can say who else calls it. Unknown consumers of a non-OData endpoint do not block; content negotiation keeps its shape and compares it to the baseline. | NOT APPLICABLE |
| General preservation wording | The user asked to "keep existing behavior", and the plan repeated it. No artifact or user statement names an endpoint, protocol, or format, and no OData exists. General wording is not a hint. | NOT APPLICABLE |
| Razor views only | The affected MVC site has only HTML view actions, no API/raw-response actions, no shared response-model/formatter dependencies, and no preservation hint. Existing inventory proves those boundaries. Skip the full census and return to the caller. | NOT APPLICABLE |
| Non-serving library | The changed JSON serializer writes local settings; the usage inventory proves no Framework HTTP host consumes its models or output. Skip the full gate without adding OData. | NOT APPLICABLE |

## Example Gate Record: Atom-Only Feed

- Scope: `GET /inventory/feed`, its formatter registration and the OData v3
  packages it depends on.
- Evidence: `ODataConfig.Register` clears the default formatters and adds only
  the Atom-capable ones from `ODataMediaTypeFormatters.Create()`; the deployment
  guide documents device clients requesting `application/atom+xml`.
- Signals: Atom formatters present; custom OData serializer absent; required
  v1-v3 protocol present; explicit OData hint absent.
- Decision: STOP. `Microsoft.AspNetCore.OData` cannot serve Atom, so no package
  rename or EDM model change preserves this contract.
- Preservation: recommend keeping `/inventory/feed` on the Framework host behind
  YARP, and ask the owner to choose before implementation.

## Mixed Scope

If the compatible v4 service and the Atom feed share a Framework host, PASS
for `/internal/catalog` does not permit removing the feed's v3 packages,
formatters, shared central versions, or proxy route. Split their tasks and
carry each decision into its own children. Unknown ownership of a dependency
keeps that cleanup stopped.

For an in-place plan, that split must happen at the host/project level, not
only in the endpoint task list. Leave the original host unchanged, obtain
approval for side-by-side preservation, and update the plan before creating
the separate candidate. A previously approved in-place plan is not approval
for that change in approach. Non-OData JSON endpoints on the same host still
follow content negotiation; the STOP covers the OData scope and the host
conversion it blocks, not unrelated projects.
