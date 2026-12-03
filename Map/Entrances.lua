-- Dungeon and raid entrances on zone maps (and the continent maps, if wanted): the game's own Dungeon and Raid
-- icons, each with the instances behind it and their levels coloured against yours. Blackrock Mountain is one
-- icon for all five behind it, Dire Maul one for its three wings. Positions are where each instance sends your
-- ghost back to (the game's own), Forever's new instances placed by hand (Data.lua).
local _, ns = ...
local Map = ns.Map

local entrances -- { { continent, x, y, name, members = { INSTANCES row, ... }, raid } }
local onMap = {}

local function Entrances()
	if entrances then
		return entrances
	end
	entrances = {}
	for i, row in ipairs(ns.ENTRANCES) do
		local continent, x, y
		if row[1] == "world" then
			continent, x, y = row[2], row[3], row[4]
		else
			continent, x, y = Map.World(row[2], row[3], row[4])
		end
		entrances[i] = { continent = continent, x = x, y = y, name = row[5], members = {}, raid = true }
	end
	for _, inst in ipairs(ns.INSTANCES) do
		local entrance = entrances[inst[6]]
		table.insert(entrance.members, inst)
		if inst[5] == 0 then
			entrance.raid = false
		end
	end
	for _, entrance in ipairs(entrances) do
		table.sort(entrance.members, Map.LowestFirst)
	end
	return entrances
end

ns.Entrances = Entrances

-- "Name  17-24", or "Molten Core  60 (raid, 40)": a line for an instance.
function ns.InstanceLine(inst)
	local extra = inst[5] == 1 and ("  |cff808080raid, " .. inst[4] .. "|r")
		or (inst[4] ~= 5 and ("  |cff808080" .. inst[4] .. " players|r") or "")
	return inst[1] .. "  " .. Map.LevelText(inst[2], inst[3]) .. extra
end

local function Enter(pin)
	local entrance = pin.entrance
	local members = entrance.members
	local tip = {}
	if entrance.name or #members > 1 then
		for _, inst in ipairs(members) do
			tip[#tip + 1] = ns.InstanceLine(inst)
		end
	else
		local inst = members[1]
		tip[1] = (inst[5] == 1 and "Raid" or "Dungeon") .. ", level " .. Map.LevelText(inst[2], inst[3])
		tip[2] = "|cff999999" .. inst[4] .. " players|r"
	end
	FrogLib.MapPins.Tip(pin, entrance.name or members[1][1], tip)
end

local function PinSetup(pin, point)
	pin.entrance = point.place
	local size = ns.db.pinSize + 4
	pin:SetSize(size, size)
	pin.Icon:SetAtlas(pin.entrance.raid and "Raid" or "Dungeon")
end

local set

ns.OnLogin(function()
	set = FrogLib.MapPins.New({
		level = "PIN_FRAME_LEVEL_DUNGEON_ENTRANCE",
		kinds = { entrance = { Create = Map.PinMaker(Enter), Setup = PinSetup, screen = true } },
		pad = true,
		Draw = function(pins, mapID)
			local kind = Map.Kind(mapID)
			if kind ~= 3 and not (kind == 2 and ns.db.entranceContinent) then
				return
			end
			for _, point in ipairs(Map.PointsFor(onMap, mapID, Entrances())) do
				pins:Add("entrance", point.x, point.y, point)
			end
		end,
	})
	set:Enable(ns.db.entranceShow)
end)

ns.OnRefresh(function()
	if set then
		set:Enable(ns.db.entranceShow)
		set:Refresh()
	end
end)
