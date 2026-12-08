# Module map (root directory)

What each root-level module owns. Moved out of `CLAUDE.md` to keep the rules file small; the global invariants that bind these modules stay there. Pages are mapped in `pages/CLAUDE.md`, the iOS app in `ios/CLAUDE.md`.

| File | Owns |
|---|---|
| `app.py` | Entry point: Dash factory (`use_pages`), CLI args, module-level `server` for gunicorn, theme-token injection. Imports `pages/*` only *after* `data.initialize()`. |
| `config.py` | Env-var config (`LICHESS_STUDY_IDS`, `USCF_MEMBER_ID`, …). |
| `data.py` | The module-level data store + all `get_*()` accessors. `initialize()` at startup, `refresh()` on the Sync button. **Read this to understand what data pages can reach.** |
| `sync.py` | Sync orchestrator: Studies → merged/deduped Games; USCF → enrichment. PGN-cache offline fallback. |
| `lichess_client.py` | Lichess study-export HTTP client (the only Lichess HTTP). |
| `uscf_client.py` | USCF MUIR ratings-API HTTP client (the only USCF HTTP). |
| `uscf_core.py` | Pure USCF interpretation: profile, Official/Live series, **matching engine**, `enrich_games`, `reconcile`, `apply_rating_lens`, standings/round numbers, achievements. (~1.6k lines.) |
| `pgn_stats_core.py` | Pure PGN parsing + every statistics/insight function. Framework-agnostic. (~1.8k lines.) |
| `engine_analysis_core.py` | Pure engine-analysis interpretation (ADR 0004): one Game's movetext → `GameAnalysis` (per-move evals, win% swings, the critical moment, error profile, `player_accuracy`). `enrich_games_with_analysis` mirrors `uscf_core.enrich_games`. |
| `analysis_trends.py` | Pure Analysis-page aggregates over the error profile (ADR 0004), mirroring the Phase-4 analytics: accuracy trend, mistake-type trend (both rating-overlaid), phase × type matrix, mistake move-number histogram. DataFrame-in → data-out; awaiting-analysis Games excluded. |
| `ai_summary.py` | The AI-summary boundary (ADR 0004), the *only* Anthropic HTTP. `build_prompt` (facts only) + `summarize` (no-op without a key, degrades silently, cache-aware). |
| `analysis_cache.py` | Disposable `analysis_cache.json`: AI Summaries keyed by Game identity + facts fingerprint, so an unchanged Game isn't re-billed. USCF-cache lifecycle (never a source of truth). |
| `api/` | The JSON API blueprint for the iOS client (ADR 0008): `api/http.py` (blueprint, filter parsing, errors, `filtered_games()`), one `api/routes/<screen>.py` per route, `api/contract.py` (bundles `openapi/src/*.json` into `openapi/v1.json`: `python -m api.contract`). |
| `payloads/` | Pure screen-payload builders, one module per screen (`common` holds the Game summary row, Tags with source, whole ratings, Game ID). Framework-agnostic like the cores. |
| `openapi/` | The v1 contract: `src/` fragments (one per screen), the bundled `v1.json`, and `fixtures/` (validated responses recorded by the contract tests, read by the iOS tests). |
| `ios/` | The native iPhone client of the JSON API (ADR 0008): XcodeGen app + `ChessDashboardKit` package. Swift types generated from `openapi/v1.json`, colors from `styles.THEME` (`make ios-codegen`; staleness tests in `tests/test_ios_api_types.py`, `tests/test_theme_swift.py`). See `ios/CLAUDE.md`. |
| `auth.py` | Login gate. Owner/guest mode (`OWNER_PASSWORD_HASH`): guests read everything, `auth.can_write()` is False for them, and every callback that writes or calls a tokened API checks it. Multi-user mode (`USCF_DASHBOARD_USERS`, ADR 0005): per-request store activation. Ungated when neither is set. Bearer tokens for the API (`token_sign_in`, same throttle, 7-day expiry). |
| `user_config.py` | Parses `USCF_DASHBOARD_USERS` records; `python -m user_config hash '<pw>'` hashes passwords. |
| `coach_match_core.py` | Pure coach-review matching: coach Chapters → the user's Games, by the moves played. Coach content is enrichment, never a dependency. |
| `shell.py` | Persistent chrome: header, nav tabs, lens toggle, Sync machinery (`sync-store`, toast, freshness). Never unmounts → filter state survives navigation. |
| `filters.py` | Global filter drawer + the shared `FILTER_INPUTS` list and `get_filtered()` helper. |
| `components.py` | Shared UI building blocks (cards, KPI tiles, form dots, profile card…). |
| `styles.py` | Color palette / `THEME`, dark-theme helpers, `empty_fig()`. Single source for both Plotly colors and the CSS `:root` block. |
