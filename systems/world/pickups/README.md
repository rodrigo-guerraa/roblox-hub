# world/pickups — grid-backed world pickups with magnet pull

## 1. What it does

**Player-facing:** glowing world pickups float across the map, lean toward nearby players like Minecraft XP, zip straight into fast-moving characters without lagging behind, and pop with rising pitch on streaks.

**Technical:**
- **Server-authoritative plain-data registry** (`PickupService.server.lua`): stores every pickup in a 32-stud 2D spatial grid (`PickupGrid`) with zero server-side `Part`s.
- **Swept per-Heartbeat collection:** checks every living character's swept path from its previous frame position (`PickupGrid.nearSegment`, `PickupConfig.inSegment`, capped at `PICKUP.maxStep`), enforces a token-bucket rate limit (`PickupConfig.LIMIT`), carries fractional point remainders (`PickupConfig.whole`), and notifies game hooks via `shared.PickupAPI.OnCollect`.
- **Compact binary replication:** 9-byte packed snapshots and diffs (`PickupConfig.pack` / `packIds`) over one `RemoteEvent`.
- **Fields that keep themselves stocked** (`PickupAPI.AddField`): a stock laid in groups (a loose cluster, a short trail or one alone) on open, level, dry ground with room above it, kinds dealt in the rows' `share`s (`PickupPlacement.deck`), starts made likelier where a `weight(x, z)` hook says, and every taken item back after `RESPAWN.min` to `max` seconds, as the kind it was, `RESPAWN.near` studs from where it lay. Pure rules in `PickupPlacement` with a spec; the server only checks spots against the world (one ray and one overlap query each).
- **Pooled client renderer & magnet pull** (`Pickups.client.lua`): spawns anchored Neon parts from a pool only within `DRAW.radius`, moves them in one `BulkMoveTo` per frame, pulls nearby pickups into the character faster than its travel speed (`PickupConfig.MAGNET`), and zips confirmed pickups into the body. An item at rest further than `IDLE.near` studs from the camera, or behind it, is moved only every `IDLE.every`th frame: its bob comes from the clock, so it only updates less often. Items being pulled always move every frame.

## 2. Depends on

- `core/remotes` (`Remotes.event`)
- Optional: `ui/kit` (`SoundFX` for the `"pop"` sound and `Effects.Burst` for lit kinds; works cleanly without it).

## 3. Install

| File | Destination |
| --- | --- |
| `shared/PickupGrid.lua` | `src/shared/PickupGrid.lua` |
| `shared/PickupConfig.lua` | `src/shared/PickupConfig.lua` |
| `shared/PickupPlacement.lua` | `src/shared/PickupPlacement.lua` |
| `server/PickupService.server.lua` | `src/server/PickupService.server.lua` |
| `client/Pickups.client.lua` | `src/client/Pickups.client.lua` |
| `tests/PickupGrid.spec.lua` | `tests/PickupGrid.spec.lua` |
| `tests/PickupConfig.spec.lua` | `tests/PickupConfig.spec.lua` |
| `tests/PickupPlacement.spec.lua` | `tests/PickupPlacement.spec.lua` |

- **Saved fields:** none.
- **Config:** edit `PickupConfig.lua` for your kinds (`KINDS`), pickup/magnet radii (`PICKUP`, `MAGNET`), rate limit (`LIMIT`), field placement (`PLACE`: ground ray, slope, room, spacing, group shapes), respawn (`RESPAWN`) and how rarely far items move (`IDLE`; `every = 1` turns that off), and optional character reach attribute (`REACH_ATTRIBUTE`, default `"PickupReach"`).
- **Hook up rewards** on the server from any script:
  ```lua
  repeat task.wait() until shared.PickupAPI
  shared.PickupAPI.OnCollect(function(player, items, points)
      if points > 0 and shared.EconomyAPI then
          shared.EconomyAPI.Grant(player, points, "WorldPickup")
      end
  end)
  ```
  Spawn items with `shared.PickupAPI.Add(position, kindId, value?, lifetime?)`, or lay a field that keeps itself stocked:
  ```lua
  local field = shared.PickupAPI.AddField({
      center = Vector3.new(0, 0, 0), -- the ground is looked for from PLACE.castHeight above this Y
      radius = 120,
      stock = 80,
      weight = function(x, z) return if math.abs(x) < 20 then 3 else 1 end, -- optional: likelier along a path
      maxWeight = 3, -- the largest value `weight` returns
      valueScale = 1, -- optional: multiplies every item's value (a later zone pays more)
  })
  ```
  `RemoveField(id)` takes a field and its items away for good, `FillFields()` tops every field up now (after `Clear`), `FieldCounts()` gives each field's `stock`, `count` and `waiting`. Items taken by `Remove` do not come back; collected ones do.

## 4. Remotes

- `WorldPickups` (`ReplicatedStorage.RemoteEvents.WorldPickups`):
  - Server → Client: `"Snapshot"`, `"Diff"`, `"Got"` (binary buffers).
  - Client → Server: empty snapshot request only (rate-limited to once every 2 s; all arguments ignored).

## 5. Verify in Studio (MCP)

1. In Edit, set `ReplicatedStorage.Tests:SetAttribute("RunTests", true)`, start Play (`start_stop_play`), and read `get_console_output`. Expect `PickupGrid` and `PickupConfig` specs to report 0 failures, then reset `RunTests` to `false`.
2. In Play (Server, via a temporary `Script` calling `shared.PickupAPI.Add`), spawn an item `7` studs ahead of the player (`> pickupRadius`, `< magnetRadius`). Confirm on Client that its `Part` in `Workspace.WorldPickups` leans toward the player without collecting.
3. Move into `pickupRadius` (`<= 4` studs) and across a second item in a single `25`-stud `PivotTo` step (`<= maxStep`). Confirm `OnCollect` fires once per item and parts return to the pool.
4. From Client, fire `ReplicatedStorage.RemoteEvents.WorldPickups` with `"Got"`, `"Grant"`, `NaN`, and tables. Confirm nothing errors and `OnCollect` never fires.
5. Fields (temporary server `Script`): add an anchored box and a steep `WedgePart` on the Baseplate, then `AddField` round them. Check every item lies `PLACE.hover + size / 2` above the ground, none on the box or the wedge, none outside the radius, none closer than `PLACE.apart`, kinds in their shares; a field with a one-sided `weight` puts most items on that side. Set `RESPAWN.min, max = 1, 2` in the running config, `PivotTo` the character onto three items, and check `FieldCounts` goes to `waiting 3` and back to full, the new items `RESPAWN.near` studs from the taken ones. Fire `"AddField"`, `"FillFields"` and `"RemoveField"` at the remote: nothing changes.

**Verified on 2026-12-01** in the hub sandbox (Baseplate, Rojo 34873, every system installed): 1. `PickupGrid` and `PickupConfig` specs pass (155 in all). 2. An item spawned 7 studs ahead leaned 1.23 studs toward the player and was not collected. 3. One 25-stud `PivotTo` through it and a second item 12 studs further collected both (two `OnCollect` calls, two items, `Count()` 0) and the client's parts went back to the pool. 4. `"Got"`, `"Grant"`, NaN, tables and a buffer fired at `WorldPickups` raised no error and never reached `OnCollect`. **Not exercised:** many pickups at once (frame time), two players, the `PickupReach` attribute.

**Fields verified on 2026-12-04** in the same sandbox: 5. specs pass (163 in all, `PickupPlacement` included). Two fields laid 60 and 80 items in 0.03 s; kinds 36/16/6/2 and 48/22/8/2 (shares 0.6/0.27/0.1/0.03); every item at the right height, none on the box or the 45-degree wedge, none outside its radius, closest pair 3.02 studs apart; with `weight` 4 on one half and 1 on the other, 62 of 80 lay on the heavy half. Three items taken by `PivotTo` paid 3 points through `OnCollect`, the field read 57 with 3 waiting, and 3.5 s later 60 with 0 waiting, the new items 20.6, 22.1 and 28.5 studs from the taken spots. Forged `"AddField"`, `"FillFields"`, `"RemoveField"`, NaN, a table and a 5,000-character string changed nothing. **Not exercised:** Terrain ground and Terrain water (only a Baseplate), a respawn with no room near the taken spot (the fallback to anywhere in the field), `RemoveField` and `valueScale`, a large field's fill time on a real map.

## 6. Origin

Extracted from a game I shipped (`src/shared/OrbGrid.lua`, `src/shared/OrbConfig.lua`, `src/server/Orbs.server.lua`, `src/client/Orbs.client.lua`, and their specs). Changes for the hub:
- Removed creature/map/area/quest/bot/onboarding couplings (`xp` became generic `value`, `Orbs` became `WorldPickups`, `Reach` became `PickupConfig.REACH_ATTRIBUTE`).
- Added `shared.PickupAPI.Add` / `Remove` / `Clear` / `Count` / `List` / `OnCollect` so any game can place pickups and route payouts.
- Made `ui/kit` (`SoundFX` and `Effects`) optional on the client.
- Far items move less often (2026-12-22): in the source game, one solo Studio Play measured the client's pickup script at about 27% less time per item drawn (±15%, three parts an item there, one here).
- Fields (2026-12-04): the weighted group placement and the respawn near the taken spot, made generic. The source game's map areas, lanes, clearings and pockets became one `weight(x, z)` hook and a circle per field; its terrain checks (spires, food markers, a height cap) became one ray, a slope limit and one overlap query; its area level factor became `valueScale`.

**The `IDLE` rule in Studio (2026-12-29):** over 120 frames, 11 near items moved 119 times each and 49 far or unseen ones 30 times each.
