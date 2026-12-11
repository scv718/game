# Independent development teams

The authoritative shared contract is INTERFACES.md from main commit 9d874924567fa96950c5d557fb9e842e994ab4c0. It supersedes conflicting notes below. Functional development is on hold until interface preparation is complete.

Date: 2026-10-26 (Asia/Seoul). Shared source baseline: `74485ad15544465b3d1bf0c07adc276783334569`.

## Workspaces and ownership

| Workspace / branch | Owner | Responsibility |
| --- | --- | --- |
| D:\game / main | Integration | Preserve local changes; final scene/HUD wiring, combined verification and later merge |
| D:\game-village / ai/village | Codex | Workers, production, construction, resource inventory, food, potion crafting, shops, logistics, facility upgrades, village UI |
| D:\game-combat / ai/combat | Claude | Mercenaries, equipment, skills, combat AI, tactics, waves, threat, ghosts, dungeon, combat UI |

Historical V3/V4 worktrees remain preserved reference material. They are not the active development queue. Both new branches started from committed main without importing its local changes. Automated messaging is not configured; this file is an explicit handoff contract.

## Shared resource contract

`/root/VillageResources` (`scripts/village_resources.gd`, Codex owner) remains the only stock ledger.

| API | Existing behavior to preserve |
| --- | --- |
| `get_amount(id) -> int` | Unknown resource starts at zero |
| `add(id, amount) -> void` | Positive grants, including dungeon materials; resource capacity may limit accepted output |
| `has(id, amount) -> bool`, `spend(id, amount) -> bool` | Stock checks and spending; callers must use nonnegative amounts |
| `changed(id, resulting_amount)` | Stock-change notification |
| `is_food`, `get_food`, `add_food`, `remove_food`, food-category/efficiency queries | Food uses the same ledger, not another inventory |
| `PotionCraftService.stock_key(potion_id)` | Existing potion key is `potion:<id>` in VillageResources |

Claude grants dungeon rewards with `VillageResources.add(existing_reward_id, amount)`. Reuse the existing reward table. Do not invent a gold wallet, resource singleton, material store or potion inventory. Currency/prices/hiring costs have not been implemented by this handoff. Request any required API extension before depending on it.

Potion definitions (`scripts/potion_data.gd`) are a shared data contract: coordinate changes. Codex owns ingredients/crafting/stock; Claude owns loadout and automatic consumption rules. Existing combat potion slots must not be rewritten by Codex. Inn capacity is owned by Codex; mercenary capacity accessors remain stable for Claude.

## Protected integration surfaces

During independent work do not change `scripts/game_time.gd`, `scenes/main_3d.tscn`, `project.godot`, `scripts/hud.gd`, `ui/hud_3d.tscn`, `scripts/game_settings.gd`, world composition/navigation policy or save/load infrastructure. Build new domain UI separately and describe integration wiring in a domain handoff note. Existing tavern/inn UI is mixed ownership: coordinate before edits to its mercenary sections or shared layout. Building placement belongs to Codex; preserve wall/gate behavior and coordinate any change affecting combat.

The supplied design calls for a noncombat player character with click movement. Current baseline has no player Actor and the baseline test checks that absence. Reconcile this explicitly during a later approved integration task; do not silently alter the protected baseline in either domain branch.

## Execution and validation

### New-session entry check

Before implementing work in a new or cleared session, do a read-only walk through the repository instructions and only the documents they explicitly link. Report the evidence paths for: the active goal and source of truth; workspace, branch and starting revision; protected files and other boundaries; the next safe action; the relevant verification command and reporting format; and any conflicting or stale instructions. Mark unknown facts as unknown. Resolve instruction conflicts against the current user request and the active project guidance before editing.

1. Extend current source; do not restart from scratch or resume Auto Lane.
2. First village loop: hiring -> facility assignment -> actual worker production -> shared stock -> population food consumption. First combat step: behaviorally revalidate V4-003 victory/defeat, repair failures and verify executed assertions. Only after V4-003 and the 3D baseline pass, proceed to V4-004 reward -> return/re-entry, preserving permanent death.
3. Follow with food/potion production and mercenary growth/equipment; then economy, logistics/upgrades, waves/ghosts and domain UI. Use playable loops, not dozens of tiny queue tasks.
4. Keep each loop in a tested commit. Run its behavioral test and `tests/baseline_3d_health_test.gd`. A clean exit without successful assertions is insufficient. Report failures, timeouts and missing checks.
5. Record changed public APIs, tests, remaining integration wiring and limits in `VILLAGE_HANDOFF.md` or `COMBAT_HANDOFF.md`.
6. Integration merges only verified commits after protecting or resolving main's local changes. Do not merge these branches into main automatically.

For each verification result, record the exact command, Godot version, source revision or working-tree state, execution mode (headless or rendered), and outcome (`PASS`, `FAIL`, `TIMEOUT`, or `NOT RUN`). Include assertion counts and log paths when available. Keep completed changes separate from plans, and rerun relevant checks after changing code or tool versions.

Graphics may use existing placeholders. No external asset redistribution, new art pipeline, unrelated refactor or speculative balancing is part of these first loops.
