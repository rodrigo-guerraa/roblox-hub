# World-building lessons

From a hand-dressed open island (Terrain land, store-model props, part water) built entirely by re-runnable Edit-time tools.

## The builder
- Build the land from one height function `sample(x, z)` with a fixed seed, one seed per area, so changing one area leaves the others alone. Run it in Edit inside `task.spawn` and poll a Workspace attribute for progress (long `execute_luau` calls time out).
- Builders that wipe Terrain must never run twice at once. Terrain, gates and placed props are place-file content: the maintainer saves the place after every rebuild.
- **After a rebuild in Edit, Studio's viewport can keep drawing the old Terrain** (or square holes in water) while raycasts and physics already see the new one. Trust raycasts; the picture clears after one Play.
- Run builder tools from a clone (`require(tool:Clone())`): a plain `require` from the plugin context reuses the first version loaded.

## Terrain
- **Rock spires, buttes and domes belong in the height function as Terrain**, in the area's rock material, at seeded spots clear of lanes, gates and spawns. Store cliff models stood on end look thin or hollow from behind; use models only to dress each crag's foot. Limit: 4-stud voxels can't make ledges or overhangs.
- **Smooth Terrain slopes are always climbable.** A rock wall with gates is the easy route, not a barrier: any edge that must hold needs an invisible wall.
- `Terrain.GrassLength` defaults to 0.7, tall enough to hide small creatures and pickups; 0.25 kept them visible.
- Grass blades poke through thin parts laid over grass Terrain (see `assets-visuals.md`).

## Water
- **Make water from parts, never Terrain water**, when characters aren't avatars: Terrain water forces every Humanoid into the swim state. Carve the land below a fixed `WATER_Y`, lay flat see-through parts at that height, and add invisible tagged `WaterZone` boxes. One shared `inWater(point)` box test serves server and client.
- Part water is shallow (Terrain smooths to 4-stud voxels), so a big character stands out of it. Do "submerged" as a client-side fade (`LocalTransparencyModifier`) and keep the hidden state on the server; an exploiter can still see through it.
- A flat sea part shows a square edge far out; hide it with atmosphere, or ring the island with a wall a short way off the shore so players never get near the edge.

## Props
- **One invisible collider per model.** Turn `CanCollide`, `CanQuery` and `CanTouch` off on every mesh part and add one primitive: a trunk cylinder (~7–12% of the model's width) for trees, a box at ~70% width × 90% height for rocks. Arches keep their mesh collision so the opening stays open; plants and bones collide with nothing, small plants cast no shadow.
- **A model's bounding box lies about its base.** Boxes start below the mesh, crowns overhang the trunk, roots reach lower than the trunk. Probe each model once with rays for its real underside and trunk position; stand trees on the lowest of several ground samples round the trunk and sink them a little; lean rocks with the slope and sink them 12–30%.
- **Placement rules that held up:** raycast several points of the footprint, refuse steep spots, keep a registry of placed props with a radius each so nothing overlaps, place in groups and undo any group left with one member, keep lanes, clearings, gates, spawns and any menu-camera orbit clear.
- **Free-standing or backed:** tag every model. "Backed" (thin on one axis, open or hollow on one side, made to hang) is never placed in the open; check a line-up from the front and from behind.
- **Write an audit tool and treat 0 problems as done.** It checked backed models in the open, air under trunks, floating props, lone set-dressing, props on lanes/gates/spawns, overlapping colliders and scripts in the map. It can't judge looks, unlisted one-sided models or clipping crowns: those still need a screenshot walk.
- Keep model templates in ServerStorage and clone what's placed: imported models sitting in Workspace fell over and pushed ~47k instances to every client.

## Many small objects (pickups)
- Keep hundreds of pickups as data, not instances: the server holds them in a grid (~32-stud cells), sends one snapshot (a few bytes each) and then diffs on one remote, and the client can re-request the snapshot. Measured: 660 pickups cost the server ~0.07 ms/s.
- The client draws only those within ~260 studs from a pool of anchored parts with `CanCollide`, `CanTouch`, `CanQuery` and `CastShadow` off, and bobs them all with one `workspace:BulkMoveTo` per frame (~0.5 ms render CPU).
- A 10 Hz radius check misses pickups for fast characters: sweep each character's path since the last Heartbeat, capped per step.
- Glow cheaply with `Bloom` + `Neon`; save `PointLight`s for rare items.

## Sky and lighting
- Create `Sky`, `Atmosphere`, `Clouds` and a `ColorCorrectionEffect` from a server script at start (find or create), and blend day/dusk/night presets by `ClockTime` every second. Then a fresh place, Edit and live all look the same and nothing jumps.
- The engine darkens the skybox sharply between about 17:30 and 18:00; plan dusk presets around it. Keep nights readable on phones (brightness ~2, a blue ambient).
- Some foliage models render near-black in full sun; use them only under a canopy.
