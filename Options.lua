-- The settings, in four pages (Gamepad, Map, Zone info, Auction house) and What's new, in a window of our own for the controller
-- (NAV, bound only while it's open) or the mouse. Not Blizzard's Settings window: it calls addon code while it works,
-- and closing it then gets Forever's protected SetPreferredGamepadInteractTarget forbidden (Improved Forever has its
-- own window too).
local _, ns = ...

local ROW_HEIGHT = 26
local WIDTH = 600

local ButtonChoices = ns.Buttons.Choices

-- A box's places (Panel.lua's or Zones.lua's) as choices, with "where you dragged it" once it has been.
local function Places(places, setting)
	local choices = {}
	for _, place in ipairs(places) do
		choices[#choices + 1] = { place[1], place[2] }
	end
	if ns.db[setting] == "CUSTOM" then
		choices[#choices + 1] = { "CUSTOM", "Where you dragged it" }
	end
	return choices
end

-- The settings, page by page, in order. Kinds: bool, choices ({ value, label } pairs, or a function giving
-- them), range ({ min, max, step }), action (run on A). A header row starts a section; a note row is text only.
local GAMEPAD = {
	{ header = "Bags" },
	{ key = "bagButtons", label = "Bag buttons", choices = {
		{ "row", "Row above the items" }, { "side", "Column down the left side" },
		{ "off", "Blizzard's (in the grid)" } },
		tip = "Where the backpack and bag buttons go in the gamepad bag window. Takes effect the next time you open "
			.. "your bags." },
	{ key = "autoCleanUp", label = "Clean up bags when you close them", bool = true,
		tip = "Runs Clean Up Bags every time you close your bags (not in combat)." },
	{ key = "cleanUpHint", label = "Show the Clean Up button in your bags", bool = true,
		tip = "Adds the Clean Up button to the button bar under your bags, as a reminder." },

	{ header = "Junk to sell or destroy" },
	{ key = "highlightCheapest", label = "Mark junk", bool = true,
		tip = "When your bags fill up, what should go first? The cheapest junk gets the junk coin and a number, 1 for "
			.. "the first to go, by what a vendor pays for the whole stack. Never marked: consumables, trade goods, "
			.. "reagents, recipes, quest items, ammunition, keys, tools, your hearthstone, and items a quest still "
			.. "needs." },
	{ key = "junkWhen", label = "Show the marks", choices = {
		{ "always", "Always" }, { "nearly", "When my bags are nearly full" } },
		tip = "Always, or only while your bags are nearly full (2 free slots or fewer)." },
	{ key = "junkQualities", label = "What counts as junk", choices = {
		{ 0, "Greys only" }, { 1, "Greys and whites" }, { 2, "Greys, whites and greens" } },
		tip = "Which item qualities may be marked. Greens are handy to include once you've outlevelled them. Blue and "
			.. "better are never marked." },
	{ key = "cheapestCount", label = "How many to mark", range = { 1, 5, 1 },
		tip = "How many of the cheapest to mark, numbered 1 (the first to go) upwards." },
	{ key = "junkStyle", label = "Mark style", choices = function() return ns.JUNK_STYLES end, preview = true,
		tip = "How junk is marked. The slots below show the style you've picked." },

	{ header = "At a vendor" },
	{ key = "autoRepair", label = "Repair everything", bool = true,
		tip = "As a vendor that can repair opens, repairs all your gear (if you have the money). "
			.. "A message says what it cost." },
	{ key = "autoSellGreys", label = "Sell grey items", bool = true,
		tip = "As a vendor opens, sells your grey (poor quality) items, up to 12 at a time so every one can still be "
			.. "bought back. Only greys: whites and greens marked as junk are left for you to decide." },

	{ header = "Controller" },
	{ key = "partyHealth", label = "Health on party portraits", bool = true,
		tip = "In a party, hold the friendly targeting button and each portrait (your party on the D-pad, you, your "
			.. "pet, your target's target) shows a green health bar and its health %. Party members out of range are "
			.. "dimmed. Whoever is low is the button to press." },
	{ key = "cleanUpButton", label = "Clean Up Bags (bags open)", choices = ButtonChoices,
		tip = "Cleans up your bags while they're open; the button does its usual job again once they close." },
	{ key = "inviteButton", label = "Quick invite", choices = ButtonChoices,
		tip = "Invites whoever your target is fighting: target the mob you need for a quest and press it. With a "
			.. "player targeted, it invites them. Not while you're in combat." },
	{ key = "peekMapButton", label = "Peek at the map (hold)", choices = ButtonChoices,
		tip = "Hold it to see the map, let go to close it. You keep moving while it's up." },
	{ key = "trackQuestButton", label = "Track / untrack (quest log)", choices = ButtonChoices,
		tip = "In the Map & Quest Log, tracks or untracks the quest the cursor is on (or every quest under a zone "
			.. "header). With the map side focused the button stays the map marker." },
	{ key = "feedPetButton", label = "Feed pet (hunters)", choices = ButtonChoices,
		tip = "Feeds your pet the best food in your bags without opening them: food it eats at most 10 levels below "
			.. "it (the lowest of those, keeping better food for later), else the highest it will eat." },
	{ action = "guide", label = "Button guide", value = "Show",
		tip = "Shows the window listing your buttons, so you can try them out (with the gamepad UI on)." },
}

local ASIDE = {
	{ header = "Gamepad QoL is still on" },
	{ note = "Gamepad QoL is part of this addon now, and its settings have been copied across. While Gamepad "
		.. "QoL is on it keeps doing its job and these settings wait: turn it off in the AddOns list and reload "
		.. "to use them here." },
}

local MAP = {
	{ header = "Flight masters" },
	{ key = "flightShow", label = "Show flight masters", bool = true,
		tip = "Flight masters on the world map, continent and zone maps: your side's and the neutral ones. Ones you "
			.. "haven't found yet are greyed (once you've opened a flight master's map)." },
	{ key = "flightRoutes", label = "Draw their flight paths on hover", bool = true,
		tip = "Hover a flight master (with the mouse or the controller's map cursor) and the flights from it are drawn "
			.. "along their real paths, with where they fly to in the tooltip." },

	{ header = "Boats and zeppelins" },
	{ key = "transportShow", label = "Show boats, zeppelins and the tram", bool = true,
		tip = "An icon at each dock and at the Deeprun Tram's ends, saying where it goes." },
	{ key = "transportRoutes", label = "Draw the way they go on hover", bool = true,
		tip = "Hover a dock and the boat's or zeppelin's route is drawn, "
			.. "across to the other continent on the world map." },

	{ header = "Dungeons and raids" },
	{ key = "entranceShow", label = "Show entrances on zone maps", bool = true,
		tip = "The game's own dungeon and raid icons at each entrance, with the instances behind it and their levels. "
			.. "Blackrock Mountain lists all five behind it." },
	{ key = "entranceContinent", label = "Show them on continent maps too", bool = true,
		tip = "The same icons on the Eastern Kingdoms and Kalimdor maps." },

	{ header = "Icons" },
	{ key = "pinSize", label = "Icon size", range = { 12, 32, 2 },
		tip = "How big the flight master, dock and entrance icons are on the map." },
}

local ZONE = {
	{ header = "On the world map" },
	{ key = "zoneInfo", label = "Zone info box", bool = true,
		tip = "Hover a zone on a continent map (or anywhere on a zone's own map) and a box shows what's below. "
			.. "Drag the box with the mouse to put it anywhere." },
	{ key = "zoneBoxPlace", label = "Where the box sits",
		choices = function() return Places(ns.ZONE_BOX_PLACES, "zoneBoxPlace") end,
		tip = "Pick a corner of the map, or drag the box with the mouse." },
	{ key = "zoneTextSize", label = "Text size", range = { 10, 18, 1 },
		tip = "The size of the box's text." },

	{ header = "What it shows (map and panel)" },
	{ key = "zoneLevels", label = "Level range", bool = true,
		tip = "The zone's level range, coloured against your level the way quests are. Forever's new zones are marked "
			.. "(about): worked out from their quests." },
	{ key = "zoneSide", label = "Alliance, Horde or contested", bool = true,
		tip = "Whose territory it is." },
	{ key = "zoneFishing", label = "Fishing skill", bool = true,
		tip = "The fishing skill the zone needs, and the skill at which no fish get away, coloured against yours: red, "
			.. "most get away; orange, some do; green, none do. "
			.. "Spots with their own level (Bay of Storms...) get a line each." },
	{ key = "zoneDungeons", label = "Dungeons and raids", bool = true,
		tip = "The instances entered from the zone, with their levels." },
	{ key = "zoneHerbs", label = "Herbs (Herbalism)", bool = true,
		tip = "What grows there, the commonest first, each with the skill it needs, and your own Herbalism. "
			.. "Red: you can't gather it. Orange, yellow and green: it raises your skill (orange every time, green "
			.. "now and then). Grey: no more skill from it." },
	{ key = "zoneOres", label = "Ores (Mining)", bool = true,
		tip = "What can be mined there, the commonest first, each with the skill it needs, and your own Mining. "
			.. "The colours mean the same as for herbs." },
	{ key = "zonePools", label = "Fishing pools", bool = true,
		tip = "The fishing pools found there, most first." },

	{ header = "Current zone panel" },
	{ key = "panel", label = "Show the panel", bool = true,
		tip = "A small panel with the zone you're in and its zone info, under the minimap to start with. "
			.. "Drag it with the mouse to move it." },
	{ key = "panelCombat", label = "Hide it in combat", bool = true,
		tip = "Out of the way while you fight." },
	{ key = "panelPlace", label = "Where it sits",
		choices = function() return Places(ns.PANEL_PLACES, "panelPlace") end,
		tip = "Pick a spot, or drag the panel with the mouse." },

	{ header = "Zone journal" },
	{ action = "journal", label = "Zone journal", value = "Open",
		tip = "Herbs, ores and fishing pools with the zones they grow in, every dungeon and raid, "
			.. "and every zone's info." },
	{ key = "journalButton", label = "Journal button", choices = ButtonChoices,
		tip = "Opens and closes the zone journal." },
}

local AUCTION = {
	{ header = "Trying items on" },
	{ key = "auctionPreview", label = "Try items on beside the auction house", bool = true,
		tip = "Ctrl+click an item at the auction house, in its lists or your bags, to see it in a window beside the "
			.. "auction house, which stays open (Blizzard's dressing room closes it when there isn't room for both). "
			.. "Gear goes on your character and more items join it until Reset; mounts and companions show on their "
			.. "own. Needs the mouse, with the gamepad interface on or off." },
}

local PAGES = {
	{ label = "Gamepad", rows = ns.aside and ASIDE or GAMEPAD },
	{ label = "Map", rows = MAP },
	{ label = "Zone info", rows = ZONE },
	{ label = "Auction house", rows = AUCTION },
}

-- What's new (FrogLib News, from CHANGELOG.md): this version's patch notes as a page of text, added when the window is
-- made. Only this version's, as the tallest page sets the window's scale.
local function NewsPage()
	local versions = FrogLib.News.Paragraphs("JerrysAllInOne", 1)
	if not versions[1] then
		return nil
	end
	local rows = { { header = "New in " .. versions[1].version } }
	for _, paragraph in ipairs(versions[1]) do
		rows[#rows + 1] = { note = (paragraph.bullet and "•  " or "") .. paragraph.text }
	end
	return { label = "What's new", rows = rows }
end

local frame
local shownPage = 1
local pages = {}         -- per page: { holder, tab, entries, selectable, selected, bottom, height }
local preview = {}       -- the sample slots under the junk style row

local function Choices(row)
	return type(row.choices) == "function" and (row.choices() or {}) or row.choices
end

local function ValueText(row)
	if row.action then
		return row.value
	end
	local value = ns.db[row.key]
	if row.bool then
		return value and "On" or "Off"
	elseif row.range then
		return tostring(value)
	end
	for _, choice in ipairs(Choices(row)) do
		if choice[1] == value then
			return choice[2]
		end
	end
	return tostring(value)
end

local function RefreshPreview()
	if ns.PreviewJunkMark then
		for i, slot in ipairs(preview) do
			ns.PreviewJunkMark(slot, i)
		end
	end
end

local function Refresh()
	local current = pages[shownPage]
	for i, page in ipairs(pages) do
		local shown = i == shownPage
		page.holder:SetShown(shown)
		page.tab.Selected:SetShown(shown)
		page.tab.Label:SetTextColor(shown and 1 or 0.7, shown and 0.82 or 0.7, shown and 0 or 0.7)
	end
	for _, entry in ipairs(current.entries) do
		if entry.value then
			entry.value:SetText(entry.row.action and entry.row.value or ("<  " .. ValueText(entry.row) .. "  >"))
			entry.highlight:SetShown(entry == current.selected)
		end
	end
	frame.tip:SetText(current.selected and current.selected.row.tip or "")
	frame.tip:ClearAllPoints()
	frame.tip:SetPoint("TOPLEFT", 24, current.bottom - 10)
	frame.tip:SetPoint("TOPRIGHT", -24, current.bottom - 10)
	frame:SetHeight(current.height)
	-- The longest page, with its 80 from the top, doesn't fit a screen at UI scale 1 (768 tall): shrunk to fit,
	-- by the tallest page so the window keeps one size from page to page.
	frame:SetScale(math.min(1, (UIParent:GetHeight() - 10) / (frame.tallest + 80)))
	RefreshPreview()
end

local function Select(entry)
	pages[shownPage].selected = entry
	Refresh()
end

-- The one `direction` steps on from the current one in `list` (IsCurrent), round from the end; from the first if
-- none is current.
local function Step(list, IsCurrent, direction)
	local index = 1
	for i, candidate in ipairs(list) do
		if IsCurrent(candidate) then
			index = i
		end
	end
	return list[(index - 1 + direction) % #list + 1]
end

-- Move a setting on (+1) or back (-1); an action runs.
local function Change(entry, direction)
	local row = entry.row
	if row.action == "guide" then
		frame:Hide()
		C_Timer.After(0, ns.ShowGuide)
		return
	elseif row.action == "journal" then
		frame:Hide()
		C_Timer.After(0, ns.ShowJournal)
		return
	end
	local key = row.key
	if row.bool then
		ns.db[key] = not ns.db[key]
	elseif row.range then
		local low, high, step = row.range[1], row.range[2], row.range[3] or 1
		local value = (ns.db[key] or low) + direction * step
		if value > high then value = low elseif value < low then value = high end
		ns.db[key] = value
	else
		local value = ns.db[key]
		ns.db[key] = Step(Choices(row), function(choice) return choice[1] == value end, direction)[1]
	end
	Refresh()
	ns.Refresh()
end

local function Move(direction)
	local current = pages[shownPage]
	if current.selected then
		Select(Step(current.selectable, function(entry) return entry == current.selected end, direction))
	end
end

local function SetPage(index)
	shownPage = (index - 1) % #pages + 1
	local current = pages[shownPage]
	current.selected = current.selected or current.selectable[1]
	Refresh()
end

local function ChangeSelected(direction)
	local selected = pages[shownPage].selected
	if selected then
		Change(selected, direction)
	end
end

-- The D-pad, A, B and the shoulders while the window is open and nothing else has the controller.
local NAV = {
	PADDUP = function() Move(-1) end,
	PADDDOWN = function() Move(1) end,
	PADDLEFT = function() ChangeSelected(-1) end,
	PADDRIGHT = function() ChangeSelected(1) end,
	PAD1 = function() ChangeSelected(1) end,
	PAD2 = function() frame:Hide() end,
	PADLSHOULDER = function() SetPage(shownPage - 1) end,
	PADRSHOULDER = function() SetPage(shownPage + 1) end,
}

local function BuildPage(index, rows)
	local holder = CreateFrame("Frame", nil, frame)
	holder:SetAllPoints()
	local page = { holder = holder, entries = {}, selectable = {} }
	local y = -72
	for _, row in ipairs(rows) do
		local entry = { row = row }
		if row.header then
			local text = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
			text:SetPoint("TOPLEFT", 18, y - 8)
			text:SetText(row.header)
			text:SetTextColor(1, 0.82, 0)
			y = y - ROW_HEIGHT - 4
		elseif row.note then
			local text = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			text:SetPoint("TOPLEFT", 28, y)
			text:SetWidth(WIDTH - 56) -- set, not from anchors, so its height below is the wrapped one
			text:SetJustifyH("LEFT")
			text:SetText(row.note)
			y = y - text:GetStringHeight() - 12
		else
			local button = CreateFrame("Button", nil, holder)
			button:SetPoint("TOPLEFT", 12, y)
			button:SetPoint("TOPRIGHT", -12, y)
			button:SetHeight(ROW_HEIGHT)
			button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			entry.highlight = button:CreateTexture(nil, "BACKGROUND")
			entry.highlight:SetAllPoints()
			entry.highlight:SetColorTexture(1, 0.82, 0, 0.15)
			entry.highlight:Hide()
			local hover = button:CreateTexture(nil, "HIGHLIGHT")
			hover:SetAllPoints()
			hover:SetColorTexture(1, 1, 1, 0.05)
			entry.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			entry.label:SetPoint("LEFT", 16, 0)
			entry.label:SetText(row.label)
			entry.value = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
			entry.value:SetPoint("RIGHT", -12, 0)
			-- A click moves the setting on, a right-click back.
			button:SetScript("OnClick", function(_, mouseButton)
				Select(entry)
				Change(entry, mouseButton == "RightButton" and -1 or 1)
			end)
			button:SetScript("OnEnter", function() Select(entry) end)
			table.insert(page.selectable, entry)
			y = y - ROW_HEIGHT
			if row.preview then
				-- Three sample bag slots, marked in the chosen style, under the row.
				for i = 1, 3 do
					local slot = CreateFrame("Frame", nil, holder)
					slot:SetSize(37, 37)
					slot:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -24 - (3 - i) * 44, y - 4)
					local icon = slot:CreateTexture(nil, "BACKGROUND")
					icon:SetAllPoints()
					icon:SetTexture(i == 2 and "Interface\\Icons\\INV_Misc_Bone_01"
						or "Interface\\Icons\\INV_Misc_Pelt_Wolf_Ruin_01")
					local count = slot:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
					count:SetPoint("BOTTOMRIGHT", -3, 3)
					count:SetText(i == 3 and "4" or "")
					preview[i] = slot
				end
				local label = holder:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
				label:SetPoint("RIGHT", preview[1], "LEFT", -12, 0)
				label:SetText("Preview")
				y = y - 46
			end
		end
		table.insert(page.entries, entry)
	end
	page.bottom = y
	pages[index] = page
end

local function Build()
	frame = ns.Window("JerrysAIOOptions", 0.95)
	frame:SetWidth(WIDTH)
	frame:SetPoint("TOP", UIParent, "TOP", 0, -80)

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOP", 0, -14)
	title:SetText("Jerry's All-in-one")

	-- Each page, and its name across the top (LB / RB move between them).
	local specs = {}
	for index, pageSpec in ipairs(PAGES) do
		specs[index] = pageSpec
	end
	local news = NewsPage()
	if news then
		specs[#specs + 1] = news
	end
	local x = 18
	for index, pageSpec in ipairs(specs) do
		BuildPage(index, pageSpec.rows)
		local tab = CreateFrame("Button", nil, frame)
		tab.Label = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		tab.Label:SetPoint("CENTER")
		tab.Label:SetText(pageSpec.label)
		tab:SetSize(tab.Label:GetStringWidth() + 28, 24)
		tab:SetPoint("TOPLEFT", x, -40)
		x = x + tab:GetWidth() + 4
		tab.Selected = tab:CreateTexture(nil, "BACKGROUND")
		tab.Selected:SetAllPoints()
		tab.Selected:SetColorTexture(1, 0.82, 0, 0.18)
		local hover = tab:CreateTexture(nil, "HIGHLIGHT")
		hover:SetAllPoints()
		hover:SetColorTexture(1, 1, 1, 0.06)
		tab:SetScript("OnClick", function() SetPage(index) end)
		pages[index].tab = tab
	end
	local shoulders = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	shoulders:SetPoint("TOPRIGHT", -18, -46)
	shoulders:SetText("LB / RB: page")

	frame.tip = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	frame.tip:SetJustifyH("LEFT")
	frame.tip:SetWordWrap(true)
	frame.tip:SetHeight(44)

	-- Each page's height: the tip under its last row. The tallest decides the window's scale (Refresh).
	frame.tallest = 0
	for _, page in ipairs(pages) do
		page.height = -page.bottom + 44 + 60
		frame.tallest = math.max(frame.tallest, page.height)
	end

	local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	hint:SetPoint("BOTTOM", 0, 14)
	hint:SetText("D-pad up / down: pick  ·  left / right or A: change  ·  B: close")

	local navButtons = {}
	for key, Press in pairs(NAV) do
		local button = CreateFrame("Button", "JerrysAIOOptions" .. key, UIParent)
		button:Hide()
		button:RegisterForClicks("AnyDown")
		button:SetScript("OnClick", Press)
		navButtons[key] = button
	end
	local UpdateBindings = ns.Buttons.BindWhileOpen(frame, navButtons)
	frame:SetScript("OnShow", function()
		SetPage(shownPage)
		UpdateBindings()
	end)
	frame:SetScript("OnHide", UpdateBindings)
end

function ns.ShowOptions()
	if InCombatLockdown() then
		return
	end
	if not frame then
		Build()
	end
	frame:Show()
end
