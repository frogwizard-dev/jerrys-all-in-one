-- Zone info: a zone's level range, side, fishing skill, dungeons, herbs, ores and fishing pools, as lines of
-- text. The world map shows them under a zone's name as you hover it (with the mouse or the gamepad's cursor),
-- the panel for the zone you're in, the journal for any zone. The map's own name label is left alone: our lines
-- are a frame of ours under it, worked out from where the cursor is (C_Map, read only).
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

-- "Fishing 55, no getaways at 150", coloured by your fishing skill (red: fish get away nearly always,
-- orange: some do, green: none do).
local function FishingText(base, skill, label)
	local need, sure = math.max(1, base), base + 95
	local color = "|cffffffff"
	if skill then
		color = skill < need and "|cffff2020" or skill < sure and "|cffff8040" or "|cff40c040"
	end
	return color .. (label or "Fishing") .. " " .. need .. "|r, no getaways at " .. sure
end

-- The names of the nodes of one kind (1 herb, 2 ore, 3 pool) in a zone, most spawns first, coloured by your skill
-- (a pool by this zone's fishing skill: any fish here bites at it).
local SKILL_LINES = { Map.HERBALISM, Map.MINING, Map.FISHING }
local function NodeText(mapID, kind, limit)
	local spawns = ns.ZONE_NODES[mapID] -- node kind, spawn count, ...
	if not spawns then
		return nil
	end
	local skill = Map.Skill(SKILL_LINES[kind])
	local zone = ns.ZONES[mapID]
	local poolNeed = zone and zone[4] and math.max(1, zone[4])
	local parts = {}
	for i = 1, #spawns - 1, 2 do
		local node = ns.NODE_KINDS[spawns[i]]
		if node[2] == kind then
			local color = kind == 3 and Map.PoolColor(skill, poolNeed or node[3]) or Map.SkillColor(skill, node[3])
			parts[#parts + 1] = color .. node[1] .. "|r |cff909090" .. spawns[i + 1] .. "|r"
			if #parts >= limit then
				break
			end
		end
	end
	if #parts == 0 then
		return nil
	end
	return table.concat(parts, ", ")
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
	if all or db.zoneNodes then
		local herbs, ores = NodeText(mapID, 1, limit), NodeText(mapID, 2, limit)
		if herbs then lines[#lines + 1] = "|cffffd100Herbs:|r " .. herbs end
		if ores then lines[#lines + 1] = "|cffffd100Ores:|r " .. ores end
	end
	if all or db.zonePools then
		local pools = NodeText(mapID, 3, limit)
		if pools then lines[#lines + 1] = "|cffffd100Fishing pools:|r " .. pools end
	end
	return lines
end

------------------------------------------------------------------------------
-- On the world map, under the zone's name
------------------------------------------------------------------------------

local CHECK_EVERY = 0.05
local frame, text, shownFor, shownTitled
local lastMap, lastU, lastV

local function Font()
	text:SetFont(STANDARD_TEXT_FONT, ns.db.zoneTextSize, "OUTLINE")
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

local function Show(mapID, titled)
	titled = titled and true or false
	if mapID == shownFor and titled == shownTitled then
		return
	end
	shownFor, shownTitled = mapID, titled
	local lines = mapID and Zones.Lines(mapID) or {}
	if mapID and titled and #lines > 0 then
		local mapInfo = C_Map.GetMapInfo(mapID)
		if mapInfo and mapInfo.name then
			table.insert(lines, 1, "|cffffd100" .. mapInfo.name .. "|r")
		end
	end
	if #lines == 0 then
		frame.Back:Hide()
		text:SetText("")
		return
	end
	text:SetText(table.concat(lines, "\n"))
	frame.Back:Show()
end

local function Check(map)
	local mapID = map:GetMapID()
	local u, v = Cursor(map)
	if not (mapID and u) then
		lastMap = nil
		return Show(nil)
	end
	-- Nothing moved: nothing to look up.
	if mapID == lastMap and u == lastU and v == lastV then
		return
	end
	lastMap, lastU, lastV = mapID, u, v
	local under = C_Map.GetMapInfoAtPosition(mapID, u, v)
	if under and under.mapID ~= mapID then
		-- Over a zone on a continent (or a city on a zone map): the map names it, we add our lines.
		return Show(under.mapID, false)
	end
	if Map.Kind(mapID) == 3 then
		-- Over a zone's own map: nobody names it, so our lines start with its name.
		return Show(mapID, true)
	end
	Show(nil)
end

local function Build()
	local map = WorldMapFrame
	if frame or not (map and map.GetCanvasContainer) then
		return
	end
	frame = CreateFrame("Frame", nil, map:GetCanvasContainer())
	frame:SetSize(1, 1)
	frame:SetPoint("TOP", map:GetCanvasContainer(), "TOP", 0, -56)
	frame:SetFrameStrata("HIGH")
	text = frame:CreateFontString(nil, "OVERLAY")
	text:SetPoint("TOP")
	text:SetWidth(460)
	text:SetJustifyH("CENTER")
	text:SetSpacing(2)
	Font()
	frame.Back = frame:CreateTexture(nil, "BACKGROUND")
	frame.Back:SetColorTexture(0, 0, 0, 0.45)
	frame.Back:SetPoint("TOPLEFT", text, "TOPLEFT", -8, 5)
	frame.Back:SetPoint("BOTTOMRIGHT", text, "BOTTOMRIGHT", 8, -5)
	frame.Back:Hide()
	local elapsed = 0
	frame:SetScript("OnUpdate", function(_, sinceLast)
		elapsed = elapsed + sinceLast
		if elapsed < CHECK_EVERY then return end
		elapsed = 0
		Check(map)
	end)
	frame:SetScript("OnHide", function()
		lastMap = nil
		Show(nil)
	end)
	frame:SetShown(ns.db.zoneInfo)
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
	if frame then
		Font()
		shownFor, lastMap = false, nil -- drawn again with the new settings
		frame:SetShown(ns.db.zoneInfo)
	end
end)
