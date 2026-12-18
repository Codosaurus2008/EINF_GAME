# Sunward - visual overhaul, performance and physics audit

Started 2026-12-07. Backup of the code before the overhaul: `versions/pre_overhaul_2026-12-07/`.

Legend: `[ ]` not started · `[~]` in progress (code written, not tested in the game) · `[x]` implemented and tested · `[!]` blocked / needs attention

## Progress (24 areas)

1. [~] Full project architecture audit
2. [!] Baseline performance measurements - benchmark written (`battle_perf`), not run yet (needs a run in Godot)
3. [ ] Texture compression and memory optimization (few textures: 4.1 MB art, almost everything is procedural)
4. [ ] Mesh optimization and LOD
5. [~] Rendering and lighting optimization (battle: one 3D world instead of ~30 sprite viewports)
6. [~] Particle and object-pooling optimization (BattleFX: everything pooled)
7. [ ] Creature anatomy improvements
8. [~] Advanced costume and equipment designs (CreatureGear: harness, pauldrons, belt)
9. [ ] Improved materials and colour differentiation
10. [ ] Elemental and hybrid creature identities (partly: weapon element = 2nd element, glow = 3rd)
11. [~] Creature walking animations (step rate matched to ground speed in battles)
12. [~] Creature idle and turning animations (smooth turning, heavier = slower)
13. [~] Creature combat animations (wind-up, charge glow, recoil, melee swing)
14. [~] Sophisticated creature weapons (16 designs: 8 elements x ranged / melee)
15. [~] Weapon handling and projectile animations (aiming mount, shots from the muzzle)
16. [~] Elemental combat effects (per-element projectiles, trails, impacts)
17. [~] Explosion and impact effects
18. [~] Autochess battlefield presentation
19. [ ] Physics and collision audit
20. [ ] Visual and physical object consistency
21. [ ] Planetary-system regression testing
22. [ ] Screenshot-based visual inspection
23. [ ] Performance benchmarking after optimization
24. [ ] Final regression testing

Overall progress: 0/24 completed (0%) - 14 in progress, 1 blocked

## Findings

| # | Area | Finding | Kind | Severity | Status |
|---|------|---------|------|----------|--------|
| F1 | Battle rendering | Creatures drawn as pictures: every creature has its own SubViewport + own world, lights, 4x MSAA, up to 640 px; ~30 at once | confirmed | high (perf + look) | replaced by BattleActors (3D models in the battle world), old path kept behind `BattleScreen.use_3d` |
| F2 | Battle animation | Only 8 pictures re-rendered per frame -> with ~30 creatures each animates at ~1/4 of the frame rate (choppy) | confirmed | high | fixed by F1 (every model animates every frame) |
| F3 | Battle timing | BattleSim applies damage when the attack starts; the projectile is drawn afterwards -> numbers / bars / deaths before the hit | confirmed | medium | presentation timeline: wind-up -> fire at HIT_T -> flight -> damage shown on impact (rules untouched) |
| F4 | Battle effects | All effects 2D lines / circles over the 3D view, same look for every element | confirmed | medium | BattleFX: pooled 3D effects per element |
| F5 | Battle ground contact | Pictures placed by screen position; feet only approximately on the tiles | confirmed | low | fixed by F1 (models stand on y = 0, IK feet) |
| F6 | Creatures | No equipment / weapons; bodies mostly one colour, lumpy | confirmed | high (look) | CreatureGear added; materials / anatomy still to do |
| F7 | Exploration perf | Aquora ~34 FPS (29.6 ms) on Iris Xe in flight (screenshot 2026-12-02) | confirmed | high | not investigated yet |
| F8 | Battle floor | Floor used a side zone's colours (Aquora white) | confirmed | low | fixed 2026-12-02 (main terrain colours) |
| F10 | Water | Sea looked like a mirror: small ripples were soft sines that faded out at 18-90 m and barely tilted the surface; the mirrored sky was a smooth gradient, so no distortion could show | confirmed | high (look) | steep, warped ripple layers (13 cm, 42 cm) faded by pixel size, steeper distance wavelets, clouds in the reflection, glitter roughness by local roughness |
| F11 | Rivers / lakes | Soft noise normals, roughness 0.03: lakes a mirror | confirmed | medium | two steep ripple layers, roughness 0.05-0.21 by ripple energy |
| F12 | Water shape | Real geometry only from Gerstner trains whose small ones are tiny in calm weather (1.1 m wave ~1.3 cm high, 1 : 80); everything smaller was normals only, no height, no darker troughs -> flat sheet | confirmed | high (look) | steep geometric chop 0.55-2.2 m (~1 : 12, pointed crests) on a 4x denser near patch, same chop in the lighting further out, troughs shaded / crests lit; wind direction from the weather |
| F9 | Outlines | Every creature part has an outline pass (next_pass) -> 2 draw calls per part | suspected cost | medium | to measure |

## Combat rules preserved

BattleSim only got extra identifying fields on its events (`src`, `tgt`, `idx`, `indirect`, `a`, `b`). No numbers, probabilities, prices, rewards or rules were changed. The round result waits up to 1.5 s for the last blows to land (presentation only).

## Tests

- Static check of all changed scripts (own checker): no new errors.
- In-game: none yet.

## Next

1. Run `battle_perf` (old `2d` vs new `3d`, same armies, 3 fights each) + exploration perf -> baseline and first comparison, close-up screenshots of the equipment.
2. Fix what the run shows, then creature materials / anatomy, exploration performance.

## Water (2026-12-07)

- [~] Fine steep ripples, broken reflections, varied highlights (sea + rivers / lakes). Wave physics, buoyancy, swimming, floods and tsunamis untouched (only the shader's small-scale normals and its lighting changed). Not tested in the game yet.

## 2026-12-09 - water calm + smoothness pass
- Water: brightness no longer follows the fine ripples (lighting, fresnel and sky reflection from the calm swell normal); sun = small, soft, slowly twinkling glitter (sin-free hash, fixed spot); Aquora deep sea a deeper blue. Tsunami / wave code untouched.
- Profiler (scripts/explore/prof.gd): every frame > 60 ms logs the slowest systems as a HITCH line in godot.log.
- Causes found and fixed: automatic screenshots in normal play (4 x ~500 ms), animal builds 20-45 ms (now built once per species and copied, ~8-12 ms; every species pre-built while loading), flood grid re-bake 2.6 ms/frame + a big loop when it moved, sky planet pictures 4 ms/frame, resolution scaler changing every few seconds.
- Steady frame pacing: locks to an even 30 fps when 60 can't be held, tries 60 every 30 s. Shader warm-up behind the loading screen.
- Test `smooth` (aquora, 30 s boosted flight): before 0.5-4.5 s freezes; after 0 frames over 60 ms, 99 % of frames under 34 ms. Walking at the shore is GPU-bound (~26-30 fps).

## 2026-12-09 - new gameplay features (implemented, test run "features" written, not yet run - PC was locked)
- Catch traits (scripts/catch_traits.gd): storm, rain, snow, night, dusk, deep water, mountain, giant animal -> Storm-born (+15% attack speed), Rain-soaked (+12% health), Frost-hardened (-8% damage), Night-caught (10% dodge), Twilight (+10% attack), Deep-sea (+15% health), Highlander (+1 range), Giant-blood (+8% health/attack). Shown when you pick an animal up; stored in the lab as "species@trait"; creatures keep up to 3; hybrids inherit.
- Team bonuses (scripts/battle_field.gd): 2 / 4 creatures of one element on the board -> Scrap crew, Ice wall, Spore cloud, Tide, Pack hunt, Forge line, Overcharge, Focus. Left panel in the battle.
- Battlefield: every combat rolls the planet's weather (storm, rain, snow, heat, dust, fog, clear) and day / dusk / night; elements stronger or weaker for both sides, Umbra +8% at night. Forecast in the left panel; light, sky, fog and rain / snow / embers on the 3D field.
- Field guide (scripts/field_guide.gd): a page per species, map button and L on the planet. Discover half of a planet's animals incl. its 3 recipe animals -> legend recipe: always fuses, named legend creature (+20% health and attack).
- Sun finale: the burning ground (-1.2% health a second without Sun / Solara), the Umbra Overlord in the last combat (shield + solar flares at 2/3, rage at 1/3), a closing text.
- First-time guides: small boxes once per player on the map, ship, battle (+ Sun), planet (hides by itself), genmod lab, hybreeding, field guide.
