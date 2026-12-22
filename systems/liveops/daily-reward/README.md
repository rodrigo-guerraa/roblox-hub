# liveops/daily-reward: a daily streak

| Desktop (day 2 ready) | Phone |
| --- | --- |
| ![The daily reward window on a desktop](../../../docs/images/daily-reward-desktop.jpg) | ![The daily reward window on a phone](../../../docs/images/daily-reward-phone.jpg) |

## 1. What it does

**Player-facing:** a Daily tile wiggles with a red "!" while a reward waits, and the window opens by itself once a visit when one does. The window shows:
- the streak ("3 DAY STREAK!");
- a week of day cards in the template's colours: claimed days green with a tick, today's card gold and pulsing, the rest grey checker;
- **CLAIM**.

Claiming flies coins to the counter, and from day 2 a streak banner shows. Once claimed, the window reads "Next reward in hh:mm:ss" (the next UTC midnight). Each day in a row pays more; a missed day starts again at day 1, and long streaks stay on the last amount.

**Technical:**
- **The streak lives in the save:** `dailyReward = { date = "YYYY-MM-DD" (UTC), streak = n }`. `DailyStreak` (pure, spec'd) works out from it and today's and yesterday's UTC dates: whether a claim is ready, which day it would be, and what it pays.
- **The client's one request, `DailyClaim`, carries nothing.** The server checks the save is loaded and a claim is ready, and accepts one request per `CLAIM_GAP`. It writes the new date and streak **before** paying through `EconomyAPI.Grant`, so a second request in the same instant finds nothing.
- The attributes `DailyReady`, `DailyDay` and `DailyAmount` only show what a claim would pay. The server refreshes them every 30 s, so a new UTC day appears during a visit.

## 2. Depends on

- `systems/core`: remotes, data, economy (`Grant`), format (`NumberFormat`).
- `systems/ui/kit`: `UIStyle`, `Effects`, `SoundFX`, `Icons`.
- Optional: `liveops/onboarding` (the window does not open by itself while the first steps run).

## 3. Install

| File | Destination |
| --- | --- |
| `server/DailyRewardService.server.lua` | `src/server/` |
| `client/DailyRewardUI.client.lua` | `src/client/` |
| `shared/DailyRewardConfig.lua` | `src/shared/` |
| `shared/DailyStreak.lua` | `src/shared/` |
| `tests/DailyStreak.spec.lua` | `tests/` |

**DataTemplate:** add `dailyReward = { date = "", streak = 0 }` (additive).

**Config (`DailyRewardConfig.lua`):**

| Key | Default | Meaning |
| --- | --- | --- |
| `REWARDS` | `{ 100, 150, 200, 300, 400, 500, 750 }` | Currency on day 1, 2, …; the last repeats |
| `AUTO_OPEN` | `true` | Open the window once a visit when a reward waits |
| `CLAIM_GAP` | `0.5` | Seconds between claim requests |
| `WINDOW_KEY`, `HUD_ORDER` | `"Daily"`, `1` | `UIManager` name, tile order |

No ids to create.

### `shared.DailyRewardAPI` (server)

| Function | Purpose |
| --- | --- |
| `Refresh(player)` | Re-publish the attributes |
| `OnClaim(callback)` | `callback(player, day)` after a claim was paid (`day` = the streak's day). The prize wheel uses it for a free spin |
| `DevShiftDays(days)` | Studio only: move the clock on whole days for everyone (a skipped day resets the streak) |

## 4. Remotes

| Remote | Direction | Payload |
| --- | --- | --- |
| `DailyClaim` | client → server | nothing (arguments are ignored) |
| `DailyClaimed` | server → client | `(day, amount)` for the coins and the banner |

## 5. Verify in Studio (MCP)

1. Play with a fresh save: `DailyReady = true`, `DailyDay = 1`, and the tile shows "!". Click DAILY, then CLAIM: `Currency` + 100, `DailyReady = false`.
2. **Forged:** fire `DailyClaim` 15 times, with and without arguments: currency unchanged.
3. `DevShiftDays(1)` from a temporary Script: day 2 is ready at 150 and the window shows day 1 ticked. `DevShiftDays(2)` more (a day missed): day 1 at 100 again.
4. Run the specs: `DailyStreak.spec` passes.

**Verified on 2026-12-01** in the hub sandbox (Baseplate, Rojo 34873): all of the above, with real clicks on the tile and on CLAIM. On the phone emulator the window had opened by itself before the sweep reached it. LayoutCheck flagged nothing of the window's own at 1242 x 580. On the phone emulator (749 x 388) it flagged only the `ui/kit` close button (34 px, the same in every hub window); CLAIM was raised to 45 px after a first sweep found it at 38. **Not exercised:** the auto-open on a desktop, a real UTC midnight during a visit, the save across a rejoin (Studio had no API access).

## 6. Origin

Extracted from a game I shipped (`src/shared/DailyReward.lua` with `tests/DailyReward.spec.lua`, the daily part of `src/server/Rewards.server.lua`, `docs/rewards.md`). The hub had no daily reward before (`playtime-gifts` pays for minutes online, `group-rewards` for membership). Changes for the hub:
- The amounts moved to `DailyRewardConfig`, and `DailyStreak` gained `dates` and `untilNext`.
- The claim got its own remote instead of the game's shared `RewardClaim("Daily")`.
- New for the hub: the tile and window (in the game the reward sat on the main menu), the auto-open, and `DevShiftDays`.
- Left in the game: its playtime rewards, group reward and XP event, which share `Rewards.server.lua` there.

**Template look (2026-12-01):** the kit's simulator-template look (see `systems/ui/kit/README.md`). Verified at 749 x 388 and 1920 x 1080: the window auto-opened, a claim turned day 1 green with a tick and day 2 gold, and the button read CLAIMED; LayoutCheck clean at phone, tablet and 1920 x 1080.
