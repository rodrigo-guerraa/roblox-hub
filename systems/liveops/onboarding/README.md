# liveops/onboarding: first steps for a new player

| Desktop | Phone |
| --- | --- |
| ![The first step on a desktop](../../../docs/images/onboarding-desktop.jpg) | ![The first step on a phone, with touch wording](../../../docs/images/onboarding-phone.jpg) |

## 1. What it does

**Player-facing:** a brand-new player is in the world at once and is led through the core loop one short objective at a time. A white pill with a black outline and the kit's checker at the top centre shows the step ("Move with WASD", "Move with the stick" on touch), `STEP 1/4`, a thin progress bar, the count and the reward. A gold beam and a bobbing arrow point at what the step is about, or the HUD tile to press grows and shrinks (the template's tiles are bare icons, so the pulse is a scale on the icon). A finished step ticks green, pops, plays a sound and pays a few coins; the last one plays a banner. **SKIP** needs two presses within 3 s ("SURE?") and ends the chain for good, paying nothing. Nothing is ever locked.

**Technical:**
- **Pure rules** (`OnboardingChain`, spec'd): order, skip-ahead (anything done early counts towards every step still ahead, so steps done out of order are paid, in order, the moment their turn comes), the returning-player check, attribute steps that follow a value both ways, `view` for the strip.
- **Only new players.** The first time a save is seen it is checked once: a save with any of `RETURNING_FIELDS` set (default `totalEarned > 0`) is marked done and never sees the chain. A new player who leaves mid-chain comes back to the same step.
- **Counted on the server**, never on a client's word: `OnboardingAPI.Track(player, event, kind?, amount?)` from your game code, plus two built-in sources: the server's own watch of character movement (`Move`, studs walked, teleports over `MOVE_JUMP` ignored) and of each step's `attribute`.
- **Pays once:** `settle` moves the saved step on before `EconomyAPI.Grant` is called.
- **Roblox's onboarding funnel:** `AnalyticsService:LogOnboardingFunnelStepEvent` (in `pcall`): step 1 `Joined` when a new player's save is first seen, then one per step with the step id as its name. **The numbers are fixed (`funnel` on each row): add new steps with new numbers, never renumber.** No custom fields, nothing personal.
- While the chain runs, `quests` and `offer-prompts` hold back (they ask `OnboardingAPI.Active`), and the quest panel stays hidden: one objective at a time.

## 2. Depends on

- `systems/core`: remotes, data, economy (`Grant`).
- `systems/ui/kit`: `UIStyle` (`topLane`, `topLaneY`), `UIManager` (`isOpen`, `panelsChanged`), `Effects`, `SoundFX`, `Notice`, `Gamepad` (the `gamepad` wording; on a TV the strip is drawn half as big again).
- Optional: `liveops/quests` (re-deals quick quests when the chain ends), `monetization/offer-prompts` (no prompt while it runs), `world/pickups` (the example `collect` step points at its parts).

## 3. Install

| File | Destination |
| --- | --- |
| `server/OnboardingService.server.lua` | `src/server/` |
| `client/OnboardingGuide.client.lua` | `src/client/` |
| `shared/OnboardingConfig.lua` | `src/shared/` |
| `shared/OnboardingChain.lua` | `src/shared/` |
| `tests/OnboardingChain.spec.lua` | `tests/` |

**DataTemplate:** add `onboarding = { step = 0, done = false, seen = false }`. It is additive: no `DATA_VERSION` bump.

**Config (`OnboardingConfig.lua`):** replace the four example `STEPS` with your game's first minute.

| Step field | Meaning |
| --- | --- |
| `id`, `text`, `touch?`, `gamepad?` | Saved progress is by position, the id names the funnel step; `touch` replaces `text` with touch controls; `gamepad` replaces it while a gamepad is in use, with `{action}` naming the mapped button (`"Move with {move}"` reads "Move with the left stick"; the kit's `Gamepad.format`) |
| `events` / `kinds?` | Events from `Track` that count (`"Move"` and `"Opened"` are built in); `kinds` limits them (`"Opened"` + `{ "Codes" }` = the Codes window opened) |
| `attribute` | A numeric Player attribute the step follows instead (a level) |
| `goal`, `count`, `reward`, `funnel` | Amount needed, show `have/goal`, currency paid (0 = none), funnel number |
| `tag` / `folder` / `tile` | Pointer: nearest part or model with a CollectionService tag, nearest part directly in `workspace[folder]`, or the HUD tile (`UIStyle.hudButton` label) to pulse |

| Key | Default | Meaning |
| --- | --- | --- |
| `RETURNING_FIELDS` | `{ "totalEarned" }` | Save fields that mark a returning player |
| `MOVE_JUMP` | `12` | Studs in one check taken for a teleport |
| `HIDE_ATTRIBUTES` | `{}` | Player attributes that hide the strip (a menu, a death screen) |
| `FINISH_BANNER` / `FINISH_NOTICE` | `"ALL SET!"` / `""` | Shown when the last step pays |
| `STRIP` | 360 / 300 (phone) x 48 | Strip size in pixels |

No ids to create. Report your events where they happen, for example:
```lua
shared.PickupAPI.OnCollect(function(player, items)
	if shared.OnboardingAPI then
		shared.OnboardingAPI.Track(player, "Collect", nil, #items)
	end
end)
```

### `shared.OnboardingAPI` (server)

| Function | Purpose |
| --- | --- |
| `Track(player, event, kind?, amount?)` | Count something that really happened |
| `Active(player)` | `true` while the chain runs (other systems hold back) |
| `FirstVisit(player)` | A new player on step 1 (a menu can send them straight in) |
| `OnClose(handler(player, finished))` | The chain ended this visit; `finished = false` when skipped |
| `State(player)` | JSON of the state, the counts and the funnel steps logged this visit |
| `Reset(player, old?)`, `Jump(player, index)` | Studio only: back to a new player's save; stand at a step (past the last = finished, nothing paid) |

## 4. Remotes

| Remote | Direction | Payload |
| --- | --- | --- |
| `Onboarding` | client → server | `"Skip"`, or `"Opened", windowKey`. Only while the chain runs, one a second; a key no step watches is ignored. Skip pays nothing. |
| `OnboardingStep` | server → client | `(stepId, reward, last)` for the tick, sound and banner |

The state shown is the `OnboardingJson` Player attribute (display only).

## 5. Verify in Studio (MCP)

1. Play with a fresh Studio save: the strip shows step 1 and `get_console_output` has one `LogOnboardingFunnelStepEvent`.
2. **Forged messages:** from the Client fire `Onboarding` with `"skip"`, a number, a table, `"Opened", "Shop"`, `"Opened", 42`, `"Finish"`, fire `OnboardingStep` at the server, and overwrite `OnboardingJson` on the client with a huge reward. Currency and `OnboardingAPI.State` are unchanged.
3. **Out of order:** set the `Level` attribute to 3 and open CODES with a real click, then walk (`Humanoid:MoveTo` 20 studs) and `Track(player, "Collect", nil, 5)` from a temporary Script. Each step pays once, in order, and the funnel lists 1 to 5.
4. **Skip:** on a fresh save, click SKIP once (it reads `SURE?`), then again: the strip is gone and nothing was paid.
5. Run the specs (`RunTests`): `OnboardingChain.spec` passes.

**Verified on 2026-12-01** in the hub sandbox (an empty Baseplate, Rojo 34873, solo Play): all of the above. Out of order, the window and the level counted first; then the walk paid `move`, and one `Collect` call paid `collect`, `level` and `codes` together. Currency went 0 → 60 (= the four rewards), the funnel logged 1 to 5, and quick quests were dealt again on close. On the phone emulator (749 x 388, touch) the strip read "Move with the stick" and `LayoutCheck.run` flagged nothing from it. **Not exercised:** the beam and arrow (the sandbox has no tagged targets or pickups), the tile pulse, the funnel on Roblox's dashboard (Studio does not show it), a real device.

## 6. Origin

Extracted from a game I shipped (`src/shared/OnboardingConfig.lua` with `tests/OnboardingConfig.spec.lua`, `src/server/Onboarding.server.lua`, `src/client/Guide.client.lua`, `docs/onboarding.md`). Changes for the hub:
- The nine game steps became four neutral examples. The pure rules moved to `OnboardingChain`, which takes its config as an argument so the spec uses fixed steps.
- `returning` reads `RETURNING_FIELDS` instead of the game's character and purchase fields. The game's `level` steps became generic `attribute` steps, and the prey-only filter became `kinds`.
- Left in the game: the egg ("eat to hatch") stand-in, the shelter from bites, the meat and orb trail dropped in front of a new player, and the menu skip. The tree step became the generic `"Opened"` event, reported by the client and checked against `UIManager.isOpen`; it unlocks nothing.
- Pointer targets are a CollectionService `tag`, a workspace `folder` or a HUD `tile`, instead of the game's food, prey and carcass lookups.
- The quests coupling became `OnboardingAPI.OnClose`. `ui/kit`'s `UIManager` gained `isOpen(name)` for the window step.

**Template look (2026-12-01):** the strip is the kit's white checker pill, the bar and reward are green and SKIP is red. Both screenshots are the new look (desktop: 1242 x 580 with a mouse, "Move with WASD"; phone: 749 x 388).
