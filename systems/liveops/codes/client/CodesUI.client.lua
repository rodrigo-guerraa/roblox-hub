local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local CodesConfig = require(ReplicatedStorage:WaitForChild("CodesConfig"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("NumberFormat"))
local Icons = require(ReplicatedStorage:WaitForChild("Icons"))
local UIStyle = require(script.Parent:WaitForChild("UIStyle"))
local Effects = require(script.Parent:WaitForChild("Effects"))
local SoundFX = require(script.Parent:WaitForChild("SoundFX"))

local redeemEvent = Remotes.event(CodesConfig.REMOTE_REDEEM)
local resultEvent = Remotes.event(CodesConfig.REMOTE_RESULT)

local Theme = UIStyle.Theme
local Colors = UIStyle.Colors

local SUCCESS = Color3.fromRGB(46, 150, 56)
local FAILURE = Color3.fromRGB(214, 52, 52)

local toggleButton =
	UIStyle.hudButton({ label = "Codes", icon = Icons.Codes, color = Colors.purple, order = CodesConfig.HUD_ORDER })

local win = UIStyle.window({
	name = "CodesUI",
	key = CodesConfig.WINDOW_KEY,
	title = "Codes",
	color = UIStyle.TitleColors.Codes,
	aspect = 1.9,
	height = 0.46,
	phoneHeight = 0.86,
})

local section = Instance.new("Frame")
section.Name = "CodeSection"
section.BackgroundTransparency = 1
section.Size = UDim2.fromScale(1, 1)
section.Parent = win.body

UIStyle.text(section, {
	name = "Prompt",
	text = "Enter codes here to claim gifts!",
	font = UIStyle.Fonts.title,
	color = Theme.ink,
	wrap = false,
	max = 34,
	anchor = Vector2.new(0.5, 0),
	position = UDim2.fromScale(0.5, 0.02),
	size = UDim2.fromScale(0.94, 0.19),
})

local status = UIStyle.text(section, {
	name = "Status",
	text = CodesConfig.HINT,
	font = UIStyle.Fonts.title,
	color = Theme.inkSoft,
	max = 20,
	anchor = Vector2.new(0.5, 0),
	position = UDim2.fromScale(0.5, 0.21),
	size = UDim2.fromScale(0.94, 0.12),
})

local box = UIStyle.input(section, {
	name = "CodeField",
	placeholder = "Enter code here...",
	anchor = Vector2.new(0.5, 0),
	position = UDim2.fromScale(0.5, 0.37),
	size = UDim2.fromScale(0.94, 0.22),
	max = 34,
})
box.Name = "CodeBox"

local redeemButton = UIStyle.button(section, {
	name = "RedeemButton",
	text = "REDEEM!",
	color = Colors.green,
	anchor = Vector2.new(0.5, 0),
	position = UDim2.fromScale(0.5, 0.66),
	size = UDim2.fromScale(0.42, 0.26),
})

local function submit()
	local text = box.Text
	if text == "" then
		return
	end
	status.Text = "Checking..."
	status.TextColor3 = Theme.inkSoft
	redeemEvent:FireServer(text)
end

redeemButton.Activated:Connect(submit)
box.FocusLost:Connect(function(enterPressed)
	if enterPressed then
		submit()
	end
end)

resultEvent.OnClientEvent:Connect(function(result)
	if type(result) ~= "table" then
		return
	end
	if result.ok then
		status.Text = string.format("+%s!  %s", NumberFormat.Money(result.reward or 0), result.message or "")
		status.TextColor3 = SUCCESS
		box.Text = ""
		SoundFX.play("victory")
		Effects.FlyCoins(Effects.CenterOf(redeemButton), 16)
	else
		status.Text = result.message or "That didn't work."
		status.TextColor3 = FAILURE
		SoundFX.play("deny")
	end
end)

-- the group card joins the window only when the group-rewards system is installed and enabled
task.spawn(function()
	local groupModule = script.Parent:FindFirstChild("GroupRewards") or script.Parent:WaitForChild("GroupRewards", 5)
	if not groupModule then
		return
	end
	local GroupRewards = require(groupModule)
	if not GroupRewards.enabled() then
		return
	end
	local ratio = win.frame:FindFirstChildOfClass("UIAspectRatioConstraint")
	if ratio then
		ratio.AspectRatio = 1.45
	end
	win.setSize(0.66, 1)
	section.Size = UDim2.fromScale(1, 0.56)
	GroupRewards.mountCard(win.body, {
		anchor = Vector2.new(0.5, 0),
		position = UDim2.fromScale(0.5, 0.6),
		size = UDim2.fromScale(0.98, 0.38),
	})
end)

toggleButton.Activated:Connect(win.toggle)
