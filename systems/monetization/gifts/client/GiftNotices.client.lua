local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GiftConfig = require(ReplicatedStorage:WaitForChild("GiftConfig"))
local GiftRules = require(ReplicatedStorage:WaitForChild("GiftRules"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("NumberFormat"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local Effects = require(script.Parent:WaitForChild("Effects"))
local Notice = require(script.Parent:WaitForChild("Notice"))

Remotes.event(GiftConfig.REMOTE).OnClientEvent:Connect(function(what, key, name, paid)
	local item = GiftRules.find(key)
	if what == "Wait" then
		Notice.Show("Your last gift is still on its way. Try again in a moment.")
	elseif what == "Sent" and item then
		Notice.Show(item.title .. " is on its way to " .. tostring(name) .. "!")
	elseif what == "Got" and item then
		local text = if name
			then tostring(name) .. " gave you " .. item.title .. "!"
			else "You got " .. item.title .. "!"
		if paid then
			text ..= " You couldn't use it: +" .. NumberFormat.Short(paid)
		end
		Notice.Show(text)
		Effects.Confetti()
	end
end)
