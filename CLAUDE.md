# Globefall (working title)

Low-poly third-person co-op roguelite for Steam. 1-4 players cross a world map, free fictional-ruler cities, beat the Doom meter. Full design is in `docs/`. `PLAN.md` was read once at setup; do not read it again.

## Current milestone
**Feel pass built** (2026-12-17, branch polish/game-feel, bot-tested): momentum movement with coyote time, jump buffer, sprint-jump hop and Shift tap-to-toggle (actors/player_moves.gd); true-centre crosshair with hit markers and small aim assist (ui/crosshair.gd, combat/aim.gd); enemies hunt you all wave, grunts and drones lunge, shooters fire bursts, brutes send slam rings and combos, stuck enemies hop free (actors/enemy_moves.gd, awareness in enemies.json); markers and edge arrows for the last 3 enemies (ui/enemy_markers.gd); ultimates on R: missile volley, meteor, toxin cloud (classes.json "ult"); companion hunts 22 m, leaps in with a stomp, scales with level; glowing shot streaks, sparks, bloom, shake, damage numbers, hurt edge, air and landing poses (core/juice.gd, combat/tracer.gd); sounds through core/sfx.gd use assets/sfx/<name>.wav, else a coded placeholder until real sounds are made. Josh: playtest the feel. Earlier: **M8 part 1 built** (2026-12-17, bot-tested): class abilities RMB secondary, F special, V dodge (run/class_kit.gd, run/kit_effects.gd); class picker in the main menu with unlocks from the profile (core/unlocks.gd; debug `--class boxer`); per-player classes synced; Courier (parcel bomb, sprint burst), Street Boxer (fists, ground slam, Rage, hits harder when hurt), Field Medic (dart gun, heal canister, revive pulse, heal aura), each with a model (art_src/classes_m8.py). Still to build: Riot Warden, Sapper, Outback Ranger, then powers, pets, combos, World Laws. Before that, **M7 built as far as one PC allows** (2026-12-17): Steam lobbies and invites via GodotSteam, App ID 480 (net/steam_lobby.gd, child "Steam" of Net). Host: menu "Host on Steam" or `tools\play_steam.bat`; F6 opens the Steam invite list; friends join from the invite or the friends list (+connect_lobby). Tested here: Steam starts, a lobby is made and the host plays in it. Needs a second PC: a friend joining and finishing a run. Also fixed: ute riders inside the cab, plane HUD layout, shooters take cover, Tokyo scrap drone and Washington leaked ledger allies. Earlier: **M6 to 6E built** (2026-12-17, bot-tested), awaiting Josh's playtest: 3-city run (Sydney → Tokyo or Washington → the other) on a globe map, plane hub between cities (vote 1-3 at the map table, hull + repair, storm closures, flight events), Tokyo (Kurogane, typhoon) and Washington (Graves, thunderstorm), ghosts, versioned saves + Continue (run/run_flow.gd, data/run.json). 6B landmarks, taunts, news, awards (run/landmarks.gd, run/story.gd). 6C Passport Stamps (main menu), Emergency Orders (vote 4-6 on the plane), skipped rulers, alliances (run/run_rules.gd, run/modifiers.gd, data/stamps.json, data/orders.json). 6D Sydney ute, E to get in/out (actors/vehicle.gd, data/vehicles.json). 6E luggage panel L: full-bag swap/sell, plane carousel trading and lockers, souvenirs (run/luggage.gd, data/souvenirs.json). Earlier: **M5A built**, awaiting feel approval: Sydney is a 170 m layered stage built from `data/maps/sydney.json` (run/map_builder.gd, navmesh), safe zone (spawn, shop, keeper), spawn director in groups (run/director.gd), enemies patrol/alert/shout/search/give up (actors/enemy_brain.gd, tuning in enemies.json "awareness"), crouch C / slide sprint+C (actors/player_moves.gd), smoother rig animation, shots from the gun Muzzle marker, muzzle flash, spawn rings, boss kept in its area, camera blocked by the boss. **M5 built**: Sydney (`data/cities.json`, `levels/sydney.tscn`): 4 waves, Pit King boss (vents after slam), civilians + outrage, boxing roo (E at keeper), heatwave heat/jam, liberation, graded photocard saved to user://album. **M4 built**: items + rarity (`data/items.json`), Quartermaster shop between waves (E), Supply Crate scanner (in-run cash only, pity 8, odds shown), luggage 8 types, cursed offers, ready-up (G), Q active item. M3 (waves, Doom, revive, XP) built, awaiting playtest. Tuning in `data/*.json`. M2 art approved (values in docs/art.md). Rebuild art: `tools\build_art.bat`. Tests: `tools\run_tests.bat`; play: `tools\play_local.bat` (.ps1 scripts are blocked on this PC). Debug: `--bot`, host F8 +10% Doom, F9 clear wave. Next: M8 Riot Warden, Sapper, Ranger. Josh: test M7 joining from a second PC; playtest the 3 classes. Update this line when a milestone finishes.

## Stack
- Godot 4.7.x (planned pin: 4.7.2), typed GDScript. M0 must confirm the GodotSteam GDExtension loads on this version before the pin is final. Do not move to 4.8 without checking GodotSteam.
- Host-authoritative multiplayer from M1. ENet locally, GodotSteam at M7, all behind `net.gd`.
- Content is JSON in `data/`. New items, enemies or cities should not need new code unless behaviour is new.
- Art: Blender Python scripts in `art_src/` export `.glb` to `assets/`. Placeholder art until M2 is approved.
- Seeded randomness, versioned saves, headless tests (damage, stacking, drop odds, Doom scaling, waves, saves).

## Folders
`core net actors combat run map ui data levels art_src assets tests tools docs reference`
Files stay under about 300 lines, one job each.

## Docs (read only what the milestone needs)
- design.md: loop, waves, Doom, co-op, death, modes
- classes.md, items.md, cities.md, travel.md, art.md, tech.md
- milestones.md: milestone table, human tasks, launch advice
- ideas.md: do not build unless asked

## Rules every session
- Build ONE milestone or one asset batch.
- Search before opening files. Never read `addons/`, `.godot/` or binary assets.
- Small diffs. No reprinting files. No unrequested features. Ideas go in `docs/ideas.md`.
- Tests print failures and one summary line.
- If a fix fails twice, explain why in 5 lines and ask.
- Finish: run checks, commit, update "Current milestone", list up to 5 things to playtest, stop.
- Reply briefly. No code recaps.

## Never
- No real money, keys, trading or market for crates. No casino imagery.
- No real people's names, likenesses or voices for rulers.
- No generated textures, audio or models outside the Blender scripts.

## Compact instructions
When compacting, keep: current milestone, open bugs, decisions made this session.
