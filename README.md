# Lowkeybest

Working notes and runnable projects for game development with AI agents.

## Projects

### [triangle-fields](triangle-fields/) — Godot 4.5 open-world generator
A Breath of the Wild–style open world that runs headless: noise terrain with
peaks, ridges and valleys, placement rules from Nintendo's CEDEC 2017
field-design talk (triangle sightlines, valley "gravity" hubs, slope biomes,
Poisson clusters, clear-zone buffers), then enemies with telegraphed attacks and
an attack-token system, plus stamina-based climbing and gliding.

- 127 headless assertions (30 world, 43 combat, 54 content), all passing
- Generated textures, jointed rigs with six animation clips, and three music
  loops that crossfade with the fight
- Shrines with trials, an NPC quest, projectile attacks, chunk streaming,
  generated audio and procedural animation
- `godot --headless --path triangle-fields --script res://tools/tests/run_tests.gd`
- Layout preview: [docs/map.png](triangle-fields/docs/map.png)
- Rules → code map: [docs/RULES.md](triangle-fields/docs/RULES.md)

## Knowledge

- [triangle-fields/docs/REPOS.md](triangle-fields/docs/REPOS.md) — **36 reference
  repositories checked one by one** (two rounds): procedural placement, agent
  skills, headless Godot workflows, MCP servers, boss AI, enemy FSMs, game feel
  and asset pipelines. Each entry says what it teaches and whether it was used.
- [triangle-fields/AGENTS.md](triangle-fields/AGENTS.md) — the headless
  build/test/render pipeline for working on it with an AI agent.

## Repo layout

```
triangle-fields/
  src/world/       terrain, placement rules, props, scene assembly
  src/player/      third-person walker
  tools/tests/     the 30 assertions
  tools/           world -> JSON, JSON -> map PNG
  docs/            rules, repo notes, generated map
```
