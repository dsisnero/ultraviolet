# Development

## Setup

Install Crystal dependencies:

```bash
make install
```

`vendor/ultraviolet/` is a checked-in snapshot of the upstream Go source. The
Crystal dependencies under `lib/` are managed by `shards`.

## Daily commands

```bash
make format   # format project Crystal sources
make lint     # run Ameba on src and spec
make test     # run the Crystal spec suite
make clean    # remove generated artifacts
```

For a non-mutating format check:

```bash
make format-check
```

## Examples

`examples/` ports every example under `vendor/ultraviolet/examples/`. CI
type-checks them (`make check-examples`) because a library change can break an
example without breaking the suite.

```bash
make check-examples            # type-check every example, no binaries
make smoke-examples            # start each example under a pty for a moment
make build-examples            # build only the stale example binaries
make run-example EXAMPLE=mouse # run one example from source
```

`check-examples` cannot see a crash on the first frame, so `smoke-examples`
starts every binary under a pseudo terminal and fails if one dies immediately.
Both run in CI. Crystal has no `if __FILE__ == $0` idiom: `$0` is the last regex
match, not the program name, and evaluating it before a match raises
`NilAssertionError`. Run example code unconditionally; `check-examples` rejects
that guard.

Each example binary declares `src/**/*.cr` and `shard.yml` as prerequisites, so
`make build-examples` rebuilds after a library change and does nothing when
nothing changed. Built binaries sit next to their sources and are gitignored.

## CI

`.github/workflows/ci.yml` runs on every push and pull request:

| Job | Runner | Steps |
|-----|--------|-------|
| `Test (ubuntu-latest)` | Ubuntu | `shards install`, format check, `check_win32.sh`, `crystal spec` |
| `Test (macos-latest)` | macOS | same |
| `Test (windows-latest)` | Windows | `shards install`, format check, `crystal spec` (compiles the win32 files natively) |
| `Lint` | Ubuntu | `shards install`, `./bin/ameba src spec` |

The parity gates (`make inventory`, `make parity`) are intentionally **not** in
CI: they need the locally installed `porting-parity` skill and `porting` CLI,
which are not part of this repository. Run them locally.

`.gitattributes` pins `eol=lf` so the Windows runner's format check sees the
same bytes as the Unix runners.

## Local Linux testing in a container

Some code paths only run on Linux (Crystal's epoll event loop and the reader it
backs) or on Windows (the `*_windows.cr` console layer), so macOS alone cannot
exercise them. `Dockerfile.linux` plus the container targets run the same suite
the `ubuntu-latest` CI job runs:

```bash
make container-info   # shows which runtime was detected
make container-build  # build the Linux test image
make test-linux       # shards install once, then run the suite in Linux
make container-dev    # interactive shell in the image
make container-clean  # delete the image
```

Apple `container` is preferred when present (macOS on Apple silicon), then
`docker`. The run is given 6 GB / 4 CPUs by default because the Crystal
compiler is otherwise OOM-killed (`exit 137`); override with
`make test-linux CONTAINER_MEMORY=8G CONTAINER_CPUS=6`.

## Porting workflow

1. Find the upstream behavior in `vendor/ultraviolet/`.
2. Locate the nearest Go test and port it to `spec/` first.
3. Implement the Crystal API in `src/ultraviolet/`.
4. Run `make lint` and `make test`.
5. Update the inventory rows and `plans/parity.md` **Where we are** block.
6. Commit one feature atomically using the `port:` message format in
   `AGENTS.md`.

## Updating the vendored Go source

This upstream publishes no tags or releases, so snapshots are pinned by commit.
The current snapshot is `8ecbcf0` (2026-11-19) and the port tracks it in full;
`plans/commit_8ecbcf0.md` is the record of that refresh.

To move to a newer upstream commit:

```bash
git ls-remote https://github.com/charmbracelet/ultraviolet refs/heads/main
git clone https://github.com/charmbracelet/ultraviolet temp/upstream-ultraviolet
git -C temp/upstream-ultraviolet log --oneline <current>..<target>
```

Replace the `vendor/ultraviolet/` tree with the target commit's tree, write a
`plans/commit_<sha>.md` plan for the delta, regenerate the parity manifests, and
triage the inventory before porting behavior.

## Example output parity

Examples are verified at the output level, not just compiled:

```bash
make check-examples     # type-check every example
make smoke-examples     # start each one under a pty, fail on a startup crash
make snapshot-examples  # compare each first frame with spec/testdata/examples/*.golden
make parity-examples    # diff each first frame against the vendored Go example
```

`snapshot-examples` is a regression check: `make snapshot-update` rewrites the
goldens, and `GOLDEN_UPDATE=1 crystal run scripts/snapshot_examples.cr` rewrites
a single run. `parity-examples` needs a Go toolchain and the modules for
`vendor/ultraviolet/examples` (it is not part of CI, like the inventory gates);
one example at a time with `crystal run scripts/parity_examples.cr -- <name>`.

## Parity tooling

The parity ledger and gates use the installed `porting-parity` skill
(`${HOME}/.agents/skills/porting-parity`, override with `PORTING_SKILL_DIR`).
The skill owns the `porting` CLI, SQLite store and reconciliation engine; this
repo holds only configuration and the reviewable export.

```bash
export PORTING_BIN="$(sh "${HOME}/.agents/skills/porting-parity/scripts/resolve.sh")"
make inventory    # porting audit gate for the curated Go scope
make parity       # porting inventory + audit + typed reconcile

# Underlying commands (the Go ledger tracks tests, so include them)
"$PORTING_BIN" inventory --config porting.json
"$PORTING_BIN" audit --config porting.json --language go --include-tests
"$PORTING_BIN" reconcile --typed --config porting.json \
  --source-language go --target-include src --include-tests
```

On a fresh clone, initialize the ignored SQLite store from the committed
manifest (`plans/inventory/go_baseline.json`):

```bash
printf '{"version":1,"store":"project","seed":"plans/inventory/go_baseline.json"}\n' > temp/init.json
"$PORTING_BIN" initialize --config porting.json --request temp/init.json
```

After updating rows in the store, export the review manifest:

```bash
"$PORTING_BIN" export --config porting.json \
  --out plans/inventory/go_baseline.json
```

Never copy parity logic into this repo; see the **Parity tooling** section in
`AGENTS.md`.

See `plans/parity.md` for current counts and known upstream-limited gaps.
