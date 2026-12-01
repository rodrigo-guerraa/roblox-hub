# Studio MCP and Rojo lessons

Studio has a **built-in** MCP server (Assistant settings). The standalone `Roblox/studio-rust-mcp-server` repo is archived. Tools used daily: `list_roblox_studios`, `get_studio_state`, `start_stop_play`, `get_console_output`, `execute_luau` (Edit / Server / Client datamodels), `screen_capture`, `user_mouse_input`, `character_navigation`, `search_asset`, `insert_asset`, `generate_mesh` (use `async`).

## Contexts
- `execute_luau` runs in a **plugin context**: its `shared` table and `require` cache are not the game's. To call a real server API (`shared.DataServiceAPI` etc.), create a temporary `Script` in ServerScriptService with `Source`, let it write results to its own attributes, read them, then `Destroy()` it.
- Plugin `require` caches the first load: `Clone()` a ModuleScript before requiring it to get fresh code. **A clone of a module that requires its siblings** (`script.Parent.X`) fails unless the clone is parented beside them first: clone, rename, parent next to the original, require, destroy.
- `require` of a game module from `execute_luau` gives a separate copy with its own state: calling a UI manager's `toggle` there does nothing. Change the real instances instead (set a window's `Visible`), or go through a Studio-only `BindableFunction` the game itself listens on.
- Connections made inside one `execute_luau` call die when it returns. For frame-driven checks across calls, use a temporary LocalScript driven by an attribute.
- **A loop started from `execute_luau` on the Client stops when the call returns**, so a tool that watches across calls (LayoutCheck's `watch()`) records only the first size. Start it from a temporary LocalScript in the game's synced client folder (in the hub: `.sandbox/src/client`) instead.
- **LocalScripts that `execute_luau` creates during Play never run** (a Script made on the Server datamodel does). Put temporary client code in a synced file before pressing Play.
- A call returning several values shows only the first — return one formatted string.
- **A returned string cut in the middle of a multi-byte character** (a middle dot, an emoji) makes the call time out instead of returning. Strip non-ASCII bytes (`s:gsub("[\128-\255]", "")`) from anything you return.
- Two `execute_luau` calls never run at the same time, but threads started with `task.spawn` keep running after a call returns: use one as a watcher that writes to an attribute.
- The studio id changes whenever Studio restarts: call `list_roblox_studios` first in every session.
- Setting `CameraType = Scriptable` is reset by the tool afterwards (it logs this). Setting `CurrentCamera.CFrame` once is overwritten by the game's camera on the next frame: to frame a shot, bind a temporary `RunService:BindToRenderStep(name, Enum.RenderPriority.Last.Value + 5, fn)` on the client that sets it every frame, then unbind.
- **A call that yields** (`task.wait`, `game:GetObjects`, `Players:CreateHumanoidModelFromDescription`) can come back as "Target is not reachable" while the code keeps running. Run long work in `task.spawn`, write the result to an attribute, and read it in a second call (then clear the attribute so it isn't saved with the place).

## Play sessions
- **Kicking the only player while Play is starting wedges `start_stop_play`** ("Start play hasn't finished yet"). The maintainer must press Play and Stop by hand once. Test join-time kicks by reading the DataStore from Edit instead.
- `screen_capture` during Play shows the player's own view; move the character/camera (from the Client datamodel) to frame a shot.
- `screen_capture` with `camera_position` cancels any ProximityPrompt hold.
- SurfaceGuis don't render in Edit-mode captures; Decals do.
- Prompts: trigger with `prompt:InputHoldBegin()` / `InputHoldEnd()` only after `ProximityPromptService.PromptShown` fired for it (move closer first).
- `user_mouse_input` with `instance_path` fails on names containing spaces (e.g. "Item ShopSlot") — click by coordinates instead (AbsolutePosition + the GUI inset).
- Clicks that land on CoreGui (e.g. a Roblox purchase dialog) are refused; read CoreGui texts from the Client datamodel to confirm dialogs (e.g. the favorite prompt, invite screen).
- Studio is treated as owning every gamepass if your code force-owns them in Studio — timings and offers differ from live.
- **Driving a character:** a scripted `Humanoid:MoveTo` on a player's character is cancelled by the default controls every frame; use `user_keyboard_input` (W, LeftShift) or `character_navigation`. To steer like a player, bind the test camera behind the character looking at the target and hold W; with a fixed camera direction, D walks it across the screen for a side view.
- Keys pressed with `keyDown` stay held across calls: always send the matching `keyUp`. A single call holding keys for more than ~50 s times out although the keys were sent: split long walks.
- Teleport with a raycast to the ground first: `PivotTo` below the Terrain surface drops the character through the world.
- **`GroupService:PromptJoinAsync` in a local Play shows nothing but leaves an invisible CoreGui overlay** (`FoundationOverlay.SafeAreaFrame`) over the middle of the screen: every later click there misses the game (a button never even reaches its hover state) until Play is stopped. Escape does not clear it. Test join prompts last, or not at all, in Studio.
- **Roblox's purchase prompt is CoreGui** and can't be clicked. Confirm it from its labels on the Client datamodel, then close it with Escape **twice** (the first closes the prompt and opens Roblox's menu, the second closes the menu).
- **Gamepad can't be tested through the MCP:** `user_keyboard_input` sends gamepad key codes as keyboard events, so the last input type never becomes a gamepad. Gamepad focus needs a real controller.
- Multi-client: the maintainer starts Test → Start Test Session; each window appears as its own studio id. `start_stop_play` is solo only.
- In a Test session the server window reports "Focused DataModel: Server" in `get_studio_state`; each client window is its own studio id, so drive and screenshot each player separately. Read `LocalPlayer.Name` to tell Player1 from Player2.
- `user_mouse_input` `x`/`y` are in GUI space (screen y minus the top-bar inset, 58 px), the same space as `AbsolutePosition` and `InputObject.Position`; `GetMouseLocation()` afterwards shows the screen point it really hit.
- **The Device Emulator can be switched from `execute_luau`** (undocumented): `game:GetService("StudioDeviceSimulatorService"):SetDeviceAsync("iphone_14")` (749 x 388 with touch controls), `"ipad_pro_M5_13in"`, `"hd_1080"`; custom sizes with `CreateDeviceAsync({Name, Width, Height, PixelDensity, DeviceForm})` and `RemoveDeviceAsync`. Set it in Edit before Play, or from the Client datamodel during Play. It **stays on in Play and swallows input** until `StopSimulationAsync()` (Client datamodel or Edit).
- **Under the Device Emulator, `user_mouse_input` clicks (by `instance_path` too) land on the wrong element** (a click on RANDOM pressed ROTATE). Drive the game through its remotes there and use the emulator for screenshots and `AbsoluteSize` reads only.
- **A covered or minimised Studio stops rendering:** `screen_capture` shows fresh GUI over a black 3D view, the client's `RenderStepped` never fires, and key presses and `character_navigation` then do nothing (screenshots of the GUI can still work). Don't debug the camera or the controls: ask the maintainer to bring Studio to the front.
- Studio throttles windows in the background (a client at ~15 fps; one 6-second sample read 15 fps and the next 59 with the same scene). Compare render CPU/GPU times, not frame rates, and measure real frame rates on a device. In a Test session every window but one is a background window.
- `upload_image` takes only http URLs: serve the file with `python -m http.server --bind 127.0.0.1`. The asset lands on the Studio user's own account, not the group that owns the game, so a group game may show it blank live: grant the experience access to the asset, or re-upload it under the group.
- `open_cloud_invoke` writes are limited by the scopes granted in Studio's Assistant settings (MCP permissions): a missing one fails with "Scope 'game-pass:write' has not been granted". Grant it there, or use the maintainer's own API key (`open-cloud.md`).

## Rojo
- Rojo doesn't auto-reconnect after Studio restarts; the maintainer clicks Connect in the plugin. **After a Test session ends the plugin can be left disconnected** too.
- Rojo syncs into the Edit datamodel only: a file changed during Play is not in the running game until Stop and Play.
- Before every Play, check the sync: compare a few scripts' `#Source` in Studio with `wc -c` of the files.
- After editing files, **wait for the sync** (poll a script's `Source` for the new text) before rebuilding or pressing Play, or you test stale code.
- Adding a new `$path` entry needs `rojo serve` restarted.
- **A script that rebuilds the served folder kills `rojo serve`** and drops the plugin (the hub's `scripts/check.sh` deletes and rebuilds `.sandbox/`). Run such checks before serving or after testing, never during; restarting the server needs the maintainer to click Connect again.
- Studio-made art lives in the place file: declare its folders with `$ignoreUnknownInstances: true` (a parent with `$path` deletes unknown children otherwise) and **save the place** after changes. Publishing from Studio is what ships code and art.
- For temporary Studio-only tweaks (e.g. shortening a timer to test it), edit the Studio copy of the source, not the repo, and restore it after.
