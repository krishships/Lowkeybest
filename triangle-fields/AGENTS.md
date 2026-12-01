# Working on this project with an AI agent

Everything here runs headless. Do not open the editor unless you are checking
looks; the loop below is faster and it is what the tests assume.

## Pipeline after every change

```bash
export XDG_DATA_HOME=$PWD/.tmp-godot-data
export XDG_CONFIG_HOME=$PWD/.tmp-godot-config
export XDG_CACHE_HOME=$PWD/.tmp-godot-cache
mkdir -p .tmp-godot-data .tmp-godot-config .tmp-godot-cache

godot --headless --import --path .                                   # refresh class cache
godot --headless --path . --script res://tools/tests/run_tests.gd         # world rules
godot --headless --path . --script res://tools/tests/run_combat_tests.gd  # combat + traversal
godot --headless --path . --script res://tools/tests/run_systems_tests.gd # shrines, quest, audio
godot --headless --path . --quit-after 90                            # scene boots clean
godot --headless --path . --script res://tools/export_map.gd         # world -> JSON
python3 tools/render_map.py logs/world.json docs/map.png             # JSON -> PNG
python3 tools/gen_audio.py                                           # SFX WAVs
python3 tools/gen_textures.py                                        # tiling textures
python3 tools/gen_music.py                                           # music loops
```

`run_tests.gd` exits non-zero on failure and writes `logs/test.json`.

## Rules of engagement

1. **Never change a placement constant without running the tests.** The numbers
   in `placer.gd` are the design; the assertions in `run_tests.gd` are the
   contract.
2. **Terrain shape changes ripple.** `terrain.gd`'s `cfg` dictionary decides how
   much of the map is flat. If `flat_pct` drops below 30 the world stops being
   walkable and the test fails on purpose.
3. **Seeds are load-bearing.** One `RandomNumberGenerator` per world, one noise
   field per concern with its own offset. Do not add a global `randf()` — it
   makes worlds unreproducible.
4. **Cap every retry loop.** `while attempts < N` everywhere, or generation
   hangs on a bad seed.
5. **Check connectivity, do not assume it.** Roads are validated with a flood
   fill; anything that creates isolated regions needs the same treatment.
6. **Damage only after a telegraph.** Every attack must sit in `WINDUP` for at
   least 0.4 s before `attack_pending` fires. The test suite fails if you skip it.
7. **Respect the token pool.** A new enemy archetype must request a token before
   attacking, or the crowd rules break.
8. **New prop kind?** Add it to `PropFactory.COLORS` and `_mesh_for`, then add a
   slope-band assertion for it, or it will silently appear on cliffs.

## Where things are

- `src/world/terrain.gd` — heightfield, slopes, normals, `has_sight()`
- `src/world/placer.gd` — every rule, one function per rule
- `src/world/props.gd` — meshes and instancing
- `src/world/world.gd` — scene assembly and the HUD
- `src/enemies/enemy_brain.gd` — FSM, archetypes, perception contract
- `src/enemies/enemy_body.gd` — vision cone, LOS, motion, telegraph
- `src/player/player_stats.gd` — health/stamina/climb/glide rules
- `tools/tests/run_tests.gd` — 30 world assertions
- `tools/tests/run_combat_tests.gd` — 43 combat assertions
- `tools/tests/run_systems_tests.gd` — 36 content/streaming/audio assertions
- `docs/RULES.md` — rule → code map
- `docs/REPOS.md` — what the reference repos taught
