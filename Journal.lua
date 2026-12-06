-- The zone journal: look anything up the other way round. Herbs, ores and fishing pools with the zones they
-- grow in (most spawns first), every dungeon and raid with its levels and entrance, and every zone with all
-- its zone info. A window of ours for the controller (NAV, bound only while it's open) or the mouse, opened
-- with its controller button (Buttons.lua), /jerry journal or the settings.
local _, ns = ...
local Map = ns.Map

local ROWS = 16
local ROW_HEIGHT = 22
local LIST_WIDTH = 290
local PANE_WIDTH = 380

local TABS = {
	{ label = "Herbs", node = 1, skill = Map.HERBALISM, skillName = "Herbalism" },
	{ label = "Ores", node = 2, skill = Map.MINING, skillName = "Mining" },
	{ label = "Fishing pools", node = 3, skill = Map.FISHING, skillName = "Fishing" },
	{ label = "Dungeons", dungeons = true },
	{ label = "Zones", zones = true },
}

local frame, tabButtons, rows, paneTitle, paneText, filterText, emptyText
local tab, selected, offset = 1, 1, 0
local entries = {}  -- what the list shows now: { name, value (right-hand text), Detail = fn }

local zoneNames = {}
local function ZoneName(mapID)
	local name = zoneNames[mapID]
	if not name then
		local mapInfo = C_Map.GetMapInfo(mapID)
		name = mapInfo and mapInfo.name or ("Map " .. mapID)
		zoneNames[mapID] = name
	end
	return name
end

local function LevelOf(mapID)
	local zone = ns.ZONES[mapID]
	if zone and zone[1] > 0 then
		return Map.LevelText(zone[1], zone[2])
	end
	return ""
end

-- Herbs, ores or pools: each of that kind, with the zones it spawns in.
local function NodeEntries(current)
	local listed = {}
	local skill, bonus = Map.Skill(current.skill)
	-- A pool needs no skill of its own: node[3] is the fishing skill of the easiest zone it's in. "Skill-ups only"
	-- keeps the pools you can fish somewhere.
	local pools = current.node == 3
	for index, node in ipairs(ns.NODE_KINDS) do
		local wanted = not ns.db.journalSkillUps
			or (pools and skill ~= nil and skill >= node[3])
			or (not pools and Map.SkillUp(skill, node[3], bonus))
		if node[2] == current.node and wanted then
			local color = pools and Map.PoolColor(skill, node[3]) or Map.SkillColor(skill, node[3], bonus)
			listed[#listed + 1] = {
				name = color .. node[1] .. "|r",
				value = "|cffb0b0b0" .. node[3] .. "|r",
				Detail = function()
					local zones = {}
					for mapID, spawns in pairs(ns.ZONE_NODES) do
						for i = 1, #spawns - 1, 2 do
							if spawns[i] == index then
								zones[#zones + 1] = { mapID, spawns[i + 1] }
							end
						end
					end
					table.sort(zones, function(first, second) return first[2] > second[2] end)
					local you = "  |cff909090(" .. Map.SkillText(skill, not pools and bonus or 0) .. ")|r"
					local lines = { pools
						and ("Fishing " .. color .. node[3] .. "|r in the easiest zone it's in" .. you)
						or ("Needs " .. color .. node[3] .. " " .. current.skillName .. "|r" .. you),
						" ", "|cffffd100Found in:|r" }
					for i = 1, math.min(#zones, 14) do
						local mapID, spawns = zones[i][1], zones[i][2]
						local level = LevelOf(mapID)
						local zone = ns.ZONES[mapID]
						-- A pool's zones each say the fishing skill they need.
						local fishing = ""
						if pools and zone and zone[4] then
							local need = math.max(1, zone[4])
							fishing = "  ·  " .. Map.PoolColor(skill, need) .. "Fishing " .. need .. "|r"
						end
						lines[#lines + 1] = ZoneName(mapID) .. "  |cff909090" .. spawns .. " spawns|r"
							.. (level ~= "" and ("  ·  " .. level) or "") .. fishing
					end
					if #zones == 0 then
						lines[#lines + 1] = "|cff909090Nowhere known.|r"
					end
					return node[1], lines
				end,
			}
		end
	end
	return listed
end

-- Where an entrance is, as zone map coordinates: "Westfall 42.6, 71.8".
local function EntranceText(inst)
	local entrance = ns.Entrances()[inst[6]]
	if not (entrance and entrance.continent) then
		return nil
	end
	for _, mapID in ipairs(inst[7]) do
		local u, v = Map.Pos(entrance.continent, entrance.x, entrance.y, mapID)
		if u then
			return string.format("%s %.1f, %.1f", ZoneName(mapID), u * 100, v * 100)
		end
	end
end

local function TooHigh(low)
	return ns.db.journalMyLevel and low > (UnitLevel("player") or 1) + 3
end

local function DungeonEntries()
	local listed = {}
	local sorted = {}
	for _, inst in ipairs(ns.INSTANCES) do
		sorted[#sorted + 1] = inst
	end
	table.sort(sorted, Map.LowestFirst)
	for _, inst in ipairs(sorted) do
		if not TooHigh(inst[2]) then
			listed[#listed + 1] = {
				name = inst[1],
				value = Map.LevelText(inst[2], inst[3]),
				Detail = function()
					local kind = inst[5] == 1 and "Raid" or "Dungeon"
					local level = Map.LevelText(inst[2], inst[3])
					local lines = { kind .. ", level " .. level .. ", " .. inst[4] .. " players" }
					local entrance = ns.Entrances()[inst[6]]
					if entrance and entrance.name then
						lines[#lines + 1] = "In " .. entrance.name
					end
					local where = EntranceText(inst)
					if where then
						lines[#lines + 1] = " "
						lines[#lines + 1] = "|cffffd100Entrance:|r " .. where
					end
					return inst[1], lines
				end,
			}
		end
	end
	return listed
end

-- Lowest level first, cities (no levels) last.
local function SortLevel(mapID)
	local low = ns.ZONES[mapID][1]
	return low > 0 and low or 100
end

local function ZoneEntries()
	local listed, sorted = {}, {}
	for mapID, zone in pairs(ns.ZONES) do
		if zone[1] > 0 or zone[3] > 0 then
			sorted[#sorted + 1] = mapID
		end
	end
	table.sort(sorted, function(first, second)
		local firstLevel, secondLevel = SortLevel(first), SortLevel(second)
		if firstLevel ~= secondLevel then return firstLevel < secondLevel end
		return ZoneName(first) < ZoneName(second)
	end)
	for _, mapID in ipairs(sorted) do
		if not TooHigh(ns.ZONES[mapID][1]) then
			listed[#listed + 1] = {
				mapID = mapID,
				name = ZoneName(mapID),
				value = LevelOf(mapID),
				Detail = function()
					return ZoneName(mapID), ns.Zones.Lines(mapID, true)
				end,
			}
		end
	end
	return listed
end

local function Fill()
	local current = TABS[tab]
	if current.node then
		entries = NodeEntries(current)
	elseif current.dungeons then
		entries = DungeonEntries()
	else
		entries = ZoneEntries()
	end
end

local function Draw()
	local current = TABS[tab]
	for i, button in ipairs(tabButtons) do
		button.Selected:SetShown(i == tab)
		button.Label:SetTextColor(i == tab and 1 or 0.7, i == tab and 0.82 or 0.7, i == tab and 0 or 0.7)
	end
	if selected > #entries then selected = #entries end
	if selected < 1 then selected = 1 end
	if selected <= offset then offset = selected - 1 end
	if selected > offset + ROWS then offset = selected - ROWS end
	offset = math.max(0, math.min(offset, math.max(0, #entries - ROWS)))
	for i, row in ipairs(rows) do
		local entry = entries[offset + i]
		if entry then
			row.Name:SetText(entry.name)
			row.Value:SetText(entry.value)
			row.Selected:SetShown(offset + i == selected)
			row:Show()
		else
			row:Hide()
		end
	end
	local entry = entries[selected]
	if entry then
		local title, lines = entry.Detail()
		paneTitle:SetText(title)
		paneText:SetText(table.concat(lines, "\n"))
	else
		paneTitle:SetText("")
		paneText:SetText("")
	end
	emptyText:SetShown(#entries == 0)
	local filter = current.node and ("Skill-ups only: " .. (ns.db.journalSkillUps and "on" or "off"))
		or ("Not far above my level: " .. (ns.db.journalMyLevel and "on" or "off"))
	filterText:SetText(filter)
end

local function SetTab(index)
	tab = (index - 1) % #TABS + 1
	selected, offset = 1, 0
	Fill()
	Draw()
end

local function Move(step)
	selected = math.max(1, math.min(#entries, selected + step))
	Draw()
end

-- The entry picked stays picked when it's still listed.
local function ToggleFilter()
	if TABS[tab].node then
		ns.db.journalSkillUps = not ns.db.journalSkillUps
	else
		ns.db.journalMyLevel = not ns.db.journalMyLevel
	end
	local picked = entries[selected] and entries[selected].name
	Fill()
	for i, entry in ipairs(entries) do
		if entry.name == picked then
			selected = i
		end
	end
	Draw()
end

-- The zone you're in, on the Zones tab (the level filter let go if it hides it).
local function ThisZone()
	local mapID = ns.CurrentZone()
	local zone = mapID and ns.ZONES[mapID]
	-- The Zones tab lists the zones with levels or a side (ZoneEntries): any other stays where you were.
	if not (zone and (zone[1] > 0 or zone[3] > 0)) then
		ns.Say(mapID and "The zone you're in isn't in the journal." or "No zone info here.")
		return
	end
	local function Find()
		tab = #TABS
		Fill()
		for i, entry in ipairs(entries) do
			if entry.mapID == mapID then return i end
		end
	end
	local found = Find()
	if not found and ns.db.journalMyLevel then
		ns.db.journalMyLevel = false
		found = Find()
	end
	selected, offset = found or 1, 0
	Draw()
end

local NAV = {
	PADDUP = function() Move(-1) end,
	PADDDOWN = function() Move(1) end,
	PADDLEFT = function() SetTab(tab - 1) end,
	PADDRIGHT = function() SetTab(tab + 1) end,
	PADLSHOULDER = function() SetTab(tab - 1) end,
	PADRSHOULDER = function() SetTab(tab + 1) end,
	PAD3 = ToggleFilter,
	PAD4 = ThisZone,
	PAD2 = function() frame:Hide() end,
}

local function Build()
	frame = ns.Window("JerrysAIOJournal", 0.95)
	frame:SetSize(LIST_WIDTH + PANE_WIDTH + 52, 120 + ROWS * ROW_HEIGHT)
	frame:SetPoint("CENTER", UIParent, "CENTER", 0, 30)

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOP", 0, -14)
	title:SetText("Zone journal")

	tabButtons = {}
	local x = 16
	for i, tabSpec in ipairs(TABS) do
		local button = CreateFrame("Button", nil, frame)
		button.Label = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		button.Label:SetPoint("CENTER")
		button.Label:SetText(tabSpec.label)
		button:SetSize(button.Label:GetStringWidth() + 24, 24)
		button:SetPoint("TOPLEFT", x, -40)
		x = x + button:GetWidth() + 4
		button.Selected = button:CreateTexture(nil, "BACKGROUND")
		button.Selected:SetAllPoints()
		button.Selected:SetColorTexture(1, 0.82, 0, 0.18)
		local hover = button:CreateTexture(nil, "HIGHLIGHT")
		hover:SetAllPoints()
		hover:SetColorTexture(1, 1, 1, 0.06)
		button:SetScript("OnClick", function() SetTab(i) end)
		tabButtons[i] = button
	end

	filterText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	filterText:SetPoint("TOPRIGHT", -18, -46)

	rows = {}
	for i = 1, ROWS do
		local row = CreateFrame("Button", nil, frame)
		row:SetSize(LIST_WIDTH, ROW_HEIGHT)
		row:SetPoint("TOPLEFT", 16, -72 - (i - 1) * ROW_HEIGHT)
		row.Selected = row:CreateTexture(nil, "BACKGROUND")
		row.Selected:SetAllPoints()
		row.Selected:SetColorTexture(1, 0.82, 0, 0.15)
		local hover = row:CreateTexture(nil, "HIGHLIGHT")
		hover:SetAllPoints()
		hover:SetColorTexture(1, 1, 1, 0.05)
		row.Name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		row.Name:SetPoint("LEFT", 8, 0)
		row.Name:SetPoint("RIGHT", -70, 0)
		row.Name:SetJustifyH("LEFT")
		row.Name:SetWordWrap(false)
		row.Value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.Value:SetPoint("RIGHT", -8, 0)
		row:SetScript("OnClick", function()
			selected = offset + i
			Draw()
		end)
		rows[i] = row
	end
	frame:EnableMouseWheel(true)
	frame:SetScript("OnMouseWheel", function(_, delta)
		offset = math.max(0, math.min(offset - delta * 3, math.max(0, #entries - ROWS)))
		selected = math.max(offset + 1, math.min(selected, offset + ROWS))
		Draw()
	end)

	emptyText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	emptyText:SetPoint("TOPLEFT", 24, -80)
	emptyText:SetText("Nothing here with this filter (X).")

	local divider = frame:CreateTexture(nil, "ARTWORK")
	divider:SetColorTexture(0.8, 0.65, 0.25, 0.3)
	divider:SetSize(1, ROWS * ROW_HEIGHT)
	divider:SetPoint("TOPLEFT", LIST_WIDTH + 24, -72)

	paneTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	paneTitle:SetPoint("TOPLEFT", LIST_WIDTH + 36, -74)
	paneTitle:SetWidth(PANE_WIDTH)
	paneTitle:SetJustifyH("LEFT")
	paneText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	paneText:SetPoint("TOPLEFT", paneTitle, "BOTTOMLEFT", 0, -10)
	paneText:SetWidth(PANE_WIDTH)
	paneText:SetJustifyH("LEFT")
	paneText:SetSpacing(3)

	local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	hint:SetPoint("BOTTOMLEFT", 18, 16)
	hint:SetText("LB / RB: tab  ·  D-pad: pick  ·  X: filter  ·  Y: this zone  ·  B: close")

	local navButtons = {}
	for key, Press in pairs(NAV) do
		local button = CreateFrame("Button", "JerrysAIOJournal" .. key, UIParent)
		button:Hide()
		button:RegisterForClicks("AnyDown")
		button:SetScript("OnClick", Press)
		navButtons[key] = button
	end
	local UpdateBindings = ns.Buttons.BindWhileOpen(frame, navButtons)
	frame:SetScript("OnShow", function()
		Fill()
		Draw()
		UpdateBindings()
	end)
	frame:SetScript("OnHide", UpdateBindings)
end

function ns.ShowJournal()
	if InCombatLockdown() then
		return
	end
	if not frame then
		Build()
	end
	frame:Show()
end

local function Toggle()
	if ns.GuideTried then
		ns.GuideTried("journal")
	end
	if frame and frame:IsShown() then
		frame:Hide()
	else
		ns.ShowJournal()
	end
end

-- Its controller button (journalButton): opens it, or closes it again.
local button = CreateFrame("Button", "JerrysAIOJournalButton", UIParent)
button:Hide()
button:RegisterForClicks("AnyDown")
button:SetScript("OnClick", function() C_Timer.After(0, Toggle) end)

-- While Gamepad QoL runs alongside, a button it uses stays its own (checked at login and on each settings change;
-- Buttons.lua has already bound for the change by then, so it binds again if the answer moved).
local free = true
local function CheckFree()
	local was = free
	free = true
	if ns.aside and type(GamepadQoLDB) == "table" then
		for name, value in pairs(GamepadQoLDB) do
			if value == ns.db.journalButton and type(name) == "string" and name:find("Button$") then
				free = false
			end
		end
	end
	if free ~= was then
		ns.Buttons.Apply()
	end
end
ns.OnLogin(CheckFree)
ns.OnRefresh(CheckFree)
ns.Buttons.Add("journal", button, function()
	return free
end)
