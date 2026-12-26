-- Jerry's All-in-one: saved settings, the page in Blizzard's AddOns list, the refresh hub, and what the
-- parts share (messages, our windows). The gamepad part is Gamepad QoL's, folded in; the map part is new.
local ADDON, ns = ...

-- While Gamepad QoL (the gamepad part's old home) is on, it keeps its job and our Gamepad files return at once, so
-- the two never bind the same buttons. It's an optional dependency in the .toc, so it has loaded by now.
ns.aside = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("GamepadQoL") or false

ns.DEFAULTS = {
	-- Gamepad (Gamepad QoL's settings, the same names so they copy straight across)
	bagButtons = "row",        -- "row" (above the items), "side" (down the left side) or "off" (Blizzard's grid)
	autoCleanUp = false,       -- Clean Up Bags whenever the bags close
	cleanUpHint = true,        -- "L3  Clean Up Bags" in the bag window's bottom bar
	highlightCheapest = true,  -- mark junk to sell or destroy (Cheapest.lua)
	cheapestCount = 5,         -- how many to mark, 1 (the first to go) upwards
	junkQualities = 1,         -- the best quality that counts: 0 greys, 1 whites too, 2 greens too
	junkWhen = "always",       -- "always", or "nearly" (only while the bags are nearly full)
	junkStyle = "faded",       -- the look (ns.JUNK_STYLES in Cheapest.lua)
	autoRepair = true,         -- repair everything when a vendor that can opens (Vendor.lua)
	autoSellGreys = true,      -- sell grey items to vendors as they open
	partyHealth = true,        -- health bar and % on the friendly targeting portraits (PartyHealth.lua)
	-- Controller buttons (Buttons.lua): a stick click, alone or "HELD+STICK"; "none" for not set.
	cleanUpButton = "PADLSTICK",                -- L3, only while the bags are open
	inviteButton = "PADRTRIGGER+PADRSTICK",     -- RT held + R3
	peekMapButton = "PADLTRIGGER+PADRSTICK",    -- LT held + R3, kept held
	trackQuestButton = "PADLSTICK",             -- L3, only while the quest log has the controller
	feedPetButton = "PADRSHOULDER+PADRSTICK",   -- RB held + R3, hunters with a pet only
	journalButton = "PADLSHOULDER+PADRSTICK",   -- LB held + R3: the zone journal (Journal.lua)

	-- Map (Map\*.lua)
	flightShow = true,         -- flight masters on the world map
	flightRoutes = true,       -- hovering one draws where you can fly from it
	transportShow = true,      -- boats, zeppelins and the Deeprun Tram
	transportRoutes = true,    -- hovering a dock draws the way the boat goes
	entranceShow = true,       -- dungeon and raid entrances on zone maps
	entranceContinent = true,  -- ...and on the continent maps
	pinSize = 20,              -- those icons' size on screen
	-- Zone info (Map\Zones.lua): in a box on the world map, in the panel and the journal.
	zoneInfo = true,           -- the box on the map for the zone you hover
	zoneBoxPlace = "BOTTOMLEFT", -- where it sits: one of Zones.lua's ZONE_BOX_PLACES, or "CUSTOM" (zoneBoxSpot)
	zoneLevels = true,         -- its level range, coloured against yours
	zoneSide = true,           -- Alliance, Horde or contested
	zoneDungeons = true,       -- its dungeons and raids with their levels
	zoneFishing = true,        -- the fishing skill it needs
	zoneHerbs = true,          -- the herbs that grow there
	zoneOres = true,           -- the ores there
	zonePools = true,          -- its fishing pools
	zoneTextSize = 13,         -- the box's font size
	panel = true,              -- the current zone panel (Map\Panel.lua)
	panelCombat = true,        -- hide it in combat
	panelPlace = "TOPRIGHT",   -- where it sits: one of Panel.lua's PANEL_PLACES, or "CUSTOM" (panelSpot)
	-- Journal (Journal.lua)
	journalSkillUps = false,   -- herbs and ores: only what can still raise your skill
	journalMyLevel = false,    -- dungeons and zones: none far above your level

	-- Auction house (AuctionPreview.lua)
	auctionPreview = true,     -- Ctrl+click an item to try it on in a window beside the auction house
}

local BUTTON_SETTINGS = { "cleanUpButton", "inviteButton", "peekMapButton", "trackQuestButton", "feedPetButton",
	"journalButton" }

-- Improved Forever has its own uses for these buttons (L3 cleans up there too, R3 is its wheels),
-- so with it installed ours start unset and the player picks.
local function ImprovedForeverInstalled()
	if not (C_AddOns and C_AddOns.GetAddOnEnableState) then
		return false
	end
	local ok, state = pcall(C_AddOns.GetAddOnEnableState, "ImprovedForever", UnitName("player"))
	return ok and type(state) == "number" and state > 0
end

local refreshers, setups = {}, {}

-- Parts register a function to run when settings change or bags need redrawing.
function ns.OnRefresh(Refresh)
	refreshers[#refreshers + 1] = Refresh
end

function ns.Refresh()
	for _, Refresh in ipairs(refreshers) do
		Refresh()
	end
end

-- Parts add one-time setup to run at login, once Blizzard's frames exist.
function ns.OnLogin(Setup)
	setups[#setups + 1] = Setup
end

function ns.IsGamepadUI()
	return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
end

-- A message in the middle of the screen, gold unless a colour is given.
function ns.Say(text, r, g, b)
	UIErrorsFrame:AddMessage(text, r or 1, g or 0.82, b or 0)
end

-- A dark, draggable window of ours with a Close button. It closes as a fight starts, the last moment
-- its controller bindings can be let go.
function ns.Window(name, alpha)
	local frame = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
	frame:SetFrameStrata("DIALOG")
	frame:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 14,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	frame:SetBackdropColor(0.04, 0.04, 0.05, alpha)
	frame:SetBackdropBorderColor(0.8, 0.65, 0.25)
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:Hide()

	local close = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	close:SetSize(80, 22)
	close:SetPoint("BOTTOMRIGHT", -12, 10)
	close:SetText(CLOSE or "Close")
	close:SetScript("OnClick", function() frame:Hide() end)

	frame:RegisterEvent("PLAYER_REGEN_DISABLED")
	frame:SetScript("OnEvent", function() frame:Hide() end)
	return frame
end

-- Gamepad QoL's settings, each load while it's on (its saved variables load only then): while it runs, its
-- settings are the ones in use (our Gamepad page can't change them), so ours follow them until it's turned off.
local function Import(db)
	if not ns.aside or type(GamepadQoLDB) ~= "table" then
		return
	end
	for key, value in pairs(GamepadQoLDB) do
		if ns.DEFAULTS[key] ~= nil and type(value) == type(ns.DEFAULTS[key]) then
			db[key] = value
		end
	end
	db.guideSeen = GamepadQoLDB.guideSeen
	db.importedGamepadQoL = nil -- 0.1.0 test builds kept this
end

local function InitDB()
	if ImprovedForeverInstalled() then
		for _, key in ipairs(BUTTON_SETTINGS) do
			ns.DEFAULTS[key] = "none"
		end
	end
	local fresh = JerrysAllInOneDB == nil -- a new install: no "updated" line
	JerrysAllInOneDB = JerrysAllInOneDB or {}
	local db = JerrysAllInOneDB
	Import(db)
	-- Herbs and ores were one setting until 0.1.5: both start as it was.
	if db.zoneNodes ~= nil then
		db.zoneHerbs, db.zoneOres, db.zoneNodes = db.zoneNodes, db.zoneNodes, nil
	end
	for key, default in pairs(ns.DEFAULTS) do
		if db[key] == nil or type(db[key]) ~= type(default) then
			db[key] = default
		end
	end
	-- Buttons saved in a form this version doesn't use (Gamepad QoL 0.1.0 test builds had "CTRL-PADRSTICK").
	for _, key in ipairs(BUTTON_SETTINGS) do
		if not ns.Buttons.IsValid(db[key]) then
			db[key] = ns.DEFAULTS[key]
		end
	end
	ns.db = db
	FrogLib.News.Add(ADDON, ns.news, db, fresh, "/jerry")
end

-- A page in Blizzard's AddOns list pointing at our window: showing it asks for ours (the controller can't reach a
-- button on it), which opens once Blizzard's has closed, as the two would fight over the controller.
local function RegisterPage()
	if not (Settings and Settings.RegisterCanvasLayoutCategory) then
		return
	end
	local page = CreateFrame("Frame")
	page.name = "Jerry's All-in-one"

	local title = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText("Jerry's All-in-one")

	local text = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
	text:SetWidth(560)
	text:SetJustifyH("LEFT")
	text:SetText("The settings have their own window, made for the controller. Close this window (B) with this "
		.. "page showing and it opens straight away. You can also open it with /jerry"
		.. (ns.aside and "." or ", or with Y in the button guide (/jerry guide)."))

	local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
	button:SetSize(200, 26)
	button:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -16)
	button:SetText("Open settings")

	local note = page:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	note:SetPoint("LEFT", button, "RIGHT", 12, 0)
	note:SetText("")

	local watcher = CreateFrame("Frame")
	watcher:Hide()
	watcher:SetScript("OnUpdate", function(self)
		if SettingsPanel and SettingsPanel:IsShown() then
			if not page:IsVisible() then
				self:Hide()
				note:SetText("")
			end
			return
		end
		self:Hide()
		note:SetText("")
		C_Timer.After(0.2, function() ns.ShowOptions() end)
	end)
	local function Request()
		note:SetText("Opens when you close this window.")
		watcher:Show()
	end
	button:SetScript("OnClick", Request)
	-- Shown from inside Blizzard's window: the work waits a frame, so none of it runs as part of Blizzard's code.
	page:SetScript("OnShow", function() C_Timer.After(0, Request) end)

	Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(page, page.name))
end

local function Slash(text)
	text = (text or ""):lower()
	if text:match("guide") and ns.ShowGuide then
		ns.ShowGuide()
	elseif text:match("journal") then
		ns.ShowJournal()
	else
		ns.ShowOptions()
	end
end

SLASH_JERRYSALLINONE1 = "/jerry"
SLASH_JERRYSALLINONE2 = "/aio"
if not ns.aside then
	SLASH_JERRYSALLINONE3 = "/gqol" -- Gamepad QoL's, for those who know it
end
SlashCmdList.JERRYSALLINONE = Slash

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, addonName)
	if event == "ADDON_LOADED" and addonName == ADDON then
		InitDB()
		RegisterPage()
	elseif event == "PLAYER_LOGIN" then
		self:UnregisterAllEvents()
		-- Each part on its own (as EllesmereUI sets up its parts): one that errors doesn't stop the rest.
		local report = geterrorhandler()
		for _, Setup in ipairs(setups) do
			xpcall(Setup, report)
		end
		if ns.aside then
			-- Told once a session, a little after login (FrogLib's Say holds it until a fight ends: chat
			-- written in combat is tainted).
			C_Timer.After(8, function()
				FrogLib.Util.Say("|cffffd100Jerry's All-in-one:|r Gamepad QoL is part of this addon now, and its "
					.. "settings are copied across each time both are on. Turn Gamepad QoL off in the AddOns list "
					.. "and reload: until then it keeps its own buttons and ours wait.")
			end)
		end
	end
end)
