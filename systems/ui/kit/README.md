# UI kit

The shared client UI layer every hub system builds on: a style kit in the look of a free Roblox simulator UI template (`UIStyle`), panel coordination (`UIManager`), toasts (`Notice`), screen/world feedback (`Effects`), sound (`SoundFX`, `Music`, a Settings window), a loading screen and a bottom-centre money block.

| ![The HUD on a desktop](../../../docs/images/ui-kit-hud-desktop.jpg) | ![The HUD on a phone](../../../docs/images/ui-kit-hud-phone.jpg) |
| --- | --- |
| ![A shop built from productCard and productTile](../../../docs/images/ui-kit-shop.jpg) | ![The Settings window](../../../docs/images/ui-kit-settings.jpg) |
| ![Upgrade rows](../../../docs/images/ui-kit-upgrades.jpg) | ![List rows](../../../docs/images/ui-kit-teleport.jpg) |
| ![A status icon's two-line tooltip, bottom left](../../../docs/images/ui-kit-tooltip.jpg) | ![The offline popup with the title bar](../../../docs/images/ui-kit-offline.jpg) |
| ![Gamepad: View rings the first menu tile](../../../docs/images/ui-kit-gamepad-hud.jpg) | ![Gamepad: a window opens on its main button; its X shows the B button](../../../docs/images/ui-kit-gamepad-window.jpg) |
| ![Gamepad: the wheel with no spins starts on the first pack](../../../docs/images/ui-kit-gamepad-wheel.jpg) | ![On an Xbox screen: the HUD 5 % in from the edges, the guide strip half as big again, gamepad wording](../../../docs/images/ui-kit-gamepad-tv.jpg) |

## The look

Copied from the pictures of a free simulator UI template. No file, model or icon of it was imported: every shape is rebuilt in `UIStyle`. It replaces the kit's earlier glossy cartoon look.
- **Windows:** a white body with a faint grey checker, a thick black outline, round corners, and a flat coloured title bar with a small white upper-case title on the left and a white X on the right (its target is never under 44 px). Each window has its own title colour (`UIStyle.TitleColors`, keyed by the window's UIManager key: Shop red, Pets orange, Upgrades green, Teleport purple, Codes and Trade blue, Settings grey, Changelogs yellow, plus the hub's own windows).
- **The checker** is drawn without an image: rows of frames whose gradient steps between clear and tinted cells, cut short near round corners.
- **Shop pieces:** cards in one bright colour with a white checker, a big icon, an outlined title, a description and a gold price pill; small square tiles in rows of three; a thin black divider; a "More coming soon!" footer.
- **Rows:** level-to-level upgrade rows ("x1 → x1.25" and a green price button) and list rows with a coloured action pill, on grey checker cards.
- **Buttons and switches:** green pills with a black outline and stroked white text; green ON / grey OFF pills; inputs are checker fields.
- **Text:** Fredoka One everywhere (the closest built-in font to the template's chunky rounded type). Light or coloured text gets a black stroke; dark text on white goes without, as in the template. Labels made only of symbols use Gotham Bold (`Fonts.symbol`).
- **HUD:** the menu is a two-column stack of bare icons on the left; with a mouse the name shows in a white tooltip with a black border on hover. On touch screens the icons stand alone, as in the template (a tile with a live timer keeps its text, `caption = true`). The money block sits at the bottom centre: a big green currency pill, a small white income pill above it and, while the player has a `Level` attribute, a level label with a progress bar under it. A row of small status icons sits bottom-left (with touch controls: right of the menu, since the thumbstick owns that corner). Travel tiles bottom-right are bare icons with a label, like the template's "?".

**Icons that look out of place** (the kit's own are kept; the template's were not copied): `Codes` (the "ABX" card) and `Friends` read as stickers next to the template's flat icons; the wheel tile uses `Star` (the template has a small wheel); `Gift` serves both the playtime gift and the daily reward, so the two tiles look the same; the status icons reuse `Click` and `CashBag`. Replace them with your game's pack.

## 1. What it does

**Player-facing**
- A loading screen (game title, bouncing icon, progress bar over a checker) that stays up until the game's initial data has arrived and the fonts have loaded (10 s safety timeout).
- The money block at the bottom centre: a green pill whose balance counts up on gains and flashes red on spends, a white income pill ("$37.5/s") and an optional level bar.
- Pill buttons that bounce and click, windows with a coloured title bar and X (Escape closes), a HUD dock (bare icons in two columns mid-left, travel row bottom-right, status row bottom-left) that avoids the phone thumbstick and jump button, pill toasts, flying coins, confetti, banners, floating text.
- Background music playlist and a Settings window with MUSIC and SFX switches (or, with Settings off, the old Music mute tile).
- **Gamepad and TV.** Every window opens with the focus on its main button, a gold focus ring shows where it is, the stick stays inside the window, B closes it and the focus goes back to the HUD tile it came from. View (Select) focuses the HUD menu. Buttons show the controller's own glyphs (Xbox or PlayStation) while a gamepad is in use, and key letters again once the mouse or keyboard is touched. On a TV, text may grow 30 % past its cap and the HUD keeps the title-safe 5 % clear at the edges.

**Technical**
- Every ScreenGui is created by `UIStyle.screen` with `IgnoreGuiInset = true` and a `DisplayOrder` from the layering table below.
- Sizes are scale + `UIAspectRatioConstraint`; text is `TextScaled` with a `UITextSizeConstraint` cap; outline widths follow the screen height.
- The kit's fixes for known traps are built in (see `skills/roblox-lessons/references/ui.md`): `TextScaled` set after `TextWrapped`, `ScaleWithParentSize` for zero-height rows and grid cells, `CanvasSize` from `AbsoluteContentSize`, `screenTop/screenBottom` for AbsolutePosition vs the top-bar inset, separate named `UIScale`s (`PressScale`, `PopScale`, `FitScale`, `BumpScale`), windows sized from the screen with a max-size cap, font preload before the loading screen hides.

**Gamepad** (`Gamepad.lua`): the device the player last used, the button map from `UIConfig.Gamepad`, button names (`"RT"` or `"R2"`) and pictures, and a registry of screens. A registered screen gets the focus when it shows, keeps it inside (`SelectionGroup` with every `SelectionBehavior*` set to `Stop`), runs its `close` on B and hands the focus back when it hides. `GuiService.AutoSelectGuiEnabled` is off, so View is the kit's own. Roblox's own navigation moves the focus between buttons by their positions.

Layering (`DisplayOrder`): HUD 2–4 (CurrencyDisplay 2, HudDock 3) · windows 5 · notices/dialogue 6 · reveals 7 · tutorial 9 · effects 20 · loading 100.

Every target the kit draws is at least 44 px: the menu tiles stay at 46 px or more (when the room under the top bar runs out, the dock adds columns instead of shrinking), and every `UIStyle.button` (so every row button and switch too) has a 44 x 44 px minimum.

## 2. Depends on

- `systems/core`: `NumberFormat` (`ReplicatedStorage.NumberFormat`, used by `CurrencyDisplay`), `Remotes` (`ReplicatedStorage.Remotes`, only when `UIConfig.LoadingScreen.waitEvents` is non-empty), and the economy's `Currency` / `IncomePerSecond` Player attributes (read by `CurrencyDisplay` and, by default, the loading screen).

## 3. Install

| File | Copy to | Roblox type |
| --- | --- | --- |
| `client/UIStyle.lua` | `src/client/` | ModuleScript — the style kit |
| `client/Gamepad.lua` | `src/client/` | ModuleScript — gamepad focus, button map, glyphs (required by `UIStyle`) |
| `client/Notice.lua` | `src/client/` | ModuleScript — `Notice.Show(text)` pill toast |
| `client/Motion.lua` | `src/client/` | ModuleScript — motion presets for UI: pulse, nudge, flash, count-up, deal-in, shine |
| `client/Effects.lua` | `src/client/` | ModuleScript — flying coins, float text, confetti, banners, world bursts |
| `client/SoundFX.lua` | `src/client/` | ModuleScript — named one-shot sounds in `SoundService.SFX` |
| `client/Music.client.lua` | `src/client/` | LocalScript — playlist/ambience in `SoundService.Music`, the Settings window (or the Music mute tile) |
| `client/LoadingScreen.client.lua` | `src/client/` | LocalScript — loading overlay |
| `client/CurrencyDisplay.client.lua` | `src/client/` | LocalScript — bottom-centre money block |
| `shared/UIManager.lua` | `src/shared/` | ModuleScript — panel registry, mutual exclusion, tutorial lock |
| `shared/UIConfig.lua` | `src/shared/` | ModuleScript — settings |
| `shared/Icons.lua` | `src/shared/` | ModuleScript — icon asset ids |
| `tests/UIManager.spec.lua` | `tests/` | TestEZ spec |

Then edit `src/shared/UIConfig.lua`:

| Setting | Default | Meaning |
| --- | --- | --- |
| `Title` | `"MY GAME"` | Loading-screen title |
| `Currency.icon` / `prefix` / `rateSuffix` | `Icons.Coin`, `"$"`, `"/s"` | The flying-coin image and the text format |
| `Currency.showIncome` | `true` | Show the income pill (only while the income attribute exists) |
| `Currency.attribute` / `incomeAttribute` | `"Currency"`, `"IncomePerSecond"` | Player attributes the counter reads |
| `Level.enabled` / `prefix` | `true`, `"Lvl "` | The level label and bar under the currency pill |
| `Level.attribute` / `xpAttribute` / `xpNeededAttribute` | `"Level"`, `"LevelXP"`, `"LevelXPNeeded"` | Player attributes it reads; the row shows only while `Level` exists |
| `Settings.enabled` / `buttonOrder` | `true`, `9` | The Settings tile and window (MUSIC and SFX switches); it replaces the Music mute tile |
| `LoadingScreen.enabled` | `true` | |
| `LoadingScreen.waitEvents` | `{}` | RemoteEvents the screen waits for: `"UpdateX"` or `{ event = "UpdateX", request = "RequestX" }` (the request is fired once after connecting, because a queued payload only reaches the first listener) |
| `LoadingScreen.waitAttributes` | `{ "Currency" }` | Player attributes that must be set |
| `LoadingScreen.timeout` | `10` | Seconds before it hides anyway and `warn`s the missing names |
| `LoadingScreen.icon`, `topColor`, `bottomColor`, `barColor` | star, blues, green | Look |
| `Music.enabled` / `muteButton` / `buttonOrder` | `true`, `true`, `9` | The mute tile shows only with `Settings.enabled = false` |
| `Music.tracks` | 3 APM library tracks | `{ id, volume }` list, shuffled |
| `Music.ambience` | `nil` | A looped `{ id, volume }` bed. The original game used jungle ambience `rbxassetid://9112805601` (volume 0.3) |
| `Sounds` | `{}` | Extra or replacement `SoundFX` entries, `name = { id, volume?, pitch? }` |
| `Gamepad.buttons` | `{}` | The game's own actions, `name = Enum.KeyCode.ButtonR2`. B (`back`) and View (`hud`) are the kit's |
| `Gamepad.keyAliases` | `{}` | `[Enum.KeyCode.B] = Enum.KeyCode.DPadRight`: a gamepad button that does what a keyboard shortcut does |
| `Gamepad.tvTextScale` / `tvSafeEdge` | `1.3`, `0.05` | On a ten-foot interface: how far text may grow past its cap, and the share of the screen the HUD keeps clear at each edge |

No DataTemplate fields, no ids to create.

**Icons.** `Icons.lua` holds image ids from a cartoon icon pack uploaded to the original author's account; replace them with your own pack's ids: `Book, Quests, Trophy, Store, Crown, CashBag, Rebirth, House, Egg, Coin, Gem, Gift, Lock, Settings, SoundOn, SoundOff, CoinStack, Star, Codes, Friends, Click`. Add new ids here, never inline in UIs.

**Sounds.** Every `SoundFX` id is Roblox-licensed library audio (APM Music, Pro Sound Effects) or an engine-bundled `rbxasset://sounds` file, so it plays in any game. Names: `click` (every kit button), `coin` (every `FlyCoins`), `pop`, `crack`, `reveal`, `levelup`, `fanfare`, `victory`, `deny`, `talk`, `dialogOpen`, `dialogClose`. `SoundFX.play(name, { gap, jitter, pitch, volume })`; an unknown name is a no-op.

## 4. Remotes it creates

None. `LoadingScreen` only listens to (and optionally fires) the remotes named in `UIConfig.LoadingScreen.waitEvents`, through core's `Remotes.event`.

## 5. API cheat sheet

All builders take `(parent, props)` and return the instance. **Common props** (every builder): `name`, `anchor` (Vector2), `position` (UDim2), `size` (UDim2, default full), `order` (LayoutOrder), `z` (ZIndex), `visible` (false hides), `aspect` (number → adds `UIStyle.aspect`).

**Theme tables**
- `UIStyle.Colors`: `green blue purple gold yellow orange red teal cyan pink amber brown grey dark`
- `UIStyle.Theme`: `outline textOutline panel panelEnd card cardLine well ink inkSoft white dim checker disabled`
- `UIStyle.TitleColors`: a window's title-bar colour by its UIManager key (add your own keys)
- `UIStyle.Fonts`: `title` and `body` (FredokaOne), `symbol` (GothamBold, for ✓, arrows and shapes, which Fredoka One lacks)
- `UIStyle.ROBUX`: the Robux glyph for price labels (`UIStyle.ROBUX .. " 29"`)

**Helpers**
- `isPhone()` → `ViewportSize.Y < 520`
- `stroke(parent, width?=3, color?=Theme.outline, mode?=Border)` → UIStroke whose thickness follows screen height (authored for 720p)
- `corner(parent, scale?=0.2)` → UICorner (reuses an existing one)
- `gloss(parent)` → a plain white UIGradient (the look is flat; kept so older callers still get a gradient back)
- `textStroke(label, width?=2.4, color?)` → the black text stroke, on only while the text is light or coloured (always with `color`)
- `checker(parent, { color?, alpha?, cell?, z? })` → the template's checker over a frame
- `bounce(button)` → the press/hover scale and click sound every kit button has
- `aspect(parent, ratio, dominant?=Width)` → UIAspectRatioConstraint; picks `ScaleWithParentSize` for a UIGridLayout or a zero-size other axis, else `FitWithinMaxSize`
- `padding(parent, x?=0.04, y?=x)` → scale UIPadding

**Builders**
- `text(parent, props)` → TextLabel. `text`, `font`(=body), `color`(=ink), `wrap`(default true; false for one-liners), `rich`, `alignX`, `alignY`, `max` (MaxTextSize, 48), `outline` (width; `false` = no stroke; light text is stroked by default), `outlineColor`
- `image(parent, props)` → ImageLabel. `image`, `square` (default true → 1:1 aspect unless `aspect` given)
- `button(parent, props)` → pill TextButton with a black outline; text lives in child `Label`. `text`, `icon` (image id, left side), `color`(=green), `textColor`, `font`, `max`(40), `round` (`false` = rounded rectangle), `corner`, `outlineWidth`(3.2). Bounces and plays `click`.
- `setText(button, text)`; `setEnabled(button, enabled, color?)` (greys out, sets `Active` and `Interactable`; `color` replaces the base colour); `isEnabled(button)`
- `panel(parent, props)` → Frame. `color`(=Theme.panel, white), `transparency`, `corner`(0.12), `outlineWidth`(3.2; 0 = none), `outlineColor`, `checker` (true or checker props)
- `card(parent, props)` → a row or tile inside a window: light grey, checker, black outline 2.6, corner 0.16
- `colorCard(parent, props)` → one bright `color` with a white checker; `button = true` makes it a bouncing TextButton
- `pill(parent, props)` → small pill with `text`, `color`(white), `textColor`, `icon`; text in child `Label`
- `scroll(parent, props)` → `ScrollingFrame, layout`. `gap`(8), `columns` (grid; else list), `cellAspect`(1). List rows: `Size = UDim2.new(1, 0, 0, 0)` + `UIStyle.aspect(row, ratio)`. CanvasSize follows the layout.
- `bar(parent, props)` → `frame, set(fraction, text?)`. `color`, `outlineWidth`(2), `text = false` for no label; plus common positional props
- `screen(name, order?=5, ignoreInset?=true)` → ScreenGui in PlayerGui, `ResetOnSpawn = false`
- `titleBar(frame, { title, color, close? })` → `{ bar, title, close, place(height, radius) }`; `headed(frame, { title, color, close?, share?=0.1, least?=30, most?=56, onFit? })` puts that bar on any panel and keeps it sized in pixels (used by windows, the offline popup, the quest panel and the wheel's odds list)

**Template pieces** (all take the common props too)
- `productCard(parent, { color, icon, title, description, price, aspect?=3.9 })` → the shop card (a TextButton); use it for the wide "Starter Pack" banner as well
- `productTile(parent, { color, icon, title, price })` → the small square shop tile; three to a row in a grid
- `divider(parent)` → thin black rule; `footer(parent, { text?="More coming soon!" })`
- `upgradeRow(parent, { icon, fromLabel?, toLabel?, from, to, price })` → `row, button, set({ fromLabel?, toLabel?, from?, to?, price?, maxed? })`
- `listRow(parent, { icon, title, upper?, subtitle, action?, actionColor?, color? })` → `row, button`; `upper = false` keeps a player's name as typed
- `toggle(parent, { value, onChange, onText?, offText? })` → `button, set(value), get()`; `toggleRow(parent, { label, value, onChange })` → `row, toggle, set`
- `input(parent, { placeholder, text, max })` → `box, field` (a TextBox in a checker field)
- `pop(object, from?=0.85)` → pop-in tween on the object's `PopScale`
- `window(props)` → `win` modal. Props: `name` (ScreenGui), `key` (UIManager name), `title` (shown upper-case), `color` (title bar; default `TitleColors[key]`, else red), `aspect`(1.55; a phone widens it), `height` (share of the screen height, 0.74), `phoneHeight` (1), `order`(5), `onOpen`, `onClose`; `icon` is accepted and not drawn (the template's bars have none). Returns `{ gui, overlay, frame, titleBar, ribbon (= titleBar, kept for older callers), title, icon (nil), body, close, open(), hide(), toggle(), setTitle(text), setColor(color), setSize(height?, phoneHeight?) }`; fill `win.body`. A caller that changes the frame's aspect constraint keeps that shape. Open it with `UIManager.open(key)` / `win.open()` (respects the tutorial lock).
- `styleButton(button, variant?)` → restyles an existing TextButton (`"close"` = red X). Legacy.
- `fitToScreen(object, { margin?=8, belowTopBar? })` → `UIScale, refresh`; shrinks (never grows) an offset-sized object to fit its ScreenGui. `fitScale(object)` → the current fit (end pop tweens there).

**Screen space**
- `screenTop(object)` / `screenBottom(object)` → screen-pixel Y of an object (AbsolutePosition + top-bar inset). Use these, not raw `AbsolutePosition`, when placing one layer from another.
- `topLane(gap?=8, extraCards?)` → `left, right` screen X of the free strip across the top between the menu dock and any visible side card. Use for banners/toasts.
- `registerSideCard(guiObject)` → a card at the left/right edge (e.g. a held-item card) that narrows `topLane` while visible.
- `registerTopCard(guiObject)` → a top-centre element; `topLaneY(gap?=8, skip?)` → screen Y just below every visible registered top card (the currency counter's `Footprint` is registered; a banner registers itself and passes itself as `skip` when placing).

**HUD dock**
- `hudButton({ label, icon, order?, dock?, tooltip?, caption?, pad?, keepIcon? })` → `button, slot`. `icon` is an `rbxassetid://` image (or a text glyph). `dock = "travel"` puts a bare icon with its label in the bottom-right row, else the menu. `tooltip` is the hover text (default `label`); `caption = true` keeps the label under the icon on every device, for a live timer. `color` is still accepted and ignored. Tiles covered by an open UIManager panel hide themselves.
- `statusIcon({ name, icon, title, detail?, text?, order? })` → `icon, set({ text?, title?, detail?, visible? })`: a small icon in the status row with a two-line tooltip on hover (a running boost, a bonus).
- `UIStyle.LeftDock`, `UIStyle.TravelDock`, `UIStyle.StatusDock` → the dock frames (in `PlayerGui.HudDock`).

**Gamepad** (`require(script.Parent.Gamepad)` from a client script)
- `UIStyle.window` registers every window it makes; `win.setFocus(getter)` names the button the focus starts on (default: the first button in the body, top to bottom, then left to right). The X is no focus stop and shows the B glyph.
- `register(name, { root, focus?, close?, trap?, free?, modal? })` for any other screen: it is open while `root` shows. `focus()` returns the starting button; `close` is what B does (a screen without one keeps the focus until the player chooses, like a death screen); `trap` is the frame the focus is kept in (default `root`), `free = true` keeps nothing in; `modal = false` never takes the focus by itself (an invitation that pops up mid-game): View goes to it first. Registering a name again replaces the old screen (a popup rebuilt on each show).
- `active()`, `changed` (fires on a switch); `name(keyCode)`; `format("Hold {run} to run")` → "Hold LT to run" or "Hold L2 to run"; `image(keyCode)`; `Buttons`, `KeyAliases`, `tenFoot`
- `busy()` → true while a screen is open or anything is focused: game controls on face buttons and triggers check it so A on a shop button does not also jump. `used(input)` → true when a screen took that press (B closing a window).
- `firstIn(root)`, `focus(object)`, `setHud(root, focus?)` (the kit sets the left dock), `top()` (the open screen's name), `press(keyCode)` (what B and View do)
- `setActive(true | false | nil)` (Studio only): act as if a gamepad were in hand. The template's `DevCommand:Invoke("Gamepad", nil, "on")` does it through the `DevGamepad` player attribute.
- UIStyle: `glyph(parent, keyCode, { instead?, name?, size?, position?, z? })` → an ImageLabel with the controller's picture, shown only on a gamepad, hiding `instead` meanwhile; `hudButton({ pad = keyCode, keepIcon? })` for an action with a gamepad button of its own (no focus stop, glyph over the icon); `focusRing()` (the `SelectionImageObject`, `Theme.focus` gold); `safeEdge()` → x, y margins.

**UIManager** (`ReplicatedStorage.UIManager`): `register(name, frame)` (opening one closes the others), `open/close/toggle(name)`, `isOpen(name)`, `getOpenPanels()`, `panelsChanged`, `setTutorialLock(locked, allowList?)`, `canOpen(name)`, `registerTutorialTarget(key, instance)`, `getTutorialTarget(key)`, `tutorialTargetRegistered`.

**Notice**: `Notice.Show(text)` — pill toast at 72% height, `DisplayOrder` 6 (above windows).

**Motion** (local-only; each preset moves its own `UIScale`, rotation, colour or child, so they stack with button presses and window pops)
- `pulse(object, { scale?, half?, stroke? })` → `stop()`: a looping breathe that also ends when the object itself is hidden (hiding a parent does not end it: call `stop`). `pulseTimes(object, count, amount?, half?)`: a few breaths, then rest
- `nudge(object)`: the "no" shake with the `deny` sound. `flash(object, color, seconds?, base?)`: a background blink
- `countUp(label, from, to, seconds?, format?)` → `cancel()`. `stagger(list, gap, fn)`: calls `fn(item, index)` one after another
- `dealIn(object, fromOffsetY?, delay?)`: a card rises and pops into its place (`fromOffsetY` is a share of the parent's height, not pixels; 0.05 by default); not for children of a `UIListLayout`, which owns their position. `shine(object, seconds?)`: one band of light across it
- `reduced()`: the player's reduced-motion setting. With it on, the presets above skip the movement (`countUp` writes the final number, `flash` still blinks)

**Effects** (all local-only; fire them only on server-confirmed changes)
- Screen: `FlyCoins(fromScreen: Vector2, count?=8, text?)` — coins arc into the currency target and bump it; with no target they pop at the source. `text` (e.g. "+$1.2K") floats up too. `FloatText(text, screenPos, color?, size?=30)`, `ScreenFlash(color?, strength?=0.5, seconds?=0.35)`, `Confetti(count?=40)`, `Banner(text, color?)`, `BumpCounter()`
- `setCurrencyTarget(guiObject)` / `getCurrencyTarget()` — `CurrencyDisplay` registers its panel.
- World: `Burst(position, color?, amount?=24)`, `Ring(position, color?, radius?=5)`
- Helpers: `WorldToScreen(position)` → `Vector2, onScreen`; `CenterOf(guiObject)` → screen-pixel centre (inset-corrected); `Effects.Colors`

## 6. How to verify in Studio via the MCP

1. **Play** (`start_stop_play`), then `get_console_output`: no errors; no `LoadingScreen: timeout` warning (if there is one, it names the missing event/attribute).
2. **Loading screen**: in the `Client` datamodel, `PlayerGui.LoadingScreen` exists right after join and is gone within a few seconds once `Currency` is set.
3. **Money block**: on the `Server`, `player:SetAttribute("Currency", 1234)` (or `EconomyAPI.Grant`) and `IncomePerSecond`; on the `Client`, `PlayerGui.CurrencyDisplay.Panel.Amount.Text` reads `$1.2K` after ~0.7 s and `CurrencyDisplay.Rate.Income.Text` the rate. Lower the balance: the text turns red then fades back. With `IncomePerSecond` unset the income pill is hidden; with a `Level` attribute the level row appears under the pill.
4. **Effects**: in the `Client`, `require(PlayerScripts.Effects).FlyCoins(Vector2.new(400, 400), 8, "+$50")` → coins fly to the counter; `screen_capture` mid-flight.
5. **Windows / HUD**: build a test `UIStyle.window({ key = "Test", title = "TEST" })`, `UIManager.open("Test")`, screenshot; HUD tiles under it hide (`Visible = false`). Escape or the X closes it.
6. **Layout on two screens** — `screen_capture` on desktop, then with Studio's device emulator on **iPhone 14 landscape**. For each window/HUD element, read `AbsolutePosition`/`AbsoluteSize` and confirm it lies inside `workspace.CurrentCamera.ViewportSize` (convert with `screenTop/screenBottom`), that labels' `TextBounds` aren't tiny inside big boxes, and that the menu sits above `TouchGui…ThumbstickStart` and the travel row left of `JumpButton`.
7. **Known MCP limits**: mouse clicks don't reach the game while the device emulator is on (tap-test by hand, or fire the `Activated` handler logic from `execute_luau`); emulator screenshots don't render the 3D world or ViewportFrames; `execute_luau` connections die when the call returns (store captured values as attributes); moving the camera cancels ProximityPrompt holds.
8. **Spec**: run `tests/UIManager.spec.lua` with the template's TestRunner.
9. **LayoutCheck**: `template/tools/LayoutCheck.lua` `sweep()` at each size (from a temporary LocalScript in `.sandbox/` for `watch()`: a loop started from `execute_luau` stops when the call returns).
10. **Gamepad**: the MCP sends gamepad buttons as keyboard events, so first `DevCommand:Invoke("Gamepad", nil, "on")` on the Server. Then send `ButtonSelect` with `user_keyboard_input`: `GuiService.SelectedObject` is the first menu tile and the ring is drawn round it (`screen_capture`). Open a window from a tile (`UIManager.open`): the focus is on its first button. `ButtonB` closes it and the focus is back on the tile; `ButtonB` again clears it. For a ten-foot screen, emulate `"xbox"` or `"ps5"` (`StudioDeviceSimulatorService:SetDeviceAsync`, see `roblox-lessons` studio-mcp): the dock moves 5 % in, and a `LayoutCheck` run holds text to 18 px at 1080p. Stick and D-pad navigation between buttons are Roblox's own and need a real controller.

**Verified on 2026-12-01** (template look) in the hub sandbox (fresh Baseplate, Rojo 34873, every system installed plus a temporary gallery of the template pieces): 155 specs pass; LayoutCheck finds nothing on the HUD or any window at 749 x 388 (phone), 1375 x 1032 (tablet), 1366 x 768, 1920 x 1080 and 2560 x 1080 (the last two custom emulator devices, see `roblox-lessons` studio-mcp); screenshots above. With the emulator off, real mouse clicks opened Settings and turned MUSIC and SFX off and on (`SoundService.Music` and `SFX` volume 0, then 1), the X closed it, and hovering a menu icon and a status icon showed the template's tooltips (one and two lines). The Robux glyph draws in Fredoka One.

**Gamepad verified on 2026-12-06** in the same sandbox (fresh Baseplate, Rojo 34873, every system installed, gamepad forced on with `DevCommand Gamepad`, buttons sent as key codes): View ringed the first menu tile (screenshot above). The Codes window opened with the focus on REDEEM and its X showing the B button. B closed it and the focus went back to the Gift tile; B again cleared it. The wheel with no spins opened on the first pack, and B closed it. The offline popup took the focus on COLLECT and kept it through B and View; once it was collected the focus cleared. With the gamepad off, the X letter came back and the focus cleared. On the `"xbox"` emulator screen (1919 x 1079, ten-foot): the menu and travel docks sat 95 px in from the sides and 53 px up from the bottom; the wheel's odds were 95 px in; the guide read "Move with the left stick"; `LayoutCheck.sweep()` flagged nothing at the TV minimum (18 px at 1080p). 163 specs pass. **Not checked:** a real controller (Roblox's own stick and D-pad navigation, A on the focused button), a real console or TV.

## 7. Origin

Extracted from a shipped game's `src`:

| Kit file | Source | Changes |
| --- | --- | --- |
| `UIStyle.lua` | `client/UIStyle.lua` | `topLane` no longer looks up `EggCarryGui.EggCard`; it takes `(gap, extraCards?)` and narrows around cards registered with the new `registerSideCard`. New `registerTopCard` + `topLaneY` replace hard-coded `CoinDisplay.Footprint` / `ServerEventBanner.Banner` lookups. Everything else identical. |
| `UIManager.lua`, `Notice.lua`, `Icons.lua` | `shared/UIManager.lua`, `client/Notice.lua`, `shared/Icons.lua` | Unchanged. |
| `Effects.lua` | `client/Effects.lua` | Coin target is `setCurrencyTarget(guiObject)` instead of `PlayerGui.CoinDisplay.Panel`; with no target, coins pop at the source. `FlyCoins` gained an optional `text`. Bump uses a named `BumpScale`. The coin image comes from `UIConfig.Currency.icon`. The target centre goes through `CenterOf` (inset-correct for either kind of ScreenGui). |
| `SoundFX.lua` | `client/SoundFX.lua` | Dropped `dig`, `dig2`, `roar`; `rebirth` renamed `fanfare`. Music and ambience moved to `UIConfig.Music`; `UIConfig.Sounds` merges extra entries. |
| `Music.client.lua` | `client/Music.client.lua` | Reads `UIConfig.Music` (enable, mute tile, order, tracks, optional ambience). |
| `LoadingScreen.client.lua` | `client/LoadingScreen.client.lua` | Wait list (events with optional re-pull request, and Player attributes), title, icon, colours and timeout come from `UIConfig`; remotes resolved through core `Remotes`. |
| `CurrencyDisplay.client.lua` | `client/CoinDisplay.client.lua` | Reads the `Currency` / `IncomePerSecond` Player attributes instead of the original game's remotes and client-side CPS math; ScreenGui renamed `CurrencyDisplay`; registers its `Footprint` as a top card and its `Panel` as the Effects target; the income pill hides when there is no income attribute. |

**2026-12-22:** `Motion.lua`, from a game's UI animation pass. New here: the presets themselves skip the movement when the player has reduced motion on, instead of leaving that check to each caller. Run in Studio on 2026-12-29: `pulse`, `pulseTimes`, `nudge`, `flash`, `dealIn` and `shine` moved as described and ended where they began. `countUp` ended on its number, a newer count won and `cancel()` held; `stagger` kept its gaps. With `Motion.reduced()` made to return true, nothing moved and counts jumped to the end; Roblox's own setting was not switched.

**2026-12-06:** gamepad and TV support (`Gamepad.lua`, `UIConfig.Gamepad`, and in `UIStyle`: `glyph`, `focusRing`, `safeEdge`, window registration, `hudButton` `pad`), ported from a second game's console pass; the wheel, the offline popup and the guide strip use it. Nothing was renamed or removed.

**2026-12-01:** `UIStyle`, `CurrencyDisplay`, `Notice`, `LoadingScreen`, `Music` and `UIConfig` were restyled to the simulator-template look (see "The look"). Every earlier function and returned field still works; new ones were added, none renamed.
