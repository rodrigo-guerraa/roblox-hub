-- Raises the purchase prompt the server picked. It stays quiet while a window is open or a prompt is
-- already up, which the server cannot see; the limits themselves are the server's.
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("OfferPromptsConfig"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local UIManager = require(ReplicatedStorage:WaitForChild("UIManager"))
local Notice = require(script.Parent:WaitForChild("Notice"))

local player = Players.LocalPlayer
local prompting = false

local function finished()
	prompting = false
end
MarketplaceService.PromptProductPurchaseFinished:Connect(finished)
MarketplaceService.PromptGamePassPurchaseFinished:Connect(finished)

Remotes.event(Config.REMOTE_OFFER).OnClientEvent:Connect(function(kind, id, label)
	if (kind ~= "pass" and kind ~= "product") or type(id) ~= "number" or type(label) ~= "string" then
		return
	end
	if prompting or GuiService.MenuIsOpen or #UIManager.getOpenPanels() > 0 then
		return
	end
	if id == 0 then
		Notice.Show("Offer (not on sale yet): " .. label)
		return
	end
	prompting = true
	if kind == "pass" then
		MarketplaceService:PromptGamePassPurchase(player, id)
	else
		MarketplaceService:PromptProductPurchase(player, id)
	end
end)
