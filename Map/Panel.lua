-- The current zone panel: the zone you're in, with its zone info lines (Zones.lua, the same settings as the
-- map's), small, out of the way, hidden in combat if wanted. Our own frame on UIParent. Worked out again only
-- when the zone, your level or your skills change.
local _, ns = ...

-- Where it can sit: [setting] = { label, point, x, y } (on UIParent). Dragged with the mouse, it stays put.
ns.PANEL_PLACES = {
	{ "TOPRIGHT", "Top right, under the minimap", "TOPRIGHT", -18, -230 },
	{ "TOPLEFT", "Top left", "TOPLEFT", 18, -120 },
	{ "LEFT", "Left side", "LEFT", 18, 80 },
	{ "RIGHT", "Right side", "RIGHT", -18, 80 },
	{ "TOP", "Top middle", "TOP", 0, -60 },
}

local frame, title, text
local queued = false
local drawnKey -- what the panel shows now was worked out from: zone, level, gathering skills, settings
local settingsCount = 0

-- The zone you're in: the map the game gives, walked up past any dungeon or micro-map to its zone.
local function CurrentZone()
	local mapID = C_Map.GetBestMapForUnit("player")
	local steps = 0
	while mapID and steps < 6 do
		local mapInfo = C_Map.GetMapInfo(mapID)
		if not mapInfo then return nil end
		if mapInfo.mapType == 3 then return mapID, mapInfo.name end
		if mapInfo.mapType < 3 then return nil end
		mapID = mapInfo.parentMapID
		steps = steps + 1
	end
end

local function Place()
	frame:ClearAllPoints()
	local saved = ns.db.panelSpot
	if ns.db.panelPlace == "CUSTOM" and type(saved) == "table" then
		frame:SetPoint(saved[1], UIParent, saved[1], saved[2], saved[3])
		return
	end
	for _, place in ipairs(ns.PANEL_PLACES) do
		if place[1] == ns.db.panelPlace then
			frame:SetPoint(place[3], UIParent, place[3], place[4], place[5])
			return
		end
	end
	local place = ns.PANEL_PLACES[1]
	frame:SetPoint(place[3], UIParent, place[3], place[4], place[5])
end

local function Draw()
	queued = false
	if not frame then return end
	if not ns.db.panel or (ns.db.panelCombat and InCombatLockdown()) then
		frame:Hide()
		return
	end
	local mapID, name = CurrentZone()
	local Map = ns.Map
	-- Weapon skill-ups and subzones change nothing here: only drawn again when what it shows could differ.
	local key = (mapID or 0) .. ":" .. (UnitLevel("player") or 0) .. ":" .. (Map.Skill(Map.HERBALISM) or 0) .. ":"
		.. (Map.Skill(Map.MINING) or 0) .. ":" .. (Map.Skill(Map.FISHING) or 0) .. ":" .. settingsCount
	if key ~= drawnKey then
		drawnKey = key
		local lines = mapID and ns.Zones.Lines(mapID) or {}
		frame.empty = #lines == 0
		title:SetText(name or "")
		text:SetText(table.concat(lines, "\n"))
		frame:SetHeight(title:GetStringHeight() + text:GetStringHeight() + 20)
	end
	frame:SetShown(not frame.empty)
end

-- Bursts of zone and skill news come as one redraw on the next frame.
local function Queue()
	if not queued then
		queued = true
		C_Timer.After(0, Draw)
	end
end

local function Build()
	frame = CreateFrame("Frame", "JerrysAIOZonePanel", UIParent, "BackdropTemplate")
	frame:SetSize(250, 60)
	frame:SetFrameStrata("LOW")
	frame:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 12,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	frame:SetBackdropColor(0.04, 0.04, 0.05, 0.7)
	frame:SetBackdropBorderColor(0.5, 0.42, 0.2, 0.8)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(self)
		if not InCombatLockdown() then self:StartMoving() end
	end)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, _, x, y = self:GetPoint(1)
		ns.db.panelSpot = { point, math.floor(x + 0.5), math.floor(y + 0.5) }
		ns.db.panelPlace = "CUSTOM"
	end)
	title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", 10, -8)
	title:SetPoint("TOPRIGHT", -10, -8)
	title:SetJustifyH("LEFT")
	text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
	text:SetPoint("TOPRIGHT", title, "BOTTOMRIGHT", 0, -4)
	text:SetJustifyH("LEFT")
	text:SetSpacing(2)
	Place()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", Queue)

-- PLAYER_LEVEL_CHANGED, not PLAYER_LEVEL_UP: by then UnitLevel gives the new level the colours are worked out from.
local EVENTS = { "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_CHANGED", "SKILL_LINES_CHANGED" }
local COMBAT_EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }

-- Listening only while it's on (and to fights only while it hides in them).
local function Apply()
	events:UnregisterAllEvents()
	if ns.db.panel then
		if not frame then Build() end
		for _, event in ipairs(EVENTS) do events:RegisterEvent(event) end
		if ns.db.panelCombat then
			for _, event in ipairs(COMBAT_EVENTS) do events:RegisterEvent(event) end
		end
		settingsCount = settingsCount + 1
		Place()
		Queue()
	elseif frame then
		frame:Hide()
	end
end

ns.OnLogin(Apply)
ns.OnRefresh(Apply)

-- The zone you're in now (the journal's "this zone").
ns.CurrentZone = CurrentZone
