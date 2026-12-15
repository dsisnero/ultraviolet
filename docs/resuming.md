# Resuming Work

This is the first thing to read in a new session. It takes a few minutes to get
back to a known-good state.

## 1. Read where we are

- `plans/parity.md` — start at the **Where we are** block. It names the current
  focus, the ordered "Next up" list, per-area chunk status, and any scoping
  notes or gotchas, plus the last commit and current gate results. Do not
  re-derive state from git history.

- `plans/inventory/go_baseline.json` — the committed review export of the
  `porting` SQLite ledger (the live store is `plans/project/`, ignored). The
  curated planning scope is `plans/inventory/go_scope.json`. On a fresh clone
  initialize the store from the manifest, then run `make inventory` before
  trusting it: it fails on a stale scoped row and on a missing reference path.
  Use `"$PORTING_BIN" worklist --config porting.json` to see reconciliation
  gaps inside the current chunk.

## 2. Confirm the working tree

```bash
git log --oneline -10
git status
```

The last commit should be the previous feature (`port: ...`), committed
atomically. If the tree is dirty, finish or stash before starting.

## 3. Confirm a clean baseline

```bash
make lint
make test
make inventory
```

Add `make check-win32` when the work touches win32-gated files,
`make test-linux` (Apple `container` or docker) when it touches the unix IO /
poll readers, and `make check-examples` when the public API changes — examples
are not in the suite, so only that target notices when they stop compiling. CI
runs the same suite on ubuntu, macOS and Windows.

All of these must pass before changing anything. `make inventory` runs the
`porting` audit gate from the installed `porting-parity` skill. The parity
gates do not run in CI.

## 4. Pick the next feature

Take the first unchecked item in the **Next up** list (or the next `[ ]` item in
the current phase). If `plans/parity.md` has a **Resume here** block, start with
its repro command before the generic steps below.

1. Read the upstream source under `vendor/ultraviolet/` and the nearest upstream
   tests.
2. Port the tests first (red → green); never weaken assertions.
3. Satisfy the **Definition of done** in `AGENTS.md` (API, tests, gates,
   inventory rows, `plans/parity.md` status + **Where we are** refresh,
   divergences).
4. Commit atomically with the `port: ...` message format from `AGENTS.md`.

## If the plan is split

When `plans/parity.md` grows too large it is split into `plans/<area>.md` files.
In that case every split file is linked from `plans/parity.md`, and
`plans/parity.md` marks each file complete/in-progress and names the file being
worked on plus the next file/phase to start.

## Environment notes

This checkout lives on an exFAT volume, so macOS writes AppleDouble `._*`
sidecars next to real files (thousands of them, including under `src/` and
`spec/`). They matter here:

- a `._foo_spec.cr` sidecar matches Crystal's `*_spec.cr` discovery glob;
- a `._foo.cr` sidecar can break require resolution.

`make format`, `make lint`, and `make test` depend on the `strip-sidecars`
target, which deletes those sidecars first. `._*` is gitignored, so they never
reach a commit.

The volume also reports `core.fileMode=false`, so `chmod +x` is not recorded by
git. When you add a shell script, stage the executable bit explicitly:

```bash
chmod +x scripts/foo.sh
git update-index --chmod=+x scripts/foo.sh
```

Without that, a fresh clone and CI both fail with `Permission denied`.

If a git operation prints `non-monotonic index .../._pack-*.idx`, clear the
sidecars inside the object store:

```bash
find .git -name '._*' -delete
```
