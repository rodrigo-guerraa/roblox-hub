local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local TextService = game:GetService("TextService")

local UIManager = require(ReplicatedStorage:WaitForChild("UIManager"))
local SoundFX = require(script.Parent:WaitForChild("SoundFX"))
local Gamepad = require(script.Parent:WaitForChild("Gamepad"))
local UIConfig = require(ReplicatedStorage:WaitForChild("UIConfig"))

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

local C = Color3.fromRGB

local UIStyle = {}

-- The simulator-template look: white windows with a faint grey checker, thick black outlines, round corners,
-- a flat coloured title bar, bright flat fills, and a chunky rounded font with a black stroke.
UIStyle.Colors = {
	green = C(92, 214, 46),
	blue = C(48, 128, 242),
	purple = C(148, 58, 232),
	gold = C(255, 196, 28),
	yellow = C(255, 196, 28),
	orange = C(255, 132, 32),
	red = C(232, 44, 62),
	teal = C(32, 196, 226),
	cyan = C(32, 196, 226),
	pink = C(236, 62, 196),
	amber = C(255, 176, 20),
	brown = C(176, 112, 60),
	grey = C(150, 152, 162),
	dark = C(72, 74, 88),
}

UIStyle.Theme = {
	outline = C(18, 18, 22),
	textOutline = C(18, 18, 22),
	panel = C(255, 255, 255),
	panelEnd = C(255, 255, 255),
	card = C(232, 232, 238),
	cardLine = C(18, 18, 22),
	well = C(48, 50, 60),
	ink = C(34, 34, 42),
	inkSoft = C(104, 106, 118),
	white = C(255, 255, 255),
	dim = C(0, 0, 0),
	checker = C(0, 0, 0),
	disabled = C(150, 152, 162),
	-- the gamepad's focus ring
	focus = C(255, 196, 28),
}

-- each window has its own title-bar colour, keyed by its UIManager key (a window's `color` prop wins)
UIStyle.TitleColors = {
	Shop = C(232, 44, 62),
	Pets = C(255, 132, 32),
	Upgrades = C(92, 200, 46),
	Rebirth = C(232, 44, 62),
	Teleport = C(148, 58, 232),
	Codes = C(48, 128, 242),
	Trade = C(48, 128, 242),
	Settings = C(120, 122, 134),
	Changelogs = C(255, 176, 20),
	Rewards = C(232, 44, 62),
	Gift = C(232, 44, 62),
	Daily = C(32, 176, 226),
	Group = C(48, 128, 242),
	Offline = C(148, 58, 232),
	Quests = C(255, 176, 20),
	Wheel = C(236, 62, 196),
}

UIStyle.Fonts = {
	title = Enum.Font.FredokaOne,
	body = Enum.Font.FredokaOne,
	-- Fredoka One has no ✓, arrows or shapes: labels made only of those use this
	symbol = Enum.Font.GothamBold,
}

-- the Robux glyph Roblox draws in any font, for price labels
UIStyle.ROBUX = utf8.char(0xE002)

-- a TV is read from across a room: text may grow past its cap where its box has room
local padConfig = UIConfig.Gamepad or {}
local TV_TEXT = Gamepad.tenFoot and (padConfig.tvTextScale or 1.3) or 1

function UIStyle.isPhone()
	return camera.ViewportSize.Y < 520
end

-- outline widths are authored for a 720p screen and follow the screen height, so outlines stay in proportion
local strokes = setmetatable({}, { __mode = "k" })

local function strokeFactor()
	return math.clamp(camera.ViewportSize.Y / 720, 0.6, 1.6)
end

camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
	local factor = strokeFactor()
	for stroke, width in pairs(strokes) do
		stroke.Thickness = width * factor
	end
end)

function UIStyle.stroke(parent, width, color, mode)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or UIStyle.Theme.outline
	stroke.ApplyStrokeMode = mode or Enum.ApplyStrokeMode.Border
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	strokes[stroke] = width or 3
	stroke.Thickness = strokes[stroke] * strokeFactor()
	stroke.Parent = parent
	return stroke
end

function UIStyle.corner(parent, scale)
	local corner = parent:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	corner.CornerRadius = UDim.new(scale or 0.2, 0)
	corner.Parent = parent
	return corner
end

-- flat fills: the gradient is plain white (multiplying by white changes nothing). Kept so callers of the old glossy
-- kit still get a UIGradient back
function UIStyle.gloss(parent)
	local gradient = parent:FindFirstChildOfClass("UIGradient") or Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(C(255, 255, 255))
	gradient.Parent = parent
	return gradient
end

-- FitWithinMaxSize only shrinks, so a zero-height row or a grid cell needs ScaleWithParentSize to grow
function UIStyle.aspect(parent, ratio, dominant)
	dominant = dominant or Enum.DominantAxis.Width
	local constraint = Instance.new("UIAspectRatioConstraint")
	constraint.AspectRatio = ratio
	constraint.DominantAxis = dominant
	local derived = parent:IsA("UIGridLayout")
	if parent:IsA("GuiObject") then
		local other = dominant == Enum.DominantAxis.Width and parent.Size.Y or parent.Size.X
		derived = other.Scale == 0 and other.Offset == 0
	end
	constraint.AspectType = derived and Enum.AspectType.ScaleWithParentSize or Enum.AspectType.FitWithinMaxSize
	constraint.Parent = parent
	return constraint
end

function UIStyle.padding(parent, x, y)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(x or 0.04, 0)
	padding.PaddingRight = UDim.new(x or 0.04, 0)
	padding.PaddingTop = UDim.new(y or x or 0.04, 0)
	padding.PaddingBottom = UDim.new(y or x or 0.04, 0)
	padding.Parent = parent
	return padding
end

local function applyCommon(object, props)
	object.Name = props.name or object.ClassName
	object.AnchorPoint = props.anchor or Vector2.zero
	object.Position = props.position or UDim2.new()
	object.Size = props.size or UDim2.fromScale(1, 1)
	object.LayoutOrder = props.order or 0
	object.ZIndex = props.z or 1
	if props.visible == false then
		object.Visible = false
	end
	if props.aspect then
		UIStyle.aspect(object, props.aspect)
	end
end

local function isDark(color)
	return 0.299 * color.R + 0.587 * color.G + 0.114 * color.B < 0.45
end

-- the black stroke on light or coloured text; dark text on a light panel goes without, as in the template
function UIStyle.textStroke(label, width, color)
	local stroke =
		UIStyle.stroke(label, width or 2.4, color or UIStyle.Theme.textOutline, Enum.ApplyStrokeMode.Contextual)
	local function follow()
		stroke.Enabled = color ~= nil or not isDark(label.TextColor3)
	end
	follow()
	label:GetPropertyChangedSignal("TextColor3"):Connect(follow)
	return stroke
end

-- scaled text with a size cap; light or coloured text gets the black stroke (`outline` = width, false = none)
function UIStyle.text(parent, props)
	props = props or {}
	local label = Instance.new("TextLabel")
	applyCommon(label, props)
	label.BackgroundTransparency = 1
	label.Font = props.font or UIStyle.Fonts.body
	label.Text = props.text or ""
	label.TextColor3 = props.color or UIStyle.Theme.ink
	-- TextWrapped = false switches TextScaled off, so scaling is set last and short labels just never need to wrap
	label.TextWrapped = props.wrap ~= false
	label.TextScaled = true
	label.RichText = props.rich == true
	label.TextXAlignment = props.alignX or Enum.TextXAlignment.Center
	label.TextYAlignment = props.alignY or Enum.TextYAlignment.Center
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = math.floor((props.max or 48) * TV_TEXT)
	cap.MinTextSize = 6
	cap.Parent = label
	if props.outline ~= false then
		UIStyle.textStroke(label, type(props.outline) == "number" and props.outline or 2.4, props.outlineColor)
	end
	label.Parent = parent
	return label
end

function UIStyle.image(parent, props)
	props = props or {}
	local image = Instance.new("ImageLabel")
	applyCommon(image, props)
	image.BackgroundTransparency = 1
	image.Image = props.image or ""
	image.ScaleType = Enum.ScaleType.Fit
	if props.square ~= false and not props.aspect then
		UIStyle.aspect(image, 1)
	end
	image.Parent = parent
	return image
end

-- the controller's picture of a button, shown only while a gamepad is in use; `instead` (the key letter or icon
-- it stands for) is hidden while it shows
function UIStyle.glyph(parent, keyCode, props)
	props = props or {}
	local image = UIStyle.image(parent, {
		name = props.name or "Glyph",
		anchor = props.anchor or Vector2.new(0.5, 0.5),
		position = props.position or UDim2.fromScale(0.5, 0.5),
		size = props.size or UDim2.fromScale(0.8, 0.8),
		z = props.z or (parent:IsA("GuiObject") and parent.ZIndex + 2 or 3),
	})
	local function refresh()
		local on = Gamepad.active()
		if on then
			image.Image = Gamepad.image(keyCode)
		end
		image.Visible = on
		if props.instead then
			props.instead.Visible = not on
		end
	end
	Gamepad.changed:Connect(refresh)
	refresh()
	return image
end

-- the gamepad's focus (PlayerGui.SelectionImageObject): a gold outline just outside the focused control, with a
-- black edge inside it so it reads on white and on gold buttons alike
function UIStyle.focusRing()
	-- Roblox places the selection image by Position and Size alone (its AnchorPoint is ignored)
	local ring = Instance.new("Frame")
	ring.Name = "FocusRing"
	ring.BackgroundTransparency = 1
	ring.Position = UDim2.fromOffset(-5, -5)
	ring.Size = UDim2.new(1, 10, 1, 10)
	UIStyle.corner(ring, 0.3)
	UIStyle.stroke(ring, 6, UIStyle.Theme.focus)
	local edge = Instance.new("Frame")
	edge.Name = "Edge"
	edge.BackgroundTransparency = 1
	edge.Position = UDim2.fromOffset(2, 2)
	edge.Size = UDim2.new(1, -4, 1, -4)
	edge.Parent = ring
	UIStyle.corner(edge, 0.3)
	UIStyle.stroke(edge, 2.4, UIStyle.Theme.outline)
	return ring
end

playerGui.SelectionImageObject = UIStyle.focusRing()

local function bounce(button)
	local scale = button:FindFirstChild("PressScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Name = "PressScale"
		scale.Parent = button
	end
	local function to(value, seconds)
		TweenService:Create(
			scale,
			TweenInfo.new(seconds or 0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = value }
		):Play()
	end
	button.MouseEnter:Connect(function()
		to(1.06)
	end)
	button.MouseLeave:Connect(function()
		to(1)
	end)
	button.SelectionGained:Connect(function()
		to(1.06)
	end)
	button.SelectionLost:Connect(function()
		to(1)
	end)
	button.MouseButton1Down:Connect(function()
		to(0.92, 0.08)
	end)
	button.MouseButton1Up:Connect(function()
		to(1)
	end)
	button.Activated:Connect(function()
		SoundFX.play("click")
	end)
end
UIStyle.bounce = bounce

-- A faint checker over a frame, the template's background. Drawn without an image: each row is a frame whose
-- gradient steps between clear and tinted cells (a gradient holds 20 keypoints, so at most ten cells a piece).
-- Rows near a round corner are cut short so no cell shows outside the curve.
local CHECKER_CELLS = 10

local stepped = {}
local function steppedSequence(count, first, alpha)
	local key = count .. ":" .. first .. ":" .. alpha
	if stepped[key] then
		return stepped[key]
	end
	local points = {}
	for index = 0, count - 1 do
		local value = if (index + first) % 2 == 0 then alpha else 1
		table.insert(points, NumberSequenceKeypoint.new(index / count, value))
		table.insert(points, NumberSequenceKeypoint.new(math.max((index + 1) / count - 0.0005, index / count), value))
	end
	points[#points] = NumberSequenceKeypoint.new(1, points[#points].Value)
	stepped[key] = NumberSequence.new(points)
	return stepped[key]
end

-- props: color (cell tint, black), alpha (cell transparency, 0.955), cell (pixels; default follows the screen), z
function UIStyle.checker(parent, props)
	props = props or {}
	local holder = Instance.new("Frame")
	holder.Name = "Checker"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.ZIndex = props.z or 0
	holder.Parent = parent
	local color = props.color or UIStyle.Theme.checker
	local alpha = props.alpha or 0.955
	local built = nil

	local function build()
		local size = parent.AbsoluteSize
		if size.X < 4 or size.Y < 4 then
			return
		end
		-- a pop-in tween scales the frame but keeps its shape: only a new shape or a real resize rebuilds
		if built then
			local ratio = size.X / built.X
			if
				math.abs(size.X / size.Y - built.X / built.Y) < 0.03 * (built.X / built.Y)
				and ratio > 0.7
				and ratio < 1.4
			then
				return
			end
		end
		built = size
		holder:ClearAllChildren()
		local cell = props.cell or math.clamp(camera.ViewportSize.Y * 0.032, 9, 30)
		local cols = math.max(2, math.floor(size.X / cell + 0.5))
		local rows = math.max(1, math.floor(size.Y / cell + 0.5))
		local corner = parent:FindFirstChildOfClass("UICorner")
		local radius = 0
		if corner then
			radius = math.min(
				corner.CornerRadius.Scale * math.min(size.X, size.Y) + corner.CornerRadius.Offset,
				math.min(size.X, size.Y) / 2
			)
		end
		local rowHeight = size.Y / rows
		for row = 0, rows - 1 do
			local top, bottom = row * rowHeight, (row + 1) * rowHeight
			local inset = 0
			if radius > 0 then
				local into = math.max(radius - top, bottom - (size.Y - radius), 0)
				if into > 0 then
					into = math.min(into, radius)
					inset = radius - math.sqrt(math.max(radius * radius - into * into, 0))
				end
			end
			local strip = Instance.new("Frame")
			strip.Name = "Row" .. row
			strip.BackgroundTransparency = 1
			strip.BorderSizePixel = 0
			strip.ClipsDescendants = inset > 0
			strip.Position = UDim2.new(0, math.ceil(inset), row / rows, 0)
			strip.Size = UDim2.new(1, -2 * math.ceil(inset), 1 / rows, 0)
			strip.ZIndex = holder.ZIndex
			for first = 0, cols - 1, CHECKER_CELLS do
				local count = math.min(CHECKER_CELLS, cols - first)
				local piece = Instance.new("Frame")
				piece.Name = "Cells" .. first
				piece.BorderSizePixel = 0
				piece.BackgroundColor3 = color
				piece.ZIndex = holder.ZIndex
				piece.Position = UDim2.new(first / cols, -math.ceil(inset), 0, 0)
				piece.Size = UDim2.fromScale(count / cols, 1)
				local gradient = Instance.new("UIGradient")
				gradient.Transparency = steppedSequence(count, (first + row) % 2, alpha)
				gradient.Parent = piece
				piece.Parent = strip
			end
			strip.Parent = holder
		end
	end
	parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		task.defer(build)
	end)
	task.defer(build)
	return holder
end

-- a thumb-sized target however small the row that holds the button gets
local function minTarget(button)
	local cap = Instance.new("UISizeConstraint")
	cap.MinSize = Vector2.new(44, 44)
	cap.Parent = button
end

-- a pill button with a thick black outline; its text lives in the child "Label" (UIStyle.setText) so it carries the
-- stroke. `round = false` gives a rounded rectangle instead of a pill
function UIStyle.button(parent, props)
	props = props or {}
	local button = Instance.new("TextButton")
	applyCommon(button, props)
	button.BackgroundColor3 = props.color or UIStyle.Colors.green
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	button.Text = ""
	button:SetAttribute("BaseColor", button.BackgroundColor3)
	UIStyle.corner(button, props.corner or (if props.round == false then 0.3 else 0.5))
	UIStyle.stroke(button, props.outlineWidth or 3.2)

	local hasIcon = props.icon ~= nil and props.icon ~= ""
	if hasIcon then
		UIStyle.image(button, {
			name = "Icon",
			image = props.icon,
			anchor = Vector2.new(0, 0.5),
			position = UDim2.fromScale(0.06, 0.5),
			size = UDim2.fromScale(0.3, 0.8),
		})
	end
	if props.text then
		UIStyle.text(button, {
			name = "Label",
			text = props.text,
			font = props.font or UIStyle.Fonts.title,
			color = props.textColor or UIStyle.Theme.white,
			outline = 2.4,
			max = props.max or 40,
			anchor = Vector2.new(hasIcon and 1 or 0.5, 0.5),
			position = hasIcon and UDim2.fromScale(0.95, 0.5) or UDim2.fromScale(0.5, 0.5),
			size = hasIcon and UDim2.fromScale(0.6, 0.72) or UDim2.fromScale(0.84, 0.7),
		})
	end
	minTarget(button)
	bounce(button)
	button.Parent = parent
	return button
end

function UIStyle.setText(button, text)
	local label = button:FindFirstChild("Label")
	if label then
		label.Text = text
	else
		button.Text = text
	end
end

-- greys a button out (or restores its colour); a disabled button ignores clicks
function UIStyle.setEnabled(button, enabled, color)
	if color then
		button:SetAttribute("BaseColor", color)
	end
	button.Active = enabled
	button.Interactable = enabled
	button.BackgroundColor3 = enabled and (button:GetAttribute("BaseColor") or UIStyle.Colors.green)
		or UIStyle.Theme.disabled
	button:SetAttribute("Enabled", enabled)
end

function UIStyle.isEnabled(button)
	return button:GetAttribute("Enabled") ~= false
end

local function surface(object, props)
	applyCommon(object, props)
	object.BackgroundColor3 = props.color or UIStyle.Theme.panel
	object.BorderSizePixel = 0
	if props.transparency then
		object.BackgroundTransparency = props.transparency
	end
	UIStyle.corner(object, props.corner or 0.12)
	if props.outlineWidth ~= 0 then
		UIStyle.stroke(object, props.outlineWidth or 3.2, props.outlineColor)
	end
	if props.checker then
		UIStyle.checker(object, type(props.checker) == "table" and props.checker or nil)
	end
	if props.gloss then
		UIStyle.gloss(object)
	end
end

-- a rounded frame with a thick black outline: the base for windows, cards and wells. `checker = true` (or checker
-- props) adds the template's faint checker
function UIStyle.panel(parent, props)
	props = props or {}
	local frame = Instance.new("Frame")
	surface(frame, props)
	frame.Parent = parent
	return frame
end

-- a row or tile inside a window: light grey with the checker and a black outline
function UIStyle.card(parent, props)
	props = props or {}
	props.color = props.color or UIStyle.Theme.card
	props.outlineColor = props.outlineColor or UIStyle.Theme.cardLine
	props.outlineWidth = props.outlineWidth or 2.6
	props.corner = props.corner or 0.16
	if props.checker == nil then
		props.checker = true
	end
	return UIStyle.panel(parent, props)
end

local WHITE_CHECKER = { color = C(255, 255, 255), alpha = 0.84 }

-- a bright card from the template's shop: one colour with a light checker over it. `button = true` makes it a
-- TextButton that bounces and clicks
function UIStyle.colorCard(parent, props)
	props = props or {}
	props.outlineWidth = props.outlineWidth or 3
	props.corner = props.corner or 0.16
	props.checker = WHITE_CHECKER
	local object = Instance.new(props.button and "TextButton" or "Frame")
	surface(object, props)
	if props.button then
		object.Text = ""
		object.AutoButtonColor = false
		bounce(object)
	end
	object.Parent = parent
	return object
end

-- a scrolling list (rows stack) or grid (`columns` per row); rows/cells get their height from an aspect ratio, so the
-- list scales with the screen. Children of a list should use Size (1, 0, 0, 0) plus UIStyle.aspect
function UIStyle.scroll(parent, props)
	props = props or {}
	local scroll = Instance.new("ScrollingFrame")
	applyCommon(scroll, props)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.CanvasSize = UDim2.new()
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = UIStyle.isPhone() and 5 or 8
	scroll.ScrollBarImageColor3 = UIStyle.Theme.outline
	scroll.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar

	local gap = props.gap or 8
	local layout
	if props.columns then
		layout = Instance.new("UIGridLayout")
		layout.CellSize = UDim2.new(1 / props.columns, -gap, 0, 0)
		layout.CellPadding = UDim2.fromOffset(gap, gap)
		UIStyle.aspect(layout, props.cellAspect or 1)
	else
		layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, gap)
	end
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = scroll

	-- room for the thick outlines of the first and last rows
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 7)
	padding.PaddingBottom = UDim.new(0, 7)
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 6)
	padding.Parent = scroll

	-- AutomaticCanvasSize undercounts rows sized by aspect constraints, cutting off the end of the list
	local function fitCanvas()
		scroll.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y + 14)
	end
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fitCanvas)
	fitCanvas()

	scroll.Parent = parent
	return scroll, layout
end

-- a progress bar: a dark pill with a black outline and a bright fill; returns the frame and set(fraction, text?)
function UIStyle.bar(parent, props)
	props = props or {}
	local back = UIStyle.panel(parent, {
		name = props.name or "Bar",
		anchor = props.anchor,
		position = props.position,
		size = props.size,
		order = props.order,
		color = UIStyle.Theme.well,
		corner = 0.5,
		outlineWidth = props.outlineWidth or 2.6,
	})
	local fill = UIStyle.panel(back, {
		name = "Fill",
		size = UDim2.fromScale(0, 1),
		color = props.color or UIStyle.Colors.green,
		corner = 0.5,
		outlineWidth = 0,
	})
	local label
	if props.text ~= false then
		label = UIStyle.text(back, {
			name = "Label",
			font = UIStyle.Fonts.title,
			color = UIStyle.Theme.white,
			outline = 2,
			size = UDim2.fromScale(0.94, 0.82),
			anchor = Vector2.new(0.5, 0.5),
			position = UDim2.fromScale(0.5, 0.5),
			z = 2,
		})
	end
	local function set(fraction, text)
		fraction = math.clamp(fraction or 0, 0, 1)
		fill.Visible = fraction > 0
		TweenService:Create(
			fill,
			TweenInfo.new(0.25, Enum.EasingStyle.Quad),
			{ Size = UDim2.fromScale(math.max(fraction, 0.06), 1) }
		):Play()
		if label and text then
			label.Text = text
		end
	end
	return back, set
end

-- AbsolutePosition is measured from below Roblox's top bar; UIStyle.screen layers are measured from the top of the screen
function UIStyle.screenTop(object)
	return object.AbsolutePosition.Y + GuiService:GetGuiInset().Y
end

function UIStyle.screenBottom(object)
	return UIStyle.screenTop(object) + object.AbsoluteSize.Y
end

function UIStyle.screen(name, order, ignoreInset)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.IgnoreGuiInset = ignoreInset ~= false
	gui.DisplayOrder = order or 5
	gui.Parent = playerGui
	return gui
end

-- pop an element in from `from` (default 0.85) to full size on its own UIScale
function UIStyle.pop(object, from)
	local scale = object:FindFirstChild("PopScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Name = "PopScale"
		scale.Parent = object
	end
	scale.Scale = from or 0.85
	TweenService:Create(scale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
end

-- the template's title bar: a flat coloured strip across the top of a panel, round only at the top, a small white
-- upper-case title on the left and, with `close = true`, a white X on the right. Call the returned
-- place(height, radius) when the panel changes size (UIStyle.headed does it for you)
function UIStyle.titleBar(frame, props)
	local bar = Instance.new("Frame")
	bar.Name = "TitleBar"
	bar.BackgroundColor3 = props.color or UIStyle.Colors.red
	bar.BorderSizePixel = 0
	bar.ZIndex = 3
	bar.Parent = frame
	local barCorner = Instance.new("UICorner")
	barCorner.Parent = bar
	-- squares off the bottom corners
	local square = Instance.new("Frame")
	square.Name = "Square"
	square.AnchorPoint = Vector2.new(0, 1)
	square.Position = UDim2.fromScale(0, 1)
	square.Size = UDim2.fromScale(1, 0.5)
	square.BackgroundColor3 = bar.BackgroundColor3
	square.BorderSizePixel = 0
	square.ZIndex = 3
	square.Parent = bar
	bar:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
		square.BackgroundColor3 = bar.BackgroundColor3
	end)
	local title = UIStyle.text(bar, {
		name = "Title",
		text = string.upper(props.title or ""),
		font = UIStyle.Fonts.title,
		color = UIStyle.Theme.white,
		outline = 1.8,
		alignX = Enum.TextXAlignment.Left,
		wrap = false,
		max = 40,
		position = UDim2.fromScale(0.035, 0.2),
		size = UDim2.fromScale(0.78, 0.6),
		z = 4,
	})
	local close
	if props.close then
		close = Instance.new("TextButton")
		close.Name = "Close"
		close.AnchorPoint = Vector2.new(1, 0.5)
		close.BackgroundTransparency = 1
		close.AutoButtonColor = false
		close.Text = ""
		close.ZIndex = 5
		close.Parent = bar
		UIStyle.text(close, {
			name = "Label",
			text = "X",
			font = UIStyle.Fonts.title,
			color = UIStyle.Theme.white,
			outline = 2,
			anchor = Vector2.new(0.5, 0.5),
			position = UDim2.fromScale(0.5, 0.5),
			size = UDim2.fromScale(0.62, 0.56),
			max = 40,
			z = 6,
		})
		bounce(close)
	end
	local function place(height, radius)
		bar.Size = UDim2.new(1, 0, 0, height)
		barCorner.CornerRadius = UDim.new(0, radius)
		square.Visible = radius > 0
		if close then
			-- the X is drawn the bar's height but takes a thumb-sized target
			local target = math.max(height, 44)
			close.Size = UDim2.fromOffset(target, target)
			close.Position = UDim2.new(1, -math.floor(height * 0.12), 0.5, 0)
		end
	end
	return { bar = bar, title = title, close = close, place = place }
end

-- A title bar on any panel, kept in pixels as the panel resizes: the bar's height is `share` of the panel's
-- (clamped to `least`..`most`) and the panel's corners follow. `onFit(barHeight, size)` runs after each fit
function UIStyle.headed(frame, props)
	local head = UIStyle.titleBar(frame, props)
	local corner = UIStyle.corner(frame, 0.1)
	local function fit()
		local size = frame.AbsoluteSize
		for _, name in { "PopScale", "FitScale" } do
			local scale = frame:FindFirstChild(name)
			if scale and scale:IsA("UIScale") and scale.Scale > 0.01 then
				size /= scale.Scale
			end
		end
		if size.Y <= 0 then
			return
		end
		local barHeight = math.floor(math.clamp(size.Y * (props.share or 0.1), props.least or 30, props.most or 56))
		local radius = math.floor(math.clamp(math.min(size.X, size.Y) * 0.045, 8, 22))
		corner.CornerRadius = UDim.new(0, radius)
		head.place(barHeight, radius)
		head.height = barHeight
		if props.onFit then
			props.onFit(barHeight, size)
		end
	end
	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	task.defer(fit)
	head.fit = fit
	return head
end

-- a modal window: dimmed backdrop, a white checker panel with a thick black outline and a coloured title bar
-- (`color`, else UIStyle.TitleColors[key], else red). Registered with UIManager under props.key; fill win.body.
-- Sized from the screen with a fixed aspect ratio: `height` is its share of the screen height (0.74; `phoneHeight` 1)
function UIStyle.window(props)
	local gui = UIStyle.screen(props.name, props.order or 5)

	local overlay = Instance.new("Frame")
	overlay.Name = "Overlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = UIStyle.Theme.dim
	overlay.BackgroundTransparency = 0.6
	overlay.Active = true
	overlay.Visible = false
	overlay.Parent = gui

	local frame = UIStyle.panel(overlay, {
		name = "Panel",
		anchor = Vector2.new(0.5, 0.5),
		color = UIStyle.Theme.panel,
		outlineWidth = 4,
		checker = true,
	})
	local ratio = UIStyle.aspect(frame, props.aspect or 1.55)
	local cap = Instance.new("UISizeConstraint")
	cap.MaxSize = Vector2.new(1180, 780)
	cap.Parent = frame

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.ZIndex = 1
	body.Parent = frame

	local head = UIStyle.headed(frame, {
		title = props.title,
		color = props.color or UIStyle.TitleColors[props.key] or UIStyle.Colors.red,
		close = true,
		onFit = function(barHeight, size)
			local pad = math.floor(math.clamp(size.Y * 0.025, 6, 16))
			body.Position = UDim2.fromOffset(pad + 2, barHeight + pad)
			body.Size = UDim2.new(1, -2 * (pad + 2), 1, -(barHeight + 2 * pad))
		end,
	})

	-- a phone in landscape is short and wide: the window takes the height under the top bar and a wider shape.
	-- A caller that sets the aspect constraint itself is respected: its value becomes the new base shape
	local baseAspect, applied = props.aspect or 1.55, nil
	local height, phoneHeight = props.height or 0.74, props.phoneHeight or 1
	local function place()
		local inset = GuiService:GetGuiInset().Y
		local phone = UIStyle.isPhone()
		if applied and math.abs(ratio.AspectRatio - applied.value) > 0.001 then
			baseAspect = ratio.AspectRatio / applied.factor
		end
		applied = { factor = phone and 1.25 or 1 }
		applied.value = baseAspect * applied.factor
		ratio.AspectRatio = applied.value
		frame.Position = UDim2.new(0.5, 0, 0.5, math.floor(inset / 2) + (phone and 6 or 10))
		frame.Size = phone and UDim2.new(0.94, 0, phoneHeight, -(inset + 28)) or UDim2.new(0.84, 0, height, -inset)
		task.defer(head.fit)
	end
	place()
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(place)

	local win = {
		gui = gui,
		overlay = overlay,
		frame = frame,
		ribbon = head.bar,
		titleBar = head.bar,
		title = head.title,
		icon = nil,
		body = body,
		close = head.close,
	}

	function win.open()
		UIManager.open(props.key)
	end
	function win.hide()
		overlay.Visible = false
	end
	function win.toggle()
		if overlay.Visible then
			win.hide()
		else
			win.open()
		end
	end
	function win.setTitle(text)
		head.title.Text = string.upper(text)
	end
	function win.setColor(color)
		head.bar.BackgroundColor3 = color
	end
	-- a window whose content grows (another system mounts a card in it) asks for more of the screen
	function win.setSize(newHeight, newPhoneHeight)
		height, phoneHeight = newHeight or height, newPhoneHeight or phoneHeight
		place()
	end

	UIManager.register(props.key, overlay)
	overlay:GetPropertyChangedSignal("Visible"):Connect(function()
		if overlay.Visible then
			UIStyle.pop(frame)
			if props.onOpen then
				props.onOpen()
			end
		elseif props.onClose then
			props.onClose()
		end
	end)
	head.close.Activated:Connect(win.hide)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.Escape and overlay.Visible then
			win.hide()
		end
	end)

	-- a gamepad closes with B, so the X is no stop for the stick: it shows the B button's picture instead
	head.close.Selectable = false
	UIStyle.glyph(head.close, Gamepad.Buttons.back, {
		name = "BackGlyph",
		size = UDim2.fromScale(0.8, 0.8),
		instead = head.close:FindFirstChild("Label"),
		z = 7,
	})
	-- the button the focus starts on; the first one in the body (top to bottom, then left to right) when unset
	local focusTarget = props.focus
	function win.setFocus(getter)
		focusTarget = getter
	end
	Gamepad.register(props.key, {
		root = overlay,
		trap = frame,
		close = win.hide,
		focus = function()
			return focusTarget and focusTarget() or Gamepad.firstIn(body)
		end,
	})
	return win
end

-- restyles a button made elsewhere to the kit look, keeping its own text
function UIStyle.styleButton(button, variant)
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	button.Font = UIStyle.Fonts.title
	button.TextColor3 = UIStyle.Theme.white
	button.TextStrokeColor3 = UIStyle.Theme.textOutline
	button.TextStrokeTransparency = 0
	button:SetAttribute("BaseColor", button.BackgroundColor3)
	UIStyle.corner(button, 0.5)
	if not button:FindFirstChildOfClass("UIStroke") then
		UIStyle.stroke(button, 3.2)
	end
	if variant == "close" then
		button.BackgroundColor3 = UIStyle.Colors.red
		button.Text = "X"
		button.TextSize = math.max(button.TextSize, 16)
	end
	bounce(button)
	return button
end

-- Template pieces ------------------------------------------------------------------------------------------------

-- a small pill: `text`, `color` (white), `textColor` (ink on white, else white with a stroke), `icon` on the left
function UIStyle.pill(parent, props)
	props = props or {}
	local color = props.color or UIStyle.Theme.panel
	local pill = UIStyle.panel(parent, {
		name = props.name or "Pill",
		anchor = props.anchor,
		position = props.position,
		size = props.size,
		order = props.order,
		z = props.z,
		visible = props.visible,
		aspect = props.aspect,
		color = color,
		corner = 0.5,
		outlineWidth = props.outlineWidth or 2.6,
	})
	local hasIcon = props.icon ~= nil and props.icon ~= ""
	if hasIcon then
		UIStyle.image(pill, {
			name = "Icon",
			image = props.icon,
			anchor = Vector2.new(0.5, 0.5),
			position = UDim2.fromScale(0.13, 0.5),
			size = UDim2.fromScale(0.5, 1.15),
			z = (props.z or 1) + 1,
		})
	end
	UIStyle.text(pill, {
		name = "Label",
		text = props.text or "",
		font = UIStyle.Fonts.title,
		color = props.textColor or (isDark(color) and UIStyle.Theme.white or UIStyle.Theme.ink),
		wrap = false,
		max = props.max or 40,
		anchor = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(hasIcon and 0.58 or 0.5, 0.5),
		size = UDim2.fromScale(hasIcon and 0.7 or 0.86, 0.72),
		z = (props.z or 1) + 1,
	})
	return pill
end

-- a price pill as the template's shop shows it ("R$ 29" bottom right of a card)
local function pricePill(parent, text, props)
	return UIStyle.pill(parent, {
		name = "Price",
		text = text,
		color = UIStyle.Colors.gold,
		textColor = UIStyle.Theme.white,
		anchor = props.anchor,
		position = props.position,
		size = props.size,
		outlineWidth = 2.4,
		z = 4,
	})
end

-- The template's shop card: one bright colour + checker, a big icon on the left, a bold outlined title, a small
-- description and a price pill at the bottom right. The whole card is the buy button. props: color, icon, title,
-- description, price (text; nil hides the pill), aspect (3.9), order. Returns the card (a TextButton).
-- Use it for the wide "Starter Pack" banner too
function UIStyle.productCard(parent, props)
	props = props or {}
	local card = UIStyle.colorCard(parent, {
		name = props.name or "Product",
		button = true,
		color = props.color or UIStyle.Colors.orange,
		size = props.size or UDim2.fromScale(1, 0),
		position = props.position,
		anchor = props.anchor,
		order = props.order,
		corner = 0.2,
	})
	UIStyle.aspect(card, props.aspect or 3.9)
	UIStyle.image(card, {
		name = "Icon",
		image = props.icon or "",
		anchor = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.15, 0.5),
		size = UDim2.fromScale(0.3, 1.05),
		z = 3,
	})
	UIStyle.text(card, {
		name = "Title",
		text = string.upper(props.title or ""),
		font = UIStyle.Fonts.title,
		color = UIStyle.Theme.white,
		outline = 2.6,
		wrap = false,
		max = 42,
		position = UDim2.fromScale(0.32, 0.1),
		size = UDim2.fromScale(0.62, 0.36),
		z = 3,
	})
	UIStyle.text(card, {
		name = "Description",
		text = props.description or "",
		font = UIStyle.Fonts.body,
		color = UIStyle.Theme.white,
		outline = 1.6,
		max = 20,
		position = UDim2.fromScale(0.32, 0.46),
		size = UDim2.fromScale(0.62, 0.22),
		z = 3,
	})
	if props.price then
		pricePill(card, props.price, {
			anchor = Vector2.new(1, 1),
			position = UDim2.fromScale(0.97, 0.9),
			size = UDim2.fromScale(0.2, 0.26),
		})
	end
	return card
end

-- the template's small square shop tile (rows of three): colour + checker, icon on top, name and price at the
-- bottom. props: color, icon, title, price. Size it with a grid (UIStyle.scroll columns = 3) or `size` + `aspect`
function UIStyle.productTile(parent, props)
	props = props or {}
	local tile = UIStyle.colorCard(parent, {
		name = props.name or "Tile",
		button = true,
		color = props.color or UIStyle.Colors.gold,
		size = props.size,
		position = props.position,
		anchor = props.anchor,
		order = props.order,
		aspect = props.aspect,
		corner = 0.16,
	})
	UIStyle.image(tile, {
		name = "Icon",
		image = props.icon or "",
		anchor = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.5, 0.4),
		size = UDim2.fromScale(0.7, 0.62),
		z = 3,
	})
	UIStyle.text(tile, {
		name = "Title",
		text = string.upper(props.title or ""),
		font = UIStyle.Fonts.title,
		color = UIStyle.Theme.white,
		outline = 2,
		wrap = false,
		max = 24,
		anchor = Vector2.new(0.5, 1),
		position = UDim2.fromScale(0.5, props.price and 0.76 or 0.92),
		size = UDim2.fromScale(0.92, 0.16),
		z = 3,
	})
	if props.price then
		pricePill(tile, props.price, {
			anchor = Vector2.new(0.5, 1),
			position = UDim2.fromScale(0.5, 0.95),
			size = UDim2.fromScale(0.56, 0.17),
		})
	end
	return tile
end

-- a thin black rule between sections of a list (Size (1, 0, 0, 0) rows in a UIStyle.scroll)
function UIStyle.divider(parent, props)
	props = props or {}
	local line = Instance.new("Frame")
	applyCommon(line, props)
	line.Size = props.size or UDim2.new(0.96, 0, 0, 3)
	line.BackgroundColor3 = UIStyle.Theme.outline
	line.BorderSizePixel = 0
	UIStyle.corner(line, 0.5)
	line.Parent = parent
	return line
end

-- the "More coming soon!" line at the end of a shop list
function UIStyle.footer(parent, props)
	props = props or {}
	local label = UIStyle.text(parent, {
		name = props.name or "Footer",
		text = props.text or "More coming soon!",
		font = UIStyle.Fonts.title,
		color = UIStyle.Theme.inkSoft,
		outline = false,
		wrap = false,
		max = 26,
		size = props.size or UDim2.fromScale(1, 0),
		order = props.order,
	})
	if not props.size then
		UIStyle.aspect(label, props.aspect or 12)
	end
	return label
end

-- The template's level-to-level upgrade row: a grey checker card, the icon, "Level 1 / x1" -> "Level 2 / x1.25" and a
-- green price button. props: icon, fromLabel, toLabel, from, to, price, order, aspect (5.2).
-- Returns row, button, set(props) (set updates any of those texts; `maxed = true` greys the button)
function UIStyle.upgradeRow(parent, props)
	props = props or {}
	local row = UIStyle.card(parent, {
		name = props.name or "Upgrade",
		size = props.size or UDim2.fromScale(1, 0),
		order = props.order,
		color = props.color,
	})
	UIStyle.aspect(row, props.aspect or 5.2)
	UIStyle.image(row, {
		name = "Icon",
		image = props.icon or "",
		anchor = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.1, 0.5),
		size = UDim2.fromScale(0.16, 0.78),
		z = 3,
	})
	local function column(name, x)
		local caption = UIStyle.text(row, {
			name = name .. "Label",
			font = UIStyle.Fonts.title,
			color = UIStyle.Theme.white,
			outline = 1.6,
			wrap = false,
			max = 16,
			anchor = Vector2.new(0.5, 0),
			position = UDim2.fromScale(x, 0.12),
			size = UDim2.fromScale(0.2, 0.2),
			z = 3,
		})
		local value = UIStyle.text(row, {
			name = name,
			font = UIStyle.Fonts.title,
			color = UIStyle.Theme.white,
			outline = 2.6,
			wrap = false,
			max = 44,
			anchor = Vector2.new(0.5, 0),
			position = UDim2.fromScale(x, 0.34),
			size = UDim2.fromScale(0.2, 0.48),
			z = 3,
		})
		return caption, value
	end
	local fromCaption, fromValue = column("From", 0.33)
	UIStyle.text(row, {
		name = "Arrow",
		text = "→",
		font = UIStyle.Fonts.symbol,
		color = UIStyle.Theme.white,
		outline = 2.6,
		anchor = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.47, 0.58),
		size = UDim2.fromScale(0.08, 0.5),
		z = 3,
	})
	local toCaption, toValue = column("To", 0.6)
	local button = UIStyle.button(row, {
		name = "Buy",
		text = props.price or "",
		color = UIStyle.Colors.green,
		anchor = Vector2.new(1, 0.5),
		position = UDim2.fromScale(0.97, 0.5),
		size = UDim2.fromScale(0.22, 0.46),
		z = 3,
	})
	for _, child in button:GetChildren() do
		if child:IsA("TextLabel") then
			child.ZIndex = 4
		end
	end
	local function set(values)
		fromCaption.Text = values.fromLabel or fromCaption.Text
		toCaption.Text = values.toLabel or toCaption.Text
		fromValue.Text = values.from or fromValue.Text
		toValue.Text = values.to or toValue.Text
		if values.price then
			UIStyle.setText(button, values.price)
		end
		if values.maxed ~= nil then
			UIStyle.setEnabled(button, not values.maxed)
		end
	end
	set({
		fromLabel = props.fromLabel or "Level 1",
		toLabel = props.toLabel or "Level 2",
		from = props.from or "x1",
		to = props.to or "x2",
	})
	return row, button, set
end

-- The template's list row (Teleport, Trade): a card (grey checker, or `color` + checker), icon, a bold title, a small
-- subtitle and a coloured action pill on the right. props: icon, title (upper-cased unless `upper = false`, e.g. for
-- player names), subtitle, action (text; nil = no pill),
-- actionColor (green), color, order, aspect (5.2). Returns row, button (nil without `action`)
function UIStyle.listRow(parent, props)
	props = props or {}
	local row
	if props.color then
		row = UIStyle.colorCard(parent, {
			name = props.name or "Row",
			color = props.color,
			size = props.size or UDim2.fromScale(1, 0),
			order = props.order,
			outlineWidth = 2.6,
		})
	else
		row = UIStyle.card(parent, {
			name = props.name or "Row",
			size = props.size or UDim2.fromScale(1, 0),
			order = props.order,
		})
	end
	UIStyle.aspect(row, props.aspect or 5.2)
	local hasIcon = props.icon ~= nil and props.icon ~= ""
	if hasIcon then
		UIStyle.image(row, {
			name = "Icon",
			image = props.icon,
			anchor = Vector2.new(0.5, 0.5),
			position = UDim2.fromScale(0.1, 0.5),
			size = UDim2.fromScale(0.16, 0.8),
			z = 3,
		})
	end
	local left = hasIcon and 0.21 or 0.04
	local right = props.action and 0.72 or 0.96
	UIStyle.text(row, {
		name = "Title",
		text = if props.upper == false then props.title or "" else string.upper(props.title or ""),
		font = UIStyle.Fonts.title,
		color = UIStyle.Theme.white,
		outline = 2.4,
		alignX = Enum.TextXAlignment.Left,
		wrap = false,
		max = 34,
		position = UDim2.fromScale(left, props.subtitle and 0.14 or 0.25),
		size = UDim2.fromScale(right - left, props.subtitle and 0.4 or 0.5),
		z = 3,
	})
	if props.subtitle then
		UIStyle.text(row, {
			name = "Subtitle",
			text = props.subtitle,
			font = UIStyle.Fonts.body,
			color = UIStyle.Theme.white,
			outline = 1.6,
			alignX = Enum.TextXAlignment.Left,
			max = 20,
			position = UDim2.fromScale(left, 0.54),
			size = UDim2.fromScale(right - left, 0.3),
			z = 3,
		})
	end
	local button
	if props.action then
		button = UIStyle.button(row, {
			name = "Action",
			text = props.action,
			color = props.actionColor or UIStyle.Colors.green,
			anchor = Vector2.new(1, 0.5),
			position = UDim2.fromScale(0.97, 0.5),
			size = UDim2.fromScale(0.22, 0.38),
			max = 22,
			z = 3,
		})
		for _, child in button:GetChildren() do
			if child:IsA("TextLabel") then
				child.ZIndex = 4
			end
		end
	end
	return row, button
end

-- The template's ON / OFF pill: green "ON", grey "OFF". props: value, onChange(value), onText, offText + common
-- props. Returns button, set(value) (no callback), get()
function UIStyle.toggle(parent, props)
	props = props or {}
	local value = props.value ~= false
	local button = UIStyle.button(parent, {
		name = props.name or "Toggle",
		text = "",
		anchor = props.anchor,
		position = props.position,
		size = props.size,
		order = props.order,
		z = props.z,
		aspect = props.aspect,
		max = props.max or 22,
		outlineWidth = 2.6,
	})
	local function set(on)
		value = on
		button.BackgroundColor3 = on and UIStyle.Colors.green or UIStyle.Theme.disabled
		button:SetAttribute("BaseColor", button.BackgroundColor3)
		button:SetAttribute("On", on)
		UIStyle.setText(button, on and (props.onText or "ON") or (props.offText or "OFF"))
	end
	set(value)
	button.Activated:Connect(function()
		set(not value)
		if props.onChange then
			props.onChange(value)
		end
	end)
	return button, set, function()
		return value
	end
end

-- a settings row: a grey checker card with an upper-case label on the left and a toggle on the right.
-- props: label, value, onChange, order, aspect (9). Returns row, toggle, set(value)
function UIStyle.toggleRow(parent, props)
	props = props or {}
	local row = UIStyle.card(parent, {
		name = props.name or (props.label or "Setting") .. "Row",
		size = props.size or UDim2.fromScale(1, 0),
		order = props.order,
		corner = 0.25,
	})
	UIStyle.aspect(row, props.aspect or 7)
	UIStyle.text(row, {
		name = "Label",
		text = string.upper(props.label or ""),
		font = UIStyle.Fonts.title,
		color = UIStyle.Theme.white,
		outline = 2.2,
		alignX = Enum.TextXAlignment.Left,
		wrap = false,
		max = 28,
		position = UDim2.fromScale(0.03, 0.18),
		size = UDim2.fromScale(0.6, 0.64),
		z = 3,
	})
	local toggle, set = UIStyle.toggle(row, {
		value = props.value,
		onChange = props.onChange,
		anchor = Vector2.new(1, 0.5),
		position = UDim2.fromScale(0.97, 0.5),
		size = UDim2.fromScale(0.16, 0.64),
		z = 3,
	})
	for _, child in toggle:GetChildren() do
		if child:IsA("TextLabel") then
			child.ZIndex = 4
		end
	end
	return row, toggle, set
end

-- The template's input: a grey checker field with a black outline and centred text. props: placeholder, text, max
-- + common props. Returns box (TextBox), field
function UIStyle.input(parent, props)
	props = props or {}
	local field = UIStyle.card(parent, {
		name = props.name or "Field",
		anchor = props.anchor,
		position = props.position,
		size = props.size,
		order = props.order,
		aspect = props.aspect,
		corner = 0.3,
		outlineWidth = 2.6,
	})
	local box = Instance.new("TextBox")
	box.Name = "Box"
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.5)
	box.Size = UDim2.fromScale(0.94, 0.7)
	box.BackgroundTransparency = 1
	box.ClearTextOnFocus = false
	box.Font = UIStyle.Fonts.title
	box.PlaceholderText = props.placeholder or ""
	box.PlaceholderColor3 = UIStyle.Theme.inkSoft
	box.Text = props.text or ""
	box.TextColor3 = UIStyle.Theme.ink
	box.TextScaled = true
	box.ZIndex = 3
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = props.max or 30
	cap.Parent = box
	box.Parent = field
	return box, field
end

-- shrinks `object` (never grows it) until it fits its ScreenGui around its AnchorPoint. The scale is kept in the FitScale
-- attribute; pop-in tweens on the same UIScale end at UIStyle.fitScale(object)
function UIStyle.fitToScreen(object, options)
	options = options or {}
	local margin = options.margin or 8
	local scale = object:FindFirstChild("FitScale") or Instance.new("UIScale")
	scale.Name = "FitScale"
	scale.Parent = object
	local applied = nil

	local function refresh()
		local gui = object:FindFirstAncestorWhichIsA("LayerCollector")
		if not gui or scale.Scale <= 0 then
			return
		end
		local size = object.AbsoluteSize / scale.Scale
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local anchor = object.AbsolutePosition + object.AbsoluteSize * object.AnchorPoint
		local low = gui.AbsolutePosition
		local high = low + gui.AbsoluteSize
		if options.belowTopBar then
			low = Vector2.new(low.X, math.max(low.Y, 0))
		end
		local function limit(a, c, lo, hi)
			local s = math.huge
			if a > 0 then
				s = math.min(s, (c - lo - margin) / a)
			end
			if a < 1 then
				s = math.min(s, (hi - margin - c) / (1 - a))
			end
			return s
		end
		local fit = math.min(
			1,
			limit(object.AnchorPoint.X, anchor.X, low.X, high.X) / size.X,
			limit(object.AnchorPoint.Y, anchor.Y, low.Y, high.Y) / size.Y
		)
		fit = math.clamp(fit, 0.4, 1)
		-- re-fires during pop-in tweens; only a real change touches the scale so the tween isn't cut short
		if applied and math.abs(fit - applied) < 0.01 then
			return
		end
		applied = fit
		object:SetAttribute("FitScale", fit)
		scale.Scale = fit
	end

	object:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
	object:GetPropertyChangedSignal("AbsolutePosition"):Connect(refresh)
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
	task.defer(refresh)
	return scale, refresh
end

function UIStyle.fitScale(object)
	return object:GetAttribute("FitScale") or 1
end

-- HUD dock: a 2-wide grid of bare menu icons on the left (name in a tooltip on hover, or under the icon without a
-- mouse), bare travel icons bottom-right, and a row of small status icons bottom-left. Sized from the screen height;
-- every tile sits in a fixed slot so hiding a covered tile never reflows the others
local TILE_GAP = 0.14
local MIN_TILE = 46
local TRAVEL_GAP = 0.3
local EDGE = 12

local dockGui = UIStyle.screen("HudDock", 3)

local leftDock = Instance.new("Frame")
leftDock.Name = "Left"
leftDock.BackgroundTransparency = 1
leftDock.Parent = dockGui

local grid = Instance.new("UIGridLayout")
grid.FillDirectionMaxCells = 2
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.Parent = leftDock

local travelDock = Instance.new("Frame")
travelDock.Name = "Travel"
travelDock.AnchorPoint = Vector2.new(1, 1)
travelDock.BackgroundTransparency = 1
travelDock.Parent = dockGui

local row = Instance.new("UIListLayout")
row.FillDirection = Enum.FillDirection.Horizontal
row.HorizontalAlignment = Enum.HorizontalAlignment.Right
row.SortOrder = Enum.SortOrder.LayoutOrder
row.Parent = travelDock

local statusDock = Instance.new("Frame")
statusDock.Name = "Status"
statusDock.BackgroundTransparency = 1
statusDock.Parent = dockGui

local statusRow = Instance.new("UIListLayout")
statusRow.FillDirection = Enum.FillDirection.Horizontal
statusRow.SortOrder = Enum.SortOrder.LayoutOrder
statusRow.VerticalAlignment = Enum.VerticalAlignment.Center
statusRow.Parent = statusDock

UIStyle.TravelDock = travelDock
UIStyle.LeftDock = leftDock
UIStyle.StatusDock = statusDock
-- View on a gamepad focuses the menu tiles
Gamepad.setHud(leftDock)

-- the margin the HUD keeps from the screen's edges (x, y): on a TV, the title-safe area consoles ask for
function UIStyle.safeEdge()
	if Gamepad.tenFoot then
		local share = padConfig.tvSafeEdge or 0.05
		local screen = camera.ViewportSize
		return math.max(EDGE, math.floor(screen.X * share)), math.max(EDGE, math.floor(screen.Y * share))
	end
	return EDGE, EDGE
end

local tiles = {}
local sideCards = setmetatable({}, { __mode = "k" })
local topCards = setmetatable({}, { __mode = "k" })

local function shown(object)
	if not object.Parent or not object.Visible or object.AbsoluteSize.X <= 0 then
		return false
	end
	local gui = object:FindFirstAncestorWhichIsA("LayerCollector")
	return gui ~= nil and gui.Enabled and gui:IsDescendantOf(playerGui)
end

-- a card docked at the left or right edge (e.g. a held-item card); while visible it narrows topLane on its side
function UIStyle.registerSideCard(object)
	sideCards[object] = true
end

-- a top-centre element (an event banner); topLaneY stacks below the visible ones
function UIStyle.registerTopCard(object)
	topCards[object] = true
end

-- the free strip across the top of the screen between the menu and any side card, in screen pixels
function UIStyle.topLane(gap, extraCards)
	gap = gap or 8
	local left = leftDock.AbsolutePosition.X + leftDock.AbsoluteSize.X + gap
	if shown(statusDock) and statusDock.AbsolutePosition.Y < camera.ViewportSize.Y / 2 then
		left = math.max(left, statusDock.AbsolutePosition.X + statusDock.AbsoluteSize.X + gap)
	end
	local right = camera.ViewportSize.X - left
	local middle = camera.ViewportSize.X / 2
	local function narrow(card)
		if not shown(card) then
			return
		end
		local x = card.AbsolutePosition.X
		if x + card.AbsoluteSize.X / 2 >= middle then
			right = math.min(right, x - gap)
		else
			left = math.max(left, x + card.AbsoluteSize.X + gap)
		end
	end
	for card in pairs(sideCards) do
		narrow(card)
	end
	for _, card in ipairs(extraCards or {}) do
		narrow(card)
	end
	return left, math.max(right, left + 40)
end

-- the screen Y just below every visible registered top card (or just below the top bar when none is showing)
function UIStyle.topLaneY(gap, skip)
	gap = gap or 8
	local y = GuiService:GetGuiInset().Y + gap
	for card in pairs(topCards) do
		if card ~= skip and shown(card) then
			y = math.max(y, UIStyle.screenBottom(card) + gap)
		end
	end
	return y
end

local function countVisibleSlots(dock)
	local count = 0
	for _, child in ipairs(dock:GetChildren()) do
		if child:IsA("GuiObject") and child.Visible then
			count += 1
		end
	end
	return count
end

local function touchControls()
	local touchGui = playerGui:FindFirstChild("TouchGui")
	return touchGui ~= nil and touchGui.Enabled and touchGui or nil
end

-- the menu sits mid-left (or, with touch controls, just under the top bar and above the thumbstick); the travel row
-- bottom-right, left of the jump button; the status row bottom-left (with touch controls: right of the menu, at the
-- top, since the thumbstick owns the bottom-left). Re-run every second because the inset and touch controls appear late
local function layoutDocks()
	local screen = camera.ViewportSize
	local inset = GuiService:GetGuiInset().Y
	local touch = touchControls()
	local edgeX, edgeY = UIStyle.safeEdge()

	-- two columns as in the template; when the room runs out the tiles shrink to MIN_TILE, then more columns
	-- are added, so no tile is ever smaller than a thumb
	local slotCount = math.max(1, countVisibleSlots(leftDock))
	local stick = touch and touch:FindFirstChild("ThumbstickStart", true)
	local room
	if touch then
		local bottom = stick and stick.Visible and (stick.AbsolutePosition.Y + inset - 8) or screen.Y * 0.62
		room = bottom - (inset + 6)
		leftDock.AnchorPoint = Vector2.new(0, 0)
		leftDock.Position = UDim2.fromOffset(edgeX, inset + 6)
	else
		room = screen.Y - inset - 2 * edgeY - 60
		leftDock.AnchorPoint = Vector2.new(0, 0.5)
		leftDock.Position = UDim2.new(0, edgeX, 0.5, math.floor(inset / 2) - 20)
	end
	local function span(count)
		return count + (count - 1) * TILE_GAP
	end
	local columns = 2
	local rows = math.ceil(slotCount / columns)
	local tile = math.clamp(screen.Y * 0.075, MIN_TILE, 72)
	if tile * span(rows) > room then
		tile = math.max(MIN_TILE, room / span(rows))
	end
	while tile * span(rows) > room and columns < 6 do
		columns += 1
		rows = math.ceil(slotCount / columns)
	end
	grid.FillDirectionMaxCells = columns
	leftDock.Size = UDim2.fromOffset(math.floor(tile * span(columns)), math.floor(tile * span(rows)))
	grid.CellSize = UDim2.fromScale(1 / span(columns), 1 / span(rows))
	grid.CellPadding = UDim2.fromScale(TILE_GAP / span(columns), rows > 1 and TILE_GAP / span(rows) or 0)

	local count = math.max(1, countVisibleSlots(travelDock))
	local size = math.clamp(screen.Y * 0.1, MIN_TILE, 80)
	travelDock.Size = UDim2.fromOffset(math.floor(size * (count + (count - 1) * TRAVEL_GAP)), math.floor(size * 1.3))
	row.Padding = UDim.new(0, math.floor(size * TRAVEL_GAP))
	local right = edgeX
	local jump = touch and touch:FindFirstChild("JumpButton", true)
	if jump and jump.Visible then
		right = math.max(edgeX, screen.X - jump.AbsolutePosition.X + 8)
	end
	travelDock.Position = UDim2.new(1, -right, 1, -edgeY)

	local statusCount = countVisibleSlots(statusDock)
	local statusSize = math.clamp(screen.Y * 0.06, 34, 52)
	statusRow.Padding = UDim.new(0, math.floor(statusSize * 0.18))
	statusDock.Size = UDim2.fromOffset(
		math.floor(statusSize * (statusCount + math.max(statusCount - 1, 0) * 0.18)),
		math.floor(statusSize)
	)
	if touch then
		statusDock.AnchorPoint = Vector2.new(0, 0)
		statusDock.Position = UDim2.fromOffset(edgeX + leftDock.Size.X.Offset + 10, inset + 6)
	else
		statusDock.AnchorPoint = Vector2.new(0, 1)
		statusDock.Position = UDim2.new(0, edgeX, 1, -edgeY)
	end
end

camera:GetPropertyChangedSignal("ViewportSize"):Connect(layoutDocks)
task.spawn(function()
	while true do
		layoutDocks()
		task.wait(1)
	end
end)

-- the template's hover tooltip: a small white box with a black border beside the icon under the mouse
local tooltip = UIStyle.panel(dockGui, {
	name = "Tooltip",
	anchor = Vector2.new(0, 0.5),
	corner = 0.25,
	outlineWidth = 2.4,
	z = 20,
	visible = false,
})
local tooltipTitle = UIStyle.text(tooltip, {
	name = "Label",
	font = UIStyle.Fonts.title,
	color = UIStyle.Theme.ink,
	wrap = false,
	position = UDim2.fromOffset(8, 3),
	size = UDim2.new(1, -16, 1, -6),
	max = 18,
	z = 21,
})
local tooltipDetail = UIStyle.text(tooltip, {
	name = "Detail",
	font = UIStyle.Fonts.title,
	color = UIStyle.Theme.ink,
	wrap = false,
	position = UDim2.new(0, 8, 0.5, 0),
	size = UDim2.new(1, -16, 0.5, -4),
	max = 18,
	z = 21,
	visible = false,
})
local tooltipFor = nil

-- `side` "right" (menu icons) or "above" (status icons); `detail` adds a second line
local function showTooltip(button, text, detail, side)
	local line = math.clamp(button.AbsoluteSize.Y * 0.42, 22, 30)
	local textSize = math.floor(line * 0.68)
	local function width(value)
		return TextService:GetTextSize(value, textSize, UIStyle.Fonts.title, Vector2.new(1000, 100)).X
	end
	local w = math.max(width(text), detail and width(detail) or 0) + 18
	local h = detail and line * 1.8 or line
	tooltipTitle.Text = text
	tooltipTitle.Size = detail and UDim2.new(1, -16, 0.5, -2) or UDim2.new(1, -16, 1, -6)
	tooltipDetail.Visible = detail ~= nil
	tooltipDetail.Text = detail or ""
	tooltip.Size = UDim2.fromOffset(w, h)
	if side == "above" then
		tooltip.AnchorPoint = Vector2.new(0, 1)
		tooltip.Position = UDim2.fromOffset(button.AbsolutePosition.X, UIStyle.screenTop(button) - 6)
	else
		tooltip.AnchorPoint = Vector2.new(0, 0.5)
		tooltip.Position = UDim2.fromOffset(
			button.AbsolutePosition.X + button.AbsoluteSize.X + 4,
			UIStyle.screenTop(button) + button.AbsoluteSize.Y * 0.6
		)
	end
	tooltip.Visible = true
	tooltipFor = button
end

local function hideTooltip(button)
	if tooltipFor == button then
		tooltip.Visible = false
		tooltipFor = nil
	end
end

local function hoverTip(button, text, detail, side)
	button.MouseEnter:Connect(function()
		if UserInputService.MouseEnabled then
			showTooltip(button, text(), detail and detail() or nil, side)
		end
	end)
	button.MouseLeave:Connect(function()
		hideTooltip(button)
	end)
	button:GetPropertyChangedSignal("Visible"):Connect(function()
		hideTooltip(button)
	end)
	if button:IsA("GuiButton") then
		button.Activated:Connect(function()
			hideTooltip(button)
		end)
	end
end

-- options: label, icon (rbxassetid image or a text glyph), order, dock ("travel" = bottom-right row, else the menu),
-- tooltip (hover text, default label), caption (true keeps the label under the icon with a mouse too, for a live
-- timer like the template's "15:00"). `color` is accepted for older callers; the template's icons have no tile
function UIStyle.hudButton(options)
	local travel = options.dock == "travel"

	local slot = Instance.new("Frame")
	slot.Name = options.label .. "Slot"
	slot.BackgroundTransparency = 1
	slot.LayoutOrder = options.order or 0
	if travel then
		slot.Size = UDim2.fromScale(1, 1)
		UIStyle.aspect(slot, 1 / 1.3)
	end
	slot.Parent = travel and travelDock or leftDock

	local button = Instance.new("TextButton")
	button.Name = options.label .. "Button"
	button.Size = travel and UDim2.fromScale(1, 1 / 1.3) or UDim2.fromScale(1, 1)
	button.BackgroundColor3 = options.color or UIStyle.Colors.grey
	button.BackgroundTransparency = 1
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	button.Text = ""
	button.Parent = slot
	bounce(button)

	local isImage = type(options.icon) == "string" and string.find(options.icon, "^rbxassetid://") ~= nil
	local icon
	if isImage then
		icon = UIStyle.image(button, {
			name = "Icon",
			image = options.icon,
			anchor = Vector2.new(0.5, 0.5),
			position = UDim2.fromScale(0.5, 0.5),
			size = UDim2.fromScale(1, 1),
		})
	else
		icon = UIStyle.text(button, {
			name = "Icon",
			text = options.icon or "",
			font = UIStyle.Fonts.title,
			color = UIStyle.Theme.white,
			outline = 3,
			anchor = Vector2.new(0.5, 0.5),
			position = UDim2.fromScale(0.5, 0.5),
			size = UDim2.fromScale(0.8, 0.8),
		})
	end

	local label = UIStyle.text(travel and slot or button, {
		name = "Label",
		text = string.upper(options.label),
		font = UIStyle.Fonts.title,
		color = UIStyle.Theme.white,
		outline = 2,
		anchor = Vector2.new(0.5, 1),
		position = travel and UDim2.fromScale(0.5, 1) or UDim2.fromScale(0.5, 1.04),
		size = travel and UDim2.fromScale(1.3, 0.26) or UDim2.fromScale(1.1, 0.28),
		z = 2,
	})

	if not travel then
		-- with the label under it the icon takes the top of the tile
		-- bare icons as in the template (names come from the hover tooltip); a caption tile keeps its live text
		local labelled = options.caption == true
		label.Visible = labelled
		icon.Size = if labelled then UDim2.fromScale(0.8, 0.74) else UDim2.fromScale(1, 1)
		icon.Position = if labelled then UDim2.fromScale(0.5, 0.38) else UDim2.fromScale(0.5, 0.5)
		hoverTip(button, function()
			return options.tooltip or options.label
		end, nil, "right")
	end

	-- an action with a gamepad button of its own (options.pad) shows that button's picture over its icon and is no
	-- stop for the focus
	if options.pad then
		button.Selectable = false
		UIStyle.glyph(button, options.pad, {
			name = "Glyph",
			position = icon.Position,
			size = UDim2.fromScale(0.62, 0.62),
			instead = options.keepIcon ~= true and icon or nil,
			z = 3,
		})
	end

	table.insert(tiles, { button = button, slot = slot, label = label })
	task.defer(layoutDocks)
	return button, slot
end

-- A small status icon in the bottom-left row (a running boost, a bonus): a bare icon with an optional short text
-- under it, and a tooltip of `title` + `detail` on hover. options: name, icon, title, detail, text, order.
-- Returns the icon button and set({ text?, title?, detail?, visible? })
function UIStyle.statusIcon(options)
	local state = { title = options.title or options.name, detail = options.detail }
	local button = Instance.new("ImageLabel")
	button.Name = options.name .. "Status"
	button.BackgroundTransparency = 1
	button.Image = options.icon or ""
	button.ScaleType = Enum.ScaleType.Fit
	button.LayoutOrder = options.order or 0
	button.Size = UDim2.fromScale(1, 1)
	UIStyle.aspect(button, 1, Enum.DominantAxis.Height)
	button.Parent = statusDock
	local caption = UIStyle.text(button, {
		name = "Text",
		text = options.text or "",
		font = UIStyle.Fonts.title,
		color = UIStyle.Theme.white,
		outline = 2,
		wrap = false,
		anchor = Vector2.new(0.5, 1),
		position = UDim2.fromScale(0.5, 1.05),
		size = UDim2.fromScale(1.3, 0.36),
		z = 2,
	})
	hoverTip(button, function()
		return state.title
	end, function()
		return state.detail
	end, "above")
	local function set(values)
		if values.text ~= nil then
			caption.Text = values.text
		end
		state.title = values.title or state.title
		state.detail = values.detail or state.detail
		if values.visible ~= nil then
			button.Visible = values.visible
			task.defer(layoutDocks)
		end
	end
	task.defer(layoutDocks)
	return button, set
end

-- "covered" check: hide any tile that an open panel sits on top of
local function screenRect(object)
	return object.AbsolutePosition + GuiService:GetGuiInset(), object.AbsoluteSize
end

local function overlaps(a, b)
	local ap, as = screenRect(a)
	local bp, bs = screenRect(b)
	return ap.X < bp.X + bs.X and bp.X < ap.X + as.X and ap.Y < bp.Y + bs.Y and bp.Y < ap.Y + as.Y
end

local function refreshCovered()
	local open = UIManager.getOpenPanels()
	for _, tile in ipairs(tiles) do
		local covered = false
		for _, panel in ipairs(open) do
			if overlaps(tile.slot, panel) then
				covered = true
				break
			end
		end
		tile.button.Visible = not covered
		if tile.label.Parent == tile.slot then
			tile.label.Visible = not covered
		end
	end
end

UIManager.panelsChanged:Connect(function()
	-- a window opening under the mouse never sends MouseLeave to the icon below it
	tooltip.Visible = false
	tooltipFor = nil
	refreshCovered()
	task.defer(refreshCovered)
end)

return UIStyle
