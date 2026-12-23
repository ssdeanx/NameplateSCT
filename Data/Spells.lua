--------------------------------------------------------------------------------
-- Spell data: WoW Forever (Camelot), build 1.60.1.71427
--------------------------------------------------------------------------------
-- Spell IDs and school masks live here instead of NameplateSCT.lua so the main chunk
-- stays under Lua 5.1's 200-local ceiling and the data is easier to maintain. The
-- Forever tables come from the client's own DB2 (SpellName, SpellMisc, SkillLineAbility);
-- existing cross-client base IDs are kept so the combat code still works elsewhere.
--
-- Each membership table falls back on the spell's name for IDs it does not list, so a
-- new rank or a renumbered spell still resolves to its family on every client.

local NS = _G.NameplateSCT
if not NS then return end
local spells = NS.spells
if not spells then
	spells = {}
	NS.spells = spells
end

---@param value any
---@return boolean
local function isSecretValue(value)
	local ok, secret = pcall(issecretvalue, value)
	return (not ok) or secret == true
end

local spellNames = {}

---@param spellID any
---@return string?
local function spellName(spellID)
	if type(spellID) ~= "number" or isSecretValue(spellID) then return nil end
	local cached = spellNames[spellID]
	if cached ~= nil then
		if cached then return cached end
		return nil
	end
	local name
	if C_Spell and C_Spell.GetSpellName then
		local ok, value = pcall(C_Spell.GetSpellName, spellID)
		if ok and value ~= nil and canaccessvalue(value) and not isSecretValue(value)
			and type(value) == "string" and value ~= "" then
			name = value
		end
	end
	if not name and C_Spell and C_Spell.GetSpellInfo then
		local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
		if ok and info ~= nil and canaccessvalue(info) and not isSecretValue(info) then
			local value = info.name
			if value ~= nil and canaccessvalue(value) and not isSecretValue(value)
				and type(value) == "string" and value ~= "" then
				name = value
			end
		end
	end
	if not name then
		local legacyGetSpellInfo = _G.GetSpellInfo
		if type(legacyGetSpellInfo) == "function" then
			local ok, value = pcall(legacyGetSpellInfo, spellID)
			if ok and value ~= nil and canaccessvalue(value) and not isSecretValue(value)
				and type(value) == "string" and value ~= "" then
				name = value
			end
		end
	end
	if not name then
		spellNames[spellID] = false
		return nil
	end
	spellNames[spellID] = name
	return name
end

---@param ids number[]
---@param names string[]
---@return table
local function buildSpellTable(ids, names)
	local nameLookup = {}
	for i = 1, #names do nameLookup[names[i]] = true end
	local lookup = {}
	for i = 1, #ids do lookup[ids[i]] = true end
	local localizedBuilt = false
	setmetatable(lookup, {
		__index = function(_, key)
			local name = spellName(key)
			if not name then return nil end
			if nameLookup[name] then return true end
			if not localizedBuilt then
				localizedBuilt = true
				for i = 1, #ids do
					local localized = spellName(ids[i])
					if localized then nameLookup[localized] = true end
				end
				if nameLookup[name] then return true end
			end
			return nil
		end,
	})
	return lookup
end

-- AUTO_REPEAT_SPELLS (5 IDs, 5 families)
local AUTO_REPEAT_SPELLS_IDS = {
	6603, -- Attack
	75, -- Auto Shot
	5019, -- Shoot
	3018, -- Shoot (TEST)
	2764, -- Throw
}
local AUTO_REPEAT_SPELLS_NAMES = {
	"Auto Shot", "Throw", "Shoot", "Auto Attack", "Attack",
}
spells.AUTO_REPEAT_SPELLS = buildSpellTable(AUTO_REPEAT_SPELLS_IDS, AUTO_REPEAT_SPELLS_NAMES)

-- DELAYED_DAMAGE_SPELLS (6 IDs, 6 families)
-- Single-target spells whose damage is a projectile or otherwise confirms well after the
-- cast finishes. A cast entry for one of these keeps its late window (DAMAGE_CAST_LATE_WINDOW)
-- so a hit that lands late still matches its cast instead of being dropped.
--
-- The family names are what actually cover the ranks: buildSpellTable resolves an unlisted
-- spell ID by the name the client reports for it, so every rank of these on every client
-- matches without listing each ID (and a wrong ID would silently mismatch a real spell).
-- Keep NO delayed AoE spell here: its hitsLeft is a multi-hit cap and a longer life would
-- let one cast admit hits it never dealt.
local DELAYED_DAMAGE_SPELLS_IDS = {
	686, -- Shadow Bolt
	133, -- Fireball
	591, -- Smite
	635, -- Holy Light
	403, -- Lightning Bolt
	5176, -- Wrath
}
local DELAYED_DAMAGE_SPELLS_NAMES = {
	"Shadow Bolt", "Fireball", "Smite", "Holy Light", "Lightning Bolt", "Wrath",
}
spells.DELAYED_DAMAGE_SPELLS = buildSpellTable(DELAYED_DAMAGE_SPELLS_IDS, DELAYED_DAMAGE_SPELLS_NAMES)

-- NEXT_SWING_ABILITIES (63 IDs, 5 families)
local NEXT_SWING_ABILITIES_IDS = {
	845, 7369, 11608, 11609, 20569, -- Cleave
	78, 284, 285, 1608, 11564, 11565, 11566, 11567, 25286, -- Heroic Strike
	6807, 6808, 6809, 8972, 9745, 9880, 9881, -- Maul
	1495, 14269, 14270, 14271, -- Mongoose Bite
	2973, 14260, 14261, 14262, 14263, 14264, 14265, 14266, 409691, 409693, 409748, 409750, 409751, 409752, 409754, 409755, 415335, 415336, 415337, 415338, 415340, 415341, 415342, 415343, -- Raptor Strike
	25231, 26996, 27014, 29707, 30324, 36916, 47449, 47450, 47519, 47520, 48479, 48480, 48995, 48996, -- other clients
}
local NEXT_SWING_ABILITIES_NAMES = {
	"Heroic Strike", "Cleave", "Maul", "Raptor Strike", "Mongoose Bite",
}
spells.NEXT_SWING_ABILITIES = buildSpellTable(NEXT_SWING_ABILITIES_IDS, NEXT_SWING_ABILITIES_NAMES)

-- NON_HEAL_HELPFUL_SPELLS (107 IDs, 44 families)
local NON_HEAL_HELPFUL_SPELLS_IDS = {
	2008, 20609, 20610, 20776, 20777, -- Ancestral Spirit
	1459, 1460, 1461, 10156, 10157, -- Arcane Intellect
	5118, -- Aspect of the Cheetah
	5242, 6192, 6673, 11549, 11550, 11551, 25289, -- Battle Shout
	19574, -- Bestial Wrath
	1044, -- Blessing of Freedom
	20217, -- Blessing of Kings
	19740, 19834, 19835, 19836, 19837, 19838, 25291, -- Blessing of Might
	1022, 5599, 10278, -- Blessing of Protection
	6940, 20729, -- Blessing of Sacrifice
	19742, 19850, 19852, 19853, 19854, 25290, -- Blessing of Wisdom
	4987, -- Cleanse
	51886, -- Cleanse Spirit
	403215, -- Commanding Shout
	528, 2870, -- Cure Disease
	469, 3411, -- DONOTREUSE
	3714, -- Dark Ritual
	115450, -- Detox
	527, 988, -- Dispel Magic
	6346, -- Fear Ward
	29166, -- Innervate
	116849, -- Life Cocoon
	1126, 5232, 5234, 6756, 8907, 9884, 9885, -- Mark of the Wild
	34477, -- Misdirection
	10060, -- Power Infusion
	1243, 1244, 1245, 2791, 10937, 10938, -- Power Word: Fortitude
	21562, 21564, -- Prayer of Fortitude
	1152, -- Purify
	61999, -- Raise Ally
	20484, 20739, 20742, 20747, 20748, -- Rebirth
	7328, 10322, 10324, 20772, 20773, -- Redemption
	2782, -- Remove Curse
	475, -- Remove Lesser Curse
	2006, 2010, 10880, 10881, 20770, -- Resurrection
	115178, -- Resuscitate
	50769, 437138, 1237948, 1237949, 1237950, 1237951, -- Revive
	130, -- Slow Fall
	20707, -- Soulstone Resurrection
	467, 782, 1075, 8914, 9756, 9910, -- Thorns
	5697, -- Unending Breath
	131, -- Water Breathing
	546, -- Water Walking
}
local NON_HEAL_HELPFUL_SPELLS_NAMES = {
	"Ancestral Spirit", "Arcane Intellect", "Aspect of the Cheetah", "Battle Shout", "Bestial Wrath",
	"Blessing of Freedom", "Blessing of Kings", "Blessing of Might", "Blessing of Protection", "Blessing of Sacrifice",
	"Blessing of Wisdom", "Cleanse", "Cleanse Spirit", "Commanding Shout", "Cure Disease", "Dark Ritual",
	"Detox", "Dispel Magic", "Fear Ward", "Innervate", "Intervene", "Life Cocoon", "Mark of the Wild",
	"Misdirection", "Path of Frost", "Power Infusion", "Power Word: Fortitude", "Prayer of Fortitude",
	"Purify", "Raise Ally", "Rebirth", "Redemption", "Remove Curse", "Remove Lesser Curse", "Resurrection",
	"Resuscitate", "Revive", "Slow Fall", "Soulstone", "Soulstone Resurrection", "Thorns", "Unending Breath",
	"Water Breathing", "Water Walking",
}
spells.NON_HEAL_HELPFUL_SPELLS = buildSpellTable(NON_HEAL_HELPFUL_SPELLS_IDS, NON_HEAL_HELPFUL_SPELLS_NAMES)

-- HOT_HEAL_SPELLS (94 IDs, 24 families)
local HOT_HEAL_SPELLS_IDS = {
	53563, -- Beacon of Light
	64843, -- Divine Hymn
	355936, -- Dream Breath
	974, 408514, 408519, -- Earth Shield
	364343, -- Echo
	145205, 417148, -- Efflorescence
	124682, -- Enveloping Mist
	28880, 59542, 59543, 59544, 59545, 59547, 59548, 121093, -- Gift of the Naaru
	73920, 415236, 415242, -- Healing Rain
	5394, 6375, 6377, 10462, 10463, -- Healing Stream Totem
	108280, -- Healing Tide Totem
	33763, 408124, 408245, -- Lifebloom
	724, 27870, 27871, -- Lightwell
	412510, -- Mass Regeneration
	33076, 401859, 401863, 1240826, 1240827, -- Prayer of Mending
	8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858, -- Regrowth
	774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299, -- Rejuvenation
	139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315, 425268, 425269, 425270, 425271, 425272, 425273, 425274, 425275, 425276, 425277, -- Renew
	115151, -- Renewing Mist
	366155, -- Reversion
	61295, 408521, 1239242, 1239243, -- Riptide
	740, 8918, 9862, 9863, -- Tranquility
	48438, 408120, 1238214, 1238215, -- Wild Growth
	51945, -- other clients
	136, 114158, -- Mend Pet, Light's Hammer
}
local HOT_HEAL_SPELLS_NAMES = {
	"Beacon of Light", "Divine Hymn", "Dream Breath", "Earth Shield", "Earthliving", "Echo", "Efflorescence",
	"Enveloping Mist", "Gift of the Naaru", "Healing Rain", "Healing Stream Totem", "Healing Tide Totem",
	"Lifebloom", "Lightwell", "Mass Regeneration", "Prayer of Mending", "Regrowth", "Rejuvenation",
	"Renew", "Renewing Mist", "Reversion", "Riptide", "Tranquility", "Wild Growth",
}
spells.HOT_HEAL_SPELLS = buildSpellTable(HOT_HEAL_SPELLS_IDS, HOT_HEAL_SPELLS_NAMES)

-- AOE_HEAL_SPELLS (84 IDs, 36 families)
local AOE_HEAL_SPELLS_IDS = {
	1064, 10622, 10623, -- Chain Heal
	123986, -- Chi Burst
	401946, -- Circle of Healing
	323764, 391528, -- Convoke the Spirits
	64843, -- Divine Hymn
	110744, -- Divine Star
	407778, 407784, -- Divine Storm
	207778, -- Downpour
	355936, -- Dream Breath
	145205, 417148, -- Efflorescence
	355913, -- Emerald Blossom
	28880, 59542, 59543, 59544, 59545, 59547, 59548, 121093, -- Gift of the Naaru
	120517, 120644, -- Halo
	73920, 415236, 415242, -- Healing Rain
	5394, 6375, 6377, 10462, 10463, -- Healing Stream Totem
	108280, -- Healing Tide Totem
	15237, 15430, 15431, 23455, 23458, 23459, 27799, 27800, 27801, 27803, 27804, 27805, 132157, -- Holy Nova
	114165, -- Holy Prism
	34861, -- Holy Word: Sanctify
	85222, -- Light of Dawn
	724, 27870, 27871, -- Lightwell
	412510, -- Mass Regeneration
	194509, -- Power Word: Radiance
	596, 996, 10960, 10961, 25316, -- Prayer of Healing
	33076, 401859, 401863, 1240826, 1240827, -- Prayer of Mending
	196725, -- Refreshing Jade Wind
	115310, -- Revival
	363534, -- Rewind
	98008, -- Spirit Link Totem
	367226, -- Spiritbloom
	740, 8918, 9862, 9863, -- Tranquility
	15286, -- Vampiric Embrace
	197995, -- Wellspring
	48438, 408120, 1238214, 1238215, -- Wild Growth
	88685, 157153, 191837, -- other clients
	114158, 122121, 375576, 388193, -- Light's Hammer, Divine Star, Divine Toll, Jadefire Stomp
}
local AOE_HEAL_SPELLS_NAMES = {
	"Chain Heal", "Chi Burst", "Circle of Healing", "Cloudburst Totem", "Convoke the Spirits", "Divine Hymn",
	"Divine Star", "Divine Storm", "Downpour", "Dream Breath", "Efflorescence", "Emerald Blossom",
	"Essence Font", "Gift of the Naaru", "Halo", "Healing Rain", "Healing Stream Totem", "Healing Tide Totem",
	"Holy Nova", "Holy Prism", "Holy Word: Sanctify", "Light of Dawn", "Lightwell", "Mass Regeneration",
	"Power Word: Radiance", "Prayer of Healing", "Prayer of Mending", "Refreshing Jade Wind", "Revival",
	"Rewind", "Spirit Link Totem", "Spiritbloom", "Tranquility", "Vampiric Embrace", "Wellspring",
	"Wild Growth",
}
spells.AOE_HEAL_SPELLS = buildSpellTable(AOE_HEAL_SPELLS_IDS, AOE_HEAL_SPELLS_NAMES)

-- DUAL_USE_DAMAGE_SPELLS (43 IDs, 8 families)
local DUAL_USE_DAMAGE_SPELLS_IDS = {
	323764, 391528, -- Convoke the Spirits
	110744, 122121, -- Divine Star
	407778, 407784, -- Divine Storm
	120517, 120644, -- Halo
	15237, 15430, 15431, 23455, 23458, 23459, 27799, 27800, 27801, 27803, 27804, 27805, 132157, -- Holy Nova
	20473, 20929, 20930, 25902, 25903, 25911, 25912, 25913, 25914, 1311606, -- Holy Shock
	47540, 402174, 402284, 402289, 1240720, 1240721, 1240723, 1240724, 1240727, 1240730, 1316991, 1316993, 1316995, -- Penance
	194509, -- Power Word: Radiance
	114158, 375576, 388193, -- Light's Hammer, Divine Toll, Jadefire Stomp
}
local DUAL_USE_DAMAGE_SPELLS_NAMES = {
	"Holy Nova", "Holy Shock", "Penance", "Divine Star", "Halo", "Power Word: Radiance", "Convoke the Spirits",
	"Divine Storm",
}
spells.DUAL_USE_DAMAGE_SPELLS = buildSpellTable(DUAL_USE_DAMAGE_SPELLS_IDS, DUAL_USE_DAMAGE_SPELLS_NAMES)

-- AOE_DAMAGE_SPELLS (196 IDs, 69 families)
local AOE_DAMAGE_SPELLS_IDS = {
	1449, 8437, 8438, 8439, 10201, 10202, -- Arcane Explosion
	400012, -- Blade Dance
	13877, -- Blade Flurry
	11113, 13018, 13019, 13020, 13021, -- Blast Wave
	10, 6141, 8427, 10185, 10186, 10187, 190356, -- Blizzard
	50842, -- Blood Boil
	115181, -- Breath of Fire
	425711, -- Carve
	421, 930, 2860, 10605, 188443, 408479, 408481, 408482, 408484, -- Chain Lightning
	845, 7369, 11608, 11609, 20569, -- Cleave
	120, 8492, 10159, 10160, 10161, -- Cone of Cold
	20116, 20922, 20923, 20924, 26573, -- Consecration
	43265, -- Death and Decay
	357210, -- Deep Breath
	152280, -- Defile
	53385, 407778, 407784, -- Divine Storm
	61882, -- Earthquake
	359073, -- Eternity Surge
	13812, 13813, 14314, 14315, 14316, 14317, -- Explosive Trap
	198013, -- Eye Beam
	51723, -- Fan of Knives
	357208, -- Fire Breath
	408341, 408342, 408343, 408344, 408345, -- Fire Nova
	1535, -- Fire Nova Totem
	2120, 2121, 8422, 8423, 10215, 10216, -- Flamestrike
	122, 865, 6131, 10230, -- Frost Nova
	440802, 440809, -- Frozen Orb
	53595, 407632, -- Hammer of the Righteous
	1949, 11683, 11684, -- Hellfire
	15237, 15430, 15431, 23455, 23458, 23459, 27799, 27800, 27801, 27803, 27804, 27805, 132157, -- Holy Nova
	2812, 10318, -- Holy Wrath
	49184, -- Howling Blast
	16914, 17401, 17402, -- Hurricane
	258920, -- Immolation Aura
	400613, 400614, -- Living Bomb
	401556, 401558, -- Living Flame
	8190, 10585, 10586, 10587, -- Magma Totem
	413259, 413260, -- Mind Sear
	425339, -- Molten Blast
	2643, 257620, -- Multi-Shot
	5740, 6219, 11677, 11678, 42223, -- Rain of Fire
	228920, -- Ravager
	196770, -- Remorseless Winter
	20375, 20424, 20915, 20918, 20919, 20920, -- Seal of Command
	3599, 6363, 6364, 6365, 10437, 10438, -- Searing Totem
	27243, -- Seed of Corruption
	403835, 403839, 403840, 403841, 403842, 403843, 403844, 403848, 403851, 403852, -- Shadow Cleave
	426320, 426325, -- Shadowflame
	46968, 440488, -- Shockwave
	399986, -- Shuriken Toss
	48045, -- Spell Penetration 20
	101546, -- Spinning Crane Kick
	191034, 439748, 439753, 439756, -- Starfall
	12292, 12723, -- Sweeping Strikes
	769, 779, 780, 9754, 9908, 106785, 213771, 411128, 1264727, 1264729, 1264730, 1264731, 1264732, -- Swipe
	77758, 106830, -- Thrash
	6343, 8198, 8204, 8205, 11580, 11581, -- Thunder Clap
	51490, -- Thunderstorm
	1510, 14294, 14295, 260243, -- Volley
	1680, 190411, -- Whirlwind
	47897, 48505, 121411, 152277, 194386, -- other clients
	-- Classic/Wrath/Retail AoE & cleave IDs (direct numeric match across all locales)
	1122, 6572, 13795, 20230, 30283, 31661, 31935, 44425, 44457, 46924, 48721, 51690, 53301, 53600, 55050, 62078,
	84714, 93402, 105174, 110744, 113656, 114074, 114158, 116847, 118000, 120360, 120517, 120644, 121253, 122121,
	152108, 152175, 152279, 153561, 153595, 153626, 157980, 157997, 185123, 187708, 187874, 188499, 189110, 192222,
	194153, 194844, 194913, 195072, 196277, 197214, 197835, 198034, 202028, 202770, 203415, 204019, 204066, 204157,
	204596, 205385, 206930, 207230, 207317, 210152, 212084, 212431, 212436, 227847, 228260, 228477, 247454, 255937,
	257541, 258860, 259495, 267171, 267211, 274283, 278350, 279302, 280719, 285381, 319175, 325153, 342817, 343721,
	357211, 362969, 368847, 370965, 375576, 376079, 382440, 383269, 384318, 385059, 386931, 386997, 387174, 388193,
	389810, 390163, 392983, 395160, 396286, 400254, 403631, 436358, 452201,
}
local AOE_DAMAGE_SPELLS_NAMES = {
	"Arcane Explosion", "Blade Dance", "Blade Flurry", "Blast Wave", "Blizzard", "Blood Boil", "Breath of Fire",
	"Brutal Slash", "Carve", "Chain Lightning", "Cleave", "Cone of Cold", "Consecration", "Crimson Tempest",
	"Death and Decay", "Deep Breath", "Defile", "Divine Storm", "Earthquake", "Eruption", "Eternity Surge",
	"Explosive Trap", "Eye Beam", "Fan of Knives", "Fire Breath", "Fire Nova", "Fire Nova Totem",
	"Flamestrike", "Frozen Orb", "Frost Nova", "Hammer of the Righteous", "Hellfire", "Holy Nova",
	"Holy Wrath", "Howling Blast", "Hurricane", "Immolation Aura", "Living Bomb", "Living Flame",
	"Magma Totem", "Mind Sear", "Molten Blast", "Multi-Shot", "Pestilence", "Primal Wrath", "Pyre",
	"Rain of Fire", "Ravager", "Remorseless Winter", "Seed of Corruption", "Searing Totem", "Seal of Command",
	"Seals of Command", "Shadow Cleave", "Shadowflame", "Shockwave", "Shuriken Storm", "Shuriken Toss",
	"Spinning Crane Kick", "Spirit Bomb", "Starfall", "Sweeping Strikes", "Swipe", "Thrash", "Thunder Clap",
	"Thunderstorm", "Volley", "Wake of Ashes", "Whirlwind",
}
spells.AOE_DAMAGE_SPELLS = buildSpellTable(AOE_DAMAGE_SPELLS_IDS, AOE_DAMAGE_SPELLS_NAMES)

-- GROUND_AOE_DAMAGE_SPELLS (51 IDs, 13 families)
local GROUND_AOE_DAMAGE_SPELLS_IDS = {
	10, 6141, 8427, 10185, 10186, 10187, 190356, -- Blizzard
	20116, 20922, 20923, 20924, 26573, -- Consecration
	43265, -- Death and Decay
	152280, -- Defile
	61882, -- Earthquake
	13812, 13813, 14314, 14315, 14316, 14317, -- Explosive Trap
	2120, 2121, 8422, 8423, 10215, 10216, -- Flamestrike
	16914, 17401, 17402, -- Hurricane
	8190, 10585, 10586, 10587, -- Magma Totem
	5740, 6219, 11677, 11678, 42223, -- Rain of Fire
	228920, -- Ravager
	191034, 439748, 439753, 439756, -- Starfall
	1510, 14294, 14295, 260243, -- Volley
	48505, 152277, 194386, -- other clients
	13795, 84714, 114158, 153561, 153626, 192222, 202770, 204019, 204066, 204596, 267211, 342817, 368847, 376079, 389810, 390163,
}
local GROUND_AOE_DAMAGE_SPELLS_NAMES = {
	"Blizzard", "Consecration", "Death and Decay", "Defile", "Earthquake", "Explosive Trap", "Flamestrike",
	"Hurricane", "Magma Totem", "Rain of Fire", "Ravager", "Starfall", "Volley",
}
spells.GROUND_AOE_DAMAGE_SPELLS = buildSpellTable(GROUND_AOE_DAMAGE_SPELLS_IDS, GROUND_AOE_DAMAGE_SPELLS_NAMES)

-- HEAL_CAPABLE_SPELLS (255 IDs, 65 families)
local HEAL_CAPABLE_SPELLS_IDS = {
	409324, 409333, 409337, -- Ancestral Guidance
	32546, -- Binding Heal
	1064, 10622, 10623, -- Chain Heal
	123986, -- Chi Burst
	401946, -- Circle of Healing
	323764, 391528, -- Convoke the Spirits
	185311, -- Crimson Vial
	13908, 19236, 19238, 19240, 19241, 19242, 19243, -- Desperate Prayer
	64843, -- Divine Hymn
	458856, -- Divine Light
	110744, -- Divine Star
	407778, 407784, -- Divine Storm
	207778, -- Downpour
	355936, -- Dream Breath
	145205, 417148, -- Efflorescence
	355913, -- Emerald Blossom
	109304, -- Exhilaration
	2061, 9472, 9473, 9474, 10915, 10916, 10917, -- Flash Heal
	19750, 19939, 19940, 19941, 19942, 19943, 19993, 412020, 1313342, 1313343, 1313344, 1313345, 1313346, -- Flash of Light
	197721, -- Flourish
	22842, 22845, -- Frenzied Regeneration
	28880, 59542, 59543, 59544, 59545, 59547, 59548, 121093, -- Gift of the Naaru
	2060, 10963, 10964, 10965, 25314, -- Greater Heal
	120517, -- Halo
	2054, 2055, 6063, 6064, -- Heal
	73920, 415236, 415242, -- Healing Rain
	5394, 6375, 6377, 10462, 10463, -- Healing Stream Totem
	108280, -- Healing Tide Totem
	5185, 5186, 5187, 5188, 5189, 6778, 8903, 9758, 9888, 9889, 25297, -- Healing Touch
	331, 332, 547, 913, 939, 959, 8005, 10395, 10396, 25357, -- Healing Wave
	635, 639, 647, 1026, 1042, 3472, 10328, 10329, 19968, 19980, 19981, 19982, 25292, 1313348, 1313349, 1313350, 1313351, 1313352, -- Holy Light
	15237, 15430, 15431, 23455, 23458, 23459, 27799, 27800, 27801, 27803, 27804, 27805, -- Holy Nova
	114165, -- Holy Prism
	20473, 20929, 20930, 25902, 25903, 25911, 25912, 25913, 25914, 1311606, -- Holy Shock
	34861, -- Holy Word: Sanctify
	633, 2800, 10310, -- Lay on Hands
	2050, 2052, 2053, -- Lesser Heal
	8004, 8008, 8010, 10466, 10467, 10468, -- Lesser Healing Wave
	85222, -- Light of Dawn
	724, 27870, 27871, -- Lightwell
	414683, -- Living Seed
	412510, -- Mass Regeneration
	136, 3111, 3661, 3662, 13542, 13543, 13544, -- Mend Pet
	408247, -- Nourish
	402174, 402284, 402289, 1240720, 1240721, 1240723, 1240724, 1240727, 1240730, 1316991, 1316993, 1316995, -- Penance
	194509, -- Power Word: Radiance
	596, 996, 10960, 10961, 25316, -- Prayer of Healing
	401859, 401863, 1240826, 1240827, -- Prayer of Mending
	196725, -- Refreshing Jade Wind
	8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858, -- Regrowth
	774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299, -- Rejuvenation
	139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315, 425268, 425269, 425270, 425271, 425272, 425273, 425274, 425275, 425276, 425277, -- Renew
	115310, -- Revival
	363534, -- Rewind
	408521, 1239242, 1239243, -- Riptide
	98008, -- Spirit Link Totem
	90361, -- Spirit Mend
	367226, -- Spiritbloom
	18562, -- Swiftmend
	740, 8918, 9862, 9863, -- Tranquility
	15286, -- Vampiric Embrace
	197995, -- Wellspring
	48438, 408120, 1238214, 1238215, -- Wild Growth
	85673, -- Word of Glory
	88685, 157153, 191837, -- other clients
	114158, 122121, 375576, 388193, -- Light's Hammer, Divine Star, Divine Toll, Jadefire Stomp
}
local HEAL_CAPABLE_SPELLS_NAMES = {
	"Ancestral Guidance", "Binding Heal", "Chain Heal", "Chi Burst", "Circle of Healing", "Convoke the Spirits",
	"Crimson Vial", "Desperate Prayer", "Divine Hymn", "Divine Light", "Divine Star", "Divine Storm",
	"Downpour", "Dream Breath", "Efflorescence", "Emerald Blossom", "Essence Font", "Exhilaration",
	"Flash Heal", "Flash of Light", "Flourish", "Frenzied Regeneration", "Gift of the Naaru", "Greater Heal",
	"Halo", "Heal", "Healing Rain", "Healing Stream Totem", "Healing Tide Totem", "Healing Touch",
	"Healing Wave", "Holy Light", "Holy Nova", "Holy Prism", "Holy Shock", "Holy Word: Sanctify",
	"Lay on Hands", "Lesser Heal", "Lesser Healing Wave", "Light of Dawn", "Lightwell", "Living Seed",
	"Mass Regeneration", "Mend Pet", "Nourish", "Penance", "Power Word: Radiance", "Prayer of Healing",
	"Prayer of Mending", "Refreshing Jade Wind", "Regrowth", "Rejuvenation", "Renew", "Revival",
	"Rewind", "Riptide", "Spirit Link Totem", "Spirit Mend", "Spiritbloom", "Swiftmend", "Tranquility",
	"Vampiric Embrace", "Wellspring", "Wild Growth", "Word of Glory",
}
spells.HEAL_CAPABLE_SPELLS = buildSpellTable(HEAL_CAPABLE_SPELLS_IDS, HEAL_CAPABLE_SPELLS_NAMES)

-- SELF_ONLY_HEAL_SPELLS (38 IDs, 14 families; values say who may be healed)
local SELF_ONLY_HEAL_SPELLS_IDS = {
	[689] = "self", -- Drain Life
	[699] = "self", -- Drain Life
	[709] = "self", -- Drain Life
	[5512] = "self", -- Fill Phial
	[5699] = "self", -- Create Healthstone
	[6201] = "self", -- Create Healthstone
	[6202] = "self", -- Create Healthstone
	[6262] = "self", -- Minor Healthstone
	[7651] = "self", -- Drain Life
	[11699] = "self", -- Drain Life
	[11700] = "self", -- Drain Life
	[11729] = "self", -- Create Healthstone
	[11730] = "self", -- Create Healthstone
	[12975] = "self", -- Last Stand
	[12976] = "self", -- Last Stand
	[13908] = "self", -- Desperate Prayer
	[19236] = "self", -- Desperate Prayer
	[19238] = "self", -- Desperate Prayer
	[19240] = "self", -- Desperate Prayer
	[19241] = "self", -- Desperate Prayer
	[19242] = "self", -- Desperate Prayer
	[19243] = "self", -- Desperate Prayer
	[22842] = "self", -- Frenzied Regeneration
	[22845] = "self", -- Frenzied Regeneration
	[34428] = "self", -- Victory Rush
	[49998] = "self", -- Death Strike
	[108238] = "self", -- Renewal
	[109304] = "self_or_pet", -- Exhilaration
	[185311] = "self", -- Crimson Vial
	[202168] = "self", -- Impending Victory
	[234153] = "self", -- Drain Life
	[402927] = "self", -- Victory Rush
	[403677] = "self", -- Drain Life
	[403685] = "self", -- Drain Life
	[403686] = "self", -- Drain Life
	[403687] = "self", -- Drain Life
	[403688] = "self", -- Drain Life
	[403689] = "self", -- Drain Life
}
local SELF_ONLY_HEAL_SPELLS_NAMES = {
	["Create Healthstone"] = "self",
	["Fill Phial"] = "self",
	["Healthstone"] = "self",
	["Minor Healthstone"] = "self",
	["Last Stand"] = "self",
	["Desperate Prayer"] = "self",
	["Frenzied Regeneration"] = "self",
	["Victory Rush"] = "self",
	["Death Strike"] = "self",
	["Renewal"] = "self",
	["Exhilaration"] = "self_or_pet",
	["Crimson Vial"] = "self",
	["Impending Victory"] = "self",
	["Drain Life"] = "self",
}
local SELF_ONLY_HEAL_SPELLS = {}
for id, value in pairs(SELF_ONLY_HEAL_SPELLS_IDS) do SELF_ONLY_HEAL_SPELLS[id] = value end
local selfOnlyLocalizedBuilt = false
setmetatable(SELF_ONLY_HEAL_SPELLS, {
	__index = function(_, key)
		local name = spellName(key)
		if not name then return nil end
		local hit = SELF_ONLY_HEAL_SPELLS_NAMES[name]
		if hit ~= nil then return hit end
		if not selfOnlyLocalizedBuilt then
			selfOnlyLocalizedBuilt = true
			for id, value in pairs(SELF_ONLY_HEAL_SPELLS_IDS) do
				local localized = spellName(id)
				if localized and SELF_ONLY_HEAL_SPELLS_NAMES[localized] == nil then
					SELF_ONLY_HEAL_SPELLS_NAMES[localized] = value
				end
			end
			return SELF_ONLY_HEAL_SPELLS_NAMES[name]
		end
		return nil
	end,
})
spells.SELF_ONLY_HEAL_SPELLS = SELF_ONLY_HEAL_SPELLS

-- School bitmasks for AoE families (Forever SpellMisc). Values OR every school variant
-- seen across the family's ranks; absence means the school cannot be checked and the
-- hit is admitted on the existing evidence instead.
local SCHOOL_MASKS = {
	["Arcane Explosion"] = 64,
	["Blade Dance"] = 1,
	["Blade Flurry"] = 1,
	["Blast Wave"] = 4,
	["Blizzard"] = 16,
	["Carve"] = 1,
	["Chain Lightning"] = 8,
	["Cleave"] = 1,
	["Cone of Cold"] = 16,
	["Consecration"] = 2,
	["Divine Storm"] = 3,
	["Explosive Trap"] = 4,
	["Fire Nova"] = 4,
	["Flamestrike"] = 4,
	["Frost Nova"] = 16,
	["Frozen Orb"] = 16,
	["Hammer of the Righteous"] = 2,
	["Hellfire"] = 4,
	["Holy Nova"] = 2,
	["Holy Wrath"] = 2,
	["Hurricane"] = 8,
	["Living Bomb"] = 4,
	["Living Flame"] = 68,
	["Magma Totem"] = 4,
	["Mind Sear"] = 32,
	["Molten Blast"] = 4,
	["Multi-Shot"] = 1,
	["Rain of Fire"] = 4,
	["Seal of Command"] = 2,
	["Searing Totem"] = 4,
	["Shadow Cleave"] = 32,
	["Shadowflame"] = 36,
	["Shockwave"] = 1,
	["Shuriken Toss"] = 1,
	["Starfall"] = 64,
	["Sweeping Strikes"] = 1,
	["Swipe"] = 1,
	["Thunder Clap"] = 9, -- Physical (1) + Nature (8) across Classic/Forever and later clients
	["Volley"] = 64,
	["Whirlwind"] = 1,
	-- Single-target projectiles from DELAYED_DAMAGE_SPELLS: their cast entry keeps a late
	-- window, so the school check is what stops it claiming a different spell's hit. A
	-- client with no name for the rank still falls back to admitting the hit.
	["Fireball"] = 4,
	["Holy Light"] = 2,
	["Lightning Bolt"] = 8,
	["Shadow Bolt"] = 32,
	["Smite"] = 2,
	["Wrath"] = 8,
}
local SCHOOL_MASKS_BY_ID = {
	[10] = 16, -- Blizzard
	[120] = 16, -- Cone of Cold
	[122] = 16, -- Frost Nova
	[421] = 8, -- Chain Lightning
	[769] = 1, -- Swipe
	[779] = 1, -- Swipe
	[780] = 1, -- Swipe
	[845] = 1, -- Cleave
	[865] = 16, -- Frost Nova
	[930] = 8, -- Chain Lightning
	[1449] = 64, -- Arcane Explosion
	[1510] = 64, -- Volley
	[1680] = 1, -- Whirlwind
	[1949] = 4, -- Hellfire
	[2120] = 4, -- Flamestrike
	[2121] = 4, -- Flamestrike
	[2643] = 1, -- Multi-Shot
	[2812] = 2, -- Holy Wrath
	[2860] = 8, -- Chain Lightning
	[3599] = 4, -- Searing Totem
	[5740] = 4, -- Rain of Fire
	[6131] = 16, -- Frost Nova
	[6141] = 16, -- Blizzard
	[6219] = 4, -- Rain of Fire
	[6343] = 9, -- Thunder Clap
	[6363] = 4, -- Searing Totem
	[6364] = 4, -- Searing Totem
	[6365] = 4, -- Searing Totem
	[7369] = 1, -- Cleave
	[8190] = 4, -- Magma Totem
	[8198] = 9, -- Thunder Clap
	[8204] = 9, -- Thunder Clap
	[8205] = 9, -- Thunder Clap
	[8422] = 4, -- Flamestrike
	[8423] = 4, -- Flamestrike
	[8427] = 16, -- Blizzard
	[8437] = 64, -- Arcane Explosion
	[8438] = 64, -- Arcane Explosion
	[8439] = 64, -- Arcane Explosion
	[8492] = 16, -- Cone of Cold
	[9754] = 1, -- Swipe
	[9908] = 1, -- Swipe
	[10159] = 16, -- Cone of Cold
	[10160] = 16, -- Cone of Cold
	[10161] = 16, -- Cone of Cold
	[10185] = 16, -- Blizzard
	[10186] = 16, -- Blizzard
	[10187] = 16, -- Blizzard
	[10201] = 64, -- Arcane Explosion
	[10202] = 64, -- Arcane Explosion
	[10215] = 4, -- Flamestrike
	[10216] = 4, -- Flamestrike
	[10230] = 16, -- Frost Nova
	[10318] = 2, -- Holy Wrath
	[10437] = 4, -- Searing Totem
	[10438] = 4, -- Searing Totem
	[10585] = 4, -- Magma Totem
	[10586] = 4, -- Magma Totem
	[10587] = 4, -- Magma Totem
	[10605] = 8, -- Chain Lightning
	[11113] = 4, -- Blast Wave
	[11580] = 9, -- Thunder Clap
	[11581] = 9, -- Thunder Clap
	[11608] = 1, -- Cleave
	[11609] = 1, -- Cleave
	[11677] = 4, -- Rain of Fire
	[11678] = 4, -- Rain of Fire
	[11683] = 4, -- Hellfire
	[11684] = 4, -- Hellfire
	[12292] = 1, -- Sweeping Strikes
	[12723] = 1, -- Sweeping Strikes
	[13018] = 4, -- Blast Wave
	[13019] = 4, -- Blast Wave
	[13020] = 4, -- Blast Wave
	[13021] = 4, -- Blast Wave
	[13812] = 4, -- Explosive Trap
	[13813] = 4, -- Explosive Trap
	[13877] = 1, -- Blade Flurry
	[14294] = 64, -- Volley
	[14295] = 64, -- Volley
	[14314] = 4, -- Explosive Trap
	[14315] = 4, -- Explosive Trap
	[14316] = 4, -- Explosive Trap
	[14317] = 4, -- Explosive Trap
	[15237] = 2, -- Holy Nova
	[15430] = 2, -- Holy Nova
	[15431] = 2, -- Holy Nova
	[16914] = 8, -- Hurricane
	[17401] = 8, -- Hurricane
	[17402] = 8, -- Hurricane
	[20116] = 2, -- Consecration
	[20375] = 2, -- Seal of Command
	[20424] = 2, -- Seal of Command
	[20569] = 1, -- Cleave
	[20915] = 2, -- Seal of Command
	[20918] = 2, -- Seal of Command
	[20919] = 2, -- Seal of Command
	[20920] = 2, -- Seal of Command
	[20922] = 2, -- Consecration
	[20923] = 2, -- Consecration
	[20924] = 2, -- Consecration
	[23455] = 2, -- Holy Nova
	[23458] = 2, -- Holy Nova
	[23459] = 2, -- Holy Nova
	[26573] = 2, -- Consecration
	[27799] = 2, -- Holy Nova
	[27800] = 2, -- Holy Nova
	[27801] = 2, -- Holy Nova
	[27803] = 2, -- Holy Nova
	[27804] = 2, -- Holy Nova
	[27805] = 2, -- Holy Nova
	[399986] = 1, -- Shuriken Toss
	[400012] = 1, -- Blade Dance
	[400613] = 4, -- Living Bomb
	[400614] = 4, -- Living Bomb
	[401556] = 68, -- Living Flame
	[401558] = 68, -- Living Flame
	[403835] = 32, -- Shadow Cleave
	[403839] = 32, -- Shadow Cleave
	[403840] = 32, -- Shadow Cleave
	[403841] = 32, -- Shadow Cleave
	[403842] = 32, -- Shadow Cleave
	[403843] = 32, -- Shadow Cleave
	[403844] = 32, -- Shadow Cleave
	[403848] = 32, -- Shadow Cleave
	[403851] = 32, -- Shadow Cleave
	[403852] = 32, -- Shadow Cleave
	[407632] = 2, -- Hammer of the Righteous
	[407778] = 1, -- Divine Storm
	[407784] = 2, -- Divine Storm
	[408341] = 4, -- Fire Nova
	[408342] = 4, -- Fire Nova
	[408343] = 4, -- Fire Nova
	[408344] = 4, -- Fire Nova
	[408345] = 4, -- Fire Nova
	[408479] = 8, -- Chain Lightning
	[408481] = 8, -- Chain Lightning
	[408482] = 8, -- Chain Lightning
	[408484] = 8, -- Chain Lightning
	[411128] = 1, -- Swipe
	[413259] = 32, -- Mind Sear
	[413260] = 32, -- Mind Sear
	[425339] = 4, -- Molten Blast
	[425711] = 1, -- Carve
	[426320] = 36, -- Shadowflame
	[426325] = 4, -- Shadowflame
	[439748] = 64, -- Starfall
	[439753] = 64, -- Starfall
	[439756] = 64, -- Starfall
	[440488] = 1, -- Shockwave
	[440802] = 16, -- Frozen Orb
	[440809] = 16, -- Frozen Orb
	[1264727] = 1, -- Swipe
	[1264729] = 1, -- Swipe
	[1264730] = 1, -- Swipe
	[1264731] = 1, -- Swipe
	[1264732] = 1, -- Swipe
}

-- The delayed single-target casts keep a late window, so their school check matters. Every
-- rank is listed (Forever spell pages, school confirmed per rank) because the name fallback
-- fails on a client that does not localize the spell name.
local DELAYED_PROJECTILE_SCHOOLS = {
	{ 4, { 133, 143, 145, 3140, 8400, 8401, 8402, 10148, 10149, 10150, 10151, 25306 } }, -- Fireball
	{ 32, { 686, 695, 705, 1088, 1106, 7641, 11659, 11660, 11661, 25307 } }, -- Shadow Bolt
	{ 2, { 591, 585, 598, 984, 1004, 6060, 10933, 10934 } }, -- Smite
	{ 2, { 635, 639, 647, 1026, 1042, 3472, 10328, 10329, 25292 } }, -- Holy Light
	{ 8, { 403, 529, 548, 915, 943, 6041, 10391, 10392, 15207, 15208 } }, -- Lightning Bolt
	{ 8, { 5176, 5177, 5178, 5179, 5180, 6780, 8905, 9912 } }, -- Wrath
}
for _, family in ipairs(DELAYED_PROJECTILE_SCHOOLS) do
	for _, id in ipairs(family[2]) do
		SCHOOL_MASKS_BY_ID[id] = family[1]
	end
end

local schoolLocalizedBuilt = false

---@param spellID any
---@return number?
function spells.schoolMaskFor(spellID)
	if type(spellID) ~= "number" or isSecretValue(spellID) then return nil end
	local mask = SCHOOL_MASKS_BY_ID[spellID]
	if mask then return mask end
	local name = spellName(spellID)
	if not name then return nil end
	mask = SCHOOL_MASKS[name]
	if mask then return mask end
	if not schoolLocalizedBuilt then
		schoolLocalizedBuilt = true
		for id, value in pairs(SCHOOL_MASKS_BY_ID) do
			local localized = spellName(id)
			if localized and SCHOOL_MASKS[localized] == nil then
				SCHOOL_MASKS[localized] = value
			end
		end
		return SCHOOL_MASKS[name]
	end
	return nil
end

-- AoE spells that legitimately land more than once per target from one cast: ground
-- effects, channels, totems and cleave procs. Every other AoE is capped to one hit per plate.
local AOE_MULTI_HIT_SPELLS_IDS = {
	13877, -- Blade Flurry
	10, 6141, 8427, 10185, 10186, 10187, 190356, -- Blizzard
	20116, 20922, 20923, 20924, 26573, -- Consecration
	43265, -- Death and Decay
	152280, -- Defile
	61882, -- Earthquake
	13812, 13813, 14314, 14315, 14316, 14317, -- Explosive Trap
	198013, -- Eye Beam
	2120, 2121, 8422, 8423, 10215, 10216, -- Flamestrike
	440802, 440809, -- Frozen Orb
	1949, 11683, 11684, -- Hellfire
	16914, 17401, 17402, -- Hurricane
	258920, -- Immolation Aura
	401556, 401558, -- Living Flame
	8190, 10585, 10586, 10587, -- Magma Totem
	413259, 413260, -- Mind Sear
	5740, 6219, 11677, 11678, 42223, -- Rain of Fire
	228920, -- Ravager
	20375, 20424, 20915, 20918, 20919, 20920, -- Seal of Command
	3599, 6363, 6364, 6365, 10437, 10438, -- Searing Totem
	101546, -- Spinning Crane Kick
	191034, 439748, 439753, 439756, -- Starfall
	12292, 12723, -- Sweeping Strikes
	1510, 14294, 14295, 260243, -- Volley
	-- Additional ground/channeled/multi-hit AoEs (Classic/Retail)
	13795, 46924, 84714, 113656, 114158, 116847, 120360, 152279, 153561, 153626, 192222, 194844, 198034, 202770, 203415,
	204019, 204066, 204596, 212084, 227847, 267211, 342817, 368847, 376079, 382440, 383269, 389810, 390163,
}
local AOE_MULTI_HIT_SPELLS_NAMES = {
	"Blade Flurry",
	"Blizzard",
	"Consecration",
	"Death and Decay",
	"Defile",
	"Earthquake",
	"Explosive Trap",
	"Eye Beam",
	"Flamestrike",
	"Frozen Orb",
	"Hellfire",
	"Hurricane",
	"Immolation Aura",
	"Living Flame",
	"Magma Totem",
	"Mind Sear",
	"Rain of Fire",
	"Ravager",
	"Seal of Command",
	"Seals of Command",
	"Searing Totem",
	"Spinning Crane Kick",
	"Starfall",
	"Sweeping Strikes",
	"Volley",
}
spells.AOE_MULTI_HIT_SPELLS = buildSpellTable(AOE_MULTI_HIT_SPELLS_IDS, AOE_MULTI_HIT_SPELLS_NAMES)

return spells
