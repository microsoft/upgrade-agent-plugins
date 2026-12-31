# Diagnostic-specific TypeScript migration

Use a recipe only when the selected compiler reports the matching diagnostic and the cause fits the project. Inspect the exact failing config with `--showConfig -p <config>`; do not assume the repository-root config owns every error.

Apply the fix to the owning config or source contract, then rerun the affected project and its actual build/typecheck. The calling workflow owns validation and forbidden-fix rules; for compiler upgrades, follow the per-hop validation loop and Forbidden Fixes in the `typescript-compiler-upgrade` skill.

## TS5102: removed baseUrl

When the compiler rejects `baseUrl`, preserve the import mappings it previously supplied. For `baseUrl: "./src"` with `"@app/*": ["*"]`, remove `baseUrl` and change that mapping to `"@app/*": ["./src/*"]`. Preserve other mappings and their fallback order.

Only if bare imports relied on `baseUrl` as a lookup root, preserve that lookup too: an import of `"value"` resolving to `src/value.ts` needs a mapping such as `"*": ["./src/*"]`. Do not add a catch-all by default.

Use the existing `ts5to6` migration tool command in [5to6.md](./5to6.md): `npx -y @andrewbranch/ts5to6 --fixBaseUrl tsconfig.json`, substituting the appropriate entry config. Review its resulting mappings. TypeScript `paths` does not rewrite emitted imports, so confirm the runtime/bundler resolves the same aliases.

## TS5011 and TS6059: source root and output layout

TS5011 requests an explicit source root; TS6059 identifies an input outside the configured root. Inspect the project's inputs and imports, then choose their common source root relative to the owning config. Do not shrink the input set merely to discard errors.

For `configs/tsconfig.json` compiling `../src/index.ts`, `rootDir: "../src"` includes the source; `rootDir: "./src"` points to a different directory. With `outDir: "../out"`, verify the intended output is `out/index.js`, not `out/src/index.js`.

`rootDir: "./src"` is appropriate only when it contains that project's non-declaration inputs and preserves its expected emitted/declaration paths. Keep roots local to each referenced project and verify its consumers still build.

## TS6379: composite projects and incremental checks

Inspect the failing project's effective configuration. If it explicitly combines `composite: true` with `incremental: false`, remove the conflicting `incremental: false` setting. Preserve `composite`, project references, and declaration checking; rerun the project and its reference/consumer build.

## Missing Node globals and CSS module types

For missing `Buffer` or `process`, check the installed Node type definitions and the failing project's `types` list. Include `node` in that list without discarding existing entries. Use definitions compatible with the project's runtime rather than adding an unrelated environment.

For TS2307 on CSS module imports, use the build tool's supported declarations or declarations matching the actual exported selectors. A CSS module's default class-name mapping is not the same contract as a plain stylesheet side-effect import.

For a module exporting a `button` class, an accurate declaration can be:

```ts
declare module "*.module.css" {
  const classes: Readonly<{ button: string }>;
  export default classes;
}
```

Adapt the exported names to the actual styles. Do not replace them with an untyped wildcard. A consumer assigning `styles.button` to a number must still fail typechecking; also rerun the framework/bundler check.

## Buffer ownership

For an `ArrayBufferLike`/`ArrayBuffer` mismatch, inspect the API's ownership contract: the input may wrap a `SharedArrayBuffer`. An assertion does not turn a shared buffer into an ordinary buffer.

If the API explicitly requires an owned copy, copy the view's bytes:

```ts
export function ownedBytes(bytes: Uint8Array<ArrayBufferLike>): Uint8Array<ArrayBuffer> {
  return new Uint8Array(bytes);
}
```

Check byte content, view boundaries, and mutation independence. Do not introduce this copy into an API that requires zero-copy or shared-buffer behavior.

## Source values and iterator completion

For unknown-value errors, narrow according to the established input contract rather than asserting a type. For a function that accepts strings and rejects other inputs:

```ts
export function text(value: unknown): string {
  if (typeof value !== "string") throw new TypeError("Expected a string");
  return value.trim();
}
```

For iterator errors, distinguish completion from a yielded value. When the established contract rejects empty collections:

```ts
export function first<T>(items: readonly T[]): T {
  const result = items.values().next();
  if (result.done) throw new RangeError("No values");
  return result.value;
}
```

Check `done`, not whether `value` is `undefined`: an iterator may legitimately yield `undefined`. Exercise valid inputs and the contract's rejection behavior. If the intended behavior is unknown, follow the calling workflow's existing usercode-bug handling rather than inventing a new contract; for compiler upgrades, this is Usercode Bugs in the `typescript-compiler-upgrade` skill.
