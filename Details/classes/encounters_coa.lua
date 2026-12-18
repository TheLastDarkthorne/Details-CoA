--Conquest of Azeroth: boss encounters without ENCOUNTER_START and ENCOUNTER_END.
--
--Details names a segment after a boss when the client fires ENCOUNTER_START and ENCOUNTER_END. The
--CoA client has both events, but only fires them when the server sends a packet that the CoA server
--doesn't have, so every dungeon and raid segment ended up as "Trash Cleanup". This file works out
--the encounter from the combat log and calls the same two handlers:
--  * start: a listed boss deals damage to the group, or takes damage from it;
--  * kill: the creature the server gives credit for dies, or the credit spell is cast;
--  * wipe: the group leaves combat and neither of those happened.
--
--If the real events ever arrive, this file stops and leaves the work to them.

local Details = _G.Details
local addonName, Details222 = ...

local bitBand = bit.band
local strsub = string.sub
local select = select
local tonumber = tonumber
local pairs = pairs
local ipairs = ipairs
local wipe = table.wipe
local GetTime = _G.GetTime
local GetInstanceInfo = _G.GetInstanceInfo
local UnitExists = _G.UnitExists
local UnitIsDeadOrGhost = _G.UnitIsDeadOrGhost
local C_Timer = _G.C_Timer

local AFFILIATION_GROUP = 0x00000007
local REACTION_FRIENDLY = 0x00000010

--the killing blow can be logged right after the death, so wait before closing the segment
local KILL_DELAY = 0.5
--ignore what is left of a boss that just died, such as adds which belong to the same encounter
local KILLED_IGNORE_TIME = 30
--a second boss takes over only when the first one has been out of the fight for this long
local BOSS_TIMEOUT = 30
--events from a unit that just died are leftovers, after this time it is alive again
local DEATH_GRACE = 3
--the parser accepts a combat as a boss fight only this long after the encounter started
local START_WINDOW = 3

--encounters where the credited creature isn't the only one that starts or ends the fight
--  credit: creature id or spell id in Details222.CoAEncounterData
--  npcs: other creatures which belong to the encounter
--  kills: how many of the creatures must die, instead of only the credited one. ALL means every one
--    that was seen, checked when the combat ends
--  yields: the boss gives up instead of dying, so it's a kill if the group is alive when combat ends
local ALL = 1000
local groupEncounters = {
	--Zul'Gurub
	{credit = 15082, npcs = {15083, 15084, 15085}, kills = 1}, --The Edge of Madness
	{credit = 14509, npcs = {11347, 11348}}, --High Priest Thekal
	--Molten Core
	{credit = 12018, npcs = {11663, 11664}, yields = true}, --Majordomo Executus
	--Blackwing Lair
	{credit = 12435, npcs = {12557}}, --Razorgore the Untamed
	{credit = 11583, npcs = {10162}}, --Nefarian
	--Temple of Ahn'Qiraj
	{credit = 15275, npcs = {15276}, kills = 1}, --Twin Emperors
	{credit = 15544, npcs = {15511, 15543}, kills = 3}, --Silithid Royalty
	{credit = 15727, npcs = {15589}}, --C'Thun
	--Blackrock Depths
	{credit = 9039, npcs = {9034, 9035, 9036, 9037, 9038, 9040}, kills = 7}, --The Seven
	--Karazhan
	{credit = 16152, npcs = {16151}}, --Attumen the Huntsman
	{credit = 16812, npcs = {17521}, kills = 1}, --Opera Event: The Big Bad Wolf
	{credit = 16812, npcs = {17533, 17534}, kills = ALL}, --Opera Event: Romulo and Julianne
	{credit = 16812, npcs = {17535, 17543, 17546, 17547, 17548, 18168}, last = 18168}, --Opera Event: Wizard of Oz
	--Gruul's Lair
	{credit = 18831, npcs = {18832, 18834, 18835, 18836}, kills = 5}, --High King Maulgar
	--Serpentshrine Cavern
	{credit = 21214, npcs = {21964, 21965, 21966}, kills = 4}, --Fathom-Lord Karathress
	--The Eye
	{credit = 19622, npcs = {20060, 20062, 20063, 20064}}, --Kael'thas Sunstrider
	--Black Temple
	{credit = 23420, npcs = {23418, 23419}}, --Reliquary of Souls
	{credit = 23426, npcs = {22949, 22950, 22951, 22952}, kills = 4}, --The Illidari Council
	--Sunwell Plateau
	{credit = 24892, npcs = {24850}}, --Kalecgos
	{credit = 25165, npcs = {25166}, kills = 2}, --Eredar Twins
	{credit = 25840, npcs = {25741}}, --M'uru
	--Naxxramas
	{credit = 15928, npcs = {15929, 15930}}, --Thaddius
	{credit = 59450, npcs = {16063, 16064, 16065, 30549}, kills = 4}, --The Four Horsemen
	--Ulduar
	{credit = 33432, npcs = {33350, 33651, 33670}}, --Mimiron
	{credit = 33288, npcs = {33134, 33136}}, --Yogg-Saron
	{credit = 65195, npcs = {32857, 32867, 32927}, kills = 3}, --The Iron Council
	{credit = 64899, npcs = {32845}, yields = true}, --Hodir
	{credit = 64985, npcs = {32865}, yields = true}, --Thorim
	{credit = 65074, npcs = {32906}, yields = true}, --Freya
	{credit = 65184, npcs = {32871}, yields = true}, --Algalon the Observer
	--Trial of the Crusader
	{credit = 34797, npcs = {34796, 34799, 35144}}, --Northrend Beasts
	{credit = 34496, npcs = {34497}, kills = 1}, --Val'kyr Twins
	{credit = 68184, kills = ALL, npcs = { --Faction Champions
		34441, 34444, 34445, 34447, 34448, 34449, 34450, 34451, 34453, 34454, 34455, 34456, 34458, 34459,
		34460, 34461, 34463, 34465, 34466, 34467, 34468, 34469, 34470, 34471, 34472, 34473, 34474, 34475,
	}},
	--Icecrown Citadel
	{credit = 37970, npcs = {37972, 37973}, kills = 1}, --Blood Council
	{credit = 72959, yields = true, npcs = { --Icecrown Gunship Battle
		36950, 36957, 36960, 36961, 36968, 36969, 36978, 36982, 37116, 37117,
	}},
	{credit = 72706, npcs = {36791, 37863, 37868, 37886, 37934}, yields = true}, --Valithria Dreamwalker
	--The Ruby Sanctum
	{credit = 39863, npcs = {40142}, kills = 1}, --Halion
	--Utgarde Keep and Utgarde Pinnacle
	{credit = 24201, npcs = {24200}, kills = 2}, --Skarvald & Dalronn
	{credit = 26687, npcs = {26683, 26684, 26685, 26686}}, --Gortok Palehoof
	{credit = 26693, npcs = {26893}}, --Skadi the Ruthless
	--The Nexus, the commander depends on the faction of the group
	{credit = 26796, npcs = {26798}, kills = 1}, --Frozen Commander
	--Culling of Stratholme
	{credit = 58630, npcs = {26533}, yields = true}, --Mal'ganis
	--Drak'Tharon Keep
	{credit = 61863, npcs = {26632}, kills = 1}, --The Prophet Tharon'ja
	--Halls of Stone
	{credit = 59046, npcs = {27983, 27984, 27985}, yields = true}, --Tribunal of Ages
	--Trial of the Champion
	{credit = 68572, yields = true, npcs = { --Grand Champions
		34657, 34701, 34702, 34703, 34705, 35569, 35570, 35571, 35572, 35617,
	}},
	{credit = 68574, npcs = {34928, 35119}, yields = true}, --Argent Champion
	{credit = 68663, npcs = {35451}, kills = 1}, --The Black Knight
	--Pit of Saron
	{credit = 36476, npcs = {36477}}, --Krick
	{credit = 36658, npcs = {36661}}, --Scourgelord Tyrannus
}

--the prisoners of the Violet Hold are picked at random, the server only lists two of them
local violetHoldPrisoners = {
	[29266] = "Xevozz",
	[29312] = "Lavanthor",
	[29313] = "Ichoron",
	[29314] = "Zuramat the Obliterator",
	[29315] = "Erekem",
	[29316] = "Moragg",
}

---@class coa_encounter : table
---@field name string
---@field ids number[] encounter id for each difficulty
---@field last number? npc id whose death is a kill
---@field kills number? how many different units must die for a kill
---@field yields boolean?

---@class coa_active_encounter : table
---@field encounter coa_encounter
---@field id number
---@field difficulty number
---@field size number
---@field lastSeen number

local CoAEncounters = {
	---npc id -> encounter
	---@type table<number, coa_encounter>
	ByCreature = {},
	---spell id -> encounter
	---@type table<number, coa_encounter>
	BySpell = {},
	---map id -> boss name -> encounter, for bosses the server gives no credit for
	---@type table<number, table<string, coa_encounter>>
	ByName = {},
	---the encounter in progress
	---@type coa_active_encounter?
	Active = nil,
	---units of the active encounter: true while alive, GetTime() of their death after it
	---@type table<guid, boolean|number>
	Units = {},
	bKilled = false,
	bNativeEvents = false,
	---frames which expect ENCOUNTER_START and ENCOUNTER_END from the client
	---@type frame[]
	Listeners = {},
}
Details222.CoAEncounters = CoAEncounters

---guid -> encounter the unit belongs to, or false
---@type table<guid, coa_encounter|boolean>
local guidCache = {}
local lastKilled, lastKilledAt

do
	local data = Details222.CoAEncounterData

	local newEncounter = function(row)
		return {name = row[1], ids = {row[2], row[3], row[4], row[5]}}
	end

	for npcId, row in pairs(data.Creatures) do
		local encounter = newEncounter(row)
		encounter.last = npcId
		CoAEncounters.ByCreature[npcId] = encounter
	end

	for spellId, row in pairs(data.Spells) do
		CoAEncounters.BySpell[spellId] = newEncounter(row)
	end

	for mapId, rows in pairs(data.Names) do
		CoAEncounters.ByName[mapId] = {}
		for _, row in ipairs(rows) do
			local encounter = newEncounter(row)
			encounter.kills = 1
			CoAEncounters.ByName[mapId][encounter.name] = encounter
		end
	end

	for _, group in ipairs(groupEncounters) do
		local encounter = CoAEncounters.BySpell[group.credit]
		if (not encounter) then
			local row = data.Creatures[group.credit]
			encounter = newEncounter(row)
			if (not group.kills) then
				encounter.last = group.last or group.credit
			end
			CoAEncounters.ByCreature[group.credit] = encounter
		end
		encounter.kills = group.kills
		encounter.yields = group.yields
		for _, npcId in ipairs(group.npcs) do
			CoAEncounters.ByCreature[npcId] = encounter
		end
	end

	for npcId, name in pairs(violetHoldPrisoners) do
		local encounter = newEncounter(data.Creatures[29315])
		encounter.name = name
		encounter.last = npcId
		CoAEncounters.ByCreature[npcId] = encounter
	end
end

---get the npc id of a creature from a 3.3.5 guid (0xF130 + 6 hex digits of npc id + 6 of spawn id)
---@param guid guid
---@return number? npcId nil for players, pets and anything else that isn't a creature or a vehicle
function Details222.GetNpcIdFromHexGuid(guid)
	local guidType = strsub(guid, 1, 5)
	if (guidType == "0xF13" or guidType == "0xF15") then
		return tonumber(strsub(guid, 7, 12), 16)
	end
end

---get the encounter a unit belongs to
---@param guid guid?
---@param unitName string?
---@return coa_encounter|boolean?
local getUnitEncounter = function(guid, unitName)
	if (not guid) then
		return
	end

	local encounter = guidCache[guid]
	if (encounter == nil) then
		encounter = false
		local npcId = Details222.GetNpcIdFromHexGuid(guid)
		if (npcId) then
			local mapId = select(8, GetInstanceInfo())
			local names = CoAEncounters.ByName[mapId or 0]
			encounter = CoAEncounters.ByCreature[npcId] or (names and names[unitName]) or false
		end
		guidCache[guid] = encounter
	end
	return encounter
end

local isGroupAlive = function()
	if (not UnitIsDeadOrGhost("player")) then
		return true
	end
	for _, unitType in ipairs({"party", "raid"}) do
		for i = 1, unitType == "raid" and 40 or 4 do
			local unitId = unitType .. i
			if (UnitExists(unitId) and not UnitIsDeadOrGhost(unitId)) then
				return true
			end
		end
	end
	return false
end

---@return number amountDead
---@return number amountAlive
local countUnits = function()
	local amountDead, amountAlive = 0, 0
	for _, state in pairs(CoAEncounters.Units) do
		if (state == true) then
			amountAlive = amountAlive + 1
		else
			amountDead = amountDead + 1
		end
	end
	return amountDead, amountAlive
end

local notifyListeners = function(event, ...)
	for _, frame in ipairs(CoAEncounters.Listeners) do
		local onEvent = frame:GetScript("OnEvent")
		if (onEvent) then
			onEvent(frame, event, ...)
		end
	end
end

---add a frame which has ENCOUNTER_START and ENCOUNTER_END registered, its OnEvent script is called
---for the encounters found by this file too
---@param frame frame
function Details:RegisterEncounterListener(frame)
	CoAEncounters.Listeners[#CoAEncounters.Listeners + 1] = frame
end

local clearActive = function()
	CoAEncounters.Active = nil
	CoAEncounters.bKilled = false
	wipe(CoAEncounters.Units)
end

function CoAEncounters.Reset()
	clearActive()
	wipe(guidCache)
	lastKilled = nil
end

---get the encounter in progress, forget it if something else cleared the encounter table of Details
---@return coa_active_encounter?
local getActive = function()
	local active = CoAEncounters.Active
	if (active) then
		if (Details.encounter_table.id == active.id and Details.encounter_table.start) then
			return active
		end
		clearActive()
	end
end

local startEncounter = function(encounter)
	local _, _, difficulty, _, maxPlayers = GetInstanceInfo()
	difficulty = difficulty or 1
	maxPlayers = maxPlayers or 0

	local id = encounter.ids[difficulty]
	if (not id or id == 0) then
		--the boss is here, so use the id of a difficulty that has one
		for i = 1, #encounter.ids do
			if (encounter.ids[i] ~= 0) then
				id = encounter.ids[i]
				break
			end
		end
	end

	--the handlers ignore encounters too close to the last one, that is to drop duplicated client events
	Details.latest_ENCOUNTER_END = 0
	Details.parser_functions:ENCOUNTER_START(id, encounter.name, difficulty, maxPlayers)

	clearActive()
	CoAEncounters.Active = {
		encounter = encounter,
		id = id,
		difficulty = difficulty,
		size = maxPlayers,
		lastSeen = GetTime(),
	}

	notifyListeners("ENCOUNTER_START", id, encounter.name, difficulty, maxPlayers)
end

---finish the encounter in progress and its segment
---@return boolean bClosed true if the segment was closed, false if there is nothing to close
function CoAEncounters.Close()
	local active = getActive()
	if (not active) then
		return false
	end

	local encounter = active.encounter
	local bKilled = CoAEncounters.bKilled
	if (not bKilled) then
		if (encounter.yields) then
			bKilled = isGroupAlive()
		elseif (encounter.kills) then
			local amountDead, amountAlive = countUnits()
			bKilled = amountDead > 0 and amountAlive == 0
		end
	end
	local status = bKilled and 1 or 0

	if (bKilled) then
		lastKilled, lastKilledAt = encounter, GetTime()
	end
	clearActive()

	if (Details.in_combat) then
		Details.latest_ENCOUNTER_END = 0
		Details.parser_functions:ENCOUNTER_END(active.id, encounter.name, active.difficulty, active.size, status)
	else
		--the segment is already closed, ENCOUNTER_END would change the previous one
		Details:Destroy(Details.encounter_table)
	end

	notifyListeners("ENCOUNTER_END", active.id, encounter.name, active.difficulty, active.size, status)
	return true
end

---close the current segment because the group left combat, as an encounter if there is one
function CoAEncounters.LeaveCombat()
	if (not CoAEncounters.Close()) then
		Details:SairDoCombate()
	end
end

---same as LeaveCombat for players without a group: they leave combat at the same time as the boss
---dies, so give the death a moment to show in the combat log
function CoAEncounters.LeaveCombatSolo()
	if (getActive()) then
		C_Timer.After(KILL_DELAY, CoAEncounters.LeaveCombat)
	else
		Details:SairDoCombate()
	end
end

local setKilled = function()
	if (CoAEncounters.bKilled) then
		return
	end
	CoAEncounters.bKilled = true

	local active = CoAEncounters.Active
	C_Timer.After(KILL_DELAY, function()
		if (CoAEncounters.Active == active) then
			CoAEncounters.Close()
		end
	end)
end

local onDamage = function(token, sourceGUID, sourceName, sourceFlags, targetGUID, targetName, targetFlags)
	local guid, flags, otherFlags = targetGUID, targetFlags, sourceFlags
	local encounter = getUnitEncounter(targetGUID, targetName)
	if (not encounter) then
		encounter = getUnitEncounter(sourceGUID, sourceName)
		if (not encounter) then
			return
		end
		guid, flags, otherFlags = sourceGUID, sourceFlags, targetFlags
	end

	--the fight must be between the group and a boss that isn't on its side
	if (bitBand(otherFlags or 0, AFFILIATION_GROUP) == 0) then
		return
	elseif (bitBand(flags or 0, AFFILIATION_GROUP) ~= 0 or bitBand(flags or 0, REACTION_FRIENDLY) ~= 0) then
		return
	end

	local now = GetTime()
	local active = getActive()

	if (active) then
		if (active.encounter == encounter) then
			if (not Details.in_combat and token ~= "SPELL_PERIODIC_DAMAGE" and now - Details.encounter_table.start > START_WINDOW) then
				--the parser didn't start a combat for it, the pull is only now
				startEncounter(encounter)
			end
			local state = CoAEncounters.Units[guid]
			if (state ~= true and state and now - state < DEATH_GRACE) then
				return
			end
			CoAEncounters.Units[guid] = true
			CoAEncounters.Active.lastSeen = now
			return
		end

		if (not CoAEncounters.bKilled and now - active.lastSeen < BOSS_TIMEOUT) then
			return --two bosses at once, stay with the first one
		end
		CoAEncounters.Close()
	end

	if (token == "SPELL_PERIODIC_DAMAGE") then
		return --can't start a combat, same as in the parser
	elseif (encounter == lastKilled and now - lastKilledAt < KILLED_IGNORE_TIME) then
		return
	end

	startEncounter(encounter)
	CoAEncounters.Units[guid] = true
end

local onDeath = function(token, sourceGUID, sourceName, sourceFlags, targetGUID, targetName)
	local active = getActive()
	if (not active) then
		return
	end

	local encounter = getUnitEncounter(targetGUID, targetName)
	if (encounter ~= active.encounter) then
		return
	end

	local state = CoAEncounters.Units[targetGUID]
	if (not state or state == true) then
		CoAEncounters.Units[targetGUID] = GetTime()
	end

	if (encounter.last and encounter.last == Details222.GetNpcIdFromHexGuid(targetGUID)) then
		setKilled()
	elseif (encounter.kills and countUnits() >= encounter.kills) then
		setKilled()
	end
end

local onCast = function(token, sourceGUID, sourceName, sourceFlags, targetGUID, targetName, targetFlags, spellId)
	local encounter = CoAEncounters.BySpell[spellId]
	if (encounter) then
		local active = getActive()
		if (active and active.encounter == encounter) then
			setKilled()
		end
	end
end

local tokenHandlers = {
	["SWING_DAMAGE"] = onDamage,
	["RANGE_DAMAGE"] = onDamage,
	["SPELL_DAMAGE"] = onDamage,
	["SPELL_PERIODIC_DAMAGE"] = onDamage,
	["UNIT_DIED"] = onDeath,
	["PARTY_KILL"] = onDeath,
	["SPELL_CAST_SUCCESS"] = onCast,
}

---called by the parser for every combat log event, before Details reads it
function CoAEncounters.OnCombatLogEvent(token, sourceGUID, sourceName, sourceFlags, targetGUID, targetName, targetFlags, spellId)
	local handler = tokenHandlers[token]
	if (handler and not CoAEncounters.bNativeEvents) then
		local zoneType = Details.zone_type
		if (zoneType == "party" or zoneType == "raid") then
			handler(token, sourceGUID, sourceName, sourceFlags, targetGUID, targetName, targetFlags, spellId)
		end
	end
end

local eventFrame = CreateFrame("frame")
eventFrame:RegisterEvent("ENCOUNTER_START")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:SetScript("OnEvent", function(self, event)
	if (event == "ENCOUNTER_START") then
		CoAEncounters.bNativeEvents = true
	end
	CoAEncounters.Reset()
end)
