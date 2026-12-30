# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

SpannerCG (`@google-cloud/spannercg`) parses repositories into a graph of symbols (nodes) and relationships (edges), and serves it to AI agents over MCP. A platform team indexes each repo and publishes its graph to a shared Cloud Spanner instance; engineers' agents read it without indexing locally. It also runs on a local Spanner Omni container, or purely locally on SQLite.

It is derived from [CodeGraph](https://github.com/colbymchenry/codegraph), so internal names keep the old brand (`CodeGraph` class, `src/bin/codegraph.ts`, `codegraph-kernel/`, the `codegraph-registry` database). User-facing names are `spannercg`, `SPANNERCG_*` and `.spannercg/`.

User docs: `README.md` (quick start), `repo-management.md` (platform team), `using-spannercg.md` (engineers), `terraform/README.md`.

## Commands

Node `^22.16.0 || >=24`. There is no linter; `tsc` strict mode (including unused locals/parameters and `noUncheckedIndexedAccess`) is the static check, and it covers `src/` only, not tests.

```bash
npm ci
npm run build                                  # tsc + copy assets into dist/ and terraform/
npm test                                       # full suite; build first
npx vitest run __tests__/glyphs.test.ts        # one file
npx vitest run __tests__/graph.test.ts -t "x"  # by test name
npx vitest run --coverage                      # CI's unit job; per-file thresholds in vitest.config.ts
npm run cli -- index /path/to/repo             # build, then run the CLI
./scripts/local-install.sh                     # link this branch as global `spannercg` (--undo to restore)
npm run eval -- /path/to/indexed/repo          # retrieval-quality eval; needs a local index there
npm run build:kernel                           # optional native kernel; needs Rust
```

- **Build before testing.** Many tests spawn `dist/bin/codegraph.js` or worker files, so a stale `dist/` tests old code.
- `npm run test:eval` matches no test files and exits 1. Use `npm run eval`.

### Spanner integration tests

`*-omni.test.ts` suites skip unless `SPANNERCG_OMNI_ENDPOINT` or `SPANNERCG_OMNI_REQUIRED=1` is set, so a green `npm test` says nothing about Spanner behavior. To run them (x86_64 Linux with Docker):

```bash
bash scripts/ci/omni-start.sh 2026.r4-lts.1    # needs a built dist/
SPANNERCG_OMNI_ENDPOINT=127.0.0.1:15000 SPANNERCG_OMNI_REQUIRED=1 \
  npx vitest run __tests__/stateless-writer-omni.test.ts \
  --fileParallelism=false --maxWorkers=1 --testTimeout=120000 --hookTimeout=180000
```

Use `describeOmni` and `requireOrSkipOmni` from `__tests__/helpers/omni-test-env.ts`; never return early when Omni is down.

## Architecture

The central idea is **index locally, serve remotely**. Extraction and resolution always run against local SQLite (`node:sqlite`); Spanner receives a finished graph. `src/index.ts` (`CodeGraph`) is the facade that sequences everything, and `src/bin/codegraph.ts` holds all CLI commands.

### Write path (`indexAll` / `sync` / `pushToSpanner` in `src/index.ts`)

1. **Extract** (`src/extraction/`): scan files, parse with tree-sitter in a worker pool, and store nodes, structural edges and *unresolved references*. Per-language configs are in `languages/`; Vue, Svelte, Astro, Razor and similar have standalone extractors.
2. **SCIP overlay** (`scip-adapter.ts`, only with `--scip`): writes compiler-verified edges and consumes the references of covered files *before* resolution, so name matching never guesses there. Tree-sitter stays the only producer of nodes.
3. **Resolve** (`src/resolution/`): the remaining references go through imports, name matching and `frameworks/` resolvers. `callback-synthesizer.ts` then adds dynamic-dispatch edges (callbacks, event emitters, Redux, Celery, ...) tagged `provenance: 'heuristic'`; `SYNTH_PASSES` order decides which duplicate edge wins.
4. **Push** (`src/db/spanner-push.ts`, then `src/registry/registry-push.ts`): diffs per-file fingerprints and transfers only changed files. The package version is part of the fingerprint, so a version bump re-pushes every file. With a registry target, both pushes run as one job claimed in `job-ledger.ts`, with heartbeats and an epoch fence checked around remote writes so a superseded writer stops itself.

`--no-local-state` (alias `--ephemeral`) is the CI mode: a scratch database in `$TMPDIR` replaces `.spannercg/`, and `sync` first hydrates it from Spanner with only the rows the changed files need (`spanner-hydrate.ts`).

### Read path

`src/mcp/` or the CLI → `src/context/` and `src/graph/` → the `GraphStore` interface (`src/db/driver.ts`).

- `SqliteStore` wraps the synchronous `QueryBuilder` (`queries.ts`). `GraphStore` types are derived from `QueryBuilder`, so changing a signature there changes every backend.
- `SpannerStore` serves "attached" read-only repos, wrapped in `BatchingStore`, which merges per-node lookups into batched queries. `search-shim.ts` builds an in-memory SQLite FTS index from the remote nodes so search results match local ones exactly.
- Every Spanner read is a network round trip. Fetch per BFS level (`getEdgesForNodes`, `getNodesByIds`), never per node.
- Edge order is behavior: traversal keeps the first edge per node, so stores must return edges kind-first (`compareEdgesCanonical`).

### Databases and configuration

- Spanner has one graph database per repo (`cg-<repoId>`, `src/db/schema.spanner.sql`) plus one shared registry (`src/registry/schema.registry.sql`) that maps repo IDs to databases and holds the symbol catalog and job ledger.
- A committed `spannercg.json` holds only repo identity and corpus settings, **never cloud coordinates**. Those come from `SPANNERCG_SPANNER_*` variables or `~/.config/spannercg/config.json`, taken entirely from one source or the other (`connection-profile.ts`). `attach-resolver.ts` turns a `repoId` into a database.

### MCP server

`spannercg serve --mcp` normally runs as a thin per-client proxy to one detached daemon per project, which owns the file watcher and database handle; it falls back to serving directly (see the header of `src/mcp/index.ts`). `repo-router.ts` opens other repos on the instance by name.

Agents see only `spannercg_explore` by default, plus `spannercg_list_repos` when a shared instance is configured. Other tools in `tools.ts` need `SPANNERCG_MCP_TOOLS`. Explore output must never tell the agent to `Read` an elided body; point it back to `spannercg_explore`. Agent guidance lives in `server-instructions.ts`, which has tested length limits.

### Native kernel (`codegraph-kernel/`)

An optional Rust addon that speeds up extraction for the languages in `DEFAULT_ROUTED` (`src/extraction/kernel/index.ts`), falling back to WASM when absent. Its output must match the WASM extractor exactly, so an extraction change to a routed language must be made in both. Check with `node scripts/kernel-parity.mjs <dir>`; the kernel parity tests skip when no kernel is built.

## Change rules

- **Extraction output changed** (new language, edge kind, synthesizer, materially different edges): bump `EXTRACTION_VERSION` in `src/extraction/extraction-version.ts`. Not for pure bug fixes, CLI changes or schema-only migrations.
- **`NODE_KINDS` / `EDGE_KINDS`** (`src/types.ts`): append only. The order is the kernel's wire format.
- **SQLite schema**: update `schema.sql`, add a migration and bump `CURRENT_SCHEMA_VERSION` in `migrations.ts`, and consider the Spanner equivalent.
- **Spanner or registry schema**: edit the file under `src/`, then run `npm run build` to refresh the committed copies in `terraform/modules/spannercg/schemas/`. A test requires them to be identical.
- **Spanner access**: only `src/db/spanner-client.ts` may import `@google-cloud/spanner`. BatchWrite can replay, so mutation groups must be idempotent: never `.insert()`. `__tests__/architecture-guards.test.ts` enforces these and other boundaries, including exact strings in the README, workflows and `scripts/ci/`.
- **Performance work**: the graph must not change. Compare `node scripts/dump-graph.mjs <repo>` output before and after.
- **Version bump**: after changing `package.json` and the lockfile, run `npm run sync:plugin-version`. It does not touch `terraform/`; update the version there by hand (`grep -rn <old-version> terraform`).

## Stale references

- Code comments cite `docs/design/*.md`, which is not in this repository.
- `BUNDLING.md` describes `install.sh`, `install.ps1` and `release.yml`, which do not exist here. Releases go through `.github/workflows/npm-publish.yml` on `v*` tags.
- `src/db/memory-mirror.ts` is not imported anywhere; attached reads use `BatchingStore`.
