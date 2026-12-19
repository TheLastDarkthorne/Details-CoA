local Details = _G.Details

-- Level scaling data from the Conquest of AzerothCore server (commit 84bfd1f9, 2026-12-18).

if (Details and Details.LevelScaling) then
	-- creature_classlevelstats.basehp0 for unit class 1 (warrior), levels 1 to 60. A player's hits are
	-- logged in the size of the creature they see, so the ratio between two levels converts one
	-- player's numbers to another's.
	Details.LevelScaling:SetCreatureHealth({
		42, 55, 71, 86, 102, 120, 137, 156, 176, 198,
		222, 247, 273, 300, 328, 356, 386, 417, 449, 484,
		521, 562, 605, 651, 699, 750, 800, 853, 905, 955,
		1006, 1057, 1110, 1163, 1220, 1277, 1336, 1395, 1459, 1524,
		1585, 1651, 1716, 1782, 1848, 1919, 1990, 2062, 2138, 2215,
		2292, 2371, 2453, 2533, 2614, 2699, 2784, 2871, 2961, 3052,
	})

	-- Map ID = lowest and highest level a scaled dungeon's creatures can have. From the
	-- LFGDungeons.dbc rows and the bands that mod-destiny-weaver sets.
	Details.LevelScaling:SetDungeonLevelRanges({
		[33] = {15, 60}, -- Shadowfang Keep
		[34] = {15, 60}, -- Stormwind Stockade
		[36] = {15, 60}, -- Deadmines
		[43] = {15, 59}, -- Wailing Caverns
		[47] = {15, 60}, -- Razorfen Kraul
		[48] = {15, 60}, -- Blackfathom Deeps
		[70] = {15, 59}, -- Uldaman
		[90] = {15, 59}, -- Gnomeregan
		[109] = {45, 60}, -- Sunken Temple
		[129] = {15, 60}, -- Razorfen Downs
		[189] = {15, 60}, -- Scarlet Monastery
		[209] = {15, 60}, -- Zul'Farrak
		[229] = {57, 60}, -- Lower Blackrock Spire
		[230] = {30, 60}, -- Blackrock Depths
		[289] = {15, 60}, -- Scholomance
		[329] = {45, 60}, -- Stratholme
		[349] = {20, 60}, -- Maraudon
		[389] = {15, 60}, -- Ragefire Chasm
		[429] = {45, 60}, -- Dire Maul
		[645] = {35, 59}, -- Blackrock Caverns
		[936] = {15, 59}, -- Vaults of Inquisition
		[937] = {15, 59}, -- Road to De Other Side
	})
end
