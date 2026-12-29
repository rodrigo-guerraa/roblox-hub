# world/ambient-life: a world that moves

## 1. What it does

**Player-facing:** wind in the grass, a flock of birds crossing the sky by day, falling leaves, blown sand and fireflies at night. A still map stops feeling like a screenshot.

**Technical:** one LocalScript draws everything round the client's own camera, sized by how far back the camera sits. Nothing is replicated, collides, answers queries or lives in the place file. The leaves and birds are a fixed pool of plain parts moved with one `BulkMoveTo` a frame; sand and fireflies are two emitters using textures that ship with Roblox, so there is no asset to upload. A phone draws half.

## 2. Depends on

- `systems/ui/kit`: `UIStyle.isPhone`. Nothing else.

## 3. Install

| File | Destination |
| --- | --- |
| `client/WorldLife.client.lua` | `src/client/` |
| `shared/WorldLifeConfig.lua` | `src/shared/` |
| `tests/WorldLifeConfig.spec.lua` | `tests/` |

- **DataTemplate fields:** none.
- **Config:** `AREAS` says how much of each (0 to 1) is in the air per area, and `areaAt(position)` says which area a place is in; replace it with your own zone lookup. `WIND`, `LEAVES`, `SAND_RATE`, `FIREFLY_RATE`, `FLOCK` and `PHONE` are the amounts. `SUNRISE` and `SUNSET` are read against `Lighting.ClockTime`.
- It sets `Workspace.GlobalWind` on the client. Remove that line if your game drives the wind itself.
- A fast-paced or indoor area wants `nil` or low numbers: movement in the corner of the eye competes with enemies and pickups.

## 4. Remotes

None.

## 5. Verify in Studio (MCP)

1. Play on a Baseplate at `ClockTime` 14 with some grass Terrain: `Workspace.WorldLife` exists on the client, leaves fall, a flock crosses within about half a minute.
2. Set `Lighting.ClockTime` to 0: fireflies appear within a few seconds and no new flock starts.
3. Return `"Desert"` from `areaAt`: sand, no leaves.
4. Compare the frame rate with the script disabled.
5. `WorldLifeConfig.spec` passes.

**Verified on 2026-12-29** in Studio (a local place with every system, solo Play): the flock by day, fireflies at night, and sand with `areaAt` returning `"Desert"`. Three on-and-off comparisons gave the same frame rate within the noise (39 to 50 fps with it, 36 to 54 without, on a busy PC). The spec passes. On grass Terrain the blades bent with the wind and the leaves fell and drifted. Leaves only fall where there is Terrain below: over a map of plain parts there are none. **Not verified:** a real phone.

## 6. Origin

One of my games' maps, where it cost nothing measurable on a PC (60 fps with and without, 0 to 4 more draw calls); it has not been measured on a real phone. Changed: areas and day hours come from this config instead of the game's map.
