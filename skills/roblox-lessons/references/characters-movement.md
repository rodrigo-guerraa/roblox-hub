# Characters, movement and NPC lessons

From a creature-growth game with custom (non-avatar) player characters, server-owned NPC prey and fake players.

## Custom characters
- **Colliders:** make every visible part massless and non-colliding and let one invisible root box collide. Heads and tails then pass through walls, which reads far better than snagging on every prop.
- **A Humanoid on a bare root with no legs gets almost no traction** from Roblox's walking controller: about 14–20 studs/s² whatever the mass, friction or `HipHeight`, so characters take seconds to reach speed and slide 20+ studs after an about-face ("walking on ice"). Fix on the owning client: a flat-plane `LinearVelocity` on the root that drives velocity to `MoveDirection * WalkSpeed` (force ≈ mass × 130) while grounded, off in the air and during scripted moves. Result: 0.18 s to full speed, jump height unchanged.
  ```lua
  -- Heartbeat, local character only; grip.Enabled = grounded and not in a scripted move
  grip.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
  grip.PrimaryTangentAxis, grip.SecondaryTangentAxis = Vector3.xAxis, Vector3.zAxis
  grip.MaxForce = root.AssemblyMass * 130
  grip.PlaneVelocity = Vector2.new(move.X, move.Z) * humanoid.WalkSpeed
  ```
- **Flight:** a jump press clears `PlatformStand`, dropping the flyer. Hold the Humanoid in the `Physics` state instead and fly it with `LinearVelocity` + `AlignOrientation`.
- **Smooth turning:** `Humanoid.AutoRotate = false` plus an `AlignOrientation` on the root with a turn rate per state cut heading jumps about tenfold on NPCs.
- **Resizing a character at runtime** (growth): rebuild it with `Model:ScaleTo` and re-apply anything set on the old model (camera subject, nameplate settings, constraints). After a respawn or rebuild the camera keeps pointing at the destroyed model unless `CameraSubject` is set again.
- **Hide a player's own nameplate** with `BillboardGui.PlayerToHideFrom = player`, set when the character is built. On a big character the camera looks down on it and it sits in the HUD.
- A tiny root just above terrain reads every bump as a wall to a sweep test: size sweep boxes from the root and exclude walkable ground.
- **Stopping at walls: budget for the distance the body still travels.** A stop that assumed the character halts within a frame let it coast about 4 studs into the wall from a run (a grip like the one above brakes at ~130 studs/s²). Cut the walk one frame's travel plus a small margin before the wall, and remove the velocity still pointing into it. Studio's 15 fps in a background window hid it, because one frame's travel was the whole budget.
- **Test movement at a run.** Every walk test passed while most of what went wrong (coasting into walls, late body tilt on hills, feet in the air on steep faces) only showed at a sprint. Make the test driver able to run with stamina kept full.

## Moving a client-owned character from the server
- The owning client simulates its character, so a server push (knockback, pounce, dash) stutters or is overwritten. Send that client a remote with the move; it moves itself with a `LinearVelocity`. The client rejects absurd payloads (a 60+ stud throw), and the server checks afterwards with a grace time (+0.25 s) and a distance pad, snapping overshoots back. Server-owned NPCs are pushed directly.
- An honest leap arrives late on the server: add a landing grace or real hits are judged misses.
- **Dashes through walls:** pre-walk the path in ~3-stud samples that follow the ground; stop at ledges, deep drops, faces steeper than 45° and solids; when airborne, sweep along the jump arc.
- Position and speed are client-owned, so speed and teleport cheats are possible until the server checks them. The server always picks targets and damage.

## Remotes for continuous input
- Throttle toggles (run, auto-attack) but always send the **latest** wish after the throttle window, or a quick tap leaves the server in the wrong state.
- Cooldowns: each accepted action pushes the next allowed time a full cooldown on, with ~15% early tolerance for network jitter.
- Keep timers as character attributes in `workspace:GetServerTimeNow()` time so client and server read the same clock.

## NPCs
- **One loop for all NPCs** at ~4 Hz, server network owner, asleep when no player is within ~450 studs; clients animate them from replicated state within ~260 studs.
- **Straight legs plus stuck detection beat pathfinding** for open maps: check a whole leg is open, dry and not too steep before walking it; under 1.5 studs moved in 2.5 s → new goal; after three failures with no player near, teleport home. Count stuck events in a stats command and tune until they fall.
- **Unreachable targets:** a bot stood forever under food on a ledge. Drop any target not reached in ~14 s and blacklist it for a few minutes.
- **Priority starvation:** a fixed goal order ("food first") meant bots never hunted because food was always nearer. Compare distances across goal types and don't drop a goal already under way.
- **Swimmers without Terrain water:** keep them ordinary Humanoids on the bed and reset `HipHeight` a few times a second so the body rides mid-water; allow only legs that are water all the way.
- **Fake players are not `Player`s:** nothing keyed by `Player` sees them, and Roblox's player list and server browser show real accounts only. Hide the list with `StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)` and draw your own from a server-owned roster folder.
- **Size-gated tunnels:** invisible gates at head height in a collision group that only the root collides with; move characters already inside to a pass-through group so they can walk out.

## Damage
- **Send every hit through one server function, with the cap as its last step.** Bites, abilities, thrown things and each tick of a bleed all count. With caps written per matchup (player on player, NPC on player), the matchup nobody wrote one for let a top-level player kill a low-level fake player in one bite: apply multipliers first, then clamp to a share of the target's full health, then deal it. Protection (spawn shield, safe zone, team) belongs in the same function, so no path can forget it.

## Bodies that stream in late
- With streaming on, a tagged character can reach the client before its parts, or lose them and get them back. Wait for the parts while the model is still tagged and in the world, drop connections when it streams out, and set it up again when it returns.
