-- The quest panel on the right edge: QUICK and HOURLY tabs and a HIDE toggle. It only shows what the
-- server says (QuestsJson). Its height stops above the travel buttons and the jump button, and the
-- rows scroll. `Open` and `Tab` are attributes of the ScreenGui (tools and tests set them).
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("QuestConfig"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("NumberFormat"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local UIManager = require(ReplicatedStorage:WaitForChild("UIManager"))
local Notice = require(script.Parent:WaitForChild("Notice"))
local SoundFX = require(script.Parent:WaitForChild("SoundFX"))
local UIStyle = require(script.Parent:WaitForChild("UIStyle"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera
local Colors, Theme = UIStyle.Colors, UIStyle.Theme

local TABS = Config.WINDOW_TABS
local ROWS = Config.SLOTS
local CAPTION = 18
local ROW_HEIGHT = 36

local gui = UIStyle.screen("QuestGui", 3)
-- the viewport can still be 1x1 when this starts: decide open-or-chip once it has a size
while camera.ViewportSize.Y <= 1 do
	task.wait()
end
gui:SetAttribute("Open", not UIStyle.isPhone())
gui:SetAttribute("Tab", TABS[1])

local RADIUS = 12

-- a white checker panel; the tab strip is the template's coloured title bar (closed, it is the QUESTS chip)
local panel = UIStyle.panel(gui, { name = "Quests", anchor = Vector2.new(1, 0), checker = true })
UIStyle.corner(panel).CornerRadius = UDim.new(0, RADIUS)
panel.ClipsDescendants = true
local strip = UIStyle.titleBar(panel, { color = UIStyle.TitleColors.Quests })

local function plain(parent, name, size, color, font, alignX)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = font or UIStyle.Fonts.body
	label.Text = ""
	label.TextSize = size
	label.TextColor3 = color or Theme.ink
	label.TextXAlignment = alignX or Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = parent
	return label
end

local function flatButton(name, text)
	local button = Instance.new("TextButton")
	button.Name = name
	button.BackgroundTransparency = 1
	button.AutoButtonColor = false
	button.Text = ""
	button.Parent = panel
	button.ZIndex = 4
	local label = plain(button, "Label", 15, Theme.white, UIStyle.Fonts.title, Enum.TextXAlignment.Center)
	label.ZIndex = 5
	UIStyle.textStroke(label, 1.8)
	label.Text = text
	label.Size = UDim2.fromScale(1, 1)
	return button, label
end

local chip = flatButton("Show", "QUESTS")
local tabs = {}
for index, name in TABS do
	local button, label = flatButton(name, string.upper(name))
	local line = Instance.new("Frame")
	line.Name = "Line"
	line.AnchorPoint = Vector2.new(0.5, 1)
	line.Position = UDim2.new(0.5, 0, 1, -4)
	line.Size = UDim2.new(0.6, 0, 0, 3)
	line.BackgroundColor3 = Theme.white
	line.BorderSizePixel = 0
	line.ZIndex = 5
	line.Parent = button
	UIStyle.corner(line, 0.5)
	tabs[name] = { button = button, label = label, line = line, index = index }
	button.Activated:Connect(function()
		SoundFX.play("click")
		gui:SetAttribute("Tab", name)
	end)
end
local hide = flatButton("Hide", "HIDE")

local scroll = UIStyle.scroll(panel, { name = "Rows", gap = 0 })
local caption = plain(scroll, "Caption", 12, Theme.inkSoft)
caption.Size = UDim2.new(1, -16, 0, CAPTION)
caption.LayoutOrder = 0

local rows = {}
for index = 1, ROWS do
	local frame = Instance.new("Frame")
	frame.Name = "Row" .. index
	frame.BackgroundTransparency = 1
	frame.LayoutOrder = index
	frame.Parent = scroll
	local tick = plain(frame, "Tick", 14, Colors.green, Enum.Font.GothamBold)
	tick.Text = "✓"
	tick.Position = UDim2.fromOffset(8, 2)
	tick.Size = UDim2.fromOffset(12, 17)
	local label = plain(frame, "Task", 14, Theme.ink, UIStyle.Fonts.title)
	local reward = plain(frame, "Reward", 15, Colors.green, UIStyle.Fonts.title, Enum.TextXAlignment.Right)
	UIStyle.textStroke(reward, 1.4)
	reward.AnchorPoint = Vector2.new(1, 0)
	reward.Position = UDim2.new(1, -8, 0, 2)
	reward.Size = UDim2.fromOffset(52, 17)
	local count = plain(frame, "Count", 12, Theme.inkSoft, nil, Enum.TextXAlignment.Right)
	count.AnchorPoint = Vector2.new(1, 0)
	count.Position = UDim2.new(1, -8, 0, 20)
	count.Size = UDim2.fromOffset(80, 14)
	local well = Instance.new("Frame")
	well.Name = "Bar"
	well.Position = UDim2.fromOffset(8, 25)
	well.Size = UDim2.new(1, -100, 0, 6)
	well.BackgroundColor3 = Theme.well
	well.BorderSizePixel = 0
	well.Parent = frame
	UIStyle.corner(well, 0.5)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Colors.gold
	fill.BorderSizePixel = 0
	fill.Parent = well
	UIStyle.corner(fill, 0.5)
	rows[index] = { frame = frame, tick = tick, task = label, reward = reward, count = count, fill = fill }
end

local quests = { quick = {}, hourly = {}, resetAt = 0 }
local shownRows, captionShown = ROWS, false

local function clock(seconds)
	seconds = math.max(math.floor(seconds), 0)
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function setRow(row, quest)
	local done = quest.done == true
	local per = math.max(quest.per or 1, 1)
	row.frame.Visible = true
	row.tick.Visible = done
	row.task.Text = quest.text
	row.task.TextColor3 = done and Theme.inkSoft or Theme.ink
	row.task.Position = UDim2.fromOffset(done and 22 or 8, 2)
	row.task.Size = UDim2.new(1, -(done and 86 or 72), 0, 17)
	row.reward.Text = "+" .. NumberFormat.Short(quest.reward)
	row.count.Text = done and "done"
		or quest.clock and (clock(quest.have) .. " / " .. clock(quest.goal))
		or (math.floor(quest.have / per) .. " / " .. math.floor(quest.goal / per))
	row.fill.BackgroundColor3 = done and Colors.green or Colors.gold
	row.fill.Size = UDim2.fromScale(done and 1 or math.clamp(quest.have / math.max(quest.goal, 1), 0, 1), 1)
end

local layout

local function refresh()
	local tab = gui:GetAttribute("Tab")
	local list = tab == "Hourly" and quests.hourly or quests.quick
	caption.Text = tab == "Hourly" and ("New quests in " .. clock(quests.resetAt - workspace:GetServerTimeNow())) or ""
	caption.Visible = caption.Text ~= ""
	for index, row in rows do
		if list[index] then
			setRow(row, list[index])
		else
			row.frame.Visible = false
		end
	end
	for name, entry in tabs do
		entry.label.TextTransparency = name == tab and 0 or 0.3
		entry.line.Visible = name == tab
	end
	if #list ~= shownRows or caption.Visible ~= captionShown then
		shownRows, captionShown = #list, caption.Visible
		layout()
	end
end

-- screen Y the panel must end above: the travel buttons, and the jump button with touch controls
local function floorY(view, inset)
	local limit = view.Y - 12
	local dock = UIStyle.TravelDock
	if dock and dock.Visible and dock.AbsoluteSize.Y > 0 then
		limit = math.min(limit, dock.AbsolutePosition.Y + inset - 8)
	end
	local touch = playerGui:FindFirstChild("TouchGui")
	local jump = touch and touch.Enabled and touch:FindFirstChild("JumpButton", true)
	if jump and jump.Visible then
		limit = math.min(limit, jump.AbsolutePosition.Y + inset - 8)
	end
	return limit
end

function layout()
	local view = camera.ViewportSize
	local inset = GuiService:GetGuiInset().Y
	local phone = UIStyle.isPhone()
	local open = gui:GetAttribute("Open") == true
	-- 44 px tabs: a thumb needs them, and a mouse loses nothing
	local bar = 44
	-- under the top bar on a phone; elsewhere clear of Roblox's player list in the top-right corner
	local top = phone and inset + 10 or math.max(view.Y * 0.3, inset + 10)
	local room = floorY(view, inset) - top
	local width = not open and 132 or phone and 240 or math.clamp(view.X * 0.18, 220, 260)
	local content = (captionShown and CAPTION or 0) + shownRows * ROW_HEIGHT + 12
	local body = open and math.clamp(room - bar, 0, content) or 0

	panel.Visible = room >= bar and (not open or body >= math.min(ROW_HEIGHT, content))
	panel.Position = UDim2.new(1, -12, 0, top)
	panel.Size = UDim2.fromOffset(width, bar + body)
	chip.Visible = not open
	chip.Size = UDim2.new(1, 0, 0, bar)
	hide.Visible = open
	hide.Position = UDim2.new(1, -52, 0, 0)
	hide.Size = UDim2.fromOffset(52, bar)
	local tabWidth = (width - 52) / #TABS
	for _, entry in tabs do
		entry.button.Visible = open
		entry.button.Position = UDim2.fromOffset((entry.index - 1) * tabWidth, 0)
		entry.button.Size = UDim2.fromOffset(tabWidth, bar)
	end
	strip.place(bar, RADIUS)
	scroll.Visible = open
	scroll.Position = UDim2.fromOffset(0, bar)
	scroll.Size = UDim2.new(1, 0, 0, body)
	for _, row in rows do
		row.frame.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	end
end

local function hidden()
	for _, name in Config.HIDE_ATTRIBUTES do
		if player:GetAttribute(name) then
			return true
		end
	end
	return false
end

local function enforce()
	-- the onboarding strip is the one objective while it runs
	gui.Enabled = #UIManager.getOpenPanels() == 0 and not hidden() and player:GetAttribute("OnboardingJson") == nil
	if gui.Enabled then
		layout()
	end
end

local function onQuests()
	local raw = player:GetAttribute(Config.ATTRIBUTE)
	if type(raw) == "string" then
		local ok, state = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and type(state) == "table" and type(state.quick) == "table" and type(state.hourly) == "table" then
			quests = { quick = state.quick, hourly = state.hourly, resetAt = tonumber(state.resetAt) or 0 }
		end
	end
	refresh()
end

chip.Activated:Connect(function()
	gui:SetAttribute("Open", true)
end)
hide.Activated:Connect(function()
	gui:SetAttribute("Open", false)
end)
gui:GetAttributeChangedSignal("Open"):Connect(layout)
gui:GetAttributeChangedSignal("Tab"):Connect(refresh)

-- the coins fly to the counter on their own when the balance goes up
Remotes.event(Config.REMOTE_DONE).OnClientEvent:Connect(function(text, reward)
	if type(text) == "string" and type(reward) == "number" then
		SoundFX.play("levelup")
		Notice.Show("Quest done: " .. text .. "  +" .. NumberFormat.Short(reward))
	end
end)

player:GetAttributeChangedSignal(Config.ATTRIBUTE):Connect(onQuests)
for _, name in Config.HIDE_ATTRIBUTES do
	player:GetAttributeChangedSignal(name):Connect(enforce)
end
player:GetAttributeChangedSignal("OnboardingJson"):Connect(enforce)
UIManager.panelsChanged:Connect(enforce)
camera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)

layout()
enforce()
onQuests()
-- the hourly countdown, and the things the panel sits between (touch controls, docks) arrive late
while true do
	if gui.Enabled then
		if gui:GetAttribute("Tab") == "Hourly" then
			refresh()
		end
		layout()
	end
	task.wait(1)
end
