# Performance lessons

Measured in one crowded solo Play in Studio (a hundred creatures, about 140 drawn pickups). Treat each figure as ±15%: samples are 1 ms wide and no two scenes are the same.

## Measure first
- **Script cost, per script:** `ScriptProfilerService:ClientStart(player, 1000)` on the client or `ServerStart(1000)` on the server for 15 s at the busiest spot, then `ClientStop` / `ServerStop` and `ClientRequestData` / `ServerRequestData`; `OnNewData` delivers JSON. Add up `TotalDuration` (µs) of the entries with a `Name` and no `Source` (one per script) and divide by the seconds: milliseconds of script per second of play.
- **Compare per item, not only in total.** The second run had fewer pickups on screen, so the total fell 50% while each one had only become 27% cheaper.
- **Check the frame rate you measured at.** Studio in the background caps the client at 15 fps, so anything done per frame costs about four times as much at 60. The server still runs at 60 Hz.
- `SceneAnalysisService` (client) counts triangles and finds unparented instances (leaks). Memory figures in Studio mean little: client, server and Studio share one process.
- None of this says how a phone's GPU copes, or a full server. Those need a real device and real players.

## What cost the most, and the fix
- **Don't walk a CollectionService tag every frame to find a few members.** One server script did, reading attributes on every creature to find four bots, and was the most expensive thing in the game. Keep a set updated from `GetInstanceAddedSignal` / `GetInstanceRemovedSignal`. For "what is near me", keep a grid. The same goes for listing and sorting a model's children: do it once and again when one goes.
- **Animate by distance.** A creature over 150 studs away can be posed every other frame, and one more than 20 studs behind the camera every fourth. Never freeze it (its shadow still moves), and let the next pose use all the time that was skipped. The player's own character stays at every frame. The gain grows with the crowd that is far or behind.
- **Same for idle pickups**, when the bob is worked out from the clock: moved every fourth frame it is only seen less often, never slower. Spread them over the frames by id (`systems/world/pickups` does this).
- Read attributes once per loop, not once per creature in it: seven reads per gate for each of a hundred creatures took 4.6 ms/s, once per gate 0.7.
- **The first raycast to touch a patch of Terrain is slow** (133 µs against 7 afterwards, measured in Edit). A search over the whole map at server start pays that once, whoever asks first: spread it over frames.
- Shadows off on small props (under 4 studs) is safe but gains little; the tall casters are the cost, and turning those off shows.

## Streaming
- **A smaller `StreamingTargetRadius` drops far Terrain, not only parts.** At 768 a rim of cliffs 1,350 studs away vanished and the horizon was flat sea; at 1,024 it stayed.
- **Hiding far parts in Edit does not show this.** Check it in Play, standing still long enough for the world to load, looking across the longest view.
- Changing the radius during Play does not stream anything again: each value needs its own Play.
