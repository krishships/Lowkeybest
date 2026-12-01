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
