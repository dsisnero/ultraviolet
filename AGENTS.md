# Ultraviolet

> **How to resume:** read `plans/parity.md` first and use its **Where we are**
> block (current focus + ordered "Next up"), then run `make lint`, `make test`,
> and `make inventory`. Details: [docs/resuming.md](docs/resuming.md). Do not
> re-derive state from git.

Crystal port of Charm's ultraviolet (Go) from
[charmbracelet/ultraviolet](https://github.com/charmbracelet/ultraviolet),
vendored at `vendor/ultraviolet/` (commit `8ecbcf0`, behavior fully ported;
refresh record in [plans/commit_8ecbcf0.md](plans/commit_8ecbcf0.md)).

## Commands

```bash
make install    # shards install
make update     # shards update
make format     # crystal tool format src spec
make lint       # ameba src spec
make test       # crystal spec
make inventory   # porting audit gate for the curated Go ledger
make parity      # porting inventory + audit + typed reconcile
make check-win32 # type-check the Win32 console readers (cross-target)
make update_dependents # move sibling dependents onto the newest pushed tag
make clean       # remove temp/, .crystal-cache/, examples, and build artifacts
```

Run gates on project code only: never format or lint `lib/`, `vendor/`, or
generated example binaries. `lint`, `format`, and `test` strip macOS AppleDouble
`._*` sidecars first; see [Environment notes](docs/resuming.md#environment-notes).

## Docs

- [Resuming work](docs/resuming.md)
- [Architecture](docs/architecture.md)
- [Development](docs/development.md)
- [Coding Guidelines](docs/coding-guidelines.md)
- [Testing](docs/testing.md)
- [PR Workflow](docs/pr-workflow.md)
- [Porting map](PORTING.md)
- [Parity plan](plans/parity.md)
- [Parity inventory](plans/inventory/)
- [Tutorial](docs/TUTORIAL.md)
- [API reference](docs/API_REFERENCE.md)
- [Changelog](CHANGELOG.md)
- [Examples](examples/)

## Principles

1. Upstream behavior is the source of truth; `vendor/ultraviolet/` wins over
   local preference.
2. Port behavior, not style.
3. Port upstream tests early and never weaken assertions.
4. Track parity in `plans/parity.md` and the `porting` ledger (`plans/inventory/`
   is the reviewable manifest; `plans/project/` is the ignored SQLite store).
5. Commit one completed feature at a time.

## Releasing

`shards` resolves a dependency by its highest release tag, so work on `main`
reaches a consumer only after it is tagged. Upstream publishes no tags, so this
port numbers itself: patch bumps on the `1.1` line (`1.1.2`, `1.1.3`, …) until
upstream cuts a tag at `1.2` or above, after which the port follows upstream's
numbers. See [Versioning](CHANGELOG.md#versioning).

Every release:

1. `make format-check && make lint && make test && make parity` — green on the
   commit you are about to tag.
2. Bump `version:` in `shard.yml` and add a `CHANGELOG.md` section. **Keep it
   equal to the tag**: a mismatch lets `shard.lock` record a version that no
   tag provides, which breaks dependents on their next update.
3. `git commit -m "chore(release): vX.Y.Z"`, then `git tag -a vX.Y.Z -m "…"`
   and `git push origin main --follow-tags`.
4. `make update_dependents` — moves the sibling checkouts (`../lipgloss`,
   `../bubbletea.cr`, `../bubbletea.cr/bubbletea-examples`, `../bubbles`,
   `../bubbles-examples`) onto the new tag. It warns when `main` carries
   untagged `src/` or `shard.yml` changes and stays quiet for tooling/docs-only
   commits; `DRY_RUN=1` reports without changing anything. `../bubbles` matters
   even though it reaches ultraviolet transitively through bubbletea: its lock
   still pins the old version.
   Each dependent refreshes `ultraviolet` **plus this manifest's own
   `dependencies:`** (`ansi`, `terminfo`, `uniwidth`, `colorful`, `mosaic`).
   `shards update <name>` only re-resolves the names it is given, so a new
   ultraviolet that needs a newer `ansi` would otherwise keep the dependent's
   stale lock and fail to compile (`undefined constant Ansi::Grapheme`, once).
5. Verify as a consumer, not from the working tree:

   ```bash
   cd "$(mktemp -d)"
   printf 'name: app\nversion: 0.1.0\ndependencies:\n  bubbletea:\n    github: dsisnero/bubbletea.cr\n' > shard.yml
   shards install && grep -A2 '^  ultraviolet:' shard.lock
   ```

Never move or delete a published tag: locks elsewhere pin it by name, and a
missing tag fails their `shards install` with "Locked version … was not found
in git". Tagging is additive — publish a new patch instead.

## Parity tooling

The active cross-language parity skill is `porting-parity`
(`${HOME}/.agents/skills/porting-parity`; override with `PORTING_SKILL_DIR`).
It owns the ledger, CLI and workflow engine; there is no curated TSV, no
sidecar metadata and no copied parity library. Install the verified host release
into the cache and export its path:

```bash
export PORTING_BIN="$(sh "${HOME}/.agents/skills/porting-parity/scripts/resolve.sh")"
"$PORTING_BIN" capabilities   # needs native_discovery, typed_extraction, sqlite
```

`make inventory` and `make parity` call `"$PORTING_BIN"` (set `PORTING_BIN` to
skip resolution, or `PORTING_VERSION` to pin a cached release). Never copy
parity logic into this repo.

Ledger layout:

- `porting.json` — source/target roots, SQLite store path, planning scope and
  reconciliation inputs (written by `reconcile --typed`).
- `plans/parity_rules.yml` — Go→Crystal naming rules.
- `plans/inventory/go_baseline.json` — committed seed and review export of the
  SQLite ledger (`schema_version: 1`). Never hand-edit statuses; update the
  store and export again.
- `plans/inventory/go_scope.json` — the curated scope of 1,014 tracked Go
  declarations (954 ported APIs/tests plus 60 documented intentional
  divergences mapped to `ported` with documentation references and notes). The
  baseline also discovers 719 declarations outside this scope; they stay
  `missing` and audit warns that they are outside the configured scope.
- `plans/generated/parity/go/` — typed source/target declaration snapshots and
  reconciliation report (`report.json`).
- `plans/project/` — the live SQLite store (ignored; initialize on a fresh
  clone, do not commit).

The live store is created once from the committed manifest:

```bash
mkdir -p temp
printf '{"version":1,"store":"project","seed":"plans/inventory/go_baseline.json"}\n' > temp/init.json
"$PORTING_BIN" initialize --config porting.json --request temp/init.json
```

Gates (the Go ledger tracks test declarations, so pass `--include-tests`):

```bash
"$PORTING_BIN" inventory --config porting.json
"$PORTING_BIN" audit --config porting.json --language go --include-tests
"$PORTING_BIN" reconcile --typed --config porting.json \
  --source-language go --target-include src --include-tests
```

`make inventory` runs the audit gate; `make parity` runs inventory, audit and
reconcile. Record row changes through `"$PORTING_BIN" update --config
porting.json --request <file>` (ordinary statuses are `missing`, `in_progress`
and `partial`; `ported` requires `complete` with verification evidence), then
export the store:

```bash
"$PORTING_BIN" export --config porting.json \
  --out plans/inventory/go_baseline.json
```

The adoption mapping from the retired TSV: Go `func`/`struct`/`const`/`type`
IDs normalized to canonical `function`/`type`/`constant`/`interface` kinds;
`intentional_divergence` rows became `ported` with a `documentation` reference
(`plans/parity.md` or `plans/conformance-assessment.md`) and an `intentional
divergence:` notes prefix; the undiscoverable function-local example type
`examples/advanced/splits/main.go::struct::Named` was dropped from the tracked
scope. Use `"$PORTING_BIN" worklist --config porting.json` to inspect
reconciliation gaps.

## Session continuity (read this first)

`plans/parity.md` is the single source of truth for where we are. At the start
of every session:

1. Read `plans/parity.md` and use its **Where we are** block to find the current
   focus, the ordered "Next up" list, and per-area chunk status. Do not
   re-derive state from git history.
2. Skim `git log --oneline -10` and `git status` to confirm the working tree.
3. Run `make lint`, `make test`, and `make inventory` before changes to confirm
   a clean baseline.

See [docs/resuming.md](docs/resuming.md) for the full resume checklist.

### Keeping `plans/parity.md` resumable

- `plans/parity.md` starts with a **Where we are** block (`Current focus`,
  `Next up`, chunk status by area). Keep it accurate after every feature.
- Work items are feature-sized (roughly one branch/commit). Per-symbol state
  lives in the `porting` ledger (`plans/inventory/go_baseline.json` export),
  not in the plan.
- If `plans/parity.md` grows too large, split it into `plans/<area>.md` files,
  link each from `plans/parity.md`, and mark each split file
  complete/in-progress plus the file being worked on next.

### Definition of done for every feature (required)

A feature is complete only when all of the following are true, and all of it
must be committed as **one** atomic commit before starting the next feature:

1. the API surface is implemented;
2. upstream tests (or equivalent characterization specs) exist and pass;
3. gates pass: `make lint`, `make test`, and `make inventory` — plus
   `make check-win32` when the feature touches `{% if flag?(:win32) %}` files;
4. parity ledger rows for the feature are updated through the `porting` store
   and exported to `plans/inventory/go_baseline.json`, and `make inventory`
   passes — it checks scoped rows against the pinned tree and validates every
   reference path;
5. `plans/parity.md` status is updated and the **Where we are** block refreshed
   (current focus + next up);
6. any intentional divergence is documented (in `plans/parity.md` and/or the
   commit message).

### Commit message

Start with `port:` and a one-line feature name, then bullets for what changed,
then the upstream revision (`charmbracelet/ultraviolet 8ecbcf0`). Include
new/changed files, divergences, and the gate results so a new session can
resume from the commit alone.

### Session completion

Work is not complete until the commit is pushed:

```bash
git pull --rebase
git push
git status  # must report up to date with origin
```
