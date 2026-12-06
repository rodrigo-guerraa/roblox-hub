local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local OfflineConfig = require(ReplicatedStorage:WaitForChild("OfflineConfig"))
local OfflineMath = require(ReplicatedStorage:WaitForChild("OfflineMath"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("NumberFormat"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local UIStyle = require(script.Parent:WaitForChild("UIStyle"))
local Gamepad = require(script.Parent:WaitForChild("Gamepad"))
local Effects = require(script.Parent:WaitForChild("Effects"))
local Notice = require(script.Parent:WaitForChild("Notice"))

-- other hub systems are optional; a short bounded wait covers replication order without stalling when absent
local function optional(parent, name)
	local module = parent:WaitForChild(name, 2)
	return module and require(module) or nil
end

local PaidRandomItems = optional(ReplicatedStorage, "PaidRandomItems")
local GamepassConfig = optional(ReplicatedStorage, "GamepassConfig")
local PassPrompt = optional(script.Parent, "PassPrompt")

local player = Players.LocalPlayer

local offlineEvent = Remotes.event("OfflineEarnings")
local collectEvent = Remotes.event("CollectOffline")
local requestEvent = Remotes.event("RequestOffline")

local Colors = UIStyle.Colors
local Theme = UIStyle.Theme

local gui = UIStyle.screen("OfflinePopupGui", 6)

local popup
local info

local function clearPopup()
	if popup then
		popup:Destroy()
		popup = nil
	end
end

local function boosterKey()
	local key = OfflineConfig.BOOSTER_PASS_KEY
	if key == "" or not PassPrompt or PassPrompt.Owns(key) or not PassPrompt.CanBuy(key) then
		return nil
	end
	return key
end

local function doubleStep(doubles)
	local step = OfflineMath.NextDouble(doubles)
	if step and PaidRandomItems and PaidRandomItems.IsProductBlocked(player, step.id, OfflineConfig.PRODUCT_KIND) then
		return nil
	end
	return step
end

local function render()
	local reshow = popup ~= nil
	clearPopup()
	if not info or (info.amount or 0) <= 0 then
		return
	end

	local passKey = boosterKey()
	local frame = UIStyle.panel(gui, {
		name = "OfflinePopup",
		color = Theme.panel,
		outlineWidth = 4,
		checker = true,
		z = 5,
		anchor = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.5, UIStyle.isPhone() and 0.55 or 0.52),
		size = UIStyle.isPhone() and UDim2.fromScale(0.8, 0.7) or UDim2.fromScale(0.6, 0.44),
		aspect = passKey and 1.35 or 1.65,
	})
	popup = frame

	-- the template's title bar; no X: the popup goes away when the earnings are collected
	UIStyle.headed(frame, { title = OfflineConfig.TITLE, color = UIStyle.TitleColors.Offline, share = 0.13 })

	local rows = passKey and { lead = 0.18, amount = 0.28, amountH = 0.18, buttons = 0.51, buttonsH = 0.2 }
		or { lead = 0.2, amount = 0.32, amountH = 0.22, buttons = 0.62, buttonsH = 0.25 }

	local doubles = info.doubles or 0
	local suffix = info.capped and " (max)" or ""
	if doubles > 0 then
		suffix = string.format(" (x%d!)", OfflineMath.Multiplier(doubles))
	end
	UIStyle.text(frame, {
		name = "Lead",
		text = OfflineConfig.LEAD,
		font = UIStyle.Fonts.title,
		color = Theme.ink,
		anchor = Vector2.new(0.5, 0),
		position = UDim2.fromScale(0.5, rows.lead),
		size = UDim2.fromScale(0.86, 0.11),
		max = 28,
	})
	UIStyle.text(frame, {
		name = "Amount",
		text = NumberFormat.Money(info.amount) .. suffix,
		font = UIStyle.Fonts.title,
		color = Colors.green,
		outline = 3,
		anchor = Vector2.new(0.5, 0),
		position = UDim2.fromScale(0.5, rows.amount),
		size = UDim2.fromScale(0.86, rows.amountH),
		max = 64,
	})

	local function button(name, text, color, x)
		return UIStyle.button(frame, {
			name = name,
			text = text,
			color = color,
			max = 34,
			anchor = Vector2.new(0.5, 0),
			position = UDim2.fromScale(x, rows.buttons),
			size = UDim2.fromScale(0.42, rows.buttonsH),
		})
	end

	local step = doubleStep(doubles)
	local collectButton = button("CollectButton", "COLLECT", Colors.green, step and 0.27 or 0.5)
	collectButton.Activated:Connect(function()
		if not UIStyle.isEnabled(collectButton) then
			return
		end
		UIStyle.setEnabled(collectButton, false)
		collectEvent:FireServer()
		task.delay(3, function()
			if collectButton.Parent then
				UIStyle.setEnabled(collectButton, true)
			end
		end)
	end)
	if step then
		local label =
			string.format("%s\n%s %d", doubles == 0 and "COLLECT 2X" or "DOUBLE AGAIN", UIStyle.ROBUX, step.price)
		button("DoubleButton", label, Colors.blue, 0.73).Activated:Connect(function()
			if PaidRandomItems and PaidRandomItems.IsProductBlocked(player, step.id, OfflineConfig.PRODUCT_KIND) then
				Notice.Show(PaidRandomItems.MESSAGE)
				return
			end
			MarketplaceService:PromptProductPurchase(player, step.id)
		end)
	end

	if passKey then
		local ratio = math.floor(OfflineConfig.BOOSTED_RATE / OfflineConfig.RATE + 0.5)
		local def = GamepassConfig and GamepassConfig.ByKey[passKey]
		UIStyle.button(frame, {
			name = "BoosterButton",
			color = Colors.purple,
			max = 24,
			text = string.format("%s: earn %dx while you're away!", def and def.title or "Offline Booster", ratio),
			anchor = Vector2.new(0.5, 0),
			position = UDim2.fromScale(0.5, 0.77),
			size = UDim2.fromScale(0.9, 0.15),
		}).Activated
			:Connect(function()
				PassPrompt.Offer(passKey)
			end)
	end

	-- no B: like the missing X, the popup stays until the earnings are collected
	Gamepad.register("OfflinePopup", {
		root = frame,
		focus = function()
			return collectButton
		end,
	})
	if not reshow then
		UIStyle.pop(frame)
	end
end

offlineEvent.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then
		return
	end
	local collected = tonumber(payload.collected) or 0
	if collected > 0 and popup then
		local from = Effects.CenterOf(popup)
		Effects.FlyCoins(from, 14)
		Effects.FloatText("+" .. NumberFormat.Money(collected), from - Vector2.new(0, 40))
	end
	info = (tonumber(payload.amount) or 0) > 0 and payload or nil
	render()
end)

local function rerender()
	if popup then
		render()
	end
end

if PaidRandomItems then
	player:GetAttributeChangedSignal(PaidRandomItems.ATTRIBUTE):Connect(rerender)
end
if PassPrompt and OfflineConfig.BOOSTER_PASS_KEY ~= "" then
	PassPrompt.OwnershipChanged(OfflineConfig.BOOSTER_PASS_KEY):Connect(rerender)
end

requestEvent:FireServer()
