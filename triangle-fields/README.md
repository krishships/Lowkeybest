# Triangle Fields

A Godot 4.5 project that generates a Breath of the Wild–style open world,
enforces the rules Nintendo described at CEDEC 2017 — triangle sightlines,
"gravity" hubs, slope biomes — and fills it with enemies you can fight and
terrain you can climb and glide over.

No editor needed to build, test or export it: everything runs headless.

![generated world](docs/map.png)

*Top-down render of seed 20261201: 5 valley hubs joined by roads, 4 landmark
peaks, 5 shrines, 4 towers, 5 camps, 3,287 scattered props, 15 parent/child
clusters.*

## Run it

```bash
godot --path .                 # play
godot --headless --path . --script res://tools/tests/run_tests.gd         # 30 world-rule checks
godot --headless --path . --script res://tools/tests/run_combat_tests.gd  # 43 combat/traversal checks
godot --headless --path . --script res://tools/tests/run_systems_tests.gd # 54 content/art/audio checks
godot --headless --path . --script res://tools/export_map.gd         # dump logs/world.json
python3 tools/render_map.py logs/world.json docs/map.png             # draw the map
```

Controls: **WASD** move, **Shift** sprint (costs stamina), **Space** jump, hold
**Space** while falling to glide, push into a cliff to climb, **J** or **left
click** to attack, mouse look, **R** regenerate with a new seed, **F1** hint,
**Esc** release the mouse.

If you are in a sandbox or CI where `~/.local` is not writable, point the XDG
directories at the project first (this is what the headless skill kit recommends):

```bash
export XDG_DATA_HOME=$PWD/.tmp-godot-data
export XDG_CONFIG_HOME=$PWD/.tmp-godot-config
export XDG_CACHE_HOME=$PWD/.tmp-godot-cache
```

## What it generates

| Layer | How it is decided |
|---|---|
| **Terrain** | fBm hills + ridged noise masked into mountain bands + a radius-warped bowl bias, so the interior is a basin ringed by peaks (512 m, 129×129 heightfield) |
| **Hubs** | local elevation minima, slope < 9°, inside the basin, ≥ 110 m apart |
| **Roads** | A* over a slope-weighted grid, minimum spanning tree between hubs, plus a spur from every hub toward its nearest landmark |
| **Landmarks** | the 4 highest local maxima, ≥ 120 m apart — the big triangles you steer by |
| **Blockers** | mid-scale ridge outcrops beside roads — the triangles that hide what is next |
| **Shrines / towers** | peaks and cliff edges that overlook a road or a hub, ≥ 65 m apart, and only accepted when the sightline budget passes |
| **Camps** | flat ground 6–30 m off a road, ≥ 70 m apart |
| **Scatter** | Poisson-disc (6.5 m) with a forest field that biases tree density, then the slope biome picks the prop |
| **Clusters** | one hero point, then 3–5 children 3–8 m away, aligned to the terrain normal |
| **Clear zones** | 4 m around roads, 6 m around camps, 8 m around shrine entrances |

Every one of those numbers is a constant at the top of `src/world/placer.gd`.

## Enemies and combat

Enemies spawn at the camps the placer picked — two per camp, rotating through
four archetypes so a fight is never the same enemy reskinned.

| Archetype | Behaviour |
|---|---|
| **Rusher** | fast, low health, closes and swings on a 1.2 s cooldown |
| **Tank** | slow, 70 HP, blocks 65% of damage from the front, weak from behind |
| **Sniper** | 18 m reach, retreats when you get within 6 m |
| **Support** | heals wounded allies within 8 m instead of fighting |

Every enemy runs the same state machine — `idle → investigate → pursue → windup
→ attack → recover`, plus `circle`, `stagger` and `retreat` — with three rules
enforced by tests:

- **Telegraph first.** No damage lands during the windup; every archetype
  telegraphs for at least 0.4 s, shown by a ring that grows as the attack charges.
- **Attack tokens.** At most 2 enemies may attack at once; the rest circle. No
  five-way pile-on.
- **No snapping.** Turning is capped at 240°/s, so an enemy cannot whip 180°
  to hit you.

Perception is a 35° vision cone plus heightfield line of sight, and a separate
hearing radius that ignores walls — lose line of sight and they walk to your last
known position, look around for 2.5 s, then give up.

Traversal: stamina drains on sprint (12/s), climb (15/s) and glide (8/s), and
regenerates at 18/s after half a second. Climbing only works on slopes of 35° or
steeper, gliding clamps the fall to 2.5 m/s, and both stop when stamina hits zero.

## Shrines, a quest, and what the world does with them

- **Shrines** are dormant until you walk inside one. Entering starts a trial:
  three enemies spawn at the shrine. Clear them and the shrine pays out
  **+10 max stamina**. Each shrine pays once.
- **An NPC** stands near the first hub. Walk up and the quest starts: kill 5
  enemies, and you get **+20 max health**. Progress shows in the HUD.
- **Death** costs nothing but a 2 s reset to the first hub; the death counter in
  the HUD keeps score.
- **Chunk streaming** keeps the draw calls sane: only props within 190 m of you
  are instantiated, refreshed every 40 m of movement.
- **Audio** is generated, not downloaded: `tools/gen_audio.py` synthesises seven
  WAVs (swing, hit, death, hurt, shrine chime, quest blip, arrow) and
  `src/audio/sfx.gd` plays them with ±7% random pitch so repeats do not sound
  mechanical.
- **Animation** is procedural: enemies bob, lean into a windup, and tip over and
  sink when they die; the telegraph ring grows through the windup.

## Art and sound

Everything is generated in this repo — no asset packs, no downloads.

- **Textures**: `tools/gen_textures.py` writes eleven seamless 256×256 PNGs
  (grass, dirt, rock, cliff, snow, bark, leaf, cloth, metal, water, detail) using
  FFT-filtered noise, which tiles perfectly. Props pick a texture by kind, trees
  get a leaf canopy as a second instanced mesh, and the terrain multiplies a
  neutral detail map under its vertex colours.
- **Rig**: `src/art/rig.gd` builds a jointed character from primitives — hips,
  spine, head, two arms, two legs and a weapon — with six clips: `idle`, `walk`,
  `run`, `attack`, `windup`, `death`. Enemies and the player both use it; the
  clip is chosen from the brain state, so a windup looks like a windup.
- **Music**: `tools/gen_music.py` synthesises three loops — a 72 BPM exploration
  theme in D major, a 132 BPM combat theme in D minor, and a slow shrine theme.
  `src/audio/music.gd` crossfades between them over 1.4 s: enemies engaging
  within 26 m switches to combat, an active shrine trial switches to the shrine
  theme, and it falls back to exploration when the fight ends.
- **Effects**: seven synthesised WAVs, pitch-randomised ±7% per shot.

## Layout

```
main.tscn                  one Node3D; the world script builds everything else
src/world/terrain.gd       heightfield, slopes, normals, heightfield line-of-sight
src/world/placer.gd        the rules: hubs, roads, triangles, POIs, clusters, clear zones
src/world/props.gd         MultiMesh scatter + hero props (shrines, towers, camps)
src/world/world.gd         scene assembly, terrain mesh, collision, HUD, regenerate
src/player/player.gd       third-person walker, combat and traversal
src/player/player_stats.gd health, stamina, climb/glide rules (engine-free)
src/enemies/enemy_brain.gd the FSM, archetypes and perception contract
src/enemies/enemy_body.gd  vision cone, line of sight, motion, telegraph ring
src/enemies/token_pool.gd  at most N attackers at once
src/combat/projectile.gd   travelling projectile the sniper fires
src/world/shrine.gd        shrine trial state
src/world/quest.gd         NPC quest state
src/world/chunks.gd        distance streaming for props
src/audio/sfx.gd           plays the generated WAVs
src/audio/music.gd         three loops, crossfaded by game state
src/art/rig.gd             jointed character rig and its six clips
assets/audio/*.wav         generated by tools/gen_audio.py
assets/music/*.wav         generated by tools/gen_music.py
assets/textures/*.png      generated by tools/gen_textures.py
tools/tests/run_tests.gd         the 30 world assertions
tools/tests/run_combat_tests.gd  the 43 combat and traversal assertions
tools/tests/run_systems_tests.gd the 54 content/art/audio assertions
tools/gen_audio.py               synthesises the sound effects
tools/gen_textures.py            synthesises the tiling textures
tools/gen_music.py               synthesises the three music loops
tools/export_map.gd        world -> JSON
tools/render_map.py        JSON -> PNG
docs/RULES.md              each BotW rule, mapped to the code that enforces it
docs/REPOS.md              what each of the 18 reference repos taught, and what was used
```

## Tests

`tools/tests/run_tests.gd` generates one world and asserts the rules hold,
including determinism (same seed, same world) and that a different seed makes a
different one. Current state:

```
30/30 world checks passed
43/43 combat and traversal checks passed
54/54 content, art and audio checks passed
```

It also writes `logs/test.json` for CI.

## Limits

- Terrain is a heightfield: no overhangs, caves or bridges.
- Roads are grid paths, not splines — they look stepped at close range.
- Props are untextured primitives; this is a layout tool, not an art pass.
- Generation takes ~2.5–4 s for a 512 m world at 129² (single-threaded GDScript).
- Characters are boxes on a jointed rig, not skinned meshes: limbs rotate, but
  there is no skinning, no IK and no animation blending between clips.
- Music is three generated loops with a linear crossfade, not a scored,
  beat-synced soundtrack.
- One 512 m tile. Streaming culls props by distance; it does not stream terrain
  or extend the world.
- I have never seen this rendered in 3D. No GPU in the build environment, so the
  visual proof is the top-down map, not a screenshot.
