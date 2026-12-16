--------------------------------------------------------------------------------
-- Tests/harness/classic_client_test.lua
--------------------------------------------------------------------------------
-- Loads the addon as an unrestricted Classic client (TBC Anniversary, interface 20506,
-- CLEU path) and proves it initializes, subscribes correctly, and builds every settings
-- page without the Forever-only APIs this client does not have (C_SwingTimer absent,
-- legacy spell-info shapes).
--
-- Run: lua5.1 Tests/harness/classic_client_test.lua

--------------------------------------------------------------------------------
-- Tests/harness/unit_combat_test.lua
--------------------------------------------------------------------------------
-- Proves the Forever/Midnight combat path end to end without a game client:
-- the addon must subscribe to UNIT_COMBAT (never CLEU alone) when the client reports
-- secret restrictions, and a hit must reach FontString:SetText with the amount intact.
--
-- Run: lua5.1 Tests/harness/unit_combat_test.lua

local checks, failures = 0, 0

local function ok(condition, name, detail)
	checks = checks + 1
	if condition then
		print(("PASS  %s"):format(name))
	else
		failures = failures + 1
		print(("FAIL  %s%s"):format(name, detail and (": " .. tostring(detail)) or ""))
	end
end

local function eq(actual, expected, name)
	ok(actual == expected, name, ("expected %s, got %s"):format(tostring(expected), tostring(actual)))
end

--------------------------------------------------------------------------------
-- WoW API stubs
--------------------------------------------------------------------------------

local createdFontStrings = {}
local registeredEvents = {}
local createdFrames = {}

local function NewRegion(kind)
	local region = { _kind = kind }
	-- The main number sets NSCTText before writing; the shadow region never does, so this
	-- records the number's own FontString even though the shadow writes after it.
	region.SetText = function(self, value)
		self._text = value
		_G.__lastFontString = self
		if self.NSCTText ~= nil then _G.__lastNumberFontString = self end
	end
	region.GetText = function(self) return self._text end
	region.SetFormattedText = function(self, value) self._text = value end
	region.SetFont = function(self, path, size, flags) self._font = { path = path, size = size, flags = flags } end
	region.GetFont = function(self)
		local font = self._font or {}
		return font.path or "font", font.size or 13, font.flags or ""
	end
	region.SetTextHeight = function(self, height) self._textHeight = height end
	region.SetShadowOffset = function(self, x, y) self._shadowOffset = { x, y } end
	region.SetShadowColor = function() end
	-- tests can force a secret measurement (GetStringHeight is SecretWhenAnchoringSecret)
	region.GetStringHeight = function() return _G.__stringHeight or 12 end
	region.SetPoint = function(self, ...)
		local a = { ... }
		self._point = { a[1], a[4], a[5] }
		self._fullPoint = { a[1], a[2], a[3], a[4], a[5] }
	end
	region.GetPoint = function(self)
		if self._fullPoint then
			return unpack(self._fullPoint)
		end
	end
	region.SetAllPoints = function() end
	region.ClearAllPoints = function(self)
		self._point = nil
		self._fullPoint = nil
	end
	region.SetAlpha = function(self, value) self._alpha = value end
	region.GetAlpha = function(self) return self._alpha or 1 end
	region.SetDrawLayer = function() end
	region.SetParent = function(self, parent)
		self._parent = parent; return self
	end
	region.GetParent = function(self) return self._parent end
	region.Show = function(self) self._shown = true end
	region.Enable = function(self) self._enabled = true end
	region.Disable = function(self) self._enabled = false end
	region.IsEnabled = function(self) return self._enabled ~= false end
	region.RegisterForClicks = function() end
	region.SetShown = function(self, shown) self._shown = shown and true or false end
	region.Hide = function(self) self._shown = false end
	region.IsShown = function(self) return self._shown ~= false end
	region.SetSize = function(self, w, h) self._w, self._h = w, h end
	region.SetScale = function(self, value) self._scale = value end
	region.GetScale = function(self) return self._scale or 1 end
	region.SetClipsChildren = function(self, value) self._clipsChildren = value end
	region.GetWidth = function(self) return self._w or 0 end
	region.GetHeight = function(self) return self._h or 0 end
	region.SetWidth = function(self, w) self._w = w end
	region.SetHeight = function(self, h) self._h = h end
	region.SetTexture = function(self, texture) self._texture = texture end
	region.SetTexCoord = function() end
	region.SetVertexColor = function(self, r, g, b, a) self._color = { r, g, b, a } end
	region.SetColorTexture = function(self, r, g, b, a) self._color = { r, g, b, a } end
	region.SetJustifyH = function() end
	region.SetJustifyV = function() end
	region.SetWordWrap = function() end
	region.SetTextColor = function(self, r, g, b, a) self._textColor = { r, g, b, a } end
	region.SetNonSpaceWrap = function() end
	region.SetShadow = function() end
	region.SetTextInsets = function() end
	region.SetMaxLetters = function() end
	region.SetMaxLines = function() end
	region.SetMultiLine = function() end
	region.SetAutoFocus = function() end
	region.ClearFocus = function() end
	region.SetFocus = function() end
	region.HasFocus = function() return false end
	region.SetOrientation = function() end
	region.SetMinMaxValues = function(self, min, max) self._min, self._max = min, max end
	region.SetValueStep = function() end
	region.SetObeyStepOnDrag = function() end
	region.SetThumbTexture = function() end
	region.SetValue = function(self, value) self._value = value end
	region.GetValue = function(self) return self._value or 0 end
	region.SetHorizontalScroll = function() end
	region.SetVerticalScroll = function() end
	region.SetScrollChild = function(self, child) self._scrollChild = child end
	region.GetScrollChild = function(self) return self._scrollChild end
	region.CreateTexture = function() return NewRegion("texture") end
	region.CreateFontString = function(self)
		local fs = NewRegion("fontstring")
		fs._parent = self
		createdFontStrings[#createdFontStrings + 1] = fs
		return fs
	end
	return region
end

CreateFrame = function(frameType, name, parent)
	local frame = NewRegion(frameType)
	frame._name = name
	frame._scripts = {}
	frame._events = {}
	frame.SetScript = function(self, event, handler) self._scripts[event] = handler end
	frame.GetScript = function(self, event) return self._scripts[event] end
	frame.HookScript = function(self, event, handler) self._scripts[event] = handler end
	frame.SetFrameStrata = function() end
	frame.SetFrameLevel = function() end
	frame.RegisterEvent = function(self, event)
		self._events[event] = true
		registeredEvents[#registeredEvents + 1] = event
	end
	frame.RegisterUnitEvent = function(self, event) self._events[event] = true end
	frame.UnregisterAllEvents = function(self) self._events = {} end
	frame.UnregisterEvent = function(self, event) self._events[event] = nil end
	frame.RegisterForDrag = function() end
	frame.EnableMouse = function() end
	frame.SetMovable = function() end
	frame.SetClampedToScreen = function() end
	frame.SetToplevel = function() end
	frame.StartMoving = function() end
	frame.StopMoving = function() end
	frame.Raise = function() end
	frame.SetParent = function() end
	frame.SetID = function() end
	frame.AddLine = function() end
	frame.SetFading = function() end
	frame.EnableMouseWheel = function() end
	frame.SetBackdrop = function() end
	frame.SetBackdropColor = function() end
	frame.SetBackdropBorderColor = function() end
	createdFrames[#createdFrames + 1] = frame
	if name and _G then _G[name] = frame end
	return frame
end

UIParent = CreateFrame("Frame", "UIParent")
UIParent:SetSize(1920, 1080)
UISpecialFrames = {}

-- Client identity: Classic Anniversary (TBC 2.5.6), interface 20506.
WOW_PROJECT_ID = 14
WOW_PROJECT_TBC = 5
WOW_PROJECT_MAINLINE = 1

GetBuildInfo = function() return "2.5.6", "2.5.6.71321", "Dec 5 2026", 20506 end
GetLocale = function() return "enUS" end
GetTime = function() return _G.__now or 0 end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
GameFontHighlight = NewRegion("fontobject")
ChatFontNormal = NewRegion("fontobject")

-- Secret predicates on Classic are pass-through: they exist, but nothing is ever
-- secret and there are no restrictions. (Trimmed from the Forever harness, which
-- models restrictions ON with a SECRET sentinel — that shape must not leak in here.)
issecretvalue = function(value) return false end
canaccessvalue = function(value) return true end

C_Secrets = { HasSecretRestrictions = function() return false end }
C_CombatLog = { IsCombatLogRestricted = function() return false end }
local helpfulSpells = { [2061] = true, [774] = true, [109304] = true, [740] = true, [1243] = true }
local harmfulSpells = { [133] = true, [19434] = true, [8050] = true, [1978] = true, [2643] = true, [1680] = true, [421] = true }
C_Spell = {
	GetSpellTexture = function(spell)
		_G.__spellTextureArg = spell
		return nil
	end,
	GetSpellName = function(id)
		return _G.__spellNames and _G.__spellNames[id] or nil
	end,
	IsSpellHelpful = function(id) return helpfulSpells[id] == true end,
	IsSpellHarmful = function(id) return harmfulSpells[id] == true end,
	IsCurrentSpell = function(id) return _G.__currentSpells and _G.__currentSpells[id] == true or false end,
}

local function resolveUnit(unit)
	if unit == "target" and _G.__unitIsTarget then return _G.__unitIsTarget end
	return unit
end

C_UnitAuras = {
	GetUnitAuraInstanceIDs = function(unit, filter)
		local u = resolveUnit(unit)
		if filter == "HARMFUL|PLAYER" and _G.__playerHarmfulAuras and _G.__playerHarmfulAuras[u] then
			return _G.__playerHarmfulAuras[u]
		end
		if filter == "HELPFUL|PLAYER" and _G.__playerHelpfulAuras and _G.__playerHelpfulAuras[u] then
			return _G.__playerHelpfulAuras[u]
		end
		return {}
	end,
}

-- Nameplate anchors: a hit on "nameplate1" resolves to this frame.
local plateFrames = {}
C_NamePlate = {
	-- The client raises on target-of-target tokens; reproducing it here means a call
	-- site that forgets the guard fails the harness, not a player's chat frame.
	GetNamePlateForUnit = function(unit, includeForbidden)
		_G.__plateLookups = (_G.__plateLookups or 0) + 1
		if type(unit) == "string" and unit ~= "target" and string.sub(unit, -6) == "target"
			and not includeForbidden then
			error(
			"bad argument #1 to '?' (Target-of-target unit tokens are not allowed for this call. - Usage: local nameplate = C_NamePlate.GetNamePlateForUnit(unitToken [, includeForbidden]))",
				2)
		end
		return plateFrames[unit]
	end,
	GetNamePlates = function()
		local list = {}
		for unit in pairs(plateFrames) do list[#list + 1] = { name = unit } end
		return list
	end,
}

Enum = {
	Damageclass = {
		MaskPhysical = 0x1,
		MaskHoly = 0x2,
		MaskFire = 0x4,
		MaskNature = 0x8,
		MaskFrost = 0x10,
		MaskShadow = 0x20,
		MaskArcane = 0x40,
	}
}

SCHOOL_MASK_PHYSICAL = 0x1
SCHOOL_MASK_HOLY = 0x2
SCHOOL_MASK_FIRE = 0x4
SCHOOL_MASK_NATURE = 0x8
SCHOOL_MASK_FROST = 0x10
SCHOOL_MASK_SHADOW = 0x20
SCHOOL_MASK_ARCANE = 0x40

bit = bit or {}
bit.band = function(a, b)
	local result, bitval = 0, 1
	a, b = tonumber(a) or 0, tonumber(b) or 0
	while a > 0 and b > 0 do
		local abit, bbit = a % 2, b % 2
		if abit == 1 and bbit == 1 then result = result + bitval end
		a, b = (a - abit) / 2, (b - bbit) / 2
		bitval = bitval * 2
	end
	return result
end

strsplit = function(separator, text)
	local out = {}
	for piece in string.gmatch(text or "", "([^" .. separator .. "]+)") do out[#out + 1] = piece end
	return unpack(out)
end

GameTooltip = {
	SetOwner = function() end,
	SetText = function() end,
	Show = function() end,
	Hide = function() end,
	AddLine = function() end,
}

function UnitGUID() return "Player-1-0000" end

-- Tests can name one unit that is the player's target; everything else stays off-target.
function UnitIsUnit(a, b)
	if _G.__unitIsTarget and a == _G.__unitIsTarget and b == "target" then return true end
	if _G.__unitIsSelf and a == _G.__unitIsSelf and b == "player" then return true end
	if _G.__unitIsPetTarget and a == _G.__unitIsPetTarget and b == "pettarget" then return true end
	return false
end

function UnitIsDead(unit) return false end

-- Group membership is a plain boolean on every client; tests name the units that are members.
-- Group membership: UnitInParty returns a plain bool (Nilable = false); UnitInRaid returns a
-- raid INDEX (a number, Nilable = true) and can be secret. The stubs mirror those shapes so the
-- addon cannot pass by comparing a number with true.
function UnitInParty(unit) return _G.__groupUnits and _G.__groupUnits[unit] ~= nil or false end

function UnitInRaid(unit)
	if _G.__raidUnits then return _G.__raidUnits[unit] end
	return nil
end

function IsInRaid() return _G.__isInRaid == true end
function GetNumGroupMembers() return _G.__numGroupMembers or 0 end

function UnitExists(unit)
	if _G.__existingUnits then return _G.__existingUnits[unit] == true end
	if unit == "pet" then return _G.__hasPet == true end
	return true
end

function UnitCanAttack(a, b)
	local targetUnit = resolveUnit(b)
	if targetUnit == "player" or targetUnit == "pet" then return false end
	if _G.__hostileUnits and a == "player" then return _G.__hostileUnits[targetUnit] == true end
	if _G.__friendlyUnits and a == "player" and _G.__friendlyUnits[targetUnit] then return false end
	if _G.__unattackableUnits and a == "player" and _G.__unattackableUnits[targetUnit] then return false end
	return true
end

function UnitIsFriend(a, b)
	local targetUnit = resolveUnit(b)
	if targetUnit == "player" or targetUnit == "pet" then return true end
	if _G.__hostileUnits and a == "player" and _G.__hostileUnits[targetUnit] then return false end
	if _G.__friendlyUnits and a == "player" then return _G.__friendlyUnits[targetUnit] == true end
	return false
end

function UnitThreatSituation(a, b)
	-- Classic: threat is never secret (the Forever __secretThreat branch is inert here).
	local targetUnit = resolveUnit(b)
	if a == "player" and _G.__unitThreat then return _G.__unitThreat[targetUnit] end
	return nil
end

function UnitName(unit)
	local targetUnit = resolveUnit(unit)
	if _G.__unitNames then return _G.__unitNames[targetUnit] end
	return nil
end

function UnitAttackSpeed(unit)
	if unit == "player" then
		return _G.__playerAttackSpeed or 2.0, _G.__playerOffhandSpeed
	end
	if unit == "pet" and _G.__petAttackSpeed then
		return _G.__petAttackSpeed
	end
	return nil, nil
end

-- CVars are a table now: the Blizzard combat-text family is steered, restored and checked by
-- name, so a single stubbed answer cannot prove any of it.
local cvarValues = { nameplateShowEnemies = "1" }
function GetCVar(name) return cvarValues[name] end

-- The client's binding takes a cstring and silently ignores anything else, and refuses
-- read-only/secure CVars the same way. Both behaviours are modelled so a numeric write (the
-- 1.63 bug) or an unverified write fails here instead of in game.
function SetCVar(name, value)
	if type(value) ~= "string" then return end
	if _G.__refuseCvar == name then return end
	cvarValues[name] = value
end

-- The client's actual combat-text renderer (Blizzard_CombatText, LoadOnDemand). This is the
-- piece 1.64 was missing: CombatTextTypeInfo gives DAMAGE, DAMAGE_CRIT, SPELL_DAMAGE and the
-- HEAL entries `show = 1` with no cvar, so no per-category CVar is ever consulted for them.
-- The only switch is the event registration driven by `enableFloatingCombatText`:
--
--   CombatText:OnLoad()  -> CombatTextUtil.UpdateEventRegistration(self, GetCVarBool(master))
--   settings callback    -> same call when the master flips
--
-- so the stub models exactly that: a frame that only draws when it is registered.
local combatTextFrame = { events = {} }
function combatTextFrame:RegisterEvent(name) self.events[name] = true end

function combatTextFrame:UnregisterEvent(name) self.events[name] = nil end

function combatTextFrame:UnregisterAllEvents() self.events = {} end

function combatTextFrame:IsEventRegistered(name) return self.events[name] and true or false end

function combatTextFrame:IsVisible() return true end

function combatTextFrame:UpdateDisplayedMessages() self.refreshes = (self.refreshes or 0) + 1 end

function combatTextFrame:OnEvent(event)
	if not self.events[event] then return end
	_G.__blizzardNumbers = (_G.__blizzardNumbers or 0) + 1
end

_G.CombatText = combatTextFrame
CombatTextUtil = {
	UpdateEventRegistration = function(frame, enable)
		if enable then
			frame:RegisterEvent("COMBAT_TEXT_UPDATE")
		else
			frame:UnregisterEvent("COMBAT_TEXT_UPDATE")
		end
	end,
}
function CombatText_UpdateDisplayedMessages() combatTextFrame:UpdateDisplayedMessages() end

-- One tick of the client's own combat text. Counts a number only while the frame is registered.
function _G.__drawBlizzardText() combatTextFrame:OnEvent("COMBAT_TEXT_UPDATE") end

-- Provided by AceGUI-3.0-SharedMediaWidgets at runtime; the AceConfig page table
-- dereferences it while the file loads.
AceGUIWidgetLSMlists = { font = { ["Friz Quadrata TT"] = "Friz Quadrata TT" } }

-- Libraries ----------------------------------------------------------------

local chatCommands = {}
local registeredOptions = {}

-- The client's options entry point. Stubbed so a fall-through to the Blizzard panel is
-- observable instead of silently doing nothing.
Settings = { OpenToCategory = function(name) _G.__openedCategory = name end }

local function deepcopy(value)
	if type(value) ~= "table" then return value end
	local copy = {}
	for key, item in pairs(value) do copy[key] = deepcopy(item) end
	return copy
end

LibStub = setmetatable({
	libs = {},
	minors = {},
	NewLibrary = function(self, major, minor)
		local oldMinor = self.minors[major]
		if oldMinor and oldMinor >= minor then return nil end
		self.minors[major] = minor
		self.libs[major] = self.libs[major] or {}
		return self.libs[major], oldMinor
	end,
}, {
	__call = function(self, name, silent)
		if self.libs[name] then
			return self.libs[name], self.minors[name]
		end
		if name == "AceAddon-3.0" then
			return {
				NewAddon = function(_, addonName)
					local addon = { _name = addonName }
					addon._events = {}
					addon.RegisterEvent = function(self, event)
						self._events[event] = true
						registeredEvents[#registeredEvents + 1] = event
					end
					addon.RegisterUnitEvent = function(self, event)
						self._events[event] = true
						registeredEvents[#registeredEvents + 1] = event
					end
					addon.UnregisterAllEvents = function(self) self._events = {} end
					addon.RegisterChatCommand = function(_, command, method)
						chatCommands[command] = method
					end
					addon.Print = function() end
					addon.Enable = function(self) if self.OnEnable then self:OnEnable() end end
					addon.Disable = function(self) if self.OnDisable then self:OnDisable() end end
					-- No global is published here: AceAddon does not publish one, and faking it
					-- would hide a missing _G.NameplateSCT from every check below.
					return addon
				end,
			}
		elseif name == "LibEasing-1.0" then
			-- every curve the addon actually calls; each yields its start value, which is
			-- enough to drive the animation loop without modelling the easing maths
			return {
				InQuad = function(_, start) return start end,
				InExpo = function(_, start) return start end,
				InQuint = function(_, start) return start end,
				OutQuint = function(_, start) return start end,
				OutQuad = function(_, start) return start end,
				InOutQuad = function(_, start) return start end,
			}
		elseif name == "LibSharedMedia-3.0" then
			return {
				Fetch = function(_, _, value)
					if value == "Friz Quadrata TT" or value == "Arial Narrow" then return value end
					return nil
				end,
				-- Two fonts, like a real install: a one-entry list cannot prove a selection.
				List = function() return { "Friz Quadrata TT", "Arial Narrow" } end,
				LOCALE_BIT_koKR = 1, LOCALE_BIT_ruRU = 2, LOCALE_BIT_zhCN = 4,
				LOCALE_BIT_zhTW = 8, LOCALE_BIT_western = 128,
				Register = function(_, mediatype, key, data, mask)
					local reg = _G.__nsctRegisteredMedia or {}
					_G.__nsctRegisteredMedia = reg
					reg[mediatype .. ":" .. key] = { data = data, mask = mask }
					return true
				end,
				IsValid = function(_, _, value) return value == "Friz Quadrata TT" or value == "Arial Narrow" end,
			}
		elseif name == "AceLocale-3.0" then
			-- AceLocale returns the translation table itself: L["Missed"] == "Missed".
			return {
				GetLocale = function()
					return setmetatable({}, { __index = function(_, key) return key end })
				end
			}
		elseif name == "AceDB-3.0" then
			return {
				New = function(_, _, defaults)
					_G.__defaults = defaults
					return {
						profile = deepcopy(defaults.profile),
						ResetProfile = function() end,
					}
				end,
			}
		elseif name == "AceDBOptions-3.0" then
			return {
				GetOptionsTable = function(_, db)
					ok(db ~= nil, "AceDBOptions is handed a database")
					return { type = "group", name = "Profiles", args = {} }
				end,
			}
		elseif name == "AceConfigRegistry-3.0" then
			return { RegisterOptionsTable = function(_, appName, table) registeredOptions[appName] = table end }
		elseif name == "AceConfigDialog-3.0" then
			return { AddToBlizOptions = function() return "NameplateSCT" end }
		elseif name == "Masque" then
			if silent then return nil end
			return {}
		end
		if silent then return nil end
		error("unexpected library: " .. tostring(name))
	end
})


local __classicFailures = 0
-- Classic smoke test: load the addon as an unrestricted Classic client.
-- Reuse the harness stubs verbatim, then switch the client identity to Classic.
-- The stub section stops before the harness loads the addon itself; ok/eq live in
-- the loaded chunk as locals, so re-declare thin wrappers here.
local function cok(cond, name, detail)
    if cond then print(("PASS  %s"):format(name))
    else print(("FAIL  %s  %s"):format(name, detail and tostring(detail) or "")); __classicFailures = __classicFailures + 1 end
end
local function ceq(actual, expected, name)
    cok(actual == expected, name, ("expected %s, got %s"):format(tostring(expected), tostring(actual)))
end

-- Classic client identity: TBC Anniversary, interface 20506.
WOW_PROJECT_ID = 14
GetBuildInfo = function() return "2.5.6", "2.5.6.71321", "Dec 5 2026", 20506 end
C_Secrets = { HasSecretRestrictions = function() return false end }
C_CombatLog = { IsCombatLogRestricted = function() return false end }
C_SwingTimer = nil
C_Spell = {
    GetSpellTexture = function(spell) _G.__spellTextureArg = spell; return nil end,
    IsSpellHelpful = function(id) return ({[2061]=true})[id] == true end,
    IsSpellHarmful = function(id) return ({[133]=true})[id] == true end,
    IsCurrentSpell = function(id) return false end,
    -- GetSpellName/GetSpellInfo intentionally absent: the lazy fallback in
    -- Data/Spells.lua must tolerate missing namespaced lookups (classic shape).
}

dofile("Libs/LibAnimate/LibAnimate.lua")
dofile("Libs/LibAnimate/Animations.lua")
local chunk = assert(loadfile("NameplateSCT.lua"))
chunk("NameplateSCT")
assert(loadfile("Data/Spells.lua"))()
local NS = _G.NameplateSCT
cok(NS ~= nil, "classic: addon published")
ceq(NS.hasCombatRestrictions, false, "classic: no combat restrictions")
ceq(NS.isForever, false, "classic: not forever")
ceq(NS.isMidnight, false, "classic: not midnight")
ceq(NS.diagnostics.path, "cleu", "classic: CLEU path selected")

_G.NameplateSCTDB = {}
NS:OnInitialize()
NS:OnEnable()
cok(NS._events and NS._events["COMBAT_LOG_EVENT_UNFILTERED"] == true, "classic: CLEU subscribed")
cok(not (NS._events and NS._events["UNIT_COMBAT"]), "classic: UNIT_COMBAT not subscribed")

-- Spell data lazy fallback with nil C_Spell lookups must not error.
local ok1, a = pcall(function() return NS.spells.AOE_DAMAGE_SPELLS[424242] end)
cok(ok1, "classic: unknown spell lookup does not error", a)
cok(not a, "classic: unknown spell is nil")

-- Legacy global GetSpellInfo shape (old multiple-return signature): Data/Spells.lua
-- reads the first return as the name; prove that path resolves by name on Classic.
_G.GetSpellInfo = function(id)
    if id == 777001 then return "Swipe", nil, nil, nil, nil, nil, nil, 777001 end
    return nil
end
local legacyOk, legacyHit = pcall(function() return NS.spells.AOE_DAMAGE_SPELLS[777001] end)
cok(legacyOk and legacyHit == true, "classic: legacy GetSpellInfo fallback resolves an unlisted rank by name", legacyHit)
_G.GetSpellInfo = nil
local ok2, b = pcall(function() return NS.spells.schoolMaskFor(424242) end)
cok(ok2 and b == nil, "classic: unknown school mask is nil, no error")
ceq(NS.spells.schoolMaskFor(1680), SCHOOL_MASK_PHYSICAL, "classic: known mask resolves from ID table")

-- Widgets + Settings must load and build on this client profile.
cok(pcall(assert(loadfile("Options/Widgets.lua")), "NameplateSCT"), "classic: widgets load")
cok(pcall(assert(loadfile("Options/Settings.lua")), "NameplateSCT"), "classic: settings load")
local openOk, openErr = pcall(function() NS:OpenDashboard() end)
cok(openOk, "classic: dashboard opens", openErr)
local navOk, navErr = true, nil
for _, page in ipairs({ "dashboard", "general", "numbers", "appearance", "animations", "position", "filters", "about", "backup" }) do
    local pOk, pErr = pcall(function() _G.NameplateSCTSettingsFrame:SelectPage(page) end)
    if not pOk then navOk, navErr = false, page .. ": " .. tostring(pErr) end
end
cok(navOk, "classic: all pages build", navErr)

if (__classicFailures or 0) > 0 then os.exit(1) end
