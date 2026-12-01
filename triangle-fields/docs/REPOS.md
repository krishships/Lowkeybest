# Reference repos — what each one teaches, and what this project took

Checked on 1 Dec 2026 by cloning each repo (`git clone --depth 1`) and reading
its README, skills and source. 16 of 18 cloned cleanly; the two failures are
listed at the bottom. "Used" means the idea is visible in this codebase.

---

## World design

### idbrii/botw-cedec2017 (gist) — Matt Walker's translation of Nintendo's CEDEC 2017 talks
The primary source for the rules in this project. Key points:
- **Triangle Rule**: triangles give a choice (over or around) and block sight. Three scales — large = landmarks, medium = obstruct the view, small = tempo. Rectangles are used when something must be *completely* hidden.
- **Gravity**: their first attempt (spread towers evenly, put events between them) felt linear. Ranking structures by visibility/importance and letting players drift between them produced "infinite play".
- Chain of interest: hill → bridge structure → tower, each hiding the next.
**Used:** `_place_landmarks` / `_place_blockers` / scatter rocks; the hub→road→POI chain.

### Lazy13909/Recreating_Zelda — BotW-style prototype in Godot 4 (208 MB)
Targets Godot 4.6 and builds on two addons: **Terrain3D** (heightmap terrain) and
**Proton Scatter** (GPU scatter with presets, modifiers and a cache). Its own
scripts are a normal Godot layout: `scenes/entities/*`, `scenes/levels/level.gd`,
`demo/src/CameraManager.gd`.
**Used:** confirmed the Godot 4 conventions (config_version=5, addon plugins,
scatter-as-addon). Not vendored: this project generates its own heightfield and
uses `MultiMeshInstance3D` directly, so it has no addon dependency.

### AmanSachan1/Vulkan-Grass-Rendering (40 MB)
Density-mapped GPU instancing for wind-reactive grass, with slope-aware placement
so blades do not float on inclines.
**Used:** the idea that ground cover is instanced and oriented by terrain normal —
here via `PropFactory._basis_for()` and one `MultiMesh` per prop kind.

---

## Constraint-based placement

### mxgmn/WaveFunctionCollapse (55 MB)
The reference WFC implementation: overlapping and simple-tiled models, with ports
for Unity, Unreal, Godot, Python and C++.
**Used:** the principle, not the code — every prop is chosen from constraints
(slope band, biome, clear zones) rather than dropped at random coordinates. WFC
is the right tool when pieces must *join* (roads to roads, walls to corners);
this project's pieces are free-standing, so a rule filter is enough.

### TLINDEN/wfcldtk (5 MB)
WFC driven by LDtk tileset rules — adjacency constraints authored in a level
editor rather than in code.
**Used:** nothing yet; noted as the upgrade path if props ever need adjacency
(e.g. ruins that must form walls).

---

## Agent skills (the rulebooks, not the games)

### gamedev-skills/awesome-gamedev-agent-skills (9 MB, 16 disciplines)
`SKILL.md` files per discipline. The two that shaped this project:
- **procedural-gen**: seeded RNG you own; one stream per system or adding a roll
  reshuffles everything after it; reseed/offset correlated noise fields; octave
  sums must be divided by total amplitude; **no connectivity check = isolated
  regions** (flood-fill from spawn); cap "keep trying until N" loops.
- **level-design**: measure the real jump headlessly; author pacing as data and
  check the curve; model gating as a graph and prove the goal is reachable.
**Used:** separate seeds per noise field (`seed + 977`, `+4159`, …), capped
retry loops (`tries < 900`), the road-graph connectivity assertion, and the
whole "assert the rules headlessly" approach.

### abagames/headless-godot-skill-kit (150 KB)
The workflow this project is built around: `--headless --path`, tests as a
`SceneTree` script run with `--script`, JSON test output, Web export pipeline,
and the **XDG_DATA_HOME / XDG_CONFIG_HOME / XDG_CACHE_HOME** trick for sandboxes
where `~/.local` is not writable.
**Used:** directly — `tools/tests/run_tests.gd` follows its `extends SceneTree`
pattern, writes `logs/test.json`, and the README documents the XDG baseline.

### thedivergentai/Game-Dev-Agentic-Skills (33 MB, 4,039 files)
`godot-master` (architecture, GDScript, scaffolding) and `godot-builder`
(headless scene scaffolding and build orchestration) skills.
**Used:** the project layout convention (`src/`, `tools/tests/`, `docs/`).

### Xyloforge/claude-game-skills (425 KB)
Skills that push a prototype to a finished standard: game feel, camera, sound,
animation, level variety, balance, UI, mobile and performance.
**Used:** the camera rig in `player.gd` (spring position + look-at) follows its
"camera answers input, never fights it" guidance.

### m4bwav/game-juice (2.2 MB)
Scans a codebase and proposes polish with impact/effort scores: coyote time,
jump buffer, hit-stop, trauma-based shake, squash and stretch, all behind a
`JuiceSettings` toggle with revert notes.
**Used:** nothing yet — this world has no combat. It is the obvious next step for
the player controller (coyote time and jump buffering are named in its S-01).

### MengTo/Skills (309 MB, 2,025 files)
`tune-enemy-ai` splits enemy logic into perception → intent → motion, names the
combat states (idle, investigate, pursue, windup, attack, recover, stagger,
retreat), and requires a telegraph before every damage frame.
**Used:** the state vocabulary is what a camp enemy would need; not implemented
here because the world has no enemies yet.

### Tencent/behaviac
Behaviour trees, FSMs and hierarchical task networks for C#/C++ with a visual
designer. **Not used** — wrong language for this project; relevant only if camps
get guards.

### MridulRoy98/Boss-Fight_Unity_Engine
**Clone failed** (repo not reachable at the URL given). Nothing taken.

### meshy-dev/game-asset-pipeline (88 KB)
Text/image → 3D asset workflows with rigging presets and engine integration
guides. **Not used**: this project ships untextured primitives on purpose.

---

## Godot MCP servers (letting an agent drive the engine)

| Repo | What it gives you |
|---|---|
| **Coding-Solo/godot-mcp** | TypeScript MCP server + bundled headless GDScript operations: create scenes, add nodes, run projects, capture debug logs. README lists 69 tools. |
| **tomyud1/godot-mcp** *(checked in an earlier pass)* | The same lineage, actively maintained. Built and ran here: **151/151 tests pass**, the server exposes **71 tools**, and `get_godot_status` correctly reports `connected: false` with no editor attached. |
| **Erodenn/godot-mcp-runtime** | Zero-footprint server: headless scene/node/autoload editing and validation, plus a live runtime bridge for screenshots and input simulation. |
| **tugcantopaloglu/godot-mcp** | Fork expanded to **159 tools** — networking, 3D/2D rendering, UI, audio, animation trees, runtime code execution; needs Godot 4.4+ (tested on 4.7). |

**Used:** none at runtime. This project is built to be driven by them — every
operation is a headless script, so an MCP server or plain CLI both work.

### chickensoft-games/setup-godot (8.9 MB)
The standard GitHub Action for downloading, caching and configuring Godot 4.x and
its export templates on Linux, macOS and Windows.
**Used:** the pattern for pinning an engine version — this project pins
**4.5-stable** and states it in `project.godot`.

---

## Also checked, from the earlier round

- **Donchitos/Claude-Code-Game-Studios** — 49 agents / 78 skills template for
  Claude Code; its "engine specialists" split (Godot/Unity/Unreal) is why this
  project keeps engine-specific code in `src/` only.
- **NVlabs/motionbricks**, **ace-step/ACE-Step-1.5**, **Natfii/UnrealClaude** —
  animation, music and Unreal tooling. All need a GPU or a specific engine
  install; nothing taken.

---

## Clone results

```
OK    mxgmn/WaveFunctionCollapse, TLINDEN/wfcldtk,
      gamedev-skills/awesome-gamedev-agent-skills, m4bwav/game-juice,
      Xyloforge/claude-game-skills, MengTo/Skills, abagames/headless-godot-skill-kit,
      thedivergentai/Game-Dev-Agentic-Skills, chickensoft-games/setup-godot,
      Tencent/behaviac, Lazy13909/Recreating_Zelda, AmanSachan1/Vulkan-Grass-Rendering,
      Coding-Solo/godot-mcp, Erodenn/godot-mcp-runtime, tugcantopaloglu/godot-mcp,
      meshy-dev/game-asset-pipeline
FAIL  MridulRoy98/Boss-Fight_Unity_Engine   (repo not reachable)
FAIL  gist idbrii/e39fe96279aa1670319bfa521d907399 via git  (fetched the page instead)
```
