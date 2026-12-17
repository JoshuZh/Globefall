# Design

Low-poly third-person co-op roguelite for Steam. 1–4 players cross a world map, free cities from fictional corrupt rulers and stop the end of the world before the Doom meter fills.


## 3. Loop and waves

World map → land → Wave 1 (small) → shop → Wave 2 (small + ranged) → shop → Wave 3 (heavies + mini-elite) → Boss with mixed earlier enemies → liberation → photocard → hire a fighter → travel.

- A run is 4 cities plus finale, about 40 minutes at a good pace.
- Each wave has a fixed enemy budget, so dawdling earns no extra loot.
- Enemies: Grunt, Shooter, Brute, Flyer, Bomber, Shieldbearer, plus one local type per city. Elites gain a modifier.
- Cap 60 live enemies, pooled. Every attack is telegraphed.
- Enemies are not mindless (M5A). A spawn director drops groups 25-60 m from players, never in the safe zone. Enemies patrol or idle until they spot a player (sight about 30 m, gunfire nearby, or an alerted ally), then chase or flank by type, and give up after losing you for about 8 s. Shooters hold range and use cover; Brutes charge.
- Maps are wide, with several height layers, so fights spread out and players can see threats coming. Each map has a safe zone with the spawn, Quartermaster and other NPCs.

## 3A. What makes it different (protect these first)

1. **The world remembers.** Cities you skip fall to their rulers. The finale is built from skipped rulers' gimmicks, so your route shapes the last fight.
2. **Your run becomes a story.** Photocards and news show how well you saved each city.
3. **Doom is visible.** The sky and the news change as time runs out.
4. **Friends make combos, not just more damage.**

Pitch: "Race a falling sky with friends. Save the cities you can. The ones you leave behind fight back."

## 4. Impending Doom meter

- 0–100%. Rises 1.5% per combat minute. Pauses in map and shops. Each ruler beaten removes 5%. Harming civilians adds 3%.
- Stages: Uneasy (0), Grim (25), Dire (50), Apocalypse (75). Each changes sky colour, sirens, music and a growing object in the sky.
- With D from 0 to 1: enemy and boss HP ×(1 + 0.8D), damage ×(1 + 0.4D).
- Reach the finale under 30% and the team gets "Head Start": +15% damage.
- Fast teams feel powerful; slow teams face a harder but winnable boss. No one-shots, and Doom never shortens attack warnings.

## 8. Allies, pets, co-op

- Quartermaster per city sells items. One hired fighter per player after a boss.
- Pets (one each): Joey (collects cash), Shiba (bites), Falcon (marks weak points), Capybara (calm aura, slow heal), Drop Bear (ambushes elites), Pigeon (occasionally steals an enemy's shield).
- Combos (two specials together): Turret + Storm = tesla turret. Slam + Gravity = crater. Shield + Rifle = ricochet beam. Decoy + Mine = trap. Heal + Rage = frenzy.
- Per extra player: enemy HP +35%, enemy budget +30%, boss HP +60%.
- Each player has own cash and loot. Ping system. Host leaving ends the run and keeps unlocks.

## 9. Death and ghost markers

- Downed: teammate revives in 4 s, no penalty.
- Bleed out: return next wave, leaving a ghost marker with 25% of your cash and 25% of current level XP. Reach it to recover half. Never lose levels or items.
- Solo death or full team wipe uses 1 of 2 shared Second Winds and restarts the wave. A third ends the run.

## 10. Replayability and modes

- Heat 1–10 per class, stacking: more elites; dearer shops; faster enemies; less healing; extra boss attack; faster Doom; fewer shop choices; double elite modifiers; weaker hired fighters; extra finale phase.
- Optional mutators, daily seed, unlockable classes, items and cosmetics.
- Side modes: **Boss Rush** (all rulers, pick 1 of 3 items between) and **Endless** (rising waves, leaderboard).

**Party mode, "Regime Night"** (separate from the main game, 2–5 players): one player is the Ruler, up to 4 are heroes.
- The Ruler has a top-down view, spends a budget that refills each wave on enemies and traps, then takes control of the boss.
- Heroes pick a class and draft 3 items. No Heat or unlock advantages.
- Rounds last about 8 minutes, and the Ruler role rotates.
- Spawns must be away from heroes and telegraphed, with a minimum gap between traps.
- Scoring: heroes for objectives and survival, Ruler for knockdowns and time held. End-of-night awards.
- Reuses existing arenas and enemies. The host validates every placement.
