# world/pickups — grid-backed world pickups with magnet pull

## 1. What it does

**Player-facing:** glowing world pickups float across the map, lean toward nearby players like Minecraft XP, zip straight into fast-moving characters without lagging behind, and pop with rising pitch on streaks.

**Technical:**
- **Server-authoritative plain-data registry** (`PickupService.server.lua`): stores every pickup in a 32-stud 2D spatial grid (`PickupGrid`) with zero server-side `Part`s.
- **Swept per-Heartbeat collection:** checks every living character's swept path from its previous frame position (`PickupGrid.nearSegment`, `PickupConfig.inSegment`, capped at `PICKUP.maxStep`), enforces a token-bucket rate limit (`PickupConfig.LIMIT`), carries fractional point remainders (`PickupConfig.whole`), and notifies game hooks via `shared.PickupAPI.OnCollect`.
- **Compact binary replication:** 9-byte packed snapshots and diffs (`PickupConfig.pack` / `packIds`) over one `RemoteEvent`.
- **Pooled client renderer & magnet pull** (`Pickups.client.lua`): spawns anchored Neon parts from a pool only within `DRAW.radius`, moves them in one `BulkMoveTo` per frame, pulls nearby pickups into the character faster than its travel speed (`PickupConfig.MAGNET`), and zips confirmed pickups into the body.

## 2. Depends on

- `core/remotes` (`Remotes.event`)
- Optional: `ui/kit` (`SoundFX` for the `"pop"` sound and `Effects.Burst` for lit kinds; works cleanly without it).

## 3. Install

| File | Destination |
| --- | --- |
| `shared/PickupGrid.lua` | `src/shared/PickupGrid.lua` |
| `shared/PickupConfig.lua` | `src/shared/PickupConfig.lua` |
| `server/PickupService.server.lua` | `src/server/PickupService.server.lua` |
| `client/Pickups.client.lua` | `src/client/Pickups.client.lua` |
| `tests/PickupGrid.spec.lua` | `tests/PickupGrid.spec.lua` |
| `tests/PickupConfig.spec.lua` | `tests/PickupConfig.spec.lua` |

- **Saved fields:** none.
- **Config:** edit `PickupConfig.lua` for your kinds (`KINDS`), pickup/magnet radii (`PICKUP`, `MAGNET`), rate limit (`LIMIT`), and optional character reach attribute (`REACH_ATTRIBUTE`, default `"PickupReach"`).
- **Hook up rewards** on the server from any script:
  ```lua
  repeat task.wait() until shared.PickupAPI
  shared.PickupAPI.OnCollect(function(player, items, points)
      if points > 0 and shared.EconomyAPI then
          shared.EconomyAPI.Grant(player, points, "WorldPickup")
      end
  end)
  ```
  Spawn items with `shared.PickupAPI.Add(position, kindId, value?, lifetime?)`.

## 4. Remotes

- `WorldPickups` (`ReplicatedStorage.RemoteEvents.WorldPickups`):
  - Server → Client: `"Snapshot"`, `"Diff"`, `"Got"` (binary buffers).
  - Client → Server: empty snapshot request only (rate-limited to once every 2 s; all arguments ignored).

## 5. Verify in Studio (MCP)

1. In Edit, set `ReplicatedStorage.Tests:SetAttribute("RunTests", true)`, start Play (`start_stop_play`), and read `get_console_output`. Expect `PickupGrid` and `PickupConfig` specs to report 0 failures, then reset `RunTests` to `false`.
2. In Play (Server, via a temporary `Script` calling `shared.PickupAPI.Add`), spawn an item `7` studs ahead of the player (`> pickupRadius`, `< magnetRadius`). Confirm on Client that its `Part` in `Workspace.WorldPickups` leans toward the player without collecting.
3. Move into `pickupRadius` (`<= 4` studs) and across a second item in a single `25`-stud `PivotTo` step (`<= maxStep`). Confirm `OnCollect` fires once per item and parts return to the pool.
4. From Client, fire `ReplicatedStorage.RemoteEvents.WorldPickups` with `"Got"`, `"Grant"`, `NaN`, and tables. Confirm nothing errors and `OnCollect` never fires.

**Verified on 2026-12-01** in the hub sandbox (Baseplate, Rojo 34873, every system installed): 1. `PickupGrid` and `PickupConfig` specs pass (155 in all). 2. An item spawned 7 studs ahead leaned 1.23 studs toward the player and was not collected. 3. One 25-stud `PivotTo` through it and a second item 12 studs further collected both (two `OnCollect` calls, two items, `Count()` 0) and the client's parts went back to the pool. 4. `"Got"`, `"Grant"`, NaN, tables and a buffer fired at `WorldPickups` raised no error and never reached `OnCollect`. **Not exercised:** many pickups at once (frame time), two players, the `PickupReach` attribute.

## 6. Origin

Extracted from the reference creature-growth game (`src/shared/OrbGrid.lua`, `src/shared/OrbConfig.lua`, `src/server/Orbs.server.lua`, `src/client/Orbs.client.lua`, and their specs). Changes for the hub:
- Removed creature/map/area/quest/bot/onboarding couplings (`xp` became generic `value`, `Orbs` became `WorldPickups`, `Reach` became `PickupConfig.REACH_ATTRIBUTE`).
- Added `shared.PickupAPI.Add` / `Remove` / `Clear` / `Count` / `List` / `OnCollect` so any game can place pickups and route payouts.
- Made `ui/kit` (`SoundFX` and `Effects`) optional on the client.
