---
name: studio-test-window
description: Testing in a Roblox Studio window of the agent's own, beside the maintainer's. Several Studio windows can run at once and every Studio MCP call names one by studio_id, so an agent can build a local place with rojo build, open it, playtest, screenshot, film and close it without a Rojo connection or a turn in a testing queue. Use when a change needs a Studio test and the maintainer's window is busy or belongs to another project, when parallel sessions each need Studio, for tests on a baseplate or sandbox place, for unattended testing, or when screenshots come back blank or time out.
---

# A Studio window of your own

One Studio window is not a limit. Each MCP call takes a `studio_id`, so you can test in your own window while the maintainer works in theirs.

**Proven:** a small local place (every hub system on a baseplate) played, captured and filmed beside a game's open window, 1.9 GB to open and about 2.5 GB in Play. **Not proven:** a second copy of a large game, two windows filmed at the same time.

## Steps

1. **Build a place.** `rojo build -o Test.rbxl` in a scratch copy of the project, not in the repo. In its project file add an anchored baseplate, a `SpawnLocation` and `Lighting` with `"Technology": "ShadowMap"`. Without that last one Studio opens with a "Lighting Technology Migration" notice over the window (harmless: Continue). Put stand-in product ids there, never in the repo.
2. **Check first:** `scripts/test-studio.ps1 check`. Too little memory, or a render running: don't open. Finish the headless work and ask the maintainer to free memory. Never close their programs.
3. **List the Studios** (`list_roblox_studios`) and note the ids that are not yours.
4. **Open it:** `test-studio.ps1 open -Place Test.rbxl`, which prints the process id. List again: the new entry with your file name is your `studio_id`. It can take 20 seconds to appear. Use it on **every** call.
5. **Start the guard** in the background: `test-studio.ps1 guard -Place Test.rbxl -Id <pid>`. It closes your window, and only yours, if memory runs out.
6. **Play and test.** After a code change, stop, rebuild and reopen, or change the script's `Source` in your window's Edit view and play again. There is no Rojo connection.
7. **Close it:** `test-studio.ps1 close -Place Test.rbxl -Id <pid>`. Don't save it or publish it to Roblox. Put the device emulator back first (`SetDeviceAsync("default")`).

Run the script with `powershell -NoProfile -ExecutionPolicy Bypass -File <path>`. It is Windows only. Opening, guarding and closing are tested beside a game's open window, and so are its refusals (too little memory, a process that is not the test window). The guard closing a window because memory ran out is not.

## Reaching the game's real APIs

Code sent with `execute_luau` has its own `shared` table and its own copies of modules. `require(UIManager).open(...)` there opens nothing. In the test place only, add this server script and set `ServerScriptService.LoadStringEnabled` in the project file:

```lua
local probe = Instance.new("BindableFunction")
probe.Name = "Probe"
probe.OnInvoke = function(source)
	local run, problem = loadstring(source)
	if not run then return "compile: " .. tostring(problem) end
	return select(2, pcall(run))
end
probe.Parent = game:GetService("ServerStorage")
```

Then on the Server: `game.ServerStorage.Probe:Invoke([[ return shared.EconomyAPI.GetBalance(game.Players:GetPlayers()[1]) ]])`. To open a client window, have the server send the remote the game itself uses.

This never belongs in the repo or a published place: it runs any code it is given.

## When the picture is blank

`screen_capture` times out, the viewport is 1 x 1, or `RenderStepped` never fires:

| Cause | Tell | Do |
| --- | --- | --- |
| The display is asleep | Your window is in front and still draws nothing, even in Edit; no input for minutes | Ask the maintainer to wake it or keep it on. Server tests still work meanwhile |
| Another window covers it | A live GUI over a black world | Ask for it to be brought to the front |
| It is minimised | | Same |

So only one window at a time can be captured or filmed. Server-side tests need no picture and can run in any of them.

## Parallel sessions

- Each session can have its own window and id, as far as memory goes: count about 2.5 GB for a small place, and 2 to 4.5 GB for a full game.
- What needs the maintainer's own window still queues: place-file content, a multi-client Test session, anything saved or published.
- What needs no Studio at all is cheaper elsewhere: specs under Lune, server scripts in a headless runner.
