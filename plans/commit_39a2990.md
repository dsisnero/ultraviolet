# Vendor refresh `8ecbcf0` → `39a2990`

- **Baseline (ported behavior):** `charmbracelet/ultraviolet@8ecbcf0`
  (2026-11-19, `fix: use layout's own key (#238)`)
- **Target (vendored snapshot):** `charmbracelet/ultraviolet@39a2990`
  (2026-12-04, `feat(styled): report whether a line draws the same on its own (#246)`)
- **Upstream delta:** 5 commits, 11 files, +824/−26 lines
- **Status:** ✅ complete — vendor refreshed and phases 1–5 ported

The vendored tree was refreshed in `096676d`; the Crystal port landed in four
feature commits (`2c1e81a`, `f69d41c`, `83eeee5`, `0069213`) and the ledger was
reconciled/exported against `39a2990`. The Go conformance harness additions
remain intentionally unported.

## Comparison recipe

```bash
git clone https://github.com/charmbracelet/ultraviolet temp/upstream-ultraviolet
cd temp/upstream-ultraviolet
git log --oneline 8ecbcf0..39a2990
git diff --stat 8ecbcf0 39a2990
git diff 8ecbcf0 39a2990 -- '*.go'
```

Verify the vendored tree still matches the target:

```bash
git -C temp/upstream-ultraviolet worktree add temp/new-39a2990 39a2990
diff -r --exclude=.git vendor/ultraviolet temp/new-39a2990 && echo identical
find vendor -name '._*' -delete
```

## Upstream delta

| Commit | Date | Subject |
|--------|------|---------|
| `8ed4998` | 2026-11-25 | `perf(renderer): a cell left on screen no longer keeps its whole frame alive (#240)` |
| `794771f` | 2026-12-03 | `fix(renderer): skip unchanged drift rows (#212)` |
| `f3f7c61` | 2026-12-03 | `feat(renderer): report what a render changes and leave the rest alone (#245)` |
| `9eea7fd` | 2026-12-03 | `ci: apply De Morgan's law` |
| `39a2990` | 2026-12-04 | `feat(styled): report whether a line draws the same on its own (#246)` |

| File | +/− | Category | Crystal action |
|------|-----|----------|----------------|
| `styled.go` | +127 | Behavior | Port `IndependentLine` / `plainLine` |
| `styled_test.go` | +115 | Tests | Port the two independence specs |
| `terminal_renderer.go` | +176/−20 | Behavior | Port frame-content adoption, drift skip, `Painted` recording |
| `terminal_renderer_hardscroll.go` | +3 | Behavior | Record scrolled rows via `paintRows` |
| `terminal_renderer_content_test.go` | +118 | Tests | Port frame-lifetime regression |
| `terminal_renderer_drift_test.go` | +77 | Tests | Port unchanged/changed wide-row regressions |
| `terminal_renderer_test.go` | +65 | Tests | Port `TestRendererPainted` |
| `internal/conformance/program.go` | +56 | Tooling | Add plain/scrolling seeds (Go-only harness) |
| `internal/conformance/painted_test.go` | +75 | Tooling | `FuzzPaintedCoversChanges` (Go-only, x/vt oracle) |
| `internal/conformance/README.md` | +17/−6 | Tooling | Document painted oracle |
| `.github/workflows/conformance.yml` | +1 | CI | Add the new fuzz target |

## Symbol delta

New exported API:

- `styled.go::func::IndependentLine`
- `terminal_renderer.go::method::TerminalRenderer.Painted`

New tests (Go test declarations):

- `styled_test.go::test::TestIndependentLine`
- `styled_test.go::test::TestIndependentLineDrawsTheSame`
- `terminal_renderer_content_test.go::test::TestRendererModelDoesNotKeepFrames`
- `terminal_renderer_drift_test.go::test::TestUnchangedWideRowsAreNotRepainted`
- `terminal_renderer_drift_test.go::test::TestChangedWideRowIsRepainted`
- `terminal_renderer_test.go::test::TestRendererPainted`

The conformance additions (`FuzzPaintedCoversChanges` and the new seeds) are
Go-only tooling; the Crystal port keeps the existing intentional divergence for
the emulator-oracle harness.

## Behavior delta

### 1. The screen model owns its cell contents

`8ed4998` adds `asciiContent`, `ownContent`, `adoptCells`, and `adoptCell`.
A cell drawn from a styled frame holds a substring of the frame; copying it
into the renderer's screen model kept the whole frame alive until that cell
changed. Changed cell contents are now cloned (ASCII singletons are reused).

Crystal mapping: `src/ultraviolet/terminal_renderer.cr` (all places that copy
cells into `@curbuf`, especially `copy_line`/`adopt_cells` equivalents).
Tests: `TestRendererModelDoesNotKeepFrames` (uses pointer-range checks; adapt
to Crystal string object ownership/allocation coverage).

### 2. Unchanged drift rows are not repainted

`794771f` makes `paintLine` return early when a drift-prone row is untouched,
not forced, and `lineUnchanged(curbuf.Line(y), newbuf.Line(y))` is true. Before
this, every touched row containing a wide cell was rewritten every frame.

Crystal mapping: `TerminalRenderer#paint_line` in
`src/ultraviolet/terminal_renderer.cr`; add `line_unchanged?` and use
`@damaged`. Tests: `TestUnchangedWideRowsAreNotRepainted`,
`TestChangedWideRowIsRepainted`.

### 3. `TerminalRenderer.Painted(area)` reports changed cells

`f3f7c61` adds a per-row `painted [][]span` record with `beginPaint`, `paint`,
`paintRows`, and exported `Painted(area Rectangle) bool`. Every output path
records what it wrote, erased, moved, inserted, deleted, or scrolled:
`putAttrCell`, `moveCursor`, `emitRange`, EL0/EL1, ICH/DCH, `clearToBottom`,
`clearScreen`, `repaintLine`, and `scrolln`/`scrollBuffer` in hardscroll. This
lets an application preserve content painted over cells the renderer left
alone (for example images). The range threshold in `emitRange` also changes
from `same > end-start` to `same > inline` (moving the cursor can be cheaper
than rewriting unchanged cells).

Crystal mapping: `src/ultraviolet/terminal_renderer.cr` and
`src/ultraviolet/terminal_renderer_hardscroll.cr`; add a `Span` struct and
`@painted` state, reset at each render, expose `painted(area)` (Crystal naming).
Tests: `TestRendererPainted` plus the conformance seeds/fuzz target as reference.

### 4. Styled line independence

`39a2990` adds `IndependentLine(m WidthMethod, line string, last bool) bool`
and helper `plainLine`. A line is independent when it is valid UTF-8, carries
no pass-through sequence, has no zero-width mark before its first character,
and (unless last) leaves no style, hyperlink, or escape sequence open. The fast
path skips plain printable ASCII and common CSI/hyperlink lines; other lines
are fully parsed.

Crystal mapping: `src/ultraviolet/styled.cr` — `Ultraviolet.independent_line`
accepts both `WidthMethod` and `Ansi::Method`; `print_string` now walks the
`Ansi` sequence decoder so `StyledString#draw` follows the same rules. Tests:
`spec/styled_independent_line_spec.cr` ports `TestIndependentLine` and the
randomized `TestIndependentLineDrawsTheSame`.

### 5. Conformance and CI tooling

`9eea7fd` is a CI-only De Morgan cleanup. `internal/conformance` gains plain
and scrolling seeds plus `FuzzPaintedCoversChanges` (needs the libghostty/x/vt
oracle). Keep the harness unported as decided in
[conformance-assessment.md](conformance-assessment.md); use its seeds as
reference cases for Phase 3.

## Change plan

Each phase is one atomic `port:` commit satisfying `AGENTS.md`.

### Phase 1 — Renderer owns cell content ✅

- Copy changed cell content out of frames in the screen model.
- Add regression coverage mirroring `TestRendererModelDoesNotKeepFrames`.
- Gates: `make format-check`, `make lint`, `make test`, `make inventory`.

### Phase 2 — Skip unchanged drift rows ✅

- Add `line_unchanged?` and the `paint_line` early return.
- Add `spec/terminal_renderer_resize_spec.cr` (or a new spec) coverage for
  unchanged/changed wide rows.
- Gates as above.

### Phase 3 — Renderer change reporting (`Painted`) ✅

- Add painted span tracking across renderer output paths and hardscroll.
- Port `TestRendererPainted` and the `emit_range` threshold change.
- Gates as above plus `make check-examples` / `make snapshot-examples` for
  renderer output changes.

### Phase 4 — Styled line independence ✅

- Port `IndependentLine` and `plainLine` against the Crystal parser helpers.
- Port the deterministic cases and a bounded randomized equivalence spec.
- Gates as above.

### Phase 5 — Ledger, docs, and closeout ✅

- Reconcile the `porting` ledger against `39a2990` and export
  `plans/inventory/go_baseline.json`.
- Update `plans/parity.md`, `AGENTS.md`, and this plan to `39a2990`.
- Final gates: `make format-check`, `make lint`, `make test`, `make inventory`,
  `make parity`, `make check-examples`, `make snapshot-examples`,
  `make check-win32` (no win32 change), and `make test-linux` if available.

## Result

- **Ledger:** `plans/inventory/go_baseline.json` now holds 1,763 rows at
  `39a2990` (1,022 curated scope IDs: the previous 1,014 plus 8 new
  exported/test rows; 741 out-of-scope declarations stay `missing`).
  `plans/inventory/go_scope.json` and `porting.json` carry the same 1,022 IDs.
- **Reconciliation:** `plans/generated/parity/go/` regenerated at `39a2990`;
  status `partial` (806 matched, 38 ambiguous, 717 unmapped source, 311
  `missing_signature` diagnostics).
- **Verified:** `make format-check`, `make lint` (58 files), `make test`
  (492 examples), `make check-examples`, `make snapshot-examples`,
  `make check-win32`, `make inventory` (1,763 rows, 1,022 in scope, 0
  missing/stale/errors), and `make parity`.
