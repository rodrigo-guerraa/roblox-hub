# Reuse catalog

Everything in the hub that a new game can take, and what it costs to take it. Each system's README has exact install steps; `systems/CONVENTIONS.md` is the contract they share.

**Status legend:** 🧪 run in Studio as a generic system: the template with every system installed, all specs passing (195) and the behaviour exercised in a playtest through the Studio MCP, including forged remotes and fake receipts · ✅ also proven in a shipped game · 🔁 extracted and made generic, builds and lints clean, but the part noted has not been exercised in Studio yet.

## Systems (`systems/`)

### core — install first, everything else depends on it
| System | What you get | Saved fields | Status |
| --- | --- | --- | --- |
| `core/remotes` | `Remotes.event(name)`: systems create their own RemoteEvents, no central list | — | 🧪 |
| `core/format` | `NumberFormat`: `Short` "25.3M", `Money` "$25.3M", `Rate` "$37.5/s" (to decillions) + spec | — | 🧪 ✅ |
| `core/data` | ProfileStore session locking, Studio-only `_Studio` store, step-by-step save migrations (refuse newer/broken saves, never wipe), purchase-id dedupe, `PlayerLoaded` signal | `dataVersion`, `lastSeen`, `purchaseIds` + your game's | 🧪 ✅ (saving across sessions needs Studio API access, not exercised) |
| `core/economy` | Default `EconomyAPI` (Grant / Spend / GetBalance / GetIncome) over one currency, mirrored to `Currency` / `IncomePerSecond` Player attributes | `currency`, `totalEarned` | 🧪 |

### ui
| System | What you get | Status |
| --- | --- | --- |
| `ui/kit` | UI kit in the look of a free simulator UI template (`UIStyle`: checker windows with coloured title bars, pill buttons, shop cards and tiles, upgrade and list rows, switches, inputs, bars, a HUD dock of bare icons with hover tooltips that dodges phone controls, a status row), `UIManager` (one window at a time, tutorial lock), `Notice` toasts, `Effects` (flying coins, confetti, banners), `Motion` (pulse, nudge, flash, count-up, deal-in, shine; still under reduced motion), `SoundFX` (licensed library audio), music + a Settings window, loading screen with font preload, the bottom-centre money block (currency, income, optional level bar), an `Icons` id table (replace with your own pack), `Gamepad` (focus on every window's main button, a gold focus ring, B closes and hands the focus back, View focuses the menu, Xbox and PlayStation button glyphs and names, TV text and the title-safe edge) | 🧪 LayoutCheck clean at phone, tablet, 1366 x 768, 1920 x 1080 and 2560 x 1080, and at the TV minimum on the Xbox emulator screen; real clicks on the Settings switches, hover tooltips; gamepad focus and B in windows, the wheel and the offline popup · 🔁 a real controller and console, `Motion.countUp` |

### monetization
| System | What you get | Saved fields | Status |
| --- | --- | --- | --- |
| `monetization/receipts` | The single `ProcessReceipt`, PurchaseId dedupe in the save, `ReceiptAPI.Register(productId, handler)`, income-scaled currency packs from config | — | 🧪 ✅ |
| `monetization/gamepasses` | Ownership looked up on join, "not known yet" retried (never counted as owned), the purchase signal only starts a fresh lookup, bundle passes (`includes`), `Knows` for code that sells, Studio force-own and per-pass override, `Pass_<KEY>` attributes, `PassPrompt.Offer` | — | 🧪 join, forged purchase signal, bundle · 🔁 a failed lookup's retry, live purchase (needs a published game) |
| `monetization/offer-prompts` | Roblox's purchase prompt at moments the game reports (`OffersAPI.Moment`): every Nth time, bursts, none in the first minutes, a gap, a cap per visit, never in a fight, held, dead, before the policy answer, over a window or for something owned; `OfferRules` + spec | — | 🧪 ✅ every limit and the notice in Studio · 🔁 a real prompt (needs real ids) |
| `monetization/limited-offers` | Packs on sale only for a while: a first-hour starter pack, packs after a milestone (`LimitedOffersAPI.Open`). The server counts time played, grants receipts inside the window plus a grace, once or repeatable; item kinds with handlers and fallbacks; value worked out from shop prices; restricted players never see a pack that holds a random roll; one pop-up under the purchase prompts' limits; HUD tile with a countdown; `LimitedOfferRules` + spec | `limitedOffers` | 🧪 both cards and the tile at phone, tablet and desktop sizes; receipts, window, grace, restricted and forged remotes tested headless · 🔁 a real purchase |
| `monetization/gifts` | Robux gifts to another player: a product of its own per gift, the friend checked by the server, delivery to their save wherever they are (`giftsOut`, `giftsIn`, a message with the purchase id), a fallback when they can no longer use it, no random items. Kinds: currency, pass (`GamepassAPI.Give`), your own with `GiftAPI.RegisterKind`. No screen, only toasts. | 🧪 receipts, delivery, passes, toasts and forged requests, solo; two players headless · 🔁 a real purchase, two real servers |
| `monetization/prize-wheel` | Server rolls and grants before the window's highlight runs; odds printed from the roll's own `OddsDisclosure` table (spec: sums to 100, exact); free and paid spins; restricted players see nothing and are refused; rarity from the chance; desktop and phone layouts; `RegisterPrizeKind`; free spins from play, hourly quests and the streak within daily budgets, and `GiveSpins` (`FreeSpins` + spec) | `wheelSpins`, `wheelFreeAt`, `wheelFree` | 🧪 ✅ fake receipts, forged remotes, real spins and free spin (claimed once, second refused), tapping and closing mid-turn, odds over 20,000 rolls, all five screen sizes · 🔁 a real Robux purchase; the quest and streak spins in Studio (tested headless) |
| `monetization/paid-random-items` | Policy lookup (`PaidRandomRestricted`), blocking hooks for receipts/passes, `OddsDisclosure` (exact odds that match the roll) + specs | — | 🧪 ✅ |
| `monetization/offline-earnings` | Offline pool at a reduced rate with a cap, booster pass, welcome-back popup, exploit-proof doubling ladder (example prices 9/19/39/79/159 R$) | `offlinePool`, `offlineDoubles` | 🧪 ✅ popup and a real COLLECT click in the template look · 🔁 the doubling buttons (product ids 0) |

### liveops
| System | What you get | Saved fields | Status |
| --- | --- | --- | --- |
| `liveops/codes` | Promo codes paying seconds of income, once per player, expiry, rate limit, Codes window | `redeemedCodes` | 🧪 ✅ |
| `liveops/playtime-gifts` | Gift every 10 min online, stops at ready (no stacking), grows within a session, Gift tile + window | `giftProgress` | 🧪 ✅ |
| `liveops/group-rewards` | Group members' income bonus, one-time join reward (in-game join prompt), group card, `GroupPad`-tagged world pads | `groupJoinClaimed` | 🧪 join reward, card in the Codes and Group windows · 🔁 10-minute income, the join prompt (not shown in local Studio) |
| `liveops/badges` | Badge engine: definitions judged from the save, award loop with retry (`AwardBadgeAsync`), ids 0 = off | `badgesAwarded` | 🧪 engine · 🔁 awarding (needs real badge ids) |
| `liveops/onboarding` | First-steps chain: one objective at a time in a top strip with a beam/arrow or pulsing tile, skip-ahead, two-press SKIP, returning saves skipped, Roblox onboarding-funnel logging (fixed step numbers), `OnboardingAPI.Track` / `Active` / `OnClose`; `OnboardingChain` + spec | `onboarding` | 🧪 ✅ whole chain out of order, forged remotes, skip, phone strip · 🔁 the world pointer (no targets in the sandbox), the funnel dashboard |
| `liveops/quests` | Quick (three a visit, replaced after they pay) and Hourly (three from the hour number, same on every server, saved) quests counted from `QuestAPI.Track` and time alive, paid through `EconomyAPI.Grant`; right-edge panel; `QuestRules` + spec | `quests` | 🧪 ✅ tracking, kinds, junk, payout once, both tabs, both screen sizes · 🔁 replacement after 20 s, hour change, save across a rejoin |
| `liveops/daily-reward` | UTC-day streak (grows each day in a row, resets after a missed day), DAILY tile and week window, auto-open once a visit; `DailyStreak` + spec | `dailyReward` | 🧪 ✅ claim by click, forged claims, next and missed day (`DevShiftDays`), both screen sizes · 🔁 a real midnight, save across a rejoin |
| `liveops/social-prompts` | Invite tile (no rewards), favorite prompt once at a moment the game chooses | `favoritePromptShown` | 🧪 invite tile · 🔁 favorite prompt |

### world
| System | What you get | Saved fields | Status |
| --- | --- | --- | --- |
| `world/pickups` | Spatial-grid world pickups (`PickupGrid` with swept `nearSegment`), 9-byte binary snapshot/diff replication, per-Heartbeat swept collection with rate limit, pooled `BulkMoveTo` client renderer with Minecraft-style magnet pull; fields that keep themselves stocked (`AddField`: groups as clusters, trails or singles on open level ground, kinds in their shares, a `weight(x, z)` hook, taken items back near where they lay); `PickupPlacement` + spec | — | 🧪 specs, magnet lean, swept collection of two items in one 25-stud step, pool return, forged remotes ignored; fields laid round a box and a wedge, shares, weighting, respawn near the taken spot · 🔁 many pickups at once, two players, fields on Terrain |
| `world/ambient-life` | Wind, a flock of birds by day, leaves, blown sand and fireflies, drawn round each client's camera; amounts per area through an `areaAt` hook, half on phones, nothing replicated and no assets to upload. | 🧪 flock, fireflies, sand, no measurable cost on a PC · 🔁 Terrain grass, a real phone |

**Typical simulator install order:** core (remotes → format → data → economy) → ui/kit → monetization (receipts → gamepasses → paid-random-items → offline-earnings → offer-prompts → prize-wheel → limited-offers) → liveops (onboarding first, so quests and prompts wait for it).

**Not in the hub (game-specific, rebuild per game):** the core loop, map builders, cosmetics shops, game-specific products and boosts, the quest panel's Tracking tab, game-specific onboarding steps, NPC dialogue. Patterns from them live in `skills/roblox-lessons`.

## Skills (`skills/`, installed user-wide by `scripts/sync-skills.ps1`)

| Skill | Use for | Source |
| --- | --- | --- |
| `roblox-lessons` | **Always** — the hub's own gotchas (UI, Studio MCP, saving, monetization, Open Cloud, animation and rigs, characters and movement, assets, world building, performance, economy, AI workflow) | This hub |
| `studio-test-window` | Testing in a Studio window of the agent's own, beside yours: build a local place, check memory, open, guard, test, close (with a PowerShell script) | This hub |
| `game-video` | Planning, filming and cutting trailers and short videos of a game; Roblox's trailer rules, music licences, how to check a cut. The method is tried; whether short videos bring players is not proven yet | This hub |
| `roblox-dev` | Engineering reference: worked examples, persistence, receipts, MCP + agent safety, deprecated APIs, security, networking | MSayib (MIT) |
| `roblox-data`, `roblox-monetization`, `roblox-networking`, `roblox-security`, `roblox-studio-mcp`, `roblox-tooling`, `roblox-publish-checklist` | Domain guides with sources | TabooHarmony/roblox-brain (MIT) |
| `roblox-debugging-bugfix`, `roblox-to-issues` | Process: hypothesis-driven debugging with the MCP; slicing work into verifiable pieces | AshExplained (MIT), derived from mattpocock/skills (MIT) |
| `roblox-creator-store-security-audit`, `roblox-security-economy`, `roblox-release-operations` | Asset audits, economy exploits, releasing and rolling back | AshExplained (MIT) |
| `game-feel`, `game-ui-ux`, `level-design`, `audio-design`, `save-systems` | Engine-agnostic design craft, adapted for Roblox | gamedev-skills (Apache-2.0) |

Vendored skills live in `skills/vendored/` (index: [`skills/vendored/README.md`](../skills/vendored/README.md)). Every one has `SOURCE.md` (pinned commit, license, local changes) and says `roblox-lessons` wins on conflicts.

## Tools (`tools/`, optional, run from the hub)

| Tool | What you get | Status |
| --- | --- | --- |
| [`sfx`](../tools/sfx/) | Sound effects for a game: several takes per prompt from any generator (`command` runs any program; `stable-audio` runs a stable-audio-tools model on your GPU), import of sounds made elsewhere, a one-hit cut for clicks and chimes, trimming and levelling to Ogg, flags on static, steady, whining and silent takes, and a `manifest.tsv` and `LICENCES.md` row per file. Python 3.10+, numpy, ffmpeg. | 🧪 unit and pipeline tests in CI (synthetic signals, a stand-in generator); a real batch from Stable Audio 3 Small SFX on a local GPU · 🔁 other stable-audio-tools models, a hosted generator through `command` |
| [`video`](../tools/video/) | Trailers and short videos: the template's film rig (`tools/Film.lua`, `FilmStage.lua`) plays planned shots in Studio with a time code on every frame, and a Python kit cuts them (captions, zooms, shakes, loudness, contact sheets) or cuts recordings to the beat of a track. Python 3.10+, numpy, opencv, ffmpeg. | 🧪 a three-shot scene filmed in Studio and cut to a finished film; the Python half also in CI on made-up recordings · 🔁 a landscape scene, a screen recorder with game sound |

## Template (`template/`)
Empty game with pinned tools (Rojo 7.7.1, Wally, Selene 0.32, StyLua 2.6, luau-lsp 1.70.1, Lune 0.11), lint/format/type-check configs, TestEZ runner, `scripts/specs.luau` (the pure specs without Studio, under Lune, in `check.sh` and CI), starter `CLAUDE.md`, and Studio-only dev tools: `tools/DevTools.lua`, served as `ServerStorage.DevCommand` by `src/server/DevCommands.server.lua` (`RunSpecs` as one line, `TestBegin` / `TestEnd` to copy and restore the save fields a test may change while keeping the character alive, `ReadSave`, `Park` a client tool, `Gamepad` to act as if a gamepad were in hand; add the game's own commands there), and `tools/WalkTest.lua` (walks the character with no key presses: `walk`, `to`, `jump`, reporting speed and STUCK); 🧪 both run in the sandbox. `tools/LayoutCheck.lua`: a Studio-only audit of every screen at the current size (text under 11 px, or under 18 px at 1080p on a console or with `tv = true`, measured through any `UIScale`; clipped text, targets under 44 px, off screen, under the thumbstick, jump button, player list or top-bar buttons, overlaps), `run` / `sweep` (HUD, then every `UIStyle.window`) / `watch` across emulator sizes. 🧪 swept at 1242 x 580, on the phone emulator and on the Xbox emulator in the sandbox. 🧪 builds, lints and format-checks in CI; run in Studio with every system installed.

## Docs
- `onboarding.md` — starting a game; who does what.
- `images/` — screenshots of the systems, used by the READMEs.
- `research/2026-10-skill-and-tool-survey.md` — tools, libraries and skill repos evaluated for the hub, with verdicts.
