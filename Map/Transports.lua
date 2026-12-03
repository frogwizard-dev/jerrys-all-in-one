-- Boats, zeppelins and the Deeprun Tram on the world map: an icon at each dock, saying where it goes. Hover a dock
-- and the way the boat or zeppelin goes is drawn, from the game's own transport paths (Data.lua), across to the
-- other continent on the world map. Drawn through FrogLib.MapPins like the flight masters.
local _, ns = ...
local Map = ns.Map

local LOOKS = {
	boat = { atlas = "FlightMasterFerry", noun = "Boat", color = { 0.45, 0.8, 1, 0.9 } },
	zeppelin = { texture = "Interface\\Icons\\inv_zeppelinmount", noun = "Zeppelin", color = { 1, 0.55, 0.2, 0.9 } },
	tram = { atlas = "poi-door-down", noun = "Deeprun Tram", color = { 0.8, 0.8, 0.8, 0.9 } },
}

local docks    -- { { continent, x, y, kind, departures = { TRANSPORTS row, ... } } }
local onMap = {} -- [mapID] = { { key, place = dock, x, y }, ... }

-- One dock per town and kind: every boat leaving Auberdine (three piers) is listed on one icon, at the average of
-- their piers, so the icons don't crowd each other.
local function Docks()
	if docks then
		return docks
	end
	docks = {}
	local at = {}
	for _, row in ipairs(ns.TRANSPORTS) do
		local key = row[1] .. ":" .. row[2] .. ":" .. row[5]
		local dock = at[key]
		if not dock then
			dock = { continent = row[2], x = row[3], y = row[4], kind = row[1], name = row[5], departures = {} }
			at[key] = dock
			docks[#docks + 1] = dock
		end
		table.insert(dock.departures, row)
		local count = #dock.departures
		dock.x, dock.y = dock.x + (row[3] - dock.x) / count, dock.y + (row[4] - dock.y) / count
	end
	return docks
end

-- A crossing's lines for FrogLib.Lines, added to `routeLines`: its points, and each point's continent. A teleport
-- in the path (continent -1: Grom'gol's zeppelin to Undercity) ends one line and starts the next.
local function AddLines(routeLines, row, color)
	local path = row[7]
	if not path then
		return
	end
	local points, insts
	for i = 1, #path - 2, 3 do
		if path[i] == -1 then
			points = nil
		else
			if not points then
				points, insts = {}, {}
				routeLines[#routeLines + 1] = { insts = insts, points = points, width = 3,
					r = color[1], g = color[2], b = color[3], a = color[4] }
			end
			insts[#insts + 1] = path[i]
			points[#points + 1] = path[i + 1]
			points[#points + 1] = path[i + 2]
		end
	end
end

local function Enter(pin)
	local dock = pin.dock
	local tip, routeLines = {}, {}
	for _, row in ipairs(dock.departures) do
		local look = LOOKS[row[1]] or LOOKS.boat
		tip[#tip + 1] = look.noun .. " to " .. row[6]
		if ns.db.transportRoutes then
			AddLines(routeLines, row, look.color)
		end
	end
	FrogLib.MapPins.Tip(pin, dock.name, tip)
	if #routeLines > 0 then
		Map.ShowRoutes(pin, routeLines)
	end
end

local MakePin = Map.PinMaker(Enter)
local function Create(parent)
	local pin = MakePin(parent)
	-- The zeppelin's icon is an item's square one: rounded off to sit with the map's own round icons.
	pin.Mask = pin:CreateMaskTexture()
	pin.Mask:SetAllPoints()
	pin.Mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE",
		"CLAMPTOBLACKADDITIVE")
	return pin
end

local function PinSetup(pin, point)
	pin.dock = point.place
	local look = LOOKS[pin.dock.kind] or LOOKS.boat
	local size = ns.db.pinSize
	pin:SetSize(size, size)
	local masked = look.texture ~= nil
	if masked ~= pin.masked then
		if masked then pin.Icon:AddMaskTexture(pin.Mask) else pin.Icon:RemoveMaskTexture(pin.Mask) end
		pin.masked = masked
	end
	if look.texture then
		pin.Icon:SetTexture(look.texture)
		pin.Icon:SetTexCoord(0, 1, 0, 1) -- a pin that showed an atlas keeps its corner of the atlas otherwise
	else
		pin.Icon:SetAtlas(look.atlas)
	end
end

local set

ns.OnLogin(function()
	set = FrogLib.MapPins.New({
		level = "PIN_FRAME_LEVEL_FLIGHT_POINT",
		kinds = { dock = { Create = Create, Setup = PinSetup, screen = true } },
		pad = true,
		Draw = function(pins, mapID)
			local kind = Map.Kind(mapID)
			if kind ~= 1 and kind ~= 2 and kind ~= 3 then
				return
			end
			for _, point in ipairs(Map.PointsFor(onMap, mapID, Docks())) do
				pins:Add("dock", point.x, point.y, point)
			end
		end,
	})
	set:Enable(ns.db.transportShow)
end)

ns.OnRefresh(function()
	if set then
		set:Enable(ns.db.transportShow)
		set:Refresh()
	end
end)
