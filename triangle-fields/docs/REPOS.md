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

## Round 2 — the six later pastes

Checked the same way: shallow clone, then read the README, the skill files and
the source layout. 20 repos cloned, one fetched as a tarball, two gists fetched
as pages.

### Headless Godot and MCP servers

| Repo | State | What it actually gives you |
|---|---|---|
| **hi-godot/godot-ai** | 46 MB, 1015 files | **46 tools / 120+ operations** against a live editor; an in-editor dock configures **26 clients** (Claude Code, Codex, Cursor, VS Code, Gemini CLI…) and prints a manual command for the rest. Needs Godot 4.7+ and `uv`. |
| Coding-Solo/godot-mcp | cloned | TypeScript MCP server + headless GDScript operations; README lists 69 tools. |
| Erodenn/godot-mcp-runtime | cloned | Zero-footprint server: headless scene/node/autoload editing plus a runtime bridge for screenshots and input. |
| tugcantopaloglu/godot-mcp | cloned | **159 tools** per its README (the paste says 157 — the README is the accurate number), Godot 4.4+, tested on 4.7. |
| abagames/headless-godot-skill-kit, thedivergentai/Game-Dev-Agentic-Skills, chickensoft-games/setup-godot | cloned | Covered in round 1 above. |

### Boss fights and audio

| Repo | State | What it teaches |
|---|---|---|
| **MridulRoy98/Boss-Fight_Unity_Engine** | **git clone fails**; fetched as a 639 MB tarball | Unity project whose `Assets/Scripts` is a clean FSM boss: `IdleState`, `PatrolState`, `ChaseState`, `AttackState`, `EnemyCombat`, `EnemyMovement`, `PlayerCombat`, `RagdollManager`, `AudioManager`, `CombatManager`. The clone fails because of the repo size, not because it is gone. |
| **MMUZAMMUL/AgiForge** | 12 MB, 312 files | "AgentForge": 247 AI specialists that run in the browser on Groq or Ollama. The useful part is `agents/game-development/game-audio-engineer.md` — buses, ducking music under roars, voice-stealing limits, tempo-locked transitions. |
| **danicat/agy-game-studio** | 9.1 MB, 129 files | Antigravity 2D Game Studio (Go + Ebitengine). 9 skills including `procedural-sfx`, `procedural-music`, `lyria`, `sprite-design`; a 10-tool Go MCP server; a playtest UI with a 60 FPS WASM runner and 10 s DVR rewind. |
| **humphd/sfxr.js** | 143 KB, 4 files | Browser port of DrPetter's SFXR — the whole generator is one `sfxr.js` file plus a demo page. |
| **agateau/sfxr-qt** | 1.9 MB, 96 files | QtQuick port of SFXR with the original feature set; exports WAV and the SFXJ project format. |
| Tencent/behaviac | cloned | BT/FSM/HTN for C#/C++ with a visual designer. Still not used here. |

### Enemy AI

| Repo | State | What it teaches |
|---|---|---|
| **gaoyuan-taka/godot-action-adventure-skills** | 288 KB, 64 files | **The most directly useful repo of this batch.** Ten skill folders for a Zelda-like: `godot-state-machine`, `godot-enemy-ai`, `godot-hitbox-hurtbox`, `godot-inventory-system`, `godot-item-system`, `godot-level-transition`, `godot-npc-behavior`, `godot-player-hud`, `godot-save-system`, `godot-dialog-system`. |
| **adamfk/game-fsm-examples** | 19 MB, 58 files | Builds one enemy up in stages, `Enemy0` → `Enemy3`: patrol, chase, call for backup, take cover, dodge grenades, 15 behaviours total. Self-described "game jam quality" — patterns, not production code. |
| **llamacademy/ai-series-part-47** | 167 MB, 601 files | Unity enemy AI on **UnityHFSM** (Inspiaaa/UnityHFSM), a hierarchical state machine as a package dependency. |
| **llamacademy/ai-series-part-48** | 168 MB, 604 files | Same series, behaviour trees: an enemy with 4 attacks. Depends on a **paid** asset (AI Tree) that is not in the repo, so it is reference-only. |
| MengTo/Skills | cloned | `tune-enemy-ai`: perception → intent → motion, named combat states, telegraph before damage. |

### Polish and game feel

| Repo | State | What it teaches |
|---|---|---|
| **Kelpekk/Juicee** | 10 MB, 392 files | Godot 4 game feel: **117 stackable effects** (screen shake, hit-stop, squash, particle bursts, damage numbers) fired in one line or stacked into sequences, MIT licensed. The natural upgrade for the player controller here. |
| **fguillen "juiciness checkbox" gist** | fetched as a page | A checklist of redundant feedback, grouped by Actors / Particles / Sound / Camera / UI / Environment / Post: velocity-based scaling, ghost dash trails, white hit flashes, damped harmonic oscillators, floating numbers, knockback, impact light flashes. |

### Constraint-based placement and spatial validation

| Repo | State | What it teaches |
|---|---|---|
| **k-kondyukov/ProceduralLevelGenerator** | 24 MB, 268 files | Takes a **planar room graph** plus polygonal room shapes and solves positions so no two rooms intersect and every neighbour pair can take a door. The graph-first approach is the same idea as roads-before-props here. |
| **wojtryb/Procedural-Building-Generator** | 8.6 MB, 32 files | Blender add-on doing grid placement and **squarified treemaps** to split floor plans, then extrudes walls, doors and windows. Written for Blender 2.82 / Python 3.8. |
| **DLR-RM/BlenderProc** | 110 MB | BlenderProc2: procedural Blender pipelines with **object-placement samplers that check bounding-box collisions, surface normals and physics settling** — the reference for "props must actually rest on the surface". |
| **instruktlabs/kiln** | 345 MB, 5301 files | MCP server + CLI + JS SDK where the agent writes geometry code, gets **rendered views and structural checks** back, and exports GLB. The pattern: let the agent look at its own placement. |
| **SammygoodTunes/Wave-Function-Collapse** | 132 KB, 33 files | A small, unfinished game implementing WFC — teaching code, no licence file, treat as reference only. |
| DirectLayout, PlaceIt3D | no repo | Research project pages, not cloneable repositories. |

### Asset generation

| Repo | State | What it teaches |
|---|---|---|
| **joe-lloyd/game-asset-generation** | 2.8 MB, 55 files | Local-first asset builder aimed at classic survival-horror: prerendered backgrounds, fixed cameras, low-poly models, pixel art. Everything runs on your own GPU. |
| **adamlyttleapps/claude-skill-game-assets-enhancer** | 99 KB, 3 files | A Claude Code skill: derive a style guide from the codebase, generate each sprite through **fal.ai**, rebuild the scene as multi-layer parallax. Needs a fal.ai key. |
| **simoninithomas/awesome-ai-tools-for-game-dev** | 199 KB, 3 files | Curated list across 2D/3D assets, textures, animation, voice, code assistants. |
| **HotpotDesign/Game-Assets-And-Resources** | 70 KB, 1 file | A single README listing 150+ free and freemium asset sources. No licence file. |
| meshy-dev/game-asset-pipeline | cloned | Covered in round 1. |

### Does any of this change triangle-fields?

No rule in the generator needed changing — the CEDEC-derived rules and the
constraint rules already match what these repos describe. Two things are worth
adding later, and are named here so they are not forgotten:

1. **gaoyuan-taka/godot-action-adventure-skills** — its `godot-hitbox-hurtbox`
   and `godot-state-machine` skills are exactly what the camps would need if they
   ever get guards.
2. **Kelpekk/Juicee** — 117 effects, MIT, Godot 4. Coyote time and jump buffering
   for `player.gd` are the obvious first two.

## Clone results

Round 1 (16 of 18):

```
OK    mxgmn/WaveFunctionCollapse, TLINDEN/wfcldtk,
      gamedev-skills/awesome-gamedev-agent-skills, m4bwav/game-juice,
      Xyloforge/claude-game-skills, MengTo/Skills, abagames/headless-godot-skill-kit,
      thedivergentai/Game-Dev-Agentic-Skills, chickensoft-games/setup-godot,
      Tencent/behaviac, Lazy13909/Recreating_Zelda, AmanSachan1/Vulkan-Grass-Rendering,
      Coding-Solo/godot-mcp, Erodenn/godot-mcp-runtime, tugcantopaloglu/godot-mcp,
      meshy-dev/game-asset-pipeline
FAIL  MridulRoy98/Boss-Fight_Unity_Engine   (git clone fails; 639 MB tarball works)
FAIL  gist idbrii/botw-cedec2017            (git clone refused; page fetched instead)
```

Round 2 (20 of 20, one by tarball):

```
OK    hi-godot/godot-ai, MMUZAMMUL/AgiForge, danicat/agy-game-studio,
      humphd/sfxr.js, agateau/sfxr-qt, gaoyuan-taka/godot-action-adventure-skills,
      adamfk/game-fsm-examples, llamacademy/ai-series-part-47,
      llamacademy/ai-series-part-48, Kelpekk/Juicee,
      k-kondyukov/ProceduralLevelGenerator, wojtryb/Procedural-Building-Generator,
      DLR-RM/BlenderProc, instruktlabs/kiln, SammygoodTunes/Wave-Function-Collapse,
      joe-lloyd/game-asset-generation, adamlyttleapps/claude-skill-game-assets-enhancer,
      simoninithomas/awesome-ai-tools-for-game-dev,
      HotpotDesign/Game-Assets-And-Resources
OK*   MridulRoy98/Boss-Fight_Unity_Engine   (*tarball, clone fails on repo size)
PAGE  gist fguillen/juiciness-checkbox      (no repo to clone)
NONE  DirectLayout, PlaceIt3D               (project pages, not repositories)
```
