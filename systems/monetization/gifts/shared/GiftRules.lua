local GiftConfig = require(script.Parent:WaitForChild("GiftConfig"))

local GiftRules = {}

local byKey = {}
for _, item in GiftConfig.ITEMS do
	byKey[item.key] = item
end

function GiftRules.find(key)
	return type(key) == "string" and byKey[key] or nil
end

function GiftRules.sellable(item)
	return type(item) == "table"
		and type(item.id) == "number"
		and item.id > 0
		and GiftConfig.RANDOM_KINDS[item.kind] ~= true
end

-- the saved lists made sane; other systems' fields are left alone
function GiftRules.clean(save)
	for _, field in { "giftPending", "giftsOut", "giftsIn" } do
		if type(save[field]) ~= "table" then
			save[field] = {}
		end
	end
	return save
end

function GiftRules.paidLately(entry, now)
	return type(entry) == "table" and type(entry.paid) == "number" and now - entry.paid < GiftConfig.PAID_SECONDS
end

-- the id a gift is recorded under in the friend's save: never the receipt's own, so a gift that comes back to
-- its buyer is not taken for the purchase that paid for it
function GiftRules.arrivalId(purchaseId)
	return "gift:" .. tostring(purchaseId)
end

return GiftRules
