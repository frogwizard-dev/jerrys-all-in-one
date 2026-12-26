-- Zone info: a zone's level range, side, fishing skill, dungeons, herbs, ores and fishing pools, as lines of
-- text. The world map shows them in a box of ours for the zone you hover (with the mouse or the gamepad's cursor),
-- placed where you like; the panel for the zone you're in, the journal for any zone. What's hovered is worked out
-- from where the cursor is (C_Map, read only): nothing of the map's own is touched.
local _, ns = ...
local Map = ns.Map

local Zones = {}
ns.Zones = Zones

local dungeonsIn -- [UiMap ID] = { INSTANCES row, ... }, lowest level first

function Zones.Dungeons(mapID)
	if not dungeonsIn then
		dungeonsIn = {}
		for _, inst in ipairs(ns.INSTANCES) do
			for _, zone in ipairs(inst[7]) do
				dungeonsIn[zone] = dungeonsIn[zone] or {}
				table.insert(dungeonsIn[zone], inst)
			end
		end
		for _, zoneDungeons in pairs(dungeonsIn) do
			table.sort(zoneDungeons, Map.LowestFirst)
		end
	end
	return dungeonsIn[mapID]
end

-- "Fishing 55 (fish stop getting away at 150)": the skill to fish there, and the skill from which no catch escapes
-- ("Your fish got away!"). Coloured by your fishing skill: red, under the first; orange, some get away; green, none.
local function FishingText(base, skill, label)
	local need, sure = math.max(1, base), base + 95
	local color = "|cffffffff"
	if skill then
		color = skill < need and "|cffff2020" or skill < sure and "|cffff8040" or "|cff40c040"
	end
	return color .. (label or "Fishing") .. " " .. need .. "|r |cff909090(fish stop getting away at " .. sure .. ")|r"
end

-- The nodes of one kind (1 herb, 2 ore, 3 pool) in a zone as a line, most spawns first, each herb and ore with the
-- skill it needs and coloured by yours: "Herbalism (you have 11): Peacebloom 1, Earthroot 15". A pool has no skill of
-- its own: it's coloured by this zone's fishing skill (any fish here bites at it).
local NODE_LINES = {
	{ Map.HERBALISM, "Herbalism" },
	{ Map.MINING, "Mining" },
	{ Map.FISHING, "Fishing pools" },
}
local function NodeLine(mapID, kind, limit)
	local spawns = ns.ZONE_NODES[mapID] -- node kind, spawn count, ...
	if not spawns then
		return nil
	end
	local rank, bonus = Map.Skill(NODE_LINES[kind][1])
	local zone = ns.ZONES[mapID]
	local poolNeed = zone and zone[4] and math.max(1, zone[4])
	local parts = {}
	for i = 1, #spawns - 1, 2 do
		local node = ns.NODE_KINDS[spawns[i]]
		if node[2] == kind then
			if kind == 3 then
				parts[#parts + 1] = Map.PoolColor(rank, poolNeed or node[3]) .. node[1] .. "|r"
			else
				parts[#parts + 1] = Map.SkillColor(rank, node[3], bonus) .. node[1] .. " " .. node[3] .. "|r"
			end
			if #parts >= limit then
				break
			end
		end
	end
	if #parts == 0 then
		return nil
	end
	local label = "|cffffd100" .. NODE_LINES[kind][2]
	if kind ~= 3 then
		label = label .. "|r |cff909090(" .. Map.SkillText(rank, bonus) .. ")"
	end
	return label .. ":|r " .. table.concat(parts, ", ")
end

-- The lines for a zone: { text, ... }. all: every line whatever the settings (the journal).
function Zones.Lines(mapID, all)
	local db = ns.db
	local lines = {}
	local zone = ns.ZONES[mapID]
	if zone then
		local firstLine = {} -- levels and side
		if (all or db.zoneLevels) and zone[1] > 0 then
			local about = zone[5] and " |cff909090(about)|r" or ""
			firstLine[#firstLine + 1] = "Levels " .. Map.LevelText(zone[1], zone[2]) .. about
		end
		if all or db.zoneSide then
			firstLine[#firstLine + 1] = Map.SideText(zone[3])
		end
		if #firstLine > 0 then
			lines[#lines + 1] = table.concat(firstLine, "  ·  ")
		end
		if (all or db.zoneFishing) and zone[4] then
			local skill = Map.Skill(Map.FISHING)
			lines[#lines + 1] = FishingText(zone[4], skill)
			local spots = ns.FISHING_SPOTS[mapID]
			if spots then
				for i = 1, #spots - 1, 2 do
					lines[#lines + 1] = "   " .. FishingText(spots[i + 1], skill, spots[i] .. ":")
				end
			end
		end
	end
	if all or db.zoneDungeons then
		local dungeons = Zones.Dungeons(mapID)
		if dungeons then
			for _, inst in ipairs(dungeons) do
				local icon = inst[5] == 1 and "|A:Raid:14:14|a " or "|A:Dungeon:14:14|a "
				lines[#lines + 1] = icon .. ns.InstanceLine(inst)
			end
		end
	end
	local limit = all and 12 or 6
	if all or db.zoneHerbs then
		lines[#lines + 1] = NodeLine(mapID, 1, limit)
	end
	if all or db.zoneOres then
		lines[#lines + 1] = NodeLine(mapID, 2, limit)
	end
	if all or db.zonePools then
		lines[#lines + 1] = NodeLine(mapID, 3, limit)
	end
	return lines
end

------------------------------------------------------------------------------
-- On the world map: a box of ours, where the player puts it
------------------------------------------------------------------------------

-- Where the box can sit: a corner of the map's area, or anywhere on screen once dragged (Map.PlaceBox).
local function MapArea()
	return WorldMapFrame:GetCanvasContainer()
end
ns.ZONE_BOX_PLACES = {
	{ "BOTTOMLEFT", "Bottom left of the map", "BOTTOMLEFT", 8, 8, MapArea, "BOTTOMLEFT" },
	{ "BOTTOMRIGHT", "Bottom right of the map", "BOTTOMRIGHT", -8, 8, MapArea, "BOTTOMRIGHT" },
	{ "TOPLEFT", "Top left of the map", "TOPLEFT", 8, -8, MapArea, "TOPLEFT" },
	{ "TOPRIGHT", "Top right of the map", "TOPRIGHT", -8, -8, MapArea, "TOPRIGHT" },
}

local CHECK_EVERY = 0.05
local driver, box
local shownFor, shownOn -- the zone the box shows, and the map it was picked on
local lastMap, lastU, lastV

-- The text size setting, and the box's width to go with it.
local function Font()
	local size = ns.db.zoneTextSize
	box.title:SetFont(STANDARD_TEXT_FONT, size + 1, "")
	box.text:SetFont(STANDARD_TEXT_FONT, size, "")
	box:SetWidth(size * 24)
end

-- Where the cursor is on the canvas (0-1 each way), or nil off the map: the soft cursor while it moved last or the
-- mouse is off the map (the map's own zone label's rule), else the mouse.
local function Cursor(map)
	local container, canvas = map:GetCanvasContainer(), map:GetCanvas()
	local mouseOn = container:IsMouseOver()
	local x, y = FrogLib.MapPins.SoftCursor(not mouseOn)
	if x then
		local left, bottom, width, height = container:GetRect()
		local containerScale = container:GetEffectiveScale()
		if not left or x < left * containerScale or x > (left + width) * containerScale
			or y < bottom * containerScale or y > (bottom + height) * containerScale then
			return nil
		end
	elseif mouseOn then
		x, y = GetCursorPosition()
	else
		return nil
	end
	local scale = canvas:GetEffectiveScale()
	local left, top, width, height = canvas:GetLeft(), canvas:GetTop(), canvas:GetWidth(), canvas:GetHeight()
	if not (left and width > 0 and height > 0) then
		return nil
	end
	return (x / scale - left) / width, (top - y / scale) / height
end

-- The box shows `mapID`'s zone info (hidden when it has none), picked on the map `onMap`.
local function Show(mapID, onMap)
	shownOn = mapID and onMap
	if mapID == shownFor then
		return
	end
	shownFor = mapID
	local lines = mapID and Zones.Lines(mapID) or {}
	local mapInfo = mapID and C_Map.GetMapInfo(mapID)
	if #lines == 0 or not mapInfo then
		box:Hide()
		return
	end
	box:Show()
	Map.FillBox(box, mapInfo.name, lines)
end

-- Off the map, over the sea or between zones, the box keeps the last zone while the map stays on the same map: it
-- doesn't flicker from zone to zone, and the mouse can reach it wherever it was put.
local function Keep(mapID)
	if mapID ~= shownOn then
		Show(nil)
	end
end

local function Check(map)
	-- The mouse on the box (to drag it) keeps what it shows; not while the gamepad's cursor is the one in use.
	if box:IsShown() and box:IsMouseOver() and not FrogLib.MapPins.SoftCursor() then
		return
	end
	local mapID = map:GetMapID()
	local u, v = Cursor(map)
	if not (mapID and u) then
		lastMap = nil
		return Keep(mapID)
	end
	-- Nothing moved: nothing to look up.
	if mapID == lastMap and u == lastU and v == lastV then
		return
	end
	lastMap, lastU, lastV = mapID, u, v
	local under = C_Map.GetMapInfoAtPosition(mapID, u, v)
	if under and under.mapID ~= mapID then
		-- Over a zone on a continent, or a city on a zone map.
		return Show(under.mapID, mapID)
	end
	if Map.Kind(mapID) == 3 then
		-- Anywhere on a zone's own map.
		return Show(mapID, mapID)
	end
	Keep(mapID)
end

local function Place()
	Map.PlaceBox(box, ns.ZONE_BOX_PLACES, ns.db.zoneBoxPlace, ns.db.zoneBoxSpot)
end

local function Build()
	local map = WorldMapFrame
	if driver or not (map and map.GetCanvasContainer) then
		return
	end
	box = Map.Box("JerrysAIOZoneBox", function(spot)
		ns.db.zoneBoxSpot, ns.db.zoneBoxPlace = spot, "CUSTOM"
	end)
	box:SetFrameStrata("FULLSCREEN_DIALOG") -- over the map (HIGH, or what the game's rules make it), under pin tips
	box:Hide()
	Font()
	Place()
	-- On the map's area, so it runs only while the map shows: what's under the cursor, 20 times a second.
	driver = CreateFrame("Frame", nil, map:GetCanvasContainer())
	driver:SetSize(1, 1)
	driver:SetPoint("TOPLEFT")
	local elapsed = 0
	driver:SetScript("OnUpdate", function(_, sinceLast)
		elapsed = elapsed + sinceLast
		if elapsed < CHECK_EVERY then return end
		elapsed = 0
		Check(map)
	end)
	driver:SetScript("OnHide", function()
		lastMap = nil
		Show(nil)
	end)
	driver:SetShown(ns.db.zoneInfo)
end

ns.OnLogin(function()
	if WorldMapFrame then
		Build()
	else
		local waiter = CreateFrame("Frame")
		waiter:RegisterEvent("ADDON_LOADED")
		waiter:SetScript("OnEvent", function(self, _, name)
			if name == "Blizzard_WorldMap" then
				self:UnregisterAllEvents()
				Build()
			end
		end)
	end
end)

ns.OnRefresh(function()
	if driver then
		Font()
		Place()
		-- Drawn again with the new settings (now, if it shows: the mouse may be resting on it).
		local zone = shownFor
		shownFor, lastMap = false, nil
		if zone and box:IsShown() then
			Show(zone, shownOn)
		end
		driver:SetShown(ns.db.zoneInfo)
	end
end)
