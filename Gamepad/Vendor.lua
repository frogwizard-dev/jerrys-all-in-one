-- At a vendor: repair and sell your grey items as the window opens, so there's nothing to steer to
-- with the controller. Only game calls (the same ones the vendor's own buttons make): no Blizzard
-- frame is touched, so the gamepad UI stays untainted.
local _, ns = ...
if ns.aside then return end -- Gamepad QoL itself is on: it does this (Core.lua)

local POOR = (Enum.ItemQuality and Enum.ItemQuality.Poor) or 0
-- The vendor's buyback list holds the last 12 sold: selling no more than that keeps every one
-- buyable again.
local BUYBACK = 12
local Coins = FrogLib.Text.Coins

local function Repair()
	if not (ns.db.autoRepair and CanMerchantRepair and CanMerchantRepair()) then
		return nil
	end
	local cost, canRepair = GetRepairAllCost()
	if not canRepair or not cost or cost <= 0 then
		return nil
	end
	if GetMoney() < cost then
		return "not enough money to repair (" .. Coins(cost) .. ")"
	end
	RepairAllItems()
	return "repaired for " .. Coins(cost)
end

-- Your grey items that sell for something, as { bag, slot, value, id } (value: the whole stack). An item the client
-- hasn't loaded yet has no quality in its bag info: its details are asked for (it's sold next time).
local function Greys()
	local found = {}
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local contents = C_Container.GetContainerItemInfo(bag, slot)
			if contents and not contents.isLocked and not contents.hasNoValue then
				local _, _, quality, _, _, _, _, _, _, _, price =
					C_Item.GetItemInfo(contents.hyperlink or contents.itemID)
				quality = contents.quality or quality
				if quality == nil and contents.itemID and C_Item.RequestLoadItemDataByID then
					C_Item.RequestLoadItemDataByID(contents.itemID)
				elseif quality == POOR and price and price > 0 then
					local value = price * (contents.stackCount or 1)
					found[#found + 1] = { bag = bag, slot = slot, value = value, id = contents.itemID }
				end
			end
		end
	end
	return found
end

-- Done(text) once the sales have gone through, or Done(nil). The server drops sales sent too fast, so they go a few
-- at a time, and what's said is what left your bags (looked at a moment after).
local STEP = 6
local function SellGreys(Done)
	if not ns.db.autoSellGreys then
		return Done(nil)
	end
	local greys = Greys()
	if #greys == 0 then
		return Done(nil)
	end
	-- Most valuable first, so if there are more than the buyback list holds, the best go.
	table.sort(greys, function(first, second) return first.value > second.value end)
	local toSell = {}
	for i = 1, math.min(#greys, BUYBACK) do toSell[i] = greys[i] end
	local index = 1
	-- What was sent (the first index - 1) and has left your bags; one still locked is on its way, looked at again
	-- (twice at most) before it's counted as not sold.
	local tries = 0
	local function Count()
		local count, total, pending = 0, 0, false
		for i = 1, index - 1 do
			local grey = toSell[i]
			local contents = C_Container.GetContainerItemInfo(grey.bag, grey.slot)
			if not (contents and contents.itemID == grey.id) then
				count, total = count + 1, total + grey.value
			elseif contents.isLocked then
				pending = true
			end
		end
		tries = tries + 1
		if pending and tries < 3 then
			C_Timer.After(1, Count)
			return
		end
		if count == 0 then
			return Done(nil)
		end
		local text = string.format("sold %d grey item%s for %s", count, count == 1 and "" or "s", Coins(total))
		if #greys - count > 0 then
			text = text .. string.format(" (%d more next time)", #greys - count)
		end
		Done(text)
	end
	local function Step()
		-- The vendor closed or a fight began part way: what went is still said.
		if InCombatLockdown() or not (MerchantFrame and MerchantFrame:IsShown()) then
			C_Timer.After(1, Count)
			return
		end
		for _ = 1, STEP do
			local grey = toSell[index]
			if not grey then
				C_Timer.After(1, Count)
				return
			end
			C_Container.UseContainerItem(grey.bag, grey.slot)
			index = index + 1
		end
		C_Timer.After(0.25, Step)
	end
	Step()
end

local events = CreateFrame("Frame")
events:RegisterEvent("MERCHANT_SHOW")
events:SetScript("OnEvent", function()
	-- A moment after it opens, once the vendor's own window has settled.
	C_Timer.After(0.3, function()
		if InCombatLockdown() or not (MerchantFrame and MerchantFrame:IsShown()) then
			return
		end
		local parts = {}
		local ok, repaired = pcall(Repair)
		if ok and repaired then parts[#parts + 1] = repaired end
		local function Report(sold)
			if sold then parts[#parts + 1] = sold end
			if #parts > 0 then
				local text = table.concat(parts, ", ")
				ns.Say(text:sub(1, 1):upper() .. text:sub(2))
			end
		end
		if not pcall(SellGreys, Report) then Report(nil) end
	end)
end)
