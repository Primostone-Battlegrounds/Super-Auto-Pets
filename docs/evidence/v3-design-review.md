# Independent Design Basis Review — `v3.0.0`

- **Reviewer**: `independent_design_review` (independent read-only review subagent, `reviewer != author`)
- **Author**: `orchestrator`
- **Reviewed Revision (`develop` squash commit)**: `964686d1eabfd9d239ae192483879b2e30be08dc` (exact tree match of PR #116 HEAD `52de064fb1dead1252ad8212c72b2ddde418a196`)
- **Reviewed `v3.0.0` Design Fingerprint**: `3441feb99b80b6fec788630ab68a3dcc233b29f502acbc4f76696db275888751`
- **Verdict**: `APPROVED_AS_IMPLEMENTATION_BASIS`

## Scope & Gate Verification

1. **Frozen `v2.0.0` Tree Immutability**: `docs/design/revisions/v2.0.0/` is untouched (`sh scripts/check-frozen-design.sh` passes with exact historical tree hash `9e2ebb35266bfbd481129569fabbbcdef18cecd5`).
2. **Diff & Contract Hygiene**: `git diff --check` exits 0 with zero warnings; `node scripts/check-design.mjs select v3.0.0` verifies all 4 required regular files under `docs/design/revisions/v3.0.0/` (`SPECIFICATION.md`, `INTERACTIONS.md`, `ACCEPTANCE.md`, `prototype/index.html`) plus all 11 Steam reference stills.
3. **Sprite Sheet & Budget Cross-Check**:
   - All Miliastra official sprite IDs in `SPECIFICATION.md` §2 were visually cross-checked against pinned MCP `image-library` sheets (distinct playback controls `100104`/`101019`/`101018`/`100103`/`101045`, uniform top-right circular icons `101062`/`101063`/`101061`, 11 distinct Turtle Pack food perk icons with battle enemy reuse of `Offer1..5/FreezeIcon`, and single-widget scene props).
   - Baseline metrics (`916` `--solo` / `918` `--with-friend`, `maxChildren = 45`), `art_turtle` layer bounds (`pet`/`token` 43–44L; `food` 16–20L; `perk` 12–18L), and the 3-wave single-group budget ledger (`<= 960`, projected `958` `--with-friend` / `956` `--solo`, `maxChildren <= 48`, `GIL <= 5 MiB`, Lua `<= 800 KB / 320 KB`) were independently verified with zero animal art degradation.
4. **Visual Golden Target & Official-Client Boundaries**:
   - Satisfies all four visual target checks (animal-first pasture layout, dual-material translucent dark floating controls + tactile CTAs, 4-layer dual-biome battle scene, unified graphical 8-row standings & near-object non-blocking Tooltip).
   - Explicitly discloses that Beyond Simulator is not official-client proof, multi-`UIControlGroup` stays disabled pending official-client verification (`PENDING_OFFICIAL_CLIENT`), and final release remains gated on Owner official-device acceptance.

## Unresolved Release Gates (Outside Design Approval)

- Wave 0B, Wave 1, and Wave 2 native implementation, Lua 5.3/5.4 regression, and Beyond Simulator `1600×900` / `1280×720` before/after independent visual reviews.
- Official Genshin Miliastra PC and mobile client physical verification of the final frozen candidate GIL by the Owner.
