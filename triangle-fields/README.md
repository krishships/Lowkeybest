# Triangle Fields

A Godot 4.5 project that generates a Breath of the Wild–style open world and
enforces the rules Nintendo described at CEDEC 2017 — triangle sightlines,
"gravity" hubs, slope biomes — plus the constraint rules that stop procedural
placement from producing floating props and blocked paths.

No editor needed to build, test or export it: everything runs headless.

![generated world](docs/map.png)

*Top-down render of seed 20261201: 5 valley hubs joined by roads, 4 landmark
peaks, 5 shrines, 4 towers, 5 camps, 3,287 scattered props, 15 parent/child
clusters.*

## Run it

```bash
godot --path .                 # play
godot --headless --path . --script res://tools/tests/run_tests.gd    # 30 rule checks
godot --headless --path . --script res://tools/export_map.gd         # dump logs/world.json
python3 tools/render_map.py logs/world.json docs/map.png             # draw the map
```

Controls: **WASD** move, **Shift** sprint, **Space** jump, mouse look,
**R** regenerate with a new seed, **F1** toggle the controls hint,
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

## Layout

```
main.tscn                  one Node3D; the world script builds everything else
src/world/terrain.gd       heightfield, slopes, normals, heightfield line-of-sight
src/world/placer.gd        the rules: hubs, roads, triangles, POIs, clusters, clear zones
src/world/props.gd         MultiMesh scatter + hero props (shrines, towers, camps)
src/world/world.gd         scene assembly, terrain mesh, collision, HUD, regenerate
src/player/player.gd       third-person walker
tools/tests/run_tests.gd   the 30 assertions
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
30/30 checks passed
```

It also writes `logs/test.json` for CI.

## Limits

- Terrain is a heightfield: no overhangs, caves or bridges.
- Roads are grid paths, not splines — they look stepped at close range.
- Props are untextured primitives; this is a layout tool, not an art pass.
- Generation takes ~2.4 s for a 512 m world at 129² (single-threaded GDScript).
