-- Ctrl+click an item at the auction house (in its lists or your bags) to see it in a window of ours, and the auction
-- house stays open. Blizzard's dressing room closes it: the auction house is a double-wide window, and the game's
-- window manager hides it (ending the visit) whenever the dressing room doesn't fit on its right. Hooking DressUpLink
-- runs too late (it has already closed) and replacing it taints, so the click is taken before Blizzard sees it: while
-- the modifier is held, a click-only catcher of ours lies over the item under the mouse. Blizzard's frames are only
-- read, and the window is a plain model, not Blizzard's model scene (whose code writes to a table its windows share).
local _, ns = ...

local GAP = 6
local FACING = 0.61         -- radians: Classic's dressing room's starting turn (ModelFrames.lua)
local TURN_PER_PIXEL = 0.01 -- radians per pixel of mouse drag, as Classic's
local ZOOM_STEP, MAX_ZOOM = 0.15, 0.8
local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
local STRATA_RANK = {}
for rank, strata in ipairs(STRATA) do
	STRATA_RANK[strata] = rank
end

local events = CreateFrame("Frame") -- its OnUpdate runs only while it's shown: the modifier held at the auction house
events:Hide()

local window, model, itemText, catcher
local target           -- what the catcher lies over: an auction house row or item display, or a bag slot
local under            -- the element last found under the mouse, whether it can be shown or not
local cursorX, cursorY -- where the mouse was when last asked what's under it
local catcherForSlot   -- the catcher is set up for a bag slot (it takes right clicks too)
local mode             -- what the window shows: "wear" (you, trying things on), "mount" or "pet"
local moved = false    -- dragged this session: it opens where you left it, not beside the auction house
local zoom, dragX = 0, 0

-- The stratum above `frame`'s, and at least `least`.
local function Above(frame, least)
	local rank = math.max((STRATA_RANK[frame:GetFrameStrata()] or 3) + 1, STRATA_RANK[least or "LOW"])
	return STRATA[math.min(rank, #STRATA)]
end

-- What can be shown ------------------------------------------------------------------------------------------------

local function SampleLink(itemKey)
	return C_AuctionHouse.GetItemKeySampleLink(itemKey)
		or (itemKey.itemID and select(2, C_Item.GetItemInfo(itemKey.itemID)))
end

-- The item `element` shows, from what Blizzard keeps on it (nil while it isn't loaded). False for the commodity
-- lists' rows, which carry only an item ID: Blizzard answers their Ctrl+click with a plain selection (which sets
-- how many you buy), not its dressing room, so it's left to them.
local function ShownLink(element)
	if element.GetRowData then
		local row = element:GetRowData()
		if not (row and (row.itemLink or row.itemKey)) then
			return false
		end
		return row.itemLink or SampleLink(row.itemKey)
	elseif element.GetSlotAndBagID then
		local slot, bag = element:GetSlotAndBagID()
		return C_Container.GetContainerItemLink(bag, slot)
	end
	local itemKey = element:GetItemKey()
	return element:GetItemLink() or (itemKey and SampleLink(itemKey))
end

-- How Blizzard's dressing room would show a link (DressUpLink): worn, or the companion's or mount's model (its display
-- ID comes second); nil when it wouldn't open. Asked again only when the link changes, or while the game is still
-- loading the item (its answers may change once it has it).
local lastLink, lastKind, lastDisplay
local function Kind(link)
	if link == lastLink then
		return lastKind, lastDisplay
	end
	lastLink, lastKind, lastDisplay = link, nil, nil
	local itemID = type(link) == "string" and link:find("|Hitem:", 1, true) and C_Item.GetItemInfoInstant(link)
	if not itemID then
		return nil
	end
	if C_Item.IsDressableItemByID(link) then
		lastKind = "wear"
	elseif C_PetJournal and C_PetJournal.GetPetInfoByItemID then
		local _, _, _, creatureID, _, _, _, _, _, _, _, displayID = C_PetJournal.GetPetInfoByItemID(itemID)
		if creatureID and displayID then
			lastKind, lastDisplay = "pet", displayID
		end
	end
	if not lastKind and C_MountJournal and C_MountJournal.GetMountFromItem then
		local mountID = C_MountJournal.GetMountFromItem(itemID)
		local displayID = mountID and mountID ~= 0 and C_MountJournal.GetMountInfoExtraByID(mountID)
		if displayID then
			lastKind, lastDisplay = "mount", displayID
		end
	end
	if not lastKind and not C_Item.IsItemDataCachedByID(itemID) then
		lastLink = nil
	end
	return lastKind, lastDisplay
end

-- The link to show for `element`. The tooltip's item stands in when the element's own data gives none (an item the
-- client hasn't loaded yet).
local function LinkFor(element)
	local link = ShownLink(element)
	if link == nil and GameTooltip:IsShown() and DoesAncestryInclude(element, GameTooltip:GetOwner()) then
		link = select(2, GameTooltip:GetItem())
	end
	return Kind(link) and link or nil
end

local function IsElement(frame)
	if frame.GetSlotAndBagID then
		return true -- a bag slot (Blizzard's bags, or bags built from its slot template)
	end
	return (frame.GetRowData or (frame.ItemButton and frame.GetItemLink))
		and DoesAncestryInclude(AuctionHouseFrame, frame)
end

-- The element under the mouse that Blizzard answers a Ctrl+click on with its dressing room. Its hover-only parts
-- (a row's cells) lead up to it; any other button on the way (a favourite star) keeps its own click.
local function ElementUnderMouse()
	local frame = GetMouseFoci()[1]
	if frame and frame == catcher then
		return target -- the game gave the catcher the hover too: the mouse hasn't left what it covers
	end
	for _ = 1, 6 do
		if not frame or frame:IsForbidden() then
			return nil
		end
		local parent = frame:GetParent()
		if IsElement(frame) then
			return frame
		elseif parent and parent.ItemButton == frame then
			frame = parent -- an item display's icon, whose clicks are the display's
		elseif frame:IsMouseClickEnabled() then
			return nil
		else
			frame = parent
		end
	end
end

-- The window -------------------------------------------------------------------------------------------------------

local function Face()
	model:SetFacing(FACING)
	zoom = 0
	model:SetPortraitZoom(0)
end

-- You in the gear you're wearing.
local function Dress()
	mode = "wear"
	local _, inAlternateForm = C_PlayerInfo.GetAlternateFormInfo()
	model:SetUnit("player", false, not inAlternateForm)
	Face()
end

local function TryOn(link)
	local reason = model:TryOn(link)
	return reason == nil or reason == Enum.ItemTryOnReason.Success
end

local function Turn(self)
	local x = GetCursorPosition()
	self:SetFacing(self:GetFacing() + (x - dragX) * TURN_PER_PIXEL)
	dragX = x
end

local function StopTurning(self)
	self:SetScript("OnUpdate", nil)
end

local function Build()
	window = ns.Window("JerrysAIOPreview", 0.95)
	window:SetSize(270, 430)
	window:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self:SetUserPlaced(false) -- kept out of the game's saved layout: Place() decides where it opens
		moved = true
	end)
	window:SetScript("OnHide", function()
		itemText:SetText("")
		model:ClearModel() -- not kept while it's closed
	end)

	local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOP", 0, -12)
	title:SetText("Preview")

	itemText = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	itemText:SetPoint("TOPLEFT", 12, -30)
	itemText:SetPoint("TOPRIGHT", -12, -30)
	itemText:SetWordWrap(false)

	-- Drag to turn it, wheel to zoom, as Classic's dressing room.
	model = CreateFrame("DressUpModel", nil, window)
	model:SetPoint("TOPLEFT", 6, -46)
	model:SetPoint("BOTTOMRIGHT", -6, 40)
	model:EnableMouse(true)
	model:EnableMouseWheel(true)
	model:SetScript("OnMouseDown", function(self, button)
		if button == "LeftButton" then
			dragX = GetCursorPosition()
			self:SetScript("OnUpdate", Turn)
		end
	end)
	model:SetScript("OnMouseUp", StopTurning)
	model:SetScript("OnHide", StopTurning)
	model:SetScript("OnMouseWheel", function(self, delta)
		zoom = math.max(0, math.min(MAX_ZOOM, zoom + delta * ZOOM_STEP))
		self:SetPortraitZoom(zoom)
	end)

	local reset = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
	reset:SetSize(80, 22)
	reset:SetPoint("BOTTOMLEFT", 12, 10)
	reset:SetText(RESET or "Reset")
	reset:SetScript("OnClick", function()
		itemText:SetText("")
		Dress()
	end)
end

-- Beside the auction house, or where you dragged it. Kept on the screen (ns.Window), so with no room on the right it
-- sits over the auction house's right-hand edge: above it, even when an addon lifts the auction house.
local function Place()
	window:SetFrameStrata(Above(AuctionHouseFrame, "DIALOG"))
	if moved then
		return
	end
	window:ClearAllPoints()
	window:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", GAP, 0)
end

local function Preview(link)
	local kind, displayID = Kind(link)
	if not kind then
		return
	end
	if not window then
		Build()
	end
	local opening = not window:IsShown()
	if opening then
		Place()
		window:Show()
	end
	if kind == "wear" then
		if opening or mode ~= "wear" then
			Dress()
		end
		if not TryOn(link) then
			ns.Say(ERR_NOT_EQUIPPABLE or "You can't try that on.", 1, 0.3, 0.3)
			return
		end
	else
		mode = kind
		model:SetDisplayInfo(displayID)
		Face()
	end
	itemText:SetText(link)
end

-- The catcher ------------------------------------------------------------------------------------------------------

local function MakeCatcher()
	catcher = CreateFrame("Button", nil, UIParent)
	catcher:Hide()
	catcher:EnableMouse(true)
	catcher:SetMouseMotionEnabled(false) -- the item under it keeps its highlight, tooltip and magnifying glass
	catcher:SetScript("OnClick", function()
		local link = target and IsModifiedClick("DRESSUP") and LinkFor(target)
		if link then
			Preview(link)
		end
	end)
end

-- Reached out of combat only (CatcherWanted): SetPassThroughButtons is protected in combat.
local function Latch(element)
	target = element
	local forSlot = element.GetSlotAndBagID ~= nil
	if forSlot ~= catcherForSlot then
		catcherForSlot = forSlot
		-- A bag slot opens the dressing room on Ctrl+right-click too; the auction house's rows keep their right
		-- clicks (the favourites menu).
		if forSlot then
			catcher:SetPassThroughButtons("MiddleButton", "Button4", "Button5")
			catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		else
			catcher:SetPassThroughButtons("RightButton", "MiddleButton", "Button4", "Button5")
			catcher:RegisterForClicks("LeftButtonUp")
		end
	end
	catcher:ClearAllPoints()
	catcher:SetAllPoints(element)
	catcher:SetFrameStrata(Above(element))
	catcher:Show()
end

local function Drop()
	target = nil
	if catcher then
		catcher:Hide()
	end
end

-- Under the gamepad interface too, for the mouse: a click on the catcher leaves the pad's focus where it was (the
-- game looks for a window of its own above the clicked frame, and the catcher is in none). A pad's own press goes to
-- the row itself, never the catcher, so Blizzard answers that one.
local function CatcherWanted()
	return ns.db.auctionPreview and not InCombatLockdown() and IsModifiedClick("DRESSUP")
		and AuctionHouseFrame ~= nil and AuctionHouseFrame:IsShown()
end

-- The catcher follows the mouse from item to item, and lets go of one that scrolled to an item that can't be shown.
-- What's under the mouse is asked again only once it moves or leaves the element it was on (the answer is a new
-- table each time); the element's item is checked every frame.
local function Follow()
	local x, y = GetCursorPosition()
	if x ~= cursorX or y ~= cursorY or not (under and under:IsVisible() and under:IsMouseOver()) then
		cursorX, cursorY = x, y
		under = ElementUnderMouse()
	end
	if under and LinkFor(under) then
		if under ~= target then
			Latch(under)
		end
	elseif target then
		Drop()
	end
end

local function Stop()
	events:Hide()
	Drop()
	under, cursorX = nil, nil
end

-- Each frame while the modifier is held.
events:SetScript("OnUpdate", function()
	if CatcherWanted() then
		Follow()
	else
		Stop()
	end
end)

local function Watch()
	if CatcherWanted() then
		if not catcher then
			MakeCatcher()
		end
		events:Show()
		Follow() -- now, not a frame later: a click the moment Ctrl goes down is caught too
	else
		Stop()
	end
end

local VISIT_EVENTS = { "MODIFIER_STATE_CHANGED", "PLAYER_REGEN_ENABLED", "AUCTION_HOUSE_CLOSED" }

local function Leave()
	for _, event in ipairs(VISIT_EVENTS) do
		events:UnregisterEvent(event)
	end
	Stop()
	if window then
		window:Hide()
	end
end

local function Visit()
	for _, event in ipairs(VISIT_EVENTS) do
		events:RegisterEvent(event)
	end
	Watch()
	C_Timer.After(0, Watch) -- the auction house's window may show a moment after the event (it loads on demand)
end

events:SetScript("OnEvent", function(_, event)
	if event == "AUCTION_HOUSE_SHOW" then
		Visit()
	elseif event == "AUCTION_HOUSE_CLOSED" then
		Leave()
	else -- the modifier pressed or let go, or a fight over with it held
		Watch()
	end
end)

-- Listening only while it's on; turned on at the auction house, it starts there and then.
local function Refresh()
	if ns.db.auctionPreview then
		events:RegisterEvent("AUCTION_HOUSE_SHOW")
		if AuctionHouseFrame and AuctionHouseFrame:IsShown() then
			Visit()
		end
	else
		events:UnregisterEvent("AUCTION_HOUSE_SHOW")
		Leave()
	end
end

ns.OnLogin(Refresh)
ns.OnRefresh(Refresh)
