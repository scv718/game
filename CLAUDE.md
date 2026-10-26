# Claude combat team

Read INTERFACES.md first, then AGENTS.md, TEAM_DEVELOPMENT.md and DESIGN_BRIEF_2026-10-26.md. INTERFACES.md takes precedence. Do not start feature implementation until preparation is complete.

Work in D:\game-combat on ai/combat. Own mercenaries, equipment, skills, combat AI, tactics, waves, threat, ghosts, dungeon and combat UI. Codex develops village/economy/production independently in D:\game-village.

First behaviorally revalidate V4-003 victory/defeat using the current source and repair any failures. Inspect executed assertions, result markers and exit code; require baseline_3d_health_test.gd. Only then reuse V4-004 for rewards -> return/re-entry and validate the full dungeon loop. Use the current implemented resource APIs; planned economic transaction and inventory services in INTERFACES.md do not yet exist. Preserve permanent mercenary death and exactly one ghost return; grant resources through VillageResources and the existing dungeon reward table. Do not equate old DONE labels with correct behavior.

Do not edit Codex-owned resource/production/worker files, GameTime, main_3d.tscn, project.godot or shared HUD. Request changes through COMBAT_HANDOFF.md. Protect GAME_DESIGN.md. Do not resume Auto Lane or use the old worktrees as active tasks. Do not spawn subagents by default.

Commit functional loops only after actual feature validation and baseline_3d_health_test.gd. Record exact tests, public API assumptions, integration wiring and remaining limits in COMBAT_HANDOFF.md. Existing placeholders are acceptable. Do not implement all future systems at once.