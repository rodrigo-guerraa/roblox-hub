-- Waits until a purchase is really in the DataStore. Roblox never sends a receipt again once it is told
-- PurchaseGranted, so a grant that is only in memory would be lost if the server died before the next save.
local PurchaseSave = {}

-- how long a receipt waits for its save, and how long before a save that did not arrive is asked for again
PurchaseSave.WAIT = 30
PurchaseSave.AGAIN = 8

function PurchaseSave.Holds(data, purchaseId)
	local ids = type(data) == "table" and data.purchaseIds or nil
	return type(ids) == "table" and table.find(ids, purchaseId) ~= nil
end

-- false after WAIT. An ended session is only waited for: ProfileStore repeats its last save by itself
function PurchaseSave.Confirm(profile, purchaseId)
	local deadline = os.clock() + PurchaseSave.WAIT
	local askAt = 0
	while not PurchaseSave.Holds(profile.LastSavedData, purchaseId) do
		local now = os.clock()
		if now >= deadline then
			return false
		end
		if now >= askAt and profile:IsActive() then
			askAt = now + PurchaseSave.AGAIN
			profile:Save()
		end
		task.wait(0.1)
	end
	return true
end

return PurchaseSave
