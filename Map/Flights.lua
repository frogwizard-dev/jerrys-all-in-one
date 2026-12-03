-- Flight masters on the world map, continent and zone maps: the ones your side can use (neutral ones too),
-- from the game's taxi tables (Data.lua). Hover one and its flight paths are drawn, each to the next flight
-- master along the path the flight takes, with the destinations in its tooltip. Ones this character
-- hasn't found yet are greyed, as learned each time a flight master's map opens (by node, so any language).
local _, ns = ...
local Map = ns.Map

local ATLAS = { "TaxiNode_Alliance", "TaxiNode_Horde", "TaxiNode_Neutral" }
local UNDISCOVERED = "TaxiNode_Undiscovered"
local KNOWN_COLOR = { 1, 0.82, 0, 0.9 }
local UNKNOWN_COLOR = { 0.6, 0.6, 0.6, 0.7 }

local usable   -- [id] = flight master (Data.lua's row) for your side, once the side is known
local paths    -- [id] = { route, ... } every flight path from or to it
local onMap = {} -- [mapID] = { { key = id, place, x, y }, ... }: where they land on that map
local known    -- this character's: [id] = true
local names    -- the game's own names, in your language, as flight masters' maps show them: [id] = name

local function Name(id)
	return names[id] or usable[id][5]
end

local function Known(id)
	-- Until a flight master's map has opened, nothing is known: all are shown as usable.
	return next(known) == nil or known[id] == true
end

-- Your side's, the neutral ones and your class's own (Moonglade's for druids), with their paths. Once your side is
-- known Data.lua's tables are let go; before that only the neutral ones, tried again at the next draw.
local sideUnknown = false
local function Setup()
	local side = Map.Side()
	local _, class = UnitClass("player")
	sideUnknown = side == 0
	usable, paths = {}, {}
	for id, node in pairs(ns.FLIGHT_MASTERS) do
		if (node[4] == 3 or node[4] == side) and (not node[6] or node[6] == class) then
			usable[id] = node
		end
	end
	for _, route in ipairs(ns.FLIGHT_ROUTES) do
		local from, to = route[1], route[2]
		if usable[from] and usable[to] then
			paths[from] = paths[from] or {}
			paths[to] = paths[to] or {}
			table.insert(paths[from], route)
			table.insert(paths[to], route)
		end
	end
	if not sideUnknown then
		ns.FLIGHT_MASTERS, ns.FLIGHT_ROUTES = nil, nil
	end
end

local function Enter(pin)
	local id = pin.id
	local node = usable[id]
	local tip = { Known(id) and "Flight master" or "|cff999999Flight master: not found yet|r" }
	local routeLines = {}
	local routes = paths[id]
	if routes and ns.db.flightRoutes then
		tip[#tip + 1] = " "
		tip[#tip + 1] = "|cffffd100Flies to:|r"
		local seen = {}
		for _, route in ipairs(routes) do
			local other = route[1] == id and route[2] or route[1]
			local reachable = Known(id) and Known(other)
			if not seen[other] then
				seen[other] = true
				tip[#tip + 1] = "  " .. (reachable and Name(other) or ("|cff8c8c8c" .. Name(other) .. "|r"))
			end
			local color = reachable and KNOWN_COLOR or UNKNOWN_COLOR
			routeLines[#routeLines + 1] = { inst = node[1], points = route[3], width = 3,
				r = color[1], g = color[2], b = color[3], a = color[4] }
		end
	end
	FrogLib.MapPins.Tip(pin, Name(id), tip)
	if #routeLines > 0 then
		Map.ShowRoutes(pin, routeLines)
	end
end

local function Where(node)
	return node[1], node[2], node[3]
end

local function PinSetup(pin, point)
	local id = point.key
	pin.id = id
	local size = ns.db.pinSize
	pin:SetSize(size, size)
	pin.Icon:SetAtlas(Known(id) and (ATLAS[usable[id][4]] or ATLAS[3]) or UNDISCOVERED)
end

local set

local function Wanted()
	return ns.db.flightShow and usable ~= nil
end

-- A flight master's map is open: note which flight masters this character has found, and their names.
local function NoteFound()
	if not (C_TaxiMap and C_TaxiMap.GetAllTaxiNodes) then
		return
	end
	-- The flight map's own map (the continent's), as Blizzard's flight map asks: the zone's has only its own.
	local mapID = GetTaxiMapID and GetTaxiMapID() or C_Map.GetBestMapForUnit("player")
	local ok, nodes = pcall(C_TaxiMap.GetAllTaxiNodes, mapID or 0)
	if not (ok and type(nodes) == "table") then
		return
	end
	-- Found: what Classic's taxi window draws, every node whose type isn't "NONE" (an unreachable one, its
	-- "DISTANT", is found but not joined to this one). Without that, the flight map's rule: not Unreachable.
	for _, node in ipairs(nodes) do
		local id = node.nodeID
		if id and usable[id] then
			if node.name then
				names[id] = node.name
			end
			local found
			if TaxiNodeGetType and node.slotIndex then
				found = TaxiNodeGetType(node.slotIndex) ~= "NONE"
			else
				found = node.state ~= Enum.FlightPathState.Unreachable
			end
			if found then
				known[id] = true
			end
		end
	end
end

ns.OnLogin(function()
	local key = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "")
	ns.db.flightKnown = ns.db.flightKnown or {}
	ns.db.flightKnown[key] = ns.db.flightKnown[key] or {}
	known = ns.db.flightKnown[key]
	ns.db.flightNames = ns.db.flightNames or {}
	names = ns.db.flightNames
	Setup()

	set = FrogLib.MapPins.New({
		level = "PIN_FRAME_LEVEL_FLIGHT_POINT",
		kinds = { master = { Create = Map.PinMaker(Enter), Setup = PinSetup, screen = true } },
		pad = true,
		Draw = function(pins, mapID)
			local kind = Map.Kind(mapID)
			if kind ~= 2 and kind ~= 3 then
				return
			end
			if sideUnknown and Map.Side() ~= 0 then
				Setup()
				wipe(onMap)
			end
			-- Where the game draws its own flight masters, ours stay off.
			if C_TaxiMap and C_TaxiMap.ShouldMapShowTaxiNodes then
				local ok, shows = pcall(C_TaxiMap.ShouldMapShowTaxiNodes, mapID)
				if ok and shows then
					return
				end
			end
			for _, point in ipairs(Map.PointsFor(onMap, mapID, usable, Where)) do
				pins:Add("master", point.x, point.y, point)
			end
		end,
	})
	set:Enable(Wanted())

	local events = CreateFrame("Frame")
	events:RegisterEvent("TAXIMAP_OPENED")
	events:SetScript("OnEvent", function()
		NoteFound()
		set:Refresh()
	end)
end)

ns.OnRefresh(function()
	if set then
		set:Enable(Wanted())
		set:Refresh()
	end
end)
