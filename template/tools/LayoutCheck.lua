--!strict
-- Studio-only layout audit (template tool, ServerStorage.Tools). It runs on the client, so park a
-- copy where the client can require it, then call it from the Studio MCP during Play:
--   Server:  game.ServerStorage.Tools.LayoutCheck:Clone().Parent = game.ReplicatedStorage
--   Client:  return require(game.ReplicatedStorage.LayoutCheck).run("hud")   what is on screen now
--   Client:  return require(game.ReplicatedStorage.LayoutCheck).sweep()      the HUD, then every window
--   Client:  require(game.ReplicatedStorage.LayoutCheck).watch()             sweep again after each size change
-- It flags text under 11 px, text that does not fit, buttons under 44 px, anything off screen, text or
-- buttons under the thumbstick, the jump button, Roblox's player list or its top-bar buttons, and
-- overlapping text and blocks. Rects are in gui space (AbsolutePosition: y = 0 is the bottom of the top bar).
-- On a console (or with LayoutCheck.tv = true) text is held to the TV minimum instead: 18 px at 1080p.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local TextService = game:GetService("TextService")

local MIN_TEXT = 11
local MIN_TOUCH = 44
local SKIP = { TouchGui = true, LayoutCheckGui = true, Freecam = true }

type Rect = { x: number, y: number, w: number, h: number }
type Block = { name: string, rect: Rect, modal: boolean }
type TextObject = TextLabel | TextButton | TextBox

local LayoutCheck = {}
LayoutCheck.tv = false

local function minText(): number
	if LayoutCheck.tv or GuiService:IsTenFootInterface() then
		local camera = workspace.CurrentCamera
		return math.floor(18 * (if camera then camera.ViewportSize.Y else 1080) / 1080 + 0.5)
	end
	return MIN_TEXT
end

local function rectOf(object: GuiObject): Rect
	local p, s = object.AbsolutePosition, object.AbsoluteSize
	return { x = p.X, y = p.Y, w = s.X, h = s.Y }
end

local function union(a: Rect?, b: Rect?): Rect?
	if not a or not b then
		return a or b
	end
	local x, y = math.min(a.x, b.x), math.min(a.y, b.y)
	return { x = x, y = y, w = math.max(a.x + a.w, b.x + b.w) - x, h = math.max(a.y + a.h, b.y + b.h) - y }
end

local function overlap(a: Rect, b: Rect): boolean
	local w = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
	local h = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
	return w > 2 and h > 2
end

-- something turned is not drawn where its AbsolutePosition says
local function turned(object: Instance): boolean
	local at: Instance? = object
	while at and not at:IsA("ScreenGui") do
		if at:IsA("GuiObject") and at.Rotation % 360 ~= 0 then
			return true
		end
		at = at.Parent
	end
	return false
end

local function show(r: Rect): string
	return string.format("%d,%d %dx%d", r.x, r.y, r.w, r.h)
end

local function asText(object: Instance): TextObject?
	if object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then
		if object.Text ~= "" and object.TextTransparency < 1 then
			return object
		end
	end
	return nil
end

local function textRect(label: TextObject): Rect
	local r, b = rectOf(label), label.TextBounds
	local x = r.x + (r.w - b.X) / 2
	if label.TextXAlignment == Enum.TextXAlignment.Left then
		x = r.x
	elseif label.TextXAlignment == Enum.TextXAlignment.Right then
		x = r.x + r.w - b.X
	end
	local y = r.y + (r.h - b.Y) / 2
	if label.TextYAlignment == Enum.TextYAlignment.Top then
		y = r.y
	elseif label.TextYAlignment == Enum.TextYAlignment.Bottom then
		y = r.y + r.h - b.Y
	end
	return { x = x, y = y, w = b.X, h = b.Y }
end

-- the UIScales above a label: a fixed TextSize is drawn that much bigger
local function drawnScale(label: Instance): number
	local scale = 1
	local object: Instance? = label
	-- a UIScale directly under the ScreenGui scales everything in it
	while object do
		for _, child in object:GetChildren() do
			if child:IsA("UIScale") then
				scale *= child.Scale
			end
		end
		object = if object:IsA("LayerCollector") then nil else object.Parent
	end
	return scale
end

-- the size TextScaled settled on: the largest one whose measured bounds fit the label's. TextSize and
-- TextBounds are before the UIScales above the label; the size returned is the one drawn on screen.
local function fontSize(label: TextObject): number
	local scale = drawnScale(label)
	if not label.TextScaled then
		return math.floor(label.TextSize * scale + 0.5)
	end
	local bounds = label.TextBounds
	if label.Font == Enum.Font.Unknown then
		return math.floor(bounds.Y * scale + 0.5)
	end
	local text = label.Text
	if label.RichText then
		text = (string.gsub(text, "<[^>]+>", ""))
	end
	local width = if label.TextWrapped then label.AbsoluteSize.X / scale else 1e5
	for size = math.min(100, math.ceil(bounds.Y) + 2), 1, -1 do
		local fit = TextService:GetTextSize(text, size, label.Font, Vector2.new(width, 1e5))
		if fit.Y <= bounds.Y + 0.5 and fit.X <= bounds.X + 2 then
			return math.floor(size * scale + 0.5)
		end
	end
	return 0
end

local function ownContent(object: GuiObject): Rect?
	local label = asText(object)
	if label then
		return if object.BackgroundTransparency < 1 then rectOf(object) else textRect(label)
	end
	if object.BackgroundTransparency < 1 or object:IsA("ViewportFrame") then
		return rectOf(object)
	end
	if (object:IsA("ImageLabel") or object:IsA("ImageButton")) and object.Image ~= "" then
		return rectOf(object)
	end
	return nil
end

local function visibleChildren(object: Instance): { GuiObject }
	local found = {}
	for _, child in object:GetChildren() do
		if child:IsA("GuiObject") and child.Visible and child.AbsoluteSize.X > 0 and child.AbsoluteSize.Y > 0 then
			table.insert(found, child)
		end
	end
	return found
end

local function spread(object: GuiObject): Rect?
	local total = ownContent(object)
	if object.ClipsDescendants and total then
		return total
	end
	for _, child in visibleChildren(object) do
		total = union(total, spread(child))
	end
	return total
end

local function collect(object: Instance, found: { GuiObject })
	for _, child in visibleChildren(object) do
		table.insert(found, child)
		collect(child, found)
	end
end

local function pathOf(object: Instance, gui: Instance): string
	local parts = {}
	local at: Instance? = object
	while at and at ~= gui do
		table.insert(parts, 1, at.Name)
		at = at.Parent
	end
	while #parts > 3 do
		table.remove(parts, 1)
	end
	return gui.Name .. ":" .. table.concat(parts, ".")
end

local function blocksOf(gui: ScreenGui, canvas: Rect, blocks: { Block })
	local function add(object: GuiObject, depth: number, modal: boolean)
		local r = rectOf(object)
		local big = r.w * r.h > 0.6 * canvas.w * canvas.h
		local children = visibleChildren(object)
		if depth < 2 and #children > 0 and (big or not ownContent(object)) then
			for _, child in children do
				add(child, depth + 1, modal or (big and object.BackgroundTransparency < 1))
			end
			return
		end
		local area = spread(object)
		if area then
			table.insert(blocks, { name = pathOf(object, gui), rect = area, modal = modal })
		end
	end
	for _, child in visibleChildren(gui) do
		add(child, 1, false)
	end
end

local function billboards(lines: { string })
	local camera = workspace.CurrentCamera
	local smallest: { [string]: number } = {}
	for _, board in workspace:GetDescendants() do
		if not board:IsA("BillboardGui") or not board.Enabled or board.AbsoluteSize.X <= 0 then
			continue
		end
		local anchor = board.Adornee or board.Parent
		local position = if anchor and anchor:IsA("BasePart") then anchor.Position else nil
		if not position or (camera.CFrame.Position - position).Magnitude > board.MaxDistance then
			continue
		end
		for _, item in board:GetDescendants() do
			local label = asText(item)
			if label and label.TextBounds.Y > 0 then
				local key =
					string.format("%s.%s %dx%d", board.Name, label.Name, board.AbsoluteSize.X, board.AbsoluteSize.Y)
				smallest[key] = math.min(smallest[key] or math.huge, fontSize(label))
			end
		end
	end
	for key, size in smallest do
		table.insert(
			lines,
			string.format("billboard %s text %d%s", key, size, if size < minText() then " SMALL" else "")
		)
	end
end

-- one audit of everything visible in PlayerGui (or of the one ScreenGui named `only`)
function LayoutCheck.run(label: string?, only: string?): string
	local player = Players.LocalPlayer :: Player
	local playerGui = player:WaitForChild("PlayerGui")
	local viewport = workspace.CurrentCamera.ViewportSize
	local touchGui = playerGui:FindFirstChild("TouchGui")
	local touch = if touchGui and touchGui:IsA("ScreenGui") and touchGui.Enabled then touchGui else nil

	local header =
		string.format("== %s %dx%d inset %d", label or "audit", viewport.X, viewport.Y, GuiService:GetGuiInset().Y)
	local avoid: { [string]: Rect } = {}
	if touch then
		local parts: { [string]: string } = { stick = "ThumbstickStart", jump = "JumpButton" }
		for key, name in parts do
			local object = touch:FindFirstChild(name, true)
			if object and object:IsA("GuiObject") and object.Visible then
				avoid[key] = rectOf(object)
				header ..= string.format(" %s %s", key, show(avoid[key]))
			end
		end
	end

	-- Roblox's player list (top right on desktops); only the Studio plugin context may look into CoreGui
	pcall(function()
		local list = game:GetService("CoreGui"):FindFirstChild("PlayerList")
		if list and list:IsA("ScreenGui") and list.Enabled then
			local area: Rect? = nil
			for _, child in visibleChildren(list) do
				area = union(area, spread(child))
			end
			if area and area.w > 0 and area.h > 0 then
				avoid.playerlist = area
				header ..= " playerlist " .. show(area)
			end
		end
	end)

	-- Roblox's own buttons in the top bar. The rest of that strip is free, so only what touches the
	-- buttons is flagged
	local topbarKnown = false
	pcall(function()
		local app = game:GetService("CoreGui"):FindFirstChild("TopBarApp")
		local area: Rect? = nil
		for _, item in if app then app:GetDescendants() else {} do
			if not item:IsA("GuiButton") or item.AbsoluteSize.X < 8 or item.AbsoluteSize.X > viewport.X * 0.5 then
				continue
			end
			local seen, at: Instance? = true, item
			while at and at ~= app do
				if at:IsA("GuiObject") and not at.Visible then
					seen = false
					break
				end
				at = at.Parent
			end
			if seen and item.AbsolutePosition.Y < 0 then
				area = union(area, rectOf(item))
			end
		end
		if area then
			topbarKnown = true
			avoid.topbar = { x = area.x - 8, y = area.y - 8, w = area.w + 16, h = area.h + 16 }
			header ..= " topbar " .. show(area)
		end
	end)

	local flags: { [string]: number } = {}
	local order: { string } = {}
	local function flag(kind: string, gui: Instance, object: Instance, detail: string)
		local line = string.format("%s %s %s", kind, pathOf(object, gui), detail)
		if not flags[line] then
			table.insert(order, line)
		end
		flags[line] = (flags[line] or 0) + 1
	end

	local blocks: { Block } = {}
	for _, gui in playerGui:GetChildren() do
		if not gui:IsA("ScreenGui") or not gui.Enabled or SKIP[gui.Name] or (only and gui.Name ~= only) then
			continue
		end
		local canvas =
			{ x = gui.AbsolutePosition.X, y = gui.AbsolutePosition.Y, w = gui.AbsoluteSize.X, h = gui.AbsoluteSize.Y }
		if not string.find(header, " canvas ", 1, true) then
			header ..= " canvas " .. show(canvas)
		end
		local before = #blocks
		blocksOf(gui, canvas, blocks)
		local modal = false
		for index = before + 1, #blocks do
			modal = modal or blocks[index].modal
		end

		local found: { GuiObject } = {}
		collect(gui, found)
		local texts: { { object: GuiObject, rect: Rect } } = {}
		for _, object in found do
			local content = ownContent(object)
			local text = asText(object)
			if text then
				local size = fontSize(text)
				-- plain ASCII only: half a multi-byte character breaks the MCP reply
				local sample = string.sub((string.gsub(text.Text, "[^\32-\126]", "")), 1, 24)
				if size < minText() then
					flag("small-text", gui, object, string.format("%d %q", size, sample))
				end
				if not text.TextFits then
					flag("clipped", gui, object, string.format("%q", sample))
				end
				-- a row scrolled out of its list is not on screen: only what the list shows counts
				local rect: Rect? = textRect(text)
				local list = object:FindFirstAncestorWhichIsA("ScrollingFrame")
				if list and rect then
					local view = rectOf(list)
					local x, y = math.max(rect.x, view.x), math.max(rect.y, view.y)
					local w = math.min(rect.x + rect.w, view.x + view.w) - x
					local h = math.min(rect.y + rect.h, view.y + view.h) - y
					rect = if w > 2 and h > 2 then { x = x, y = y, w = w, h = h } else nil
				end
				if rect and not turned(object) then
					table.insert(texts, { object = object, rect = rect })
				end
			end
			local button = object:IsA("GuiButton")
			if button and math.min(object.AbsoluteSize.X, object.AbsoluteSize.Y) < MIN_TOUCH then
				flag("small-target", gui, object, string.format("%dx%d", object.AbsoluteSize.X, object.AbsoluteSize.Y))
			end
			if content then
				local right, bottom = content.x + content.w, content.y + content.h
				if object:FindFirstAncestorWhichIsA("ScrollingFrame") then
					continue
				end
				if
					content.x < canvas.x - 1
					or content.y < canvas.y - 1
					or right > canvas.x + canvas.w + 1
					or bottom > canvas.y + canvas.h + 1
				then
					flag("offscreen", gui, object, show(content))
				elseif not topbarKnown and content.y < -1 and (text or button) and content.h < canvas.h * 0.5 then
					flag("topbar", gui, object, show(content))
				end
				if text or button then
					for key, zone in avoid do
						if not modal and overlap(content, zone) then
							flag(key, gui, object, show(content))
						end
					end
				end
			end
		end
		for i, a in texts do
			for j = i + 1, #texts do
				local b = texts[j]
				if overlap(a.rect, b.rect) then
					flag("text-overlap", gui, a.object, "with " .. b.object.Name)
				end
			end
		end
	end

	local lines = { header }
	local anyModal = false
	for _, block in blocks do
		anyModal = anyModal or block.modal
	end
	for i, a in blocks do
		for j = i + 1, #blocks do
			local b = blocks[j]
			if overlap(a.rect, b.rect) and not (anyModal and (a.modal or b.modal)) then
				table.insert(
					lines,
					string.format("OVERLAP %s (%s) / %s (%s)", a.name, show(a.rect), b.name, show(b.rect))
				)
			end
		end
	end
	for _, line in order do
		table.insert(lines, if flags[line] > 1 then line .. " x" .. flags[line] else line)
	end
	if not only then
		billboards(lines)
	end
	local list = {}
	for _, block in blocks do
		table.insert(list, string.format("%s %s", string.gsub(block.name, "^.-:", ""), show(block.rect)))
	end
	table.insert(lines, "blocks: " .. table.concat(list, " | "))
	return table.concat(lines, "\n")
end

local function waitFor(test: () -> boolean, seconds: number): boolean
	local started = os.clock()
	while not test() and os.clock() - started < seconds do
		task.wait(0.1)
	end
	return test()
end

-- every UIStyle.window: a ScreenGui with an Overlay frame (UIManager registers the overlay)
local function windows(): { Frame }
	local found: { Frame } = {}
	local playerGui = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")
	for _, gui in playerGui:GetChildren() do
		if gui:IsA("ScreenGui") then
			local overlay = gui:FindFirstChild("Overlay")
			if overlay and overlay:IsA("Frame") then
				table.insert(found, overlay)
			end
		end
	end
	table.sort(found, function(a, b)
		return (a.Parent :: Instance).Name < (b.Parent :: Instance).Name
	end)
	return found
end

-- audits the HUD as it is, then opens every window in turn and audits it, and closes it again
function LayoutCheck.sweep(): string
	local out: { string } = {}
	for _, overlay in windows() do
		overlay.Visible = false
	end
	task.wait(0.5)
	table.insert(out, LayoutCheck.run("hud"))
	for _, overlay in windows() do
		local name = (overlay.Parent :: Instance).Name
		overlay.Visible = true
		waitFor(function()
			return overlay.Visible
		end, 1)
		-- let the pop-in tween settle before measuring
		task.wait(0.8)
		table.insert(out, LayoutCheck.run(name, name))
		overlay.Visible = false
	end
	return table.concat(out, "\n")
end

-- one-line summary of a report: how many flags of each kind
function LayoutCheck.summary(report: string): string
	local counts: { [string]: number } = {}
	for line in string.gmatch(report, "[^\n]+") do
		local kind = string.match(line, "^(%S+)")
		if kind and kind ~= "==" and kind ~= "blocks:" and kind ~= "billboard" then
			counts[kind] = (counts[kind] or 0) + 1
		end
	end
	local parts = {}
	for kind, count in counts do
		table.insert(parts, kind .. " " .. count)
	end
	table.sort(parts)
	return #parts == 0 and "no flags" or table.concat(parts, ", ")
end

local function reports(): Folder
	local folder = ReplicatedStorage:FindFirstChild("LayoutReports")
	if not folder or not folder:IsA("Folder") then
		folder = Instance.new("Folder")
		folder.Name = "LayoutReports"
		folder.Parent = ReplicatedStorage
	end
	return folder :: Folder
end

local function status(text: string)
	local playerGui = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")
	local gui = playerGui:FindFirstChild("LayoutCheckGui")
	if not gui then
		local made = Instance.new("ScreenGui")
		made.Name = "LayoutCheckGui"
		made.DisplayOrder = 500
		made.ResetOnSpawn = false
		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0.5)
		label.Size = UDim2.new(0.7, 0, 0, 44)
		label.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
		label.BackgroundTransparency = 0.2
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Font = Enum.Font.GothamBold
		label.TextWrapped = true
		label.TextScaled = true
		label.Parent = made
		made.Parent = playerGui
		gui = made
	end
	local label = (gui :: Instance):FindFirstChild("Label")
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

-- sweeps now and again each time the screen size settles on a new value; call stop() when finished
function LayoutCheck.watch()
	local token = ((workspace:GetAttribute("LayoutWatch") :: number?) or 0) + 1
	workspace:SetAttribute("LayoutWatch", token)
	task.spawn(function()
		local camera = workspace.CurrentCamera
		local last: Vector2? = nil
		while workspace:GetAttribute("LayoutWatch") == token do
			local size = camera.ViewportSize
			task.wait(1.5)
			if size == last or camera.ViewportSize ~= size then
				continue
			end
			last = size
			local name = string.format("%dx%d", size.X, size.Y)
			status("Layout check " .. name .. ": running. Please wait.")
			local ok, report = pcall(LayoutCheck.sweep)
			local folder = reports()
			local found = folder:FindFirstChild(name)
			local value = if found and found:IsA("StringValue") then found else Instance.new("StringValue")
			value.Name = name
			value.Value = if ok then report else "FAILED " .. tostring(report)
			value.Parent = folder
			status(name .. " done (" .. #folder:GetChildren() .. " sizes so far). Pick the next device.")
		end
	end)
end

function LayoutCheck.stop()
	workspace:SetAttribute("LayoutWatch", nil)
	local gui = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui"):FindFirstChild("LayoutCheckGui")
	if gui then
		gui:Destroy()
	end
end

return LayoutCheck
