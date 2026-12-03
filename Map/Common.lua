-- What the map parts share: where a world position falls on the map shown, the player's side, level and
-- gathering skills, difficulty colours, the route lines drawn while a pin is hovered, and the pin frames.
-- Nothing of Blizzard's map is driven from here: positions come from C_Map, lines from FrogLib.Lines (its
-- own frames on the canvas, told about the map through a data provider of its own).
local _, ns = ...

local Map = {}
ns.Map = Map

local spot -- one vector for every lookup (the game only reads it)

-- Where a world position (continent, x, y) falls on `mapID`, 0-1 each way, or nil when it's not on that map.
function Map.Pos(continent, x, y, mapID)
	spot = spot or CreateVector2D(0, 0)
	spot:SetXY(x, y)
	local ok, _, position = pcall(C_Map.GetMapPosFromWorldPos, continent, spot, mapID)
	if not (ok and position) then
		return nil
	end
	local u, v = position:GetXY()
	if u >= 0 and u <= 1 and v >= 0 and v <= 1 then
		return u, v
	end
end

local function Fields(place)
	return place.continent, place.x, place.y
end

-- Where each of `places` lands on `mapID`, as { key (in `places`), place, x, y }: worked out once per map into
-- `cache`, as that never changes. Where(place) gives its continent, x and y (else its fields of those names).
function Map.PointsFor(cache, mapID, places, Where)
	local points = cache[mapID]
	if not points then
		points = {}
		Where = Where or Fields
		for key, place in pairs(places) do
			local continent, x, y = Where(place)
			local u, v
			if continent then
				u, v = Map.Pos(continent, x, y, mapID)
			end
			if u then
				points[#points + 1] = { key = key, place = place, x = u, y = v }
			end
		end
		cache[mapID] = points
	end
	return points
end

-- A zone map position (UiMap ID, x, y 0-1) as a world one: continent, x, y.
function Map.World(mapID, u, v)
	if not (C_Map.GetWorldPosFromMapPos and CreateVector2D) then
		return nil
	end
	local ok, continent, position = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(u, v))
	if ok and continent and position then
		local x, y = position:GetXY()
		return continent, x, y
	end
end

-- The map's kind: 1 world, 2 continent, 3 zone (Enum.UIMapType), or nil.
local kinds = {}
function Map.Kind(mapID)
	local kind = kinds[mapID]
	if kind == nil then
		local mapInfo = C_Map.GetMapInfo(mapID)
		kind = mapInfo and mapInfo.mapType or false
		kinds[mapID] = kind
	end
	return kind or nil
end

-- 1 Alliance, 2 Horde, 0 neither yet.
function Map.Side()
	local group = UnitFactionGroup("player")
	return group == "Alliance" and 1 or group == "Horde" and 2 or 0
end

local SIDE_NAMES = { [0] = "Contested", "Alliance", "Horde" }
local SIDE_COLORS = { [0] = "|cffffd100", "|cff4f9bff", "|cffff4d4d" }
function Map.SideText(side)
	return SIDE_COLORS[side] .. SIDE_NAMES[side] .. "|r"
end

-- A level range coloured against yours, the way the game's own map does it: the lowest level while you're
-- under it, yellow while you're in it, the highest less two once you're past it.
function Map.LevelText(low, high)
	local text = low == high and tostring(high) or (low .. "-" .. high)
	if not GetQuestDifficultyColor then
		return text
	end
	local level = UnitLevel("player") or 1
	local color
	if level < low then
		color = GetQuestDifficultyColor(low)
	elseif level > high then
		color = GetQuestDifficultyColor(high - 2)
	else
		color = QuestDifficultyColors and QuestDifficultyColors.difficult or GetQuestDifficultyColor(level)
	end
	if not color then
		return text
	end
	return string.format("|cff%02x%02x%02x%s|r", color.r * 255, color.g * 255, color.b * 255, text)
end

-- For table.sort: instances (INSTANCES rows) lowest level first, then by name.
function Map.LowestFirst(first, second)
	if first[2] ~= second[2] then return first[2] < second[2] end
	return first[1] < second[1]
end

-- Your skill in a profession (skill line 182 Herbalism, 186 Mining, 356 Fishing), or nil without it.
-- Read once per change of your skills (SKILL_LINES_CHANGED), then kept.
local skills -- [skill line] = rank
local skillsLoaded = false -- the game has said once that skills changed: an empty answer is a real one from then on
local skillWatch = CreateFrame("Frame")
skillWatch:RegisterEvent("SKILL_LINES_CHANGED")
skillWatch:SetScript("OnEvent", function()
	skills, skillsLoaded = nil, true
end)

function Map.Skill(line)
	if skills then
		return skills[line]
	end
	local found = {}
	if GetProfessions and GetProfessionInfo then
		local slots = { GetProfessions() }
		for i = 1, 6 do
			if slots[i] then
				local _, _, rank, _, _, _, skillLine = GetProfessionInfo(slots[i])
				if skillLine then
					found[skillLine] = rank
				end
			end
		end
	end
	-- Nothing read early in a login: asked again next time.
	if skillsLoaded or next(found) then
		skills = found
	end
	return found[line]
end

-- A fishing pool's colour: red while your fishing is under what its easiest zone needs, else white (pools
-- need no skill of their own, so they never go grey).
function Map.PoolColor(skill, need)
	return skill and skill < need and "|cffff2020" or "|cffffffff"
end

Map.HERBALISM, Map.MINING, Map.FISHING = 182, 186, 356

-- How a gathering skill stands against what a node needs: red (can't yet), orange, yellow, green (still
-- raises your skill), grey (no more skill from it). Unknown skill: plain white.
function Map.SkillColor(skill, need)
	if not skill then
		return "|cffffffff"
	end
	if skill < need then
		return "|cffff2020"
	elseif skill < need + 25 then
		return "|cffff8040"
	elseif skill < need + 50 then
		return "|cffffff00"
	elseif skill < need + 100 then
		return "|cff40c040"
	end
	return "|cff808080"
end

-- Whether a node still raises your skill (you can gather it and it isn't grey).
function Map.SkillUp(skill, need)
	return skill ~= nil and skill >= need and skill < need + 100
end

------------------------------------------------------------------------------
-- Route lines while a pin is hovered (one layer, for flights and boats alike)
------------------------------------------------------------------------------

local routes -- FrogLib.Lines layer, made the first time one is drawn
local routesOwner

-- The lines a hovered pin draws; another pin's leaving doesn't take them away.
function Map.ShowRoutes(pin, lines)
	routes = routes or FrogLib.Lines.New("JerrysAllInOneRoutes", { minimap = false })
	routesOwner = pin
	routes:Set(lines)
end

function Map.HideRoutes(pin)
	if routes and routesOwner == pin then
		routesOwner = nil
		routes:Set(nil)
	end
end

------------------------------------------------------------------------------
-- Boxes (the zone panel, the map's zone info box): ours, on UIParent, dragged with the mouse
------------------------------------------------------------------------------

-- A dark box with a title and lines. Dragged, it's anchored by the screen corner it was left nearest (so it grows
-- away from that corner) and Moved(spot) gets that place: { point, x, y } on UIParent.
function Map.Box(name, Moved)
	local box = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
	box:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 12,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	box:SetBackdropColor(0.04, 0.04, 0.05, 0.8)
	box:SetBackdropBorderColor(0.5, 0.42, 0.2, 0.8)
	box:SetClampedToScreen(true)
	box:SetMovable(true)
	box:SetDontSavePosition(true) -- our settings place it, not the client's layout cache
	box:EnableMouse(true)
	box:RegisterForDrag("LeftButton")
	box:SetScript("OnDragStart", box.StartMoving)
	box:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local left, bottom, width, height = self:GetRect()
		local screenWidth, screenHeight = UIParent:GetSize()
		local top = bottom + height / 2 > screenHeight / 2
		local right = left + width / 2 > screenWidth / 2
		local x = right and left + width - screenWidth or left
		local y = top and bottom + height - screenHeight or bottom
		local spot = { (top and "TOP" or "BOTTOM") .. (right and "RIGHT" or "LEFT"), math.floor(x + 0.5),
			math.floor(y + 0.5) }
		self:ClearAllPoints()
		self:SetPoint(spot[1], UIParent, spot[1], spot[2], spot[3])
		Moved(spot)
	end)
	box.title = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	box.title:SetPoint("TOPLEFT", 10, -8)
	box.title:SetPoint("TOPRIGHT", -10, -8)
	box.title:SetJustifyH("LEFT")
	box.text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	box.text:SetPoint("TOPLEFT", box.title, "BOTTOMLEFT", 0, -4)
	box.text:SetPoint("TOPRIGHT", box.title, "BOTTOMRIGHT", 0, -4)
	box.text:SetJustifyH("LEFT")
	box.text:SetSpacing(2)
	return box
end

-- The box shows `title` and `lines`, its height fitted to them. Only while it's shown: a hidden frame's strings
-- measure wrong (EllesmereUI found it).
function Map.FillBox(box, title, lines)
	box.title:SetText(title or "")
	box.text:SetText(table.concat(lines, "\n"))
	box:SetHeight(box.title:GetStringHeight() + box.text:GetStringHeight() + 20)
end

-- Puts the box where the player chose: one of `places` ({ setting, label, point, x, y, Anchor, anchorPoint }: Anchor
-- gives the frame it's placed on, else UIParent), or "CUSTOM", where it was dragged (`spot`). Else the first place.
function Map.PlaceBox(box, places, chosen, spot)
	box:ClearAllPoints()
	if chosen == "CUSTOM" and type(spot) == "table" then
		box:SetPoint(spot[1], UIParent, spot[1], spot[2], spot[3])
		return
	end
	local place = places[1]
	for _, each in ipairs(places) do
		if each[1] == chosen then place = each end
	end
	local anchor = place[6] and place[6]()
	box:SetPoint(place[3], anchor or UIParent, anchor and place[7] or place[3], place[4], place[5])
end

------------------------------------------------------------------------------
-- Pins
------------------------------------------------------------------------------

-- A pin frame of ours: an icon, mouse motion only (clicks go on to the map), Enter(pin) on hover by the mouse or the
-- soft cursor, both through MapPins' watcher (pad = true), so of pins that overlap the nearest middle wins. The
-- tooltip is MapPins' own, never GameTooltip (the soft cursor's pins use that).
function Map.PinMaker(Enter)
	local function Leave(pin)
		Map.HideRoutes(pin)
		FrogLib.MapPins.HideTip(pin)
	end
	return function(parent)
		local pin = CreateFrame("Frame", nil, parent)
		pin.Icon = pin:CreateTexture(nil, "ARTWORK")
		pin.Icon:SetAllPoints()
		pin:SetMouseMotionEnabled(true)
		pin:SetScript("OnEnter", Enter)
		pin:SetScript("OnLeave", Leave)
		return pin
	end
end
