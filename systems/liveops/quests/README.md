# liveops/quests: quick and hourly quests

| Desktop | Phone |
| --- | --- |
| ![The quest panel on a desktop, one quest done](../../../docs/images/quests-desktop.jpg) | ![The quest panel on a phone](../../../docs/images/quests-phone.jpg) |

## 1. What it does

**Player-facing:** a white checker panel on the right edge whose yellow title strip holds the **QUICK** and **HOURLY** tabs and **HIDE** (hidden, it is a small QUESTS chip; on a phone it starts as the chip). Each quest is a line: the task, a thin bar, the reward on the right and the count under it. A finished quest pays at once, plays a sound, shows a toast ("Quest done: Gather 5 logs +8") and is ticked "done".
- **Quick:** three at a time, per visit. A finished one stays ticked for 20 s, then gives way to a new one, never one the player already holds and not the one it replaces.
- **Hourly:** three bigger quests and "New quests in mm:ss". They change on the clock hour, the same three on every server.

**Technical:**
- **Clients send nothing.** There is no claim and no progress request. Your code reports what really happened: `shared.QuestAPI.Track(player, event, kind?, amount?)`. Time alive (`"Alive"`) is counted by the server itself, four times a second, and a death sets an unfinished quick "play" quest back to zero.
- **Pays once:** a quest at its goal is marked done before `EconomyAPI.Grant`; an hourly one is written to the save in the same step.
- **Pure rules** (`QuestRules`, spec'd):
  - amounts by level: `base + step` every `every` levels, up to `max`;
  - rewards: the minutes a quest is worth × `RATE.base + RATE.perLevel × level`, never under `least`;
  - dealing quick quests;
  - the hourly set, from the hour number alone (a fixed generator), so every server agrees without talking;
  - `pack` / `restore` for the save.
- The level comes from a Player attribute (`LEVEL_ATTRIBUTE`, 1 when missing). The hourly set is fixed at the level the player had when they first saw that hour.
- While onboarding runs, nothing counts and the panel is hidden; when the chain ends, three quick quests are dealt.

## 2. Depends on

- `systems/core`: remotes, data, economy (`Grant`), format (`NumberFormat`).
- `systems/ui/kit`: `UIStyle` (`TravelDock`), `UIManager`, `Notice`, `SoundFX`.
- Optional: `liveops/onboarding`.

## 3. Install

| File | Destination |
| --- | --- |
| `server/QuestService.server.lua` | `src/server/` |
| `client/QuestPanel.client.lua` | `src/client/` |
| `shared/QuestConfig.lua` | `src/shared/` |
| `shared/QuestRules.lua` | `src/shared/` |
| `tests/QuestRules.spec.lua` | `tests/` |

**DataTemplate:** add `quests = {}`. Saved as `{ hour, level, have = {n,n,n}, paid = {bool,bool,bool} }`; goals and rewards are worked out again from the hour and that level. A save from another hour, or a broken one, gives a fresh set.

**Config (`QuestConfig.lua`):** replace the example templates (`Collect`, `Alive`, `Level`, `Spend`, `Gather` with kinds) with your game's events.

| Template field | Meaning |
| --- | --- |
| `id` | Permanent; the hourly save stores positions in the hour's set |
| `event`, `kinds?` | What `Track` reports; `kinds = { { id, one, many } }` makes the quest name one kind ("Gather 5 logs") and count only it |
| `text` | `string.format` pattern: amount, then the kind's name |
| `amount` | `{ base, step, every, max }` by level |
| `per`, `clock` | Counted units per shown unit (60 for minutes), shown as `m:ss` |
| `minutes` / `total` | Minutes of play a shown unit is worth (quick) / the whole quest's worth (hourly) |

| Key | Default | Meaning |
| --- | --- | --- |
| `SLOTS` | `3` | Quests per tab (`HOURLY` needs at least this many templates, `QUICK` more) |
| `QUICK_PAUSE` | `20` | Seconds a finished quick quest stays ticked |
| `LEVEL_ATTRIBUTE`, `MAX_LEVEL` | `"Level"`, `1000` | Where the level is read |
| `RATE` | `{ base = 10, perLevel = 0.25, least = 5 }` | Currency per minute of quest work |
| `HIDE_ATTRIBUTES` | `{}` | Player attributes that hide the panel (a menu, a death screen) |

No ids to create.

### `shared.QuestAPI` (server)

| Function | Purpose |
| --- | --- |
| `Track(player, event, kind?, amount?)` | Count something that really happened (junk amounts ignored) |
| `Roll(player)` | Deal three new quick quests |
| `State(player)` | The published JSON |
| `OnHourlyDone(callback)` | `callback(player, hour)` when a player finishes the last hourly quest of an hour. The prize wheel uses it for a free spin |
| `DevFinish(player, "quick" \| "hourly", index)`, `DevHour(hours)` | Studio only: finish a quest through the real pay path; move the quest clock on whole hours for everyone |

## 4. Remotes

| Remote | Direction | Payload |
| --- | --- | --- |
| `QuestDone` | server → client | `(text, reward)` for the toast |

The state is the `QuestsJson` Player attribute (display only; a clock is published in 5 s steps). The panel's `Open` and `Tab` are attributes of `PlayerGui.QuestGui`.

## 5. Verify in Studio (MCP)

From a temporary Script that calls `shared.QuestAPI`:
1. `Track(player, "Collect")` 30 times: a matching quick quest fills and pays once; the hourly "Collect 70" reads 30/70.
2. `Track(player, "Gather", "Stone", 50)` does not move "Gather 5 logs"; `"Wood"` finishes it and pays once (`Currency` + reward). `Track` with `0/0` and `"100"` amounts changes nothing.
3. About 20 s later the finished quick quest is replaced by a different template.
4. Click the HOURLY tab: three hourly quests and the countdown; `DevHour(1)` gives a new set at zero.
5. Rejoin with API access on: the hourly progress and payments come back for the same hour.
6. Run the specs: `QuestRules.spec` passes.

**Verified on 2026-12-01** in the hub sandbox (Baseplate, Rojo 34873): steps 2 and 6, the hourly half of step 1 (no quick "Collect" quest was dealt), and step 4 without `DevHour`. "Gather 5 logs" paid +8 once, Stone and junk amounts were ignored, and "Play 20 minutes" counted time alive. Both tabs were clicked and seen; quick quests were dealt again when onboarding closed. LayoutCheck flagged nothing from the panel at 1242 x 580 or on the phone emulator (749 x 388, panel 240 x 164 at 497,10). **Not exercised:** the 20 s replacement, `DevHour`, a real hour boundary, the save across a rejoin (Studio had no API access), death resetting a quest, two players.

## 6. Origin

Extracted from a game I shipped (`src/shared/QuestConfig.lua` with its spec, `src/server/Quests.server.lua`, `src/client/QuestPanel.client.lua`, `docs/quests.md`). Changes for the hub:
- The templates became neutral examples, and the rules moved to `QuestRules`, which takes its config as an argument.
- The game's prey kinds by map area became a `kinds` list on the template. Its egg and herbivore filters, and its `grow` level cap, were left in the game.
- The level comes from `LEVEL_ATTRIBUTE` instead of the character's level. "Alive" means a living Humanoid. Quick quests are no longer re-dealt after every death; death only resets an unfinished `Alive` quick quest.
- Left in the game: the **Tracking** tab (next unlock on the tree), the game's cost meter, and its playtime-card layout rules. The panel sits at 30% of the height on desktops, clear of Roblox's player list, and stops above `UIStyle.TravelDock` and the jump button.
- Tabs are 44 px everywhere: the layout check flagged 36 px tabs on a desktop.

**Template look (2026-12-01):** the panel got the kit's checker and a yellow title strip; rewards are green. Screenshots taken at 1920 x 1080 and on the tablet emulator (1339 x 798, touch); LayoutCheck clean at phone, tablet and 1920 x 1080. The counting was not touched.
