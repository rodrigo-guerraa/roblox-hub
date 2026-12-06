--!strict
-- Console support: which device the player last used, the button map, button names and pictures, and the
-- gamepad focus for every screen. Screens call `register` (UIStyle.window already does); the HUD menu is
-- `setHud`. Buttons and TV settings live in UIConfig.Gamepad.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local UIConfig = require(ReplicatedStorage:WaitForChild("UIConfig")) :: any

local config = UIConfig.Gamepad or {}

local Gamepad = {}

-- what each button does: `move` and `jump` are Roblox's own controls, `back` and `hud` the kit's, the rest the
-- game's (UIConfig.Gamepad.buttons); texts name them as {action} (`format`)
Gamepad.Buttons = {
	move = Enum.KeyCode.Thumbstick1,
	jump = Enum.KeyCode.ButtonA,
	back = Enum.KeyCode.ButtonB,
	hud = Enum.KeyCode.ButtonSelect,
} :: { [string]: Enum.KeyCode }
for action, keyCode in config.buttons or {} do
	Gamepad.Buttons[action] = keyCode
end

-- a keyboard shortcut that opens a screen, and the gamepad button that does the same (UIStyle.onKey)
Gamepad.KeyAliases = (config.keyAliases or {}) :: { [Enum.KeyCode]: Enum.KeyCode }

Gamepad.tenFoot = GuiService:IsTenFootInterface()

local XBOX = {
	ButtonA = "A",
	ButtonB = "B",
	ButtonX = "X",
	ButtonY = "Y",
	ButtonL1 = "LB",
	ButtonR1 = "RB",
	ButtonL2 = "LT",
	ButtonR2 = "RT",
	ButtonL3 = "LS",
	ButtonR3 = "RS",
	ButtonSelect = "View",
	ButtonStart = "Menu",
	Thumbstick1 = "the left stick",
	Thumbstick2 = "the right stick",
	DPadUp = "D-pad up",
	DPadDown = "D-pad down",
	DPadLeft = "D-pad left",
	DPadRight = "D-pad right",
}
local PLAYSTATION = {
	ButtonA = "Cross",
	ButtonB = "Circle",
	ButtonX = "Square",
	ButtonY = "Triangle",
	ButtonL1 = "L1",
	ButtonR1 = "R1",
	ButtonL2 = "L2",
	ButtonR2 = "R2",
	ButtonL3 = "L3",
	ButtonR3 = "R3",
	ButtonSelect = "Touchpad",
	ButtonStart = "Options",
}

local activeNow = false
local forced: boolean? = nil
local changedEvent = Instance.new("BindableEvent")
Gamepad.changed = changedEvent.Event

local function isGamepadType(inputType: Enum.UserInputType): boolean
	return string.find(inputType.Name, "^Gamepad") ~= nil
end

-- the types that mean the player put the gamepad down; the rest (focus, text input) say nothing
local OTHER = {
	[Enum.UserInputType.Keyboard] = true,
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.MouseButton2] = true,
	[Enum.UserInputType.MouseButton3] = true,
	[Enum.UserInputType.MouseWheel] = true,
	[Enum.UserInputType.MouseMovement] = true,
	[Enum.UserInputType.Touch] = true,
}

function Gamepad.active(): boolean
	if forced ~= nil then
		return forced
	end
	return activeNow
end

function Gamepad.isGamepadKey(keyCode: Enum.KeyCode): boolean
	local name = keyCode.Name
	return string.find(name, "^Button") ~= nil
		or string.find(name, "^DPad") ~= nil
		or string.find(name, "^Thumbstick") ~= nil
end

local function playStation(): boolean
	local ok, name = pcall(UserInputService.GetStringForKeyCode, UserInputService, Enum.KeyCode.ButtonA)
	return ok and name == "ButtonCross"
end

-- the button's name on this player's controller ("RT" on an Xbox pad, "R2" on a PlayStation one)
function Gamepad.name(keyCode: Enum.KeyCode): string
	local names = if playStation() then PLAYSTATION else XBOX
	return (names :: any)[keyCode.Name] or (XBOX :: any)[keyCode.Name] or keyCode.Name
end

-- "Hold {run} to run": each {action} becomes the name of the button mapped to it in Buttons
function Gamepad.format(text: string): string
	return (
		string.gsub(text, "{(%w+)}", function(action)
			local keyCode = Gamepad.Buttons[action]
			return if keyCode then Gamepad.name(keyCode) else "{" .. action .. "}"
		end)
	)
end

-- the controller's own picture of the button, Xbox or PlayStation
function Gamepad.image(keyCode: Enum.KeyCode): string
	local ok, image = pcall(UserInputService.GetImageForKeyCode, UserInputService, keyCode)
	return if ok and type(image) == "string" then image else ""
end

local function shownOnScreen(object: GuiObject): boolean
	if not object.Parent or not object.Visible then
		return false
	end
	local gui = object:FindFirstAncestorWhichIsA("LayerCollector")
	if not gui or not gui.Enabled then
		return false
	end
	local parent: Instance? = object.Parent
	while parent and parent ~= gui do
		if parent:IsA("GuiObject") and not parent.Visible then
			return false
		end
		parent = parent.Parent
	end
	return true
end
Gamepad.shown = shownOnScreen

local function selectable(object: Instance?): boolean
	return object ~= nil
		and object:IsA("GuiObject")
		and object.Selectable
		and object.Interactable
		and shownOnScreen(object)
end

-- the first control a player would read in `root`: top to bottom, then left to right
function Gamepad.firstIn(root: Instance): GuiObject?
	local best: GuiObject? = nil
	for _, object in root:GetDescendants() do
		if object:IsA("GuiButton") and selectable(object) then
			if
				not best
				or object.AbsolutePosition.Y < best.AbsolutePosition.Y - 4
				or (
					math.abs(object.AbsolutePosition.Y - best.AbsolutePosition.Y) <= 4
					and object.AbsolutePosition.X < best.AbsolutePosition.X
				)
			then
				best = object
			end
		end
	end
	return best
end

function Gamepad.focus(object: GuiObject?)
	if Gamepad.active() and object and selectable(object) then
		GuiService.SelectedObject = object
	end
end

export type Options = {
	-- the screen is open while this object is visible (and its gui enabled)
	root: GuiObject,
	-- the control that takes the focus when it opens; the first button inside `root` when nil
	focus: (() -> GuiObject?)?,
	-- what B does; a screen without it cannot be closed, and keeps the focus instead
	close: (() -> ())?,
	-- the frame the focus is kept inside (defaults to `root`); `free` keeps nothing in
	trap: GuiObject?,
	free: boolean?,
	-- false: opening it does not take the focus from the game (an invitation); View goes to it first
	modal: boolean?,
}

type Layer = Options & { name: string, openedAt: number, open: boolean, previous: GuiObject? }

local layers: { [string]: Layer } = {}
-- how long a screen's opening animation may take
local SETTLE = 0.5
local lastPressAt = -math.huge
local droppedAt = -math.huge
-- the HUD control that last had the focus, and when it lost it (a window covering it moves the focus)
local lastHud: GuiObject? = nil
local lastHudAt = -math.huge
local hudRoot: Instance? = nil
local hudFocus: (() -> GuiObject?)? = nil

local function isOpen(layer: Layer): boolean
	return shownOnScreen(layer.root) and not layer.root:GetAttribute("Closing")
end

-- the modal screen opened last that is still up (or, with `prompts`, the last screen that is not modal)
local function top(prompts: boolean?): Layer?
	local best: Layer? = nil
	for _, layer in layers do
		if (layer.modal ~= false) == not prompts and layer.open and isOpen(layer) then
			if not best or layer.openedAt > best.openedAt then
				best = layer
			end
		end
	end
	return best
end

-- the name of the screen that owns the focus, or nil while playing
function Gamepad.top(): string?
	local layer = top()
	return layer and layer.name
end

local function defaultFor(layer: Layer): GuiObject?
	local chosen = if layer.focus then layer.focus() else nil
	if chosen and selectable(chosen) then
		return chosen
	end
	return Gamepad.firstIn(layer.trap or layer.root)
end

local function focusLayer(layer: Layer)
	local object = defaultFor(layer)
	if object then
		Gamepad.focus(object)
	end
end

local function inside(object: Instance?, root: Instance?): boolean
	return object ~= nil and root ~= nil and object:IsDescendantOf(root)
end

local function trap(frame: GuiObject)
	frame.SelectionGroup = true
	frame.SelectionBehaviorUp = Enum.SelectionBehavior.Stop
	frame.SelectionBehaviorDown = Enum.SelectionBehavior.Stop
	frame.SelectionBehaviorLeft = Enum.SelectionBehavior.Stop
	frame.SelectionBehaviorRight = Enum.SelectionBehavior.Stop
end

local function onOpened(layer: Layer)
	layer.open = true
	layer.openedAt = os.clock()
	local selected = GuiService.SelectedObject
	layer.previous = if inside(selected, hudRoot)
		then selected
		elseif os.clock() - lastHudAt < 0.25 then lastHud
		else nil
	if layer.modal ~= false and Gamepad.active() then
		-- a window lays its contents out a frame after it shows
		task.defer(function()
			RunService.Heartbeat:Wait()
			-- a button the screen focused itself stays; anything else (Roblox re-picks the nearest selectable,
			-- often a list, when the HUD tile that had the focus is covered) gives way to the main button
			local now = GuiService.SelectedObject
			local kept = now ~= nil and now:IsA("GuiButton") and inside(now, layer.root)
			if layer.open and isOpen(layer) and not kept then
				focusLayer(layer)
			end
			-- a screen that slides or pops its buttons in can lose the focus to Roblox on the way: once it has
			-- settled, the main button gets it back unless the player has moved it since
			local opened = layer.openedAt
			task.wait(SETTLE)
			if layer.open and layer.openedAt == opened and isOpen(layer) and lastPressAt < opened then
				local want = defaultFor(layer)
				if want and GuiService.SelectedObject ~= want then
					Gamepad.focus(want)
				end
			end
		end)
	end
end

local function onClosed(layer: Layer)
	if not layer.open then
		return
	end
	layer.open = false
	-- a focus in another open screen stays; one Roblox picked on the HUD as this screen hid does not
	local selected = GuiService.SelectedObject
	if selected and not inside(selected, layer.root) and selectable(selected) then
		for _, other in layers do
			if other ~= layer and other.open and isOpen(other) and inside(selected, other.root) then
				return
			end
		end
	end
	local next = top()
	local previous = layer.previous
	layer.previous = nil
	if next then
		focusLayer(next)
		return
	end
	GuiService.SelectedObject = nil
	if previous and Gamepad.active() then
		-- the tile shows again once the window is gone
		task.spawn(function()
			for _ = 1, 30 do
				if top() or GuiService.SelectedObject ~= nil then
					return
				end
				if selectable(previous) then
					GuiService.SelectedObject = previous
					return
				end
				RunService.Heartbeat:Wait()
			end
		end)
	end
end

-- registering a name again (a popup rebuilt each time it shows) replaces the old screen
function Gamepad.register(name: string, options: Options)
	local old = layers[name]
	if old and old.open then
		old.open = false
	end
	local layer = options :: Layer
	layer.name = name
	layer.openedAt = 0
	layer.open = false
	layers[name] = layer
	if layer.modal ~= false and not layer.free then
		trap(layer.trap or layer.root)
	end
	local function check()
		if layers[name] ~= layer then
			return
		end
		local now = isOpen(layer)
		if now and not layer.open then
			onOpened(layer)
		elseif not now and layer.open then
			onClosed(layer)
		end
	end
	local watched: { Instance } = {}
	local object: Instance? = layer.root
	while object and not object:IsA("LayerCollector") do
		table.insert(watched, object)
		object = object.Parent
	end
	for _, each in watched do
		if each:IsA("GuiObject") then
			each:GetPropertyChangedSignal("Visible"):Connect(check)
		end
	end
	if object and object:IsA("LayerCollector") then
		object:GetPropertyChangedSignal("Enabled"):Connect(check)
	end
	layer.root:GetAttributeChangedSignal("Closing"):Connect(check)
	layer.root.AncestryChanged:Connect(check)
	task.defer(check)
end

-- the HUD menu that View focuses
function Gamepad.setHud(root: Instance, focus: (() -> GuiObject?)?)
	hudRoot = root
	hudFocus = focus
end

local function focusHud()
	local object = if hudFocus then hudFocus() else nil
	if not selectable(object) and hudRoot then
		object = Gamepad.firstIn(hudRoot)
	end
	Gamepad.focus(object)
end

-- true while the screen owns the gamepad's buttons: a window is up or something has the focus. Game controls
-- bound to face buttons and triggers check it so A on a shop button does not also jump or attack.
function Gamepad.busy(): boolean
	return GuiService.SelectedObject ~= nil or top() ~= nil
end

-- Studio only: forces the gamepad state (true / false; nil follows the real device), because the Studio MCP
-- sends gamepad buttons as keyboard events and the last input type never becomes a gamepad
function Gamepad.setActive(on: boolean?)
	if not RunService:IsStudio() then
		return
	end
	forced = on
	changedEvent:Fire(Gamepad.active())
	if on then
		local layer = top()
		if layer then
			focusLayer(layer)
		end
	elseif on == false then
		GuiService.SelectedObject = nil
	end
end

local function setActive(on: boolean)
	if on == activeNow then
		return
	end
	activeNow = on
	if forced ~= nil then
		return
	end
	changedEvent:Fire(on)
	if on then
		local layer = top()
		if layer and not inside(GuiService.SelectedObject, layer.root) then
			focusLayer(layer)
		end
	elseif GuiService.SelectedObject then
		GuiService.SelectedObject = nil
	end
end

local function noteInput(inputType: Enum.UserInputType)
	if isGamepadType(inputType) then
		setActive(true)
	elseif OTHER[inputType] then
		setActive(false)
	end
end

-- View is the game's own: it lands on the HUD menu, not on whatever Roblox would find first
GuiService.AutoSelectGuiEnabled = false

UserInputService.LastInputTypeChanged:Connect(noteInput)
noteInput(UserInputService:GetLastInputType())

-- what B and View do; returns true when a screen used the press
function Gamepad.press(keyCode: Enum.KeyCode): boolean
	if keyCode == Gamepad.Buttons.back then
		local layer = top()
		if layer and layer.close then
			layer.close()
			return true
		end
		if layer then
			task.defer(focusLayer, layer)
			return true
		end
		local prompt = top(true)
		if prompt and prompt.close and inside(GuiService.SelectedObject, prompt.root) then
			prompt.close()
			return true
		end
		if GuiService.SelectedObject then
			GuiService.SelectedObject = nil
			return true
		end
		-- Roblox's own focus may have dropped the selection on this very press, before this runs
		return os.clock() - droppedAt < 0.1
	elseif keyCode == Gamepad.Buttons.hud then
		local layer = top()
		local prompt = top(true)
		if layer then
			focusLayer(layer)
		elseif GuiService.SelectedObject then
			GuiService.SelectedObject = nil
		elseif prompt then
			focusLayer(prompt)
		else
			focusHud()
		end
		return true
	end
	return false
end

local consumed: InputObject? = nil

UserInputService.InputBegan:Connect(function(input)
	if Gamepad.isGamepadKey(input.KeyCode) or isGamepadType(input.UserInputType) then
		lastPressAt = os.clock()
	end
	-- by the key code, not the device: the Studio MCP sends gamepad buttons as keyboard input
	if Gamepad.isGamepadKey(input.KeyCode) and Gamepad.press(input.KeyCode) then
		consumed = input
	end
end)

-- the stick moving the focus counts as the player choosing
UserInputService.InputChanged:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Thumbstick1 and input.Position.Magnitude > 0.5 then
		lastPressAt = os.clock()
	end
end)

-- whether a screen used this press (B closed a window): the game's own controls then leave it alone
function Gamepad.used(input: InputObject): boolean
	return consumed == input
end

-- a screen that cannot be closed keeps the focus if Roblox drops it
local holding: GuiObject? = nil
GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
	local selected = GuiService.SelectedObject
	if selected == nil then
		droppedAt = os.clock()
	end
	if inside(selected, hudRoot) then
		holding = selected
	elseif holding then
		lastHud = holding
		lastHudAt = os.clock()
		holding = nil
	end
	if GuiService.SelectedObject ~= nil or not Gamepad.active() then
		return
	end
	local layer = top()
	if layer and not layer.close then
		task.defer(function()
			if GuiService.SelectedObject == nil and top() == layer then
				focusLayer(layer)
			end
		end)
	end
end)

-- Studio only: tools/DevTools.lua `Gamepad` sets this attribute ("on", "off"; cleared = the real device)
if RunService:IsStudio() then
	local player = Players.LocalPlayer
	local function devState()
		local state = player:GetAttribute("DevGamepad")
		Gamepad.setActive(if state == "on" then true elseif state == "off" then false else nil)
	end
	player:GetAttributeChangedSignal("DevGamepad"):Connect(devState)
	if player:GetAttribute("DevGamepad") ~= nil then
		task.defer(devState)
	end
end

return Gamepad
