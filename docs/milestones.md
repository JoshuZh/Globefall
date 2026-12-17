## 11. Milestones

| M | Build | Done when |
|---|---|---|
| 0 | Project, tests, `net.gd` | Tests pass headless |
| 1 | Courier movement and shooting, 2 players | Both instances stay in sync |
| 2 | Art test: Courier, Grunt, 3 buildings, shaders | Human approves the look |
| 3 | Waves, Grunt, Shooter, Brute, revive, XP, Doom | A wave set is playable |
| 4 | Items, rarity, shop, Supply Crate | Odds tests pass over 100,000 rolls |
| 5 | Sydney, Pit King, kangaroo, civilians, photocard | One city start to finish |
| 5A | Smarter enemies: spawn directors around players, patrols, alert and leash (see 11A) | Enemies out of range patrol; tests for alert, leash, spawn spacing |
| 5B | Big layered maps: Sydney rebuilt wide with height layers, safe zone (spawn + shop + keeper) | Every spawn point reachable (navmesh test); runs at 60 fps |
| 5C | Movement: crouch, slide, double jump, grapple, booster (see 11A) | Each move syncs across 2 players; no wall clipping in tests |
| 5D | Animation polish: smoother walk, recoil, muzzle flash from the gun barrel | Human approves the feel |
| **Gate** | **Friends playtest. Fix the fun before adding more.** | They want another go |
| 6 | Globe map, run structure, Tokyo, Washington, ghosts, saves | 3-city run completes |
| 6A | Plane hub, route closures, hull repair, flight events | Every seeded map has an open route (test); a run cannot get stuck |
| 6B | Landmarks, taunts, news, awards | Each syncs across 2 players |
| 6C | Emergency Orders, Stamps, skipped-ruler data, alliances | Effects stack correctly in tests |
| 6D | Vehicle base, Sydney ute | Driver and passenger stay in sync |
| 6E | Luggage slots, trading, souvenirs | No item duplicates or vanishes in trade tests |
| 7 | GodotSteam lobbies and invites | Two PCs finish a run (App ID 480) |
| 8 | Classes, one per session; powers, pets, combos, Heat, World Laws | Each passes tests |
| 9 | Remaining cities, one per session; finale; Null Island | Full run completes |
| 10 | Boss Rush, Endless, settings, rebinding, achievements, export | Runs on a clean PC |
| 11 | Regime Night party mode | A 3-player match completes with roles rotating |

Early Access: Sydney, Tokyo, Washington, London (a run visits 3, the finale uses the one skipped), 3 classes (Courier, Boxer, Medic), 30 items, 10 Stamps, Heat 1–5, one vehicle. Full game runs visit 4 of 7.

## 12. Human tasks

Install Godot and Blender, playtest, approve art, supply music, Steamworks account and fee, store page, trailer, name check, Steam content survey (answer AI questions honestly), age ratings.

## 12A. Getting players

- Show the hook in the first 10 seconds of the trailer.
- Publish the store page early to collect wishlists.
- Release a free demo (Sydney, 2 classes) and join Steam Next Fest.
- Playtest with strangers, not only friends.
- One-button export of the end-of-run photocard for sharing.

## 11A. Notes for M5A-M5D (asked by Josh, 2026-12-17)
- **Safe zone.** Each map has a marked start zone with the player spawn, Quartermaster and Roo Keeper. Enemies never spawn inside it.
- **Enemy director.** Enemies spawn in groups at points 25-60 m from a player, out of sight when possible, never next to them.
- **Patrol, alert, leash.** Enemies start by patrolling between waypoints or idling at camps. They switch to chasing when a player comes within sight range (about 30 m), gets shot nearby, or a teammate yells. They give up and go back to patrolling after losing the player for about 8 s or being dragged past a leash range. Shooters keep their distance and look for cover; Brutes charge.
- **Maps.** Wide, open, several height layers (ground, ramps, rooftops, cliffs) so players can see danger coming and fight from above. The fight spreads out instead of everything walking to one spot. Tune the size so 1-4 players can still regroup.
- **Movement.** Base kit: sprint (have it), crouch, slide (sprint + crouch, short speed burst). Double jump as an item (the extra_jumps effect already exists). Grapple hook and booster dash as Q items or class gear. All of it is host-authoritative, like walking.
- **Animation.** Blend walk/run cycles by speed, add a sprint lean, gun recoil and a muzzle flash. Bullets and tracers start at the gun barrel, not the head (aiming still uses the camera ray).
- **Order.** Do these before the friends-playtest Gate: they are the "fix the fun" work.
