# UI lessons

## Text
- **`TextWrapped = false` switches `TextScaled` off.** Order matters: set `TextWrapped` first, `TextScaled` last. Symptom: labels stuck at a tiny fixed `TextSize` (e.g. 8 px) inside a big box. Check `TextBounds` vs `AbsoluteSize`.
- Pair `TextScaled` with a `UITextSizeConstraint` (MaxTextSize) so text doesn't balloon on big screens.
- Cartoon fonts (e.g. LuckiestGuy, FredokaOne) stream in after join. Hide the loading screen only after `ContentProvider:PreloadAsync` on labels using them, or every label flashes in the default font.
- Glyphs like ✓ may be missing from cartoon fonts; use a font that has them (GothamBold) for those labels.
- Roblox draws emoji with its own set, the same on every device, so emoji make usable placeholder icons with no upload.
- A long word in a narrow button shrinks to ~9 px under `TextScaled`; shorten the word ("Camo", "Swipe") rather than accept it.

## Positions and insets
- `GuiObject.AbsolutePosition` is measured from **below the top bar** (`GuiService:GetGuiInset().Y`, ~58 px on phones, ~36 on desktop) **for every ScreenGui** — measured on an iPhone 14 emulator: an `IgnoreGuiInset = true` ScreenGui reports its canvas at `AbsolutePosition.Y = -58`, a normal one at `0`. So screen Y = `AbsolutePosition.Y + inset`, always. Offsets you set inside an `IgnoreGuiInset` gui are screen pixels; offsets inside a normal gui start below the bar. Converting one into the other without the inset misplaces things by ~58 px (cards overlapping the coin counter). Simplest: make every ScreenGui `IgnoreGuiInset = true`, convert AbsolutePosition with `+ inset`, and keep content below the top bar yourself.
- `GetGuiInset()` can read 0 right after join; re-apply layout periodically or on change.

## Sizing
- Prefer scale sizes + `UIAspectRatioConstraint`. But **`AspectType.FitWithinMaxSize` only shrinks**: a row sized `(1, 0, 0, 0)` stays 0 tall. Use `ScaleWithParentSize` (dominant axis Width) when the other axis is zero, and on `UIGridLayout` cells.
- **`AutomaticCanvasSize` undercounts aspect-sized children** → the last rows of a ScrollingFrame are unreachable. Set `CanvasSize` from `layout.AbsoluteContentSize` on its change signal (+ a little padding).
- A `UIScale` used for a pop-in tween fights a `UIScale` used for fit-to-screen. Keep them separate (named) or make the pop end at the fitted scale.
- **"Phone" = a viewport under ~520 px high**, whatever its width; everything else can share one scale-with-cap layout.
- Desktop-sized offset panels (e.g. 820×480) overflow an iPhone 14 landscape (~749×367 usable). Size windows from the screen with a max-size cap.

## Phones (touch)
- Roblox's thumbstick sits bottom-left and the jump button bottom-right — exactly where HUD menus and travel rows usually go. With a visible `PlayerGui.TouchGui`: keep HUD above `ThumbstickStart` and left of `JumpButton` (read their AbsolutePosition at runtime).
- Roblox's chat button sits top-left under the top bar; on desktop Roblox's player list owns the top-right corner.
- The top-bar strip has free room in the middle on a phone (Roblox's own buttons ended at x ≈ 200 on a 749 px wide phone): a coin counter fits there and saves height. Measure Roblox's buttons from `CoreGui.TopBarApp` at runtime rather than trusting a number.
- Touch buttons at least ~46 px, close buttons never under 44 px. With touch controls, split an action row: main actions left of the jump button, toggles in a row above it.
- MCP mouse clicks don't reach the game while Studio's device emulator is on — ask the maintainer to tap-test; screenshots also don't render the 3D world/ViewportFrames in emulation.

## Checking layouts by script
A Studio-only audit that walks every screen (menu, HUD with everything showing, each window and tab, death screen) and re-runs whenever the viewport size changes caught most phone bugs before anyone looked. Flags that earned their place: text under 11 px, text that doesn't fit, buttons under 44 px, anything off screen, text or buttons under the thumbstick, the jump button or Roblox's top-bar buttons, overlapping text, overlapping blocks. Report rectangles in GUI space, and strip non-ASCII before returning reports through the MCP (`studio-mcp.md`).

## Layering (DisplayOrder) that worked
HUD 2–4 · modal windows 5 · notices/dialogue 6 · celebration reveals 7 · tutorial 9 · screen effects 20 · loading 100. Toasts that explain a refusal ("not available in your region") must draw above the window that triggered them.

## Live-updating UI
- Rebuilding a list on every server push restarts every progress-bar tween from empty (visible flicker once per second). Build rows once, update them in place.
- Buttons that wait on the server should show a pending label ("REBIRTHING...") — showing the "not eligible" text while waiting reads as a bug.
- `Active = false` doesn't stop `Activated`; also set `Interactable = false`, and still check eligibility in the handler.
- Free-strip placement: banners/toasts should fit the gap between side menus and side cards rather than a fixed % width.
- **One panel stack:** register every window with it so only one is open, and each closes by its X, Escape and another window opening. Side cards (minimap, trackers) register too, so top-centre lines keep clear of them.
- A full-screen dim behind a window should not take input (`Active = false`, no buttons) when the game keeps playing behind it.
- **Give the result first, then animate:** a wheel or reveal runs to the outcome the server already granted, so closing or skipping it changes nothing; hold the coin counter's update until the animation ends, with a timeout.
- A player-only 3D preview (the character on a menu card): the server parks a built model under that player's `PlayerGui` (it replicates only to them) and the client clones it into a `ViewportFrame`, fitting the camera to the visible parts, not an invisible root.

## Gamepad and TV
- **Nothing is focused when a window opens**, so a gamepad can do nothing in it. Set `GuiService.SelectedObject` to its main button one frame after it shows (its contents lay out a frame late), keep the focus in with `SelectionGroup` and every `SelectionBehavior*` set to `Stop`, and put it back on the HUD tile it came from when the window closes. One module that every window registers with keeps this in one place (the hub's `ui/kit` `Gamepad`).
- **When the focused object hides, Roblox picks the nearest selectable**, often a ScrollingFrame or a HUD tile. A window that covers the focused HUD tile then opens with the focus on a list, and a closed popup hands it to a random tile. Keep a focus on open only if it is a button inside the new window; on close, keep it only if it lies in another open window.
- A screen that slides or pops its buttons in can lose the focus on the way: focus its main button again once the animation has settled, unless the player has pressed something since.
- **`PlayerGui.SelectionImageObject` ignores `AnchorPoint`**: an anchored ring is drawn half a button off. Place it with `Position = fromOffset(-5, -5)` and `Size = UDim2.new(1, 10, 1, 10)`.
- Turn off `GuiService.AutoSelectGuiEnabled` and make Select (View) the game's own: Roblox's default lands on whatever selectable it finds first.
- Buttons that have a gamepad button of their own (bite, ability) should be `Selectable = false` and show that button's picture (`UserInputService:GetImageForKeyCode`, Xbox or PlayStation art); a window's X likewise, with B's picture, since B closes it.
- `GetStringForKeyCode(Enum.KeyCode.ButtonA)` returns `"ButtonCross"` on a PlayStation controller: use it to say "R2" instead of "RT" in texts.
- While a window is open or anything is focused, game controls on face buttons and triggers must stand down, or A on a shop button also jumps.
- **TV:** no text under 18 px at 1080p; `GuiService:IsTenFootInterface()` is true on consoles. Keep the HUD 5 % in from each edge (the title-safe area). `TextScaled` text grows only where its box has room, so raising caps alone is safe. A fixed `TextSize` under a `UIScale` is drawn at `TextSize x Scale`: a layout audit must multiply.

## Menus with no character
A main menu shown before the player has a character hits two engine behaviours:
- **Nothing streams in for a player with no character** (StreamingEnabled) unless `Player.ReplicationFocus` is set on the server, e.g. to a part where the menu camera circles.
- **Roblox's default loading screen stays up** (a dark full-screen cover for up to ~30 s) while the player has no character; it looked like the menu drawing a dark background. Call `ReplicatedFirst:RemoveDefaultLoadingScreen()` from the client once your own loading screen is up.
- When leaving the menu, hand the camera back behind the new character and set `CameraSubject` again: the old subject died with the previous character, and the menu's orbit direction can leave the first objective behind the camera.
- Every test harness then has to press Play first: make that one call in the dev tools.

## Painted maps and minimaps
- Route everything placed or turned through one pure `toUV(x, z)` and `heading(look)`, with the painting's orientation as one `ROTATION` setting: a painting with names painted in can't be turned, so the mapping turns instead.
- Calibrate a painting with three numbers: the island's centre (u, v) and the coast's radius, as fractions of the image width. Walking in from the sea along 360 rays to the first land pixel and fitting a circle gives them; an image editor's ellipse tool gives the same. Verify by standing on each area's centre.
- Roblox stores uploaded images at most 1024 px a side; a 500 px painting is visibly soft on a full-screen map on tablets and desktops.
- A minimap that draws enemies or NPCs is a radar and changes the game; drawing only the player and teammates keeps it a map.

## 3D views behind a HUD
- **A perspective camera can't put its subject off-centre.** Turning the camera to dodge a side panel shows round things (a porthole) from the side; sliding it skews them, except when looking almost straight down at a flat surface. Lay HUD columns out symmetrically around the 3D subject (one each side), and keep sliding for steep top-down views only.
- Squeezing a row of buttons beside a title in a slim column shrank them to 16 px on a phone. Give round buttons a row of their own when a column gets narrow, and check `AbsoluteSize` on the phone emulator (at least ~30 px).
- When a camera follows the turn after a delay, a fast reply from the other side resets the delay and the player never sees the incoming shot land. Show the board each shot lands on first, then follow the turn.
