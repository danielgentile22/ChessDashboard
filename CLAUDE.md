# Chess Dashboard: Agent Guide

Analytics dashboard for Daniel's over-the-board USCF games. Games live in Lichess
Studies (source of truth); the app Syncs them into a Pandas DataFrame and renders
stats, trends, and lessons with **Plotly Dash** (multi-page). USCF ratings data
*enriches* the Games but is never required.

**Where to look, when the task needs it:**
- `GLOSSARY.md`: read before naming anything or writing UI copy (Game, Study,
  Sync, Series vs Rated Event, Official vs Live Rating, Forfeit, Reconciliation,
  Lesson, Tag…). Use these exact words; they are not interchangeable.
- `docs/decisions/000{1..8}-*.md`: the eight load-bearing decisions, summarized
  below. Read the full record before changing what one covers.
- `README.md`: CLI flags, env vars, deployment. `docs/features.md`: the feature tour.

## Subdirectory rules

Before modifying code in a subdirectory, read its `CLAUDE.md` first:

- **Pages (UI)**: `pages/CLAUDE.md` (the 10 Dash page modules and the
  filter/callback conventions every page follows).
- **iOS app**: `ios/CLAUDE.md` (the SwiftUI client of the JSON API, its
  ChessDashboardKit package, codegen, builds and tests, and the add-a-screen recipe).

## Global invariants

These are the hidden contracts. Violating one is almost always a bug, even if
tests pass:

- **One HTTP boundary per source.** `lichess_client.py` is the *only* module that
  talks HTTP to Lichess; `uscf_client.py` is the *only* one that talks HTTP to
  USCF; `ai_summary.py` is the *only* one that talks HTTP to Anthropic (the AI
  game summaries). Everything downstream works on already-fetched data. Never add
  a `requests`/`httpx` call anywhere else.
- **USCF is enrichment, never a dependency** (ADR 0003). A Sync that reaches
  Lichess but not USCF must still succeed. USCF surfaces degrade to cached data +
  an "unavailable since" warning. Enrichment columns *always* exist on the
  DataFrame (every Game simply unmatched when USCF is off), so pages never check
  for their presence. Keep it that way.
- **Lichess Studies are the source of truth** (ADR 0001). Games come only from the
  explicitly-configured study IDs. Disputed facts always **display the Lichess
  version**; disagreements surface in Reconciliation. The app never silently
  "corrects" data.
- **Lessons & Tags live on Lichess** (ADR 0002). A Lesson is a chapter comment
  starting with `Lesson:`; `#hashtags` become Tags. The app extracts both during
  Sync and never writes them. There is no app-side editor and no app database.
- **Engine analysis is enrichment, never a dependency** (ADR 0004). It is *read*
  from the computer analysis Lichess already embedded in the Study export
  (`[%eval]` + judgments + variations), with no bundled engine and no analysis API. A
  Sync that reaches Lichess succeeds whether or not any Game is analyzed; an
  un-analyzed Game degrades to `analyzed=False`. The enrichment columns
  (`Analysis`, `Analyzed`, `Summary`) *always* exist, so pages never check for
  them. The plain-English **AI Summary** (Claude Haiku, via `ai_summary`) is the
  same kind of optional enrichment: it summarizes the engine's *already-computed*
  facts only (never asked to evaluate chess), and with no `ANTHROPIC_API_KEY`,
  or on any client failure, it degrades to `""` without failing the Sync. Cached
  in the disposable `analysis_cache.json` so an unchanged Game is never re-billed.
  OTB time-trouble can't be auto-detected (no clock data). The manual
  `#time-trouble` Tag stays the only signal.
- **No database; one module-level store, one worker** (ADR 0006). `data.py` holds
  the Synced data at module scope, as a registry of per-user stores (ADR 0005),
  resolving to a single default store in single-user/ungated mode, so accessors
  keep their no-argument signatures. Every reader gets data through `data.get_df()`
  (pages through `filters.get_filtered()`) and **never mutates** the result: copy
  before assigning columns (`apply_filters` copies before filtering).
  `refresh()` swaps the store atomically: readers see the old or new dataset,
  never a mix. The store is worker memory, so the app runs exactly one Gunicorn
  worker on one machine; never raise `workers` above 1 or the Sync swap and the
  per-request `threading.local` user activation break.
- **Match, never guess** (ADR 0007). USCF Game Records attach to Games by member
  ID + result first, then a strictly-unambiguous name + date-window fallback for
  chapters without a typed FideId. Color/date are tiebreakers, never match
  requirements; any ambiguity leaves a Game unmatched rather than mis-attached.
  Unmatched Games/records surface in Reconciliation. The app never invents a
  pairing.
- **`pgn_stats_core.py` is framework-agnostic.** Every stats function takes a
  DataFrame and returns a DataFrame/dict, with zero Dash imports. Keep it importable
  from a notebook. The same separation mirrors into USCF: `uscf_client` (HTTP) vs
  `uscf_core` (pure interpretation).
- **The JSON API is a read surface, like a page** (ADR 0008). `api` routes parse
  the query string, call `filters.get_filtered()` once, hand the Games to a pure
  `payloads` builder, and serialize. They never fetch, mutate the store, or
  compute stats inline. `openapi/v1.json` is the contract: every response must
  validate against it (contract tests), ratings are whole numbers, every Tag
  carries its source, and enrichment fields are always present. The gate
  accepts a session cookie or a bearer token; `auth.can_write()` covers both.
- **The Official/Live lens is a lens, not a filter.** It changes what "your
  rating" *means* (which rating series powers every rating-derived number); it
  never hides Games. It's applied in exactly one place (`filters.get_filtered()`)
  and rides `FILTER_INPUTS` so every page follows it for free.

## Module map (root directory)

What each root module owns: `docs/module-map.md` (read it before changing one).
Start with `data.py`, the store and every `get_*()` accessor: what pages can reach.
`app.py` imports `pages/*` only *after* `data.initialize()`. At a glance:

- **HTTP boundaries:** `lichess_client`, `uscf_client`, `ai_summary`.
- **Pure, no Dash:** `pgn_stats_core`, `uscf_core`, `engine_analysis_core`,
  `analysis_trends`, `coach_match_core`, `payloads/`.
- **Sync and store:** `sync`, `data`, `analysis_cache`, `config`.
- **Gate:** `auth`, `user_config`. **API:** `api/`, `openapi/`, client in `ios/`.
- **UI shell:** `app`, `shell`, `filters`, `components`, `styles` (`THEME`).

## Build, test, run

**Python 3.11 only** (`.python-version`, CI's version). The Makefile builds
`.venv` with `uv sync --locked` from `uv.lock` and that pin, so it works in any
checkout or worktree; never build your own venv or call pip. Dependencies live in
`pyproject.toml` (runtime + the `dev` dependency group): after editing them, run
`uv lock` and commit `uv.lock` with it (the Makefile, CI and Docker all refuse a
stale lock). There are no requirements files. Bumping Python means editing
`.python-version`, the Dockerfile base image and the `pyproject.toml` targets
together (`tests/test_python_pin.py` fails until they agree).

```bash
scripts/check.sh   # every check, full tier (python, docker, ios): run before every push; equals CI
scripts/check.sh --fast            # quick tier: ruff + mypy + pytest without coverage
scripts/check.sh --part python     # one part: python | docker | ios (repeatable)
make check         # same as scripts/check.sh
make deploy        # the only way to deploy: clean tree at origin/main, full python + docker check, image labeled by commit
make install-dev   # venv + runtime + dev deps (pytest, ruff, mypy)
make test          # pytest with coverage  (1000+ tests; keep them green)
make lint          # ruff check, read-only (`make fix` auto-fixes)
make typecheck     # mypy on the shared scope (pyproject.toml [tool.mypy]: cores, clients, sync, data, auth …)
make run-debug     # hot-reload dev server
.venv/bin/python app.py --study <ID>   # run directly; needs a study ID or LICHESS_STUDY_IDS
```

API contract: edit `openapi/src/<screen>.json`, then `python -m api.contract` to
rebundle `openapi/v1.json` (a test fails if it's stale). Contract tests
(`tests/test_api_*.py`, harness in `tests/api_contract.py`) validate every
response and compare it with `openapi/fixtures/*.json`, failing on any drift.
After a deliberate payload change, re-record with
`RECORD_FIXTURES=1 .venv/bin/pytest tests/test_api_*.py` and commit the fixtures.
After a spec or `styles.THEME` change, also run `make ios-codegen`; the other iOS
commands are in `ios/CLAUDE.md`.

`.env` holds the Lichess token and USCF member ID for local runs.

CI: **`scripts/check.sh` equals CI.** `ci.yml` runs `--part python` and
`--part docker` on GitHub's Ubuntu runners; `ios.yml` runs `--part ios` on the
self-hosted Mac Studio runner (the same machine and Xcode as local work), only on
pushes to main touching `ios/**`, `openapi/**`, `payloads/**`, `api/**`,
`scripts/check.sh` or `ios.yml` itself, and on manual runs (never on pull
requests: the repo is public).

**Pre-push hook:** `.githooks/pre-push` runs `scripts/check.sh --fast` (turned on
by `make install-dev`). Never bypass it with `--no-verify`; fix what it reports.

## House rules

- Ratings display as **whole numbers** in the UI (Live series keeps decimals
  internally). Daniel asked for this explicitly.
- Stage files by name; never `git add -A` in this repo.
- Adding a stat? Put the pure function in `pgn_stats_core.py` (or `uscf_core.py`,
  or `analysis_trends.py` for error-profile aggregates), unit-test it there, then
  wire it into a page callback. Pages and API routes never compute inline.
- `payloads/` is also a pure home (ADR 0008): it assembles a screen's response
  from the cores' results, framework-agnostic.
