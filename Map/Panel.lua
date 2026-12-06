-- The current zone panel: the zone you're in, with its zone info lines (Zones.lua, the same settings as the
-- map's), small, out of the way, hidden in combat if wanted. Our own box on UIParent (Map.Box). Worked out again
-- only when the zone, your level or your skills change.
local _, ns = ...
local Map = ns.Map

-- Where it can sit: { setting, label, point, x, y, Anchor, anchorPoint } (Map.PlaceBox). Under the minimap it's placed
-- on the minimap itself, so it follows the minimap's size (UI scale, Edit Mode) and any addon that moves it; the
-- offsets clear the minimap's border. Dragged with the mouse, it stays where it's left.
local function MinimapFrame()
	return Minimap
end
ns.PANEL_PLACES = {
	{ "TOPRIGHT", "Under the minimap", "TOPRIGHT", 8, -20, MinimapFrame, "BOTTOMRIGHT" },
	{ "TOPLEFT", "Top left", "TOPLEFT", 18, -120 },
	{ "LEFT", "Left side", "LEFT", 18, 80 },
	{ "RIGHT", "Right side", "RIGHT", -18, 80 },
	{ "TOP", "Top middle", "TOP", 0, -60 },
}

local frame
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

-- A skill's rank and bonus, for the key below.
local function SkillKey(line)
	local rank, bonus = Map.Skill(line)
	return (rank or 0) .. "+" .. (bonus or 0)
end

local function Draw()
	queued = false
	if not frame then return end
	if not ns.db.panel or (ns.db.panelCombat and InCombatLockdown()) then
		frame:Hide()
		return
	end
	local mapID, name = CurrentZone()
	-- Weapon skill-ups and subzones change nothing here: only drawn again when what it shows could differ (or it was
	-- hidden: it's measured while shown).
	local key = (mapID or 0) .. ":" .. (UnitLevel("player") or 0) .. ":" .. SkillKey(Map.HERBALISM) .. ":"
		.. SkillKey(Map.MINING) .. ":" .. SkillKey(Map.FISHING) .. ":" .. settingsCount
	if key == drawnKey and frame:IsShown() then return end
	drawnKey = key
	local lines = mapID and ns.Zones.Lines(mapID) or {}
	frame:SetShown(#lines > 0)
	if #lines > 0 then
		Map.FillBox(frame, name, lines)
	end
end

-- Bursts of zone and skill news come as one redraw on the next frame.
local function Queue()
	if not queued then
		queued = true
		C_Timer.After(0, Draw)
	end
end

local function Build()
	frame = Map.Box("JerrysAIOZonePanel", function(spot)
		ns.db.panelSpot, ns.db.panelPlace = spot, "CUSTOM"
	end)
	frame:SetWidth(250)
	frame:SetFrameStrata("LOW")
	frame:Hide()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", Queue)

-- PLAYER_LEVEL_CHANGED, not PLAYER_LEVEL_UP: by then UnitLevel gives the new level the colours are worked out from.
-- Gear can carry a gathering bonus.
local EVENTS = { "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_CHANGED", "SKILL_LINES_CHANGED",
	"PLAYER_EQUIPMENT_CHANGED" }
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
		Map.PlaceBox(frame, ns.PANEL_PLACES, ns.db.panelPlace, ns.db.panelSpot)
		Queue()
	elseif frame then
		frame:Hide()
	end
end

ns.OnLogin(Apply)
ns.OnRefresh(Apply)

-- The zone you're in now (the journal's "this zone").
ns.CurrentZone = CurrentZone
