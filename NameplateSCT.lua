---------------
-- LIBRARIES --
---------------
---@class NameplateSCT_LibEasing
---@field InQuad fun(t: number, b: number, c: number, d: number): number
---@field OutQuad fun(t: number, b: number, c: number, d: number): number
---@field OutQuint fun(t: number, b: number, c: number, d: number): number
---@field InQuint fun(t: number, b: number, c: number, d: number): number
---@field InExpo fun(t: number, b: number, c: number, d: number): number

local AceAddon = assert(LibStub("AceAddon-3.0"), "NameplateSCT requires AceAddon-3.0")
---@type NameplateSCT_LibEasing
local LibEasing = assert(LibStub("LibEasing-1.0"), "NameplateSCT requires LibEasing-1.0")
local SharedMedia = assert(LibStub("LibSharedMedia-3.0"), "NameplateSCT requires LibSharedMedia-3.0")
local AceLocale = assert(LibStub("AceLocale-3.0"), "NameplateSCT requires AceLocale-3.0")
local L = AceLocale:GetLocale("NameplateSCT")
local MSQ = LibStub("Masque", true)

-- Register the bundled WenQuanYi Micro Hei with LibSharedMedia so it appears in the
-- combat font picker on every client: combat text includes localised words (Miss,
-- Parry, Absorb) that a Latin-only face cannot draw, and the bundled file renders
-- regardless of the client's own font assignments. The langmask is load-bearing:
-- LSM silently ignores a font registered without one on a non-western client. The
-- face covers Han, Hangul and Cyrillic glyphs, hence every locale bit.
if SharedMedia.Register then
	SharedMedia:Register("font", "NameplateSCT WenQuanYi Micro Hei",
		"Interface\\AddOns\\NameplateSCT\\Media\\Fonts\\WenQuanYiMicroHei.ttf",
		SharedMedia.LOCALE_BIT_koKR + SharedMedia.LOCALE_BIT_ruRU + SharedMedia.LOCALE_BIT_zhCN
			+ SharedMedia.LOCALE_BIT_zhTW + SharedMedia.LOCALE_BIT_western)
end

---@class NameplateSCTFrame : Frame
---@field MSQGroup any

---@class NameplateSCTIcon : Texture
---@field button Button
---@field anchorFrame Frame?
---@field unit string?
---@field guid string?

---@class NameplateSCTFontString : FontString
---@field shadow FontString?
---@field icon NameplateSCTIcon
---@field distance any
---@field arcTop any
---@field arcBottom any
---@field arcXDist any
---@field arcSweep number
---@field swayWidth number
---@field waveWidth number
---@field trajectoryDirection number
---@field rainfallX number
---@field rainfallStartY number
---@field fireworksAngle number
---@field fireworksDistance number
---@field deflection any
---@field numShakes any
---@field animation string?
---@field animatingDuration any
---@field animatingStartTime any
---@field anchorFrame any
---@field unit string?
---@field guid string?
---@field NSCTText any
---@field pow boolean?
---@field startHeight any
---@field NSCTFontSize any
---@field strata string?
---@field screenMode boolean?
---@field classicLaneX number?
---@field classicLaneY number?
---@field classicCrit boolean?
---@field usesLibAnimate boolean?
---@field classicBaseX number?
---@field classicBaseY number?
---@field classicSpawnOrder number?
---@field parentAlpha number?
---@field targetCheckedAt number?
---@field targetValue boolean?
---@field deadCheckedAt number?
---@field deadValue boolean?

---@class NameplateSCT : AceAddon-3.0, AceConsole-3.0, AceEvent-3.0
---@field db any
---@field frame NameplateSCTFrame
---@field L table<string, string>
---@field spells any
---@field W any palette and widget helpers, installed by Options/Widgets.lua
---@field OpenDashboard (fun(self: NameplateSCT))? installed by Options/Settings.lua
---@field screenAnchors table?
---@field migratedSettings boolean?
---@field defaultsUpdated boolean?
---@field castFrame Frame?
---@field libAnimate LibAnimate?
---@field classicSpawnSeq number?
---@field classicGroupScratch NameplateSCTFontString[]?
---@field classicSortDesc (fun(a: NameplateSCTFontString, b: NameplateSCTFontString): boolean)?
---@field libAnimateOpts AnimateOpts?
local NameplateSCT = AceAddon:NewAddon("NameplateSCT", "AceConsole-3.0", "AceEvent-3.0")
-- AceAddon keeps the addon table in its own registry; it does NOT publish it under the
-- addon's name. Options/Widgets.lua and Options/Settings.lua look the object up as
-- _G.NameplateSCT, so without this line both modules return at their first statement: no
-- palette, no dashboard, and /nsct silently falls through to the Blizzard AddOns panel.
_G.NameplateSCT = NameplateSCT
NameplateSCT.L = L
NameplateSCT.spells = {}
local spells = NameplateSCT.spells
local addonFrame = CreateFrame("Frame", nil, UIParent)
---@cast addonFrame NameplateSCTFrame
NameplateSCT.frame = addonFrame
NameplateSCT.libAnimate = LibStub("LibAnimate", true) --[[@as LibAnimate?]]

-------------------
-- COMPATIBILITY --
-------------------

local GetSpellTexture = C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
local _, _, _, build = GetBuildInfo()
local numericBuild = tonumber(build) or 0
local WOW_PROJECT_CAMELOT = _G.WOW_PROJECT_CAMELOT or 18
local isForever = (WOW_PROJECT_ID == WOW_PROJECT_CAMELOT) or (numericBuild >= 16000 and numericBuild < 17000)
local isMidnight = (numericBuild >= 120000)
local isModernCvar = isMidnight or isForever
local blizzardCvar = isModernCvar and "floatingCombatTextCombatDamage_v2" or "floatingCombatTextCombatDamage"
NameplateSCT.blizzardCVar = blizzardCvar

-- Blizzard has two separate floating combat-text renderers:
--
--   1. Blizzard_CombatText (Scrolling Combat Text on the player): gated by the master
--      `enableFloatingCombatText` CVar via `CombatTextUtil.UpdateEventRegistration`.
--   2. In-world 3D combat text (damage/healing/pet/mechanics over targets): rendered by the
--      engine directly and gated by the per-category `floatingCombatText*` CVars
--      (`_v2` on modern/Forever clients, plain names on Classic clients).
--
-- Turning off only `enableFloatingCombatText` + 4 `_v2` CVars left auto-attacks
-- (`floatingCombatTextCombatDamageAllAutos_v2`), pet melee/spell damage, target healing,
-- spell mechanics, and non-`_v2` CVars active on Forever, so Blizzard's world numbers kept
-- drawing alongside NameplateSCT.
local BLIZZARD_FCT_MASTER_CVAR = "enableFloatingCombatText"
NameplateSCT.blizzardFCTMasterCVar = BLIZZARD_FCT_MASTER_CVAR

-- Every boolean `floatingCombatText*` toggle exposed across supported WoW clients.
-- Any CVar the running client does not expose returns nil from GetCVar and is skipped.
local BLIZZARD_TEXT_BASENAMES = {
	"floatingCombatTextCombatDamage",
	"floatingCombatTextCombatDamageAllAutos",
	"floatingCombatTextCombatHealing",
	"floatingCombatTextCombatHealingAbsorbSelf",
	"floatingCombatTextCombatHealingAbsorbTarget",
	"floatingCombatTextCombatLogPeriodicSpells",
	"floatingCombatTextPetMeleeDamage",
	"floatingCombatTextPetSpellDamage",
	"floatingCombatTextDodgeParryMiss",
	"floatingCombatTextDamageReduction",
	"floatingCombatTextSpellMechanics",
	"floatingCombatTextSpellMechanicsOther",
	"floatingCombatTextAllSpellMechanics",
	"floatingCombatTextAuras",
	"floatingCombatTextAuraFade",
	"floatingCombatTextHonorGains",
	"floatingCombatTextEnergyGains",
	"floatingCombatTextPeriodicEnergyGains",
	"floatingCombatTextReactives",
	"floatingCombatTextFriendlyHealers",
	"floatingCombatTextComboPoints",
	"floatingCombatTextLowManaHealth",
	"floatingCombatTextRepChanges",
	"floatingCombatTextCombatState",
}

local blizzardTextCvars = {}
local blizzardFCTSet = {}
do
	blizzardFCTSet[string.lower(BLIZZARD_FCT_MASTER_CVAR)] = BLIZZARD_FCT_MASTER_CVAR
	local primarySuffix = isModernCvar and "_v2" or ""
	local secondarySuffix = isModernCvar and "" or "_v2"
	for _, base in ipairs(BLIZZARD_TEXT_BASENAMES) do
		local primary = base .. primarySuffix
		blizzardTextCvars[#blizzardTextCvars + 1] = primary
		blizzardFCTSet[string.lower(primary)] = primary
	end
	for _, base in ipairs(BLIZZARD_TEXT_BASENAMES) do
		local secondary = base .. secondarySuffix
		blizzardTextCvars[#blizzardTextCvars + 1] = secondary
		blizzardFCTSet[string.lower(secondary)] = secondary
	end
end
NameplateSCT.blizzardTextCVars = blizzardTextCvars

-- issecretvalue / canaccessvalue are documented on every supported client (live, classic,
-- classic_era, classic_anniversary and forever). Classic clients pass them through: they
-- answer "not secret" and "accessible" without caring about taint at all, so the same code
-- path is correct on both families. Both take one value and return one bool.
---@secret-guard value is-secret
---@param value any
---@return boolean
local function isSecretValue(value)
	local ok, secret = pcall(issecretvalue, value)
	-- a refused issecretvalue means "we are not allowed to know": treat it as secret
	return (not ok) or secret == true
end

-- UnitIsUnit returns a single bool and is SecretWhenUnitComparisonRestricted; a refusal
-- reads as "not the same unit". The second return is this helper's own contract and tells
-- the caller whether the client answered at all.
---@param unit1 string?
---@param unit2 string?
---@return boolean isTarget
---@return boolean answered
local function safeUnitIsUnit(unit1, unit2)
	if not unit1 or not unit2 then return false, false end

	-- UnitIsUnit returns nothing when the tokens cannot be compared
	-- (precondition CanCompareUnitTokens), so ask that first.
	local canCompare = C_Secrets and C_Secrets.CanCompareUnitTokens
	if canCompare then
		local compared, allowed = pcall(canCompare, unit1, unit2)
		if not compared or allowed ~= true then
			NameplateSCT.diagnostics.refused = NameplateSCT.diagnostics.refused + 1
			return false, false
		end
	end

	local ok, same = pcall(UnitIsUnit, unit1, unit2)
	-- The documented ReturnNothing case is a refused comparison, not a false answer.
	if not ok or same == nil or not canaccessvalue(same) then
		NameplateSCT.diagnostics.refused = NameplateSCT.diagnostics.refused + 1
		return false, false
	end
	if isSecretValue(same) then return false, false end

	return same == true, true
end

-- A unit that is a raid/group member other than you must never draw a number. UNIT_COMBAT
-- reports a party or raid member's own hits and the damage they take, so without this guard
-- every member's number is drawn. The answer is normalised to a plain boolean and cached;
-- only the post-guard answer is ever stored, never a secret.
local groupMemberCache = {}
local GROUP_MEMBER_TTL = 1.0

---@param unit string?
---@return boolean
local function unitInParty(unit)
	-- UnitInParty(unit, partyIndex) -> result: bool, Nilable = false (UnitDocumentation.lua:1637).
	if not unit or type(_G.UnitInParty) ~= "function" then return false end
	local ok, result = pcall(_G.UnitInParty, unit)
	if not ok or result == nil or not canaccessvalue(result) or isSecretValue(result) then
		return false
	end
	return result == true
end

---@param unit string?
---@return boolean
local function unitInRaid(unit)
	-- UnitInRaid(unit, partyIndex) -> result: luaIndex (a NUMBER), Nilable = true, and
	-- SecretWhenUnitIdentityRestricted (UnitDocumentation.lua:1683). It is not a boolean, so it
	-- is never compared with true/false; a nil answer means "not in this raid".
	if not unit or type(_G.UnitInRaid) ~= "function" then return false end
	local ok, result = pcall(_G.UnitInRaid, unit)
	if not ok or result == nil or not canaccessvalue(result) or isSecretValue(result) then
		return false
	end
	return type(result) == "number" and result > 0
end

---@param unit string?
---@return boolean blocked true when the unit is a group member who is not you
local function isOtherGroupMember(unit)
	if not unit then return false end
	local now = GetTime()
	local cached = groupMemberCache[unit]
	if cached and (now - cached.at) < GROUP_MEMBER_TTL then
		return cached.blocked
	end

	local blocked
	-- UnitIsUnit is RequiresComparableUnitTokens: it returns nothing when the client refuses,
	-- so a refused comparison is "unknown" and must not be read as "not you".
	local isPlayer, answered = safeUnitIsUnit(unit, "player")
	if answered and isPlayer then
		blocked = false
	else
		blocked = unitInParty(unit) or unitInRaid(unit)
	end

	groupMemberCache[unit] = { blocked = blocked, at = now }
	return blocked
end

local raidGroupCache = { at = -1, value = false }

--- Whether the player is currently in a raid group. A client that refuses the group APIs
--- falls through to the 5-player party threshold; nothing here reads a secret as a boolean.
---@return boolean
local function inRaidGroup()
	local now = GetTime()
	if raidGroupCache.at >= 0 and (now - raidGroupCache.at) < GROUP_MEMBER_TTL then
		return raidGroupCache.value
	end

	local isRaid = false
	local raidFn = _G.IsInRaid
	if type(raidFn) == "function" then
		local ok, result = pcall(raidFn)
		if ok and result ~= nil and canaccessvalue(result) and not isSecretValue(result) then
			isRaid = result == true
		end
	end
	if not isRaid and unitInRaid("player") then
		isRaid = true
	end
	if not isRaid then
		local countFn = _G.GetNumGroupMembers
		if type(countFn) == "function" then
			local ok, count = pcall(countFn)
			if ok and count ~= nil and canaccessvalue(count) and not isSecretValue(count)
				and type(count) == "number" then
				isRaid = count > 5
			end
		end
	end

	raidGroupCache.at = now
	raidGroupCache.value = isRaid
	return isRaid
end

--- Resolve the saved filter mode. Auto is Balanced in solo / 5-man and Strict in raids;
--- explicit modes pass through unchanged.
---@param profile table?
---@return string
local function effectiveAttributionMode(profile)
	local mode = (profile and profile.attributionMode) or "auto"
	if mode ~= "auto" then return mode end
	return inRaidGroup() and "strict" or "balanced"
end

-- UnitGUID is AllowedWhenUntainted: a secret unit token raises before it can return, and its
-- single WOWGUID return is nilable. This helper always answers the same shape -- a plain GUID
-- string, or nil when the client refused or the value is secret -- so a caller never has to
-- guess how many values came back or whether one is missing.
---@param unit string?
---@return string?
local function safeUnitGUID(unit)
	if not unit or type(_G.UnitGUID) ~= "function" then return nil end
	local ok, guid = pcall(_G.UnitGUID, unit)
	if not ok or guid == nil or not canaccessvalue(guid) or isSecretValue(guid) then
		return nil
	end
	if type(guid) ~= "string" or guid == "" then return nil end
	return guid
end

-- C_NamePlate.GetNamePlateForUnit only accepts tokens that can own a nameplate and raises
-- ("Target-of-target unit tokens are not allowed for this call") on a token that names a
-- unit's target. UNIT_COMBAT does report those aliases ("targettarget", "pettarget", ...),
-- so they are recognised here and never reach the client.
---@param unit string?
---@return boolean
local function isTargetOfTargetToken(unit)
	if type(unit) ~= "string" or unit == "target" then return false end
	return string.sub(unit, -6) == "target"
end

-- Resolve a unit token to its nameplate frame, or nil when the client must not be asked.
-- A target-of-target has no plate to resolve, so a nameplate-anchored draw is skipped for
-- it while screen mode (which needs no plate) still draws it.
-- The character unit frame, used when numbers about you are mounted there instead of a screen
-- area. PlayerFrame is the client's own frame (retail, classic and Forever all name it that);
-- returning nil keeps the number on screen instead of dropping it.
---@return Frame?
local function getPlayerUnitFrameAnchor()
	local frame = _G.PlayerFrame
	if type(frame) == "table" and type(frame.IsShown) == "function" then
		local ok, shown = pcall(frame.IsShown, frame)
		if ok and shown then return frame end
	end
	return nil
end

---@param unit string?
---@return Frame?
local function getNamePlateForUnit(unit)
	if not unit or isSecretValue(unit) then return nil end
	local namePlates = C_NamePlate
	if not namePlates or not namePlates.GetNamePlateForUnit then return nil end
	if unit == "pettarget" then
		-- The one derived token that names a damageable victim you own: your pet's target.
		-- The documented second argument (includeForbidden) is what lets the client hand
		-- back its plate; every other *-target alias stays refused here untouched.
		local okPet, plate = pcall(namePlates.GetNamePlateForUnit, unit, true)
		if not okPet then return nil end
		return plate
	end
	if isTargetOfTargetToken(unit) then return nil end
	-- The documented contract is exactly one NamePlateFrame with Nilable = false: the call
	-- either hands back a frame or raises. It is therefore wrapped and its own result is
	-- returned untouched -- no nil is invented for a result the client guarantees.
	local ok, plate = pcall(namePlates.GetNamePlateForUnit, unit)
	if not ok then return nil end
	return plate
end

-- Does this build restrict combat events for addons? Forever and Midnight always do;
-- other clients answer through the predicates and are unrestricted.
local function clientHasCombatRestrictions()
	if isForever then
		return true
	end

	local ok, restricted = pcall(function()
		return (C_Secrets and C_Secrets.HasSecretRestrictions and C_Secrets.HasSecretRestrictions())
			or (C_CombatLog and C_CombatLog.IsCombatLogRestricted and C_CombatLog.IsCombatLogRestricted())
	end)

	return ok and restricted == true
end

local hasCombatRestrictions = clientHasCombatRestrictions()

NameplateSCT.hasCombatRestrictions = hasCombatRestrictions
-- Exported for the settings window, which labels the client and picks the right CVar name
-- from these. They are file locals, and a missing export is invisible until the UI shows
-- "Classic" on a Forever client.
NameplateSCT.isForever = isForever
NameplateSCT.isMidnight = isMidnight

-- Live counters read by the options dashboard, so "no numbers" can be diagnosed instead of
-- guessed: a counter that never moves points at the event source, not at the styling.
NameplateSCT.diagnostics = {
	path = hasCombatRestrictions and "unit" or "cleu",
	event = hasCombatRestrictions and "UNIT_COMBAT" or "COMBAT_LOG_EVENT_UNFILTERED",
	events = 0,
	drawn = 0,
	misses = 0,
	swings = 0,
	procs = 0,
	-- Measured delay between the client's own swing stamp and the damage event it consumed. This
	-- is what says whether the window should be centred on latency instead of starting at zero:
	-- if the damage lands a round trip after the stamp, everything before it is a blind spot where
	-- only somebody else's hit can appear.
	swingLagSum = 0,
	swingLagCount = 0,
	-- The shape of that delay, not just its mean: counts per 20 ms bucket (1 = 0-19 ms … 10 =
	-- 180-199 ms) plus an overflow. A spike in bucket 1 means the damage arrives with the stamp; a
	-- cluster around the latency means it arrives after it. Only a solo fight gives the true shape,
	-- because every hit in the window is yours there.
	swingLagBuckets = {},
	swingLagOverflow = 0,
	-- For hits refused as "waiting for player swing": how old the newest stamp was when the
	-- hit arrived (plain seconds, never the secret amount). The admitted-only lag histogram
	-- above cannot say whether refused hits missed the window by milliseconds or never had
	-- a live stamp at all; this says it in the next copied report.
	waitAgeSum = 0,
	waitAgeCount = 0,
	waitAgeMax = 0,
	waitExpired = 0,
	-- Why a hit was left "waiting for player swing", split so the copied report can
	-- say which check actually failed instead of one bucket for all of them:
	--   waitNoStamp  no stamp was pending at all (consumed by an earlier hit, or
	--                PLAYER_SWING had not fired for this target yet)
	--   waitStale    a stamp existed but was older than the forward window
	--   waitPlate    a fresh stamp existed but pinned to a different plate
	--   waitKind     a fresh stamp on this plate existed for a different hand/type
	waitNoStamp = 0,
	waitStale = 0,
	waitPlate = 0,
	waitKind = 0,
	-- Pet-target identification: admissions through the pet interval, pettarget
	-- comparisons the client refused, and name-fallback matches after a refusal.
	petAdmitted = 0,
	petRefused = 0,
	petNameFallback = 0,
	-- UNIT_COMBAT victim tokens as reported, so a report shows whether hits arrive
	-- as nameplateN, target, pettarget or something the plate lookup cannot use.
	units = {},
	-- Which UNIT_COMBAT actions the client actually sends, and how often. Without an attacker
	-- field, the action is the only plain evidence of which admission path a hit belongs to.
	actions = {},
	secret = 0,
	-- Spell hits matched to their cast entry: how many matched only past the ordinary
	-- DAMAGE_CAST_WINDOW (a travel-time spell, or latency worth widening the window for) and how
	-- many were admitted only because the cast's school matched the hit's school. If hits are
	-- being dropped as "not your damage" while casts are pending, these say whether the window
	-- or the school check is what rejected them.
	castLateMatched = 0,
	castSchoolFiltered = 0,
	-- Hits an active channel refused on school alone. The channel is NOT ended by these; a
	-- rising count means the resolved school for a channel disagrees with what UNIT_COMBAT
	-- reports (bad school data or another caster's tick sharing the plate).
	channelSchoolMisses = 0,
	duplicates = 0,
	refused = 0,
	lastEvent = 0,
	lastDraw = 0,
	lastDropAt = 0,
	lastDrop = nil,
	dropped = {},
	startedAt = 0,
}

-- Drop accounting: every early return in the combat paths records why, so "events arrive but
-- nothing is drawn" can be answered with a reason instead of a guess.
---@param reason string
local function countDrop(reason)
	local d = NameplateSCT.diagnostics
	if not d then return end
	d.dropped[reason] = (d.dropped[reason] or 0) + 1
	d.lastDrop = reason
	d.lastDropAt = GetTime()
end
NameplateSCT.countDrop = countDrop

---@param reason string?
---@return string
function NameplateSCT:FormatDropReason(reason)
	if not reason then return "" end
	return (L and rawget(L, reason)) or tostring(reason)
end

------------
-- LOCALS --
------------

local _
local optionsMenuName
local animating = {}
-- Per-number jitter, one { x, y } map pair per animating font string.
local randomOffset = { x = {}, y = {} }

local playerGUID
local unitToGuid = {}
local guidToUnit = {}

local animationValues = {
	-- ["shake"] = L["Shake"],
	["verticalUp"] = L["Vertical Up"],
	["verticalDown"] = L["Vertical Down"],
	["fountain"] = L["Fountain"],
	["rainfall"] = L["Rainfall"],
	["fireworks"] = L["Fireworks"],
	["arc"] = L["Arc"],
	["sway"] = L["Sway"],
	["wave"] = L["Wave"],
	["zoom"] = L["Zoom"],
	["bounce"] = L["Bounce"],
	["drift"] = L["Drift"],
	["shake"] = L["Shake"],
	["jackpot"] = L["Jackpot"],
	["classic"] = L["Classic"],
	["classicnumbers"] = L["ClassicNumbers"],
	["disabled"] = L["Disabled"]
}

local inversePositions = {
	["BOTTOM"]      = "TOP",
	["LEFT"]        = "RIGHT",
	["TOP"]         = "BOTTOM",
	["RIGHT"]       = "LEFT",
	["TOPLEFT"]     = "BOTTOMRIGHT",
	["TOPRIGHT"]    = "BOTTOMLEFT",
	["BOTTOMLEFT"]  = "TOPRIGHT",
	["BOTTOMRIGHT"] = "TOPLEFT",
	["CENTER"]      = "CENTER"
}

--------
-- DB --
--------
if MSQ then
	NameplateSCT.frame.MSQGroup = MSQ:Group("NameplateSCT")
end

-- The client's own font. Never a font another addon happens to register with SharedMedia:
-- the default would then differ per install (and per character), which is exactly how a
-- profile ends up on "Bazooka" without anybody picking it.
local defaultFont = "Friz Quadrata TT"

-- Settings live in the AceDB *profile* namespace, so AceDB profiles (and AceDBOptions)
-- actually do something. `global` would be a single shared table across every profile.
local defaults = {
	profile = {
		enabled = true,
		shouldDisplayOverkill = false,
		showAbsorbDamage = true,
		xOffset = 0,
		yOffset = 0,
		-- Show numbers on your own nameplate for damage you take. Off keeps the same
		-- behaviour the combat-log path has always had with an unset value.
		personal = false,
		personalOnly = false,
		xOffsetPersonal = 0,
		yOffsetPersonal = -100,

		modOffTargetStrata = false,
		strata = {
			target = "HIGH",
			offTarget = "MEDIUM",
		},

		font = defaultFont,
		-- Blizzard's combat text (CombatTextFont -> SystemFont_World) is plain text with a
		-- 1px black shadow, no outline. Outline and thick outline stay in the dropdown.
		fontFlag = "",
		textShadow = true,
		-- A drop shadow drawn as a second FontString under the number. The client's own
		-- SetShadowOffset is a fixed 1px copy: no size, distance, angle or colour. The
		-- defaults here reproduce exactly that old 1px black shadow.
		shadow = {
			size = 1,
			distance = 1.5,
			angle = 315,
			color = "000000",
			alpha = 1,
		},
		damageColor = true,
		defaultColor = "ffffff",
		whiteAutoAttacks = true,
		-- Off by default: a crit keeps the colour of the hit that produced it, so a white swing
		-- crit stays white and an ability crit keeps the ability colour. Turn it on to override
		-- every crit with critColor instead.
		useCritColor = false,
		critColor = "ffff00",
		-- Abilities (everything that is not an auto-attack) draw in one colour. Turn this off to
		-- colour them by spell school instead.
		useAbilityColor = true,
		abilityColor = "ffff00",
		useMissColor = false,
		missColor = "ffffff",

		-- Restricted-client attribution controls (Forever / Midnight). Ignored when CLEU is active.
		-- Auto keeps Strict in raids and uses Balanced in solo / 5-man (with manual overrides).
		attributionMode = "auto",
		attributePlayerDots = true,
		attributeAoeCasts = true,
		attributePetTargets = true,

		-- One switch per kind of hit the addon can draw, so every category the client reports
		-- has a control instead of a yes for some and a silent no for others.
		showMeleeDamage = true,
		showSpellDamage = true,
		showRangedDamage = true,
		showPeriodicDamage = true,
		showHealing = true,
		-- Pet damage is only distinguishable in the combat log; UNIT_COMBAT carries no source.
		showPetDamage = true,

		healColor = "00ff00",
		useHealCritColor = false,
		healCritColor = "33ff66",

		showIcon = false,
		showIconOnly = false,
		removeBorder = false,
		enableMSQ = true,
		iconScale = 1,
		iconPosition = "RIGHT",
		xOffsetIcon = 0,
		yOffsetIcon = 0,
		xVariance = 0,
		yVariance = 0,

		damageColorPersonal = false,
		defaultColorPersonal = "ff0000",
		useMissColorPersonal = false,
		missColorPersonal = "ffffff",

		truncateMethod = 'WESTERN',
		truncateLetter = true,
		commaSeperate = true,

		sizing = {
			crits = true,
			critsScale = 1.5,

			miss = false,
			missScale = 1.5,

			smallHits = false,
			smallHitsScale = 0.66,
			smallHitsHide = false,
			autoattackcritsizing = true,
			hideSmallHitsThreshold = 0,
		},

		animations = {
			-- Damage families default to the Classic preset's straight float; healing keeps
			-- the Vertical Up rise.
			ability = "classic",
			crit = "classic",
			miss = "classic",
			heal = "verticalUp",
			healCrit = "verticalUp",
			autoattack = "classic",
			autoattackcrit = "classic",
			animationspeed = 1,
			fireworksRadius = 100,
			fireworksDuration = 1,
			classicSpacingScale = 0.8,
			-- Classic preset spacing (its own diamond is wider than ClassicNumbers').
			classicStackSpacing = 1,
			-- Multiplies the classic families' lifetime only, so they can linger without
			-- slowing every other style (the global animationspeed still applies first).
			classicLingerScale = 1.25,
			-- Caps on numbers shown at once per anchor (0 = unlimited). Stored as integers;
			-- the sliders write whole numbers, and a persisted float is floored at read.
			classicMaxNumbers = 0,
			classicNumbersMaxNumbers = 0,
			-- Travel bounds live here, in the fallback constants, and in the slider ranges.
			verticalDistance = 75,
			classicDistance = 32,
			arcSweep = 30,
			swayWidth = 18,
			waveWidth = 22,
			fireworksTravel = 115,
			rainfallFall = 75,
			fountainSpread = 1,
		},

		animationsPersonal = {
			normal = "classic",
			crit = "classic",
			miss = "classic",
		},

		formatting = {
			size = 25,
			alpha = 1,
		},

		-- Where numbers are drawn. "nameplates" anchors each number to its plate,
		-- "screen" anchors it to a fixed area on screen (the mode PlateSCT offers).
		displayMode = "nameplates",
		-- Where numbers about you (damage you take, heals on you) are mounted: a screen area,
		-- or your character unit frame.
		personalAnchor = "screen",
		screen = {
			outgoingX = 0,
			outgoingY = -140,
			incomingX = 0,
			incomingY = 110,
		},

		-- Suppress hits below this value outright (independent of the relative
		-- small-hit scaling below).
		minDamage = 0,
		showMisses = true,
		-- Blizzard also draws nameplate damage numbers; leave both on and they double up.
		hideBlizzardFCT = true,
		showWhatsNew = true,

		useOffTargetAppearance = true,
		displayOffTargetText = true,
		offTargetFormatting = {
			size = 15,
			alpha = 0.5,
		},
		filterEnabled = false,
		inverseSpellFilter = false,
		inverseNPCFilter = false,
		filter = "",
		npcFilter = "",
	},
}

-- The settings window resets one page at a time from this schema.
NameplateSCT.defaults = defaults

local filtersTable = {}

function NameplateSCT:updateFilterTable(filterData)
	NameplateSCT.db.profile.filter = filterData
	local splitData = { strsplit("\n", filterData) }
	filtersTable = {}
	for _, spellInfo in ipairs(splitData) do
		filtersTable[spellInfo] = true
	end
end

local npcFiltersTable = {}

function NameplateSCT:updateNPCFilterTable(npcFilterData)
	NameplateSCT.db.profile.npcFilter = npcFilterData
	local splitData = { strsplit("\n", npcFilterData) }
	npcFiltersTable = {}
	for _, npcId in ipairs(splitData) do
		npcFiltersTable[npcId] = true
	end
end

---------------------
-- LOCAL CONSTANTS --
---------------------

local ANIM_CONST = {
	smallHitExpiryWindow = 30,
	smallHitMultiplier = 0.5,
	-- Fallback travel distances: used when a profile predates the travel settings, and as
	-- the LibAnimate registration defaults (defaultDistance below). Live values come from
	-- the profile leaves. The bounds (vertical 20-200, classic 10-100) are declared in the
	-- defaults table, mirrored by the travel sliders on the dashboard and Animations page,
	-- and clamped at read here: change all three together or the slider lies.
	verticalDistance = 75,
	-- ClassicFCT's classic preset scrolls straight up: same distance knob style as the vertical
	-- styles, but linear and over the Animation speed setting.
	classicDistance = 32,
	arcSweep = 30,
	swayWidth = 18,
	waveWidth = 22,
	waveDecay = 0.15,
	arcXMin = 50,
	arcXMax = 150,
	arcYTopMin = 10,
	arcYTopMax = 50,
	arcYBottomMin = 10,
	arcYBottomMax = 50,
	rainfallXMax = 75,
	rainfallYMin = 50,
	rainfallYMax = 100,
	rainfallYStartMin = 5,
	rainfallYStartMax = 15,
	-- ClassicNumbers cluster layout: the pattern the original addon uses for a dense,
	-- symmetric pile around the anchor, and the tight step factors its shape maths
	-- applies to the measured text box (width 0.65 / height 0.7, then 0.7 / 0.65 again
	-- inside the diamond). Slots beyond the pattern repeat it in wider rings.
	classicPattern = {
		{ 0, 0 },
		{ 1, 1 }, { -1, 1 },
		{ 0, 2 }, { 2, 0 }, { -2, 0 },
		{ 1, -1 }, { -1, -1 }, { 0, -2 },
	},
	classicRingScale = 0.45,
	-- ClassicNumbers' shape maths, split into named factors so the spacing slider scales
	-- one clean product: base factor on the measured box, then the diamond inset, with the
	-- absolute floors below (its own max(20, ...) / max(12, ...) raised so the default 0.8
	-- reads as a looser pile than the old 0.65/0.7 x 0.7/0.65 pair).
	classicWidthFactor = 0.75,
	classicWidthInset = 0.7,
	classicHeightFactor = 0.8,
	classicHeightInset = 0.65,
	classicMinWidthStep = 24,
	classicMinHeightStep = 18,
	-- Classic preset stack: wider slots than ClassicNumbers, so rapid hits scatter into the
	-- diamond ClassicFCT draws instead of one column. Its own spacing slider multiplies both.
	classicStackWidth = 0.8,
	classicStackHeight = 1.8,
	classicStackMinWidth = 32,
	classicStackMinHeight = 32,
}

function NameplateSCT:RegisterLibAnimateStyles()
	local libAnimate = self.libAnimate
	if not libAnimate then return end

	local specs = {
		nsctUiWindowIn = {
			type = "entrance",
			defaultDuration = 0.18,
			defaultDistance = 12,
			keyframes = {
				{ progress = 0.0, translateY = -1.0, scale = 0.97, alpha = 0.0, easing = "easeOutCubic" },
				{ progress = 1.0, translateY = 0.0, scale = 1.0, alpha = 1.0 },
			},
		},
		nsctUiPageIn = {
			type = "entrance",
			defaultDuration = 0.16,
			defaultDistance = 8,
			keyframes = {
				{ progress = 0.0, translateY = -1.0, alpha = 0.0, easing = "easeOutCubic" },
				{ progress = 1.0, translateY = 0.0, alpha = 1.0 },
			},
		},
		nsctUiCardIn = {
			type = "entrance",
			defaultDuration = 0.18,
			defaultDistance = 8,
			keyframes = {
				{ progress = 0.0, translateY = -1.0, alpha = 0.0, easing = "easeOutCubic" },
				{ progress = 1.0, translateY = 0.0, alpha = 1.0 },
			},
		},
		nsctUiStatusSlide = {
			type = "entrance",
			defaultDuration = 0.18,
			defaultDistance = 6,
			keyframes = {
				{ progress = 0.0, translateX = -1.0, alpha = 0.35, easing = "easeOutCubic" },
				{ progress = 1.0, translateX = 0.0, alpha = 1.0 },
			},
		},
		nsctUiMenuIn = {
			type = "entrance",
			defaultDuration = 0.12,
			defaultDistance = 6,
			keyframes = {
				{ progress = 0.0, translateY = 1.0, alpha = 0.0, easing = "easeOutCubic" },
				{ progress = 1.0, translateY = 0.0, alpha = 1.0 },
			},
		},
	}

	-- Icon pop: scale-only twin sampled from powSizing (see CritPopScalePoints).
	local popKeyframes = {}
	for index, point in ipairs(self:CritPopScalePoints()) do
		popKeyframes[index] = { progress = point.progress, scale = point.scale, alpha = 1.0, easing = point.easing }
	end
	specs.nsctCritPopScale = {
		type = "entrance",
		defaultDuration = 1.0,
		defaultDistance = 0,
		keyframes = popKeyframes,
	}

	-- Combat bases: densely sampled from the legacy trajectories (see
	-- SampledAnimationSpecs for why sampling, not named easings, is exact here).
	for name, def in pairs(self:SampledAnimationSpecs()) do
		specs[name] = def
	end

	-- Crit twins: the same curves with the scale pop merged in. ClassicNumbersCrit is
	-- its own sampled base (the legacy crit does not rise) and gets the merge directly.
	local critBases = {
		nsctVerticalUp = "nsctVerticalUpCrit",
		nsctVerticalDown = "nsctVerticalDownCrit",
		nsctClassicRise = "nsctClassicRiseCrit",
		nsctRainfall = "nsctRainfallCrit",
		nsctZoomIn = "nsctZoomInCrit",
		nsctBounceIn = "nsctBounceInCrit",
		nsctDriftUp = "nsctDriftUpCrit",
		nsctShake = "nsctShakeCrit",
		nsctJackpot = "nsctJackpotCrit",
	}
	for baseName, critName in pairs(critBases) do
		local base = specs[baseName]
		specs[critName] = {
			type = base.type,
			defaultDuration = base.defaultDuration,
			defaultDistance = base.defaultDistance,
			keyframes = self:CritPopKeyframes(base.keyframes),
		}
	end
	for _, prefix in ipairs({ "nsctArc", "nsctSway", "nsctWave" }) do
		for _, side in ipairs({ "Left", "Right" }) do
			local base = specs[prefix .. side]
			specs[prefix .. side .. "Crit"] = {
				type = base.type,
				defaultDuration = base.defaultDuration,
				defaultDistance = base.defaultDistance,
				keyframes = self:CritPopKeyframes(base.keyframes),
			}
		end
	end
	specs.nsctClassicNumbersCrit.keyframes = self:CritPopKeyframes(specs.nsctClassicNumbersCrit.keyframes)

	for name, def in pairs(specs) do
		if not libAnimate:GetAnimationInfo(name) then
			libAnimate:RegisterAnimation(name, def)
		end
	end
end


-- The crit scale timeline: powSizing sampled densely over its first-sixth window
-- (OutQuint up to 2.0, InQuint back to 1.0 — including its small step at the join,
-- which faithful sampling keeps), then the retained settle overshoot. Fractions are
-- relative to the final height, so nothing is measured (see the merge comment below
-- for why measuring a possibly-secret amount is unsafe).
function NameplateSCT:CritPopScalePoints()
	local function powScaleAt(q)
		if q <= 0 then return 0.5 end
		if q >= 1 then return 1 end
		if q < 0.5 then
			local t = q * 2
			return 0.5 + 1.5 * (1 - (1 - t) ^ 5)
		end
		return 2 - q ^ 5
	end

	local points = {}
	for _, q in ipairs({ 0, 0.1, 0.2, 0.3, 0.4, 0.49, 0.5, 0.51, 0.6, 0.7, 0.8, 0.9, 1 }) do
		points[#points + 1] = { progress = q / 6, scale = powScaleAt(q) }
	end
	-- Retained intentional deviation: the settle overshoot after the pop lands
	-- (1.0 -> 0.92 -> 1.04 -> 1.0 across progress 1/6..0.30, easeOutBack segments).
	points[#points].easing = "easeOutBack"
	points[#points + 1] = { progress = 0.20, scale = 0.92, easing = "easeOutBack" }
	points[#points + 1] = { progress = 0.26, scale = 1.04, easing = "easeOutCubic" }
	points[#points + 1] = { progress = 0.30, scale = 1.0 }
	points[#points + 1] = { progress = 1.0, scale = 1.0 }
	return points
end
-- Merge the crit scale pop into a style's keyframes. The legacy pop (powSizing) scaled
-- text height 0.5 -> 2.0 -> 1.0 over the first sixth of the duration; scale fractions
-- reproduce that shape relative to the final height without measuring anything (a
-- secret amount's measured height must never feed arithmetic), and the easeOutBack
-- settle 2.0 -> 0.92 -> 1.04 -> 1.0 is the overshoot the old curve only touched at its
-- join. Inside the pop region (progress < 0.3) base translate/alpha values are linearly
-- re-sampled at the union breakpoints, and segments starting at pop breakpoints carry
-- the pop easings (easeOutCubic/easeOutBack) for every property; outside the pop region
-- the original breakpoints and easings survive untouched.
function NameplateSCT:CritPopKeyframes(baseKfs)
	local scalePoints = self:CritPopScalePoints()

	local function sampleAt(points, field, fallback, p)
		if p <= points[1].progress then
			local first = points[1][field]
			return first ~= nil and first or fallback
		end
		for i = 2, #points do
			if p <= points[i].progress then
				local a, b = points[i - 1], points[i]
				local span = b.progress - a.progress
				local t = span > 0 and (p - a.progress) / span or 0
				local va = a[field] ~= nil and a[field] or fallback
				local vb = b[field] ~= nil and b[field] or fallback
				return va + (vb - va) * t
			end
		end
		local last = points[#points][field]
		return last ~= nil and last or fallback
	end

	local function pointAt(points, p)
		for i = 1, #points do
			if math.abs(points[i].progress - p) < 0.000001 then return points[i] end
		end
		return nil
	end

	local progresses = {}
	local function addProgress(p)
		for i = 1, #progresses do
			if math.abs(progresses[i] - p) < 0.000001 then return end
		end
		progresses[#progresses + 1] = p
	end
	for _, kf in ipairs(baseKfs) do addProgress(kf.progress) end
	for _, sp in ipairs(scalePoints) do addProgress(sp.progress) end
	table.sort(progresses)

	local merged = {}
	for index, p in ipairs(progresses) do
		local scaleKf = pointAt(scalePoints, p)
		local baseKf = pointAt(baseKfs, p)
		merged[index] = {
			progress = p,
			translateX = sampleAt(baseKfs, "translateX", 0, p),
			translateY = sampleAt(baseKfs, "translateY", 0, p),
			alpha = sampleAt(baseKfs, "alpha", 1, p),
			scale = sampleAt(scalePoints, "scale", 1, p),
			easing = (scaleKf and scaleKf.easing) or (baseKf and baseKf.easing),
		}
	end
	return merged
end

-- Arc/sway/wave as LibAnimate definitions, sampled from the legacy trajectories in
-- Shared sampling helpers for the shape builder and the full sampled catalogue:
-- ONE definition each, so the two builders can never drift apart (they previously
-- carried byte-identical copies). Built per call from the live profile (cold paths
-- only: registration and slider refresh), never on the combat hot path.
function NameplateSCT:SamplingHelpers()
	local animations = self.db and self.db.profile and self.db.profile.animations

	---@param fallback number
	---@param lo number
	---@param hi number
	---@return number
	local function clamped(key, fallback, lo, hi)
		local value = tonumber(animations and animations[key]) or fallback
		if value < lo then value = lo end
		if value > hi then value = hi end
		return value
	end

	-- Alpha curves, normalized (profile alpha rides on the parent frame for LibAnimate
	-- styles, exactly as the legacy branch multiplied startAlpha). InExpo form:
	-- 1 - 2^(10(p-1)), still ~0.88 at 70% through, then falling away.
	local function alphaInExpo(p)
		if p >= 1 then return 0 end
		if p <= 0 then return 1 end
		return math.max(0, 1 - 2 ^ (10 * (p - 1)))
	end
	-- ClassicNumbers legacy alpha: OutQuint up over the first 30%, then InExpo — with
	-- the legacy branch's own small step at the junction kept (sampled, not smoothed).
	local function alphaClassicNumbers(p)
		if p < 0.3 then
			local t = p / 0.3
			return 1 - (1 - t) ^ 5
		end
		return alphaInExpo(p)
	end

	-- 32 uniform segments: piecewise-linear error stays under ~0.5px at travel 200
	-- even for the steepest curve (wave sine; the quadratic rises are ~0.2px). The
	-- driver applies ONE easing per segment to every property, which is why values
	-- are sampled with linear segments instead of naming per-property easings.
	local function samplePoints(extra)
		local points = {}
		for i = 0, 32 do points[#points + 1] = i / 32 end
		if extra then points[#points + 1] = extra end
		table.sort(points)
		return points
	end

	local function build(points, txOf, tyOf, alphaOf)
		local keyframes = {}
		for index, p in ipairs(points) do
			keyframes[index] = {
				progress = p,
				translateX = txOf(p),
				translateY = tyOf(p),
				alpha = alphaOf(p),
			}
		end
		return keyframes
	end

	local function definition(keyframes, distance)
		return {
			type = "entrance",
			defaultDuration = 1.0,
			defaultDistance = distance or ANIM_CONST.verticalDistance,
			keyframes = keyframes,
		}
	end

	local function missVariant(keyframes)
		local held = {}
		for index, kf in ipairs(keyframes) do
			local copy = {}
			for key, value in pairs(kf) do copy[key] = value end
			copy.alpha = 1.0
			held[index] = copy
		end
		return held
	end

	return {
		clamped = clamped,
		alphaInExpo = alphaInExpo,
		alphaClassicNumbers = alphaClassicNumbers,
		samplePoints = samplePoints,
		uniformPoints = samplePoints(),
		build = build,
		definition = definition,
		missVariant = missVariant,
	}
end
-- Sampled combat bases for every LibAnimate style: dense linear segments sampled
-- from the legacy trajectories in AnimationOnUpdate (see SamplingHelpers for the
-- shared curve helpers and why sampling beats named easings here).
function NameplateSCT:SampledAnimationSpecs()
	local H = self:SamplingHelpers()
	local alphaInExpo = H.alphaInExpo
	local alphaClassicNumbers = H.alphaClassicNumbers
	local samplePoints = H.samplePoints
	local build = H.build
	local definition = H.definition
	local missVariant = H.missVariant


	local zero = function() return 0 end
	local specs = {}
	local uniform = samplePoints()
	local function add(name, txOf, tyOf, alphaOf, points, distance)
		specs[name] = definition(build(points or uniform, txOf, tyOf, alphaOf), distance)
	end

	add("nsctVerticalUp", zero, function(p) return p * p end, alphaInExpo)
	add("nsctVerticalDown", zero, function(p) return -p * p end, alphaInExpo)
	add("nsctClassicRise", zero, function(p) return p end, alphaInExpo, nil, ANIM_CONST.classicDistance)
	add("nsctClassicNumbersNormal", zero, function(p) return 1 - (1 - p) ^ 2 end,
		alphaClassicNumbers, samplePoints(0.3))
	-- Legacy crit branch does not rise at all (y = lane only) — sampled as such.
	add("nsctClassicNumbersCrit", zero, zero, alphaClassicNumbers, samplePoints(0.3))
	add("nsctRainfall", zero, function(p) return -p * p end, alphaInExpo)

	-- Arc/sway/wave (bases + miss holds) come from the shape builder, shared with the
	-- live refresh path so registration and refresh can never drift apart.
	for name, def in pairs(self:ShapeAnimationSpecs()) do
		specs[name] = def
	end

	-- Zoom/Bounce: catalogue fractions/easings copied verbatim from Animations.lua
	-- (zoomIn, bounceIn), with only the appended rise+late-fade segments marked below.
	-- Catalogue zoomIn is scale+alpha only; translateY and the 0.72 fade keyframe are
	-- the appended standard lifetime every other style carries.
	specs.nsctZoomIn = definition({
		{ progress = 0.0, scale = 0.3, translateY = 0.0, alpha = 0.0 },
		{ progress = 0.5, alpha = 1.0, translateY = 0.25 },
		{ progress = 0.72, scale = 1.0, translateY = 0.55, alpha = 1.0, easing = "easeInQuad" },
		{ progress = 1.0, scale = 1.0, translateY = 1.0, alpha = 0.0 },
	})
	-- Catalogue bounceIn has no translate channel at all, so it cannot carry the rise
	-- every style shares; translateY is the minimal adaptation (drop-in 0.35 -> 0 over
	-- the bounce, then the appended rise to 1.0 with the late fade). Scale fractions,
	-- alpha defaults and cubic-bezier easings are the catalogue's, copied.
	specs.nsctBounceIn = definition({
		{ progress = 0.0, scale = 0.3, alpha = 0.0, translateY = 0.35, easing = { 0.215, 0.61, 0.355, 1 } },
		{ progress = 0.2, scale = 1.1, translateY = 0.08, easing = { 0.215, 0.61, 0.355, 1 } },
		{ progress = 0.4, scale = 0.9, translateY = 0.0, easing = { 0.215, 0.61, 0.355, 1 } },
		{ progress = 0.6, scale = 1.03, alpha = 1.0, translateY = 0.0, easing = { 0.215, 0.61, 0.355, 1 } },
		{ progress = 0.8, scale = 0.97, translateY = 0.15, easing = { 0.215, 0.61, 0.355, 1 } },
		{ progress = 1.0, scale = 1.0, translateY = 1.0, alpha = 0.0 },
	})
	-- Drift: catalogue fadeInUp copied (translateY -1 -> 0, alpha 0 -> 1 linear over the
	-- run), with the standard late fade appended (0.72 keyframe interpolated + final fade).
	specs.nsctDriftUp = definition({
		{ progress = 0.0, translateY = -1.0, alpha = 0.0 },
		{ progress = 0.72, translateY = -0.28, alpha = 1.0, easing = "easeInQuad" },
		{ progress = 1.0, translateY = 0.0, alpha = 0.0 },
	})
	-- Shake: symmetric sampled oscillation (no direction needed — shake is inherently
	-- centred, matching the legacy commented deflection/numShakes design), slight rise.
	specs.nsctShake = definition(build(uniform,
		function(p) return 0.2 * math.sin(p * math.pi * 6) * (1 - p) end,
		function(p) return 0.3 * p * p end, alphaInExpo))
	-- Jackpot: catalogue jackInTheBox copied verbatim — it uses only scale/alpha, the
	-- exact properties the driver supports (no rotation field exists in the def) —
	-- with the standard late fade appended (0.72 keyframe + final alpha 0).
	specs.nsctJackpot = definition({
		{ progress = 0.0, scale = 0.1, alpha = 0.0 },
		{ progress = 0.5, scale = 1.05 },
		{ progress = 0.7, scale = 0.95 },
		{ progress = 0.72, scale = 1.0, alpha = 1.0 },
		{ progress = 1.0, scale = 1.0, alpha = 0.0 },
	})

	-- Miss hold variants: identical sampled/catalogue motion, alpha held at 1.0 (the
	-- chain's fadeOut owns the terminal fade; the sampled InExpo curve is ~1 until late
	-- anyway). No crit pop is merged in: a miss, dodge or parry is not a crit, and the
	-- pop was the one scale change the sibling shadow could not follow reliably. Classic
	-- families are excluded by design (see Animate dispatch).
	for _, baseName in ipairs({ "nsctVerticalUp", "nsctVerticalDown", "nsctRainfall",
		"nsctZoomIn", "nsctBounceIn",
		"nsctDriftUp", "nsctShake", "nsctJackpot" }) do
		local base = specs[baseName]
		if base then
			specs[baseName .. "Miss"] = definition(missVariant(base.keyframes), base.defaultDistance)
		end
	end


	return specs
end


-- Shape-only builder (arc/sway/wave bases + miss holds), constructed from the live
-- leaves. Kept separate from SampledAnimationSpecs so a slider refresh builds ONLY
-- these 12 definitions instead of the whole sampled catalogue (~30 definitions);
-- full-catalogue registration merges this view in (see SampledAnimationSpecs).
function NameplateSCT:ShapeAnimationSpecs()
	local H = self:SamplingHelpers()
	local vert = H.clamped("verticalDistance", ANIM_CONST.verticalDistance, 20, 200)
	local arcFrac = H.clamped("arcSweep", ANIM_CONST.arcSweep, 0, 120) / vert
	local swayFrac = H.clamped("swayWidth", ANIM_CONST.swayWidth, 0, 80) / vert
	local waveFrac = H.clamped("waveWidth", ANIM_CONST.waveWidth, 0, 80) / vert

	local specs = {}
	local function addStyle(prefix, txOf)
		for _, side in ipairs({ { "Left", -1 }, { "Right", 1 } }) do
			local sign = side[2] --[[@as number]]
			local keyframes = H.build(H.uniformPoints,
				function(p) return sign * txOf(p) end,
				function(p) return p * p end,
				H.alphaInExpo)
			specs[prefix .. side[1]] = H.definition(keyframes)
			specs[prefix .. side[1] .. "Miss"] = H.definition(H.missVariant(keyframes))
		end
	end

	addStyle("nsctArc", function(p) return arcFrac * (1 - (1 - p) ^ 5) end)
	addStyle("nsctSway", function(p) return swayFrac * math.sin(p * math.pi) end)
	addStyle("nsctWave", function(p) return waveFrac * math.sin(p * math.pi * 2.5) * (1 - p * ANIM_CONST.waveDecay) end)

	return specs
end
-- Re-register the shape styles from the live leaves. RegisterAnimation overwrites the
-- stored definition unconditionally, and running animations keep the keyframe table
-- they captured at Animate() time, so fresh tables here cannot disturb numbers already
-- on screen. Called once the DB exists and again whenever a travel/shape slider
-- commits, which is what makes those sliders live instead of reload-only.
function NameplateSCT:RefreshShapeAnimations()
	local libAnimate = self.libAnimate
	if not libAnimate then return end
	for name, def in pairs(self:ShapeAnimationSpecs()) do
		libAnimate:RegisterAnimation(name, def)
		if name:sub(-4) ~= "Miss" then
			libAnimate:RegisterAnimation(name .. "Crit", {
				type = def.type,
				defaultDuration = def.defaultDuration,
				defaultDistance = def.defaultDistance,
				keyframes = self:CritPopKeyframes(def.keyframes),
			})
		end
	end
end
NameplateSCT:RegisterLibAnimateStyles()



if not SCHOOL_MASK_PHYSICAL then -- XXX 9.1 PTR Support
	SCHOOL_MASK_PHYSICAL = Enum.Damageclass.MaskPhysical
	SCHOOL_MASK_HOLY = Enum.Damageclass.MaskHoly
	SCHOOL_MASK_FIRE = Enum.Damageclass.MaskFire
	SCHOOL_MASK_NATURE = Enum.Damageclass.MaskNature
	SCHOOL_MASK_FROST = Enum.Damageclass.MaskFrost
	SCHOOL_MASK_SHADOW = Enum.Damageclass.MaskShadow
	SCHOOL_MASK_ARCANE = Enum.Damageclass.MaskArcane
end


local DAMAGE_TYPE_COLORS = {
	[SCHOOL_MASK_PHYSICAL] = "FFFF00",
	[SCHOOL_MASK_HOLY] = "FFE680",
	[SCHOOL_MASK_FIRE] = "FF8000",
	[SCHOOL_MASK_NATURE] = "4DFF4D",
	[SCHOOL_MASK_FROST] = "80FFFF",
	[SCHOOL_MASK_SHADOW] = "8080FF",
	[SCHOOL_MASK_ARCANE] = "FF80FF",
	[SCHOOL_MASK_HOLY + SCHOOL_MASK_PHYSICAL] = "FFF240",                                                          -- Holystrike
	[SCHOOL_MASK_FIRE + SCHOOL_MASK_PHYSICAL] = "FFB900",                                                          -- Flamestrike
	[SCHOOL_MASK_FIRE + SCHOOL_MASK_HOLY] = "FFD266",                                                              -- Radiant
	[SCHOOL_MASK_NATURE + SCHOOL_MASK_PHYSICAL] = "AFFF23",                                                        -- Stormstrike
	[SCHOOL_MASK_HOLY + SCHOOL_MASK_NATURE] = "C1EF6E",                                                            -- Holystorm
	[SCHOOL_MASK_NATURE + SCHOOL_MASK_FIRE] = "AFB923",                                                            -- Volcanic
	[SCHOOL_MASK_FROST + SCHOOL_MASK_PHYSICAL] = "B3FF99",                                                         -- Froststrike
	[SCHOOL_MASK_HOLY + SCHOOL_MASK_FROST] = "CCF0B3",                                                             -- Holyfrost
	[SCHOOL_MASK_FROST + SCHOOL_MASK_FIRE] = "C0C080",                                                             -- Frostfire
	[SCHOOL_MASK_FROST + SCHOOL_MASK_NATURE] = "69FFAF",                                                           -- Froststorm
	[SCHOOL_MASK_SHADOW + SCHOOL_MASK_PHYSICAL] = "C6C673",                                                        -- Shadowstrike
	[SCHOOL_MASK_HOLY + SCHOOL_MASK_SHADOW] = "D3C2AC",                                                            -- Twilight
	[SCHOOL_MASK_SHADOW + SCHOOL_MASK_FIRE] = "B38099",                                                            -- Shadowflame
	[SCHOOL_MASK_SHADOW + SCHOOL_MASK_NATURE] = "6CB3B8",                                                          -- Plague
	[SCHOOL_MASK_SHADOW + SCHOOL_MASK_FROST] = "80C6FF",                                                           -- Shadowfrost
	[SCHOOL_MASK_ARCANE + SCHOOL_MASK_PHYSICAL] = "FFCC66",                                                        -- Spellstrike
	[SCHOOL_MASK_ARCANE + SCHOOL_MASK_HOLY] = "FFCC66",                                                            -- Divine
	[SCHOOL_MASK_ARCANE + SCHOOL_MASK_FIRE] = "FF808C",                                                            -- Spellfire
	[SCHOOL_MASK_ARCANE + SCHOOL_MASK_NATURE] = "AFB9AF",                                                          -- Astral
	[SCHOOL_MASK_ARCANE + SCHOOL_MASK_FROST] = "C0C0FF",                                                           -- Spellfrost
	[SCHOOL_MASK_ARCANE + SCHOOL_MASK_SHADOW] = "B980FF",                                                          -- Spellshadow
	[SCHOOL_MASK_FIRE + SCHOOL_MASK_FROST + SCHOOL_MASK_NATURE] = "0070DE",                                        -- Elemental
	[SCHOOL_MASK_FIRE + SCHOOL_MASK_FROST + SCHOOL_MASK_ARCANE + SCHOOL_MASK_NATURE + SCHOOL_MASK_SHADOW] = "C0C0C0", -- Chromatic
	[SCHOOL_MASK_FIRE + SCHOOL_MASK_FROST + SCHOOL_MASK_ARCANE + SCHOOL_MASK_NATURE + SCHOOL_MASK_SHADOW + SCHOOL_MASK_HOLY] =
	"1111FF",                                                                                                      -- Magic
	[SCHOOL_MASK_PHYSICAL + SCHOOL_MASK_FIRE + SCHOOL_MASK_FROST + SCHOOL_MASK_ARCANE + SCHOOL_MASK_NATURE + SCHOOL_MASK_SHADOW + SCHOOL_MASK_HOLY] =
	"FF1111",                                                                                                      -- Chaos
	["melee"] = "FFFFFF",
	["pet"] = "CC8400"
}

local MISS_EVENT_STRINGS = {
	["ABSORB"] = L["Absorbed"],
	["BLOCK"] = L["Blocked"],
	["DEFLECT"] = L["Deflected"],
	["DODGE"] = L["Dodged"],
	["EVADE"] = L["Evaded"],
	["IMMUNE"] = L["Immune"],
	["MISS"] = L["Missed"],
	["PARRY"] = L["Parried"],
	["REFLECT"] = L["Reflected"],
	["RESIST"] = L["Resisted"],
}


-- UnitIsDead is "AllowedWhenUntainted" on restricted clients and this is called from the
-- animation OnUpdate: a raise here would error every frame and stop all drawing, so an
-- unanswerable query is treated as "alive" and the number keeps animating.
local function safeUnitIsDead(unit)
	if not unit then return false end
	local ok, dead = pcall(UnitIsDead, unit)
	if not ok or isSecretValue(dead) then
		return false
	end
	return dead == true
end

local STRATAS = {
	"BACKGROUND",
	"LOW",
	"MEDIUM",
	"HIGH",
	"DIALOG",
	"TOOLTIP"
}

-- Exported for Options/Widgets.lua and Options/Settings.lua (loaded after this file).
NameplateSCT.animationValues = animationValues
NameplateSCT.strataNames = STRATAS

----------------
-- FONTSTRING --
----------------
local fontPathCache = {}

---@param fontName string?
---@return string
local function getFontPath(fontName)
	-- nil is a legal setting value, so it must never become a table key
	local key = fontName or ""
	local cached = fontPathCache[key]
	if cached then return cached end

	local fontPath = SharedMedia:Fetch("font", key)
	if (fontPath == nil) then
		-- The client's own default font, which is also correct on CJK and Cyrillic locales
		-- where FRIZQT has no glyphs. "Friz Quadrata TT" resolves through SharedMedia first.
		fontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
	end

	fontPathCache[key] = fontPath
	return fontPath
end

-- A changed font must resolve again (the empty key covers a nil setting).
function NameplateSCT:ResetFontPathCache()
	fontPathCache = {}
end

---@param hex string
---@return number, number, number
local function hexToRGB(hex)
	-- Defensive: a profile edited by hand can hold a number where a colour used to be.
	if type(hex) ~= "string" or #hex < 6 then return 0, 0, 0 end
	return (tonumber(hex:sub(1, 2), 16) or 0) / 255,
		(tonumber(hex:sub(3, 4), 16) or 0) / 255,
		(tonumber(hex:sub(5, 6), 16) or 0) / 255
end

-- Colour travels beside the text as plain numbers and is applied with FontString:SetTextColor.
-- Inline |Cff codes cannot work on the restricted clients: the amount is a secret value that
-- may not be concatenated or formatted, so wrapping it would either raise or hand the client a
-- white number. Keeping the text plain also lets one string change colour between draws.
-- Every hit category switch is named here, literally, so a category cannot be added to the
-- client mapping without also being readable and auditable in one place.
---@param key string
---@return boolean
function NameplateSCT:IsHitCategoryEnabled(key)
	local profile = self.db.profile
	if key == "showMeleeDamage" then return profile.showMeleeDamage ~= false end
	if key == "showSpellDamage" then return profile.showSpellDamage ~= false end
	if key == "showRangedDamage" then return profile.showRangedDamage ~= false end
	if key == "showPeriodicDamage" then return profile.showPeriodicDamage ~= false end
	if key == "showPetDamage" then return profile.showPetDamage ~= false end
	if key == "showHealing" then return profile.showHealing ~= false end
	return true
end

---@param isPersonal boolean
---@param school number|string|nil
---@param spellName string|nil
---@param crit boolean|nil
---@return number, number, number
function NameplateSCT:GetTextColor(isPersonal, school, spellName, crit)
	local profile = self.db.profile
	-- A crit only changes the colour when the player asked for one crit colour. Otherwise it keeps
	-- the colour of the hit that produced it: a white swing crit stays white.
	if crit and profile.useCritColor then
		return hexToRGB(profile.critColor)
	end

	-- A secret name cannot be compared, and it is not an auto-attack we could recognise anyway.
	local autoAttack = (not isSecretValue(spellName)) and spellName == "melee"

	if isPersonal then
		if profile.damageColorPersonal and profile.whiteAutoAttacks ~= false and autoAttack and DAMAGE_TYPE_COLORS.melee then
			return hexToRGB(DAMAGE_TYPE_COLORS.melee)
		end
		if profile.damageColorPersonal and school and DAMAGE_TYPE_COLORS[school] then
			return hexToRGB(DAMAGE_TYPE_COLORS[school])
		end
		return hexToRGB(profile.defaultColorPersonal)
	end
	-- Auto-attacks are white on their own switch, so turning school colouring off cannot turn
	-- swings yellow.
	if profile.whiteAutoAttacks ~= false and autoAttack and DAMAGE_TYPE_COLORS.melee then
		return hexToRGB(DAMAGE_TYPE_COLORS.melee)
	end
	-- Everything else is an ability: one colour, unless the player wanted school colours instead.
	if profile.useAbilityColor then
		return hexToRGB(profile.abilityColor)
	end
	if profile.damageColor and school and DAMAGE_TYPE_COLORS[school] then
		return hexToRGB(DAMAGE_TYPE_COLORS[school])
	end
	return hexToRGB(profile.defaultColor)
end

---@param crit boolean|nil
---@return number, number, number
function NameplateSCT:GetHealColor(crit)
	local profile = self.db.profile
	if crit and profile.useHealCritColor then
		return hexToRGB(profile.healCritColor)
	end
	return hexToRGB(profile.healColor)
end

-- The shadow is a second FontString under the number. It carries the same string - a secret
-- amount is passed to both sinks by identity and never formatted - and takes its own size,
-- distance, angle, colour and opacity. Exactly one shadow is ever drawn: while the custom
-- one is on, the client's own offset copy is switched off.
--
-- The shadow is a sibling, not a child, so the number's SetScale (LibAnimate keyframes) and
-- SetTextHeight (legacy pow pop) never reach it. It is kept in lockstep by two rules:
--  * size: its font height is the number's current height * shadow.size (setHeight);
--  * scale: its scale is the number's current scale (setScale) - or exactly the ratio the
--    legacy pop is applying while the number is being scaled by height instead.
-- Both are driven from the SAME value the number receives on the same frame, so the two
-- can never drift a frame apart.
---@param fontString NameplateSCTFontString
---@param size number?
local function applyShadow(fontString, size)
	local shadow = fontString.shadow
	if not shadow then return end

	local profile = NameplateSCT.db.profile
	if not profile.textShadow then
		fontString:SetShadowOffset(0, 0)
		shadow:SetAlpha(0)
		shadow:SetScale(1)
		return
	end

	fontString:SetShadowOffset(0, 0)

	local textSize = (size or fontString.NSCTFontSize or 15) * (profile.shadow.size or 1)
	local distance = profile.shadow.distance or 0
	local angle = math.rad(profile.shadow.angle or 315)

	shadow:SetFont(getFontPath(profile.font), textSize, profile.fontFlag)
	shadow:SetText(fontString.NSCTText or "")
	local red, green, blue = hexToRGB(profile.shadow.color or "000000")
	shadow:SetTextColor(red, green, blue)
	shadow:SetAlpha((fontString:GetAlpha() or 1) * (profile.shadow.alpha or 1))
	-- Identity scale at (re)spawn: a pooled shadow may still carry the last popped
	-- scale, and the driver (or the legacy per-frame sync) takes ownership from here.
	shadow:SetScale(1)
	shadow:ClearAllPoints()
	shadow:SetPoint("CENTER", fontString, "CENTER",
		distance * math.cos(angle), distance * math.sin(angle))
	shadow:Show()
end

-- Resize the shadow to follow the number's current height. Called on the pow ramp with the
-- exact height handed to FontString:SetTextHeight. It uses SetTextHeight too (not SetFont):
-- a font size and a rendered string height are different units, and feeding the height to
-- SetFont left the shadow slightly too big at the top of the ramp.
---@param fontString NameplateSCTFontString
---@param height number
---@param profile table? The caller's already-resolved profile (hot path), or nil to read it
local function sizeShadowToHeight(fontString, height, profile)
	local shadow = fontString.shadow
	if not shadow then return end
	profile = profile or NameplateSCT.db.profile
	if not profile.textShadow then return end
	shadow:SetTextHeight(height * (profile.shadow.size or 1))
end

-- Mirror the number's current scale and alpha onto its shadow. This is the LEGACY path
-- owner: a LibAnimate-driven number is shadowed by the driver itself (see linkShadow), and
-- its call sites skip this. It is also called once right after linking, to mirror the
-- first keyframe the driver has already applied synchronously.
-- GetScale/GetAlpha are plain here: scale is only ever set from plain profile/keyframe
-- fractions, never from a secret amount, and alpha is set from the same plain fractions.
---@param fontString NameplateSCTFontString
---@param profile table? The caller's already-resolved profile (hot path), or nil to read it
local function syncShadow(fontString, profile)
	local shadow = fontString.shadow
	if not shadow then return end
	profile = profile or NameplateSCT.db.profile
	if not profile.textShadow then
		shadow:SetScale(1)
		shadow:SetAlpha(0)
		return
	end
	local scale = fontString:GetScale() or 1
	if canaccessvalue(scale) and not isSecretValue(scale) then
		shadow:SetScale(scale)
	end
	local alpha = fontString:GetAlpha() or 1
	if canaccessvalue(alpha) and not isSecretValue(alpha) then
		shadow:SetAlpha(alpha * (profile.shadow.alpha or 1))
	end
end

-- Hand the shadow to the LibAnimate driver for this number's running animation: the
-- driver then applies the number's own eased scale and alpha to it on every frame, in
-- the same write, instead of us sampling the number back a pass later. The link stays
-- attached while shadows are off, and the toggle and opacity are read live each frame
-- (refreshShadowLink below, stored on ANIM_CONST so it costs no loose local), so
-- flipping them mid-animation takes effect immediately instead of relying on a
-- stale spawn-time snapshot. The one immediate mirror keeps the spawn frame exact
-- (Animate already applied keyframe 1 synchronously).
---@param fontString NameplateSCTFontString
local function linkShadow(fontString)
	local shadow = fontString.shadow
	local libAnimate = NameplateSCT.libAnimate
	if not shadow or not libAnimate then return end
	local state = libAnimate.activeAnimations[fontString]
	if not state then return end
	state.linkedScale = shadow
	state.linkedAlpha = shadow
	state.linkedAlphaMul = NameplateSCT.db.profile.shadow.alpha or 1
	syncShadow(fontString)
end

-- Keep a running number's shadow link in step with the live settings. The driver only
-- sees the multiplier stored on the state, so a changed opacity is copied here each
-- frame. When shadows are off the link stays attached but the shadow is held invisible;
-- turning them back on reconnects the SAME running animation instead of leaving the
-- shadow detached for the rest of its life. Cheap: only active LibAnimate numbers.
---@param fontString NameplateSCTFontString
---@param profile table
ANIM_CONST.refreshShadowLink = function(fontString, profile)
	local shadow = fontString.shadow
	if not shadow then return end
	local libAnimate = NameplateSCT.libAnimate
	local state = libAnimate and libAnimate.activeAnimations[fontString]
	if not state then return end
	-- The link fields are the identity of "this animation is mine": anything else
	-- (never linked, or a state recycled by a newer animation) is not ours to touch.
	if state.linkedAlpha ~= nil and state.linkedAlpha ~= shadow then return end
	if not profile.textShadow then
		shadow:SetScale(1)
		shadow:SetAlpha(0)
		return
	end
	state.linkedScale = shadow
	state.linkedAlpha = shadow
	state.linkedAlphaMul = profile.shadow.alpha or 1
end

-- Exported for the settings window, which renders its own preview with the same rules.
NameplateSCT.GetFontPath = getFontPath
NameplateSCT.hexToRGB = hexToRGB
NameplateSCT.applyShadow = applyShadow

---@type NameplateSCTFontString[]
local fontStringCache = {}
local frameCounter = 0
---@return NameplateSCTFontString
local function getFontString()
	---@type NameplateSCTFontString
	local fontString
	local fontStringFrame
	if (next(fontStringCache)) then
		fontString = table.remove(fontStringCache)
	else
		frameCounter = frameCounter + 1
		fontStringFrame = CreateFrame("Frame", nil, UIParent)
		fontStringFrame:SetFrameStrata(NameplateSCT:GetStrata(NameplateSCT.db.profile.strata.target))
		fontStringFrame:SetFrameLevel(frameCounter)
		fontString = fontStringFrame:CreateFontString() --[[@as NameplateSCTFontString]]
		fontString:SetParent(fontStringFrame)
	end

	fontString:SetFont(getFontPath(NameplateSCT.db.profile.font), 15, NameplateSCT.db.profile.fontFlag)
	fontString:SetAlpha(1)
	fontString:SetDrawLayer("OVERLAY")
	fontString:SetText("")

	-- One shadow region per number, one layer under the text.
	if not fontString.shadow then
		fontString.shadow = fontString:GetParent():CreateFontString(nil, "ARTWORK")
	end
	applyShadow(fontString)

	fontString:Show()

	if NameplateSCT.db.profile.showIcon then
		local frame = fontString:GetParent()
		if not fontString.icon then
			fontString.icon = frame:CreateTexture(nil, "OVERLAY") --[[@as NameplateSCTIcon]]
		end
		fontString.icon:SetAlpha(1)
		fontString.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
		if NameplateSCT.db.profile.removeBorder then fontString.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
		fontString.icon:Hide()

		if MSQ and NameplateSCT.db.profile.enableMSQ then
			if not fontString.icon.button then
				local button = CreateFrame("Button", nil, fontStringFrame)
				button:EnableMouse(false)
				button:Disable()
				button:Hide()
				fontString.icon.button = button
			end
			local buttonData = {
				Icon = fontString.icon
			}
			NameplateSCT.frame.MSQGroup:AddButton(fontString.icon.button, buttonData)
		end
		if fontString.icon.button then
			fontString.icon.button:Show()
		end
	end
	return fontString
end

---@param fontString NameplateSCTFontString
local function recycleFontString(fontString)
	-- Preview FontStrings belong to the settings window, never the combat pool: stop
	-- and park them in place for the next loop spawn instead of pooling them.
	if fontString.preview then
		if NameplateSCT.libAnimate then
			NameplateSCT.libAnimate:Stop(fontString)
		end
		fontString:SetAlpha(0)
		fontString:Hide()
		animating[fontString] = nil
		randomOffset.x[fontString] = nil
		randomOffset.y[fontString] = nil
		fontString.usesLibAnimate = nil
		fontString.critScaled = nil
		fontString.animDelay = nil
		fontString.nsctKind = nil
		fontString.missBaseX = nil
		fontString.missBaseY = nil
		fontString.missEndX = nil
		fontString.missEndY = nil
		fontString.missToken = nil
		fontString.pow = nil
		fontString.parentAlpha = nil
		fontString.targetCheckedAt = nil
		fontString.targetValue = nil
		fontString.deadCheckedAt = nil
		fontString.deadValue = nil
		return
	end
	if fontString.usesLibAnimate and NameplateSCT.libAnimate then
		NameplateSCT.libAnimate:Stop(fontString)
	end
	if fontString.icon and NameplateSCT.libAnimate then
		NameplateSCT.libAnimate:Stop(fontString.icon --[[@as Frame]])
		if fontString.icon.button then
			NameplateSCT.libAnimate:Stop(fontString.icon.button)
		end
	end
	local parent = fontString:GetParent()
	if parent then
		parent:SetAlpha(1)
	end

	fontString:SetAlpha(0)
	fontString:Hide()

	animating[fontString] = nil
	randomOffset.x[fontString] = nil
	randomOffset.y[fontString] = nil

	fontString.distance = nil
	fontString.arcTop = nil
	fontString.arcBottom = nil
	fontString.arcXDist = nil
	fontString.deflection = nil
	fontString.numShakes = nil
	fontString.animation = nil
	fontString.animatingDuration = nil
	fontString.animatingStartTime = nil
	fontString.anchorFrame = nil

	fontString.unit = nil
	fontString.guid = nil
	fontString.NSCTText = nil

	fontString.pow = nil
	fontString.startHeight = nil
	fontString.NSCTFontSize = nil
	fontString.textWidth = nil
	fontString.strata = nil
	fontString.screenMode = nil
	fontString.classicLaneX = nil
	fontString.classicLaneY = nil
	fontString.classicCrit = nil
	fontString.critScaled = nil
	fontString.animDelay = nil
	fontString.nsctKind = nil
	fontString.missBaseX = nil
	fontString.missBaseY = nil
	fontString.missEndX = nil
	fontString.missEndY = nil
	fontString.missToken = nil
	fontString.usesLibAnimate = nil
	fontString.classicBaseX = nil
	fontString.classicBaseY = nil
	fontString.classicSpawnOrder = nil
	fontString.parentAlpha = nil
	fontString.targetCheckedAt = nil
	fontString.targetValue = nil
	fontString.deadCheckedAt = nil
	fontString.deadValue = nil

	if fontString.icon then
		fontString.icon:ClearAllPoints()
		fontString.icon:SetAlpha(0)
		fontString.icon:Hide()
		if fontString.icon.button then
			NameplateSCT.frame.MSQGroup:RemoveButton(fontString.icon.button)
			fontString.icon.button:Hide()
			fontString.icon.button:ClearAllPoints()
		end

		fontString.icon.anchorFrame = nil
		fontString.icon.unit = nil
		fontString.icon.guid = nil
	end

	fontString:SetFont(getFontPath(NameplateSCT.db.profile.font), 15, NameplateSCT.db.profile.fontFlag)
	fontString:SetShadowOffset(0, 0)
	if fontString.shadow then
		fontString.shadow:SetAlpha(0)
		fontString.shadow:SetScale(1)
		fontString.shadow:Hide()
	end
	fontString:SetScale(1)
	fontString:ClearAllPoints()

	table.insert(fontStringCache, fontString)
end

-- Diagnostics read this to show pool pressure without reaching into the locals above.
---@return number pooled, number active
function NameplateSCT:GetPoolStats()
	local active = 0
	for _ in pairs(animating) do active = active + 1 end
	return #fontStringCache, active
end

--------------------------------------------------------------------------------
-- DISPLAY MODE: nameplates vs a fixed screen area
--------------------------------------------------------------------------------
-- Screen mode anchors every number to one of two invisible frames instead of a plate,
-- which is the behaviour PlateSCT exposes as its "screen" layout. The frames are 1x1
-- children of UIParent so the existing animation code needs no special case beyond
-- skipping the per-target offsets.

function NameplateSCT:GetScreenAnchor(incoming)
	local global = self.db.profile
	local key = incoming and "incoming" or "outgoing"
	self.screenAnchors = self.screenAnchors or {}

	local anchor = self.screenAnchors[key]
	if not anchor then
		anchor = CreateFrame("Frame", nil, UIParent)
		anchor:SetSize(1, 1)
		self.screenAnchors[key] = anchor
	end

	local area = global.screen or {}
	anchor:ClearAllPoints()
	anchor:SetPoint("CENTER", UIParent, "CENTER", area[key .. "X"] or 0, area[key .. "Y"] or 0)
	return anchor
end

function NameplateSCT:RefreshScreenAnchors()
	if not self.screenAnchors then return end
	for key, anchor in pairs(self.screenAnchors) do
		local area = self.db.profile.screen or {}
		anchor:ClearAllPoints()
		anchor:SetPoint("CENTER", UIParent, "CENTER", area[key .. "X"] or 0, area[key .. "Y"] or 0)
	end
end

function NameplateSCT:IsScreenMode()
	return self.db and self.db.profile and self.db.profile.displayMode == "screen"
end

---@param name string
---@return string|nil
local function readBlizzardCvar(name)
	local modern = _G.C_CVar and _G.C_CVar.GetCVar
	if type(modern) == "function" then
		local ok, value = pcall(modern, name)
		if ok and value ~= nil then return value end
	end
	if type(_G.GetCVar) == "function" then
		local ok, value = pcall(_G.GetCVar, name)
		if ok then return value end
	end
	return nil
end

---@param writer function|nil
---@param name string
---@param text string
---@return boolean
local function tryWriteCvar(writer, name, text)
	if type(writer) ~= "function" then return false end
	local ok = pcall(writer, name, text)
	return ok and readBlizzardCvar(name) == text
end

-- The CVar API takes a cstring value and rejects read-only or secure CVars *without raising*
-- (CVarDocumentation: value is cstring, RequiresValidAndPublicCVar / RequiresNonReadOnlyCVar /
-- RequiresNonSecureCVar). Write the string form, then read it back to prove it landed.
---@param name string
---@param value string
---@return boolean written
local function writeBlizzardCvar(name, value)
	-- A CVar this client does not expose is not a failure, it is simply not part of that
	-- client's model. GetCVar answers nil for unknown names on every supported family.
	if readBlizzardCvar(name) == nil then return true end
	local text = tostring(value)
	local modern = _G.C_CVar and _G.C_CVar.SetCVar
	if tryWriteCvar(modern, name, text) then return true end
	if tryWriteCvar(_G.SetCVar, name, text) then return true end
	return false
end

---@return table|nil frame the client's combat-text renderer, if it is loaded
local function getCombatTextFrame()
	local frame = _G.CombatText
	if type(frame) == "table" and type(frame.IsEventRegistered) == "function" then
		return frame
	end
	return nil
end

--- Whether the client's renderer is currently receiving combat-text events.
--- This - not our own CVar write - is what decides whether numbers appear.
---@return boolean|nil registered nil when the renderer is not loaded
local function isCombatTextRegistered()
	local frame = getCombatTextFrame()
	if not frame then return nil end
	local ok, registered = pcall(frame.IsEventRegistered, frame, "COMBAT_TEXT_UPDATE")
	if not ok then return nil end
	return registered and true or false
end

--- Drive the client's own registration path, so the change lands now instead of next reload.
--- Blizzard does exactly this through CombatTextUtil.UpdateEventRegistration.
---@param enable boolean
---@return boolean applied
local function setCombatTextRegistered(enable)
	local frame = getCombatTextFrame()
	if not frame then return false end
	local util = _G.CombatTextUtil
	if util and type(util.UpdateEventRegistration) == "function" then
		local ok = pcall(util.UpdateEventRegistration, frame, enable)
		if ok then return true end
	end
	if not enable and type(frame.UnregisterAllEvents) == "function" then
		local ok = pcall(frame.UnregisterAllEvents, frame)
		if ok then return true end
	end
	return false
end

--- The value a switch should be handed back to when the addon has no record of it.
--- `GetCVarDefault` is the client's own default answer, so a lost record can never
--- leave Blizzard's text muted for good.
---@param name string
---@return string
local function blizzardCvarFallback(name)
	local modern = _G.C_CVar and _G.C_CVar.GetCVarDefault
	if type(modern) == "function" then
		local ok, value = pcall(modern, name)
		if ok and type(value) == "string" then return value end
	end
	local getter = _G.GetCVarDefault
	if type(getter) == "function" then
		local ok, value = pcall(getter, name)
		if ok and type(value) == "string" then return value end
	end
	return "1"
end

-- What the switches held before the addon muted them. Memory-only on purpose: the record is
-- per session, and `rememberBlizzardCvar` refuses to record "0", so a record lost to a reload
-- still hands the text back instead of leaving the client muted for good.
local savedBlizzardCvars

---@param saved table<string, string>
---@param name string
local function rememberBlizzardCvar(saved, name)
	if saved[name] ~= nil then return end
	local previous = readBlizzardCvar(name)
	if previous == nil then return end
	if previous ~= "0" then
		saved[name] = previous
	else
		saved[name] = blizzardCvarFallback(name)
	end
end

-- Set while ApplyBlizzardFCT is writing, so the CVAR_UPDATE it triggers cannot re-enter it.
local applyingBlizzardFCT = false

function NameplateSCT:ApplyBlizzardFCT()
	if applyingBlizzardFCT then return end
	if not self.db then return end
	local profile = self.db.profile
	if not profile then return end
	applyingBlizzardFCT = true

	-- The addon being switched off must give Blizzard's text back: muting the client while
	-- drawing nothing of our own would leave the player with no numbers at all.
	local suppress = profile.hideBlizzardFCT == true and profile.enabled == true

	if not suppress then
		if savedBlizzardCvars then
			for name, value in pairs(savedBlizzardCvars) do
				writeBlizzardCvar(name, value)
			end
			savedBlizzardCvars = nil
		end
		-- Put the client's renderer back the way the restored value says it should be. A value
		-- the client cannot read means "not muted by us", so hand the text back.
		local master = readBlizzardCvar(BLIZZARD_FCT_MASTER_CVAR)
		setCombatTextRegistered(master ~= "0")
		if type(_G.CombatText_UpdateDisplayedMessages) == "function" then
			pcall(_G.CombatText_UpdateDisplayedMessages)
		end
		-- Nothing is being suppressed, so nothing can be failing.
		if self.diagnostics then self.diagnostics.fctFailed = 0 end
		applyingBlizzardFCT = false
		return
	end

	-- Honoured in screen mode too: the setting is the player's explicit choice, and silently
	-- skipping it because of the display mode is how "I turned it on and nothing happened"
	-- happens.
	savedBlizzardCvars = savedBlizzardCvars or {}
	local saved = savedBlizzardCvars
	local failed = 0

	-- The master switch stops Blizzard_CombatText (self SCT).
	rememberBlizzardCvar(saved, BLIZZARD_FCT_MASTER_CVAR)
	if not writeBlizzardCvar(BLIZZARD_FCT_MASTER_CVAR, "0") then failed = failed + 1 end

	-- Then every per-category floatingCombatText CVar that drives in-world target/pet/heal text.
	for _, name in ipairs(blizzardTextCvars) do
		rememberBlizzardCvar(saved, name)
		if not writeBlizzardCvar(name, "0") then failed = failed + 1 end
	end

	-- The CVar is what survives a reload; the registration is what stops the numbers now.
	setCombatTextRegistered(false)
	if type(_G.CombatText_UpdateDisplayedMessages) == "function" then
		pcall(_G.CombatText_UpdateDisplayedMessages)
	end

	-- Reported by the dashboard: a client that refuses the write must not look like a bug in
	-- the toggle.
	local diagnostics = self.diagnostics
	if diagnostics then diagnostics.fctFailed = failed end
	applyingBlizzardFCT = false
end

-- Defer one frame so startup/loading-screen CVar syncs and other addons finish first.
---@param addon NameplateSCT
local function scheduleBlizzardFCT(addon)
	local timer = _G.C_Timer
	if type(timer) == "table" and type(timer.After) == "function" then
		pcall(timer.After, 0, function()
			if addon.db and addon.db.profile then addon:ApplyBlizzardFCT() end
		end)
	end
end

-- Keep the setting authoritative: the game's own options (or another addon) can turn Blizzard's
-- text back on while the toggle is on, and the player would see numbers return and think this
-- setting broke again. Watch every steered CVar, not only the master switch.
function NameplateSCT:CVAR_UPDATE(_, cvar)
	if type(cvar) ~= "string" then return end
	local canonical = blizzardFCTSet[string.lower(cvar)]
	if not canonical then return end
	if applyingBlizzardFCT then return end
	if not self.db or not self.db.profile then return end
	if not self.db.profile.hideBlizzardFCT or not self.db.profile.enabled then return end
	-- This event is also the echo of our own write, which can arrive after the write returned.
	-- Nothing to do when that CVar already reads off and (for the master) the renderer stopped.
	local value = readBlizzardCvar(canonical)
	local masterOpen = (canonical == BLIZZARD_FCT_MASTER_CVAR and isCombatTextRegistered() == true)
	if value == "0" and not masterOpen then return end
	self:ApplyBlizzardFCT()
end

-- The client can reset these while logging in or on a loading screen, so the setting is
-- re-applied once the world is there and again after the settings bootstrap finishes.
function NameplateSCT:PLAYER_ENTERING_WORLD()
	if self.db and self.db.profile then
		self:ApplyBlizzardFCT()
		scheduleBlizzardFCT(self)
	end
end

function NameplateSCT:SETTINGS_LOADED()
	if self.db and self.db.profile then
		self:ApplyBlizzardFCT()
	end
end

function NameplateSCT:ADDON_LOADED(_, addonName)
	if addonName == "Blizzard_CombatText" and self.db and self.db.profile then
		self:ApplyBlizzardFCT()
	end
end

--- How many combat-text CVars this client has, and how many still read "on".
---@return number steered, number stillOn
function NameplateSCT:GetBlizzardFCTState()
	local steered, stillOn = 0, 0
	local master = readBlizzardCvar(BLIZZARD_FCT_MASTER_CVAR)
	if master ~= nil then
		steered = steered + 1
		if master ~= "0" then stillOn = stillOn + 1 end
	end
	for _, name in ipairs(blizzardTextCvars) do
		local value = readBlizzardCvar(name)
		if value ~= nil then
			steered = steered + 1
			if value ~= "0" then stillOn = stillOn + 1 end
		end
	end
	return steered, stillOn
end

--- Whether the client can still draw its own numbers, read from the client rather than from
--- our own write. A dashboard that trusts the write is how 1.64 reported green while Blizzard
--- kept drawing: the CVar read "0" and nothing consulted it.
---@return boolean stopped, string reason, string localizedReason
function NameplateSCT:GetBlizzardFCTStatus()
	local registered = isCombatTextRegistered()
	if registered == true then
		local key = "the client is still drawing its own text"
		return false, key, (L and rawget(L, key)) or key
	end
	local master = readBlizzardCvar(BLIZZARD_FCT_MASTER_CVAR)
	if master ~= nil and master ~= "0" then
		local raw = BLIZZARD_FCT_MASTER_CVAR .. " still reads " .. tostring(master)
		local fmt = L and rawget(L, "%s still reads %s")
		return false, raw, fmt and fmt:format(BLIZZARD_FCT_MASTER_CVAR, tostring(master)) or raw
	end
	local steered, stillOn = self:GetBlizzardFCTState()
	if stillOn > 0 then
		local raw = stillOn .. " of " .. steered .. " text switches are still on"
		local fmt = L and rawget(L, "%d of %d text switches are still on")
		return false, raw, fmt and fmt:format(stillOn, steered) or raw
	end
	if registered == nil and master == nil and steered == 0 then
		local key = "this client has no combat-text switch"
		return true, key, (L and rawget(L, key)) or key
	end
	local key = "Blizzard's combat text is off"
	return true, key, (L and rawget(L, key)) or key
end

-- Addons that draw their own numbers in the same place. If one of these is loaded, "I turned
-- Blizzard's numbers off and they still show" has a name, instead of another round of guesswork.
local RIVAL_FCT_ADDONS = { "PlateSCT", "ClassicFCT" }

--- Which other number-drawing addons are loaded right now.
---@return string[] names
function NameplateSCT:GetNumberRivals()
	local rivals = {}
	local isLoaded
	local addons = _G.C_AddOns
	if type(addons) == "table" and type(addons.IsAddOnLoaded) == "function" then
		isLoaded = addons.IsAddOnLoaded
	elseif type(_G.IsAddOnLoaded) == "function" then
		isLoaded = _G.IsAddOnLoaded
	end
	if not isLoaded then return rivals end
	for _, name in ipairs(RIVAL_FCT_ADDONS) do
		local ok, loadedOrLoading = pcall(isLoaded, name)
		if ok and loadedOrLoading then rivals[#rivals + 1] = name end
	end
	return rivals
end

----------------
-- NAMEPLATES --
----------------

---@param strataNumber any
---@return string
function NameplateSCT:GetStrata(strataNumber)
	if type(strataNumber) == "number" and STRATAS[strataNumber] then
		return STRATAS[strataNumber]
	end
	return "MEDIUM"
end

----------
-- CORE --
----------

-- AceDB used to keep every setting in the shared `global` namespace, which made profiles
-- (and therefore AceDBOptions) meaningless. Settings now live in `profile`. Copy the old
-- values across exactly once, on the raw saved variable, and keep the legacy table as a
-- recovery copy rather than deleting the player's settings.
local function copyValue(value)
	if type(value) ~= "table" then return value end
	local copy = {}
	for key, item in pairs(value) do copy[key] = copyValue(item) end
	return copy
end

-- Copy a legacy value into the live profile. A nested table is merged key by key: assigning
-- it whole would replace the default subtree, so every key the old saved data did not
-- mention (added by a later version) would be nil afterwards - the settings window then
-- shows blanks and the render path reads nil.
local function mergeInto(target, key, value)
	local existing = target[key]
	if type(value) == "table" and type(existing) == "table" then
		for nestedKey, nestedValue in pairs(value) do
			mergeInto(existing, nestedKey, nestedValue)
		end
	else
		target[key] = copyValue(value)
	end
end

local function migrateSettingsToProfile(db, savedVariableName)
	local saved = rawget(_G, savedVariableName)
	if type(saved) ~= "table" or saved.settingsNamespace == "profile" then
		return false
	end

	local legacy = saved.global
	if type(legacy) == "table" then
		for key, value in pairs(legacy) do
			mergeInto(db.profile, key, value)
		end
	end

	-- Runs once per account: written onto the saved variable, so it survives the profile
	-- being switched, copied or reset later.
	saved.settingsNamespace = "profile"
	return type(legacy) == "table"
end

NameplateSCT.migrateSettingsToProfile = migrateSettingsToProfile

-- Defaults that changed after a build shipped. A profile saved by an older version keeps the
-- old default in its saved variables, so a new default alone would never reach an existing
-- player. Each change is recorded on the saved variable, so it runs once per account and never
-- overrides a player who turns the setting back on afterwards.
---@param db table
---@param savedVariableName string
---@return boolean changed
local function applyDefaultChanges(db, savedVariableName)
	local saved = rawget(_G, savedVariableName)
	if type(saved) ~= "table" then return false end
	local changed = false

	-- Spell icons used to default to on; they are off by default now.
	if saved.iconDefaultOff ~= true then
		if db.profile.showIcon == true then
			db.profile.showIcon = false
			changed = true
		end
		saved.iconDefaultOff = true
	end

	-- Melee damage and white auto-attacks are on by default, but a persisted false in an
	-- existing profile would never reach the default; force both on once.
	if saved.whiteDefaultOn ~= true then
		if db.profile.showMeleeDamage ~= true then
			db.profile.showMeleeDamage = true
			changed = true
		end
		if db.profile.whiteAutoAttacks ~= true then
			db.profile.whiteAutoAttacks = true
			changed = true
		end
		saved.whiteDefaultOn = true
	end

	-- Damage & heal filter used to default to Strict. Auto now uses Balanced in solo / 5-man
	-- (so your off-target AoE shows) and Strict in raids; move the old default once. A nil
	-- mode already resolves to Auto (see effectiveAttributionMode), so only an explicit
	-- persisted "strict" is rewritten — never write on a fresh profile.
	if saved.autoAttribution ~= true then
		if db.profile.attributionMode == "strict" then
			db.profile.attributionMode = "auto"
			changed = true
		end
		saved.autoAttribution = true
	end

	-- The text used to default to an outline with no shadow. Plain text with a shadow is what
	-- Blizzard's own combat text uses. Only the old default is corrected: a profile that
	-- picked outline, or turned the shadow off, on purpose keeps that choice.
	if saved.textLookFixed ~= true then
		if db.profile.fontFlag == "OUTLINE" then
			db.profile.fontFlag = ""
			changed = true
		end
		if db.profile.textShadow == false then
			db.profile.textShadow = true
			changed = true
		end
		if db.profile.sizing and db.profile.sizing.smallHits == true then
			db.profile.sizing.smallHits = false
			changed = true
		end
		if db.profile.formatting and db.profile.formatting.size == 20 then
			db.profile.formatting.size = 25
			changed = true
		end
		saved.textLookFixed = true
	end

	-- Damage animations now default to the Classic preset's straight float. Move a profile
	-- that still carries one of the old default styles; a custom pick is left untouched.
	if saved.classicDamageAnims ~= true then
		local animations = db.profile.animations
		local personal = db.profile.animationsPersonal
		local oldDefaults = {
			{ animations, "ability", "fountain" },
			{ animations, "crit", "verticalUp" },
			{ animations, "miss", "verticalUp" },
			{ animations, "autoattack", "fountain" },
			{ animations, "autoattackcrit", "verticalUp" },
			{ personal, "normal", "rainfall" },
			{ personal, "crit", "verticalUp" },
			{ personal, "miss", "verticalUp" },
		}
		for _, entry in ipairs(oldDefaults) do
			local group = entry[1]
			if type(group) == "table" and group[entry[2]] == entry[3] then
				group[entry[2]] = "classic"
				changed = true
			end
		end
		saved.classicDamageAnims = true
	end

	return changed
end

NameplateSCT.applyDefaultChanges = applyDefaultChanges

function NameplateSCT:ConvertDB()
	if type(NameplateSCT.db.profile.strata.offTarget) == "string" then
		for k, v in ipairs(STRATAS) do
			if (v == NameplateSCT.db.profile.strata.offTarget) then
				NameplateSCT.db.profile.strata.offTarget = k
			end
		end
	end
	if type(NameplateSCT.db.profile.strata.target) == "string" then
		for k, v in ipairs(STRATAS) do
			if (v == NameplateSCT.db.profile.strata.target) then
				NameplateSCT.db.profile.strata.target = k
			end
		end
	end
end

function NameplateSCT:OnInitialize()
	-- setup db
	self.db = LibStub("AceDB-3.0"):New("NameplateSCTDB", defaults, true)
	self.migratedSettings = migrateSettingsToProfile(self.db, "NameplateSCTDB")
	self.defaultsUpdated = applyDefaultChanges(self.db, "NameplateSCTDB")

	-- Adjust anything that was edited in the db to be correct
	self:ConvertDB()

	-- Shape fractions were registered from constants at chunk load; re-register from the
	-- live travel leaves now that the DB exists.
	self:RefreshShapeAnimations()

	-- setup chat commands
	self:RegisterChatCommand("nsct", "OpenMenu")

	-- setup menu
	self:RegisterMenu()

	-- Update Filters
	self:updateFilterTable(self.db.profile.filter)
	self:updateNPCFilterTable(self.db.profile.npcFilter)

	-- if the addon is turned off in db, turn it off
	if (self.db.profile.enabled == false) then
		self:Disable()
	end

	-- First login on a new version: Settings owns the What's New window. It is scheduled
	-- a couple of seconds after load so it never fights the login screen, and skipped
	-- cleanly in combat lockdown (the seen-version write happens inside the popup, so a
	-- skipped show simply retries next login). whatsNewSeenVersion is a runtime key,
	-- like lastDiagnostics, and deliberately has no defaults leaf or control.
	local profile = self.db.profile
	local metaOk, version = pcall(GetAddOnMetadata or (C_AddOns and C_AddOns.GetAddOnMetadata),
		"NameplateSCT", "Version")
	if profile.enabled and profile.showWhatsNew and metaOk and version and version ~= ""
		and profile.whatsNewSeenVersion ~= version
		and C_Timer and C_Timer.After then
		C_Timer.After(2.0, function()
			if InCombatLockdown and InCombatLockdown() then return end
			-- Guarded: a popup failure must never break login flow. Seen-version is only
			-- written after a successful show, so the next login simply retries.
			if type(NameplateSCT.showWhatsNewPopup) == "function" then
				pcall(NameplateSCT.showWhatsNewPopup, false)
			end
		end)
	end
end

-- AceEvent provides RegisterEvent and RegisterMessage but no unit-filtered variant, so
-- that registration needs a plain frame. The previous attempt went through the addon
-- object inside a pcall, failed silently, and never registered anything.
function NameplateSCT:RegisterCastAttribution()
	local castFrame = self.castFrame
	if not castFrame then
		castFrame = CreateFrame("Frame")
		castFrame:SetScript("OnEvent", function(_, event, ...)
			if event == "UNIT_SPELLCAST_SENT" then
				NameplateSCT:UNIT_SPELLCAST_SENT(event, ...)
			elseif event == "UNIT_SPELLCAST_START" then
				NameplateSCT:UNIT_SPELLCAST_START(event, ...)
			elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
				NameplateSCT:UNIT_SPELLCAST_CHANNEL_START(event, ...)
			elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
				NameplateSCT:UNIT_SPELLCAST_CHANNEL_STOP(event, ...)
			elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
				NameplateSCT:UNIT_SPELLCAST_FAILED(event, ...)
			else
				NameplateSCT:UNIT_SPELLCAST_SUCCEEDED(event, ...)
			end
		end)
		self.castFrame = castFrame
	end

	local unitEvents = {
		"UNIT_SPELLCAST_SENT",
		"UNIT_SPELLCAST_START",
		"UNIT_SPELLCAST_CHANNEL_START",
		"UNIT_SPELLCAST_CHANNEL_STOP",
		"UNIT_SPELLCAST_SUCCEEDED",
		"UNIT_SPELLCAST_FAILED",
		"UNIT_SPELLCAST_INTERRUPTED",
	}
	for _, ev in ipairs(unitEvents) do
		local ok = pcall(castFrame.RegisterUnitEvent, castFrame, ev, "player", "pet")
		if not ok then
			pcall(castFrame.RegisterEvent, castFrame, ev)
		end
	end
end

function NameplateSCT:OnEnable()
	playerGUID = UnitGUID("player")

	self:RegisterEvent("NAME_PLATE_UNIT_ADDED")
	self:RegisterEvent("NAME_PLATE_UNIT_REMOVED")

	if hasCombatRestrictions then
		-- Restricted client (Forever / Midnight): UNIT_COMBAT is the only permitted
		-- damage source. Attribution comes from the player's own casts, auto-attack state,
		-- and player-filtered unit auras.
		self:RegisterEvent("UNIT_COMBAT")
		self:RegisterEvent("PLAYER_ENTER_COMBAT")
		self:RegisterEvent("PLAYER_LEAVE_COMBAT")
		-- Your own swing, timestamped by the client's swing timer. Without it a white hit on
		-- your target cannot be told apart from another player's swing on the same mob.
		pcall(self.RegisterEvent, self, "PLAYER_SWING")
		-- The client's pushed answer to the same range check the fallback polls, for swing
		-- types whose range check is enabled above. Purely an optimization: absent on a
		-- client that does not offer it, the poll below still answers.
		pcall(self.RegisterEvent, self, "PLAYER_SWING_RANGE_UPDATE")
		-- Mirror Blizzard_SwingTimer, which enables the range check before it ever polls
		-- IsTargetWithinSwingRange (UpdateRangeCheckRegistration): the poll only answers
		-- for enabled swing types, and the beat fallback below relies on that answer.
		if C_SwingTimer and C_SwingTimer.EnableRangeCheck then
			for swingKind = 0, 2 do
				pcall(C_SwingTimer.EnableRangeCheck, swingKind, true)
			end
		end
		self:RegisterEvent("START_AUTOREPEAT_SPELL")
		self:RegisterEvent("STOP_AUTOREPEAT_SPELL")
		self:RegisterEvent("PLAYER_TARGET_CHANGED")
		self:RegisterEvent("PLAYER_REGEN_ENABLED")
		self:RegisterEvent("PLAYER_DEAD")
		self:RegisterCastAttribution()
	else
		pcall(self.RegisterEvent, self, "COMBAT_LOG_EVENT_UNFILTERED")
	end

	self:RegisterEvent("PLAYER_ENTERING_WORLD")
	pcall(self.RegisterEvent, self, "SETTINGS_LOADED")
	self:RegisterEvent("ADDON_LOADED")
	-- Re-assert the Blizzard-text setting when the game's own options or another addon try to turn it back on.
	self:RegisterEvent("CVAR_UPDATE")

	self.db.profile.enabled = true

	-- The dashboard reports whether the event source is actually subscribed, which is the
	-- difference between "no damage yet" and "nothing is listening".
	local diagnostics = self.diagnostics
	if diagnostics then
		diagnostics.registered = true
		diagnostics.startedAt = GetTime()
		diagnostics.event = hasCombatRestrictions and "UNIT_COMBAT" or "COMBAT_LOG_EVENT_UNFILTERED"
	end

	self:ApplyBlizzardFCT()
	scheduleBlizzardFCT(self)
end

function NameplateSCT:OnDisable()
	self:UnregisterAllEvents()
	if self.diagnostics then self.diagnostics.registered = false end

	if self.castFrame then
		self.castFrame:UnregisterAllEvents()
	end
	if self.ClearAttribution then
		self:ClearAttribution()
	elseif self.ClearHealAttribution then
		self:ClearHealAttribution()
	end

	for fontString, _ in pairs(animating) do
		recycleFontString(fontString)
	end

	self.db.profile.enabled = false

	-- Hand Blizzard's own text back: with the addon off, a muted client would leave the player
	-- with no numbers at all.
	self:ApplyBlizzardFCT()
end

---------------
-- ANIMATION --
---------------
local function verticalPath(elapsed, duration, distance)
	return 0, LibEasing.InQuad(elapsed, 0, distance, duration)
end

local function arcPath(elapsed, duration, xDist, yStart, yTop, yBottom)
	local x, y
	local progress = elapsed / duration

	x = progress * xDist

	-- progress 0 to 1
	-- at progress 0, y = yStart
	-- at progress 0.5 y = yTop
	-- at progress 1 y = yBottom

	-- -0.25a + .5b + yStart = yTop
	-- -a + b + yStart = yBottom

	-- -0.25a + .5b + yStart = yTop
	-- .5b + yStart - yTop = 0.25a
	-- 2b + 4yStart - 4yTop = a

	-- -(2b + 4yStart - 4yTop) + b + yStart = yBottom
	-- -2b - 4yStart + 4yTop + b + yStart = yBottom
	-- -b - 3yStart + 4yTop = yBottom

	-- -3yStart + 4yTop - yBottom = b

	-- 2(-3yStart + 4yTop - yBottom) + 4yStart - 4yTop = a
	-- -6yStart + 8yTop - 2yBottom + 4yStart - 4yTop = a
	-- -2yStart + 4yTop - 2yBottom = a

	-- -3yStart + 4yTop - yBottom = b
	-- -2yStart + 4yTop - 2yBottom = a

	local a = -2 * yStart + 4 * yTop - 2 * yBottom
	local b = -3 * yStart + 4 * yTop - yBottom

	y = -a * math.pow(progress, 2) + b * progress + yStart

	return x, y
end

local function powSizing(elapsed, duration, start, middle, finish)
	local size = finish
	if (elapsed < duration) then
		if (elapsed / duration < 0.5) then
			size = LibEasing.OutQuint(elapsed, start, middle - start, duration / 2)
		else
			size = LibEasing.InQuint(elapsed - elapsed / 2, middle, finish - middle, duration / 2)
		end
	end
	return size
end

-- CSS linear() points
local linearPoints = {
	{ 0,     0 },
	{ 0.036, 0.21 },
	{ 0.074, 0.402 },
	{ 0.113, 0.568 },
	{ 0.153, 0.711 },
	{ 0.173, 0.772 },
	{ 0.194, 0.83 },
	{ 0.215, 0.882 },
	{ 0.237, 0.929 },
	{ 0.259, 0.97 },
	{ 0.282, 1.008 },
	{ 0.306, 1.04 },
	{ 0.33,  1.067 },
	{ 0.349, 1.084 },
	{ 0.369, 1.099 },
	{ 0.389, 1.111 },
	{ 0.41,  1.12 },
	{ 0.432, 1.127 },
	{ 0.454, 1.13 },
	{ 0.477, 1.132 },
	{ 0.501, 1.13 },
	{ 0.54,  1.124 },
	{ 0.585, 1.111 },
	{ 0.629, 1.095 },
	{ 0.755, 1.044 },
	{ 0.795, 1.03 },
	{ 0.832, 1.019 },
	{ 0.873, 1.01 },
	{ 0.913, 1.004 },
	{ 0.954, 1.001 },
	{ 1,     1 }
}

local function GetLinearEasing(p)
	if p <= 0 then return linearPoints[1][2] end
	if p >= 1 then return linearPoints[#linearPoints][2] end

	for i = 1, #linearPoints - 1 do
		local p1 = linearPoints[i]
		local p2 = linearPoints[i + 1]
		if p >= p1[1] and p < p2[1] then
			local percent = (p - p1[1]) / (p2[1] - p1[1])
			return p1[2] + (p2[2] - p1[2]) * percent
		end
	end
	return linearPoints[#linearPoints][2]
end

-- Caching rule for restricted clients: only the *plain answer* is ever cached. A secret
-- or refused value is converted to a safe boolean by safeUnitIsUnit / safeUnitIsDead and
-- that boolean is what gets stored, so no secret is held, compared, concatenated or
-- formatted later. The short TTL means a cached answer cannot outlive a restriction change.
local TARGET_CACHE_SECONDS = 0.2
local DEAD_CACHE_SECONDS = 0.25

---@param fontString NameplateSCTFontString
---@param now number
---@return boolean?
local function fontStringTargetState(fontString, now)
	if fontString.targetCheckedAt and (now - fontString.targetCheckedAt) < TARGET_CACHE_SECONDS then
		return fontString.targetValue
	end
	-- safeUnitIsUnit yields a plain boolean: a secret answer never reaches this cache.
	local isTarget = safeUnitIsUnit(fontString.unit, "target")
	fontString.targetCheckedAt = now
	fontString.targetValue = isTarget
	return isTarget
end

---@param fontString NameplateSCTFontString
---@param now number
---@return boolean?
local function fontStringDeadState(fontString, now)
	if fontString.deadCheckedAt and (now - fontString.deadCheckedAt) < DEAD_CACHE_SECONDS then
		return fontString.deadValue
	end
	-- same contract: the refused/secrets case collapses to false before it is stored
	local isDead = safeUnitIsDead(fontString.unit)
	fontString.deadCheckedAt = now
	fontString.deadValue = isDead
	return isDead
end

local function AnimationOnUpdate()
	if (next(animating)) then
		local now = GetTime()
		local profile = NameplateSCT.db.profile
		local targetStrataName = NameplateSCT:GetStrata(profile.strata.target)
		local offTargetStrataKey = profile.strata.offTarget
		if profile.modOffTargetStrata then
			-- Keep off-target text one layer under the target's, whatever the
			-- explicit off-target setting says.
			local targetStrataNum = tonumber(profile.strata.target) or 1
			offTargetStrataKey = math.max(1, targetStrataNum - 1)
		end
		local offTargetStrataName = NameplateSCT:GetStrata(offTargetStrataKey)
		local defaultAlpha = profile.formatting.alpha
		local useOffTarget = profile.useOffTargetAppearance
		local offTargetAlpha = profile.offTargetFormatting.alpha
		local useShadow = profile.textShadow

		for fontString, _ in pairs(animating) do
			local duration = fontString.animatingDuration
			local elapsed = now - fontString.animatingStartTime
			if (not duration) or duration <= 0 or elapsed > duration then
				-- the animation is over (a zero duration would divide by zero below)
				recycleFontString(fontString)
			elseif (not fontString.preview and fontStringDeadState(fontString, now) and fontString.unit ~= "player")
				or not fontString.anchorFrame or not fontString.anchorFrame:IsShown()
			then
				recycleFontString(fontString)
			else
				if not fontString.unit then
					fontString.unit = "player"
				end

				-- Preview samples skip target/dead/strata handling entirely: their stage
				-- owns placement and layering, the unit caches are combat state they must
				-- not pollute, and SetFrameStrata on the cell could drop the preview behind
				-- the window chrome (self-target / modOffTargetStrata profiles).
				local frame = fontString:GetParent()
				local isTarget = false
				if not fontString.preview then
					-- Both queries are restricted on Forever and raise there, so they are cached:
					-- asking UnitIsUnit/UnitIsDead for every number on every frame was the hottest
					-- path in the addon.
					isTarget = fontStringTargetState(fontString, now)

					-- frame level: only when it actually changes
					local strataRequired = isTarget and targetStrataName or offTargetStrataName
					if fontString.strata ~= strataRequired then
						frame:SetFrameStrata(strataRequired)
						fontString.strata = strataRequired
					end
				end

				-- alpha
				local startAlpha = (useOffTarget and not isTarget and fontString.unit ~= "player")
					and offTargetAlpha or defaultAlpha

				local alpha
				if fontString.usesLibAnimate then
					-- Stagger ghost suppression: during a classic stagger delay the driver has
					-- already applied kf1 once (faint) and does not reapply during the delay
					-- (verified in driver source), so holding alpha at 0 here removes the
					-- ghost until the run starts. Previews never delay, unaffected.
					if fontString.animDelay and elapsed < fontString.animDelay and not fontString.preview then
						fontString:SetAlpha(0)
						-- The driver writes nothing during the delay, so it cannot dim the
						-- linked shadow either: hold it invisible with the number.
						if fontString.shadow then fontString.shadow:SetAlpha(0) end
					end
					-- Preview numbers parent to their stage cell, not a pooled frame: never
					-- fade the cell (and its label) with the sample's alpha.
					if frame and not fontString.preview and fontString.parentAlpha ~= startAlpha then
						frame:SetAlpha(startAlpha)
						fontString.parentAlpha = startAlpha
					end
				else
					if fontString.animation == "classicnumbers" then
						if elapsed / duration < 0.3 then
							alpha = LibEasing.OutQuint(elapsed, 0, startAlpha, duration * 0.3)
						else
							alpha = LibEasing.InExpo(elapsed, startAlpha, -startAlpha, duration)
						end
					else
						alpha = LibEasing.InExpo(elapsed, startAlpha, -startAlpha, duration)
					end
					if alpha > 1 then alpha = 1 elseif alpha < 0 then alpha = 0 end -- avoid rare occurences of eg: 1.0003 from the Lib being used to set Alpha
					fontString:SetAlpha(alpha)
				end

				-- sizing (skipped for every LibAnimate-driven number: its keyframes carry
				-- the pop as scale, and running the SetTextHeight ramp as well would
				-- double-drive the number and desync its sibling shadow)
				if (fontString.pow and not fontString.critScaled and not fontString.usesLibAnimate) then
					local iconScale = NameplateSCT.db.profile.iconScale
					local height = fontString.startHeight
					if (elapsed < fontString.animatingDuration / 6) then
						fontString:SetText(fontString.NSCTText)
						local size = powSizing(elapsed, fontString.animatingDuration / 6, height / 2, height * 2, height)
						fontString:SetTextHeight(size)
						-- The shadow is a separate FontString and does not inherit the
						-- SetTextHeight pop: resize it to the exact same ramp value or it
						-- lags the number on crit/miss/dodge/parry pops. Only the font is
						-- touched (no re-anchor / alpha / text churn per frame).
						if useShadow then
							sizeShadowToHeight(fontString, size, profile)
						end
						if fontString.icon then
							if MSQ and NameplateSCT.db.profile.enableMSQ then
								fontString.icon.button:SetSize(size * iconScale, size * iconScale)
							else
								fontString.icon:SetSize(size * iconScale, size * iconScale)
							end
						end
					else
						fontString.pow = nil
						-- Restore the FONT rather than pinning the measured height:
						-- SetTextHeight would freeze the glyphs at the string's line box while
						-- the shadow, sized from NSCTFontSize, keeps the font's own metrics.
						fontString:SetFont(getFontPath(NameplateSCT.db.profile.font), fontString.NSCTFontSize,
							NameplateSCT.db.profile.fontFlag)
						applyShadow(fontString)
						fontString:SetText(fontString.NSCTText)
						if fontString.icon then
							if MSQ and NameplateSCT.db.profile.enableMSQ then
								fontString.icon.button:SetSize(height * iconScale, height * iconScale)
							else
								fontString.icon:SetSize(height * iconScale, height * iconScale)
							end
						end
					end
				end

				-- Shadows: LibAnimate numbers are shadowed by the driver itself in the
				-- same write (linkShadow), so here only its live link is refreshed; the
				-- LEGACY height pop is mirrored directly.
				if fontString.usesLibAnimate then
					ANIM_CONST.refreshShadowLink(fontString, profile)
				elseif useShadow then
					syncShadow(fontString, profile)
				end

				-- position
				if not fontString.usesLibAnimate then
					local progress = math.min(math.max(elapsed / duration, 0), 1)
					local xOffset, yOffset = 0, 0
					if (fontString.animation == "verticalUp") then
						xOffset, yOffset = verticalPath(elapsed, fontString.animatingDuration, fontString.distance)
					elseif (fontString.animation == "verticalDown") then
						xOffset, yOffset = verticalPath(elapsed, fontString.animatingDuration, -fontString.distance)
					elseif (fontString.animation == "zoom" or fontString.animation == "bounce") then
						-- LibAnimate-absent fallback: plain rise (the pop/bounce identity needs
						-- the library; lifetime and alpha still behave).
					_, yOffset = verticalPath(elapsed, fontString.animatingDuration, fontString.distance)
					elseif (fontString.animation == "drift" or fontString.animation == "jackpot") then
						-- LibAnimate-absent fallback: plain rise (their catalogue identities
						-- need the library; lifetime and alpha still behave).
						_, yOffset = verticalPath(elapsed, fontString.animatingDuration, fontString.distance)
					elseif (fontString.animation == "shake") then
						-- Fallback-only centred shake at the legacy 15px deflection.
						xOffset = math.sin(progress * math.pi * 2 * 3) * (1 - progress) * 15
						_, yOffset = verticalPath(elapsed, fontString.animatingDuration, fontString.distance)
					elseif (fontString.animation == "fountain") then
						xOffset, yOffset = arcPath(elapsed, fontString.animatingDuration, fontString.arcXDist, 0,
							fontString.arcTop, fontString.arcBottom)
					elseif (fontString.animation == "rainfall") then
						_, yOffset = verticalPath(elapsed, fontString.animatingDuration, -fontString.distance)
						xOffset = fontString.rainfallX
						yOffset = yOffset + fontString.rainfallStartY
					elseif (fontString.animation == "fireworks") then
						-- Fireworks effect: radiates outward from the configured starting radius circle
						local angle = fontString.fireworksAngle or (math.random() * 2 * math.pi)
						-- Use custom linear() easing function
						local easedProgress = GetLinearEasing(progress)
						local distance = (fontString.fireworksDistance or 100) * easedProgress

						-- Get the configured starting radius
						local startRadius = profile.animations.fireworksRadius
						xOffset = (startRadius + distance) * math.cos(angle)
						yOffset = (startRadius + distance) * math.sin(angle)
					elseif (fontString.animation == "arc") then
						-- Rises like the vertical style while sweeping out to one side.
						local direction = fontString.trajectoryDirection or 1
						_, yOffset = verticalPath(elapsed, fontString.animatingDuration, fontString.distance)
						xOffset = direction *
							LibEasing.OutQuint(elapsed, 0, fontString.arcSweep, fontString.animatingDuration)
					elseif (fontString.animation == "sway") then
						-- Rises while drifting out to one side and back.
						local direction = fontString.trajectoryDirection or 1
						_, yOffset = verticalPath(elapsed, fontString.animatingDuration, fontString.distance)
						xOffset = direction * math.sin(progress * math.pi) * fontString.swayWidth
					elseif (fontString.animation == "wave") then
						-- Rises while oscillating through a couple of lateral passes.
						local direction = fontString.trajectoryDirection or 1
						_, yOffset = verticalPath(elapsed, fontString.animatingDuration, fontString.distance)
						xOffset = direction * math.sin(progress * math.pi * 2.5) * fontString.waveWidth *
							(1 - progress * ANIM_CONST.waveDecay)
					elseif (fontString.animation == "classic") then
						xOffset = fontString.classicLaneX or 0
						yOffset = (fontString.classicLaneY or 0) +
							fontString.distance * (elapsed / fontString.animatingDuration)
					elseif (fontString.animation == "classicnumbers") then
						xOffset = fontString.classicLaneX or 0
						if fontString.classicCrit then
							yOffset = fontString.classicLaneY or 0
						else
							yOffset = (fontString.classicLaneY or 0) +
								LibEasing.OutQuad(elapsed, 0, fontString.distance, duration)
						end
						-- elseif (fontString.animation == "shake") then
						-- TODO
					end

					if fontString.animation == "fireworks" then
						-- -- Fireworks effect ignores global offset and random jitter, always relative to center
						fontString:SetPoint("CENTER", fontString.anchorFrame, "CENTER", xOffset, yOffset)
					elseif fontString.screenMode then
						-- Screen mode: the anchor is already the configured area, so only the
						-- jitter applies.
						fontString:SetPoint("CENTER", fontString.anchorFrame, "CENTER",
							xOffset + randomOffset.x[fontString],
							yOffset + randomOffset.y[fontString])
					else
						if fontString.unit == "player" then -- player frame
							fontString:SetPoint("CENTER", fontString.anchorFrame, "CENTER",
								profile.xOffsetPersonal + xOffset + randomOffset.x[fontString],
								profile.yOffsetPersonal + yOffset + randomOffset.y[fontString]) -- Only allows for adjusting vertical offset
						else                                                                 -- nameplate frames
							fontString:SetPoint("CENTER", fontString.anchorFrame, "CENTER",
								profile.xOffset + xOffset + randomOffset.x[fontString],
								profile.yOffset + yOffset + randomOffset.y[fontString])
						end
					end
				end
			end
		end
		if MSQ and profile.enableMSQ and profile.showIcon and NameplateSCT.frame.MSQGroup then
			NameplateSCT.frame.MSQGroup:ReSkin()
		end
	else
		-- nothing in the animation list, so just kill the onupdate
		NameplateSCT.frame:SetScript("OnUpdate", nil)
	end
end

local arcDirection = 1

NameplateSCT.classicGroupScratch = NameplateSCT.classicGroupScratch or {}
---@param a NameplateSCTFontString
---@param b NameplateSCTFontString
---@return boolean
NameplateSCT.classicSortDesc = NameplateSCT.classicSortDesc or function(a, b)
	return (a.classicSpawnOrder or 0) > (b.classicSpawnOrder or 0)
end
NameplateSCT.libAnimateOpts = NameplateSCT.libAnimateOpts or {
	anchorPoint = "CENTER",
	anchorRelativePoint = "CENTER",
}

-- Measured text-box extremes of a classic group: the tallest font height and the
-- widest text. Width prefers the captured GetStringWidth (textWidth); when that is
-- missing it falls back to the longest line at 0.6em per character. A secret amount is
-- still a string to type(), so it is never concatenated or length-counted here -- only
-- plain text is measured, exactly like textWidth's capture in DisplayText.
---@param group NameplateSCTFontString[]
---@param countTotal integer
---@return number maxHeight, number maxWidth
local function classicTextExtent(group, countTotal)
	local maxHeight, maxWidth, fallbackWidth = 20, 0, 0
	for i = 1, countTotal do
		local fs = group[i]
		local sz = math.max(tonumber(fs.NSCTFontSize) or 20, tonumber(fs.startHeight) or 20)
		if sz > maxHeight then maxHeight = sz end
		local width = tonumber(fs.textWidth) or 0
		if width > maxWidth then maxWidth = width end
		local text = fs.NSCTText
		if type(text) == "string" and canaccessvalue(text) and not isSecretValue(text) then
			local longest = 0
			for line in (text .. "\n"):gmatch("(.-)\n") do
				if #line > longest then longest = #line end
			end
			local lineWidth = longest * sz * 0.6
			if lineWidth > fallbackWidth then fallbackWidth = lineWidth end
		end
	end
	if maxWidth <= 0 then
		maxWidth = math.max(maxHeight, fallbackWidth)
	end
	return maxHeight, maxWidth
end

-- Places a classic group on the diamond pattern (slot k around the anchor, repeated in
-- wider rings past the pattern, the ring itself scaling the step so later rings stay
-- clear of inner ones). Running numbers slide to their new slot instead of jumping; the
-- just-spawned number is pinned to its slot so it never slides against itself.
---@param group NameplateSCTFontString[]
---@param countTotal integer
---@param newFontString NameplateSCTFontString?
---@param widthStep number
---@param heightStep number
---@param slideDuration number
local function placeClassicDiamond(group, countTotal, newFontString, widthStep, heightStep, slideDuration)
	local libAnimate = NameplateSCT.libAnimate
	local pattern = ANIM_CONST.classicPattern
	for slot = 1, countTotal do
		local index = slot - 1
		local patternIndex = (index % #pattern) + 1
		local ring = math.floor(index / #pattern)
		local point = pattern[patternIndex]
		local scale = 1 + ring * ANIM_CONST.classicRingScale
		local item = group[slot]
		local targetX = point[1] * widthStep * scale
		local targetY = point[2] * heightStep * scale
		if item ~= newFontString and (item.classicLaneX ~= targetX or item.classicLaneY ~= targetY) then
			item.classicLaneX = targetX
			item.classicLaneY = targetY
			if item.usesLibAnimate and libAnimate and libAnimate:IsAnimating(item) then
				libAnimate:SlideAnchor(item,
					(item.classicBaseX or 0) + targetX,
					(item.classicBaseY or 0) + targetY, slideDuration)
			end
		elseif item == newFontString then
			item.classicLaneX = targetX
			item.classicLaneY = targetY
		end
	end
end

---@param anchorFrame any
---@param style string
---@param newFontString NameplateSCTFontString?
function NameplateSCT:LayoutClassicGroup(anchorFrame, style, newFontString)
	if not anchorFrame then return end

	local group = self.classicGroupScratch
	if not group then
		group = {}
		self.classicGroupScratch = group
	end
	local countTotal = 0
	for activeFs, _ in pairs(animating) do
		if activeFs.anchorFrame == anchorFrame and activeFs.animation == style then
			countTotal = countTotal + 1
			group[countTotal] = activeFs
		end
	end
	if countTotal == 0 then return end

	if countTotal > 1 then
		table.sort(group, self.classicSortDesc)
	end

	-- Roster caps: when a style's cap is set, the oldest numbers (the tail of the
	-- newest-first group past the cap) are recycled before layout, so the count
	-- on screen never exceeds the cap. 0 means unlimited. The just-spawned number
	-- is pinned to the front of the group so it always survives the trim and is
	-- laid out this pass, whatever its spawn-order rank.
	local cap = 0
	if style == "classicnumbers" then
		cap = tonumber(self.db and self.db.profile.animations.classicNumbersMaxNumbers) or 0
	elseif style == "classic" then
		cap = tonumber(self.db and self.db.profile.animations.classicMaxNumbers) or 0
	end
	cap = math.floor(cap)
	if cap > 0 and countTotal > cap then
		if newFontString and group[1] ~= newFontString then
			for i = 1, countTotal do
				if group[i] == newFontString then
					table.remove(group, i)
					table.insert(group, 1, newFontString)
					break
				end
			end
		end
		for i = countTotal, cap + 1, -1 do
			recycleFontString(group[i])
			group[i] = nil
		end
		countTotal = cap
	end

	if style == "classicnumbers" then
		-- ClassicNumbers' own cluster layout (GetLayoutShapeOffset "diamond"): slot k
		-- sits on a diamond pattern around the anchor, repeated in wider rings past the
		-- pattern, stepped by the measured text box instead of a fixed 68px column.
		local spacingScale = math.min(2, math.max(0.4, tonumber(self.db.profile.animations.classicSpacingScale) or 0.8))
		local maxHeight, maxWidth = classicTextExtent(group, countTotal)

		-- The original's shape maths: steps from the measured text box, scaled by the
		-- spacing slider (0.8 is the original's own spacing), with its absolute floors.
		-- Width bases on the larger of the measured width and the height, so a tall
		-- glyph set can never squeeze numbers onto each other.
		local stepBase = math.max(maxWidth, maxHeight)
		local widthStep = math.max(ANIM_CONST.classicMinWidthStep, stepBase * ANIM_CONST.classicWidthFactor)
			* ANIM_CONST.classicWidthInset * (spacingScale / 0.7)
		local heightStep = math.max(ANIM_CONST.classicMinHeightStep, maxHeight * ANIM_CONST.classicHeightFactor)
			* ANIM_CONST.classicHeightInset * (spacingScale / 0.7)
		placeClassicDiamond(group, countTotal, newFontString, widthStep, heightStep, 0.14)
	elseif style == "classic" then
		-- The classic preset scatters rapid hits into the diamond ClassicFCT draws
		-- (same pattern, wider slots) instead of one column, so numbers never overlap.
		-- Its own spacing slider (default 1.0) widens or tightens the whole pile.
		local spacingScale = math.min(2, math.max(0.4, tonumber(self.db.profile.animations.classicStackSpacing) or 1))
		local maxHeight, maxWidth = classicTextExtent(group, countTotal)
		local stepBase = math.max(maxWidth, maxHeight)
		local widthStep = math.max(ANIM_CONST.classicStackMinWidth, stepBase * ANIM_CONST.classicStackWidth)
			* spacingScale
		local heightStep = math.max(ANIM_CONST.classicStackMinHeight, maxHeight * ANIM_CONST.classicStackHeight)
			* spacingScale
		placeClassicDiamond(group, countTotal, newFontString, widthStep, heightStep, 0.12)
	end

	-- Clear scratch references so recycled FontStrings are never pinned here.
	for i = 1, countTotal do
		group[i] = nil
	end
end

---@param fontString NameplateSCTFontString
---@param animName string
---@param offsetX number
---@param offsetY number
---@param delay number?
---@param onFinished fun(frame: Frame)?
---@param durationOverride number?
---@param distanceOverride number?
---@return boolean
function NameplateSCT:StartLibAnimate(fontString, animName, offsetX, offsetY, delay, onFinished, durationOverride, distanceOverride)
	local libAnimate = self.libAnimate
	if not libAnimate then return false end
	fontString:ClearAllPoints()
	fontString:SetPoint("CENTER", fontString.anchorFrame, "CENTER", offsetX, offsetY)
	local opts = self.libAnimateOpts
	if not opts then
		opts = { anchorPoint = "CENTER", anchorRelativePoint = "CENTER" }
		self.libAnimateOpts = opts
	end
	opts.delay = delay or 0
	-- A stagger delay comes out of the same lifetime: recycle still happens at
	-- animatingDuration, so the visible run shortens instead of overrunning it.
	-- Chain stages (miss attention) pass explicit durations that sum to it instead.
	opts.duration = durationOverride or math.max(0.05, fontString.animatingDuration - (delay or 0))
	opts.distance = distanceOverride or fontString.distance
	opts.onFinished = onFinished
	opts.anchorRelativeTo = fontString.anchorFrame --[[@as ScriptRegion?]]
	opts.anchorX = offsetX
	opts.anchorY = offsetY
	libAnimate:Animate(fontString, animName, opts)
	opts.anchorRelativeTo = nil
	opts.delay = nil
	opts.onFinished = nil
	fontString.usesLibAnimate = true
	-- LibAnimate applies the first keyframe synchronously. Hand the shadow to that same
	-- state so the driver writes both regions from one eased value on every frame after,
	-- instead of us sampling the number back a pass later (which trailed by a frame
	-- whenever our OnUpdate ran before the driver's).
	linkShadow(fontString)
	return true
end

-- Miss attention chain for LibAnimate styles: hold-alpha entrance (60%) -> catalogue
-- headShake (15%, 8px) -> catalogue fadeOut (25%), chained via onFinished. Stage
-- durations sum to animatingDuration exactly (fade takes the remainder), and a
-- Stop-on-recycle never fires onFinished (driver source), so recycling abandons the
-- chain cleanly. Stages 2-3 anchor at base + the entrance's end offset (last
-- keyframe fractions x spawn distance, computed at dispatch), so motion is
-- continuous across transitions instead of teleporting back to base.
function NameplateSCT:StartMissChain(fontString, missName, offsetX, offsetY)
	local duration = fontString.animatingDuration
	local entranceDuration = duration * 0.6
	local shakeDuration = duration * 0.15
	local fadeDuration = duration - entranceDuration - shakeDuration
	fontString.missBaseX = offsetX
	fontString.missBaseY = offsetY
	-- Anchor continuity: the entrance ends at base + (last keyframe fractions x the
	-- distance used for this spawn), so stages 2 and 3 anchor THERE, not at base —
	-- re-anchoring at base would teleport the number back by up to the full travel.
	local endX, endY = offsetX, offsetY
	local libAnimate = self.libAnimate
	if libAnimate and libAnimate.GetAnimationInfo then
		local def = libAnimate:GetAnimationInfo(missName)
		local lastKf = def and def.keyframes and def.keyframes[#def.keyframes]
		if lastKf then
			endX = offsetX + (lastKf.translateX or 0) * fontString.distance
			endY = offsetY + (lastKf.translateY or 0) * fontString.distance
		end
	end
	fontString.missEndX = endX
	fontString.missEndY = endY
	-- Generation guard: a deferred transition must never land on a recycled/reused
	-- FontString (its timer can outlive the number). The token increments per chain
	-- spawn and is cleared on recycle; stale transitions drop silently.
	fontString.missToken = (fontString.missToken or 0) + 1
	local token = fontString.missToken

	-- Stage transitions defer one frame: starting the next stage inside onFinished
	-- trips a LibAnimate pool interaction (Stop releases the completed state, Animate
	-- immediately re-pops the same pooled table, and the driver's identity check then
	-- releases the NEW state). Deferring past that check is exact-safe; the ≤1-frame
	-- slip per transition is absorbed by recycle-at-duration (alpha is ~0 by then).
	local function defer(fn)
		local timer = _G.C_Timer
		if timer and timer.After then
			timer.After(0, fn)
		else
			fn()
		end
	end
	local function guarded(fn)
		defer(function()
			if animating[fontString] and fontString.missToken == token then fn() end
		end)
	end
	local function startFade(frame)
		self:StartLibAnimate(frame --[[@as NameplateSCTFontString]], "fadeOut", fontString.missEndX, fontString.missEndY, nil, nil, fadeDuration)
	end
	local function startShake(frame)
		guarded(function()
			self:StartLibAnimate(frame, "headShake", fontString.missEndX, fontString.missEndY, nil,
				function(f2) guarded(function() startFade(f2) end) end, shakeDuration, 8)
		end)
	end
	return self:StartLibAnimate(fontString, missName, offsetX, offsetY, nil, startShake, entranceDuration)
end


-- Crit pop for a LibAnimate-driven number: the crit variant already carries the scale
-- pop, so this flags the legacy sizing block off and pops the icon with the scale-only
-- twin. The pop registration has no translate fields, so the driver never rewrites the
-- icon's anchors (DisplayText owns them); scale/anchor values are plain profile numbers.
function NameplateSCT:ApplyCritPop(fontString)
	if not fontString.pow or not fontString.usesLibAnimate then return end
	fontString.critScaled = true

	local icon = fontString.icon
	if not icon then return end
	local libAnimate = self.libAnimate
	if not libAnimate then return end

	local profile = self.db.profile
	local target = icon
	if MSQ and profile.enableMSQ and icon.button then
		target = icon.button
	end
	if not target:IsShown() then return end

	libAnimate:Animate(target, "nsctCritPopScale", {
		duration = math.max(0.05, fontString.animatingDuration - (fontString.animDelay or 0)),
		delay = fontString.animDelay or 0,
		distance = 0,
		anchorPoint = inversePositions[profile.iconPosition] or "LEFT",
		anchorRelativeTo = fontString,
		anchorRelativePoint = profile.iconPosition or "RIGHT",
		anchorX = profile.xOffsetIcon or 0,
		anchorY = profile.yOffsetIcon or 0,
	})
end


---@param fontString NameplateSCTFontString
---@param anchorFrame Frame|string?
---@param duration number
---@param animation string?
function NameplateSCT:Animate(fontString, anchorFrame, duration, animation)
	animation = animation or "verticalUp"
	-- A profile saved before a style was added or removed can still name one that no longer has
	-- a branch; fall back to the default vertical style instead of leaving the number still.
	if not animationValues[animation] then animation = "verticalUp" end
	-- Classic families get their own linger multiplier on top of the global speed, so they
	-- can be tuned to stay readable without slowing every other style. Read here (not in
	-- the layout) so combat, overkill, heals and the live preview all share one lifetime.
	if animation == "classic" or animation == "classicnumbers" then
		local linger = tonumber(self.db.profile.animations.classicLingerScale) or 1.25
		duration = duration * math.max(0.5, math.min(2.5, linger))
	end

	fontString.animation = animation
	fontString.trajectoryDirection = (math.random() < 0.5) and -1 or 1
	fontString.animatingDuration = math.max(duration or 1, 0.05)
	fontString.animatingStartTime = GetTime()
	fontString.anchorFrame = anchorFrame == "player" and UIParent or anchorFrame

	local baseX, baseY
	if fontString.screenMode then
		baseX, baseY = 0, 0
	elseif fontString.unit == "player" then
		baseX, baseY = self.db.profile.xOffsetPersonal, self.db.profile.yOffsetPersonal
	else
		baseX, baseY = self.db.profile.xOffset, self.db.profile.yOffset
	end

	local jitterX, jitterY = 0, 0
	if animation ~= "classic" and animation ~= "classicnumbers" then
		jitterX = NameplateSCT.db.profile.xVariance > 0 and
			math.random(-NameplateSCT.db.profile.xVariance, NameplateSCT.db.profile.xVariance) or 0
		jitterY = NameplateSCT.db.profile.yVariance > 0 and
			math.random(-NameplateSCT.db.profile.yVariance, NameplateSCT.db.profile.yVariance) or 0
	end
	if fontString.preview then
		-- Preview numbers are centred on their settings stage: profile offsets and
		-- jitter belong to combat placement and must not leak into the preview grid.
		baseX, baseY = 0, 0
		jitterX, jitterY = 0, 0
		fontString.unit = "player"
		fontString.screenMode = true
	end
	randomOffset.x[fontString] = jitterX
	randomOffset.y[fontString] = jitterY

	if (animation == "verticalUp") then
		fontString.distance = math.min(200, math.max(20, self.db.profile.animations.verticalDistance or ANIM_CONST.verticalDistance))
		if fontString.nsctKind == "miss" then
			self:StartMissChain(fontString, "nsctVerticalUpMiss", baseX + jitterX, baseY + jitterY)
		elseif self:StartLibAnimate(fontString, fontString.pow and "nsctVerticalUpCrit" or "nsctVerticalUp",
			baseX + jitterX, baseY + jitterY) then
			self:ApplyCritPop(fontString)
		end
	elseif (animation == "verticalDown") then
		fontString.distance = math.min(200, math.max(20, self.db.profile.animations.verticalDistance or ANIM_CONST.verticalDistance))
		if fontString.nsctKind == "miss" then
			self:StartMissChain(fontString, "nsctVerticalDownMiss", baseX + jitterX, baseY + jitterY)
		elseif self:StartLibAnimate(fontString, fontString.pow and "nsctVerticalDownCrit" or "nsctVerticalDown",
			baseX + jitterX, baseY + jitterY) then
			self:ApplyCritPop(fontString)
		end
	elseif (animation == "classic" or animation == "classicnumbers") then
		self.classicSpawnSeq = (self.classicSpawnSeq or 0) + 1
		fontString.classicSpawnOrder = self.classicSpawnSeq
		if animation == "classicnumbers" then
			fontString.classicCrit = fontString.pow and true or false
			fontString.distance = math.min(200, math.max(20, self.db.profile.animations.verticalDistance or ANIM_CONST.verticalDistance))
		else
			fontString.classicCrit = false
			fontString.distance = math.min(100, math.max(10, self.db.profile.animations.classicDistance or ANIM_CONST.classicDistance))
		end

		fontString.classicBaseX = baseX
		fontString.classicBaseY = baseY

		animating[fontString] = true
		self:LayoutClassicGroup(fontString.anchorFrame, animation, fontString)

		-- Misses on classic families intentionally get no attention chain: the group
		-- layout re-anchors running numbers (SlideAnchor), which would fight the
		-- chain's captured base anchors at stage transitions. Single-run as before.
		local animName
		if animation == "classic" then
			animName = fontString.pow and "nsctClassicRiseCrit" or "nsctClassicRise"
		elseif fontString.classicCrit then
			animName = "nsctClassicNumbersCrit"
		else
			animName = "nsctClassicNumbersNormal"
		end
		-- Stagger: each number already running on this anchor+style pushes this spawn
		-- back a step (capped: during the delay LibAnimate has already applied the first
		-- keyframe, so longer waits would ghost at the lane position).
		local queuePosition = 0
		for other, _ in pairs(animating) do
			if other ~= fontString and other.anchorFrame == fontString.anchorFrame
				and other.animation == animation then
				queuePosition = queuePosition + 1
			end
		end
		local delay = math.min(0.08, queuePosition * 0.035)
		fontString.animDelay = delay
		if self:StartLibAnimate(fontString, animName,
			baseX + (fontString.classicLaneX or 0),
			baseY + (fontString.classicLaneY or 0), delay) then
			self:ApplyCritPop(fontString)
		end
	elseif (animation == "arc") then
		fontString.distance = math.min(200, math.max(20, self.db.profile.animations.verticalDistance or ANIM_CONST.verticalDistance))
		fontString.arcSweep = math.min(120, math.max(0, self.db.profile.animations.arcSweep or ANIM_CONST.arcSweep))
		local arcBase = fontString.trajectoryDirection < 0 and "nsctArcLeft" or "nsctArcRight"
		if fontString.nsctKind == "miss" then
			self:StartMissChain(fontString, arcBase .. "Miss", baseX + jitterX, baseY + jitterY)
		elseif self:StartLibAnimate(fontString, arcBase .. (fontString.pow and "Crit" or ""), baseX + jitterX, baseY + jitterY) then
			self:ApplyCritPop(fontString)
		end
		-- Legacy trajectory in AnimationOnUpdate is fallback-only now (LibAnimate absent).
	elseif (animation == "sway") then
		fontString.distance = math.min(200, math.max(20, self.db.profile.animations.verticalDistance or ANIM_CONST.verticalDistance))
		fontString.swayWidth = math.min(80, math.max(0, self.db.profile.animations.swayWidth or ANIM_CONST.swayWidth))
		local swayBase = fontString.trajectoryDirection < 0 and "nsctSwayLeft" or "nsctSwayRight"
		if fontString.nsctKind == "miss" then
			self:StartMissChain(fontString, swayBase .. "Miss", baseX + jitterX, baseY + jitterY)
		elseif self:StartLibAnimate(fontString, swayBase .. (fontString.pow and "Crit" or ""), baseX + jitterX, baseY + jitterY) then
			self:ApplyCritPop(fontString)
		end
		-- Legacy trajectory in AnimationOnUpdate is fallback-only now (LibAnimate absent).
	elseif (animation == "wave") then
		fontString.distance = math.min(200, math.max(20, self.db.profile.animations.verticalDistance or ANIM_CONST.verticalDistance))
		fontString.waveWidth = math.min(80, math.max(0, self.db.profile.animations.waveWidth or ANIM_CONST.waveWidth))
		local waveBase = fontString.trajectoryDirection < 0 and "nsctWaveLeft" or "nsctWaveRight"
		if fontString.nsctKind == "miss" then
			self:StartMissChain(fontString, waveBase .. "Miss", baseX + jitterX, baseY + jitterY)
		elseif self:StartLibAnimate(fontString, waveBase .. (fontString.pow and "Crit" or ""), baseX + jitterX, baseY + jitterY) then
			self:ApplyCritPop(fontString)
		end
		-- Legacy trajectory in AnimationOnUpdate is fallback-only now (LibAnimate absent).
	elseif (animation == "zoom") then
		fontString.distance = math.min(200, math.max(20, self.db.profile.animations.verticalDistance or ANIM_CONST.verticalDistance))
		if fontString.nsctKind == "miss" then
			self:StartMissChain(fontString, "nsctZoomInMiss", baseX + jitterX, baseY + jitterY)
		elseif self:StartLibAnimate(fontString, fontString.pow and "nsctZoomInCrit" or "nsctZoomIn",
			baseX + jitterX, baseY + jitterY) then
			self:ApplyCritPop(fontString)
		end
	elseif (animation == "bounce") then
		fontString.distance = math.min(200, math.max(20, self.db.profile.animations.verticalDistance or ANIM_CONST.verticalDistance))
		if fontString.nsctKind == "miss" then
			self:StartMissChain(fontString, "nsctBounceInMiss", baseX + jitterX, baseY + jitterY)
		elseif self:StartLibAnimate(fontString, fontString.pow and "nsctBounceInCrit" or "nsctBounceIn",
			baseX + jitterX, baseY + jitterY) then
			self:ApplyCritPop(fontString)
		end
	elseif (animation == "drift") then
		fontString.distance = math.min(200, math.max(20, self.db.profile.animations.verticalDistance or ANIM_CONST.verticalDistance))
		if fontString.nsctKind == "miss" then
			self:StartMissChain(fontString, "nsctDriftUpMiss", baseX + jitterX, baseY + jitterY)
		elseif self:StartLibAnimate(fontString, fontString.pow and "nsctDriftUpCrit" or "nsctDriftUp",
			baseX + jitterX, baseY + jitterY) then
			self:ApplyCritPop(fontString)
		end
	elseif (animation == "shake") then
		fontString.distance = math.min(200, math.max(20, self.db.profile.animations.verticalDistance or ANIM_CONST.verticalDistance))
		if fontString.nsctKind == "miss" then
			self:StartMissChain(fontString, "nsctShakeMiss", baseX + jitterX, baseY + jitterY)
		elseif self:StartLibAnimate(fontString, fontString.pow and "nsctShakeCrit" or "nsctShake",
			baseX + jitterX, baseY + jitterY) then
			self:ApplyCritPop(fontString)
		end
	elseif (animation == "jackpot") then
		fontString.distance = math.min(200, math.max(20, self.db.profile.animations.verticalDistance or ANIM_CONST.verticalDistance))
		if fontString.nsctKind == "miss" then
			self:StartMissChain(fontString, "nsctJackpotMiss", baseX + jitterX, baseY + jitterY)
		elseif self:StartLibAnimate(fontString, fontString.pow and "nsctJackpotCrit" or "nsctJackpot",
			baseX + jitterX, baseY + jitterY) then
			self:ApplyCritPop(fontString)
		end

	elseif (animation == "fountain") then
		-- Fountain stays legacy by design: its per-spawn randoms (arcXDist/arcTop/arcBottom)
		-- cannot be bucketed without losing 50px+ of horizontal variance (see CHANGELOG).
		-- Spread scales every fountain magnitude (1.0 = the shipped behaviour exactly).
		local fountainSpread = math.min(2.5, math.max(0.25, self.db.profile.animations.fountainSpread or 1))
		fontString.arcTop = math.random(ANIM_CONST.arcYTopMin, ANIM_CONST.arcYTopMax) * fountainSpread
		fontString.arcBottom = -math.random(ANIM_CONST.arcYBottomMin, ANIM_CONST.arcYBottomMax) * fountainSpread
		fontString.arcXDist = arcDirection * math.random(ANIM_CONST.arcXMin, ANIM_CONST.arcXMax) * fountainSpread

		arcDirection = arcDirection * -1
	elseif (animation == "rainfall") then
		-- Fall centre is the leaf with the old spread (75 -> 50..100, exactly as before).
		local rainfallFall = math.min(200, math.max(20, self.db.profile.animations.rainfallFall or 75))
		fontString.distance = math.random(math.floor(rainfallFall * 2 / 3), math.ceil(rainfallFall * 4 / 3))
		fontString.rainfallX = math.random(-ANIM_CONST.rainfallXMax, ANIM_CONST.rainfallXMax)
		fontString.rainfallStartY = -math.random(ANIM_CONST.rainfallYStartMin, ANIM_CONST.rainfallYStartMax)
		if fontString.nsctKind == "miss" then
			self:StartMissChain(fontString, "nsctRainfallMiss",
				baseX + fontString.rainfallX + jitterX, baseY + fontString.rainfallStartY + jitterY)
		elseif self:StartLibAnimate(fontString, fontString.pow and "nsctRainfallCrit" or "nsctRainfall",
			baseX + fontString.rainfallX + jitterX,
			baseY + fontString.rainfallStartY + jitterY) then
			self:ApplyCritPop(fontString)
		end
	elseif (animation == "fireworks") then
		-- No miss chain here either: fireworks (and fountain below) stay on their exact
		-- legacy trajectories; kind threading does not change their paths.
		fontString.fireworksAngle = math.random() * 2 * math.pi
		-- Travel is the leaf's centre with the old spread (115 -> 80..150, as before).
		local fireworksTravel = math.min(300, math.max(40, self.db.profile.animations.fireworksTravel or 115))
		fontString.fireworksDistance = math.random(math.floor(fireworksTravel * 0.7), math.ceil(fireworksTravel * 1.3))
		-- elseif (animation == "shake") then
		--	 fontString.deflection = ANIMATION_SHAKE_DEFLECTION
		--	 fontString.numShakes = ANIMATION_SHAKE_NUM_SHAKES
	end

	animating[fontString] = true

	-- start onupdate if it's not already running
	if (NameplateSCT.frame:GetScript("OnUpdate") == nil) then
		NameplateSCT.frame:SetScript("OnUpdate", AnimationOnUpdate)
	end
end

------------
-- EVENTS --
------------

function NameplateSCT:NAME_PLATE_UNIT_ADDED(event, unitID)
	if event ~= "NAME_PLATE_UNIT_ADDED" or not unitID then return end

	-- Only a plain, readable GUID is ever recorded: the helper answers nil for a refused or
	-- secret unit token, so nothing secret reaches the caches below.
	local guid = safeUnitGUID(unitID)
	if not guid then return end

	unitToGuid[unitID] = guid
	guidToUnit[guid] = unitID
end

function NameplateSCT:NAME_PLATE_UNIT_REMOVED(event, unitID)
	if event ~= "NAME_PLATE_UNIT_REMOVED" or not unitID then return end

	local guid = unitToGuid[unitID]

	unitToGuid[unitID] = nil
	if guid and not isSecretValue(guid) then
		guidToUnit[guid] = nil
	end

	if self.ForgetUnitAttribution then
		self:ForgetUnitAttribution(unitID)
	end

	-- recycle any fontStrings attached to this unit
	for fontString, _ in pairs(animating) do
		if fontString.unit == unitID then
			recycleFontString(fontString)
		end
	end
end

-- Which switch governs a combat-log hit. The event name carries the kind, so the same table
-- serves both damage paths.
---@param clue string
---@return string
local function cleuCategory(clue)
	if string.find(clue, "SWING", 1, true) then return "showMeleeDamage" end
	if string.find(clue, "RANGE", 1, true) then return "showRangedDamage" end
	if string.find(clue, "PERIODIC", 1, true) then return "showPeriodicDamage" end
	return "showSpellDamage"
end

function NameplateSCT:CombatFilter(_, clue, _, sourceGUID, _, sourceFlags, _, destGUID, _, _, _, ...)
	local d = NameplateSCT.diagnostics
	if d then
		d.events = d.events + 1; d.lastEvent = GetTime()
	end
	if not clue or not destGUID or isSecretValue(clue) or isSecretValue(sourceGUID) or isSecretValue(destGUID) then
		return countDrop("secret values blocked")
	end
	playerGUID = playerGUID or UnitGUID("player")
	local isHeal = string.find(clue, "_HEAL", 1, true) ~= nil
	if NameplateSCT.db.profile.personalOnly and NameplateSCT.db.profile.personal and playerGUID ~= destGUID then
		return countDrop("personal only")                   -- Cancel out any non player targetted abilities if you have personalSCT only enabled
	end
	if NameplateSCT.db.profile.filterEnabled and destGUID then -- Filter out mobId's if needed
		local _, _, _, _, _, destUnitId = strsplit("-", destGUID)
		destUnitId = tostring(destUnitId) or "1"
		if (NameplateSCT.db.profile.inverseNPCFilter and not npcFiltersTable[destUnitId]) -- Inverse filter
			or
			(not NameplateSCT.db.profile.inverseNPCFilter and npcFiltersTable[destUnitId]) -- Normal Filter
		then
			return countDrop("npc filter")
		end
	end
	if playerGUID == sourceGUID or (NameplateSCT.db.profile.personal and playerGUID == destGUID) then -- Player events
		local destUnit = guidToUnit[destGUID]
		if (destUnit) or (destGUID == playerGUID and (NameplateSCT.db.profile.personal or isHeal)) then
			if isHeal then
				if playerGUID ~= sourceGUID then
					return countDrop("not your heal")
				end
				-- SPELL_HEAL / SPELL_PERIODIC_HEAL carry the same shape: spell, then the amount.
				local spellId, spellName, _, healAmount, _, _, healCrit = ...
				if spellId and spellId == 0 then spellId = nil end
				if NameplateSCT.db.profile.filterEnabled then
					local spellInFilter = filtersTable[tostring(spellId)] or filtersTable[spellName]
					if (NameplateSCT.db.profile.inverseSpellFilter and not spellInFilter) or (not NameplateSCT.db.profile.inverseSpellFilter and spellInFilter) then
						return
					end
				end
				return self:HealEvent(destGUID, spellName, healAmount, healCrit, spellId)
			elseif string.find(clue, "_MISSED") then
				local spellName, missType, spellId, amount, school, critical

				if (string.find(clue, "SWING")) then
					missType, _, amount, critical = ...
				else
					spellId, spellName, school, missType, _, amount, critical = ...
				end
				if spellId and spellId == 0 then
					spellId = nil -- Don't pass spellId 0
				end
				if NameplateSCT.db.profile.filterEnabled then
					local spellInFilter = filtersTable[tostring(spellId)] or filtersTable[spellName] or
						filtersTable["missed"]
					if (NameplateSCT.db.profile.inverseSpellFilter and not spellInFilter) or (not NameplateSCT.db.profile.inverseSpellFilter and spellInFilter) then
						return
					end
				end
				if missType == "ABSORB" then --Show absorbed as damage
					self:DamageEvent(destGUID, spellName, 0, -1, school, critical, spellId, amount)
				else
					self:MissEvent(destGUID, spellName, missType, spellId)
				end
			elseif string.find(clue, "_DAMAGE") or string.find(clue, "DAMAGE_SHIELD") then -- After _MISSED to not catch SPELL_DAMAGE_SHIELD_MISSED
				local spellName, amount, overkill, school, critical, spellId, absorbed
				if (string.find(clue, "SWING")) then
					spellName, amount, overkill, _, _, _, absorbed, critical = "melee", ...
				elseif (string.find(clue, "ENVIRONMENTAL")) then
					spellName, amount, overkill, school, _, _, absorbed, critical = ...
				elseif (string.find(clue, "RANGE_DAMAGE")) then
					-- Auto Shot and wand shots are ranged auto-attacks, not abilities: keep the id
					-- for the icon, but mark them "melee" so they take the white swing colour.
					spellId, _, _, amount, overkill, school, _, _, absorbed, critical = ...
					spellName = "melee"
				else
					spellId, spellName, _, amount, overkill, school, _, _, absorbed, critical = ...
				end
				if spellId and spellId == 0 then
					spellId = nil -- Don't pass spellId 0
				end
				if NameplateSCT.db.profile.filterEnabled then
					local spellInFilter = filtersTable[tostring(spellId)] or filtersTable[spellName]
					if (NameplateSCT.db.profile.inverseSpellFilter and not spellInFilter) or (not NameplateSCT.db.profile.inverseSpellFilter and spellInFilter) then
						return
					end
				end
				self:DamageEvent(destGUID, spellName, amount, overkill, school, critical, spellId, absorbed,
					cleuCategory(clue))
			end
		end
	elseif sourceFlags and (bit.band(sourceFlags, COMBATLOG_OBJECT_TYPE_GUARDIAN) > 0 or bit.band(sourceFlags, COMBATLOG_OBJECT_TYPE_PET) > 0) and bit.band(sourceFlags, COMBATLOG_OBJECT_AFFILIATION_MINE) > 0 then -- Pet/Guardian events
		local destUnit = guidToUnit[destGUID]
		if (destUnit) or (destGUID == playerGUID and (NameplateSCT.db.profile.personal or isHeal)) then
			if isHeal then
				local spellId, spellName, _, healAmount, _, _, healCrit = ...
				if spellId and spellId == 0 then spellId = nil end
				return self:HealEvent(destGUID, spellName, healAmount, healCrit, spellId)
			elseif string.find(clue, "_MISSED") then
				local spellName, missType, spellId, amount, critical

				if (string.find(clue, "SWING")) then
					missType, _, amount, critical = ...
				else
					spellId, spellName, _, missType, _, amount, critical = ...
				end
				if spellId and spellId == 0 then
					spellId = nil -- Don't pass spellId 0
				end
				if NameplateSCT.db.profile.filterEnabled then
					local spellInFilter = filtersTable[tostring(spellId)] or filtersTable[spellName] or
						filtersTable["missed"]
					if (NameplateSCT.db.profile.inverseSpellFilter and not spellInFilter) or (not NameplateSCT.db.profile.inverseSpellFilter and spellInFilter) then
						return
					end
				end
				if missType == "ABSORB" then
					self:DamageEvent(destGUID, spellName, 0, -1, "pet", critical, spellId, amount)
				end
			elseif string.find(clue, "_DAMAGE") or string.find(clue, "DAMAGE_SHIELD") then -- After _MISSED to not catch SPELL_DAMAGE_SHIELD_MISSED
				local spellName, amount, overkill, critical, spellId, absorbed
				if (string.find(clue, "SWING")) then
					spellName, amount, overkill, _, _, _, absorbed, critical, _, _, _ = "pet", ...
				elseif (string.find(clue, "ENVIRONMENTAL")) then
					spellName, amount, overkill, _, _, _, absorbed, critical = ...
				else
					spellId, spellName, _, amount, overkill, _, _, _, absorbed, critical = ...
				end
				if spellId and spellId == 0 then
					spellId = nil -- Don't pass spellId 0
				end
				if NameplateSCT.db.profile.filterEnabled then
					local spellInFilter = filtersTable[tostring(spellId)] or filtersTable[spellName]
					if (NameplateSCT.db.profile.inverseSpellFilter and not spellInFilter) or (not NameplateSCT.db.profile.inverseSpellFilter and spellInFilter) then
						return
					end
				end
				self:DamageEvent(destGUID, spellName, amount, overkill, "pet", critical, spellId, absorbed,
					cleuCategory(clue), true)
			end
		end
	end
end

function NameplateSCT:COMBAT_LOG_EVENT_UNFILTERED()
	local getEventInfo = C_CombatLog and C_CombatLog.GetCurrentEventInfo or CombatLogGetCurrentEventInfo
	if getEventInfo then
		return NameplateSCT:CombatFilter(getEventInfo())
	end
end

----------------------------------------------------------------------------------
-- RESTRICTED CLIENT PATH (Forever / Midnight): UNIT_COMBAT + secret values
----------------------------------------------------------------------------------
-- The combat log is not usable there, UnitGUID is secret for nameplates and UnitIsUnit
-- is unreliable, so a hit is anchored by resolving the unit token to its nameplate
-- frame instead of banking a GUID -> unit table. UNIT_COMBAT reports one hit once per
-- alias of the same unit ("nameplate3", "target", ...): duplicates are collapsed on the
-- resolved plate frame, and the (secret) amount is passed to the FontString untouched.

local ATTR_CONST = {
	MISS_ACTIONS = {
		ABSORB = true,
		BLOCK = true,
		BLOCK_REDUCED = true,
		DEFLECT = true,
		DODGE = true,
		EVADE = true,
		IMMUNE = true,
		INTERRUPT = true,
		MISS = true,
		PARRY = true,
		REFLECT = true,
		RESIST = true,
	},
	HIT_ACTIONS = {
		WOUND = true, SPELL = true, DAMAGE = true, RANGE = true, SWING = true, PERIODIC = true,
	},
	MODERN_DUPLICATE_WINDOW = 0.05,
	ATTRIBUTION_WINDOW = 1.2,
	-- Healing timing. A direct heal lands with the cast that produced it, so the strict window is a
	-- few frames rather than the old 1.6 s — in a 40-man raid that window was five times the exposure
	-- for no gain. The HoT tail cannot identify who healed the recipient (UNIT_COMBAT carries no
	-- caster), so it admits about one number per HoT tick instead of every heal the recipient takes.
	HEAL_WINDOW = {
		CAST = 2.0,
		STRICT_CAST = 0.8,
		CHANNEL = 12.0,
		HOT = 12.0,
		HOT_GAP = 1.8,
	},
	DAMAGE_CAST_WINDOW = 2.0,
	-- Projectile and travel-time spells confirm on the server well after the cast finishes, and
	-- a laggy client adds to that. An entry is kept this long instead of DAMAGE_CAST_WINDOW when
	-- its spell is known to have a travel time (spells.DELAYED_DAMAGE_SPELLS), and the ordinary
	-- window still applies to every other spell. Without it a late hit matches nothing and is
	-- dropped as "not your damage".
	DAMAGE_CAST_LATE_WINDOW = 3.0,
	AOE_CAST_WINDOW = 1.8,
	STRICT_AOE_CAST_WINDOW = 1.4,
	GROUND_AOE_WINDOW = 8.0,
	DAMAGE_CHANNEL_MAX = 12.0,
	CAST_META_TTL = 15.0,
	MAX_TRACKED_HEAL_RECIPIENTS = 16,
	MAX_PENDING_DAMAGE_CASTS = 24,
	AUTO_ATTACK_SPELL_ID = 6603,
	AUTO_SHOT_SPELL_ID = 75,
	DEFAULT_SWING_SPEED = 1.6,
	STRICT_SWING_MIN_GAP = 0.55,
	-- Swing timing, sized for a large group. Every window here is a moment where a hit that is not
	-- yours can be admitted because the client reports the victim, not the attacker, so they are the
	-- tightest values that still survive the swing stamp plus the server's damage confirmation.
	-- PLAYER_SWING fires when your swing LEAVES (Blizzard_SwingTimer resets its bar on the event);
	-- the WOUND that confirms it is server-side, so it lands one round trip plus frame delivery
	-- after the stamp. Live Forever reports showed own hits still landing outside a 0.35 s
	-- forward window (hundreds of "waiting for player swing" drops in one session), so PLAYER
	-- is sized as a token lifetime rather than a latency guess: 0.9 s is still under the fastest
	-- weapon period (~1 s), and stranger protection rests on one stamp authorising exactly one
	-- number (consumed on admission) plus the plate pin — a stranger must consume the stamp and
	-- beat your own hit to it. REVERSE covers the opposite dispatch skew: UNIT_COMBAT handed
	-- over before the PLAYER_SWING that confirms it (engine ordering is not visible from Lua);
	-- 0.35 s bounds how long a queued hit may wait for that stamp (longer would let the *next*
	-- swing adopt a stranger's queued hit). The tight probe (0.05 s)
	-- auto-restores after one fight (see SetSwingProbe) so it cannot silently eat a session.
	--   EARLY/LATE  how far off your predicted beat a physical hit may land (the beat model is only
	--               used while no PLAYER_SWING stamp is pending).
	--   PLAYER      how long after your own PLAYER_SWING a physical hit still counts as that swing.
	--   REVERSE     how long before your own PLAYER_SWING a deferred hit may still be confirmed by it.
	--   PROC        how long the swing's on-hit procs may follow it — Windfury extra attacks, seal
	--               damage and weapon enchant procs arrive with, or a tick after, your swing.
	--   MAX_PROC_HITS  how many numbers one swing may produce; a Windfury proc is itself two extra
	--               attacks, so the budget is exactly those two — a third number could only be a
	--               stranger's proc landing in the same window.
	-- An on-next-swing ability rides a swing and consumes it: NEXT_SWING_PENDING is how long a queued
	-- ability can still be waiting for its swing, NEXT_SWING_LANDED how long the swing it consumed
	-- stays associated with it. Cast and AoE windows are NOT in here: they cover projectile and channel
	-- travel time, and shortening them would drop your own numbers. The heal timings live in
	-- HEAL_WINDOW for the same reason.
	SWING_WINDOW = {
		EARLY = 0.10,
		LATE = 0.25,
		PLAYER = 0.9,
		REVERSE = 0.35,
		PROC = 0.10,
		MAX_PROC_HITS = 2,
		NEXT_SWING_PENDING = 3.6,
		NEXT_SWING_LANDED = 0.35,
	},
	STRICT_PET_SWING_GAP = 0.75,
	-- Which switch governs a UNIT_COMBAT hit, per action. The client reports one action per kind
	-- of hit, so the same table also tells the animation pair apart.
	DAMAGE_CATEGORY = {
		SWING = "showMeleeDamage",
		WOUND = "showMeleeDamage",
		SPELL = "showSpellDamage",
		DAMAGE = "showSpellDamage",
		RANGE = "showRangedDamage",
		PERIODIC = "showPeriodicDamage",
	},
}

-- Spell families and school masks live in Data/Spells.lua (NameplateSCT.spells); this file
-- only reads them, keeping the main chunk under Lua 5.1's 200-local ceiling.
local modernLastHit = {}
local attrState = {
	-- The last spell this addon attributed a hit to, as { id, at }.
	attributedSpell = {},
	autoAttackMelee = false,
	autoAttackRanged = false,
	pendingCastMeta = {},
	lastSentCast = nil,
	activeHealChannel = nil,
	lastHealCastTime = nil, lastHealSpellID = nil, lastHealPetOnly = nil,
	lastHealSelfOnly = nil, lastHealAoe = nil, lastHealHitsLeft = nil, lastHealCastMeta = nil,
	recentHealRecipients = {},
	pendingDamageMeta = {},
	lastSentDamageCast = nil,
	activeDamageChannel = nil,
	pendingDamageCasts = {},
	-- Single-hit AoE plate cap: [spellID][hitKey] = expiry time (see aoePlateAllowed).
	aoePlateHits = {},
	lastAutoFallbackAt = 0,
	lastPetFallbackAt = 0,
	-- When the player's own auto attack last left (PLAYER_SWING from C_SwingTimer). Anchors
	-- on-hit procs and lag histograms; per-hand tokens live in swingCarry.stamps[0..2].
	lastPlayerSwingAt = 0,
}
-- What a single swing of yours carries beyond the swing itself: per-hand/type pending stamps
-- (MainHand 0, OffHand 1, Ranged 2) pinned to the target plate at swing time, the on-hit procs
-- admitted inside its window, the plates whose last swing was consumed by an on-next-swing
-- ability (the client's own report of that swing is not a white hit and must not draw a number),
-- and the FIFO queue of hits that arrived before their swing stamp (reverse-order delivery).
-- The amount in a queued hit is stored by identity only, never inspected, and an entry lives
-- at most ATTR_CONST.SWING_WINDOW.REVERSE seconds before the swing that confirms it.
local swingCarry = {
	landedAt = {},
	procHits = 0,
	seenSwing = false,
	stamps = { [0] = 0, [1] = 0, [2] = 0 },
	stampPlates = {},
	pendingHits = {},
	probeDeadline = 0,
	-- PLAYER_SWING_RANGE_UPDATE cache, per swing type (0 melee main hand, 1 off hand, 2 ranged):
	-- the last answer the client pushed and the target plate it was about. The answer is only
	-- trusted while the current target is still that plate, so a target swap can never reuse
	-- the old target's in-range answer.
	rangeInRange = {},
	rangePlate = {},
}

local function clearAttributionState()
	attrState.attributedSpell = {}
	attrState.autoAttackMelee = false
	attrState.autoAttackRanged = false
	attrState.pendingCastMeta = {}
	attrState.lastSentCast = nil
	attrState.activeHealChannel = nil
	attrState.lastHealCastTime, attrState.lastHealSpellID, attrState.lastHealPetOnly = nil, nil, nil
	attrState.lastHealSelfOnly, attrState.lastHealAoe, attrState.lastHealHitsLeft, attrState.lastHealCastMeta = nil, nil, nil, nil
	attrState.recentHealRecipients = {}
	attrState.pendingDamageMeta = {}
	attrState.lastSentDamageCast = nil
	attrState.activeDamageChannel = nil
	attrState.pendingDamageCasts = {}
	attrState.aoePlateHits = {}
	attrState.lastAutoFallbackAt = 0
	attrState.lastPetFallbackAt = 0
	attrState.lastPlayerSwingAt = 0
	swingCarry.landedAt = {}
	swingCarry.procHits = 0
	swingCarry.stamps = { [0] = 0, [1] = 0, [2] = 0 }
	swingCarry.stampPlates = {}
	swingCarry.pendingHits = {}
	swingCarry.rangeInRange = {}
	swingCarry.rangePlate = {}
end

function NameplateSCT:ClearAttribution()
	clearAttributionState()
end

function NameplateSCT:ClearHealAttribution()
	clearAttributionState()
end

---@param unit string?
---@return boolean
local function safeUnitExists(unit)
	if not unit or type(_G.UnitExists) ~= "function" then return false end
	local ok, exists = pcall(_G.UnitExists, unit)
	if not ok or not canaccessvalue(exists) or isSecretValue(exists) then return false end
	return exists == true
end

---@param unit string?
---@return boolean canAttack, boolean known
local function safeUnitAttackable(unit)
	if not unit or unit == "player" or unit == "pet" then return false, true end
	local canAttackFn = _G.UnitCanAttack
	if type(canAttackFn) ~= "function" then return false, false end
	local ok, result = pcall(canAttackFn, "player", unit)
	if not ok or not canaccessvalue(result) or isSecretValue(result) then return false, false end
	return result == true, true
end

---@param unit string?
---@return boolean
local function safeUnitCanAttack(unit)
	local canAttack, known = safeUnitAttackable(unit)
	return known and canAttack
end

---@param unit string?
---@return boolean
local function safeUnitIsFriend(unit)
	if not unit then return false end
	if unit == "player" or unit == "pet" then return true end
	local isFriendFn = _G.UnitIsFriend
	if type(isFriendFn) ~= "function" then return false end
	local ok, result = pcall(isFriendFn, "player", unit)
	if not ok or not canaccessvalue(result) or isSecretValue(result) then return false end
	return result == true
end

---@param unit string?
---@return string?
local function safeUnitName(unit)
	if not unit or type(_G.UnitName) ~= "function" then return nil end
	local ok, name = pcall(_G.UnitName, unit)
	if not ok or not canaccessvalue(name) or isSecretValue(name) then return nil end
	if type(name) ~= "string" or name == "" then return nil end
	return name
end

---@param name string
---@return string shortName, string? realm
local function splitPlayerName(name)
	local dash = string.find(name, "-", 1, true)
	if not dash then return name, nil end
	return string.sub(name, 1, dash - 1), string.sub(name, dash + 1)
end

---@param left string?
---@param right string?
---@return boolean
local function namesMatch(left, right)
	if not left or not right then return false end
	if type(left) ~= "string" or type(right) ~= "string" then return false end
	if left == right then return true end
	local shortLeft, realmLeft = splitPlayerName(left)
	local shortRight, realmRight = splitPlayerName(right)
	if shortLeft == "" or shortLeft ~= shortRight then return false end
	-- Two short names without a realm, or with the same realm, are the same player.
	-- Name-RealmA and Name-RealmB are different players even though the short names match.
	return realmLeft == realmRight
end

-- Is this unit your pet's current target? The literal token answers itself. Otherwise the
-- precise comparison is UnitIsUnit(unit, "pettarget"), but on the restricted clients that
-- comparison is refused (counted in diagnostics.refused) when the client will not compare
-- against a derived token — and a refusal read as "not the pet's target" silently killed
-- every pet white hit. A refusal is not a negative answer: fall back to plain unit names
-- (mob names are not secret; safeUnitName already nils a secret one). Two same-named mobs
-- can confuse the fallback, but it only ever runs where the client refused to answer at
-- all, and the pet-interval gate still bounds admission to one hit per pet swing.
swingCarry.unitIsPetTarget = function(unit)
	if unit == "pettarget" then return true end
	local same, answered = safeUnitIsUnit(unit, "pettarget")
	if same then return true end
	if answered then return false end
	local d = NameplateSCT.diagnostics
	if d then d.petRefused = (d.petRefused or 0) + 1 end
	local unitName = safeUnitName(unit)
	if not unitName then return false end
	local petTargetName = safeUnitName("pettarget")
	local matched = petTargetName ~= nil and namesMatch(unitName, petTargetName)
	if matched and d then d.petNameFallback = (d.petNameFallback or 0) + 1 end
	return matched
end

---@param unit string?
---@param filter string
---@return boolean
local function hasPlayerAura(unit, filter)
	if not unit or isSecretValue(unit) then return false end
	local getAuraIdsFn = C_UnitAuras and C_UnitAuras.GetUnitAuraInstanceIDs
	if type(getAuraIdsFn) ~= "function" then return false end
	local ok, ids = pcall(getAuraIdsFn, unit, filter, 1)
	if not ok or not canaccessvalue(ids) or isSecretValue(ids) or type(ids) ~= "table" then
		return false
	end
	return #ids > 0
end

---@param unit string?
---@return boolean engaged, boolean known
local function isUnitEngagedWithPlayer(unit)
	if not unit or isSecretValue(unit) then return false, false end
	local threatFn = _G.UnitThreatSituation
	if type(threatFn) ~= "function" then return false, false end
	local ok, status = pcall(threatFn, "player", unit)
	if not ok or not canaccessvalue(status) or isSecretValue(status) then return false, false end
	return status ~= nil, true
end

---@param spellID number
---@return boolean
local function safeIsCurrentSpell(spellID)
	local currentFn = (C_Spell and C_Spell.IsCurrentSpell) or _G.IsCurrentSpell
	if type(currentFn) ~= "function" then return false end
	local ok, current = pcall(currentFn, spellID)
	if not ok or not canaccessvalue(current) or isSecretValue(current) then return false end
	return current == true
end

---@return boolean
local function isAutoAttacking()
	if attrState.autoAttackMelee or attrState.autoAttackRanged then
		return true
	end
	return safeIsCurrentSpell(ATTR_CONST.AUTO_ATTACK_SPELL_ID) or safeIsCurrentSpell(ATTR_CONST.AUTO_SHOT_SPELL_ID)
end

---@return number
local function strictSwingGap()
	local speedFn = _G.UnitAttackSpeed
	if type(speedFn) == "function" then
		local ok, mainSpeed, offSpeed = pcall(speedFn, "player")
		if canaccessvalue(mainSpeed) then
			if ok and not isSecretValue(mainSpeed)
				and type(mainSpeed) == "number" and mainSpeed > 0.2
			then
				local base = mainSpeed
				if canaccessvalue(offSpeed) and not isSecretValue(offSpeed)
					and type(offSpeed) == "number" and offSpeed > 0.2
				then
					base = math.min(mainSpeed, offSpeed) * 0.5
				end
				return math.max(ATTR_CONST.STRICT_SWING_MIN_GAP, math.min(2.2, base * 0.9))
			end
		end
	end
	return math.max(ATTR_CONST.STRICT_SWING_MIN_GAP, ATTR_CONST.DEFAULT_SWING_SPEED * 0.9)
end

---@param spellID any
---@return boolean
local function isHealCapableSpell(spellID)
	if not spellID or isSecretValue(spellID) or type(spellID) ~= "number" then return false end
	if spells.NON_HEAL_HELPFUL_SPELLS[spellID] then return false end
	if spells.HEAL_CAPABLE_SPELLS[spellID] or spells.HOT_HEAL_SPELLS[spellID] then return true end
	local helpfulFn = (C_Spell and C_Spell.IsSpellHelpful) or _G.IsHelpfulSpell
	if type(helpfulFn) ~= "function" then return false end
	local ok, helpful = pcall(helpfulFn, spellID)
	if not ok or not canaccessvalue(helpful) or isSecretValue(helpful) then return false end
	return helpful == true
end

---@param spellID any
---@return boolean
local function isDamageCapableSpell(spellID)
	if not spellID or isSecretValue(spellID) or type(spellID) ~= "number" then return false end
	if spells.DUAL_USE_DAMAGE_SPELLS[spellID]
		or spells.AOE_DAMAGE_SPELLS[spellID]
		or spells.GROUND_AOE_DAMAGE_SPELLS[spellID]
		or spells.AUTO_REPEAT_SPELLS[spellID]
		or spells.NEXT_SWING_ABILITIES[spellID]
	then
		return true
	end
	if spells.NON_HEAL_HELPFUL_SPELLS[spellID] or spells.HEAL_CAPABLE_SPELLS[spellID] or spells.HOT_HEAL_SPELLS[spellID] then
		return false
	end
	local harmfulFn = (C_Spell and C_Spell.IsSpellHarmful) or _G.IsHarmfulSpell
	if type(harmfulFn) == "function" then
		local ok, harmful = pcall(harmfulFn, spellID)
		if ok and canaccessvalue(harmful) and not isSecretValue(harmful) then
			return harmful == true
		end
	end
	return false
end

---@param spellID number
---@param targetName any
---@param isStrict boolean
---@return boolean
local function isAoeDamageSpell(spellID, targetName, isStrict)
	if spells.AOE_DAMAGE_SPELLS[spellID] or spells.GROUND_AOE_DAMAGE_SPELLS[spellID] then return true end
	if spells.AUTO_REPEAT_SPELLS[spellID] or isStrict then return false end
	-- The cast target can be a secret string on restricted clients. Only a plain,
	-- readable empty name means "untargeted AoE"; an unreadable target is unknown,
	-- never a reason to guess AoE (and never a value to compare with a string).
	if targetName == nil then return true end
	if isSecretValue(targetName) or not canaccessvalue(targetName) or type(targetName) ~= "string" then
		return false
	end
	return targetName == ""
end

---@param token string
---@param wantFriendly boolean
---@return table?
local function inspectCastTarget(token, wantFriendly)
	if not safeUnitExists(token) then return nil end
	if wantFriendly then
		if safeUnitCanAttack(token) then return nil end
	else
		if safeUnitIsFriend(token) then return nil end
		local canAttack, known = safeUnitAttackable(token)
		if known and not canAttack then return nil end
	end
	local plate = getNamePlateForUnit(token)
	local isSelf, selfKnown = safeUnitIsUnit(token, "player")
	local isPet, petKnown = safeUnitIsUnit(token, "pet")
	local isTarget, targetKnown = safeUnitIsUnit(token, "target")
	local isPetTarget = safeUnitExists("pet") and swingCarry.unitIsPetTarget(token) or false
	local name = (not plate) and safeUnitName(token) or nil
	if not plate and not (selfKnown and isSelf) and not (petKnown and isPet)
		and not (targetKnown and isTarget) and not isPetTarget and not name
	then
		return nil
	end
	return {
		plate = plate,
		isPlayer = (selfKnown and isSelf) or false,
		isPet = (petKnown and isPet) or false,
		isTarget = (token == "target") or (targetKnown and isTarget) or false,
		isPetTarget = isPetTarget,
		name = name,
	}
end

---@param targetName any
---@param wantFriendly boolean
---@return table
local function captureCastMeta(targetName, wantFriendly)
	local meta = inspectCastTarget("mouseover", wantFriendly)
		or inspectCastTarget("target", wantFriendly)
		or {}
	if type(targetName) == "string" and canaccessvalue(targetName) and not isSecretValue(targetName) and targetName ~= "" then
		meta.name = targetName
		meta.rawTargetName = targetName
		if wantFriendly then
			local playerName = safeUnitName("player")
			if playerName and namesMatch(targetName, playerName) then
				meta.isPlayer = true
			end
		end
	end
	meta.time = GetTime()
	return meta
end

local function metaHasPinnedTarget(meta)
	if not meta then return false end
	return meta.plate ~= nil or meta.isPlayer == true or meta.isPet == true
		or meta.isTarget == true or meta.isPetTarget == true or meta.name ~= nil
end

---@param unit string
---@param plate any
---@param isPlayer boolean
---@param isPetUnit boolean
---@param unitName string?
---@param onTarget boolean
---@param entry table
---@param explicitOnly boolean?
---@return boolean
local function unitMatchesMeta(unit, plate, isPlayer, isPetUnit, unitName, onTarget, entry, explicitOnly)
	-- Strict mode only accepts a pin recorded from an explicit cast target. The other
	-- fields describe the victim (your current target or your pet's target) and say
	-- nothing about who dealt the hit, so they must not authorize a strict number.
	if explicitOnly then
		-- isPlayer/isPet here were recorded from an explicit cast target that resolved
		-- to you or your pet, so they are name/token pins rather than victim state.
		return (entry.plate ~= nil and plate ~= nil and entry.plate == plate)
			or (entry.name ~= nil and unitName ~= nil and namesMatch(entry.name, unitName))
			or (entry.isPlayer and isPlayer)
			or (entry.isPet and isPetUnit)
	end
	if entry.isPlayer and isPlayer then return true end
	if entry.isPet and isPetUnit then return true end
	if entry.plate and plate and entry.plate == plate then return true end
	if entry.isTarget and (onTarget or unit == "target") then return true end
	if entry.isPetTarget and safeUnitExists("pet") and swingCarry.unitIsPetTarget(unit) then
		return true
	end
	if entry.name and unitName and namesMatch(entry.name, unitName) then return true end
	return false
end

local function pruneTimedList(list, now, maxAge, extraInvalidFn)
	local write = 1
	for read = 1, #list do
		local entry = list[read]
		local age = now - (entry.time or 0)
		local valid = age >= 0 and age <= (entry.window or maxAge)
		if valid and extraInvalidFn and extraInvalidFn(entry) then
			valid = false
		end
		if valid then
			if write ~= read then list[write] = entry end
			write = write + 1
		end
	end
	for i = write, #list do
		list[i] = nil
	end
end

local function pruneExpiredAttribution(now)
	for guid, entry in pairs(attrState.pendingCastMeta) do
		local age = now - (entry.time or 0)
		if age < 0 or age > ATTR_CONST.CAST_META_TTL then
			attrState.pendingCastMeta[guid] = nil
		end
	end
	for guid, entry in pairs(attrState.pendingDamageMeta) do
		local age = now - (entry.time or 0)
		if age < 0 or age > ATTR_CONST.CAST_META_TTL then
			attrState.pendingDamageMeta[guid] = nil
		end
	end
	pruneTimedList(attrState.recentHealRecipients, now, ATTR_CONST.HEAL_WINDOW.HOT)
	pruneTimedList(attrState.pendingDamageCasts, now, ATTR_CONST.GROUND_AOE_WINDOW, function(entry)
		return (entry.hitsLeft or 0) <= 0
	end)
end

local function recordHealRecipient(spellID, meta, castUnit, now)
	local isPetCast = (spellID == 136 or castUnit == "pet")
	local isHot = spells.HOT_HEAL_SPELLS[spellID] == true
	-- Only ongoing HoTs/petMend linger past the initial direct heal window; a direct single-target
	-- heal must not leave its target open to attribute another healer's direct casts seconds later.
	if not isHot and not isPetCast then return end
	if not meta and not isPetCast then return end
	local plate = meta and meta.plate or nil
	local name = meta and meta.name or nil
	local isPlayer = meta and meta.isPlayer or false
	local isPet = (meta and meta.isPet) or isPetCast
	if not plate and not name and not isPlayer and not isPet then return end

	for i = 1, #attrState.recentHealRecipients do
		local entry = attrState.recentHealRecipients[i]
		if (plate and entry.plate == plate)
			or (isPlayer and entry.isPlayer)
			or (isPet and entry.isPet)
			or (name and entry.name and namesMatch(entry.name, name))
		then
			entry.spellID = spellID
			entry.time = now
			entry.plate = plate or entry.plate
			entry.name = name or entry.name
			entry.isHot = entry.isHot or isHot
			return
		end
	end

	if #attrState.recentHealRecipients >= ATTR_CONST.MAX_TRACKED_HEAL_RECIPIENTS then
		table.remove(attrState.recentHealRecipients, 1)
	end
	attrState.recentHealRecipients[#attrState.recentHealRecipients + 1] = {
		plate = plate,
		name = name,
		isPlayer = isPlayer,
		isPet = isPet,
		isHot = isHot,
		spellID = spellID,
		time = now,
	}
end

local function takeCastMeta(pendingMap, lastSent, castGUID, spellID, now)
	local meta = castGUID and pendingMap[castGUID] or nil
	if castGUID then pendingMap[castGUID] = nil end
	if not meta and lastSent then
		local age = now - (lastSent.time or 0)
		if lastSent.spellID == spellID and age >= 0 and age <= ATTR_CONST.CAST_META_TTL then
			meta = lastSent.meta
		end
	end
	return meta
end

---@param entry table
---@param schoolMask any
---@return boolean
local function aoeSchoolMatches(entry, schoolMask)
	local expected = entry.schoolMask
	if not expected or expected == 0 then return true end
	if type(schoolMask) ~= "number" or not canaccessvalue(schoolMask) or isSecretValue(schoolMask) then
		-- A miss can carry schoolMask 0; an unreadable mask is not evidence against the hit.
		return true
	end
	if schoolMask == 0 then return true end
	return bit.band(schoolMask, expected) ~= 0
end

-- Single-hit AoE cap, keyed outside the cast entries by spell + plate with an expiry
-- timestamp: a re-cast of the same spell inside the window must not reset the cap (the
-- old per-entry plateHits table did exactly that). Ground, channel and multi-hit AoEs
-- are exempt (singleHit is false on their entries).
---@param entry table
---@param hitKey any
---@param now number
---@return boolean
local function aoePlateAllowed(entry, hitKey, now)
	if not entry.singleHit then return true end
	local bySpell = attrState.aoePlateHits[entry.spellID]
	local expiry = bySpell and bySpell[hitKey]
	return not (expiry ~= nil and expiry > now)
end

---@param entry table
---@param hitKey any
---@param now number
---@param window number
local function markAoePlateHit(entry, hitKey, now, window)
	if not entry.singleHit then return end
	local bySpell = attrState.aoePlateHits[entry.spellID]
	if not bySpell then
		bySpell = {}
		attrState.aoePlateHits[entry.spellID] = bySpell
	end
	bySpell[hitKey] = now + (window or ATTR_CONST.AOE_CAST_WINDOW)
end

local function recordDamageCast(spellID, meta, castUnit, now, isChannel)
	local isAoe = (meta and meta.isAoe) or spells.AOE_DAMAGE_SPELLS[spellID] or false
	local isAuto = spells.AUTO_REPEAT_SPELLS[spellID] == true
	local isGround = spells.GROUND_AOE_DAMAGE_SPELLS[spellID]
	local window = ATTR_CONST.DAMAGE_CAST_WINDOW
	local hitsLeft = 1
	if isGround then
		isAoe = true
		window = ATTR_CONST.GROUND_AOE_WINDOW
		hitsLeft = 40
	elseif isAoe then
		window = ATTR_CONST.AOE_CAST_WINDOW
		hitsLeft = 24
	elseif isAuto then
		window = 1.5
		hitsLeft = 1
	elseif spells.DELAYED_DAMAGE_SPELLS[spellID] then
		-- Only a single-target, non-ground, non-auto spell may keep the late window: for an
		-- AoE the longer life would let one cast admit hits it never dealt. Applied after the
		-- classification so an overlapping spell can never silently widen a multi-hit cap.
		window = ATTR_CONST.DAMAGE_CAST_LATE_WINDOW
	end

	if #attrState.pendingDamageCasts >= ATTR_CONST.MAX_PENDING_DAMAGE_CASTS then
		table.remove(attrState.pendingDamageCasts, 1)
	end
	attrState.pendingDamageCasts[#attrState.pendingDamageCasts + 1] = {
		spellID = spellID,
		time = now,
		window = window,
		hitsLeft = hitsLeft,
		isAoe = isAoe,
		isAutoAttack = isAuto,
		plate = meta and meta.plate or nil,
		isTarget = (meta and meta.isTarget) or false,
		isPet = (castUnit == "pet") or (meta and meta.isPetTarget or false),
		name = meta and meta.name or nil,
		schoolMask = isForever and spells.schoolMaskFor(spellID) or nil,
		singleHit = (isAoe and not isChannel and not isGround
			and not spells.AOE_MULTI_HIT_SPELLS[spellID]) or false,
	}
end

function NameplateSCT:ForgetUnitAttribution(unitID)
	if not unitID or isSecretValue(unitID) then return end
	local plate = getNamePlateForUnit(unitID)
	local isTargetToken = (unitID == "target")

	local function invalidateMeta(meta)
		if not meta then return end
		if plate and meta.plate == plate then
			meta.plate = nil
		end
		if isTargetToken and meta.isTarget then
			meta.isTarget = false
		end
	end

	for _, meta in pairs(attrState.pendingCastMeta) do invalidateMeta(meta) end
	for _, meta in pairs(attrState.pendingDamageMeta) do invalidateMeta(meta) end
	if attrState.lastSentCast then invalidateMeta(attrState.lastSentCast.meta) end
	if attrState.lastSentDamageCast then invalidateMeta(attrState.lastSentDamageCast.meta) end
	invalidateMeta(attrState.lastHealCastMeta)

	for i = #attrState.pendingDamageCasts, 1, -1 do
		local entry = attrState.pendingDamageCasts[i]
		if (plate and entry.plate == plate) or (isTargetToken and entry.isTarget) then
			if not entry.isAoe then
				table.remove(attrState.pendingDamageCasts, i)
			else
				if plate and entry.plate == plate then entry.plate = nil end
				if isTargetToken then entry.isTarget = false end
			end
		end
	end

	if plate then
		for i = 1, #attrState.recentHealRecipients do
			if attrState.recentHealRecipients[i].plate == plate then
				attrState.recentHealRecipients[i].plate = nil
			end
		end
	end
end

function NameplateSCT:PLAYER_ENTER_COMBAT()
	attrState.autoAttackMelee = true
end

function NameplateSCT:PLAYER_LEAVE_COMBAT()
	attrState.autoAttackMelee = false
end

-- C_SwingTimer.PlayerSwing: the client reports YOUR own auto attack leaving, with the swing
-- duration and which hand/type swung. It is the only plain, per-swing signal the client exposes,
-- and it is what separates your white hit from another player's on the same mob.
---@param event string
---@param swingDuration number
---@param swingType number
function NameplateSCT:PLAYER_SWING(event, swingDuration, swingType)
	if event ~= "PLAYER_SWING" then return end
	-- An expired tight probe restores the shipping window before this stamp is matched.
	self:SetSwingProbe()
	if isSecretValue(swingDuration) or isSecretValue(swingType) then return end
	local now = GetTime()
	local kind = (swingType == 0 or swingType == 1 or swingType == 2) and swingType or 0
	-- The same moment anchors the on-hit procs that this swing may carry. Only this stamp counts:
	-- the client's swing timer is the one signal that says the swing was YOURS, so a proc is never
	-- admitted on the inferred beat alone.
	attrState.lastPlayerSwingAt = now
	-- Per-hand/per-type pending stamps so dual-wield (MainHand 0 + OffHand 1) and melee-weaving
	-- (Ranged 2) never overwrite each other, and each stamp pins the target plate it swung at.
	local targetPlate = getNamePlateForUnit("target")
	swingCarry.stamps[kind] = now
	swingCarry.stampPlates[kind] = targetPlate
	swingCarry.swingType = kind
	swingCarry.seenSwing = true
	swingCarry.procHits = 0
	if kind == 2 then
		attrState.autoAttackRanged = true
	else
		attrState.autoAttackMelee = true
	end
	local d = self.diagnostics
	if d then d.swings = d.swings + 1 end

	-- Reverse-order delivery: if UNIT_COMBAT arrived just before PLAYER_SWING on this same swing,
	-- replay the oldest queued hit now that the client's own swing stamp has confirmed it was ours.
	-- One stamp confirms one hit; entries for another kind or plate stay queued for their own
	-- swing, and entries older than the reverse window are dropped — their swing has passed.
	local queue = swingCarry.pendingHits
	if queue then
		local i = 1
		while i <= #queue do
			local pending = queue[i]
			local age = now - pending.at
			-- WOUND names every kind of white hit at once, so any stamp confirms it; the
			-- legacy RANGE/SWING strings keep their kind discipline.
			local kindMatches = pending.action == "WOUND"
				or ((pending.action == "RANGE") == (kind == 2))
			local plateMatches = (not targetPlate) or (not pending.plate) or (targetPlate == pending.plate)
			if age < 0 or age > ATTR_CONST.SWING_WINDOW.REVERSE then
				table.remove(queue, i)
				local d = self.diagnostics
				if d and age >= 0 then d.waitExpired = (d.waitExpired or 0) + 1 end
			elseif kindMatches and plateMatches then
				table.remove(queue, i)
				self:UNIT_COMBAT("UNIT_COMBAT", pending.unit, pending.action, pending.flagText,
					pending.amount, pending.schoolMask)
				break
			else
				i = i + 1
			end
		end
	end
end

--- The latency experiment, switchable in game so the stamp -> damage delay can be tested instead
--- of argued about. "tight" narrows both swing windows to 0.05 s: if the damage follows the stamp,
--- drawing stops; if the damage rides the stamp, it keeps drawing. "normal" puts the shipping
--- window back. Called with no argument it only reports the current window (restoring "normal"
--- first if a tight probe has outlived its fight). A tight probe carries a deadline: it restores
--- itself after 45 s, and PLAYER_REGEN_ENABLED restores it sooner, so a forgotten probe click
--- cannot silently discard white damage for the rest of the session.
---@param kind string?
---@return number window
function NameplateSCT:SetSwingProbe(kind)
	local now = GetTime()
	if kind == nil and swingCarry.probeDeadline and swingCarry.probeDeadline > 0
		and now >= swingCarry.probeDeadline then
		kind = "normal"
	end
	if kind == "tight" then
		ATTR_CONST.SWING_WINDOW.PLAYER, ATTR_CONST.SWING_WINDOW.PROC = 0.05, 0.05
		swingCarry.probeDeadline = now + 45
	elseif kind == "normal" then
		-- Shipping windows; unchanged by anything else in the addon.
		ATTR_CONST.SWING_WINDOW.PLAYER, ATTR_CONST.SWING_WINDOW.PROC = 0.9, 0.10
		swingCarry.probeDeadline = 0
	end
	return ATTR_CONST.SWING_WINDOW.PLAYER
end

function NameplateSCT:START_AUTOREPEAT_SPELL()
	attrState.autoAttackRanged = true
end

function NameplateSCT:STOP_AUTOREPEAT_SPELL()
	attrState.autoAttackRanged = false
end

function NameplateSCT:PLAYER_TARGET_CHANGED()
	swingCarry.pendingHits = {}
	-- A range answer describes the old target; drop it rather than let the plate check
	-- alone carry it.
	swingCarry.rangeInRange = {}
	swingCarry.rangePlate = {}
	self:ForgetUnitAttribution("target")
end

-- C_SwingTimer.PlayerSwingRangeUpdate: the client pushes whether the current target is within
-- auto attack range for a swing type whose range check is enabled, instead of us polling
-- IsTargetWithinSwingRange per hit. The answer is cached per swing type and pinned to the
-- current target plate. isInRange may be nil (no target, unattackable target, no weapon), and
-- checksRange false means no check was made: both are "unknown", never "out of range".
function NameplateSCT:PLAYER_SWING_RANGE_UPDATE(event, swingType, isInRange, checksRange)
	if event ~= "PLAYER_SWING_RANGE_UPDATE" then return end
	if type(swingType) ~= "number" or swingType < 0 or swingType > 2 then return end
	if isSecretValue(isInRange) or isSecretValue(checksRange) then return end
	if checksRange ~= true or type(isInRange) ~= "boolean" then
		swingCarry.rangeInRange[swingType] = nil
		swingCarry.rangePlate[swingType] = nil
		return
	end
	swingCarry.rangeInRange[swingType] = isInRange
	swingCarry.rangePlate[swingType] = getNamePlateForUnit("target")
end

function NameplateSCT:PLAYER_REGEN_ENABLED()
	attrState.autoAttackMelee = false
	attrState.autoAttackRanged = false
	-- Leaving combat ends the fight a tight swing probe was measuring; restore the
	-- shipping window so the probe cannot outlive the fight it was for.
	if ATTR_CONST.SWING_WINDOW.PLAYER <= 0.06 then
		self:SetSwingProbe("normal")
	end
end

function NameplateSCT:PLAYER_DEAD()
	clearAttributionState()
end

function NameplateSCT:UNIT_SPELLCAST_FAILED(event, unit, castGUID)
	if not event then return end
	if unit ~= "player" and unit ~= "pet" then return end
	if castGUID then
		attrState.pendingCastMeta[castGUID] = nil
		attrState.pendingDamageMeta[castGUID] = nil
	end
end

function NameplateSCT:UNIT_SPELLCAST_SENT(event, unit, targetName, castGUID, spellID)
	if not event then return end
	if unit ~= "player" and unit ~= "pet" then return end
	if not spellID or isSecretValue(spellID) then return end
	local now = GetTime()
	pruneExpiredAttribution(now)

	local profile = self.db and self.db.profile
	local mode = effectiveAttributionMode(profile)
	local isStrict = (mode ~= "balanced" and mode ~= "all")

	if isHealCapableSpell(spellID) then
		local meta = captureCastMeta(targetName, true)
		if castGUID then attrState.pendingCastMeta[castGUID] = meta end
		attrState.lastSentCast = { spellID = spellID, time = now, meta = meta }
	end
	if isDamageCapableSpell(spellID) then
		local meta = captureCastMeta(targetName, false)
		-- Only the post-guard plain name may be inspected. A secret raw target stays
		-- unrecorded and is treated as unknown by the helper, not compared as a string.
		meta.isAoe = isAoeDamageSpell(spellID, meta.rawTargetName, isStrict)
		if unit == "pet" then meta.isPetTarget = true end
		if castGUID then attrState.pendingDamageMeta[castGUID] = meta end
		attrState.lastSentDamageCast = { spellID = spellID, time = now, meta = meta }
	end
end

function NameplateSCT:UNIT_SPELLCAST_START(event, unit, castGUID, spellID)
	if not event then return end
	if unit ~= "player" and unit ~= "pet" then return end
	if not spellID or isSecretValue(spellID) then return end
	if isHealCapableSpell(spellID) and castGUID and not attrState.pendingCastMeta[castGUID] then
		attrState.pendingCastMeta[castGUID] = captureCastMeta(nil, true)
	end
	if isDamageCapableSpell(spellID) and castGUID and not attrState.pendingDamageMeta[castGUID] then
		local meta = captureCastMeta(nil, false)
		meta.isAoe = spells.AOE_DAMAGE_SPELLS[spellID] == true or spells.GROUND_AOE_DAMAGE_SPELLS[spellID] == true
		attrState.pendingDamageMeta[castGUID] = meta
	end
end

function NameplateSCT:UNIT_SPELLCAST_CHANNEL_START(event, unit, castGUID, spellID)
	if not event then return end
	if unit ~= "player" and unit ~= "pet" then return end
	if not spellID or isSecretValue(spellID) then return end
	local now = GetTime()
	pruneExpiredAttribution(now)

	local profile = self.db and self.db.profile
	local mode = effectiveAttributionMode(profile)
	local isStrict = (mode ~= "balanced" and mode ~= "all")

	if isHealCapableSpell(spellID) then
		local meta = takeCastMeta(attrState.pendingCastMeta, attrState.lastSentCast, castGUID, spellID, now) or captureCastMeta(nil, true)
		local isAoeHeal = spells.AOE_HEAL_SPELLS[spellID] == true or (not isStrict and not metaHasPinnedTarget(meta))
		attrState.activeHealChannel = { spellID = spellID, castGUID = castGUID, startedAt = now, isAoe = isAoeHeal, meta = meta }
		attrState.lastHealCastTime, attrState.lastHealSpellID = now, spellID
		attrState.lastHealPetOnly = (spellID == 136 or unit == "pet")
		attrState.lastHealSelfOnly = spells.SELF_ONLY_HEAL_SPELLS[spellID]
		attrState.lastHealAoe = isAoeHeal
		attrState.lastHealHitsLeft = isAoeHeal and nil or 1
		attrState.lastHealCastMeta = meta
		recordHealRecipient(spellID, meta, unit, now)
	end
	if isDamageCapableSpell(spellID) then
		local meta = takeCastMeta(attrState.pendingDamageMeta, attrState.lastSentDamageCast, castGUID, spellID, now)
			or captureCastMeta(nil, false)
		local isAoe = (meta and meta.isAoe)
			or spells.AOE_DAMAGE_SPELLS[spellID] == true
			or spells.GROUND_AOE_DAMAGE_SPELLS[spellID] == true
			or (not isStrict and not metaHasPinnedTarget(meta))
		-- How many hits this channel may still attribute. A channel is one damage stream, but a
		-- channeled multi-hit cast (Arcane Missiles, Mind Flay, Drain Soul) fires a number per
		-- missile/tick, so a known multi-hit channel gets a generous cap instead of one; a
		-- single-hit channel leaves it nil (no cap). Everything is bounded by the channel's own
		-- age (DAMAGE_CHANNEL_MAX) and, for AoE, the per-plate school check.
		local channelHits
		if spells.AOE_MULTI_HIT_SPELLS[spellID] or spells.AOE_DAMAGE_SPELLS[spellID] then
			channelHits = 24
		end
		attrState.activeDamageChannel = {
			spellID = spellID,
			castGUID = castGUID,
			startedAt = now,
			isAoe = isAoe,
			meta = meta,
			hitsLeft = channelHits,
			schoolMask = isForever and spells.schoolMaskFor(spellID) or nil,
		}
		recordDamageCast(spellID, meta, unit, now, true)
	end
end

function NameplateSCT:UNIT_SPELLCAST_CHANNEL_STOP(event, unit, castGUID, spellID)
	if not event then return end
	if unit ~= "player" and unit ~= "pet" then return end
	if attrState.activeHealChannel and (not castGUID or attrState.activeHealChannel.castGUID == castGUID or attrState.activeHealChannel.spellID == spellID) then
		attrState.activeHealChannel = nil
	end
	if attrState.activeDamageChannel and (not castGUID or attrState.activeDamageChannel.castGUID == castGUID or attrState.activeDamageChannel.spellID == spellID) then
		attrState.activeDamageChannel = nil
	end
end

function NameplateSCT:UNIT_SPELLCAST_SUCCEEDED(event, unit, castGUID, spellID)
	if not event then return end
	if unit ~= "player" and unit ~= "pet" then return end
	if not spellID or isSecretValue(spellID) then return end
	local now = GetTime()
	attrState.attributedSpell = { id = spellID, at = now }
	pruneExpiredAttribution(now)

	local profile = self.db and self.db.profile
	local mode = effectiveAttributionMode(profile)
	local isStrict = (mode ~= "balanced" and mode ~= "all")

	if isHealCapableSpell(spellID) then
		local meta = takeCastMeta(attrState.pendingCastMeta, attrState.lastSentCast, castGUID, spellID, now)
		local isAoeHeal = spells.AOE_HEAL_SPELLS[spellID] == true
			or (not isStrict and meta ~= nil and meta.rawTargetName == nil and not metaHasPinnedTarget(meta))
		attrState.lastHealCastTime, attrState.lastHealSpellID = now, spellID
		attrState.lastHealPetOnly = (spellID == 136 or unit == "pet")
		attrState.lastHealSelfOnly = spells.SELF_ONLY_HEAL_SPELLS[spellID]
		attrState.lastHealAoe = isAoeHeal
		attrState.lastHealHitsLeft = isAoeHeal and nil or 1
		attrState.lastHealCastMeta = meta
		recordHealRecipient(spellID, meta, unit, now)
	end
	if isDamageCapableSpell(spellID) then
		local meta = takeCastMeta(attrState.pendingDamageMeta, attrState.lastSentDamageCast, castGUID, spellID, now)
		recordDamageCast(spellID, meta, unit, now)
	end
end

---@param unit string
---@param plate any
---@param isPlayer boolean?
---@param onTarget boolean?
---@param mode string?
---@return boolean, any
local function isYourRecentHeal(unit, plate, isPlayer, onTarget, mode)
	local isPlayerUnit = isPlayer == true
	local isTargetUnit = onTarget == true
	if not isPlayerUnit and safeUnitCanAttack(unit) then
		return false, nil
	end
	if mode == "all" then
		return true, nil
	end

	local isStrict = (mode ~= "balanced")
	local now = GetTime()
	local unitName = (not isPlayerUnit) and safeUnitName(unit) or nil
	local isPetUnit = (unit == "pet") or select(1, safeUnitIsUnit(unit, "pet")) or false

	if attrState.activeHealChannel then
		local age = now - attrState.activeHealChannel.startedAt
		if age >= 0 and age <= ATTR_CONST.HEAL_WINDOW.CHANNEL then
			if (not isStrict and attrState.activeHealChannel.isAoe)
				or (attrState.activeHealChannel.meta and unitMatchesMeta(unit, plate, isPlayerUnit, isPetUnit, unitName, isTargetUnit, attrState.activeHealChannel.meta, isStrict))
				or (not isStrict and not metaHasPinnedTarget(attrState.activeHealChannel.meta))
			then
				return true, attrState.activeHealChannel.spellID
			end
		else
			attrState.activeHealChannel = nil
		end
	end

	if attrState.lastHealCastTime then
		local age = now - attrState.lastHealCastTime
		local castWindow = isStrict and ATTR_CONST.HEAL_WINDOW.STRICT_CAST or ATTR_CONST.HEAL_WINDOW.CAST
		if age >= 0 and age <= castWindow and (attrState.lastHealHitsLeft == nil or attrState.lastHealHitsLeft > 0) then
			local matched
			if attrState.lastHealPetOnly then
				-- A pet cast still needs an explicit cast-target pin in strict mode: the
				-- victim being your pet does not identify who healed it.
				matched = (not isStrict and isPetUnit)
					or (isStrict and attrState.lastHealCastMeta ~= nil
						and unitMatchesMeta(unit, plate, isPlayerUnit, isPetUnit, unitName, isTargetUnit, attrState.lastHealCastMeta, true))
			elseif attrState.lastHealSelfOnly == "self" then
				matched = isPlayerUnit
			elseif attrState.lastHealSelfOnly == "self_or_pet" then
				matched = isPlayerUnit or isPetUnit
			elseif attrState.lastHealAoe then
				matched = not isStrict
			elseif attrState.lastHealCastMeta and (isStrict or metaHasPinnedTarget(attrState.lastHealCastMeta)) then
				matched = unitMatchesMeta(unit, plate, isPlayerUnit, isPetUnit, unitName, isTargetUnit, attrState.lastHealCastMeta,
					isStrict)
			else
				-- No explicit cast-target pin (e.g. secret targetName). Strict fails closed
				-- rather than spending a charge on an unidentified ally; balanced still
				-- spends one charge so at most one nearby ally is admitted per cast.
				matched = not isStrict
			end
			if matched then
				if attrState.lastHealHitsLeft ~= nil then
					attrState.lastHealHitsLeft = attrState.lastHealHitsLeft - 1
				end
				return true, attrState.lastHealSpellID
			end
		end
	end

	for i = #attrState.recentHealRecipients, 1, -1 do
		local entry = attrState.recentHealRecipients[i]
		local age = now - (entry.time or 0)
		if age >= 0 and age <= ATTR_CONST.HEAL_WINDOW.HOT then
			if (entry.isPlayer and isPlayerUnit)
				or (entry.plate and plate and entry.plate == plate)
				or (entry.isPet and isPetUnit)
				or (entry.name and unitName and namesMatch(entry.name, unitName))
			then
				-- The tail exists for your HoT's ticks, but a direct heal from another healer on the
				-- same recipient looks identical. Strict admits one number per HoT tick interval;
				-- anything faster is somebody else's heal spam on a shared target.
				if isStrict and (now - (entry.lastDrawAt or 0)) < ATTR_CONST.HEAL_WINDOW.HOT_GAP then
					return false, nil
				end
				entry.lastDrawAt = now
				return true, entry.spellID
			end
		end
	end

	return false, nil
end

---@param unit string
---@param action string
---@param flagText string?
---@param schoolMask any
---@param plate any
---@param onTarget boolean?
---@param isMiss boolean?
---@param profile table
---@return boolean isYours, boolean isAutoAttack, any spellID, string?
local function isYourDamageOrMiss(unit, action, flagText, schoolMask, plate, onTarget, isMiss, profile)
	local isTargetUnit = (onTarget == true) or (unit == "target")
	if not isTargetUnit and plate then
		local targetPlate = getNamePlateForUnit("target")
		if targetPlate and targetPlate == plate then
			isTargetUnit = true
		end
	end
	local mode = effectiveAttributionMode(profile)
	if safeUnitIsFriend(unit) then
		return false, false, nil
	end
	local canAttack, canAttackKnown = safeUnitAttackable(unit)
	if canAttackKnown and not canAttack then
		return false, false, nil
	end

	local now = GetTime()
	local unitName = safeUnitName(unit)
	-- The plate frame is what both the damage and the miss paths key a hit on; screen mode has
	-- no plate, so the unit token stands in for it.
	local hitKey = plate or unit
	local allowDots = (not profile) or (profile.attributePlayerDots ~= false)
	local allowAoe = (not profile) or (profile.attributeAoeCasts ~= false)
	local allowPet = (not profile) or (profile.attributePetTargets ~= false)
	local isPetTarget = allowPet and safeUnitExists("pet") and swingCarry.unitIsPetTarget(unit)
	local isPhysical = (action == "SWING")
		or (not schoolMask)
		or isSecretValue(schoolMask)
		or (not canaccessvalue(schoolMask))
		or schoolMask == 0
		or schoolMask == SCHOOL_MASK_PHYSICAL

	if mode == "all" then
		local isAuto = (action == "SWING" or action == "RANGE")
			or (isTargetUnit and isAutoAttacking() and isPhysical)
		return true, isAuto, nil
	end

	local isStrict = (mode ~= "balanced")
	local hasDot = allowDots and hasPlayerAura(unit, "HARMFUL|PLAYER") or false

	-- Priority 1: Targeted offensive ability casts matching this unit (prefer non-auto casts first).
	-- An active damage channel owns only the hits it can attribute: its own branch below is
	-- what counts them (and caps them), so the cast-entry match must not spend the same charge
	-- first and leave the channel branch with nothing. A hit the channel refuses (school, plate
	-- or target) falls through to the cast entries instead, so an unrelated pending cast --
	-- Fireball during Blizzard -- can still match.
	local channelOwnsHits = false
	if attrState.activeDamageChannel then
		local channelAge = now - (attrState.activeDamageChannel.startedAt or 0)
		if channelAge >= 0 and channelAge <= ATTR_CONST.DAMAGE_CHANNEL_MAX then
			local channel = attrState.activeDamageChannel
			if channel.isAoe then
				local engaged, engagedKnown = isUnitEngagedWithPlayer(unit)
				local channelOffTargetAllowed
				if isStrict then
					channelOffTargetAllowed = isTargetUnit or isPetTarget
				else
					channelOffTargetAllowed = isTargetUnit or isPetTarget or (not engagedKnown) or engaged
						or hasDot
				end
				channelOwnsHits = channelOffTargetAllowed and aoeSchoolMatches(channel, schoolMask)
			else
				channelOwnsHits = channel.meta ~= nil
					and (channel.hitsLeft or 1) > 0
					and unitMatchesMeta(unit, plate, false, isPetTarget, unitName, isTargetUnit, channel.meta)
					and aoeSchoolMatches(channel, schoolMask)
			end
		end
	end
	if action ~= "SWING" and not channelOwnsHits then
		for i = #attrState.pendingDamageCasts, 1, -1 do
			local entry = attrState.pendingDamageCasts[i]
			local age = now - (entry.time or 0)
			-- A next-swing ability's damage only arrives on its own SPELL/DAMAGE hit. The
			-- converted swing also arrives here (WOUND), and Priority 4 is what refuses it;
			-- letting it match here would spend the charge on the converted swing's secret
			-- zero and lose the real number entirely.
			local blocksNextSwing = spells.NEXT_SWING_ABILITIES[entry.spellID]
				and action ~= "SPELL" and action ~= "DAMAGE"
			if not blocksNextSwing and not entry.isAoe and not entry.isAutoAttack and (entry.hitsLeft or 0) > 0
				and (not entry.isPet or allowPet)
				and age >= 0 and age <= (entry.window or ATTR_CONST.DAMAGE_CAST_WINDOW)
				and aoeSchoolMatches(entry, schoolMask)
				and unitMatchesMeta(unit, plate, false, isPetTarget, unitName, isTargetUnit, entry)
			then
				entry.hitsLeft = entry.hitsLeft - 1
				local d = NameplateSCT.diagnostics
				if d then
					if age > ATTR_CONST.DAMAGE_CAST_WINDOW then d.castLateMatched = d.castLateMatched + 1 end
					-- Only a hit the school check actually had to decide: a cast with a known
					-- school and a readable, non-zero hit school. Anything else would have
					-- matched on target alone, so counting it would overstate the filter.
					if entry.schoolMask and entry.schoolMask ~= 0 and type(schoolMask) == "number"
						and canaccessvalue(schoolMask) and not isSecretValue(schoolMask) and schoolMask ~= 0 then
						d.castSchoolFiltered = d.castSchoolFiltered + 1
					end
				end
				if spells.NEXT_SWING_ABILITIES[entry.spellID] then
					-- This ability rode a MainHand swing and consumed it. Remember where it landed
					-- and clear the pending MainHand stamp so neither the converted swing report
					-- nor another group member's swing can claim it (OffHand stamps stay intact).
					swingCarry.landedAt[hitKey] = now
					swingCarry.stamps[0] = 0
					swingCarry.stampPlates[0] = nil
				end
				return true, false, entry.spellID
			end
		end
	end

	-- Priority 1b: Explicit auto-repeat casts (Auto Shot 75 / Shoot wand 5019).
	for i = #attrState.pendingDamageCasts, 1, -1 do
		local entry = attrState.pendingDamageCasts[i]
		local age = now - (entry.time or 0)
		if entry.isAutoAttack and (entry.hitsLeft or 0) > 0
			and age >= 0 and age <= (entry.window or 1.5)
			and aoeSchoolMatches(entry, schoolMask)
			and unitMatchesMeta(unit, plate, false, isPetTarget, unitName, isTargetUnit, entry)
		then
			entry.hitsLeft = entry.hitsLeft - 1
			return true, true, entry.spellID
		end
	end

	-- Priority 2: Active player DoT/debuff ("HARMFUL|PLAYER") like Flame Shock or Serpent Sting.
	-- Let physical hits on an actively melee-attacked target fall through so white swings stay white.
	-- In strict mode only the DoT's own periodic tick is admitted: a debuff on the victim proves
	-- the victim is dotted, not that this particular hit is yours.
	if hasDot and (action == "PERIODIC"
			or (not isStrict and (not isPhysical or not isTargetUnit or not isAutoAttacking())))
	then
		return true, false, nil
	end

	-- Priority 3: Active damage channel or recent AoE/ground cast gated by engagement on off-targets.
	local engaged, engagedKnown = isUnitEngagedWithPlayer(unit)
	local offTargetAllowed
	if isStrict then
		-- Only a confirmed target or pet target can carry your AoE. Threat engagement and a
		-- debuff on the victim say nothing about who dealt this hit, and admitting them is how
		-- another player's damage reached your plates.
		offTargetAllowed = isTargetUnit or isPetTarget
	else
		offTargetAllowed = isTargetUnit or isPetTarget or (not engagedKnown) or engaged or hasDot
	end

	-- Set when an in-window AoE cast/channel was refused on school alone. Such a hit is not
	-- your swing: Priority 4 must not admit it as a white hit (the pending-hit replay path
	-- depends on this — a queued cross-school hit is replayed through UNIT_COMBAT and would
	-- otherwise be confirmed by the stamp). Cleared once the matching cast expires.
	local aoeSchoolRejected = false

	if allowAoe and attrState.activeDamageChannel then
		local age = now - attrState.activeDamageChannel.startedAt
		if age >= 0 and age <= ATTR_CONST.DAMAGE_CHANNEL_MAX then
			if attrState.activeDamageChannel.isAoe then
				if offTargetAllowed and aoeSchoolMatches(attrState.activeDamageChannel, schoolMask) then
					return true, false, attrState.activeDamageChannel.spellID
				end
				if offTargetAllowed
					and not aoeSchoolMatches(attrState.activeDamageChannel, schoolMask) then
					aoeSchoolRejected = true
				end
			elseif attrState.activeDamageChannel.meta and unitMatchesMeta(unit, plate, false, isPetTarget, unitName, isTargetUnit, attrState.activeDamageChannel.meta)
				and (attrState.activeDamageChannel.hitsLeft or 1) > 0
			then
				if aoeSchoolMatches(attrState.activeDamageChannel, schoolMask) then
					-- A single-target channel (Drain Life, Mind Flay) may attribute a bounded
					-- number of hits: spend one so it can never attribute more than it could
					-- deal. The count is advisory (a channel is one damage stream) and the
					-- branch is bounded by the channel's own age.
					if attrState.activeDamageChannel.hitsLeft then
						attrState.activeDamageChannel.hitsLeft = attrState.activeDamageChannel.hitsLeft - 1
					end
					return true, false, attrState.activeDamageChannel.spellID
				end
				-- A mismatch never ends the channel: one stray hit (another caster's tick, a
				-- wand) must not block every later legitimate tick. It is only counted, so a
				-- report can show whether the school data disagrees with the client.
				attrState.activeDamageChannel.schoolMisses = (attrState.activeDamageChannel.schoolMisses or 0) + 1
				local d = NameplateSCT.diagnostics
				if d then d.channelSchoolMisses = d.channelSchoolMisses + 1 end
			end
		else
			attrState.activeDamageChannel = nil
		end
	end

	if allowAoe then
		local defaultAoeWindow = isStrict and ATTR_CONST.STRICT_AOE_CAST_WINDOW or ATTR_CONST.AOE_CAST_WINDOW
		for i = #attrState.pendingDamageCasts, 1, -1 do
			local entry = attrState.pendingDamageCasts[i]
			local age = now - (entry.time or 0)
			local capWindow = spells.GROUND_AOE_DAMAGE_SPELLS[entry.spellID] and ATTR_CONST.GROUND_AOE_WINDOW or defaultAoeWindow
			local window = math.min(entry.window or defaultAoeWindow, capWindow)
			if entry.isAoe and (entry.hitsLeft or 0) > 0 and age >= 0 and age <= window
				and offTargetAllowed
			then
				if aoeSchoolMatches(entry, schoolMask) and aoePlateAllowed(entry, hitKey, now) then
					entry.hitsLeft = entry.hitsLeft - 1
					markAoePlateHit(entry, hitKey, now, window)
					return true, false, entry.spellID
				end
				if not aoeSchoolMatches(entry, schoolMask) then
					aoeSchoolRejected = true
				end
			end
		end
	end

	-- Priority 4: Active melee auto-attack or ranged auto-shot on your current target.
	-- Your own combat state is not proof that THIS swing was yours, so strict mode admits at most
	-- one white number per weapon swing stamp (per hand/type, pinned to the plate you swung at):
	-- another player's swing in a group or raid cannot claim your token.
	local rangedHit = (action == "RANGE")
	local matchedSwingKind, matchedSwingTs = nil, 0
	-- Set when strict mode has a swing stamp missing for this hit. It used to return
	-- "waiting for player swing" on the spot, which also skipped the pet check below:
	-- a pet hit on your shared target with no player stamp pending was discarded as
	-- waiting for a swing that was never yours. The hit now falls through to the pet
	-- interval first and only surfaces the waiting reason if the pet cannot take it.
	local waitingForSwing = false
	if rangedHit then
		local ts = swingCarry.stamps[2] or 0
		local sp = swingCarry.stampPlates[2]
		if ts > 0 and (now - ts) >= 0 and (now - ts) <= ATTR_CONST.SWING_WINDOW.PLAYER
			and (not sp or not plate or sp == plate)
		then
			matchedSwingKind, matchedSwingTs = 2, ts
		end
	else
		-- WOUND is the client's one damage string for melee, ranged and spell hits alike
		-- (CombatFeedback_OnCombatEvent), so the action cannot split the kinds: the pending
		-- stamp does. Prefer the oldest fresh MainHand (0), OffHand (1) or Ranged (2) stamp
		-- matching this plate; a kind with no fresh stamp simply does not compete.
		for kind = 0, 2 do
			local ts = swingCarry.stamps[kind] or 0
			local sp = swingCarry.stampPlates[kind]
			if ts > 0 and (now - ts) >= 0 and (now - ts) <= ATTR_CONST.SWING_WINDOW.PLAYER
				and (not sp or not plate or sp == plate)
			then
				if not matchedSwingKind or ts < matchedSwingTs then
					matchedSwingKind, matchedSwingTs = kind, ts
				end
			end
		end
	end
	if isTargetUnit and not aoeSchoolRejected and (isAutoAttacking() or matchedSwingKind ~= nil) then
		if isPhysical or action == "SWING" or action == "RANGE" then
			-- An on-next-swing ability (Heroic Strike, Raptor Strike, Cleave, Maul, Mongoose Bite)
			-- rides one of your MainHand swings and consumes it. Only block when no independent
			-- OffHand stamp is pending, so dual-wield OffHand white hits still draw cleanly.
			if action ~= "RANGE" and not isMiss and matchedSwingKind ~= 1 then
				local landed = swingCarry.landedAt[hitKey]
				local converted = landed and (now - landed) >= 0
					and (now - landed) <= ATTR_CONST.SWING_WINDOW.NEXT_SWING_LANDED
				if not converted then
					for i = #attrState.pendingDamageCasts, 1, -1 do
						local entry = attrState.pendingDamageCasts[i]
						local age = now - (entry.time or 0)
						-- Only a charge that has not landed yet can be riding this swing; once it
						-- has landed, the timestamp above covers the swing it consumed and the
						-- next white swing is a real one again.
						if spells.NEXT_SWING_ABILITIES[entry.spellID] and (entry.hitsLeft or 0) > 0
							and age >= 0 and age <= ATTR_CONST.SWING_WINDOW.NEXT_SWING_PENDING
							and unitMatchesMeta(unit, plate, false, isPetTarget, unitName, isTargetUnit, entry)
						then
							converted = true
							break
						end
					end
				end
				if converted then
					return false, false, nil, "swing converted by an ability"
				end
			end

			local swingReady
			if not isStrict then
				swingReady = true
			elseif matchedSwingKind ~= nil then
				-- The client's own swing timer just reported that YOUR auto attack left on this
				-- target plate. Consume exactly this hand's stamp: a second physical hit from
				-- another player in the group cannot reuse it.
				swingCarry.stamps[matchedSwingKind] = 0
				swingCarry.stampPlates[matchedSwingKind] = nil
				swingReady = true
			elseif swingCarry.seenSwing then
				-- This client reports its own swings, and none is pending for this hand/plate:
				-- another player's swing (including their GLANCING blows) must not draw on
				-- the beat. Do not return yet: the pet interval below may still own this hit
				-- (a pet striking your shared target has no swing stamp of its own). Only if
				-- the pet cannot take it does the hit queue as waiting, so a reverse-ordered
				-- PLAYER_SWING arriving in the same instant can still confirm and draw it.
				waitingForSwing = true
				local d = NameplateSCT.diagnostics
				if d then
					-- Classify which part of the stamp check failed, so the report can
					-- tell "no stamp was ever live" apart from "stamp too old", "stamp
					-- on another plate" and "stamp for another hand/type".
					local newestStamp = 0
					local hasFreshPlate, hasFreshKindPlate = false, false
					for kind = 0, 2 do
						local ts = swingCarry.stamps[kind] or 0
						if ts > newestStamp then newestStamp = ts end
						local sp = swingCarry.stampPlates[kind]
						local stampAge = now - ts
						if ts > 0 and stampAge >= 0 and stampAge <= ATTR_CONST.SWING_WINDOW.PLAYER
							and (not sp or not plate or sp == plate) then
							hasFreshPlate = true
							if not rangedHit or kind == 2 then
								hasFreshKindPlate = true
							end
						end
					end
					if newestStamp <= 0 then
						d.waitNoStamp = (d.waitNoStamp or 0) + 1
					elseif hasFreshKindPlate then
						-- Unreachable through the matcher above; counted as stale so the
						-- four buckets always sum to the waiting total.
						d.waitStale = (d.waitStale or 0) + 1
					elseif hasFreshPlate then
						d.waitKind = (d.waitKind or 0) + 1
					elseif newestStamp > 0 and (now - newestStamp) <= ATTR_CONST.SWING_WINDOW.PLAYER then
						d.waitPlate = (d.waitPlate or 0) + 1
					else
						d.waitStale = (d.waitStale or 0) + 1
					end
					if newestStamp > 0 then
						local stampAge = now - newestStamp
						if stampAge >= 0 then
							d.waitAgeSum = (d.waitAgeSum or 0) + stampAge
							d.waitAgeCount = (d.waitAgeCount or 0) + 1
							if stampAge > (d.waitAgeMax or 0) then d.waitAgeMax = stampAge end
						end
					end
				end
			else
				-- Fallback only for clients that never fire PLAYER_SWING. If C_SwingTimer can
				-- explicitly confirm we are out of swing range (false, never nil), refuse.
				-- The pushed PLAYER_SWING_RANGE_UPDATE answer is preferred over polling; it is
				-- used only while it describes the plate this hit is on.
				local rangeType = rangedHit and 2 or 0
				local inRange = swingCarry.rangeInRange[rangeType]
				local rangePlate = swingCarry.rangePlate[rangeType]
				if inRange == nil or (rangePlate ~= nil and rangePlate ~= plate) then
					inRange = nil
					if C_SwingTimer and C_SwingTimer.IsTargetWithinSwingRange then
						local okRange, polled = pcall(C_SwingTimer.IsTargetWithinSwingRange, rangeType)
						if okRange and canaccessvalue(polled) and not isSecretValue(polled)
							and type(polled) == "boolean" then
							inRange = polled
						end
					end
				end
				local outOfSwingRange = (inRange == false)
				if outOfSwingRange then
					swingReady = false
				elseif attrState.lastAutoFallbackAt == 0 then
					swingReady = true
				else
					-- Each UNIT_COMBAT hit is one swing, and your own swings are periodic, so the
					-- next one is expected one weapon period after the last accepted swing. A hit
					-- that arrives off that beat is somebody else's swing on the same target and is
					-- refused individually; a much longer gap re-anchors the beat (target swap,
					-- range, stun, disarmed) instead of silently accepting everything after it.
					local period = strictSwingGap()
					local since = now - attrState.lastAutoFallbackAt
					swingReady = (since >= (period - ATTR_CONST.SWING_WINDOW.EARLY) and since <= (period + ATTR_CONST.SWING_WINDOW.LATE))
						or (since >= (period * 2.5))
				end
			end
			if swingReady then
				attrState.lastAutoFallbackAt = now
				local stampForLag = matchedSwingTs > 0 and matchedSwingTs or attrState.lastPlayerSwingAt
				local lag = now - stampForLag
				if stampForLag > 0 and lag >= 0 and lag <= 1.0 then
					local d = NameplateSCT.diagnostics
					if d then
						d.swingLagSum = d.swingLagSum + lag
						d.swingLagCount = d.swingLagCount + 1
						local bucket = math.floor(lag / 0.02) + 1
						if bucket > 10 then
							d.swingLagOverflow = d.swingLagOverflow + 1
						else
							d.swingLagBuckets[bucket] = (d.swingLagBuckets[bucket] or 0) + 1
						end
					end
				end
				if action ~= "RANGE" then
					-- This swing resolved just now, so its on-hit procs may follow.
					swingCarry.procHits = 0
				end
				-- The consuming stamp names the weapon: Ranged (2) is the auto shot, either
				-- melee hand is the auto attack. The beat fallback has no stamp, so it
				-- keeps the current-spell heuristic.
				local autoSpell
				if matchedSwingKind == 2 then
					autoSpell = ATTR_CONST.AUTO_SHOT_SPELL_ID
				elseif matchedSwingKind ~= nil then
					autoSpell = ATTR_CONST.AUTO_ATTACK_SPELL_ID
				else
					autoSpell = (attrState.autoAttackMelee or safeIsCurrentSpell(ATTR_CONST.AUTO_ATTACK_SPELL_ID))
						and ATTR_CONST.AUTO_ATTACK_SPELL_ID or ATTR_CONST.AUTO_SHOT_SPELL_ID
				end
				return true, true, autoSpell
			end
		end
	end

	-- Priority 4b: on-hit procs from your own weapon. Windfury extra attacks, paladin seal damage
	-- and weapon enchant procs are spell hits with no cast behind them; the only reason they exist
	-- is that your swing just landed, so they are admitted inside that swing's window and nowhere
	-- else. A plain physical swing is deliberately NOT admitted here: inside this window it cannot
	-- be told apart from another player's white hit, which strict mode exists to refuse.
	if isTargetUnit and isAutoAttacking() and not isMiss then
		-- The only admissible moment is the one the client itself reported for YOUR swing
		-- (C_SwingTimer PLAYER_SWING). The attack-speed beat is an inference and never opens this
		-- window: a hit admitted here has to be vouched for by the client, not by a guess.
		local since = now - attrState.lastPlayerSwingAt
		local isProcAction = (action ~= "PERIODIC") and (action ~= "RANGE") and (action ~= "SWING")
		if isProcAction and (action == "SPELL" or not isPhysical)
			and attrState.lastPlayerSwingAt > 0 and since >= 0 and since <= ATTR_CONST.SWING_WINDOW.PROC
			and swingCarry.procHits < ATTR_CONST.SWING_WINDOW.MAX_PROC_HITS
		then
			swingCarry.procHits = swingCarry.procHits + 1
			local d = NameplateSCT.diagnostics
			if d then d.procs = d.procs + 1 end
			-- Not an auto attack: a proc is its own hit and takes the ability animation and the
			-- school colour of the damage it dealt.
			return true, false, nil
		end
	end

	-- Priority 5: Your pet attacking its current target. Same rule as your own swings: the
	-- victim being your pet's target does not prove the attacker was your pet, so strict mode
	-- admits at most one per pet swing interval.
	if isPetTarget and (isPhysical or isMiss) then
		local petReady = (not isStrict) or (attrState.lastPetFallbackAt == 0)
		if not petReady then
			-- The pet has no swing timer event of its own, so the honest interval is its attack
			-- speed from the client: a fast pet is not throttled and a slow one cannot be flooded
			-- by somebody else's hits on its target. ATTR_CONST.STRICT_PET_SWING_GAP is the floor.
			local petGap = ATTR_CONST.STRICT_PET_SWING_GAP
			local speedFn = _G.UnitAttackSpeed
			if type(speedFn) == "function" then
				local ok, petSpeed = pcall(speedFn, "pet")
				if canaccessvalue(petSpeed) then
					if ok and not isSecretValue(petSpeed)
						and type(petSpeed) == "number" and petSpeed > 0.2
					then
						petGap = math.max(ATTR_CONST.STRICT_PET_SWING_GAP, math.min(2.2, petSpeed * 0.9))
					end
				end
			end
			petReady = (now - attrState.lastPetFallbackAt) >= petGap
		end
		if petReady then
			attrState.lastPetFallbackAt = now
			local d = NameplateSCT.diagnostics
			if d then d.petAdmitted = (d.petAdmitted or 0) + 1 end
			return true, false, nil
		end
	end

	if hasDot and isMiss then
		return true, false, nil
	end

	-- A school-rejected AoE hit must not queue as "waiting for player swing" either:
	-- the replay in PLAYER_SWING would re-enter UNIT_COMBAT and, without this gate,
	-- be confirmed by the stamp as a white hit.
	if aoeSchoolRejected then
		return false, false, nil
	end

	if waitingForSwing then
		return false, false, nil, "waiting for player swing"
	end

	return false, false, nil
end

local function recentAttributedSpell()
	if not attrState.attributedSpell.id or not attrState.attributedSpell.at then
		return nil
	end
	local age = GetTime() - attrState.attributedSpell.at
	if age < 0 or age > ATTR_CONST.ATTRIBUTION_WINDOW then
		return nil
	end
	return attrState.attributedSpell.id
end


--- Draw one heal on the unit that received it. Shared by both combat paths: the text, size,
--- colour and animation of a heal do not depend on where the event came from.
---@param unit string?
---@param amount any secret value on the restricted clients, never formatted there
---@param crit boolean
---@param spellId any
---@param guid string?
---@param spellName string? plain only; resolves the icon when the cast carried no spell id
---@return boolean?
function NameplateSCT:DrawHeal(unit, amount, crit, spellId, guid, spellName)
	local profile = self.db.profile
	if not profile.showHealing then return countDrop("healing is off") end

	local text
	local isSecretAmount = isSecretValue(amount)
	if isSecretAmount then
		-- The client hands the amount over as a secret value: it goes to SetText by identity,
		-- so not even a leading "+" may be added to it.
		text = amount
	elseif type(amount) == "number" then
		text = "+" .. self:truncateText(amount)
	else
		text = tostring(amount)
	end

	local animation = crit and profile.animations.healCrit or profile.animations.heal
	if animation == "disabled" then return countDrop("heal animation is disabled") end

	local size = profile.formatting.size
	if crit and profile.sizing.crits then
		size = size * profile.sizing.critsScale
	end
	if not size or size < 5 then size = 5 end

	local red, green, blue = self:GetHealColor(crit)
	self:DisplayText(guid, text, size, animation, spellId, crit and true or false, spellName, unit, red, green, blue, "heal")
end

--- Combat-log heals: the destination GUID names the unit that was healed.
---@param guid string
---@param spellName string?
---@param amount any
---@param crit boolean
---@param spellId any
---@return boolean?
function NameplateSCT:HealEvent(guid, spellName, amount, crit, spellId)
	if not self.db.profile.showHealing then return countDrop("healing is off") end
	local onPlayer = (not isSecretValue(guid)) and (guid == playerGUID)
	local unit
	if onPlayer then
		unit = "player"
	elseif not isSecretValue(guid) then
		unit = guidToUnit[guid]
	end
	if not unit then return countDrop("no nameplate for unit") end
	-- The name is only the icon fallback for casts that carried no spell id. A secret name must
	-- never reach GetSpellTexture, so it is dropped here; the amount, which is allowed to stay
	-- secret, still draws.
	local plainSpellName
	if spellName and not isSecretValue(spellName) then plainSpellName = spellName end
	return self:DrawHeal(unit, amount, crit and true or false, spellId, onPlayer and nil or guid, plainSpellName)
end

function NameplateSCT:UNIT_COMBAT(event, unit, action, flagText, amount, schoolMask)
	if event ~= "UNIT_COMBAT" then return end
	-- An expired tight probe restores the shipping window before this hit is matched.
	self:SetSwingProbe()
	local d = self.diagnostics
	if d then
		d.events = d.events + 1; d.lastEvent = GetTime()
	end
	if not unit or not action then return end
	if isSecretValue(unit) or isSecretValue(action) then return end
	if d then d.actions[action] = (d.actions[action] or 0) + 1 end
	if d then
		d.units = d.units or {}
		d.units[unit] = (d.units[unit] or 0) + 1
	end
	-- A raid or group member's own hit, or the damage they take, must never be drawn: only
	-- your numbers are shown. The guard reads the unit token, compares it with the player
	-- through UnitIsUnit's precondition, and caches the plain answer.
	if isOtherGroupMember(unit) then return countDrop("another group member") end
	local profile = self.db.profile
	if not profile.enabled then return countDrop("addon disabled") end

	local isHeal = (action == "HEAL")
	if action == "ENERGIZE" then return countDrop("resource gains are not drawn") end
	local isMiss = ATTR_CONST.MISS_ACTIONS[action] == true
	if not isHeal and not isMiss and not ATTR_CONST.HIT_ACTIONS[action] then return countDrop("unknown action") end
	if isHeal and not profile.showHealing then return countDrop("healing is off") end
	if isMiss and not profile.showMisses then return countDrop("misses off") end

	-- WOUND is every kind of damage at once, so its switch cannot be chosen before
	-- attribution knows which stamp or cast produced the hit; the post-attribution
	-- gate below applies the matching switch.
	local category = (not isHeal and not isMiss and action ~= "WOUND") and ATTR_CONST.DAMAGE_CATEGORY[action] or nil
	if category and not self:IsHitCategoryEnabled(category) then return countDrop("that kind of damage is off") end

	-- The client says whether the hit was a crit. Forever does not expose a combat log, but
	-- UNIT_COMBAT carries the same flags Blizzard's own combat feedback reads.
	local crit = (flagText == "CRITICAL" or flagText == "CRUSHING")

	-- Resolve the anchor first: nameplate mode needs a plate, screen mode does not.
	local isPlayer = (unit == "player")
	local derivedToken = isTargetOfTargetToken(unit)
	if not isPlayer then
		-- Damage you take can arrive under an alias that points at you: while a mob is
		-- hitting you, your target's target is you. Promote it to the player token ONLY when
		-- confirmed to be the player; otherwise drop derived *target aliases (targettarget,
		-- focustarget, party1target, ...) instead of assuming who they name.
		local isSelf, answered = safeUnitIsUnit(unit, "player")
		if answered and isSelf then
			isPlayer = true
			unit = "player"
		elseif derivedToken and unit ~= "pettarget" then
			-- "pettarget" is the one derived alias that names your own damage source's
			-- victim; it proceeds (its plate resolves via includeForbidden) and strict
			-- attribution still gates it to the pet interval. Every other alias drops.
			return countDrop("target-of-target is not you")
		end
	end
	-- "Damage you take" gates damage; a heal on you is its own category.
	if isPlayer and not isHeal and not profile.personal then return countDrop("damage you take is off") end

	local screenMode = self:IsScreenMode()
	local plate = (not isPlayer) and getNamePlateForUnit(unit) or nil
	if not isPlayer and not screenMode and not plate then
		return countDrop(isTargetOfTargetToken(unit) and "target-of-target has no plate" or "no nameplate for unit")
	end

	local isSecretAmount = isSecretValue(amount)
	if not isHeal and not isMiss and not isSecretAmount and type(amount) == "number" then
		-- A zero amount is not a hit. The client reports the swing an on-next-swing ability
		-- consumed as damage with no number of its own, and Blizzard's own floating text drops
		-- those too (`CombatText.lua`: `if data == 0 then return end`). A secret amount cannot be
		-- tested — that is the point of a secret value — so there the converted swing is caught
		-- by its attribution instead.
		if amount == 0 then
			return countDrop("zero damage")
		end
		local floor = math.max(profile.sizing.hideSmallHitsThreshold or 0, profile.minDamage or 0)
		if floor > amount then
			return countDrop("under the damage threshold")
		end
	end

	-- Target state is best effort: when UnitIsUnit cannot answer we allow the check rather than
	-- hiding every number.
	local onTarget, targetKnown = false, false
	if not isPlayer then
		onTarget, targetKnown = safeUnitIsUnit(unit, "target")
	end

	-- displayOffTargetText is honoured on both paths: an off-target unit known not to be
	-- the target is dropped when the setting is off. An answer the client refused keeps the
	-- number, because hiding everything would be worse than an extra number.
	if not isPlayer and targetKnown and not onTarget and not profile.displayOffTargetText then
		return countDrop("off-target text is off")
	end

	-- Collapse the per-alias repeat of a hit already accepted for this plate. One hit is reported
	-- once per unit token that names the same mob, so the repeat always arrives from a different
	-- token; a second hit inside the window (the two extra attacks of one Windfury proc, say)
	-- arrives from the token that was just accepted. Checked before attribution so an alias does
	-- not consume cast charges, and updated only after attribution passes so a dropped
	-- third-party hit cannot block your own hit right after.
	local key = plate or (screenMode and ("screen-" .. tostring(unit)) or "player")
	local now = GetTime()
	local last = modernLastHit[key]
	if last and last.action == action and last.unit ~= unit
		and (now - last.time) <= ATTR_CONST.MODERN_DUPLICATE_WINDOW
	then
		last.time = now
		if d then d.duplicates = d.duplicates + 1 end
		return
	end

	local matchedHealSpellId
	local matchedDamageSpellId
	local isAutoAttack = false
	if isHeal then
		local okHeal
		okHeal, matchedHealSpellId = isYourRecentHeal(unit, plate, isPlayer, onTarget, effectiveAttributionMode(profile))
		if not okHeal then
			return countDrop("not your heal")
		end
	elseif not isPlayer then
		local okDamage, dropReason
		okDamage, isAutoAttack, matchedDamageSpellId, dropReason =
			isYourDamageOrMiss(unit, action, flagText, schoolMask, plate, onTarget, isMiss, profile)
		if not okDamage then
			if dropReason == "waiting for player swing" then
				-- Queue (FIFO) for the stamp that confirms it. The amount is stored by
				-- identity only — never tested, compared or formatted — and the entry
				-- expires ATTR_CONST.SWING_WINDOW.REVERSE after arrival, at the next swing.
				local queue = swingCarry.pendingHits
				if not queue then
					queue = {}
					swingCarry.pendingHits = queue
				end
				queue[#queue + 1] = {
					unit = unit,
					action = action,
					flagText = flagText,
					amount = amount,
					schoolMask = schoolMask,
					plate = plate,
					at = now,
				}
				-- Bounded: a flood of unconfirmed hits keeps only the freshest few,
				-- which are the only ones a near-future stamp can still confirm.
				while #queue > 4 do
					table.remove(queue, 1)
				end
				return countDrop(dropReason)
			end
			return countDrop(dropReason or "not your damage")
		end
	end

	-- Post-attribution switch for WOUND (see the pre-gate): the stamp kind that admitted
	-- the hit names its switch. Ranged auto-attacks carry ATTR_CONST.AUTO_SHOT_SPELL_ID (75; likewise
	-- the wand/throw auto-repeat ids), melee carries ATTR_CONST.AUTO_ATTACK_SPELL_ID (6603), damage
	-- you take is melee-gated as before, and a cast-admitted hit is spell damage.
	if action == "WOUND" and not isHeal and not isMiss then
		local woundCategory
		if isAutoAttack then
			woundCategory = (matchedDamageSpellId == ATTR_CONST.AUTO_SHOT_SPELL_ID
				or matchedDamageSpellId == 5019 or matchedDamageSpellId == 3018
				or matchedDamageSpellId == 2764) and "showRangedDamage" or "showMeleeDamage"
		elseif isPlayer then
			woundCategory = "showMeleeDamage"
		else
			woundCategory = "showSpellDamage"
		end
		if not self:IsHitCategoryEnabled(woundCategory) then return countDrop("that kind of damage is off") end
	end

	modernLastHit[key] = { action = action, time = now, unit = unit }

	if isHeal then
		return self:DrawHeal(unit, amount, crit, matchedHealSpellId or recentAttributedSpell())
	end

	if isMiss then
		local animation = isPlayer and profile.animationsPersonal.miss or profile.animations.miss
		if animation == "disabled" then return countDrop("miss animation is disabled") end

		local color
		if isPlayer then
			color = profile.useMissColorPersonal and profile.missColorPersonal
		else
			color = profile.useMissColor and profile.missColor
		end
		color = color or (isPlayer and defaults.profile.missColorPersonal or defaults.profile.missColor)

		local size = profile.formatting.size
		if (not isPlayer) and targetKnown and not onTarget and profile.useOffTargetAppearance then
			size = profile.offTargetFormatting.size
		end
		if (not isPlayer) and profile.sizing.miss then
			size = size * profile.sizing.missScale
		end
		if size < 5 then size = 5 end

		if d then d.misses = d.misses + 1 end
		local red, green, blue = hexToRGB(color)
		-- No crit pop for a miss: pass pow = false so the miss variants (no scale
		-- keyframes) and the classic miss styles run without the crit scale, keeping
		-- the number and its sibling shadow at one scale.
		self:DisplayText(nil, MISS_EVENT_STRINGS[action] or L["Missed"], size, animation,
			matchedDamageSpellId or recentAttributedSpell(), false, nil, unit, red, green, blue, "miss")
		return
	end

	-- A hit. Threshold filtering and the small-hit modifiers are numeric comparisons that a
	-- secret amount cannot survive, so with a secret amount the raw value goes straight to
	-- the FontString and the numeric modifiers are skipped.
	if isSecretAmount and d then d.secret = d.secret + 1 end

	local autoattack = (not isPlayer) and isAutoAttack
	local animation
	if isPlayer then
		animation = (crit and profile.animationsPersonal.crit) or profile.animationsPersonal.normal
	elseif autoattack then
		animation = (crit and profile.animations.autoattackcrit) or profile.animations.autoattack
	else
		animation = (crit and profile.animations.crit) or profile.animations.ability
	end
	if animation == "disabled" then return countDrop("animation is disabled") end

	local size = profile.formatting.size
	if (not isPlayer) and targetKnown and not onTarget and profile.useOffTargetAppearance then
		size = profile.offTargetFormatting.size
	end
	if crit and not isPlayer and profile.sizing.crits and (not autoattack or profile.sizing.autoattackcritsizing) then
		size = size * profile.sizing.critsScale
	end
	if not size or size < 5 then size = 5 end

	local text
	if isSecretAmount then
		text = amount
	elseif type(amount) == "number" then
		text = self:truncateText(amount)
		if isPlayer then text = "-" .. text end
	else
		text = tostring(amount)
	end

	local colorSpellName = autoattack and "melee" or nil
	local red, green, blue = self:GetTextColor(isPlayer, schoolMask, colorSpellName, crit)
	self:DisplayText(nil, text, size, animation, matchedDamageSpellId or recentAttributedSpell(), crit, nil, unit, red,
		green, blue, "damage")
end

-------------
-- DISPLAY --
-------------

local function commaSeperate(number)
	-- https://stackoverflow.com/questions/10989788/lua-format-integer
	local _, _, minus, int, fraction = tostring(number):find('([-]?)(%d+)([.]?%d*)')
	if not int then
		return tostring(number)
	end
	int = int:reverse():gsub("(%d%d%d)", "%1,")
	return minus .. int:reverse():gsub("^,", "") .. fraction
end

function NameplateSCT:truncateText(amount)
	if isSecretValue(amount) then
		return amount
	end
	if type(amount) ~= "number" then
		return tostring(amount)
	end
	local text
	if self.db.profile.truncateMethod == 'NONE' then
		if (self.db.profile.commaSeperate) then
			text = commaSeperate(amount)
		else
			text = tostring(amount)
		end
	elseif self.db.profile.truncateMethod == 'WESTERN' then
		local unitLetter = ''
		if self.db.profile.truncateLetter then
			unitLetter = 'k'
		end

		if amount >= 1000000 and self.db.profile.truncateLetter then
			text = string.format("%.1fM", amount / 1000000)
		elseif amount >= 10000 then
			text = string.format("%.0f%s", amount / 1000, unitLetter)
		elseif amount >= 1000 then
			text = string.format("%.1f%s", amount / 1000, unitLetter)
		else
			text = tostring(amount)
		end
	elseif self.db.profile.truncateMethod == 'EASTASIA' then
		local unitLetter = ''
		if self.db.profile.truncateLetter then
			unitLetter = L["Truncate Letter East Asia"]
			if unitLetter == 'Truncate Letter East Asia' then
				-- miss locale, Use its pronunciation instead
				-- 'w' means 'wan', 1wan = 10000
				unitLetter = 'w'
			end
		end

		if amount >= 100000 then
			text = string.format("%.0f%s", amount / 10000, unitLetter)
		elseif amount >= 10000 then
			text = string.format("%.1f%s", amount / 10000, unitLetter)
		else
			text = tostring(amount)
		end
	else
		-- Never reach
		text = tostring(amount)
	end

	return text
end

local numDamageEvents = 0
local lastDamageEventTime
local runningAverageDamageEvents = 0
function NameplateSCT:DamageEvent(guid, spellName, amount, overkill, school, crit, spellId, absorbed, category, isPet)
	if isPet and not self:IsHitCategoryEnabled("showPetDamage") then return countDrop("pet damage is off") end
	if category and not self:IsHitCategoryEnabled(category) then return countDrop("that kind of damage is off") end
	local isSecretAmount = isSecretValue(amount)
	if isSecretAmount and NameplateSCT.diagnostics then
		NameplateSCT.diagnostics.secret = NameplateSCT.diagnostics.secret + 1
	end
	local isSecretAbsorbed = isSecretValue(absorbed)
	local isSecretCrit = isSecretValue(crit)

	amount = amount or 0
	absorbed = absorbed or 0
	-- A GUID can only be compared or used as a plate key when the client lets us read it; the
	-- combat log hands over plain strings, and the guard is what proves that to the analyzer.
	local plainGuid = not isSecretValue(guid)
	local onPlayer = plainGuid and guid == playerGUID

	-- Hide small hits: the relative threshold and the absolute minimum both apply
	if not isSecretAmount and not isSecretAbsorbed then
		-- A zero is not damage. An ability that converts your swing reports the swing with no
		-- number of its own, and Blizzard's own floating text drops those too; a fully absorbed
		-- hit keeps its whole value in `absorbed` and still draws.
		if amount == 0 and absorbed == 0 then
			return countDrop("zero damage")
		end
		local floor = math.max(self.db.profile.sizing.hideSmallHitsThreshold or 0, self.db.profile.minDamage or 0)
		if floor > (amount + absorbed) then
			return countDrop("under the damage threshold")
		end
	end

	local text, animation, pow, size
	local red, green, blue = 1, 1, 1
	local autoattack = spellName == "melee" or spellName == "pet"
	local critFlag = (not isSecretCrit) and (crit == true or crit == 1)

	-- select an animation
	if (autoattack and critFlag) then
		animation = not onPlayer and self.db.profile.animations.autoattackcrit or self.db.profile.animationsPersonal
			.crit
		pow = true
	elseif (autoattack) then
		animation = not onPlayer and self.db.profile.animations.autoattack or self.db.profile.animationsPersonal.normal
		pow = false
	elseif (critFlag) then
		animation = not onPlayer and self.db.profile.animations.crit or self.db.profile.animationsPersonal.crit
		pow = true
	elseif (not autoattack and not critFlag) then
		animation = not onPlayer and self.db.profile.animations.ability or self.db.profile.animationsPersonal.normal
		pow = false
	end

	-- skip if this damage event is disabled
	if (animation == "disabled") then
		return countDrop("animation is disabled")
	end

	local unit
	if plainGuid then
		unit = guidToUnit[guid]
	end
	local isTarget = safeUnitIsUnit(unit, "target")

	if (not isTarget and not self.db.profile.displayOffTargetText) then
		return countDrop("off-target text is off")
	end

	if (self.db.profile.useOffTargetAppearance and not isTarget and not onPlayer) then
		size = self.db.profile.offTargetFormatting.size
	else
		size = self.db.profile.formatting.size
	end

	if not NameplateSCT.db.profile.showIconOnly then
		if isSecretAmount then
			text = amount
		else
			-- truncate
			text = self:truncateText(amount)

			-- if damage was done to the player, negate the amount.
			if onPlayer then
				text = ("-%s"):format(text)
			end

			if NameplateSCT.db.profile.showAbsorbDamage and not isSecretAbsorbed and absorbed > 0 then
				local absorbedText = self:truncateText(absorbed)
				text = L["%s (A: %s)"]:format(text, absorbedText)
			end
		end
		-- Colour is applied to the FontString, not woven into the text.
		red, green, blue = self:GetTextColor(onPlayer, school, spellName, critFlag)
	end

	-- shrink small hits
	if not isSecretAmount and (self.db.profile.sizing.smallHits or self.db.profile.sizing.smallHitsHide) and not onPlayer then
		if (not lastDamageEventTime or (lastDamageEventTime + ANIM_CONST.smallHitExpiryWindow < GetTime())) then
			numDamageEvents = 0
			runningAverageDamageEvents = 0
		end

		runningAverageDamageEvents = ((runningAverageDamageEvents * numDamageEvents) + amount) / (numDamageEvents + 1)
		numDamageEvents = numDamageEvents + 1
		lastDamageEventTime = GetTime()

		if ((not critFlag and amount < ANIM_CONST.smallHitMultiplier * runningAverageDamageEvents)
				or (critFlag and amount / 2 < ANIM_CONST.smallHitMultiplier * runningAverageDamageEvents)) then
			if self.db.profile.sizing.smallHitsHide then
				-- skip this damage event, it's too small
				return
			else
				size = size * self.db.profile.sizing.smallHitsScale
			end
		end
	end

	-- embiggen crit's size
	if (self.db.profile.sizing.crits and critFlag) and not onPlayer then
		if (autoattack and not self.db.profile.sizing.autoattackcritsizing) then
			-- don't embiggen autoattacks
			pow = false
		else
			size = size * self.db.profile.sizing.critsScale
		end
	end

	-- make sure that size is larger than 5
	if (size < 5) then
		size = 5
	end

	if NameplateSCT.db.profile.showIconOnly then
		self:DisplayIconWithoutText(guid, size, animation, spellId, pow, spellName)
	elseif (not isSecretAmount and type(overkill) == "number" and overkill > 0 and (self.db.profile.shouldDisplayOverkill or onPlayer)) then
		text = L["%s (O: %s)"]:format(text, self:truncateText(overkill))
		self:DisplayTextOverkill(guid, text, size, animation, spellId, pow, spellName, red, green, blue)
	else
		self:DisplayText(guid, text, size, animation, spellId, pow, spellName, nil, red, green, blue, "damage")
	end
end

function NameplateSCT:MissEvent(guid, spellName, missType, spellId)
	if not self.db.profile.showMisses then return end

	local text, animation, pow, size, color
	local plainGuid = not isSecretValue(guid)
	local unit
	if plainGuid then
		unit = guidToUnit[guid]
	end
	local isTarget = safeUnitIsUnit(unit, "target")
	local onPlayer = plainGuid and guid == playerGUID

	if not onPlayer then
		animation = self.db.profile.animations.miss
		color = self.db.profile.useMissColor and self.db.profile.missColor or defaults.profile.missColor
	else
		animation = self.db.profile.animationsPersonal.miss
		color = self.db.profile.useMissColorPersonal and self.db.profile.missColorPersonal or
			defaults.profile.missColorPersonal
	end

	-- No animation set, cancel out
	if (animation == "disabled") then return countDrop("miss animation is disabled") end

	if (self.db.profile.useOffTargetAppearance and not isTarget and not onPlayer) then
		size = self.db.profile.offTargetFormatting.size
	else
		size = self.db.profile.formatting.size
	end

	-- embiggen miss size
	if self.db.profile.sizing.miss and not onPlayer then
		size = size * self.db.profile.sizing.missScale
	end

	-- A miss is not a crit: no pop, so it renders in the configured style instead of the
	-- crit variant (see ShapeAnimationSpecs for the matching pop-free miss variants).
	pow = false

	if isSecretValue(missType) then
		text = missType
	else
		text = MISS_EVENT_STRINGS[missType] or L["Missed"]
	end
	local red, green, blue = hexToRGB(color)

	self:DisplayText(guid, text, size, animation, spellId, pow, spellName, nil, red, green, blue, "miss")
end

-- The icon only needs a hint: the spell id first, then the name. A secret name must never reach
-- GetSpellTexture, so the guard turns it into "no icon" instead of a tainted lookup. Heals,
-- damage, misses, overkill and icon-only all resolve their texture through here.
---@param spellId any
---@param spellName any
---@return (number|string)?
local function iconTexture(spellId, spellName)
	if spellId then return GetSpellTexture(spellId) end
	if spellName and not isSecretValue(spellName) then return GetSpellTexture(spellName) end
	return nil
end

function NameplateSCT:DisplayText(guid, text, size, animation, spellId, pow, spellName, unitOverride, red, green, blue, kind)
	local fontString
	local icon
	local unit = unitOverride
	if not unit and guid and not isSecretValue(guid) then
		unit = guidToUnit[guid]
	end
	local nameplate
	local screenMode = self:IsScreenMode()
	local isPersonal = (unit == "player")
		or (guid ~= nil and playerGUID ~= nil and not isSecretValue(guid) and guid == playerGUID)

	-- Where numbers about you are mounted: the configured screen area, or your character unit
	-- frame (the way PlateSCT's Incoming area can be placed over the frame, but built in).
	local unitFrame
	if isPersonal and self.db.profile.personalAnchor == "unitframe" then
		unitFrame = getPlayerUnitFrameAnchor()
	end

	if unitFrame then
		nameplate = unitFrame
	elseif screenMode then
		nameplate = self:GetScreenAnchor(isPersonal)
	else
		nameplate = getNamePlateForUnit(unit)

		-- if there isn't an anchor frame, make sure that there is a guidNameplatePosition cache entry
		if isPersonal and not nameplate then
			nameplate = "player"
		elseif (not nameplate) then
			return countDrop("no anchor for this number")
		end
	end

	fontString = getFontString()

	local d = self.diagnostics
	if d then
		d.drawn = d.drawn + 1
		d.lastDraw = GetTime()
	end

	fontString.NSCTText = text
	fontString:SetText(fontString.NSCTText)
	fontString:SetTextColor(red or 1, green or 1, blue or 1)

	fontString.NSCTFontSize = size
	fontString:SetFont(getFontPath(NameplateSCT.db.profile.font), fontString.NSCTFontSize,
		NameplateSCT.db.profile.fontFlag)
	applyShadow(fontString, size)
	-- GetStringHeight is SecretWhenAnchoringSecret: once this FontString holds a secret
	-- amount its height is secret too, and startHeight feeds arithmetic in powSizing. Keep
	-- it plain by measuring only when the client allows the read.
	local measured = fontString:GetStringHeight()
	if canaccessvalue(measured) and type(measured) == "number" and measured > 0 then
		fontString.startHeight = measured
	else
		fontString.startHeight = fontString.NSCTFontSize or 5
	end
	-- Same guard for the width: it is only a layout hint for the classic diamond grids,
	-- and a secret read must never reach arithmetic (the layout would raise on it).
	local measuredWidth = fontString:GetStringWidth()
	if canaccessvalue(measuredWidth) and not isSecretValue(measuredWidth)
		and type(measuredWidth) == "number" and measuredWidth > 0
	then
		fontString.textWidth = measuredWidth
	else
		fontString.textWidth = nil
	end
	fontString.pow = pow
	fontString.nsctKind = kind

	fontString.unit = unit
	fontString.guid = guid
	fontString.screenMode = screenMode

	local texture = iconTexture(spellId, spellName)
	if NameplateSCT.db.profile.showIcon and texture then
		icon = fontString.icon
		icon:Show()
		icon:SetTexture(texture)
		if MSQ and NameplateSCT.db.profile.enableMSQ then
			icon.button:SetSize(size * NameplateSCT.db.profile.iconScale, size * NameplateSCT.db.profile.iconScale)
			icon.button:SetPoint(
				inversePositions[NameplateSCT.db.profile.iconPosition],
				fontString,
				NameplateSCT.db.profile.iconPosition,
				NameplateSCT.db.profile.xOffsetIcon,
				NameplateSCT.db.profile.yOffsetIcon
			)
			icon.button:Show()
		else
			icon:SetSize(size * NameplateSCT.db.profile.iconScale, size * NameplateSCT.db.profile.iconScale)
			icon:SetPoint(
				inversePositions[NameplateSCT.db.profile.iconPosition],
				fontString,
				NameplateSCT.db.profile.iconPosition,
				NameplateSCT.db.profile.xOffsetIcon,
				NameplateSCT.db.profile.yOffsetIcon
			)
		end
		fontString.icon = icon
	else
		if fontString.icon then
			fontString.icon:Hide()
			if MSQ and NameplateSCT.db.profile.enableMSQ then
				fontString.icon.button:Hide()
			end
		end
	end
	local duration = NameplateSCT.db.profile.animations.animationspeed
	if animation == "fireworks" then
		duration = NameplateSCT.db.profile.animations.fireworksDuration
	end
	self:Animate(fontString, nameplate, duration, animation)
end

function NameplateSCT:DisplayIconWithoutText(guid, size, animation, spellId, pow, spellName, unitOverride)
	local fontString
	local icon
	local unit = unitOverride
	if not unit and guid and not isSecretValue(guid) then
		unit = guidToUnit[guid]
	end
	local nameplate
	local screenMode = self:IsScreenMode()

	if screenMode then
		local incoming = (unit == "player")
			or (guid and playerGUID and not isSecretValue(guid) and guid == playerGUID)
		nameplate = self:GetScreenAnchor(incoming)
	else
		nameplate = getNamePlateForUnit(unit)

		if unit == "player" and not nameplate then
			nameplate = "player"
		elseif guid and playerGUID and not isSecretValue(guid) and playerGUID == guid and not unit then
			nameplate = "player"
		elseif (not nameplate) then
			return countDrop("no anchor for this number")
		end
	end

	fontString = getFontString()
	fontString.NSCTText = ""
	fontString:SetText(fontString.NSCTText)
	applyShadow(fontString)
	fontString.NSCTFontSize = size
	fontString.startHeight = fontString.NSCTFontSize
	fontString.pow = pow

	if (fontString.startHeight <= 0) then
		fontString.startHeight = 5
	end

	fontString.unit = unit
	fontString.guid = guid
	fontString.screenMode = screenMode

	local texture = iconTexture(spellId, spellName)
	if NameplateSCT.db.profile.showIcon and texture then
		icon = fontString.icon
		icon:Show()
		icon:SetTexture(texture)
		if MSQ and NameplateSCT.db.profile.enableMSQ then
			icon.button:SetSize(size * NameplateSCT.db.profile.iconScale, size * NameplateSCT.db.profile.iconScale)
			icon.button:SetPoint(
				inversePositions[NameplateSCT.db.profile.iconPosition],
				fontString,
				NameplateSCT.db.profile.iconPosition,
				NameplateSCT.db.profile.xOffsetIcon,
				NameplateSCT.db.profile.yOffsetIcon
			)
			icon.button:Show()
		else
			icon:SetSize(size * NameplateSCT.db.profile.iconScale, size * NameplateSCT.db.profile.iconScale)
			icon:SetPoint(
				inversePositions[NameplateSCT.db.profile.iconPosition],
				fontString,
				NameplateSCT.db.profile.iconPosition,
				NameplateSCT.db.profile.xOffsetIcon,
				NameplateSCT.db.profile.yOffsetIcon
			)
		end
		fontString.icon = icon
	else
		if fontString.icon then
			fontString.icon:Hide()
			if MSQ and NameplateSCT.db.profile.enableMSQ then
				fontString.icon.button:Hide()
			end
		end
	end
	local duration = NameplateSCT.db.profile.animations.animationspeed
	if animation == "fireworks" then
		duration = NameplateSCT.db.profile.animations.fireworksDuration
	end
	self:Animate(fontString, nameplate, duration, animation)
end

function NameplateSCT:DisplayTextOverkill(guid, text, size, animation, spellId, pow, spellName, red, green, blue)
	local fontString
	local icon
	local nameplate = "player"

	fontString = getFontString()

	fontString.NSCTText = text
	fontString:SetText(fontString.NSCTText)
	fontString:SetTextColor(red or 1, green or 1, blue or 1)

	fontString.NSCTFontSize = size
	fontString:SetFont(getFontPath(NameplateSCT.db.profile.font), fontString.NSCTFontSize,
		NameplateSCT.db.profile.fontFlag)
	applyShadow(fontString, size)
	-- GetStringHeight is SecretWhenAnchoringSecret: once this FontString holds a secret
	-- amount its height is secret too, and startHeight feeds arithmetic in powSizing. Keep
	-- it plain by measuring only when the client allows the read.
	local measured = fontString:GetStringHeight()
	if canaccessvalue(measured) and type(measured) == "number" and measured > 0 then
		fontString.startHeight = measured
	else
		fontString.startHeight = fontString.NSCTFontSize or 5
	end
	-- Same guard for the width: it is only a layout hint for the ClassicNumbers grid,
	-- and a secret read must never reach arithmetic (the layout would raise on it).
	local measuredWidth = fontString:GetStringWidth()
	if canaccessvalue(measuredWidth) and not isSecretValue(measuredWidth)
		and type(measuredWidth) == "number" and measuredWidth > 0
	then
		fontString.textWidth = measuredWidth
	else
		fontString.textWidth = nil
	end
	fontString.pow = pow
	fontString.nsctKind = "damage"

	fontString.unit = "player"
	fontString.guid = guid
	local texture = iconTexture(spellId, spellName)
	if NameplateSCT.db.profile.showIcon and texture then
		icon = fontString.icon
		icon:Show()
		icon:SetTexture(texture)
		if MSQ and NameplateSCT.db.profile.enableMSQ then
			icon.button:SetSize(size * NameplateSCT.db.profile.iconScale, size * NameplateSCT.db.profile.iconScale)
			icon.button:SetPoint(
				inversePositions[NameplateSCT.db.profile.iconPosition],
				fontString,
				NameplateSCT.db.profile.iconPosition,
				NameplateSCT.db.profile.xOffsetIcon,
				NameplateSCT.db.profile.yOffsetIcon
			)
			icon.button:Show()
		else
			icon:SetSize(size * NameplateSCT.db.profile.iconScale, size * NameplateSCT.db.profile.iconScale)
			icon:SetPoint(
				inversePositions[NameplateSCT.db.profile.iconPosition],
				fontString,
				NameplateSCT.db.profile.iconPosition,
				NameplateSCT.db.profile.xOffsetIcon,
				NameplateSCT.db.profile.yOffsetIcon
			)
		end
		fontString.icon = icon
	else
		if fontString.icon then
			fontString.icon:Hide()
			if MSQ and NameplateSCT.db.profile.enableMSQ then
				fontString.icon.button:Hide()
			end
		end
	end
	local duration = NameplateSCT.db.profile.animations.animationspeed
	if animation == "fireworks" then
		duration = NameplateSCT.db.profile.animations.fireworksDuration
	end
	self:Animate(fontString, nameplate, duration, animation)
end

-------------
-- OPTIONS --
-------------

-- The Blizzard AddOns panel is a launcher, not a settings tree.
-- It used to mirror every saved setting in one very tall AceConfig page. That page cannot
-- scroll inside the client's options canvas, so the section ran off the bottom of the
-- window and nothing in it was reachable. The dashboard owns the settings now, so this
-- panel only says where they live and carries the one button that opens it.
local menu = {
	name = "NameplateSCT",
	handler = NameplateSCT,
	type = 'group',
	args = {
		nameplatesEnabled = {
			type = 'description',
			name = "|cFFFF0000" .. L["YOUR ENEMY NAMEPLATES ARE DISABLED, NAMEPLATESCT WILL NOT WORK!!"] .. "|r",
			hidden = function() return GetCVar("nameplateShowEnemies") == "1" end,
			order = 1,
			width = "full",
		},
		openDashboard = {
			type = 'execute',
			name = L["Open NameplateSCT dashboard"],
			desc = L["Opens the settings window. /nsct opens the same window."],
			func = function() NameplateSCT:OpenMenu() end,
			order = 2,
			width = "full",
		},
		whereSettingsLive = {
			type = 'description',
			name = L["Every setting, the profiles and the live combat-source counters are in that window."],
			order = 3,
			width = "full",
		},
	},
}

if isMidnight then
	menu.args = {
		disabledInMidnight = {
			type = 'description',
			name = "|cFFFF0000" ..
				L
				["Unfortunately Blizzard has not added a SCT API in Midnight, until they do this addon will not have any functionality."] ..
				"|r",
			order = 1,
			width = "full",
			fontSize = "large",
		},
		header = {
			type = 'header',
			name = "",
			order = 2,
		},
		blizzardToggleDesc = {
			type = 'description',
			name = L["If you want to enable or disable the blizzard SCT you can do so here"],
			order = 3,
			width = "full",
		},
		disableBlizzardFCT = {
			type = 'toggle',
			name = L["BlizzardSCT"],
			get = function() return readBlizzardCvar(blizzardCvar) == "1" end,
			set = function(_, newValue)
				writeBlizzardCvar(blizzardCvar, newValue and "1" or "0")
			end,
			order = 4,
			width = "full",
		},
		header2 = {
			type = 'header',
			name = "",
			order = 5,
		},
		thankYou = {
			type = 'description',
			name = "|cFFFFFF00" ..
				L
				["Thank you for the years of support, and hopefully we'll be able to bring NameplateSCT back in the future! - Justwait"] ..
				"|r",
			order = 6,
			width = "full",
		},
		openDashboard = {
			type = 'execute',
			name = L["Open NameplateSCT dashboard"],
			desc = L["Opens the settings window. /nsct opens the same window."],
			func = function() NameplateSCT:OpenMenu() end,
			order = 7,
			width = "full",
		},
	}
end

-- The legacy AceConfig panel is where the AceDB profiles group lives (AceDBOptions builds
-- an AceConfig table, which the custom window cannot render).
function NameplateSCT:OpenLegacyOptions()
	if not optionsMenuName then return end
	if not Settings or not Settings.OpenToCategory then return end
	pcall(Settings.OpenToCategory, optionsMenuName)
end

function NameplateSCT:OpenMenu()
	-- Options/Settings.lua owns the dashboard window. The AddOns panel is only a launcher
	-- for it now, so a dashboard that is missing or throws is reported instead of falling
	-- through to that panel - silently opening the wrong window is what made /nsct look
	-- broken while the addon had in fact never built its own settings UI.
	local openDashboard = self.OpenDashboard
	if not openDashboard then
		if self.Print then
			self:Print(L["the settings window did not load; the NameplateSCT section in the AddOns options opens it."])
		end
		self:OpenLegacyOptions()
		return
	end

	local opened, err = pcall(openDashboard, self)
	if not opened and self.Print then
		self:Print((L["could not open the settings window: %s"]):format(tostring(err)))
	end
end

function NameplateSCT:RegisterMenu()
	-- AceDBOptions can only do anything now that settings live in the profile namespace.
	local dbOptions = LibStub("AceDBOptions-3.0", true)
	if dbOptions and menu.args then
		local profiles = dbOptions:GetOptionsTable(self.db)
		if profiles then
			profiles.order = 900
			menu.args.profiles = profiles
		end
	end

	LibStub("AceConfigRegistry-3.0"):RegisterOptionsTable("NameplateSCT", menu)
	_, optionsMenuName = LibStub("AceConfigDialog-3.0"):AddToBlizOptions("NameplateSCT", "NameplateSCT")
end
