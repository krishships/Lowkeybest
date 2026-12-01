# Rules, and where they live

Every rule below is a constant or a function in `src/world/placer.gd`, and every
one is asserted in `tools/tests/run_tests.gd`. If you change a number, the test
tells you what it broke.

## 1. The Triangle Rule, at three scales

From Nintendo's CEDEC 2017 field-design talk: triangles give the player a choice
(over or around) and they block sight, so the world can reveal itself. The talk
uses three sizes — big ones are landmarks, medium ones obstruct, small ones set
the tempo.

| Scale | In code | Effect |
|---|---|---|
| Large | `_place_landmarks()` — 4 local maxima ≥ 52 m, ≥ 120 m apart | visual markers you navigate by |
| Medium | `_place_blockers()` — slope 12–44° within 8 cells of a road, max 30 | hides the next valley until you walk around it |
| Small | scattered `rock` / `ledge` props from the Poisson pass | tempo along the road |

Assertions: landmarks ≥ 3 and ≥ 120 m apart; blockers ≥ 5.

## 2. Gravity placement (valley hubs)

Towns and safe ground sit in local elevation minima, not on peaks. Roads then run
between them along low-slope contours, and the shrines and towers stand above the
roads.

- `_find_hubs()`: slope < 9°, local minimum within 7 cells, inside 62% of the
  map radius, ≥ 110 m apart (`HUB_MIN_DIST`).
- `_build_roads()`: `AStarGrid2D` with per-cell weight 1 (flat) → 2 (10–20°) →
  7 (20–35°) → 45 (> 35°), cells above 42° solid. Minimum spanning tree between
  hubs, then one spur per hub toward its nearest landmark, stopping 14 cells
  short of the peak.

Assertions: ≥ 3 hubs, all flat, all ≥ 110 m apart, every hub touching the road
graph (8-connected flood fill).

## 3. Sightline budget

A shrine or tower is only accepted if, from its top, you can see **at least one
large landmark and at least two smaller points of interest** — the "1 major +
2–3 minor, never a cluttered horizon" rule.

- `_place_pois()` scores candidates by drop below them + closeness to a road,
  then walks the list in order.
- `_sightline_budget()` counts visible landmarks and visible hubs/POIs.
- `TerrainGen.has_sight()` is a heightfield march (no physics needed, so it runs
  headless and deterministically).

Assertions: ≥ 2 POIs, ≥ 65 m apart, every one passing the budget, every one
sitting above the ground it overlooks.

## 4. Slope biomes

| Slope | Allowed |
|---|---|
| > 35° (`SLOPE_CLIFF`) | boulders and cliff rock only — no trees, grass, ruins |
| 15–35° (`SLOPE_SPARSE`) | scrub, rocks, ledges |
| < 15° | grass, trees, bushes, ruins, roads, camps |

Assertions: zero props of a forbidden kind in each band; trees exist on flats and
boulders on cliffs.

## 5. Poisson macro-spacing, then clusters

- `_poisson()` is Bridson's algorithm in world space, radius `MACRO_SPACING`
  (6.5 m), so nothing clumps by accident.
- A low-frequency forest field then biases density: `f > 0.12` is woodland
  (62% trees), `-0.06…0.12` is mixed, below that is open meadow. This is why the
  map shows woods and clearings instead of even scatter.
- `_place_clusters()` puts 3–5 children 3–8 m from a parent, each aligned to the
  terrain normal (`PropFactory._basis_for()` builds the basis from the normal).

Assertions: ≥ 8 clusters, every cluster 3–5 children, every child 3–8 m from the
parent, every child normal facing up.

## 6. Clear zones

`_enforce_clear_zones()` runs last and deletes anything inside a buffer:
4 m of a road (`CLEAR_ROAD`), 6 m of a camp (`CLEAR_CAMP`), 8 m of a shrine or
tower (`CLEAR_SHRINE`). Boulders on cliffs are exempt — they line the cliff, they
do not block a path.

Assertions: zero violations for all three buffers.

## 7. Determinism

One `RandomNumberGenerator` seeded per world drives every roll, and the noise
fields are seeded from the world seed with distinct offsets. Same seed, same
world; different seed, different world — both asserted.

## Tuning

All thresholds are `const` at the top of `placer.gd`; terrain shape is the `cfg`
dictionary at the top of `terrain.gd` (`hills_amp`, `ridge_amp`, `mask_lo/hi`,
`rim_boost`, `rim_start`, `rim_lift`). Changing terrain shape changes how many
slope bands exist, so re-run the tests after touching it — `flat_pct ≥ 30` is the
guard against generating a world you cannot walk across.

---

# Combat and traversal rules

Added in round 3. Each rule names the code that enforces it and the test that
proves it (`tools/tests/run_combat_tests.gd`).

## 8. Telegraph before damage

Every attack must sit in `WINDUP` for at least **0.4 s** before it can hurt you —
rusher 0.45 s, tank 0.70 s, sniper 0.60 s, support 0.50 s. Damage fires exactly
once, on the frame the state becomes `ATTACK`, and only if you are still inside
reach.

- `EnemyBrain.update()` sets `attack_pending` for one frame only.
- `EnemyBody` shows a ring that grows through the windup, so the telegraph is
  visible, not just implied.

Asserted: the shortest windup across all archetypes is ≥ 0.4 s; no damage lands
during the telegraph; a single attack produces exactly one damage frame.

## 9. Attack tokens (no pile-ons)

`TokenPool` grants at most **2** concurrent attackers. An enemy that wants to
attack but cannot get a token enters `CIRCLE` and strafes instead of queueing.

Asserted: with 12 enemies in range for 4 seconds, the pool never exceeds 2
holders, and tokens are released on `RECOVER`/`STAGGER` so the queue keeps moving.

## 10. No instant turns

Facing is rate-limited to **240°/s**. An enemy cannot whip round to hit you the
frame you step behind it.

Asserted: a target 22° off-axis turns at most 4° in a single 60 Hz frame.

## 11. Perception: cone, line of sight, hearing

- **Vision**: 35° either side of facing (`VISION_COS = 0.819`), up to the
  archetype's vision range (18–30 m), and only with heightfield line of sight.
- **Hearing**: a separate radius (7–10 m) that ignores walls, so an enemy reacts
  to footsteps through a ridge it cannot see over.
- **Memory**: losing sight starts a 3 s memory, then `INVESTIGATE` walks to the
  last known position for 2.5 s, then `IDLE`.

Asserted: seen in front / not seen behind; heard through no-LOS starts an
investigation that remembers the position; losing sight transitions to
investigate; investigating gives up after the timeout.

## 12. Distinct archetypes

Four roles with different health, speed, range, cooldown and behaviour:
`rusher`, `tank` (blocks 65% from the front), `sniper` (18 m reach, retreats
inside 6 m), `support` (heals 12 HP to allies within 8 m).

Asserted: four archetypes, distinct speeds and health, at least one ranged and
one healing; the sniper retreats when closed on; the support heals a wounded
ally in range and nobody when the list is empty.

## 13. Player damage model

100 HP, 0.8 s i-frames after a hit, knockback on hit, death at 0.

Asserted: first hit lands, second is blocked by i-frames, hits land again once
they expire, the player dies at zero.

## 14. Attack arc

Melee hits only what is in front (≈72° either side) within 3 m, and the hit
resolves mid-swing rather than on the keypress.

Asserted: in-front hits, behind misses, out-of-reach misses.

## 15. Stamina and traversal

| Action | Cost |
|---|---|
| Sprint | 12/s |
| Climb | 15/s |
| Glide | 8/s |
| Regen | 18/s after a 0.5 s pause |

Climbing requires a slope of **35° or more** (the same threshold that marks
cliffs in the world rules), gliding clamps the fall to **2.5 m/s**, and both
require stamina above zero.

Asserted: sprint drains, idle regenerates, gentle slopes are not climbable,
cliffs are, zero stamina blocks climbing, glide needs to be airborne and falling,
and glide clamps a 20 m/s fall to 2.5 m/s.

---

# Round 4: content, streaming, audio

## 16. Shrine trials

A shrine is `dormant → active → complete`. Walking inside the 9 m radius starts
the trial and spawns three enemies; each kill registers while active; the third
completes it and pays **+10 max stamina**, once.

Asserted: dormant shrines ignore a distant player and do not count kills;
activation is idempotent; one kill does not complete a three-kill trial.

## 17. Quest

`offered → active → done`. Walking within 8 m of the NPC accepts it, five kills
complete it, and the payout (**+20 max health**) can only be claimed once.

Asserted: cannot complete before accepting, accepts once, tracks partial
progress, completes at the target, pays out once.

## 18. Projectiles

The sniper fires a real projectile at 26 m/s instead of dealing instant damage.
At its 18 m reach that is 0.69 s of flight — enough to see it and step aside.

Asserted: launches toward the target, travels over time, hits a stationary
target, is dodged by a 4 m sidestep, and expires after 3 s instead of flying on.

## 19. Chunk streaming

`ChunkStreamer` keeps props within 190 m of the player as instances and drops the
rest, refreshing every 40 m of movement. The generator is untouched; only what
is drawn changes.

Asserted: nearby props are kept, distant ones dropped, moving changes the loaded
chunk set, and the selection is deterministic.

## 20. Audio and animation

- `tools/gen_audio.py` writes seven deterministic WAVs into `assets/audio/`.
- `Sfx` pools ten `AudioStreamPlayer`s and randomises pitch ±7% per shot.
- Animation is procedural: bob, windup lean, death tip-and-sink, growing
  telegraph ring.

Asserted: all seven files exist on disk and import as playable resources.

---

# Round 5: art and audio

## 21. Generated textures

`tools/gen_textures.py` writes eleven 256×256 PNGs using FFT-filtered noise,
which is periodic by construction, so every texture tiles without a seam. Props
choose a texture by kind; the terrain multiplies a neutral detail map under its
vertex colours so biome colour survives.

Asserted: every texture exists and imports, and one loads as a `Texture2D`.

## 22. Jointed rig with clips

`src/art/rig.gd` builds eight joints (hips, spine, head, two arms, two legs,
weapon) carrying seven meshes, and exposes six clips. The clip is chosen from
game state, never blended: brain `WINDUP` → `windup`, `ATTACK` → `attack`, moving
→ `walk`/`run`, dead → `death`.

Asserted: all eight joints exist, geometry is attached, the walk clip swings the
legs, the attack clip raises the arm above −0.3 rad and brings it back past
+0.3 rad, the windup raises both arms, and death tips the body past 0.2 rad.

## 23. Music that follows the fight

Three generated loops. `Music.decide_mode()` is a pure function so the rule is
testable: an active shrine wins, then any engaged enemy within 26 m, otherwise
exploration. Switching crossfades over 1.4 s; nothing is cut mid-bar.

Asserted: all three tracks exist, the manager loads them, each stream is set to
`LOOP_FORWARD` with a non-zero loop end, tracks run longer than 20 s, and the
mode rule returns explore / combat / shrine for the three cases.
