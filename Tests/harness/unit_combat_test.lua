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

-- Forward-declared: NewRegion's measurement stubs close over this local, so it must be
-- in scope at their definition (a later assignment would leave them reading a nil global).
local SECRET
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
	-- Measured label width for the OpenSelect sizing path: ~7px per Latin glyph, one
	-- full-width cell per CJK run (bytes >= 0x80 count once per 3-byte character).
	-- Like GetStringHeight above, a secret text yields a secret measurement on the client.
	region.GetStringWidth = function(self)
		local text = self._text or ""
		if issecretvalue(text) then return SECRET end
		local width = 0
		for i = 1, #text do
			local byte = text:byte(i)
			if byte < 0x80 then width = width + 7
			elseif byte >= 0xE0 then width = width + 13 end
		end
		return width
	end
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
	region.HighlightText = function(self) self._highlighted = true end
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

-- Client identity: Forever (Camelot), interface 16001.
WOW_PROJECT_ID = 18
WOW_PROJECT_CAMELOT = 18
WOW_PROJECT_MAINLINE = 1

GetBuildInfo = function() return "1.60.1", "1.60.1.70888", "Nov 13 2026", 16001 end
GetLocale = function() return "enUS" end
GetTime = function() return _G.__now or 0 end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
GameFontHighlight = NewRegion("fontobject")
ChatFontNormal = NewRegion("fontobject")

-- Secret predicates: restrictions are ON, so hasSecretRestrictions is true. Values are
-- plain unless a test marks them.
SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
-- Secret values come in two shapes: an opaque table, and a STRING-typed amount (the client's
-- type() reports "string"), which is exactly the shape that made the old
-- type(text) == "string" branch concatenate it. Both are marked secret here so a regression
-- to unguarded concatenation raises on the string one.
issecretvalue = function(value) return value == SECRET or value == "1234567890" end
canaccessvalue = function(value) return value ~= SECRET and value ~= "1234567890" end

C_Secrets = { HasSecretRestrictions = function() return true end }
C_CombatLog = { IsCombatLogRestricted = function() return true end }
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

-- The client's swing timer: tests override __swingRangePolled to count per-hit polls and
-- __swingRangeAnswer to control what IsTargetWithinSwingRange reports.
C_SwingTimer = {
	EnableRangeCheck = function() end,
	IsTargetWithinSwingRange = function()
		_G.__swingRangePolled = (_G.__swingRangePolled or 0) + 1
		return _G.__swingRangeAnswer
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
	if _G.__secretThreat then return SECRET end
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

--------------------------------------------------------------------------------
-- Load LibAnimate and the addon
--------------------------------------------------------------------------------

dofile("Libs/LibAnimate/LibAnimate.lua")
dofile("Libs/LibAnimate/Animations.lua")

local addonPath = (arg and arg[1]) or "NameplateSCT.lua"
local addonDir = addonPath:gsub("NameplateSCT%.lua$", "")
local chunk = assert(loadfile(addonPath))
chunk("NameplateSCT")
assert(loadfile(addonDir .. "Data/Spells.lua"))()

-- The options modules find the addon as _G.NameplateSCT. AceAddon does not publish it, so
-- this is the addon's own job; if it stops doing it, the dashboard silently never exists.
local NS = _G.NameplateSCT
ok(NS ~= nil, "the addon publishes itself as _G.NameplateSCT")
ok(NS.hasCombatRestrictions == true, "Forever detected as a restricted client")

-- The bundled CJK font must be registered with LibSharedMedia (with every locale bit,
-- or LSM drops it on non-western clients) so combat words like Miss/Parry can use it.
do
	local wqy = _G.__nsctRegisteredMedia and _G.__nsctRegisteredMedia["font:NameplateSCT WenQuanYi Micro Hei"]
	ok(wqy ~= nil, "the bundled WenQuanYi font is registered with LibSharedMedia")
	eq(wqy and wqy.data, "Interface\\AddOns\\NameplateSCT\\Media\\Fonts\\WenQuanYiMicroHei.ttf",
		"registered font path is the bundled file")
	eq(wqy and wqy.mask, 143, "registration carries every locale bit (koKR|ruRU|zhCN|zhTW|western)")
end

-- Forever spell data lives in Data/Spells.lua and resolves unlisted ranks by name.
do
	local spells = NS.spells
	ok(spells ~= nil, "the spell data module populated NS.spells")
	ok(spells.AOE_DAMAGE_SPELLS[12292] == true, "Sweeping Strikes (12292) is an AoE family")
	ok(not spells.AOE_DAMAGE_SPELLS[12328], "Death Wish (12328) is not Sweeping Strikes")
	ok(spells.AOE_DAMAGE_SPELLS[408341] == true, "Forever Fire Nova (408341) is an AoE")
	ok(spells.AOE_DAMAGE_SPELLS[122] == true, "Forever Frost Nova (122) is an AoE")
	ok(spells.AOE_DAMAGE_SPELLS[1510] == true, "Forever Volley (1510) is an AoE")
	ok(spells.AOE_DAMAGE_SPELLS[1264727] == true, "Forever Swipe rank 1 (1264727) is an AoE")
	ok(spells.AOE_DAMAGE_SPELLS[413260] == true, "Forever Mind Sear (413260) is an AoE")
	ok(spells.AOE_DAMAGE_SPELLS[407778] == true, "Forever Divine Storm (407778) is an AoE")
	ok(spells.HOT_HEAL_SPELLS[408120] == true, "Forever Wild Growth (408120) is a HoT")
	ok(spells.AOE_HEAL_SPELLS[408120] == true, "Forever Wild Growth (408120) is an AoE heal")
	ok(spells.HOT_HEAL_SPELLS[408521] == true, "Forever Riptide (408521) is a HoT")
	ok(spells.HOT_HEAL_SPELLS[401859] == true, "Forever Prayer of Mending (401859) is a HoT")
	ok(spells.AOE_HEAL_SPELLS[401859] == true, "Forever Prayer of Mending (401859) is an AoE heal")
	ok(spells.DUAL_USE_DAMAGE_SPELLS[402174] == true, "Forever Penance (402174) is dual-use")
	ok(spells.HEAL_CAPABLE_SPELLS[402174] == true, "Forever Penance (402174) is heal-capable")
	ok(spells.HEAL_CAPABLE_SPELLS[408521] == true, "Forever Riptide (408521) is heal-capable")
	eq(spells.schoolMaskFor(1680), SCHOOL_MASK_PHYSICAL, "Whirlwind's Forever school is Physical")
	eq(spells.schoolMaskFor(10), SCHOOL_MASK_FROST, "Blizzard's Forever school is Frost")
	eq(spells.schoolMaskFor(1449), SCHOOL_MASK_ARCANE, "Arcane Explosion's Forever school is Arcane")
	eq(spells.schoolMaskFor(408341), SCHOOL_MASK_FIRE, "Forever Fire Nova's school is Fire")
	eq(spells.schoolMaskFor(6343), SCHOOL_MASK_PHYSICAL + SCHOOL_MASK_NATURE, "Forever Thunder Clap's school is Physical+Nature")
	eq(spells.schoolMaskFor(133), SCHOOL_MASK_FIRE, "Fireball's school is Fire, so its late cast window cannot claim another school's hit")
	-- Non-base ranks resolve too: the family lists are folded into the ID table, not left as
	-- positional entries, so a rank without a localized name still gets its school.
	eq(spells.schoolMaskFor(25306), SCHOOL_MASK_FIRE, "Fireball rank 12 resolves by ID")
	eq(spells.schoolMaskFor(25307), SCHOOL_MASK_SHADOW, "Shadow Bolt rank 10 resolves by ID")
	eq(spells.schoolMaskFor(15208), SCHOOL_MASK_NATURE, "Lightning Bolt rank 10 resolves by ID")

	-- The lazy name fallback catches a rank or renumbering the ID list cannot know.
	_G.__spellNames = {
		[999888] = "Swipe",
		[999889] = "Death Wish",
		[999887] = "Frost Nova",
	}
	ok(spells.AOE_DAMAGE_SPELLS[999888] == true, "an unlisted Swipe rank resolves by spell name")
	ok(not spells.AOE_DAMAGE_SPELLS[999889], "an unlisted unrelated spell does not resolve")
	eq(spells.schoolMaskFor(999887), SCHOOL_MASK_FROST, "an unlisted rank resolves its school mask by name")
	local secretLookupOK, secretLookupResult = pcall(function()
		return spells.AOE_DAMAGE_SPELLS[SECRET]
	end)
	ok(secretLookupOK, "a secret spell id lookup does not raise", secretLookupResult)
	_G.__spellNames = nil
end

-- Classic Anniversary (TBC 2.5.6, interface 20506): the TBC manifest stays on 20506 and
-- still loads the shared Forever-safe spell data file.
do
	local toc = io.open(addonDir .. "NameplateSCT_TBC.toc", "r")
	local text = toc and toc:read("*a")
	if toc then toc:close() end
	ok(text ~= nil and text:find("## Interface: 20506", 1, true) ~= nil and text:find("20505", 1, true) == nil,
		"the TBC manifest targets interface 20506 (Classic Anniversary)")
	ok(text ~= nil and text:find("Data\\Spells.lua", 1, true) ~= nil,
		"the TBC manifest loads Data/Spells.lua")
end

-- A v1.57-era saved variable: settings under the shared `global` namespace.
_G.NameplateSCTDB = {
	global = {
		enabled = true,
		yOffset = 22,
		font = "Friz Quadrata TT",
		textShadow = true,
		sizing = { smallHits = false },
	},
}

NS:OnInitialize()
NS:OnEnable()

-- The historical rendering/heuristic pins below were written when "strict" still used
-- victim-side guesses. The 1.70 audit moved those guesses to "balanced" (strict now fails
-- closed on restricted clients). Run the existing pins in the mode where their heuristics
-- still live; dedicated strict-mode pins for the new behaviour are at the end of the
-- attribution section.
NS.db.profile.attributionMode = "balanced"

-- Registration happens on initialize, and AceConsole calls NS[method] for the command.
ok(chatCommands["nsct"] == "OpenMenu", "/nsct is registered to the window opener",
	tostring(chatCommands["nsct"]))

--------------------------------------------------------------------------------
-- The regression: which event source got registered?
--------------------------------------------------------------------------------

local subscribed = {}
for _, event in ipairs(registeredEvents) do subscribed[event] = true end

ok(subscribed["UNIT_COMBAT"] == true, "UNIT_COMBAT is registered on a restricted client")
ok(subscribed["COMBAT_LOG_EVENT_UNFILTERED"] == nil, "CLEU is not the registered source on a restricted client")
ok(NS.diagnostics.path == "unit", "diagnostics report the unit-combat path")

-- Register the anchor plate before firing.

-- Dispatch through the registration table, the way the client does: an event that was
-- never registered never reaches its handler.
local function FireEvent(event, ...)
	if not (NS._events and NS._events[event]) then return false end
	local handler = NS[event]
	if handler then handler(NS, event, ...) end
	return true
end

local function FireCastEvent(event, ...)
	local cf = NS.castFrame
	if not (cf and cf._events and cf._events[event] and cf._scripts and cf._scripts.OnEvent) then
		return false
	end
	cf._scripts.OnEvent(cf, event, ...)
	return true
end

plateFrames["nameplate1"] = CreateFrame("Frame", "Plate1")

local castSeq = 0
local function castAt(unit, spellID, targetName)
	castSeq = castSeq + 1
	local guid = "cast-auto-" .. castSeq
	local savedTargetPlate = plateFrames.target
	local savedUnitIsTarget = _G.__unitIsTarget
	if unit and unit ~= "target" then
		plateFrames.target = plateFrames[unit]
		_G.__unitIsTarget = unit
	end
	FireCastEvent("UNIT_SPELLCAST_SENT", "player", targetName or "TargetMob", guid, spellID or 133)
	FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", guid, spellID or 133)
	plateFrames.target = savedTargetPlate
	_G.__unitIsTarget = savedUnitIsTarget
end

--------------------------------------------------------------------------------
-- A plain hit must render
--------------------------------------------------------------------------------

_G.__now = 100
createdFontStrings = {}
NS.diagnostics.drawn = 0
NS.diagnostics.events = 0

castAt("nameplate1", 133)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 1234, SCHOOL_MASK_FIRE)

ok(NS.diagnostics.events == 1, "one event counted")
ok(NS.diagnostics.drawn == 1, "one number drawn", NS.diagnostics.drawn)

local rendered
for _, fs in ipairs(createdFontStrings) do
	if fs._text ~= nil and fs._text ~= "" then
		rendered = fs._text
		break
	end
end

ok(rendered ~= nil, "a FontString received text")
ok(type(rendered) == "string" and rendered:find("1%.2k") ~= nil,
	"the amount reached the screen abbreviated by default", tostring(rendered))
ok(rendered and rendered:find("|Cff") == nil,
	"the text stays plain: colour is a FontString property, not an inline code", tostring(rendered))
local coloured
for _, fs in ipairs(createdFontStrings) do
	if fs._text ~= nil and fs._text ~= "" then
		coloured = fs._textColor
		break
	end
end
ok(type(coloured) == "table" and type(coloured[1]) == "number" and type(coloured[2]) == "number"
	and type(coloured[3]) == "number", "the number carries its colour on the FontString",
	coloured and tostring(coloured[1]))

-- Same hit with full-number styling must render the grouped digits.
NS.db.profile.truncateMethod = "NONE"
_G.__now = 150
createdFontStrings = {}
castAt("nameplate1", 133)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 1234, SCHOOL_MASK_FIRE)
local fullText
for _, fs in ipairs(createdFontStrings) do
	if type(fs._text) == "string" and fs._text ~= "" then fullText = fs._text end
end
ok(fullText ~= nil and fullText:find("1,234") ~= nil,
	"full-number style renders grouped digits", tostring(fullText))
NS.db.profile.truncateMethod = "WESTERN"

--------------------------------------------------------------------------------
-- The same hit repeated on another alias must be collapsed
--------------------------------------------------------------------------------

NS.diagnostics.drawn = 0
_G.__now = 100.01
plateFrames.target = plateFrames["nameplate1"]
FireEvent("UNIT_COMBAT", "target", "WOUND", "", 1234, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 0, "the same hit on an alias plate is not drawn twice")

-- A genuinely later hit still draws.
_G.__now = 100.5
castAt("nameplate1", 133)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 4321, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 1, "a later hit draws again")

--------------------------------------------------------------------------------
-- A secret amount is passed through untouched (no arithmetic can survive it)
--------------------------------------------------------------------------------

NS.diagnostics.drawn = 0
_G.__now = 200
createdFontStrings = {}
castAt("nameplate1", 133)
-- The hit's school is unreadable here: this checks the secret amount, not the school filter.
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", SECRET, SECRET)

eq(NS.diagnostics.drawn, 1, "a secret amount still draws")
local passedThrough = false
for _, fs in ipairs(createdFontStrings) do
	if fs._text == SECRET then passedThrough = true end
end
ok(passedThrough, "the secret value reaches FontString:SetText by identity, never formatted")

--------------------------------------------------------------------------------
-- Misses render as words
--------------------------------------------------------------------------------

NS.diagnostics.drawn = 0
_G.__now = 300
createdFontStrings = {}
castAt("nameplate1", 19434)
FireEvent("UNIT_COMBAT", "nameplate1", "DODGE", "", 0, 0)

local missText
for _, fs in ipairs(createdFontStrings) do
	if type(fs._text) == "string" and fs._text ~= "" then missText = fs._text end
end
ok(missText ~= nil and missText:find("Dodged") ~= nil, "a dodge renders as text", tostring(missText))

--------------------------------------------------------------------------------
-- Healing is drawn only when healed by you, in its own colour, and can be switched off
--------------------------------------------------------------------------------

NS.db.profile.showHealing = true
_G.__friendlyUnits = { nameplate1 = true, nameplate2 = true }
NS:ClearAttribution()
NS.diagnostics.drawn = 0
createdFontStrings = {}
_G.__now = 400
-- Unattributed heals (no heal cast by you) must never render on random players or yourself.
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 55, 0)
eq(NS.diagnostics.drawn, 0, "random unattributed heal on a nameplate is dropped")
eq(NS.diagnostics.lastDrop, "not your heal", "unattributed heal records why it was dropped")
FireEvent("UNIT_COMBAT", "player", "HEAL", "", 55, 0)
eq(NS.diagnostics.drawn, 0, "random unattributed heal on you is also dropped")

-- Offensive casts (e.g. Aimed Shot 19434) must not open heal attribution.
FireCastEvent("UNIT_SPELLCAST_SENT", "player", "Mob", "cast-dmg-1", 19434)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-dmg-1", 19434)
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 55, 0)
eq(NS.diagnostics.drawn, 0, "an offensive cast does not authorize random heals")

-- Casting a heal of your own draws it cleanly.
FireCastEvent("UNIT_SPELLCAST_SENT", "player", SECRET, "cast-heal-1", 2061)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-heal-1", 2061)
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 55, 0)
eq(NS.diagnostics.drawn, 1, "healing is drawn after your heal cast (even with secret targetName)")

local healText, healColor
for _, fs in ipairs(createdFontStrings) do
	if fs._text ~= nil and fs._text ~= "" then
		healText, healColor = fs._text, fs._textColor
		break
	end
end
ok(healText == "+55", "a heal is prefixed with +", tostring(healText))
ok(type(healColor) == "table" and healColor[2] > healColor[1] and healColor[2] > healColor[3],
	"a heal is green by default", healColor and tostring(healColor[2]))

-- Enemy units healing themselves never render, even during your own heal window.
plateFrames["nameplate2"] = CreateFrame("Frame", "Plate2")
_G.__hostileUnits = { nameplate2 = true }
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "HEAL", "", 80, 0)
eq(NS.diagnostics.drawn, 0, "an enemy heal is dropped even during your heal window")
_G.__hostileUnits = nil

-- The crit heal colour is a setting of its own.
NS.db.profile.useHealCritColor = true
NS.db.profile.healCritColor = "3366ff"
createdFontStrings = {}
_G.__now = 401
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-heal-2", 2061)
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "CRITICAL", 90, 0)
local critHealColor
for _, fs in ipairs(createdFontStrings) do
	if fs._text ~= nil and fs._text ~= "" then
		critHealColor = fs._textColor
		break
	end
end
ok(type(critHealColor) == "table" and critHealColor[3] > critHealColor[2],
	"a heal crit uses the heal crit colour", critHealColor and tostring(critHealColor[3]))
NS.db.profile.useHealCritColor = false

-- Channeled AoE heals (e.g. Tranquility 740) authorize heals while channeling and expire afterward.
_G.__now = 410
FireCastEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-chan-1", 740)
_G.__now = 415
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "HEAL", "", 40, 0)
eq(NS.diagnostics.drawn, 1, "channeled heal draws during channel even past 2s")
_G.__now = 416
FireCastEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast-chan-1", 740)
_G.__now = 419
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "HEAL", "", 40, 0)
eq(NS.diagnostics.drawn, 0, "heal window closes after channel stops")

-- Per-recipient HoT tracking: Rejuvenation on target nameplate1 keeps ticking for you at +6s,
-- while an unhealed ally on nameplate2 at +6s is dropped.
NS:ClearHealAttribution()
_G.__now = 430
_G.__unitIsTarget = "nameplate1"
FireCastEvent("UNIT_SPELLCAST_SENT", "player", "Tank", "cast-hot-1", 774)
_G.__unitIsTarget = nil
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-hot-1", 774)
_G.__now = 436
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "HEAL", "", 30, 0)
eq(NS.diagnostics.drawn, 0, "random heal on another ally after 2s is dropped")
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 30, 0)
eq(NS.diagnostics.drawn, 1, "your HoT tick on the healed target still draws within 15s")

-- CLEU path: even with personal damage enabled, another healer's heal on you is dropped,
-- while your own heal on yourself still draws.
local personalBefore = NS.db.profile.personal
NS.db.profile.personal = true
NS.diagnostics.drawn = 0
NS:CombatFilter(0, "SPELL_HEAL", false, "Player-2-9999", "OtherHealer", 0, 0,
	UnitGUID("player"), "Me", 0, 0, 2061, "Flash Heal", 2, 120, 0, 0, false)
eq(NS.diagnostics.drawn, 0, "CLEU drops heals on you from other healers even when personal is on")
NS:CombatFilter(0, "SPELL_HEAL", false, UnitGUID("player"), "Me", 0, 0,
	UnitGUID("player"), "Me", 0, 0, 2061, "Flash Heal", 2, 120, 0, 0, false)
eq(NS.diagnostics.drawn, 1, "CLEU draws heals you cast on yourself")

-- The heal name is the icon fallback: it must reach GetSpellTexture when the cast carried no
-- spell id, and a secret name must never be handed to that lookup.
_G.__spellTextureArg = nil
NS.diagnostics.drawn = 0
NS:CombatFilter(0, "SPELL_HEAL", false, UnitGUID("player"), "Me", 0, 0,
	UnitGUID("player"), "Me", 0, 0, 0, "Flash Heal", 2, 120, 0, 0, false)
eq(NS.diagnostics.drawn, 1, "a heal whose cast had no spell id still draws")
eq(_G.__spellTextureArg, "Flash Heal", "the heal name reaches the icon lookup")
_G.__spellTextureArg = nil
NS.diagnostics.drawn = 0
NS:CombatFilter(0, "SPELL_HEAL", false, UnitGUID("player"), "Me", 0, 0,
	UnitGUID("player"), "Me", 0, 0, 0, SECRET, 2, 120, 0, 0, false)
eq(NS.diagnostics.drawn, 1, "a heal with a secret name still draws")
ok(_G.__spellTextureArg ~= SECRET, "a secret heal name never reaches the icon lookup")

-- One guarded icon sink serves heals, damage, misses, overkill and icon-only: a plain name
-- resolves the icon, a secret one is dropped before GetSpellTexture sees it.
_G.__spellTextureArg = nil
NS:DisplayText(nil, "100", 20, "verticalUp", nil, false, "Riptide", "player", 1, 1, 1)
eq(_G.__spellTextureArg, "Riptide", "a plain spell name resolves the icon")
_G.__spellTextureArg = nil
NS:DisplayText(nil, "100", 20, "verticalUp", nil, false, SECRET, "player", 1, 1, 1)
ok(_G.__spellTextureArg == nil, "a secret spell name never reaches the icon lookup")
NS.db.profile.personal = personalBefore
plateFrames["nameplate2"] = nil
_G.__friendlyUnits = nil
NS:ClearAttribution()

-- And it can be switched off entirely.
NS.db.profile.showHealing = false
NS.diagnostics.drawn = 0
_G.__now = 440
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 55, 0)
eq(NS.diagnostics.drawn, 0, "healing is off when the switch is off")
eq(NS.diagnostics.lastDrop, "healing is off", "and it says why")
NS.db.profile.showHealing = true

NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "NONSENSE_ACTION", "", 55, 0)
eq(NS.diagnostics.drawn, 0, "an unknown action is ignored")

--------------------------------------------------------------------------------
-- Every kind of hit has its own switch
--------------------------------------------------------------------------------

-- WOUND is the client's one damage string, so the switch it answers to is decided by
-- attribution, not by the string: this loop's hits are cast-admitted, hence spell damage.
local categories = {
	{ action = "WOUND",    key = "showSpellDamage" },
	{ action = "SPELL",    key = "showSpellDamage" },
	{ action = "RANGE",    key = "showRangedDamage" },
	{ action = "PERIODIC", key = "showPeriodicDamage" },
}

for _, case in ipairs(categories) do
	local saved = NS.db.profile[case.key]
	NS.db.profile[case.key] = false
	NS.diagnostics.drawn = 0
	_G.__now = _G.__now + 1
	castAt("nameplate1", 133)
	FireEvent("UNIT_COMBAT", "nameplate1", case.action, "", 100, SCHOOL_MASK_FIRE)
	eq(NS.diagnostics.drawn, 0, case.action .. " is off when " .. case.key .. " is off")
	eq(NS.diagnostics.lastDrop, "that kind of damage is off", "the drop reason names the category")

	NS.db.profile[case.key] = true
	_G.__now = _G.__now + 1
	castAt("nameplate1", 133)
	FireEvent("UNIT_COMBAT", "nameplate1", case.action, "", 100, SCHOOL_MASK_FIRE)
	eq(NS.diagnostics.drawn, 1, case.action .. " draws again when " .. case.key .. " is on")
	NS.db.profile[case.key] = saved
end

-- Pet damage has no source on this client, but the combat-log path can gate it.
NS.db.profile.showPetDamage = false
local petBefore = NS.diagnostics.dropped["pet damage is off"] or 0
NS:DamageEvent("Creature-0-1-2-3-4", "pet", 100, 0, SCHOOL_MASK_PHYSICAL, false, nil, 0, nil, true)
eq((NS.diagnostics.dropped["pet damage is off"] or 0), petBefore + 1, "pet damage is gated where it can be told apart")
NS.db.profile.showPetDamage = true

-- A combat-log category reaches DamageEvent directly.
NS.db.profile.showRangedDamage = false
local rangedBefore = NS.diagnostics.dropped["that kind of damage is off"] or 0
NS:DamageEvent("Creature-0-1-2-3-4", "Auto Shot", 100, 0, SCHOOL_MASK_PHYSICAL, false, nil, 0, "showRangedDamage")
eq((NS.diagnostics.dropped["that kind of damage is off"] or 0), rangedBefore + 1,
	"a combat-log hit is gated by its category")
NS.db.profile.showRangedDamage = true

--------------------------------------------------------------------------------
-- Crits: UNIT_COMBAT carries the flag Blizzard's own combat feedback reads, so a crit
-- gets its own colour, size and animation on the restricted client too.
--------------------------------------------------------------------------------

-- The crit colour is a plain lookup, so it can be proved without an event.
NS.db.profile.useCritColor = true
NS.db.profile.critColor = "ff00ff"
local cr, cg, cb = NS:GetTextColor(false, SCHOOL_MASK_FIRE, nil, true)
eq(math.floor(cr * 255 + 0.5), 255, "the crit colour wins over the school colour")
eq(math.floor(cg * 255 + 0.5), 0, "the crit colour's green channel is applied")
eq(math.floor(cb * 255 + 0.5), 255, "the crit colour's blue channel is applied")

-- And an event with the CRITICAL flag uses it, plus the crit sizing and animation.
NS.db.profile.animations.crit = "fountain"
NS.db.profile.sizing.crits = true
NS.db.profile.sizing.critsScale = 2
_G.__now = _G.__now + 1
createdFontStrings = {}
castAt("nameplate1", 133)
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "CRITICAL", 200, SCHOOL_MASK_FIRE)
local critFontString = _G.__lastNumberFontString
ok(critFontString ~= nil, "a crit draws")
eq(critFontString and critFontString.animation, "fountain", "a crit uses the crit animation")
-- The plate is off-target, so the off-target size is the base the crit scale multiplies.
local critBase = NS.db.profile.useOffTargetAppearance
	and NS.db.profile.offTargetFormatting.size or NS.db.profile.formatting.size
eq(critFontString and critFontString.NSCTFontSize, critBase * NS.db.profile.sizing.critsScale,
	"a crit is enlarged by the crit scale")
ok(critFontString and critFontString._textColor and critFontString._textColor[1] > 0.9
	and critFontString._textColor[3] > 0.9, "a crit uses the crit colour",
	critFontString and critFontString._textColor and tostring(critFontString._textColor[1]))

-- A plain hit keeps the normal animation and colour.
NS.db.profile.animations.ability = "rainfall"
_G.__now = _G.__now + 1
createdFontStrings = {}
castAt("nameplate1", 133)
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 200, SCHOOL_MASK_FIRE)
local plainFontString = _G.__lastNumberFontString
eq(plainFontString and plainFontString.animation, "rainfall", "a normal hit uses the normal animation")
ok(plainFontString and plainFontString._textColor
	and (plainFontString._textColor[1] ~= critFontString._textColor[1]
		or plainFontString._textColor[3] ~= critFontString._textColor[3]),
	"a normal hit is not coloured like a crit")
NS.db.profile.useCritColor = true
NS.db.profile.critColor = "ffff00"
NS.db.profile.sizing.critsScale = 1.5

--------------------------------------------------------------------------------
-- Numbers about you mount where the setting says
--------------------------------------------------------------------------------

NS.db.profile.personal = true
NS.db.profile.displayMode = "nameplates"

_G.PlayerFrame = { IsShown = function() return true end }
NS.db.profile.personalAnchor = "unitframe"
_G.__now = _G.__now + 1
createdFontStrings = {}
FireEvent("UNIT_COMBAT", "player", "WOUND", "", 100, SCHOOL_MASK_FIRE)
local unitFrameNumber = _G.__lastNumberFontString
ok(unitFrameNumber ~= nil, "damage on you draws")
ok(unitFrameNumber and unitFrameNumber.anchorFrame == _G.PlayerFrame,
	"damage on you is mounted to your unit frame")

NS.db.profile.personalAnchor = "screen"
_G.__now = _G.__now + 1
createdFontStrings = {}
FireEvent("UNIT_COMBAT", "player", "WOUND", "", 100, SCHOOL_MASK_FIRE)
local screenNumber = _G.__lastNumberFontString
ok(screenNumber and screenNumber.anchorFrame == UIParent,
	"and to the screen when that is the choice")

-- A unit frame the client is not showing falls back to the screen instead of dropping it.
_G.PlayerFrame = { IsShown = function() return false end }
NS.db.profile.personalAnchor = "unitframe"
_G.__now = _G.__now + 1
createdFontStrings = {}
FireEvent("UNIT_COMBAT", "player", "WOUND", "", 100, SCHOOL_MASK_FIRE)
local fallbackNumber = _G.__lastNumberFontString
ok(fallbackNumber and fallbackNumber.anchorFrame == UIParent,
	"a hidden unit frame falls back to the screen")
_G.PlayerFrame = nil
NS.db.profile.personalAnchor = "screen"
NS.db.profile.personal = false

--------------------------------------------------------------------------------
-- A plate-less unit token is ignored rather than raising
--------------------------------------------------------------------------------

_G.__now = 500
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "exists-but-no-plate", "WOUND", "", 10, 0)
eq(NS.diagnostics.drawn, 0, "a token with no nameplate is ignored")

--------------------------------------------------------------------------------
-- Target-of-target tokens: the reported crash
--------------------------------------------------------------------------------
-- UNIT_COMBAT reports "targettarget" on Forever, and C_NamePlate.GetNamePlateForUnit raises
-- on it. The stub above reproduces that error, so these checks fail if any display path
-- hands a derived token to the client again.

_G.__now = 550
NS.diagnostics.drawn = 0
local tofOk, tofErr = pcall(FireEvent, "UNIT_COMBAT", "targettarget", "WOUND", "", 900, SCHOOL_MASK_FIRE)
ok(tofOk, "a target-of-target hit does not raise", tofErr)
eq(NS.diagnostics.drawn, 0, "a target-of-target hit with no plate is skipped in nameplate mode")

NS.db.profile.displayMode = "screen"
_G.__now = 551
NS.diagnostics.drawn = 0
createdFontStrings = {}
_G.__playerHarmfulAuras = { targettarget = { 101 } }
local screenOk, screenErr = pcall(FireEvent, "UNIT_COMBAT", "targettarget", "WOUND", "", 901, SCHOOL_MASK_FIRE)
_G.__playerHarmfulAuras = nil
ok(screenOk, "a target-of-target hit does not raise in screen mode", screenErr)
eq(NS.diagnostics.drawn, 0, "screen mode drops unconfirmed target-of-target (not assumed to be you)")
eq(NS.diagnostics.lastDrop, "target-of-target is not you", "dropped target-of-target records the reason")
NS.db.profile.displayMode = "nameplates"

-- A plain "target" token is valid and must keep resolving.
_G.__now = 552
NS.diagnostics.drawn = 0
plateFrames.target = plateFrames["nameplate1"]
local targetOk, targetErr = pcall(FireEvent, "UNIT_COMBAT", "target", "WOUND", "", 902, SCHOOL_MASK_FIRE)
ok(targetOk, "a plain target token is still accepted by the plate lookup", targetErr)


--------------------------------------------------------------------------------
-- Options window: it must load and build without a runtime error, because a failure
-- here is what a player sees when they type /nsct.
--------------------------------------------------------------------------------

local widgetsOk, widgetsErr = pcall(function()
	assert(loadfile(addonDir .. "Options/Widgets.lua"))("NameplateSCT")
end)
ok(widgetsOk, "Options/Widgets.lua loads", widgetsErr)

local settingsOk, settingsErr = pcall(function()
	assert(loadfile(addonDir .. "Options/Settings.lua"))("NameplateSCT")
end)
ok(settingsOk, "Options/Settings.lua loads", settingsErr)

if settingsOk then
	local openOk, openErr = pcall(function() NS:OpenDashboard() end)
	ok(openOk, "the dashboard opens without error", openErr)
	ok(_G.NameplateSCTSettingsFrame ~= nil, "the settings frame was created")

	local openAgainOk, openAgainErr = pcall(function() NS:OpenDashboard() end)
	ok(openAgainOk, "reopening the dashboard is safe", openAgainErr)

	local pagesBuilt = 0
	if _G.NameplateSCTSettingsFrame and _G.NameplateSCTSettingsFrame.pages then
		for _, content in pairs(_G.NameplateSCTSettingsFrame.pages) do
			if content.built then pagesBuilt = pagesBuilt + 1 end
		end
	end
	ok(pagesBuilt >= 1, "the dashboard page was built", pagesBuilt)

	-- Every page must build: a single throwing builder would break navigation.
	local navOk, navErr = true, nil
	-- Every page, including the two that used to be skipped here: a page that never builds
	-- in the harness is a page nobody tests.
	for _, page in ipairs({ "dashboard", "general", "numbers", "appearance", "animations", "position", "filters", "about", "backup" }) do
		local pageOk, pageErr = pcall(function()
			NS:OpenDashboard(); _G.NameplateSCTSettingsFrame:SelectPage(page)
		end)
		if not pageOk then navOk, navErr = false, page .. ": " .. tostring(pageErr) end
	end
	ok(navOk, "every settings page builds", navErr)

	-- Long blocks on the Backup and Filters pages sit inside native ScrollFrames so their
	-- text is clipped to the field and the buttons below stay clickable.
	local wrappedBoxes = 0
	for _, frame in ipairs(createdFrames) do
		if frame._kind == "ScrollFrame" and frame._scrollChild and frame._scrollChild._kind == "EditBox" then
			wrappedBoxes = wrappedBoxes + 1
			if frame._clipsChildren ~= true then
				ok(false, "a wrapped multi-line box does not clip its child")
			end
		end
	end
	ok(wrappedBoxes >= 4, "the filter and backup multiline boxes are ScrollFrame-wrapped", wrappedBoxes)

	-- Long text grows the scroll child past the viewport so the ScrollFrame has a range.
	do
		local probeParent = CreateFrame("Frame", nil, UIParent)
		local probe = NS.W.MultiLineBox(probeParent, 0, 0, 200, 60, "regular", 12)
		probe:SetText(table.concat({ "a", "b", "c", "d", "e", "f", "g", "h" }, "\n"))
		if probe._scripts and probe._scripts.OnTextChanged then probe._scripts.OnTextChanged(probe) end
		ok(probe.RefreshScrollRange ~= nil and (probe:GetHeight() or 0) > 60,
			"a long multiline block grows the scroll child beyond the viewport",
			probe:GetHeight())
		probe:SetText("one line")
		if probe._scripts and probe._scripts.OnTextChanged then probe._scripts.OnTextChanged(probe) end
		eq(probe:GetHeight(), 60, "short text shrinks the scroll child back to the viewport height")
	end

	-- Dashboard geometry: the preview grid is a symmetric 4x4 layout filling the content
	-- width, and the footer status text stops before the right-aligned client label.
	local previewContainer = NS.previewContainers and NS.previewContainers[1]
	ok(previewContainer ~= nil and previewContainer.previewCells
		and #previewContainer.previewCells == 16, "dashboard preview grid has 16 cells")
	if previewContainer and previewContainer.previewCells and previewContainer.previewCells[5] then
		local first, fifth = previewContainer.previewCells[1].cell, previewContainer.previewCells[5].cell
		eq(first and first._w, 217, "dashboard preview cells fill four columns at 217px + 10px gaps")
		ok(first and fifth and first._point and fifth._point and first._point[1] == fifth._point[1]
			and (first._point[2] or 0) == 0 and (fifth._point[2] or 0) == 0
			and (fifth._point[3] or 0) < (first._point[3] or 0),
			"the fifth preview cell wraps to a new row under the first column")
	end
	local statusRegion = _G.NameplateSCTSettingsFrame and _G.NameplateSCTSettingsFrame.statusText
	ok(statusRegion ~= nil and (statusRegion._w or 999) <= 620,
		"the footer status text stops before the client label", statusRegion and statusRegion._w)

	local refreshOk, refreshErr = pcall(function() NS:RefreshSettings() end)
	ok(refreshOk, "the refresh pass runs", refreshErr)

	-- /nsct must open the dashboard, never the Blizzard AddOns panel.
	_G.__openedCategory = nil
	_G.NameplateSCTSettingsFrame:Hide()
	local nsct = chatCommands["nsct"]
	local slashOk, slashErr = pcall(NS[nsct], NS, "")
	ok(slashOk, "/nsct opens without error", slashErr)
	ok(_G.NameplateSCTSettingsFrame:IsShown(), "/nsct opens the dashboard window")
	eq(_G.__openedCategory, nil, "/nsct does not fall through to the Blizzard options panel")

	-- The AddOns section is a launcher: a button, not a settings tree that overflows the
	-- client's options canvas.
	local panel = registeredOptions["NameplateSCT"]
	ok(panel ~= nil, "the AddOns panel is registered")
	local launcher, argCount = nil, 0
	if panel and panel.args then
		for _, entry in pairs(panel.args) do
			argCount = argCount + 1
			if entry.type == "execute" then launcher = entry end
		end
	end
	ok(launcher ~= nil, "the AddOns panel has a button that opens the dashboard")
	ok(argCount > 0 and argCount <= 6, "the AddOns panel stays a launcher, not a settings tree", argCount)

	if launcher then
		_G.__openedCategory = nil
		_G.NameplateSCTSettingsFrame:Hide()
		local buttonOk, buttonErr = pcall(launcher.func)
		ok(buttonOk, "the AddOns button runs without error", buttonErr)
		ok(_G.NameplateSCTSettingsFrame:IsShown(), "the AddOns button opens the dashboard")
		eq(_G.__openedCategory, nil, "the AddOns button opens the addon's own window")
	end
end




--------------------------------------------------------------------------------
-- Display modes, thresholds and the miss toggle
--------------------------------------------------------------------------------

local function lastDrawn()
	local text
	for _, fs in ipairs(createdFontStrings) do
		if fs._text ~= nil and fs._text ~= "" then text = fs._text end
	end
	return text
end

-- Screen mode must draw even when the unit has no nameplate at all.
NS.db.profile.displayMode = "screen"
NS.db.profile.showMisses = true
NS.diagnostics.drawn = 0
_G.__now = 600
createdFontStrings = {}
castAt("nameplate1", 133)
local screenDrawn = FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 777, SCHOOL_MASK_FIRE)
ok(screenDrawn, "unit-combat event dispatched")
eq(NS.diagnostics.drawn, 1, "screen mode draws without a nameplate frame")
ok(lastDrawn() ~= nil, "screen mode produced text")
ok(NS:GetScreenAnchor(false) ~= nil, "the outgoing screen anchor exists")

NS.db.profile.displayMode = "nameplates"

-- The absolute minimum damage floor.
NS.db.profile.minDamage = 1000
NS.diagnostics.drawn = 0
_G.__now = 700
castAt("nameplate1", 133)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 500, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 0, "a hit under the minimum damage floor is dropped")

_G.__now = 700.5
castAt("nameplate1", 133)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 1500, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 1, "a hit above the floor draws")
NS.db.profile.minDamage = 0

-- The miss toggle.
NS.db.profile.showMisses = false
NS.diagnostics.drawn = 0
_G.__now = 800
castAt("nameplate1", 19434)
FireEvent("UNIT_COMBAT", "nameplate1", "DODGE", "", 0, 0)
eq(NS.diagnostics.drawn, 0, "misses are suppressed when the toggle is off")
NS.db.profile.showMisses = true

_G.__now = 801
castAt("nameplate1", 19434)
FireEvent("UNIT_COMBAT", "nameplate1", "DODGE", "", 0, 0)
eq(NS.diagnostics.drawn, 1, "misses draw again when the toggle is on")

--------------------------------------------------------------------------------
-- Brand assets: the palette is the logo's, and the TGA is loadable by the client
--------------------------------------------------------------------------------

local Palette = NS.W and NS.W.C
ok(Palette ~= nil, "the widget palette is exposed")
ok(Palette and math.abs(Palette.accent[1] - 1.0) < 0.01 and math.abs(Palette.accent[2] - 0.553) < 0.01,
	"the accent is the logo orange", Palette and tostring(Palette.accent[2]))
ok(Palette and Palette.yellow ~= nil and Palette.red ~= nil, "the palette carries the logo gold and red")

local tga = io.open(addonDir .. "logo.tga", "rb")
if tga then
	local header = tga:read(18)
	tga:close()
	local idLength = header:byte(1)
	local imageType = header:byte(3)
	local width = header:byte(13) + header:byte(14) * 256
	local bpp = header:byte(17)

	eq(imageType, 2, "logo.tga is uncompressed true-colour (WoW cannot read palettized TGA)")
	eq(bpp, 32, "logo.tga is 32-bit")
	local power = width
	while power > 1 and power % 2 == 0 do power = power / 2 end
	ok(width > 0 and power == 1, "logo.tga width is a power of two", width)
	ok(idLength == 0, "logo.tga has no palette/ID block")
else
	ok(false, "logo.tga exists")
end

--------------------------------------------------------------------------------
-- Settings coverage: every key in the saved-variable schema must be reachable
--------------------------------------------------------------------------------

local function defaultKeys()
	local handle = io.open(addonDir .. "NameplateSCT.lua", "r")
	if not handle then return {} end
	local text = handle:read("*a")
	handle:close()

	local block = text:match("local defaults = (%b{})")
	if not block then return {} end

	-- A line may hold several pairs ("outgoingX = 0, outgoingY = -140,") and may open and
	-- close tables, so this walks the tokens rather than assuming one pair per line.
	local keys, stack = {}, {}
	for line in block:gmatch("[^\n]+") do
		line = line:gsub("%-%-.*$", "")
		local closes = 0
		for _ in line:gmatch("}") do closes = closes + 1 end

		for key, value in line:gmatch("([%w_]+)%s*=%s*([^{},]+)") do
			if #stack > 0 and value:match("%S") then
				keys[#keys + 1] = table.concat(stack, ".") .. "." .. key
			end
		end
		for key in line:gmatch("([%w_]+)%s*=%s*{") do
			stack[#stack + 1] = key
		end
		for _ = 1, closes do
			if #stack > 0 then stack[#stack] = nil end
		end
	end
	return keys
end

local settingsSource = io.open(addonDir .. "Options/Settings.lua", "r")
local settingsText = settingsSource and settingsSource:read("*a")
if settingsSource then settingsSource:close() end

local keys = defaultKeys()
ok(#keys > 40, "the defaults schema was parsed", #keys)

-- The window declares, per control, the profile path it owns, so coverage is checked
-- structurally instead of by searching the file for the key name: a control for a key that
-- does not exist, or a key with no control, both fail here.
local controls = NS.settingsControls or {}
ok(#controls > 40, "the settings window declares its controls", #controls)

local defaultsSet = {}
for _, key in ipairs(keys) do
	defaultsSet[key:gsub("^profile%.", ""):gsub("^global%.", "")] = true
end

local controlPaths = {}
for _, control in ipairs(controls) do controlPaths[control.path] = true end

local unexposed, orphans = {}, {}
for path in pairs(defaultsSet) do
	if not controlPaths[path] then unexposed[#unexposed + 1] = path end
end
for path in pairs(controlPaths) do
	if not defaultsSet[path] then orphans[#orphans + 1] = path end
end
table.sort(unexposed)
table.sort(orphans)

ok(#unexposed == 0, "every saved setting has a control",
	#unexposed > 0 and table.concat(unexposed, ", ") or nil)
ok(#orphans == 0, "every control writes a setting that exists",
	#orphans > 0 and table.concat(orphans, ", ") or nil)

--------------------------------------------------------------------------------
-- Restricted-client hazards in the render loop: UnitIsDead is AllowedWhenUntainted
-- and runs inside the animation OnUpdate, so it must never be called bare.
--------------------------------------------------------------------------------

local handle = io.open(addonDir .. "NameplateSCT.lua", "r")
local source = handle and handle:read("*a")
if handle then handle:close() end

ok(source ~= nil, "addon source readable for the static pins")

-- Fonts are set per region, never on a shared Blizzard font object. Writing
-- GameFontNormal/GameFontHighlight (or STANDARD_TEXT_FONT) would repaint every frame in the
-- client that shares it - action bars, chat, tooltips - which is the "the addon changed my
-- UI font" class of bug. The bundled Source Sans files are only ever passed to
-- CreateFontString/SetFont on regions this addon owns.
local widgetsHandle = io.open(addonDir .. "Options/Widgets.lua", "r")
local widgetsText = widgetsHandle and widgetsHandle:read("*a")
if widgetsHandle then widgetsHandle:close() end

local function globalFontWrites(text)
	local found = {}
	for line in (text or ""):gmatch("[^\n]+") do
		local code = line:gsub("%-%-.*$", "")
		if code:find("GameFont[%w_]*%s*:SetFont") or code:find("GameFont[%w_]*%.font%s*=")
			or code:find("STANDARD_TEXT_FONT%s*=") or code:find("ChatFont[%w_]*%s*:SetFont") then
			found[#found + 1] = line
		end
	end
	return found
end

local fontViolations = {}
for _, text in ipairs({ source, settingsText, widgetsText }) do
	for _, line in ipairs(globalFontWrites(text)) do
		fontViolations[#fontViolations + 1] = line
	end
end
ok(#fontViolations == 0, "nothing writes a shared Blizzard font object",
	#fontViolations > 0 and table.concat(fontViolations, " | ") or nil)
ok(source and source:find("safeUnitIsDead") ~= nil, "the death check goes through a throw-aware helper")
ok(source and source:find("(not UnitIsDead%(") == nil, "no bare UnitIsDead call remains in the render loop")
ok(source and source:find("UnitHealth") == nil, "no UnitHealth read (health is a secret number)")




--------------------------------------------------------------------------------
-- Settings namespace migration: `global` (shared) -> `profile` (AceDB profiles)
--------------------------------------------------------------------------------

ok(NS.db.profile ~= nil, "settings live in the AceDB profile namespace")
ok(NS.db.global == nil, "the shared global namespace is no longer used")

eq(NS.db.profile.yOffset, 22, "a legacy value is carried into the profile")
eq(NS.db.profile.textShadow, true, "a legacy true is carried over, not dropped")
eq(NS.db.profile.sizing.smallHits, false, "nested legacy tables are carried over")
ok(type(NS.db.profile.sizing) == "table" and NS.db.profile.sizing ~= _G.NameplateSCTDB.global.sizing,
	"migrated tables are copied, not shared with the legacy table")
-- The legacy fixture only mentions sizing.smallHits. Merging must keep the rest of the
-- default subtree; assigning the table whole used to drop every other sizing key.
eq(NS.db.profile.sizing.critsScale, 1.5, "a nested legacy table keeps defaults it does not mention")
eq(NS.db.profile.sizing.hideSmallHitsThreshold, 0, "a nested legacy table does not erase later keys")
ok(NS.db.profile.formatting ~= nil and NS.db.profile.formatting.size ~= nil,
	"a legacy table does not erase sibling default tables")
eq(_G.NameplateSCTDB.settingsNamespace, "profile", "the migration is marked on the saved variable")
ok(_G.NameplateSCTDB.global ~= nil, "the legacy settings are kept as a recovery copy")

-- Running again must not migrate a second time (it would resurrect old values).
NS.db.profile.yOffset = 99
local reran = NS.migrateSettingsToProfile(NS.db, "NameplateSCTDB")
eq(reran, false, "the migration reports that it did not run")
eq(NS.db.profile.yOffset, 99, "a second run leaves the current profile untouched")


--------------------------------------------------------------------------------
-- Caching must never hold a secret. A restricted answer is converted to a plain
-- boolean first, so what lands in the cache is untainted and safe to compare later.
--------------------------------------------------------------------------------

local previousUnitIsUnit, previousUnitIsDead = UnitIsUnit, UnitIsDead
UnitIsUnit = function() return SECRET end
UnitIsDead = function() return SECRET end

NS.db.profile.displayMode = "nameplates"
NS.diagnostics.drawn = 0
_G.__now = 900
createdFontStrings = {}
castAt("nameplate1", 133)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 500, SCHOOL_MASK_FIRE)

local cachedFontString
for _, fs in ipairs(createdFontStrings) do
	if fs._text ~= nil and fs._text ~= "" then cachedFontString = fs end
end
ok(cachedFontString ~= nil, "a number exists for the cache test")

local updateScript = NS.frame and NS.frame._scripts and NS.frame._scripts["OnUpdate"]
ok(updateScript ~= nil, "the animation tick is installed")

if updateScript then
	local ticked, tickError = pcall(updateScript, NS.frame)
	ok(ticked, "the animation tick survives secret UnitIsUnit and UnitIsDead results", tickError)
end

if cachedFontString then
	ok(cachedFontString.targetValue ~= SECRET, "a secret target answer is not cached as-is")
	ok(not issecretvalue(cachedFontString.targetValue), "the cached target value is untainted")
	ok(cachedFontString.deadValue ~= SECRET, "a secret death answer is not cached as-is")
	ok(not issecretvalue(cachedFontString.deadValue), "the cached death value is untainted")
end

UnitIsUnit = previousUnitIsUnit
UnitIsDead = previousUnitIsDead


--------------------------------------------------------------------------------
-- A FontString holding a secret amount reports a secret GetStringHeight
-- (SecretWhenAnchoringSecret). startHeight feeds arithmetic in powSizing, so it must be
-- replaced by a plain value rather than propagated.
--------------------------------------------------------------------------------

_G.__stringHeight = SECRET
_G.__lastFontString = nil
_G.__lastNumberFontString = nil
_G.__now = 1000
NS.diagnostics.drawn = 0
castAt("nameplate1", 133)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 640, SCHOOL_MASK_FIRE)

-- Font strings are pooled, so look at the one that was actually written to. The shadow is a
-- FontString too and writes after the number, so the stub records the number's region.
local secretSized = _G.__lastNumberFontString

ok(secretSized ~= nil, "a number was drawn for the secret-height test")
eq(NS.diagnostics.drawn, 1, "the secret-height hit drew once")
if secretSized then
	ok(not issecretvalue(secretSized.startHeight), "a secret measured height is not stored")
	ok(type(secretSized.startHeight) == "number" and secretSized.startHeight > 0,
		"the height falls back to a plain, usable number", tostring(secretSized.startHeight))
	eq(secretSized.startHeight, secretSized.NSCTFontSize, "the fallback is the requested font size")
end

local tickScript = NS.frame and NS.frame._scripts and NS.frame._scripts["OnUpdate"]
if tickScript then
	local ticked, tickError = pcall(tickScript, NS.frame)
	ok(ticked, "the animation tick survives a secret measured height", tickError)
end

_G.__stringHeight = nil




-- Damage to you must stay off by default, even when the client reports it under an alias that
-- points at you ("targettarget" while a mob is hitting you) instead of the "player" token.
NS.db.profile.displayMode = "screen"
NS.db.profile.personal = false
_G.__unitIsSelf = "targettarget"
_G.__now = 1450
NS.diagnostics.drawn = 0
createdFontStrings = {}
local selfDropsBefore = NS.diagnostics.dropped["damage you take is off"] or 0

FireEvent("UNIT_COMBAT", "targettarget", "WOUND", "", 42, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 0, "damage to you is not drawn by default, even under an alias")
ok((NS.diagnostics.dropped["damage you take is off"] or 0) == selfDropsBefore + 1,
	"the alias is recorded as damage you take")

-- With the setting on it is drawn once, on the personal side.
NS.db.profile.personal = true
NS.db.profile.displayMode = "nameplates"
_G.__now = 1452
NS.diagnostics.drawn = 0
createdFontStrings = {}
FireEvent("UNIT_COMBAT", "targettarget", "WOUND", "", 43, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 1, "with the setting on, damage to you is drawn")
local selfNumber = _G.__lastNumberFontString
ok(selfNumber and selfNumber.unit == "player",
	"an alias that points at you is treated as the player", selfNumber and selfNumber.unit)

NS.db.profile.personal = false
_G.__unitIsSelf = nil
NS.db.profile.displayMode = "nameplates"

--------------------------------------------------------------------------------
-- Blizzard combat text: the master switch gates the renderer, the family CVars are the
-- classic-family defence. Reading back our own CVar is not proof - the client is.
--------------------------------------------------------------------------------

local family = NS.blizzardTextCVars or {}
local master = NS.blizzardFCTMasterCVar
eq(type(master), "string", "the master combat-text switch has a name")
ok(#family >= 40, "the addon steers the full combat-text CVar family (both _v2 and plain)")

-- Start from the state the user reported: Blizzard's numbers are drawing.
-- Stub a realistic Forever subset: the _v2 CVars plus plain ones if exposed, leaving
-- absent CVars as nil so we also verify absent CVars are skipped cleanly.
local activeFamily = {
	"floatingCombatTextCombatDamage_v2",
	"floatingCombatTextCombatDamageAllAutos_v2",
	"floatingCombatTextCombatHealing_v2",
	"floatingCombatTextCombatLogPeriodicSpells_v2",
	"floatingCombatTextPetMeleeDamage_v2",
	"floatingCombatTextPetSpellDamage_v2",
	"floatingCombatTextDodgeParryMiss_v2",
	"floatingCombatTextDamageReduction_v2",
	"floatingCombatTextCombatDamage",
}
_G.CombatText.events = { COMBAT_TEXT_UPDATE = true }
for _, name in ipairs(activeFamily) do cvarValues[name] = "1" end
cvarValues[master] = "1"

NS.db.profile.hideBlizzardFCT = true
NS:ApplyBlizzardFCT()

eq(cvarValues[master], "0", "the master switch this client actually reads is turned off")
eq(cvarValues.floatingCombatTextCombatDamageAllAutos_v2, "0", "auto-attack world numbers are turned off")
eq(cvarValues.floatingCombatTextPetMeleeDamage_v2, "0", "pet melee world numbers are turned off")
eq(cvarValues.floatingCombatTextPetSpellDamage_v2, "0", "pet spell world numbers are turned off")
eq(cvarValues.floatingCombatTextCombatHealing_v2, "0", "healing world numbers are turned off")
eq(cvarValues.floatingCombatTextCombatDamage, "0", "plain combat-damage CVar is also turned off if present")
eq(_G.CombatText:IsEventRegistered("COMBAT_TEXT_UPDATE"), false,
	"the client's renderer is unregistered, which is what stops self damage and healing text")

_G.__blizzardNumbers = 0
_G.__drawBlizzardText()
eq(_G.__blizzardNumbers, 0, "a combat-text tick draws nothing once the setting is on")
eq((NS:GetBlizzardFCTStatus()), true, "the dashboard status reads the client, not our write")

-- Even with enableFloatingCombatText = "0" and CombatText unregistered, an active world
-- combat-text CVar still counts as on, so the dashboard must not report green.
cvarValues.floatingCombatTextCombatDamageAllAutos_v2 = "1"
eq((NS:GetBlizzardFCTStatus()), false, "an active world-text CVar fails the status check even when master is 0")
cvarValues.floatingCombatTextCombatDamageAllAutos_v2 = "0"

-- The 1.64 bug, exactly: every CVar reads "0" and the client keeps drawing. A check that trusts
-- the CVar goes green here; one that asks the client does not.
for _, name in ipairs(activeFamily) do cvarValues[name] = "0" end
_G.CombatText.events = { COMBAT_TEXT_UPDATE = true }
eq((NS:GetBlizzardFCTStatus()), false, "a green CVar does not mean the client stopped")
_G.__blizzardNumbers = 0
_G.__drawBlizzardText()
eq(_G.__blizzardNumbers, 1, "and the numbers really do still come through")

-- The addon's own pass re-asserts the registration, so the fix does not depend on the client's
-- settings callback having fired.
NS:ApplyBlizzardFCT()
eq(_G.CombatText:IsEventRegistered("COMBAT_TEXT_UPDATE"), false, "re-applying unregisters the renderer")
_G.__blizzardNumbers = 0
_G.__drawBlizzardText()
eq(_G.__blizzardNumbers, 0, "numbers stop again")

local steered, on = NS:GetBlizzardFCTState()
eq(steered, 1 + #activeFamily, "the state helper sees the master plus every exposed CVar")
eq(on, 0, "the state helper reports nothing still drawing")

-- Toggling the setting back off restores what the player had, and gives the text back.
NS.db.profile.hideBlizzardFCT = false
NS:ApplyBlizzardFCT()
eq(cvarValues[master], "1", "the master switch is handed back to the player")
local restored = 0
for _, name in ipairs(activeFamily) do
	if cvarValues[name] == "1" then restored = restored + 1 end
end
eq(restored, #activeFamily, "turning the setting off restores every steered CVar")
eq(cvarValues.floatingCombatTextAuras_v2, nil, "absent CVars are never written on restore")
eq(_G.CombatText:IsEventRegistered("COMBAT_TEXT_UPDATE"), true, "the client's renderer is registered again")
_G.__blizzardNumbers = 0
_G.__drawBlizzardText()
eq(_G.__blizzardNumbers, 1, "Blizzard's numbers come back when the setting is off")

-- A CVar this client does not have is skipped, not treated as a refused write.
NS.db.profile.hideBlizzardFCT = true
NS:ApplyBlizzardFCT()
local droppedVar = activeFamily[#activeFamily]
cvarValues[droppedVar] = nil
local steeredWithout = select(1, NS:GetBlizzardFCTState())
eq(steeredWithout, 1 + #activeFamily - 1, "a CVar the client does not expose is not counted")
eq(NS.diagnostics.fctFailed, 0, "an absent CVar is not a failure")
cvarValues[droppedVar] = "1"

-- And nothing outside the switch is touched.
eq(cvarValues.nameplateShowEnemies, "1", "unrelated CVars are left alone")

-- A CVar the client refuses to change is reported, not silently assumed to have worked.
for _, name in ipairs(activeFamily) do cvarValues[name] = "1" end
NS.db.profile.hideBlizzardFCT = false
NS:ApplyBlizzardFCT()
_G.__refuseCvar = activeFamily[1]
NS.db.profile.hideBlizzardFCT = true
NS:ApplyBlizzardFCT()
eq(cvarValues[activeFamily[1]], "1", "a refused CVar keeps its value")
eq(cvarValues[activeFamily[2]], "0", "the other CVars are still written")
eq(NS.diagnostics.fctFailed, 1, "the refused write is counted")
eq(_G.CombatText:IsEventRegistered("COMBAT_TEXT_UPDATE"), false,
	"even a refused CVar leaves the renderer unregistered this session")
_G.__refuseCvar = nil

NS.db.profile.hideBlizzardFCT = false
NS:ApplyBlizzardFCT()
eq(NS.diagnostics.fctFailed, 0, "a successful pass clears the failure count")

-- The record that makes "show" possible is per session. A reload between "hide" and "show"
-- leaves the switch reading "0" with nothing to hand back, so the addon must never record "0"
-- as the value to restore: it records the client's default instead and the text always returns.
cvarValues[master] = "0"
NS.db.profile.hideBlizzardFCT = true
NS:ApplyBlizzardFCT()
NS.db.profile.hideBlizzardFCT = false
NS:ApplyBlizzardFCT()
eq(cvarValues[master], "1", "a record lost to a reload still hands Blizzard's text back")
eq(_G.CombatText:IsEventRegistered("COMBAT_TEXT_UPDATE"), true, "and the renderer comes back")

-- With the setting off and nothing recorded, the player's own choice is left alone: a player
-- who turned the client's combat text off in the game's options must stay off.
cvarValues[master] = "0"
_G.CombatText.events = {}
NS.db.profile.hideBlizzardFCT = false
NS:ApplyBlizzardFCT()
eq(cvarValues[master], "0", "an untouched client setting is not turned on behind the player")
_G.CombatText.events = { COMBAT_TEXT_UPDATE = true }

-- Turning the addon itself off hands Blizzard's text back: drawing nothing while muting the
-- client would leave the player with no numbers at all.
NS.db.profile.hideBlizzardFCT = true
NS.db.profile.enabled = true
NS:ApplyBlizzardFCT()
eq(_G.CombatText:IsEventRegistered("COMBAT_TEXT_UPDATE"), false, "hidden while the addon is on")
NS.db.profile.enabled = false
NS:ApplyBlizzardFCT()
eq(_G.CombatText:IsEventRegistered("COMBAT_TEXT_UPDATE"), true, "the renderer returns with the addon off")
eq(cvarValues[master], "1", "the master switch is handed back with the addon off")
NS.db.profile.enabled = true
NS:ApplyBlizzardFCT()
eq(_G.CombatText:IsEventRegistered("COMBAT_TEXT_UPDATE"), false, "and is muted again when the addon is back on")
NS.db.profile.hideBlizzardFCT = false
NS:ApplyBlizzardFCT()

-- The setting stays authoritative: if the game's own options or another addon turn Blizzard's
-- text back on while the toggle is on, the addon puts it back instead of letting numbers return.
NS.db.profile.hideBlizzardFCT = true
NS.db.profile.enabled = true
NS:ApplyBlizzardFCT()
eq(_G.CombatText:IsEventRegistered("COMBAT_TEXT_UPDATE"), false, "hidden to start")
cvarValues[master] = "1"
_G.CombatText.events = { COMBAT_TEXT_UPDATE = true }
FireEvent("CVAR_UPDATE", master)
eq(cvarValues[master], "0", "the master switch is put back")
eq(_G.CombatText:IsEventRegistered("COMBAT_TEXT_UPDATE"), false, "and the renderer is unregistered again")

-- Another addon flipping a world-text CVar (while master stays "0") is also caught and reverted.
cvarValues.floatingCombatTextCombatDamage_v2 = "1"
cvarValues.floatingCombatTextCombatDamageAllAutos_v2 = "1"
FireEvent("CVAR_UPDATE", "floatingCombatTextCombatDamage_v2")
eq(cvarValues.floatingCombatTextCombatDamage_v2, "0", "a reverted damage CVar is put back to 0")
eq(cvarValues.floatingCombatTextCombatDamageAllAutos_v2, "0", "and sibling world-text CVars are also put back")

-- Late-loading Blizzard_CombatText or SETTINGS_LOADED re-asserts suppression.
_G.CombatText.events = { COMBAT_TEXT_UPDATE = true }
FireEvent("ADDON_LOADED", "Blizzard_CombatText")
eq(_G.CombatText:IsEventRegistered("COMBAT_TEXT_UPDATE"), false, "late-loaded Blizzard_CombatText is unregistered")
cvarValues.floatingCombatTextPetMeleeDamage_v2 = "1"
FireEvent("SETTINGS_LOADED")
eq(cvarValues.floatingCombatTextPetMeleeDamage_v2, "0", "SETTINGS_LOADED re-asserts Blizzard FCT suppression")

-- The echo of our own write does not cause a second pass.
_G.CombatText.events = {}
FireEvent("CVAR_UPDATE", master)
eq(cvarValues[master], "0", "our own write's event is left alone")

-- An unrelated CVar does not trigger a re-apply.
cvarValues[master] = "1"
_G.CombatText.events = { COMBAT_TEXT_UPDATE = true }
FireEvent("CVAR_UPDATE", "nameplateShowEnemies")
eq(cvarValues[master], "1", "an unrelated CVar change is ignored")

NS.db.profile.hideBlizzardFCT = false
NS:ApplyBlizzardFCT()

-- Another addon drawing numbers in the same place is named, so "I turned Blizzard's off and it
-- still shows" has a cause instead of another guessing round.
_G.C_AddOns = { IsAddOnLoaded = function(name) return name == "PlateSCT" end }
local rivals = NS:GetNumberRivals()
eq(#rivals, 1, "a loaded number addon is reported")
eq(rivals[1], "PlateSCT", "and it is named")
rivals[#rivals + 1] = "leaked"
eq(#NS:GetNumberRivals(), 1, "each call returns a fresh list")
_G.C_AddOns = { IsAddOnLoaded = function() return false end }
eq(#NS:GetNumberRivals(), 0, "nothing is reported when no rival is loaded")
_G.C_AddOns = nil
eq(#NS:GetNumberRivals(), 0, "a client without the addon API reports nothing")

--------------------------------------------------------------------------------
-- Spell icons are off by default, including for a profile saved by an older build
--------------------------------------------------------------------------------

eq(NS.defaults.profile.showIcon, false, "spell icons are off by default")
-- The font default is the client's own font, not whatever another addon registered with
-- SharedMedia: a per-install default is how a profile silently ended up on "Bazooka".
eq(NS.defaults.profile.font, "Friz Quadrata TT", "the default font does not depend on another addon's SharedMedia entries")

-- A profile saved before the change still carries showIcon = true, so the new default only
-- reaches it through a one-time correction recorded on the saved variable.
_G.NameplateSCTDB.iconDefaultOff = nil
NS.db.profile.showIcon = true
local defaultsChanged = NS.applyDefaultChanges(NS.db, "NameplateSCTDB")
eq(defaultsChanged, true, "an existing profile is moved to the new default once")
eq(NS.db.profile.showIcon, false, "spell icons are off after the correction")
eq(_G.NameplateSCTDB.iconDefaultOff, true, "the correction is recorded on the saved variable")

-- Turning them back on is the player's choice and must survive a reload.
NS.db.profile.showIcon = true
eq(NS.applyDefaultChanges(NS.db, "NameplateSCTDB"), false, "the correction does not run twice")
eq(NS.db.profile.showIcon, true, "a player who turns icons back on keeps them")
NS.db.profile.showIcon = false
NS:RefreshSettings()

--------------------------------------------------------------------------------
-- Damage animations default to the Classic preset, with a one-time migration
--------------------------------------------------------------------------------

eq(NS.defaults.profile.animations.ability, "classic", "ability hits default to Classic")
eq(NS.defaults.profile.animations.crit, "classic", "crits default to Classic")
eq(NS.defaults.profile.animations.autoattack, "classic", "auto attacks default to Classic")
eq(NS.defaults.profile.animations.autoattackcrit, "classic", "auto attack crits default to Classic")
eq(NS.defaults.profile.animations.miss, "classic", "misses default to Classic")
eq(NS.defaults.profile.animationsPersonal.normal, "classic", "damage you take defaults to Classic")
eq(NS.defaults.profile.animationsPersonal.crit, "classic", "crits on you default to Classic")
eq(NS.defaults.profile.animationsPersonal.miss, "classic", "misses on you default to Classic")
eq(NS.defaults.profile.animations.heal, "verticalUp", "heals keep Vertical Up")
eq(NS.defaults.profile.animations.healCrit, "verticalUp", "heal crits keep Vertical Up")
eq(NS.defaults.profile.animations.classicMaxNumbers, 0, "classic roster cap defaults to unlimited (0)")
eq(NS.defaults.profile.animations.classicNumbersMaxNumbers, 0, "classicnumbers roster cap defaults to unlimited (0)")

do
	local saved = { iconDefaultOff = true, whiteDefaultOn = true }
	_G.NSCTMigrationTestDB = saved
	local db = {
		profile = {
			animations = {
				ability = "fountain",
				crit = "verticalUp",
				miss = "verticalUp",
				heal = "verticalUp",
				healCrit = "verticalUp",
				autoattack = "fountain",
				autoattackcrit = "verticalUp",
			},
			animationsPersonal = {
				normal = "rainfall",
				crit = "verticalUp",
				miss = "verticalUp",
			},
		},
	}
	eq(NS.applyDefaultChanges(db, "NSCTMigrationTestDB"), true,
		"a profile carrying the old animation defaults is migrated once")
	eq(db.profile.animations.ability, "classic", "old ability default moves to Classic")
	eq(db.profile.animations.autoattack, "classic", "old auto-attack default moves to Classic")
	eq(db.profile.animations.crit, "classic", "old crit default moves to Classic")
	eq(db.profile.animationsPersonal.normal, "classic", "old personal damage default moves to Classic")
	eq(_G.NSCTMigrationTestDB.classicDamageAnims, true, "the animation migration is recorded")

	db.profile.animations.ability = "arc"
	db.profile.animations.crit = "verticalUp"
	saved.classicDamageAnims = nil
	eq(NS.applyDefaultChanges(db, "NSCTMigrationTestDB"), true,
		"the migration still runs for a profile without the flag")
	eq(db.profile.animations.ability, "arc", "a custom animation choice is preserved")
	eq(db.profile.animations.crit, "classic", "an unchanged default is migrated")
	eq(NS.applyDefaultChanges(db, "NSCTMigrationTestDB"), false,
		"the animation migration does not run twice")
	_G.NSCTMigrationTestDB = nil
end

--------------------------------------------------------------------------------
-- Text look: plain text with a shadow, like Blizzard's own combat text
--------------------------------------------------------------------------------

eq(NS.defaults.profile.fontFlag, "", "text has no outline by default")
eq(NS.defaults.profile.textShadow, true, "the drop shadow is on by default")
eq(NS.defaults.profile.sizing.smallHits, false, "small hits are not scaled down by default")
eq(NS.defaults.profile.formatting.size, 25, "the default font size is 25")

-- Not just the saved values: with the shipped defaults, a drawn number must actually carry
-- a visible shadow region (full opacity, offset from the text, same text).
do
	local savedShadow, savedSize = NS.db.profile.textShadow, NS.db.profile.formatting.size
	NS.db.profile.textShadow = NS.defaults.profile.textShadow
	NS.db.profile.formatting.size = NS.defaults.profile.formatting.size
	_G.__now = 1290
	createdFontStrings = {}
	castAt("nameplate1", 133)
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 900, SCHOOL_MASK_FIRE)
	local main = _G.__lastNumberFontString
	local region = main and main.shadow
	ok(region ~= nil and region:IsShown(), "the default profile draws a shadow region")
	ok(region and math.abs((region._alpha or 0) - 1) < 0.01, "the default shadow is fully opaque", region and region._alpha)
	-- _point holds { anchor, x, y }: the default angle 315 at distance 1.5 gives x ~ 1.06, y ~ -1.06.
	ok(region and region._point and (region._point[2] or 0) > 0 and (region._point[3] or 0) < 0,
		"the default shadow is offset down-right from the number")
	ok(region and main and region._text == main._text, "the default shadow carries the number's text")
	NS.db.profile.textShadow = savedShadow
	NS.db.profile.formatting.size = savedSize
end

do
	local saved = { iconDefaultOff = true, whiteDefaultOn = true, autoAttribution = true, classicDamageAnims = true }
	_G.NSCTTextLookDB = saved
	local db = { profile = { fontFlag = "OUTLINE", textShadow = false, sizing = { smallHits = true }, formatting = { size = 20 } } }
	eq(NS.applyDefaultChanges(db, "NSCTTextLookDB"), true, "the old text defaults are corrected once")
	eq(db.profile.fontFlag, "", "the outline default becomes plain")
	eq(db.profile.textShadow, true, "the shadow default becomes on")
	eq(db.profile.sizing.smallHits, false, "the small-hit default becomes off")
	eq(db.profile.formatting.size, 25, "the size default becomes 25")
	eq(_G.NSCTTextLookDB.textLookFixed, true, "the text-look correction is recorded")

	-- The correction runs once: a choice made afterwards (even the old value) sticks.
	db.profile.fontFlag = "THICKOUTLINE"
	db.profile.textShadow = false
	db.profile.sizing.smallHits = true
	db.profile.formatting.size = 28
	eq(NS.applyDefaultChanges(db, "NSCTTextLookDB"), false, "the text-look migration does not run twice")
	eq(db.profile.fontFlag, "THICKOUTLINE", "a later outline choice is preserved")
	eq(db.profile.textShadow, false, "a later shadow choice is preserved")
	eq(db.profile.sizing.smallHits, true, "a later small-hit choice is preserved")
	eq(db.profile.formatting.size, 28, "a later size choice is preserved")
	_G.NSCTTextLookDB = nil
end

--------------------------------------------------------------------------------
-- Auto attribution mode: Balanced solo/5-man, Strict raid, with manual overrides
--------------------------------------------------------------------------------

eq(NS.defaults.profile.attributionMode, "auto", "damage & heal filter defaults to Auto")

do
	local saved = {
		iconDefaultOff = true,
		whiteDefaultOn = true,
		classicDamageAnims = true,
	}
	_G.NSCTAutoMigrationDB = saved
	local db = { profile = { attributionMode = "strict" } }
	eq(NS.applyDefaultChanges(db, "NSCTAutoMigrationDB"), true,
		"a profile carrying the old Strict default moves to Auto once")
	eq(db.profile.attributionMode, "auto", "the old Strict default becomes Auto")
	eq(_G.NSCTAutoMigrationDB.autoAttribution, true, "the attribution migration is recorded")

	saved.autoAttribution = nil
	db.profile.attributionMode = "balanced"
	eq(NS.applyDefaultChanges(db, "NSCTAutoMigrationDB"), false,
		"a custom attribution filter is not migrated")
	eq(db.profile.attributionMode, "balanced", "the custom attribution filter is preserved")
	eq(NS.applyDefaultChanges(db, "NSCTAutoMigrationDB"), false,
		"the attribution migration does not run twice")

	-- A fresh profile (nil mode) must NOT be rewritten: nil already resolves to Auto,
	-- and writing on first load would also resurrect a deliberately removed key.
	saved.autoAttribution = nil
	db.profile.attributionMode = nil
	eq(NS.applyDefaultChanges(db, "NSCTAutoMigrationDB"), false,
		"a nil attribution mode is left alone (it already resolves to Auto)")
	eq(db.profile.attributionMode, nil, "a fresh profile keeps a nil attribution mode")
	eq(_G.NSCTAutoMigrationDB.autoAttribution, true, "the nil-mode run still records the migration")
	_G.NSCTAutoMigrationDB = nil
end

--------------------------------------------------------------------------------
-- Configurable shadow: a second FontString, because the client's own shadow is a fixed
-- 1px copy with no size, distance, angle or colour.
--------------------------------------------------------------------------------

NS.db.profile.useOffTargetAppearance = false
NS.db.profile.textShadow = true
NS.db.profile.shadow.size = 1.5
NS.db.profile.shadow.distance = 4
NS.db.profile.shadow.angle = 0
NS.db.profile.shadow.color = "ff0000"
NS.db.profile.shadow.alpha = 0.5
NS.db.profile.formatting.size = 20

_G.__now = 1300
createdFontStrings = {}
castAt("nameplate1", 133)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 800, SCHOOL_MASK_FIRE)
local shadowMain = _G.__lastNumberFontString
local shadowRegion = shadowMain and shadowMain.shadow
ok(shadowRegion ~= nil, "a shadow region is attached to every number")

if shadowRegion then
	eq(shadowMain._shadowOffset[1], 0, "the client's fixed shadow is off while the custom one is used")
	eq(shadowRegion._text, shadowMain._text, "the shadow carries the same text")
	ok(shadowRegion._font and shadowRegion._font.size == 30,
		"the shadow is scaled from the number's size", shadowRegion._font and shadowRegion._font.size)
	ok(shadowRegion._point and shadowRegion._point[2] == 4,
		"shadow distance drives the offset", shadowRegion._point and shadowRegion._point[2])
	ok(shadowRegion._textColor and shadowRegion._textColor[1] > 0.99 and shadowRegion._textColor[2] < 0.01,
		"the shadow colour is applied")
	ok(shadowRegion._alpha and math.abs(shadowRegion._alpha - 0.5) < 0.01,
		"the shadow opacity is applied", shadowRegion._alpha)
end

-- A secret amount reaches both sinks by identity, never formatted.
_G.__now = 1301
createdFontStrings = {}
castAt("nameplate1", 133)
-- Unreadable school for the same reason: the shadow is what this checks.
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", SECRET, SECRET)
local secretMain = _G.__lastNumberFontString
ok(secretMain and secretMain.shadow and secretMain.shadow._text == SECRET,
	"a secret amount reaches the shadow by identity too")

-- Off means off: the custom shadow disappears and the native one stays off.
NS.db.profile.textShadow = false
_G.__now = 1302
createdFontStrings = {}
castAt("nameplate1", 133)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 810, SCHOOL_MASK_FIRE)
local unshadowed = _G.__lastNumberFontString
ok(unshadowed and unshadowed.shadow and unshadowed.shadow._alpha == 0,
	"the custom shadow is invisible when the setting is off")
eq(unshadowed._shadowOffset[1], 0, "the native shadow stays off when the custom one is off")

-- The shadow fades with the text rather than on its own.
NS.db.profile.textShadow = true
_G.__now = 1310
createdFontStrings = {}
castAt("nameplate1", 133)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 820, SCHOOL_MASK_FIRE)
local fading = _G.__lastNumberFontString
_G.__now = 1310.5
local fadeTick = NS.frame and NS.frame._scripts and NS.frame._scripts["OnUpdate"]
if fading and fadeTick then pcall(fadeTick, NS.frame) end
ok(fading and fading.shadow and fading.shadow._alpha and fading.shadow._alpha > 0,
	"the shadow follows the animation alpha")

--------------------------------------------------------------------------------
-- Off-target numbers: a hit on another mob's plate uses the off-target size and opacity
--------------------------------------------------------------------------------

NS.db.profile.displayMode = "nameplates"
NS.db.profile.useOffTargetAppearance = true
NS.db.profile.displayOffTargetText = true
NS.db.profile.textShadow = false
NS.db.profile.formatting.size = 22
NS.db.profile.formatting.alpha = 1
NS.db.profile.offTargetFormatting.size = 11
NS.db.profile.offTargetFormatting.alpha = 0.3

plateFrames["nameplate2"] = CreateFrame("Frame", "Plate2")
_G.__unitIsTarget = "nameplate1"
_G.__playerHarmfulAuras = { nameplate1 = { 101 }, nameplate2 = { 102 } }

_G.__now = 1400
createdFontStrings = {}
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 900, SCHOOL_MASK_FIRE)
local onTargetNumber = _G.__lastNumberFontString
eq(onTargetNumber.NSCTFontSize, 22, "a hit on your target uses the normal size")

_G.__now = 1401
createdFontStrings = {}
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 901, SCHOOL_MASK_FIRE)
local offTargetNumber = _G.__lastNumberFontString
eq(offTargetNumber.NSCTFontSize, 11, "a hit on another mob's plate uses the off-target size")

_G.__now = 1401.4
local offtick = NS.frame and NS.frame._scripts and NS.frame._scripts["OnUpdate"]
if offtick then pcall(offtick, NS.frame) end
-- LibAnimate styles apply off-target alpha on the parent frame (FontString alpha is
-- the keyframe curve), legacy styles on the FontString itself: assert the effective
-- product either way. (No new locals: this chunk is at the 200-local ceiling.)
offtick = NS.libAnimate and NS.libAnimate.driverFrame
if offtick and offtick._scripts and offtick._scripts["OnUpdate"] then
	pcall(offtick._scripts["OnUpdate"], offtick)
end
ok(math.abs((offTargetNumber._alpha or 1) * ((offTargetNumber:GetParent() and offTargetNumber:GetParent()._alpha) or 1) - 0.3) < 0.05,
	"the off-target opacity is applied while it animates")

-- With off-target text off, the same hit is not drawn at all.
NS.db.profile.displayOffTargetText = false
_G.__now = 1402
createdFontStrings = {}
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 902, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 0, "off-target text can be switched off completely")
NS.db.profile.displayOffTargetText = true
_G.__playerHarmfulAuras = nil
_G.__unitIsTarget = nil

-- An unknown font falls back to the client's own default, which is right on every locale.
eq(NS.GetFontPath("definitely-not-a-font"), STANDARD_TEXT_FONT,
	"an unknown font resolves to the client default font")

--------------------------------------------------------------------------------
-- Two defects found by wowlua_ls, pinned so they cannot come back
--------------------------------------------------------------------------------

-- AceEvent exposes RegisterEvent/RegisterMessage only; RegisterUnitEvent lives on Frame.
-- The old pcall(self.RegisterUnitEvent, ...) failed silently, so spell attribution was
-- never registered at all.
ok(source and source:find("pcall%(self%.RegisterUnitEvent") == nil,
	"RegisterUnitEvent is never routed through AceEvent")
ok(NS.castFrame ~= nil, "the cast-attribution frame is created on a restricted client")
ok(NS.castFrame and NS.castFrame._events and NS.castFrame._events["UNIT_SPELLCAST_SUCCEEDED"],
	"cast attribution actually registers UNIT_SPELLCAST_SUCCEEDED")

-- Frame:StopMoving does not exist in the client API (it is StopMovingOrSizing), so the
-- window's OnDragStop handler used to throw on every drag release.
ok(settingsText and settingsText:find("StopMovingOrSizing") ~= nil,
	"the drag handler uses the real frame API")
ok(settingsText and settingsText:find("created%.StopMoving%)") == nil,
	"the window never calls the nonexistent Frame:StopMoving")





--------------------------------------------------------------------------------
-- Diagnostics: every drop has a reason, and the window reports it
--------------------------------------------------------------------------------

local d = NS.diagnostics
ok(type(d.dropped) == "table", "the diagnostics carry a drop table")
ok(d.registered == true, "the event source is recorded as subscribed")
ok(type(d.lastDraw) == "number", "the last draw time is recorded")
ok(type(d.secret) == "number", "secret amounts are counted")

NS.db.profile.displayMode = "nameplates"
NS.db.profile.showMisses = true
NS.db.profile.minDamage = 1000000
_G.__now = 1500
local dropsBefore = d.dropped["under the damage threshold"] or 0
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 5, SCHOOL_MASK_FIRE)
eq((d.dropped["under the damage threshold"] or 0), dropsBefore + 1, "a hit under the floor records why it was dropped")
eq(d.lastDrop, "under the damage threshold", "the last drop reason is remembered")
NS.db.profile.minDamage = 0

local healBefore = d.dropped["healing is off"] or 0
NS.db.profile.showHealing = false
_G.__now = 1501
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 10, 0)
ok((d.dropped["healing is off"] or 0) > healBefore, "a heal is counted as dropped when healing is off")
NS.db.profile.showHealing = true

local pooled, active = NS:GetPoolStats()
ok(type(pooled) == "number" and type(active) == "number", "pool statistics are readable")

-- The dashboard's status line reacts to the counters.
local dashboard = NS.settingsDashboard
ok(dashboard ~= nil and dashboard.status ~= nil, "the dashboard exposes its status line")
if dashboard then
	local previous = d.registered
	d.registered = false
	NS:RefreshSettings()
	ok((dashboard.status._text or ""):find("No event source") ~= nil,
		"the status line reports a missing event source", dashboard.status._text)
	d.registered = previous
	NS:RefreshSettings()
end

-- The copied report carries the session and the settings that shape a number, so one paste
-- explains what a character actually had set instead of asking them to re-read the UI.
do
	NS:OpenDashboard()
	local copyButton
	for _, frame in ipairs(createdFrames) do
		local label = frame.label and frame.label._text
		if label == "Copy details" and frame._scripts and frame._scripts.OnClick then
			copyButton = frame
			break
		end
	end
	ok(copyButton ~= nil, "the dashboard has a Copy details button")
	if copyButton then
		local hadDiagnostics = NS.db.profile.lastDiagnostics
		local savedNames = _G.__unitNames
		_G.__unitNames = { player = "Testchar" }
		copyButton._scripts.OnClick(copyButton)
		_G.__unitNames = savedNames
		local report = NS.db.profile.lastDiagnostics or ""
		ok(report:find("SESSION: profile=", 1, true) ~= nil, "the report names the profile")
		ok(report:find("character=Testchar", 1, true) ~= nil, "the report names the character")
		ok(report:find("STYLE: font=", 1, true) ~= nil, "the report carries the font style")
		local colours = report:match("COLOURS: ([^\n]*)") or ""
		ok(colours:find("school=" .. tostring(NS.db.profile.damageColor), 1, true) ~= nil
			and colours:find("ability=" .. tostring(NS.db.profile.useAbilityColor) .. "/" .. tostring(NS.db.profile.abilityColor), 1, true) ~= nil
			and colours:find("heal=" .. tostring(NS.db.profile.healColor), 1, true) ~= nil,
			"the report carries the colour settings", colours)
		local switches = report:match("SWITCHES: ([^\n]*)") or ""
		ok(switches:find("spell=" .. tostring(NS.db.profile.showSpellDamage), 1, true) ~= nil
			and switches:find("heal=" .. tostring(NS.db.profile.showHealing), 1, true) ~= nil
			and switches:find("whiteAuto=" .. tostring(NS.db.profile.whiteAutoAttacks), 1, true) ~= nil,
			"the report carries the category switches", switches)
		NS.db.profile.lastDiagnostics = hadDiagnostics
	end
end

--------------------------------------------------------------------------------
-- Search: one live row per match, reused between queries
--------------------------------------------------------------------------------

local uiFrame = _G.NameplateSCTSettingsFrame
local searchBox = uiFrame and uiFrame.searchBox
ok(searchBox ~= nil, "the title bar has a search box")

searchBox:SetText("shadow")
searchBox._scripts.OnTextChanged(searchBox)
local searchMatches = NS:SearchSettings("shadow")
ok(searchMatches > 0, "searching finds the shadow settings", searchMatches)
ok(searchBox._text == "shadow", "the search box keeps the query")

local firstRows = {}
for path, entry in pairs(NS.settingsSearchRows or {}) do firstRows[path] = entry end
ok(next(firstRows) ~= nil, "search results create live rows")

NS:SearchSettings("distance")
local kept = 0
for path, entry in pairs(NS.settingsSearchRows or {}) do
	if firstRows[path] == entry then kept = kept + 1 end
end
ok(kept > 0, "rows are reused between queries instead of being recreated")

eq(NS:SearchSettings("zzzz-no-such-setting"), 0, "a query with no match returns nothing")

-- Clearing with ESC returns to the page the search started from.
searchBox._scripts.OnEscapePressed(searchBox)
ok(searchBox._text == "", "ESC clears the search box")



--------------------------------------------------------------------------------
-- Colour picker, window size and backup
--------------------------------------------------------------------------------

local function controlFor(path)
	for _, control in ipairs(NS.settingsControls or {}) do
		if control.path == path and control.control then return control end
	end
end

local function openMenus()
	local count = 0
	for _, frame in ipairs(createdFrames) do
		if frame._name == "NameplateSCTSelectMenu" and frame:IsShown() then count = count + 1 end
	end
	return count
end

ok(NS.isForever == true, "the client identity is exported for the window to label")
ok(uiFrame.subtitle and tostring(uiFrame.subtitle._text):find("Forever", 1, true) ~= nil,
	"the window labels this client as Forever, not Classic", uiFrame.subtitle and uiFrame.subtitle._text)

eq(uiFrame:GetWidth(), 1200, "the window is 1200 wide")
eq(uiFrame:GetHeight(), 800, "the window is 800 tall")
ok(uiFrame.fitScale and uiFrame.fitScale > 0 and uiFrame.fitScale <= 1,
	"the window scales to fit the screen", uiFrame.fitScale)

local dashboardShadow = false
for _, control in ipairs(NS.settingsControls or {}) do
	if control.page == "dashboard" and control.path == "shadow.size" then dashboardShadow = true end
end
ok(dashboardShadow, "the dashboard carries the shadow controls")

-- Colour picker: the swatch opens the one shared menu and writes the hex value.
NS.db.profile.useMissColor = true
NS:RefreshSettings()
local missColour = controlFor("missColor")
ok(missColour ~= nil and missColour.swatch ~= nil, "colour fields have a swatch")
if missColour and missColour.swatch then
	local swatch = missColour.swatch
	pcall(swatch._scripts.OnClick, swatch)
	eq(openMenus(), 1, "the palette uses the one shared menu")

	local preset
	for _, row in ipairs(NS.selectMenuRows or {}) do
		if row.option and row.option.swatch and row.option.swatch ~= NS.db.profile.missColor then
			preset = row
			break
		end
	end
	ok(preset ~= nil, "the palette lists colour presets")
	if preset then
		preset._scripts.OnClick(preset)
		eq(openMenus(), 0, "picking a colour closes the palette")
		eq(NS.db.profile.missColor, preset.option.swatch, "picking a swatch writes its hex value")
	end
end
NS.db.profile.useMissColor = false

-- Backup: export, change, import back.
local exported = NS:ExportSettings()
ok(type(exported) == "string" and exported:sub(1, #"NameplateSCT settings v1") == "NameplateSCT settings v1",
	"the exported block starts with its header")
ok(exported:find("formatting.size=", 1, true) ~= nil, "the export contains the settings")

local originalSize = NS.db.profile.formatting.size
NS.db.profile.formatting.size = 55
local applied, refused = NS:ImportSettings(exported)
ok(applied > 40 and refused == 0, "a full settings block imports",
	("%d applied, %d refused"):format(applied or -1, refused or -1))
eq(NS.db.profile.formatting.size, originalSize, "importing restores a changed value")

-- Multiline lists survive the line-based format.
NS.db.profile.filter = "spell one\nspell two"
local roundTrip = NS:ExportSettings()
NS.db.profile.filter = ""
NS:ImportSettings(roundTrip)
eq(NS.db.profile.filter, "spell one\nspell two", "a multiline value survives export and import")

-- Unknown keys are refused, not written.
local badApplied, badRefused = NS:ImportSettings(
	"NameplateSCT settings v1\nnot.a.real.key=1\nformatting.size=33")
eq(badApplied, 1, "a known line in a mixed block is applied")
eq(badRefused, 1, "an unknown key is refused")
ok(NS.db.profile["not"] == nil, "an unknown key is not created in the profile")
NS.db.profile.filter = ""

-- A key whose runtime type differs from its default representation still imports correctly.
NS:ImportSettings("NameplateSCT settings v1\nstrata.target=5")
eq(NS.db.profile.strata.target, 5, "a numeric stratum imports as a number, not a string")

-- Nothing is applied without the header, and nothing is ever executed.
local garbageApplied, garbageRefused = NS:ImportSettings("return os.exit(1)")
ok(garbageApplied == 0 and garbageRefused < 0, "a block without the header is refused")
ok(_G.__executed == nil, "pasted text is parsed, never executed")
NS:RefreshSettings()

--------------------------------------------------------------------------------
-- Wiring audit: a control must write exactly the setting it declares, and every saved
-- setting must actually be read by the addon. Both are proved, not assumed.
--------------------------------------------------------------------------------

local function profileGet(path)
	local node = NS.db.profile
	for part in path:gmatch("[^.]+") do
		if type(node) ~= "table" then return nil end
		node = node[part]
	end
	return node
end

local function leafSnapshot()
	local snapshot = {}
	local function walk(node, prefix)
		for key, value in pairs(node) do
			local path = prefix == "" and key or (prefix .. "." .. key)
			if type(value) == "table" then walk(value, path) else snapshot[path] = value end
		end
	end
	walk(NS.db.profile, "")
	return snapshot
end

local function changedPaths(before, after)
	local changed = {}
	for path, value in pairs(after) do
		if before[path] ~= value then changed[#changed + 1] = path end
	end
	for path in pairs(before) do
		if after[path] == nil then changed[#changed + 1] = path end
	end
	table.sort(changed)
	return changed
end

local function writeSample(control)
	local current = profileGet(control.path)
	if control.kind == "toggle" then
		return not (current and true)
	elseif control.kind == "slider" then
		local minimum, maximum = control.min or 0, control.max or 100
		return current == minimum and maximum or minimum
	elseif control.kind == "select" then
		for _, option in ipairs(control.options or {}) do
			if option.value ~= current then return option.value end
		end
		return nil
	elseif control.kind == "hex" then
		return "a1b2c3"
	end
	return "sample line one"
end

local writeProblems = {}
for _, control in ipairs(controls) do
	local sample = writeSample(control)
	if sample == nil then
		writeProblems[#writeProblems + 1] = control.path .. " (no distinct value)"
	else
		local before = leafSnapshot()
		control.set(sample)
		local changed = changedPaths(before, leafSnapshot())
		local stored = profileGet(control.path)
		local expected = sample
		if control.kind == "hex" then expected = "a1b2c3" end

		if #changed ~= 1 or changed[1] ~= control.path then
			writeProblems[#writeProblems + 1] = control.path .. " wrote " .. table.concat(changed, "+")
		elseif stored ~= expected then
			writeProblems[#writeProblems + 1] = control.path .. " stored " .. tostring(stored)
		end

		-- Put the original value back so later checks see the profile they expected.
		control.set(profileGet(control.path) == before[control.path] and before[control.path] or before[control.path])
	end
end
ok(#writeProblems == 0, "every control writes exactly its own setting, nothing else",
	#writeProblems > 0 and table.concat(writeProblems, "; ") or nil)

-- Each setting must be consumed by the addon, not merely saved. Paths are matched with the
-- known aliases of db.profile (the code renames it to `global` twice).
local addonHandle = io.open(addonDir .. "NameplateSCT.lua", "r")
local addonText = addonHandle and addonHandle:read("*a")
if addonHandle then addonHandle:close() end
-- Bracket indexing is normalised to dot form first, so `profile["font"]` counts as a read.
local flat = (addonText or ""):gsub("%s+", "")
	:gsub('%[%s*"(.-)"%s*%]', ".%1")
	:gsub("%[%s*'(.-)'%s*%]", ".%1")

local aliases = { profile = true }
for name in flat:gmatch("local([%w_]+)=[%w_%.]-db%.profile") do aliases[name] = true end

-- Screen areas are read through one dynamic index (`area[key .. "X"]`), which no textual
-- scan can resolve, so they are accepted here with the reason recorded.
local readThroughDynamicIndex = {
	screen = "GetScreenAnchor / RefreshScreenAnchors index screen[key .. 'X']",
}

local unread = {}
for path in pairs(defaultsSet) do
	if readThroughDynamicIndex[path:match("^([%w_]+)%.")] then
		unread = unread
	else
		local escaped = path:gsub("%p", "%%%0")
		local found = false
		for alias in pairs(aliases) do
			if flat:find(alias .. "%." .. escaped) then
				found = true
				break
			end
		end
		if not found and path:find("%.") then
			-- nested tables may be held in a local of their own
			found = flat:find("%." .. escaped) ~= nil
		end
		if not found then unread[#unread + 1] = path end
	end
end
table.sort(unread)
ok(#unread == 0, "every saved setting is read by the addon",
	#unread > 0 and table.concat(unread, ", ") or nil)


--------------------------------------------------------------------------------
-- Window chrome, the shared selection menu and input validation
--------------------------------------------------------------------------------

local settingsFrame = _G.NameplateSCTSettingsFrame
ok(settingsFrame ~= nil, "the settings window exists")

local byPath = {}
for _, control in ipairs(NS.settingsControls or {}) do byPath[control.path] = control end

-- The page header follows the selection, so the window always says where you are.
settingsFrame:SelectPage("numbers")
eq(settingsFrame.pageTitle._text, "Numbers", "the page header names the page")
ok(tostring(settingsFrame.pageDescription._text or ""):find("Formatting") ~= nil,
	"the page header explains what the page is for")

-- Exactly one selection menu exists for the whole window, and a second selection reuses
-- it: the "two dropdowns at once" failure is structural, not a timing race.
local function shownMenus()
	local count = 0
	for _, frame in ipairs(createdFrames) do
		if frame._name == "NameplateSCTSelectMenu" and frame:IsShown() then count = count + 1 end
	end
	return count
end

local function menuObjects()
	local count = 0
	for _, frame in ipairs(createdFrames) do
		if frame._name == "NameplateSCTSelectMenu" then count = count + 1 end
	end
	return count
end

local modeButton = byPath.displayMode and byPath.displayMode.control
local fontButton = byPath.font and byPath.font.control
ok(modeButton ~= nil and fontButton ~= nil, "selection rows expose their control")

local openOk, openErr = pcall(modeButton._scripts.OnClick, modeButton)
ok(openOk, "opening a selection does not raise", openErr)
eq(shownMenus(), 1, "opening a selection shows exactly one menu")
ok(menuObjects() == 1, "the addon owns a single menu object", menuObjects())

local menuIdentity = NS.selectMenu
pcall(fontButton._scripts.OnClick, fontButton)
ok(NS.selectMenu == menuIdentity, "a second selection reuses the same menu")
eq(shownMenus(), 1, "two menus are never on screen at once")
ok(menuObjects() == 1, "opening a second selection cannot create a second menu", menuObjects())

-- Picking a value closes the menu and writes it. The mode row owns the menu again, so the
-- value that lands must be displayMode.
pcall(modeButton._scripts.OnClick, modeButton)
local originalMode = NS.db.profile.displayMode
local pick
for _, row in ipairs(NS.selectMenuRows or {}) do
	if row.option and row.option.value ~= originalMode then
		pick = row
		break
	end
end
ok(pick ~= nil, "the menu lists the alternatives")

local pickOk, pickErr = pcall(pick._scripts.OnClick, pick)
ok(pickOk, "picking a value does not raise", pickErr)
eq(shownMenus(), 0, "picking closes the menu")
ok(NS.db.profile.displayMode ~= originalMode, "picking writes the chosen value")
NS.db.profile.displayMode = originalMode

-- CJK option labels are measured, not byte-counted: a 10-character Chinese label must
-- open a menu narrower than the 360px cap the old byte estimate forced.
do
	local zhButton = byPath.displayMode and byPath.displayMode.control
	ok(zhButton ~= nil, "the display mode row exists for the CJK menu width check")
	if zhButton then
		pcall(zhButton._scripts.OnClick, zhButton)
		local menu = NS.selectMenu
		-- Reopen with a synthetic CJK-heavy option list through the same widget path.
		local W = NS.W
		local anchor = CreateFrame("Frame", nil, UIParent)
		anchor:SetSize(180, 30)
		W.OpenSelect(anchor, {
			{ value = "zh", text = "自动（单人/5人均衡，团队严格）" },
		}, "zh", function() end)
		local menuWidth = menu and menu:GetWidth()
		ok(menuWidth ~= nil and menuWidth <= 360 and menuWidth < 340,
			"a CJK-heavy menu sizes by measured width, not byte length (no 360px clamp)",
			menuWidth)
		ok(menuWidth ~= nil and menuWidth >= 200,
			"a CJK-heavy menu is still wide enough for its longest label", menuWidth)
		if W.CloseSelect then W.CloseSelect() end
	end
end

-- Clicking the row that is already open closes it instead of stacking another.
pcall(modeButton._scripts.OnClick, modeButton)
eq(shownMenus(), 1, "reopening shows the menu")
pcall(modeButton._scripts.OnClick, modeButton)
eq(shownMenus(), 0, "clicking the open row again closes its menu")

-- A colour field rejects bad input without writing it, and flags the field.
NS.db.profile.useMissColor = true
NS:RefreshSettings()
local hexBox = byPath.missColor and byPath.missColor.control
ok(hexBox ~= nil, "the miss colour field exists")
local originalHex = NS.db.profile.missColor
if hexBox then
	hexBox:SetText("not-a-colour")
	hexBox._scripts.OnEnterPressed(hexBox)
	eq(NS.db.profile.missColor, originalHex, "an invalid hex value is not saved")
	ok(hexBox._ring and hexBox._ring._color and hexBox._ring._color[1] > 0.8,
		"an invalid hex value flags the field red")

	hexBox:SetText("abc123")
	hexBox._scripts.OnEnterPressed(hexBox)
	eq(NS.db.profile.missColor, "abc123", "a valid hex value is saved")
end
NS.db.profile.useMissColor = false

-- The footer reports state, which is where a rejected value is explained.
NS:SetStatus("check the field", "warning")
eq(settingsFrame.statusText._text, "check the field", "the footer reports a message")

-- Pages are taller than their viewport: without clipping the rows would draw over the
-- bottom edge of the window, which is exactly what the first in-game screenshot showed.
local unclipped = {}
for pageId, viewport in pairs(uiFrame.pages or {}) do
	if viewport._clipsChildren ~= true then unclipped[#unclipped + 1] = pageId end
end
ok(#unclipped == 0, "every page clips its content to the viewport",
	#unclipped > 0 and table.concat(unclipped, ", ") or nil)

-- Wheel direction: a wheel-down notch scrolls down (content moves up), wheel-up returns.
local generalPage = uiFrame.pages and uiFrame.pages.general
ok(generalPage ~= nil and generalPage._scripts and generalPage._scripts.OnMouseWheel ~= nil,
	"the page viewport handles the wheel")
if generalPage and generalPage._scripts and generalPage._scripts.OnMouseWheel then
	generalPage:SetContentHeight(2000)
	generalPage._scripts.OnMouseWheel(generalPage, -1)
	ok(generalPage.content._point and generalPage.content._point[3] == 60,
		"a wheel-down notch scrolls down", generalPage.content._point and generalPage.content._point[3])

	generalPage._scripts.OnMouseWheel(generalPage, 1)
	ok(generalPage.content._point and generalPage.content._point[3] == 0,
		"a wheel-up notch scrolls back toward the top", generalPage.content._point and generalPage.content._point[3])
	generalPage:ResetScroll()
	generalPage:SetContentHeight(0)
end

-- The Appearance page previews the number with the live styling, so the shadow can be
-- tuned by looking at it instead of guessing.
local preview = NS.settingsPreview
ok(preview ~= nil and preview[1] and preview[1].text ~= nil, "the appearance page has a preview")
if preview then
	NS.db.profile.textShadow = true
	NS.db.profile.shadow.size = 2
	NS:RefreshSettings()
	eq(preview[1].text._text, "1,234", "the preview shows a sample number")
	ok(preview[1].shadow and preview[1].shadow:IsShown(), "the preview shows the shadow while it is on")
	ok(preview[1].shadow._font and preview[1].text._font
		and preview[1].shadow._font.size > preview[1].text._font.size,
		"the preview shadow tracks the size setting")

	NS.db.profile.textShadow = false
	NS:RefreshSettings()
	ok(preview[1].shadow and not preview[1].shadow:IsShown(),
		"the preview hides the shadow while it is off")
	NS.db.profile.textShadow = true
end

-- Resetting one page restores that page only.
NS.db.profile.formatting.size = 44
NS.db.profile.showMisses = false
NS:ResetPage("numbers")
eq(NS.db.profile.formatting.size, NS.defaults.profile.formatting.size, "reset page restores a default")
eq(NS.db.profile.showMisses, false, "reset page leaves other pages alone")
NS.db.profile.showMisses = true

-- Settings the restricted client cannot honour are shown disabled and say why; the ones it
-- can honour stay usable.
local gateProblems = {}
for path in pairs(NS.cleuOnlySettings or {}) do
	local control = byPath[path]
	if not control or not control.control then
		gateProblems[#gateProblems + 1] = path .. " (no control)"
	else
		control.control:Refresh()
		if not control.control.isDisabled then gateProblems[#gateProblems + 1] = path .. " (enabled)" end
		if not tostring(control.label or ""):find("combat log only", 1, true) then
			gateProblems[#gateProblems + 1] = path .. " (label)"
		end
	end
end
ok(#gateProblems == 0, "settings this client cannot honour are disabled, with the reason",
	#gateProblems > 0 and table.concat(gateProblems, "; ") or nil)

local wronglyDisabled = {}
for _, control in ipairs(NS.settingsControls or {}) do
	if not control.gated and control.control then
		control.control:Refresh()
		if control.control.isDisabled then wronglyDisabled[#wronglyDisabled + 1] = control.path end
	end
end
ok(#wronglyDisabled == 0, "settings that do apply on this client stay enabled",
	#wronglyDisabled > 0 and table.concat(wronglyDisabled, ", ") or nil)

--------------------------------------------------------------------------------
-- Player-only damage/miss attribution, Flame Shock / Serpent Sting off-target DoTs,
-- tightened heals, and default colors (white swings, yellow abilities & crits)
--------------------------------------------------------------------------------

NS:ClearAttribution()
NS.db.profile.displayMode = "nameplates"
NS.db.profile.displayOffTargetText = true
NS.db.profile.showMisses = true
NS.db.profile.showHealing = true
NS.db.profile.damageColor = true
NS.db.profile.useCritColor = true
NS.db.profile.critColor = "ffff00"
NS.db.profile.animations.autoattack = "verticalUp"
NS.db.profile.animations.ability = "verticalUp"
NS.db.profile.animations.crit = "verticalUp"
NS.db.profile.animations.autoattackcrit = "verticalUp"

plateFrames["nameplate1"] = CreateFrame("Frame", "PlateAttr1")
plateFrames["nameplate2"] = CreateFrame("Frame", "PlateAttr2")
plateFrames["nameplate3"] = CreateFrame("Frame", "PlateAttr3")

-- 1. Third-party damage on an off-target nameplate must never draw.
_G.__now = 2000
_G.__unitIsTarget = "nameplate1"
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 500, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 0, "another player's off-target hit is dropped")
eq(NS.diagnostics.lastDrop, "not your damage", "dropped third-party hit records the reason")

-- 2. Third-party hit in a dungeon pack you have threat on still drops without DoT or cast.
_G.__now = 2001
_G.__unitThreat = { nameplate2 = 1 }
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 500, SCHOOL_MASK_FROST)
eq(NS.diagnostics.drawn, 0, "another player's hit on a pack mob with no DoT or cast is dropped")
_G.__unitThreat = nil

-- 3. Targeting someone else's mob without attacking, casting or DoTs also drops their hits.
_G.__now = 2002
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 500, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 0, "another player's hit on your unattacked target is dropped")

-- 4. Damage taken by friendly units (e.g. tank or party member) never shows as your damage.
_G.__now = 2003
_G.__friendlyUnits = { nameplate2 = true }
_G.__unitThreat = { nameplate2 = 1 }
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 500, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 0, "friendly unit taking damage is dropped")
_G.__friendlyUnits = nil
_G.__unitThreat = nil

-- 5. Active player DoTs/debuffs (Flame Shock / Serpent Sting via HARMFUL|PLAYER) draw off-target.
_G.__now = 2004
_G.__playerHarmfulAuras = { nameplate2 = { 8050 } }
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 220, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 1, "Flame Shock / Serpent Sting off-target tick draws via HARMFUL|PLAYER")
_G.__now = 2005
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "PERIODIC", "", 225, SCHOOL_MASK_NATURE)
eq(NS.diagnostics.drawn, 1, "off-target PERIODIC tick also draws via HARMFUL|PLAYER")
_G.__playerHarmfulAuras = nil

-- 6. AoE casts (Whirlwind 1680) hit engaged mobs on off-targets, never unengaged nearby mobs.
_G.__now = 2006
_G.__unitThreat = { nameplate2 = 1 } -- nameplate3 is unengaged (nil threat)
FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-ww-1", 1680)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-ww-1", 1680)
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate3", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 0, "AoE cast drops hits on unengaged off-target mobs")
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 1, "AoE cast draws hits on engaged off-target mobs")
_G.__unitThreat = nil
NS:ClearAttribution()

-- 7. Changing target or removing a nameplate invalidates stale single-target cast attribution.
_G.__now = 2007
_G.__unitIsTarget = "nameplate1"
plateFrames.target = plateFrames["nameplate1"]
FireCastEvent("UNIT_SPELLCAST_SENT", "player", "OldMob", "cast-stale-1", 133)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-stale-1", 133)
_G.__unitIsTarget = "nameplate3"
plateFrames.target = plateFrames["nameplate3"]
FireEvent("PLAYER_TARGET_CHANGED")
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate3", "WOUND", "", 600, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 0, "changing target drops stale casts from hitting the new target")
NS:ClearAttribution()

-- 8. Default colors: auto-attacks (melee and ranged) are white, abilities are the ability colour
-- (yellow), and a crit keeps the colour of the hit that produced it.
eq(NS.defaults.profile.useCritColor, false, "crits keep the source colour by default")
eq(NS.defaults.profile.critColor, "ffff00", "critColor defaults to yellow (ffff00) when enabled")
eq(NS.defaults.profile.useAbilityColor, true, "abilities draw in one colour by default")
eq(NS.defaults.profile.abilityColor, "ffff00", "the ability colour defaults to yellow (ffff00)")
NS.db.profile.useCritColor = false
NS.db.profile.useAbilityColor = true

_G.__now = 2010
_G.__unitIsTarget = "nameplate1"
plateFrames.target = plateFrames["nameplate1"]
FireEvent("PLAYER_ENTER_COMBAT")

createdFontStrings = {}
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
local swingFS = _G.__lastNumberFontString
ok(swingFS and swingFS._textColor
	and swingFS._textColor[1] > 0.99 and swingFS._textColor[2] > 0.99 and swingFS._textColor[3] > 0.99,
	"default melee swing is white (#FFFFFF)")

_G.__now = 2011
createdFontStrings = {}
FireCastEvent("UNIT_SPELLCAST_SENT", "player", "TargetMob", "cast-aimed-1", 19434)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-aimed-1", 19434)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 750, SCHOOL_MASK_PHYSICAL)
local abilityFS = _G.__lastNumberFontString
ok(abilityFS and abilityFS._textColor
	and abilityFS._textColor[1] > 0.99 and abilityFS._textColor[2] > 0.99 and abilityFS._textColor[3] < 0.01,
	"physical ability hit is yellow (#FFFF00)")

_G.__now = 2012
createdFontStrings = {}
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "CRITICAL", 320, SCHOOL_MASK_PHYSICAL)
local swingCritFS = _G.__lastNumberFontString
ok(swingCritFS and swingCritFS._textColor
	and swingCritFS._textColor[1] > 0.99 and swingCritFS._textColor[2] > 0.99 and swingCritFS._textColor[3] > 0.99,
	"melee swing crit stays white (#FFFFFF)")

_G.__now = 2013
createdFontStrings = {}
FireCastEvent("UNIT_SPELLCAST_SENT", "player", "TargetMob", "cast-firecrit-1", 133)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-firecrit-1", 133)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "CRITICAL", 1100, SCHOOL_MASK_FIRE)
local spellCritFS = _G.__lastNumberFontString
ok(spellCritFS and spellCritFS._textColor
	and spellCritFS._textColor[1] > 0.99 and spellCritFS._textColor[2] > 0.99 and spellCritFS._textColor[3] < 0.01,
	"a fire ability crit is the ability colour (yellow), not the school colour")

FireEvent("PLAYER_LEAVE_COMBAT")

-- Auto Shot (75): normal white, crit yellow.
_G.__now = 2014
createdFontStrings = {}
FireCastEvent("UNIT_SPELLCAST_SENT", "player", "TargetMob", "cast-autoshot-1", 75)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-autoshot-1", 75)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 210, SCHOOL_MASK_PHYSICAL)
local autoShotFS = _G.__lastNumberFontString
ok(autoShotFS and autoShotFS._textColor
	and autoShotFS._textColor[1] > 0.99 and autoShotFS._textColor[2] > 0.99 and autoShotFS._textColor[3] > 0.99,
	"Auto Shot normal hit is white (#FFFFFF)")

-- The ability colour is a live setting: with it on an ability ignores its school, with it off the
-- school colour comes back.
local fireR, fireG, fireB = NS:GetTextColor(false, SCHOOL_MASK_FIRE, "Fireball", false)
ok(fireR > 0.99 and fireG > 0.99 and fireB < 0.01,
	"an ability uses the ability colour (#FFFF00), not the fire school colour")
NS.db.profile.useAbilityColor = false
fireR, fireG, fireB = NS:GetTextColor(false, SCHOOL_MASK_FIRE, "Fireball", false)
ok(fireR > 0.99 and fireG > 0.4 and fireG < 0.6 and fireB < 0.01,
	"turning the ability colour off restores the fire school colour (#FF8000)")
NS.db.profile.useAbilityColor = true

-- Ranged auto-attacks arrive as RANGE_DAMAGE carrying the shot's own name; they must read as a
-- swing so they draw white instead of taking the ability colour.
local realUnitGUID = UnitGUID
UnitGUID = function(unit)
	if unit == "nameplate1" then return "Creature-0-1-2-3-4" end
	return realUnitGUID(unit)
end
NS:NAME_PLATE_UNIT_ADDED("NAME_PLATE_UNIT_ADDED", "nameplate1")
UnitGUID = realUnitGUID

_G.__now = 2015
createdFontStrings = {}
NS:CombatFilter(0, "RANGE_DAMAGE", false, UnitGUID("player"), "Me", 0, 0,
	"Creature-0-1-2-3-4", "Mob", 0, 0, 75, "Auto Shot", SCHOOL_MASK_PHYSICAL, 210, 0, 0, 0, 0, false)
local rangedFS = _G.__lastNumberFontString
ok(rangedFS and rangedFS._textColor
	and rangedFS._textColor[1] > 0.99 and rangedFS._textColor[2] > 0.99 and rangedFS._textColor[3] > 0.99,
	"a ranged auto-attack (RANGE_DAMAGE) draws white")
eq(rangedFS and rangedFS._text, "210", "RANGE_DAMAGE still reads the amount from the right slot")
NS:NAME_PLATE_UNIT_REMOVED("NAME_PLATE_UNIT_REMOVED", "nameplate1")

-- 9. Tightened heals: pinned Flash Heal & self-only Exhilaration do not leak off-target heals.
_G.__friendlyUnits = { nameplate1 = true, nameplate2 = true }
_G.__unitNames = { nameplate1 = "Tank", nameplate2 = "OtherAlly" }
_G.__unitIsTarget = "nameplate1"
plateFrames.target = plateFrames["nameplate1"]
NS:ClearAttribution()

_G.__now = 2020
FireCastEvent("UNIT_SPELLCAST_SENT", "player", "Tank", "cast-fh-1", 2061)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-fh-1", 2061)
_G.__now = 2020.2
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "HEAL", "", 500, 0)
eq(NS.diagnostics.drawn, 0, "another healer's heal on an un-targeted ally is dropped inside 2s window")
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 500, 0)
eq(NS.diagnostics.drawn, 1, "your Flash Heal draws on the pinned recipient")

-- 10. Direct single-target Flash Heal must not keep Tank open for other healers 4s later,
-- and buff casts (Fortitude 1243) must never open a healing window.
_G.__now = 2024.0
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 650, 0)
eq(NS.diagnostics.drawn, 0, "another healer's direct heal on Tank 4s after your Flash Heal is dropped")

_G.__now = 2026
NS:ClearAttribution()
FireCastEvent("UNIT_SPELLCAST_SENT", "player", "Tank", "cast-fort-1", 1243)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-fort-1", 1243)
_G.__now = 2026.2
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 700, 0)
eq(NS.diagnostics.drawn, 0, "casting Power Word: Fortitude does not authorize other healers' heals")

-- 11. Unpinned secret-target Flash Heal allows at most one hit charge, never a raid flood.
_G.__now = 2028
NS:ClearAttribution()
_G.__unitIsTarget = nil
plateFrames.target = nil
FireCastEvent("UNIT_SPELLCAST_SENT", "player", SECRET, "cast-fh-sec", 2061)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-fh-sec", 2061)
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 550, 0)
FireEvent("UNIT_COMBAT", "nameplate2", "HEAL", "", 550, 0)
eq(NS.diagnostics.drawn, 1, "single-target secret heal admits at most one hit and drops subsequent raid heals")

-- 12. Utility casts (non-harmful) must never open a damage/AoE window, and strict mode
-- drops off-target AoE when threat is secret/unreadable.
_G.__friendlyUnits = nil
_G.__unitNames = nil
NS:ClearAttribution()
NS.db.profile.attributionMode = "strict"
_G.__now = 2030
FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-util-1", 99999)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-util-1", 99999)
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 300, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 0, "utility cast does not open a damage/AoE attribution window")

_G.__now = 2032
_G.__secretThreat = true
FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-ww-sec", 1680)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-ww-sec", 1680)
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 0, "strict mode drops off-target AoE when threat cannot be read (secret)")
_G.__secretThreat = nil

-- 12b. Caster casts: a projectile spell keeps its cast entry past the ordinary window, and a
-- hit whose school disagrees with the pending cast cannot spend that cast.
NS.db.profile.attributionMode = "strict"
NS:ClearAttribution()
_G.__playerAttackSpeed = 2.0
_G.__unitIsTarget = "nameplate1"
plateFrames.target = plateFrames["nameplate1"]
FireEvent("PLAYER_ENTER_COMBAT")
_G.__now = 2070.0
-- Fireball (delayed family): a hit 2.5 s after the cast still matches its late window.
_G.__lateBefore = NS.diagnostics.castLateMatched or 0
castAt("nameplate1", 133)
_G.__now = 2072.5
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 500, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 1, "a travel-time spell hit 2.5 s after its cast still draws")
eq(NS.diagnostics.castLateMatched, _G.__lateBefore + 1, "the late match is counted, so the window can be tuned from a report")
-- An ordinary (non-delayed) spell keeps the 2.0 s window: 2.5 s later it no longer matches.
-- Fireball is delayed, so a Whirlwind (1680) cast stands in for the ordinary case here; it is
-- only used for the window, since its AoE entry never reaches the cast-entry match.
NS:ClearAttribution()
_G.__now = 2080.0
castAt("nameplate1", 1680)
_G.__now = 2082.5
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 300, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 0, "an ordinary spell cast does not match past the ordinary window")
-- School mismatch on a single-target cast: Fireball (133) is pinned to Fire, so a pending
-- Fireball must not claim a physical hit on its plate. No auto attack is running, so the
-- white-swing path cannot answer for these hits first.
NS:ClearAttribution()
FireEvent("PLAYER_LEAVE_COMBAT")
_G.__now = 2090.0
castAt("nameplate1", 133)
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 0, "a pending fire cast cannot claim a physical hit")
-- ...but the same cast does take its own fire hit.
_G.__now = 2090.1
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 480, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 1, "the pending fire cast takes its own fire hit")
_G.__playerAttackSpeed = nil
FireEvent("PLAYER_LEAVE_COMBAT")

-- 12c. A channel owns its hits: the cast-entry match must not spend the channel's charge first.
-- Whirlwind (1680) is the stand-in channel: the harness marks it harmful and its school is pinned
-- to Physical. It is an AoE spell, so this exercises the AoE channel branch, which keeps
-- attributing same-plate hits while the channel is active.
NS:ClearAttribution()
_G.__now = 2100.0
_G.__unitIsTarget = "nameplate1"
plateFrames.target = plateFrames["nameplate1"]
FireCastEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-chan-dmg", 1680)
_G.__now = 2100.6
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 100, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 1, "a channel tick draws while the channel is active")
_G.__now = 2101.2
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 100, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 2, "a second channel tick still draws (the cast entry did not swallow it)")
_G.__channelMissBefore = NS.diagnostics.channelSchoolMisses or 0
_G.__now = 2101.3
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 100, SCHOOL_MASK_ARCANE)
eq(NS.diagnostics.drawn, 2, "a disjoint-school hit during an AoE channel does not attribute")
eq(NS.diagnostics.channelSchoolMisses, _G.__channelMissBefore,
	"the single-target channel miss counter is untouched by the AoE channel branch")
_G.__now = 2101.4
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 100, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 3, "a same-school hit during the AoE channel attributes again")
-- The channel ends and stops attributing.
FireCastEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast-chan-dmg", 1680)
_G.__now = 2101.6
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 100, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 3, "no attribution once the channel has stopped")

-- 12d. A channel owns only the hits it can attribute: a Fireball cast during a Blizzard channel
-- still matches a fire hit the Frost channel refuses, while the channel keeps its own frost hits.
NS:ClearAttribution()
_G.__now = 2110.0
_G.__unitIsTarget = "nameplate1"
plateFrames.target = plateFrames["nameplate1"]
FireCastEvent("UNIT_SPELLCAST_SENT", "player", "TargetMob", "cast-chan-blizz", 10)
FireCastEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-chan-blizz", 10)
castAt("nameplate1", 133)
_G.__now = 2110.2
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 100, SCHOOL_MASK_FROST)
eq(NS.diagnostics.drawn, 1, "the Blizzard channel still attributes its own frost tick")
_G.__now = 2110.3
_G.__channelMissBefore2 = NS.diagnostics.channelSchoolMisses or 0
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 150, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 2, "a Fireball cast during Blizzard matches a fire hit the Frost channel refuses")
eq(NS.diagnostics.channelSchoolMisses, _G.__channelMissBefore2,
	"a hit the cast entry matched is not also counted as a channel school miss")
FireCastEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast-chan-blizz", 10)

-- 12e. A single-target channel (no pinned plate, no cap) owns its hits, so a queued cast entry
-- is not spent while it is attributing; its disjoint-school hit is a miss, not the cast's.
-- Fireball (133) is the channel here because it has a pinned Fire school.
NS:ClearAttribution()
_G.__now = 2120.0
FireCastEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-chan-fb", 133)
castAt("nameplate1", 133)
_G.__now = 2120.2
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 100, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 1, "a single-target channel attributes its own fire hit")
_G.__now = 2120.3
_G.__channelMissBefore3 = NS.diagnostics.channelSchoolMisses or 0
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 150, SCHOOL_MASK_FROST)
eq(NS.diagnostics.drawn, 1, "a disjoint-school hit during a single-target channel does not attribute")
eq(NS.diagnostics.channelSchoolMisses, _G.__channelMissBefore3 + 1,
	"the single-target channel miss is counted")
FireCastEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast-chan-fb", 133)

-- 13. White swings on your target: your own combat state is not proof of who swung, so strict
-- admits at most one white number per weapon swing interval (0.9 x your attack speed), which
-- stops a second player's swing in the same interval from drawing on top of yours.
NS.db.profile.attributionMode = "strict"
NS:ClearAttribution()
_G.__playerAttackSpeed = 2.0
_G.__unitIsTarget = "nameplate1"
plateFrames.target = plateFrames["nameplate1"]
FireEvent("PLAYER_ENTER_COMBAT")
_G.__now = 2040.0
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 1, "strict draws your first swing on your target")
_G.__now = 2040.3
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 180, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 1, "strict drops a second swing inside your swing interval")
_G.__now = 2041.9
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 160, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 2, "strict draws your next swing on the beat")
-- Each hit is judged on its own: a swing that lands well off your beat is somebody else's,
-- even though it is comfortably later than one swing interval.
_G.__now = 2044.4
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 170, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 2, "a hit off your swing beat is refused")

-- 13a. The client's pushed range answer (PLAYER_SWING_RANGE_UPDATE) is preferred over polling
-- IsTargetWithinSwingRange per hit, and never outlives the target it was about.
NS:ClearAttribution()
_G.__unitIsTarget = "nameplate1"
plateFrames.target = plateFrames["nameplate1"]
FireEvent("PLAYER_ENTER_COMBAT")
_G.__now = 2060.0
_G.__swingRangeAnswer = true
_G.__swingRangePolled = 0
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 3, "the first hit anchors the beat")
eq(_G.__swingRangePolled, 1, "without a pushed answer the fallback polls the range")
FireEvent("PLAYER_SWING_RANGE_UPDATE", 0, false, true)
_G.__now = 2062.0
_G.__swingRangePolled = 0
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 3, "a pushed out-of-range answer refuses the on-beat hit")
eq(_G.__swingRangePolled, 0, "the pushed answer is used instead of polling")
FireEvent("PLAYER_SWING_RANGE_UPDATE", 0, true, true)
_G.__now = 2062.0
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 4, "a pushed in-range answer lets the next on-beat hit draw")
-- A target swap invalidates the cached answer: the plate check alone would not (the hit's
-- own plate has no entry), so PLAYER_TARGET_CHANGED must drop it.
_G.__savedNameplate2, _G.__savedUnitIsTarget = plateFrames.nameplate2, _G.__unitIsTarget
plateFrames.nameplate2 = plateFrames["nameplate1"]
_G.__unitIsTarget = "nameplate2"
FireEvent("PLAYER_TARGET_CHANGED")
_G.__now = 2064.0
_G.__swingRangePolled = 0
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(_G.__swingRangePolled, 1, "PLAYER_TARGET_CHANGED drops the pushed answer, so the fallback polls again")
plateFrames.nameplate2 = _G.__savedNameplate2
_G.__unitIsTarget = _G.__savedUnitIsTarget
plateFrames.target = plateFrames["nameplate1"]
_G.__swingRangeAnswer = nil
_G.__swingRangePolled = nil
-- One later accepted swing re-anchors the beat for the sections below.
_G.__now = 2070.0
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)

-- 13b. The client's own swing timer (C_SwingTimer PLAYER_SWING) marks YOUR swing. A hit that
-- lands just after it is yours even though it is nowhere near the predicted beat, and the swing
-- is consumed by exactly one number.
NS.db.profile.attributionMode = "strict"
NS:ClearAttribution()
_G.__unitIsTarget = "nameplate1"
plateFrames.target = plateFrames["nameplate1"]
FireEvent("PLAYER_ENTER_COMBAT")
_G.__now = 2050.0
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 1, "the first swing anchors on your target")
_G.__now = 2050.5
FireEvent("PLAYER_SWING", 2.0, 0)
_G.__now = 2050.6
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 180, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 2, "your PLAYER_SWING authorises the white hit that follows it")
_G.__now = 2050.7
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 190, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 2, "one swing event authorises only one white hit")

NS.db.profile.attributionMode = "all"
NS:ClearAttribution()
_G.__now = 2060.0
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 1, "'all' draws the first swing on target")
_G.__now = 2060.3
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 180, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 2, "'all' draws a rapid third-party swing too")
_G.__now = 2061.4
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 160, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 3, "'all' draws the next swing after the weapon interval")
FireEvent("PLAYER_LEAVE_COMBAT")
_G.__playerAttackSpeed = nil
NS.db.profile.attributionMode = "balanced"

-- 14. New dashboard/settings controls: whiteAutoAttacks, attributePlayerDots, attributeAoeCasts, attributionMode.
NS:ClearAttribution()
_G.__now = 2050
FireEvent("PLAYER_ENTER_COMBAT")
NS.db.profile.whiteAutoAttacks = false
createdFontStrings = {}
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 155, SCHOOL_MASK_PHYSICAL)
local yellowSwingFS = _G.__lastNumberFontString
ok(yellowSwingFS and yellowSwingFS._textColor
	and yellowSwingFS._textColor[1] > 0.99 and yellowSwingFS._textColor[2] > 0.99 and yellowSwingFS._textColor[3] < 0.01,
	"turning whiteAutoAttacks off uses yellow physical colour for swings")
NS.db.profile.whiteAutoAttacks = true
FireEvent("PLAYER_LEAVE_COMBAT")

_G.__playerHarmfulAuras = { nameplate2 = { 8050 } }
NS.db.profile.attributePlayerDots = false
_G.__now = 2055
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "PERIODIC", "", 220, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 0, "turning off attributePlayerDots suppresses off-target HARMFUL|PLAYER DoTs")
NS.db.profile.attributePlayerDots = true
_G.__now = 2056
FireEvent("UNIT_COMBAT", "nameplate2", "PERIODIC", "", 220, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 1, "re-enabling attributePlayerDots restores off-target DoTs")
_G.__playerHarmfulAuras = nil

NS.db.profile.attributionMode = "all"
_G.__now = 2060
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 500, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 1, "setting attributionMode to 'all' shows all nearby combat hits")
-- The AoE/pet toggle pins below exercise balanced heuristics, not strict fail-closed.
NS.db.profile.attributionMode = "balanced"

-- attributeAoeCasts and attributePetTargets toggles.
NS:ClearAttribution()
_G.__unitThreat = { nameplate2 = 1 }
NS.db.profile.attributeAoeCasts = false
_G.__now = 2062
FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-ww-off", 1680)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-ww-off", 1680)
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 0, "turning off attributeAoeCasts drops off-target Whirlwind hits")
NS.db.profile.attributeAoeCasts = true
_G.__now = 2063
FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-ww-on", 1680)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-ww-on", 1680)
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 1, "re-enabling attributeAoeCasts restores off-target Whirlwind hits")
_G.__unitThreat = nil

NS:ClearAttribution()
_G.__hasPet = true
_G.__unitIsPetTarget = "nameplate2"
NS.db.profile.attributePetTargets = false
_G.__now = 2064
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 110, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 0, "turning off attributePetTargets suppresses pettarget physical hits")
NS.db.profile.attributePetTargets = true
_G.__now = 2065
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 110, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 1, "re-enabling attributePetTargets restores pettarget physical hits")
_G.__hasPet = nil
_G.__unitIsPetTarget = nil

_G.__now = 2070
NS:ClearAttribution()
FireCastEvent("UNIT_SPELLCAST_SENT", "player", "Me", "cast-exhil-1", 109304)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-exhil-1", 109304)
_G.__now = 2070.1
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "HEAL", "", 900, 0)
eq(NS.diagnostics.drawn, 0, "self-only heal (Exhilaration) never opens off-target heals")
FireEvent("UNIT_COMBAT", "player", "HEAL", "", 900, 0)
eq(NS.diagnostics.drawn, 1, "self-only heal draws on player")

_G.__friendlyUnits = nil
_G.__unitNames = nil
_G.__unitIsTarget = nil
plateFrames.target = nil
plateFrames["nameplate2"] = nil
plateFrames["nameplate3"] = nil
NS:ClearAttribution()

--------------------------------------------------------------------------------
-- 1.70 audit pins: group/raid secret scenarios, realm-safe names and strict fail-closed
--------------------------------------------------------------------------------

-- (5) UNIT_COMBAT can report a target-of-target alias for a group member. Those tokens must
-- be dropped before any plate lookup: the stub raises on them just as the client does.
plateFrames["nameplate2"] = CreateFrame("Frame", "PlateGroupSecret")
_G.__now = 2100
NS.diagnostics.drawn = 0
local lookupsBefore = _G.__plateLookups or 0
for _, token in ipairs({ "party1target", "raid1target" }) do
	FireEvent("UNIT_COMBAT", token, "WOUND", "", 500, SCHOOL_MASK_FIRE)
end
eq(NS.diagnostics.drawn, 0, "party1target/raid1target UNIT_COMBAT hits are dropped")
eq(_G.__plateLookups or 0, lookupsBefore, "group target-of-target tokens never reach the plate lookup")
eq(NS.diagnostics.lastDrop, "target-of-target is not you", "the alias drop records its reason")

-- (1) CanCompareUnitTokens refusing a party1/raid1 comparison is a counted refusal, not a
-- false answer. Both a plain `false` and a raised precondition must be contained.
local realCanCompare = C_Secrets.CanCompareUnitTokens
local function isGroupToken(unit)
	return type(unit) == "string"
		and (string.sub(unit, 1, 6) == "party1" or string.sub(unit, 1, 5) == "raid1")
end
C_Secrets.CanCompareUnitTokens = function(u1, u2)
	if isGroupToken(u1) or isGroupToken(u2) then return false end
	return true
end
_G.__now = 2101
local refusedBefore = NS.diagnostics.refused
NS.diagnostics.drawn = 0
lookupsBefore = _G.__plateLookups or 0
FireEvent("UNIT_COMBAT", "party1target", "WOUND", "", 500, SCHOOL_MASK_FIRE)
FireEvent("UNIT_COMBAT", "raid1target", "WOUND", "", 500, SCHOOL_MASK_FIRE)
ok(NS.diagnostics.refused > refusedBefore, "a CanCompareUnitTokens refusal increments diagnostics.refused",
	("%d -> %d"):format(refusedBefore, NS.diagnostics.refused))
eq(NS.diagnostics.drawn, 0, "a refused group-member comparison drops the hit")
eq(_G.__plateLookups or 0, lookupsBefore, "a refused comparison drops before the plate lookup")

C_Secrets.CanCompareUnitTokens = function(u1, u2)
	if isGroupToken(u1) or isGroupToken(u2) then error("CanCompareUnitTokens is restricted", 2) end
	return true
end
refusedBefore = NS.diagnostics.refused
NS.diagnostics.drawn = 0
local raisedOK, raisedErr = pcall(FireEvent, "UNIT_COMBAT", "party1target", "WOUND", "", 500, SCHOOL_MASK_FIRE)
ok(raisedOK, "a raising CanCompareUnitTokens does not escape the combat handler", raisedErr)
ok(NS.diagnostics.refused > refusedBefore, "a raising precondition is counted as a refusal")
eq(NS.diagnostics.drawn, 0, "a raising precondition drops the hit")
C_Secrets.CanCompareUnitTokens = realCanCompare -- nil restores the absent precondition

-- (2) A secret cast target must not reach isAoeDamageSpell as a comparable string. With the
-- harness's table-valued SECRET, the old `rawTargetName or targetName` call made isAoe=false;
-- the post-guard nil correctly yields an unknown-target AoE in balanced mode.
NS.db.profile.attributionMode = "balanced"
NS:ClearAttribution()
_G.__unitIsTarget = nil
plateFrames.target = nil
_G.__unitThreat = { nameplate2 = 1 }
_G.__now = 2102
local sentOK, sentErr = pcall(FireCastEvent, "UNIT_SPELLCAST_SENT", "player", SECRET, "cast-secret-target", 133)
ok(sentOK, "a secret cast target does not raise in balanced mode", sentErr)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-secret-target", 133)
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 300, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 1, "a secret cast target is never compared as a plain empty name")
_G.__unitThreat = nil

NS:ClearAttribution()
NS.db.profile.attributionMode = "all"
_G.__now = 2103
sentOK, sentErr = pcall(FireCastEvent, "UNIT_SPELLCAST_SENT", "player", SECRET, "cast-secret-target-all", 133)
ok(sentOK, "a secret cast target does not raise in all mode", sentErr)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-secret-target-all", 133)
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 310, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 1, "all mode still draws after a secret cast target")
NS.db.profile.attributionMode = "balanced"

-- (3) UnitIsUnit's documented ReturnNothing is a refused comparison (N1). With the
-- CanCompareUnitTokens precondition absent, a refused increment proves answered=false.
NS:ClearAttribution()
_G.__unitIsTarget = "nameplate1"
plateFrames.target = plateFrames["nameplate1"]
local realUnitIsUnitLocal = UnitIsUnit
UnitIsUnit = function() return end
_G.__now = 2104
refusedBefore = NS.diagnostics.refused
local zeroOK, zeroErr = pcall(FireEvent, "UNIT_COMBAT", "nameplate1", "WOUND", "", 700, SCHOOL_MASK_FIRE)
ok(zeroOK, "a UnitIsUnit ReturnNothing does not raise", zeroErr)
ok(NS.diagnostics.refused > refusedBefore, "UnitIsUnit ReturnNothing is counted as refused (answered=false)",
	("%d -> %d"):format(refusedBefore, NS.diagnostics.refused))
UnitIsUnit = realUnitIsUnitLocal

-- (4) A secret party/raid UnitGUID must never be cached into guidToUnit. A sentinel string
-- taught to the secret predicates models a secret GUID while still being usable as a CLEU
-- key after the predicates are restored; screen mode lets a cached GUID draw without a plate.
local secretGroupGUID = "Party-1-SECRET"
local plainGroupGUID = "Party-1-PLAIN"
local realIsSecret, realCanAccess, realUnitGUIDLocal = issecretvalue, canaccessvalue, UnitGUID
local oldDisplayMode = NS.db.profile.displayMode
NS.db.profile.displayMode = "screen"

-- Positive control: a readable party GUID is cached and a player CLEU hit draws from it.
UnitGUID = function(unit)
	if unit == "party2" then return plainGroupGUID end
	return realUnitGUIDLocal(unit)
end
NS:NAME_PLATE_UNIT_ADDED("NAME_PLATE_UNIT_ADDED", "party2")
NS.diagnostics.drawn = 0
NS:CombatFilter(0, "SPELL_DAMAGE", false, realUnitGUIDLocal("player"), "Me", 0, 0,
	plainGroupGUID, "PartyAlly", 0, 0, 133, "Fireball", SCHOOL_MASK_FIRE, 300, 0, 0, 0, 0, false)
eq(NS.diagnostics.drawn, 1, "control: a readable party GUID is cached into guidToUnit")
NS:NAME_PLATE_UNIT_REMOVED("NAME_PLATE_UNIT_REMOVED", "party2")

-- The secret case now has the same observable path but must not draw.
issecretvalue = function(v) return v == SECRET or v == secretGroupGUID end
canaccessvalue = function(v) return v ~= SECRET and v ~= secretGroupGUID end
UnitGUID = function(unit)
	if unit == "party1" or unit == "raid1" then return secretGroupGUID end
	return realUnitGUIDLocal(unit)
end
local guidOK, guidErr = pcall(NS.NAME_PLATE_UNIT_ADDED, NS, "NAME_PLATE_UNIT_ADDED", "party1")
ok(guidOK, "a secret party1 GUID does not raise on nameplate add", guidErr)
guidOK, guidErr = pcall(NS.NAME_PLATE_UNIT_ADDED, NS, "NAME_PLATE_UNIT_ADDED", "raid1")
ok(guidOK, "a secret raid1 GUID does not raise on nameplate add", guidErr)
UnitGUID, issecretvalue, canaccessvalue = realUnitGUIDLocal, realIsSecret, realCanAccess
NS.diagnostics.drawn = 0
NS:CombatFilter(0, "SPELL_DAMAGE", false, realUnitGUIDLocal("player"), "Me", 0, 0,
	secretGroupGUID, "PartyAlly", 0, 0, 133, "Fireball", SCHOOL_MASK_FIRE, 300, 0, 0, 0, 0, false)
eq(NS.diagnostics.drawn, 0, "a secret party/raid GUID is not cached into guidToUnit")
NS.db.profile.displayMode = oldDisplayMode

-- (6) namesMatch is realm-aware: the wrong realm must not consume the strict heal charge.
NS.db.profile.attributionMode = "strict"
NS:ClearAttribution()
_G.__friendlyUnits = { nameplate1 = true, nameplate2 = true }
_G.__unitNames = { nameplate1 = "Ally-RealmA", nameplate2 = "Ally-RealmB" }
_G.__now = 2105
FireCastEvent("UNIT_SPELLCAST_SENT", "player", "Ally-RealmA", "cast-realm-1", 2061)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-realm-1", 2061)
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "HEAL", "", 400, 0)
eq(NS.diagnostics.drawn, 0, "namesMatch does not collide across two realms")
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 400, 0)
eq(NS.diagnostics.drawn, 1, "namesMatch still matches the same name on the same realm")
_G.__friendlyUnits = nil
_G.__unitNames = nil

-- (7) Strict mode attributes your own targeted cast to the unit you cast at.
NS.db.profile.attributionMode = "strict"
NS:ClearAttribution()
_G.__unitIsTarget = "nameplate1"
plateFrames.target = plateFrames["nameplate1"]
_G.__now = 2106
FireCastEvent("UNIT_SPELLCAST_SENT", "player", "TargetMob", "cast-strict-f2", 133)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-strict-f2", 133)
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 500, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 1, "strict draws your own targeted cast")

-- (8) The group guard: a raid/group member's unit never draws, in every attribution mode.
-- UNIT_COMBAT reports a party or raid member's own hits and the damage they take, and the
-- unit token is the only thing that names them.
NS.__prevPersonal = NS.db.profile.personal
NS.db.profile.personal = true
-- Screen mode needs no nameplate, so the group guard is the ONLY thing that can drop a member.
NS.__prevDisplay = NS.db.profile.displayMode
NS.db.profile.displayMode = "screen"
for i, mode in ipairs({ "strict", "balanced", "all" }) do
	NS.db.profile.attributionMode = mode
	NS:ClearAttribution()
	_G.__groupUnits = { party1 = true }
	_G.__raidUnits = { raid1 = 3, raid2 = SECRET }
	_G.__unitIsTarget = "nameplate1"
	plateFrames.target = plateFrames["nameplate1"]
	_G.__now = 2110 + i * 10
	NS.diagnostics.drawn = 0
	FireEvent("UNIT_COMBAT", "party1", "WOUND", "", 500, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, 0, "a party member's hit is not drawn (" .. mode .. ")")
	eq(NS.diagnostics.lastDrop, "another group member", "the group guard records why it dropped")
	FireEvent("UNIT_COMBAT", "raid1", "WOUND", "", 500, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, 0, "a raid member's hit is not drawn (" .. mode .. ")")
	-- The player's own token is never blocked by the guard.
	FireEvent("UNIT_COMBAT", "player", "WOUND", "", 500, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, 1, "your own unit still draws (" .. mode .. ")")
	-- A SECRET raid index must not raise: the index is a number, not a bool, and is unreadable.
	_G.__now = 2120 + i * 10
	FireEvent("UNIT_COMBAT", "raid2", "WOUND", "", 500, SCHOOL_MASK_PHYSICAL)
	_G.__groupUnits, _G.__raidUnits = nil, nil
end
NS.db.profile.personal = NS.__prevPersonal
NS.__prevPersonal = nil
NS.db.profile.displayMode = NS.__prevDisplay
NS.__prevDisplay = nil
NS.db.profile.attributionMode = "strict"

-- Contrast: balanced still attributes exactly that hit to the targeted cast.
NS.db.profile.attributionMode = "balanced"
NS:ClearAttribution()
_G.__now = 2107
FireCastEvent("UNIT_SPELLCAST_SENT", "player", "TargetMob", "cast-balanced-f2", 133)
FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-balanced-f2", 133)
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 500, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 1, "balanced keeps the targeted-cast attribution heuristic")

_G.__unitIsTarget = nil
plateFrames.target = nil
plateFrames["nameplate2"] = nil
NS:ClearAttribution()

--------------------------------------------------------------------------------
-- AoE school-mask check and per-plate single-hit cap
--------------------------------------------------------------------------------

do
	NS.db.profile.attributionMode = "balanced"
	_G.__unitIsTarget = "nameplate1"
	plateFrames.target = plateFrames["nameplate1"]

	-- Whirlwind is Physical in Forever: a Fire hit inside its window must not consume it.
	NS:ClearAttribution()
	_G.__now = 2200
	FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-ww-school-1", 1680)
	FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-ww-school-1", 1680)
	NS.diagnostics.drawn = 0
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 400, SCHOOL_MASK_FIRE)
	eq(NS.diagnostics.drawn, 0, "a cross-school hit is not admitted by an AoE cast")
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, 1, "the matching-school hit still draws")
	-- One single-hit AoE cast may only land once on the same plate.
	_G.__now = 2200.2
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, 1, "a second hit on the same plate is capped for a single-hit AoE")
	-- A re-cast inside the window does NOT reset the cap: it is keyed by spell+plate
	-- with an expiry outside the cast entries, so the second cast still cannot land
	-- a second number on this plate.
	_G.__now = 2200.4
	FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-ww-school-2", 1680)
	FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-ww-school-2", 1680)
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, 1, "re-casting inside the window does not reset the per-plate cap")
	-- After the window expires the cap lifts.
	_G.__now = 2203.0
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, 1, "the capped hit stays dropped after the cast itself expires")
	FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-ww-school-3", 1680)
	FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-ww-school-3", 1680)
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, 2, "once the cap window expires a new cast hits the plate again")

	-- Ground/multi-hit AoEs are exempt from the per-plate cap: Blizzard ticks repeatedly.
	NS:ClearAttribution()
	_G.__now = 2201
	FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-blizzard-1", 10)
	FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-blizzard-1", 10)
	NS.diagnostics.drawn = 0
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 100, SCHOOL_MASK_FROST)
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 100, SCHOOL_MASK_FROST)
	eq(NS.diagnostics.drawn, 2, "a ground AoE may tick repeatedly on the same plate")
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 100, SCHOOL_MASK_FIRE)
	eq(NS.diagnostics.drawn, 2, "a ground AoE still rejects the wrong school")

	-- A miss can carry schoolMask 0: the school check skips it rather than dropping it.
	NS:ClearAttribution()
	_G.__now = 2202
	FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-ww-zero-miss", 1680)
	FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-ww-zero-miss", 1680)
	NS.diagnostics.drawn = 0
	FireEvent("UNIT_COMBAT", "nameplate1", "DODGE", "", 0, 0)
	eq(NS.diagnostics.drawn, 1, "an AoE miss with schoolMask 0 is not rejected by the school check")

	NS:ClearAttribution()
	_G.__unitIsTarget = nil
	plateFrames.target = nil
	NS.db.profile.attributionMode = "strict"
end

--------------------------------------------------------------------------------
-- Auto attribution behavior: off-target AoE shows in solo/5-man, stays strict in raids
--------------------------------------------------------------------------------

do
	local previousMode = NS.db.profile.attributionMode
	plateFrames["nameplate2"] = plateFrames["nameplate2"] or CreateFrame("Frame", "PlateAutoOff")
	_G.__unitIsTarget = "nameplate1"
	plateFrames.target = plateFrames["nameplate1"]
	_G.__unitThreat = { nameplate2 = 1 }

	-- Auto in solo: Balanced, so an engaged off-target AoE hit draws.
	NS.db.profile.attributionMode = "auto"
	_G.__isInRaid = false
	_G.__numGroupMembers = 1
	_G.__now = 2300
	NS:ClearAttribution()
	FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-auto-solo", 1680)
	FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-auto-solo", 1680)
	NS.diagnostics.drawn = 0
	FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, 1, "auto mode draws your off-target AoE in solo play")

	-- Auto in a raid: Strict, so an off-target hit is dropped.
	_G.__isInRaid = true
	_G.__numGroupMembers = 15
	_G.__now = 2302
	NS:ClearAttribution()
	FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-auto-raid", 1680)
	FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-auto-raid", 1680)
	NS.diagnostics.drawn = 0
	FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, 0, "auto mode uses Strict in a raid and drops off-target AoE")

	-- Manual Strict override still drops off-target AoE in solo.
	NS.db.profile.attributionMode = "strict"
	_G.__isInRaid = false
	_G.__numGroupMembers = 1
	_G.__now = 2304
	NS:ClearAttribution()
	FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-strict-solo", 1680)
	FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-strict-solo", 1680)
	NS.diagnostics.drawn = 0
	FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, 0, "manual Strict override still drops off-target AoE in solo play")

	-- Manual Balanced override draws off-target AoE even in a raid.
	NS.db.profile.attributionMode = "balanced"
	_G.__isInRaid = true
	_G.__numGroupMembers = 15
	_G.__now = 2306
	NS:ClearAttribution()
	FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-balanced-raid", 1680)
	FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-balanced-raid", 1680)
	NS.diagnostics.drawn = 0
	FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, 1, "manual Balanced override draws off-target AoE in a raid")

	-- Clean up and let the cached group state settle as solo before later tests.
	NS.db.profile.attributionMode = previousMode
	_G.__isInRaid = false
	_G.__numGroupMembers = 1
	_G.__now = 2310
	NS:ClearAttribution()
	_G.__isInRaid = nil
	_G.__numGroupMembers = nil
	_G.__unitThreat = nil
	_G.__unitIsTarget = nil
	plateFrames.target = nil
	plateFrames["nameplate2"] = nil
end

--------------------------------------------------------------------------------
-- Animation styles ported from ClassicNumbers. They are pure position maths, so the
-- proof is that every selectable style reaches its number and survives the tick: a
-- missing easing curve, a nil offset or a bad branch shows up here instead of in game.
-- This runs last on purpose: ticking the animation loop recycles FontStrings into the
-- pool, and earlier checks assume a fresh FontString is created for them.
--------------------------------------------------------------------------------

local ANIMATION_STYLES_UNDER_TEST = {
	"verticalUp", "verticalDown", "fountain", "rainfall", "fireworks",
	"arc", "sway", "wave", "classic", "classicnumbers",
}

local finalTick = NS.frame and NS.frame._scripts and NS.frame._scripts["OnUpdate"]
ok(finalTick ~= nil, "the animation tick is installed for the ported styles")

if finalTick and plateFrames["nameplate1"] then
	for _, style in ipairs(ANIMATION_STYLES_UNDER_TEST) do
		_G.__now = _G.__now + 1
		createdFontStrings = {}
		NS:DisplayText(nil, "100", 20, style, nil, false, "Riptide", "nameplate1", 1, 1, 1)
		local styleFontString = _G.__lastNumberFontString
		eq(styleFontString and styleFontString.animation, style,
			"the '" .. style .. "' style reaches the number")
		if styleFontString then
			eq(math.abs(styleFontString.trajectoryDirection or 0), 1,
				"the '" .. style .. "' style has a left/right direction")
		end
		_G.__now = _G.__now + 0.2
		local ticked, tickError = pcall(finalTick, NS.frame)
		ok(ticked, "the '" .. style .. "' style animates without error", tickError)
		ok(styleFontString and styleFontString._point
			and type(styleFontString._point[2]) == "number"
			and type(styleFontString._point[3]) == "number",
			"the '" .. style .. "' style puts the number on a numeric point")
	end

	-- A lateral style must actually move sideways; otherwise the branches exist but
	-- position nothing.
	_G.__now = _G.__now + 1
	createdFontStrings = {}
	NS:DisplayText(nil, "100", 20, "sway", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	_G.__now = _G.__now + 0.2
	local swayed, swayError = pcall(finalTick, NS.frame)
	-- Sway is LibAnimate-driven now: tick its driver too, like tickAll below.
	if swayed and NS.libAnimate and NS.libAnimate.driverFrame then
		local driverUpdate = NS.libAnimate.driverFrame._scripts and NS.libAnimate.driverFrame._scripts["OnUpdate"]
		if driverUpdate then
			local libOk, libErr = pcall(driverUpdate, NS.libAnimate.driverFrame)
			if not libOk then swayed, swayError = false, libErr end
		end
	end
	ok(swayed, "the sway style ticks", swayError)
	local swayedFontString = _G.__lastNumberFontString
	ok(swayedFontString and swayedFontString._point
		and math.abs(swayedFontString._point[2]) > 0.5,
		"sway actually moves the number sideways",
		swayedFontString and swayedFontString._point and tostring(swayedFontString._point[2]))

	-- ClassicNumbers & Classic: LibAnimate integration + unified non-overlapping group layout.
	; (function()
		local libAnimate = NS.libAnimate
		local function tickAll()
			local okTick, errTick = pcall(finalTick, NS.frame)
			if not okTick then return false, errTick end
			if libAnimate and libAnimate.driverFrame and libAnimate.driverFrame:IsShown() then
				local driverUpdate = libAnimate.driverFrame._scripts and libAnimate.driverFrame._scripts["OnUpdate"]
				if driverUpdate then
					local okLib, errLib = pcall(driverUpdate, libAnimate.driverFrame)
					if not okLib then return false, errLib end
				end
			end
			return true
		end

		_G.__now = _G.__now + 2
		local tickOk = tickAll()
		ok(tickOk, "flush previous animations before classicnumbers check")

		ok(libAnimate ~= nil, "LibAnimate is attached on NameplateSCT")
		local _, laMinor = LibStub("LibAnimate")
		ok(laMinor ~= nil and laMinor >= 2, "LibAnimate minor version is >= 2 to upgrade any standalone v1")
		ok(libAnimate and libAnimate:GetAnimationInfo("nsctClassicNumbersNormal") ~= nil,
			"nsctClassicNumbersNormal is registered in LibAnimate")
		ok(libAnimate and libAnimate:GetAnimationInfo("nsctClassicNumbersCrit") ~= nil,
			"nsctClassicNumbersCrit is registered in LibAnimate")
		ok(libAnimate and libAnimate:GetAnimationInfo("nsctClassicRise") ~= nil,
			"nsctClassicRise is registered in LibAnimate")

		NS.db.profile.xOffset = 0
		NS.db.profile.yOffset = 0
		NS.db.profile.xOffsetPersonal = 0
		NS.db.profile.yOffsetPersonal = 0

		-- 1. First normal hit starts centered at (0, 0) and is driven directly by LibAnimate on fontString.
		NS:DisplayText(nil, "111", 20, "classicnumbers", nil, false, "Riptide", "nameplate1", 1, 1, 1)
		local cnHit1 = _G.__lastNumberFontString
		ok(cnHit1 and cnHit1.usesLibAnimate and libAnimate and libAnimate:IsAnimating(cnHit1),
			"classicnumbers drives fontString directly with LibAnimate")
		ok(cnHit1 and cnHit1.classicLaneX == 0 and cnHit1.classicLaneY == 0,
			"classicnumbers first hit starts at center (0, 0)")

		-- 2. Adding a second hit (e.g., special/ability hit) reflows both into one row with SlideAnchor on fontString.
		NS:DisplayText(nil, "222", 20, "classicnumbers", nil, false, "Lightning Bolt", "nameplate1", 1, 1, 1)
		local cnHit2 = _G.__lastNumberFontString
		local hit1State = libAnimate and cnHit1 and libAnimate.activeAnimations[cnHit1]
		ok(hit1State and hit1State.slideStartTime ~= nil,
			"classicnumbers triggers LibAnimate:SlideAnchor directly on fontString when a second hit arrives")
		ok(cnHit1 and cnHit2 and cnHit1.classicLaneX > 0 and cnHit2.classicLaneX == 0
			and math.abs((cnHit1.classicLaneX - cnHit2.classicLaneX) - 19.2) < 0.001
			and cnHit1.textWidth ~= nil and cnHit2.textWidth ~= nil,
			"classicnumbers diamond: newest at center, older at +19.2px, widths captured")

		-- 3. Adding a crit on the same anchor stays in the SAME unified group (no crit/normal overlap).
		NS:DisplayText(nil, "999", 20, "classicnumbers", nil, true, "Lava Burst", "nameplate1", 1, 1, 1)
		local cnCrit1 = _G.__lastNumberFontString
		ok(cnHit1 and cnHit2 and cnCrit1
			and cnHit1.classicLaneX ~= cnHit2.classicLaneX
			and cnHit2.classicLaneX ~= cnCrit1.classicLaneX
			and cnHit1.classicLaneX ~= cnCrit1.classicLaneX,
			"classicnumbers normal hits and crits share one unified non-overlapping row")

		-- 4. Adding a 4th hit pushes the oldest hit onto Row 1 (classicLaneY > 0).
		NS:DisplayText(nil, "444", 20, "classicnumbers", nil, false, "Earth Shock", "nameplate1", 1, 1, 1)
		local cnHit4 = _G.__lastNumberFontString
		ok(cnHit1 and cnHit1.classicLaneY > 0 and cnHit4 and cnHit4.classicLaneY == 0,
			"classicnumbers 4th hit pushes oldest onto row 1 while newest stays on row 0")

		-- 5. Tick animations and verify LibAnimate positions fontString._point directly with positive alpha.
		_G.__now = _G.__now + 0.05
		local cnTicked, cnErr = tickAll()
		ok(cnTicked, "classicnumbers ticks with LibAnimate without error", cnErr)
		ok(cnHit1 and cnHit1._point and (cnHit1._alpha or 0) > 0,
			"classicnumbers renders directly on fontString with positive alpha on frame 1")
		ok(cnHit2 and cnHit2._point and (cnHit2._point[2] or 0) < 0
			and cnHit1 and cnHit1._point and (cnHit1._point[3] or 0) > 0,
			"classicnumbers slides existing hits smoothly across ticks via LibAnimate")

		-- 6. Expiring an earlier hit and spawning a new hit does not collide with active hits.
		_G.__now = _G.__now + 0.6
		NS:DisplayText(nil, "555", 20, "classicnumbers", nil, false, "Frost Shock", "nameplate1", 1, 1, 1)
		local cnHit5 = _G.__lastNumberFontString
		ok(cnHit5 and cnHit4 and cnHit5.classicLaneX ~= cnHit4.classicLaneX,
			"classicnumbers new hit after partial lifetime never collides with active hit")

		-- 7. Flush and verify recycling stops LibAnimate on fontString.
		_G.__now = _G.__now + 2
		tickAll()
		ok(cnHit1 and libAnimate and not libAnimate:IsAnimating(cnHit1),
			"recycling stops LibAnimate on fontString")

		-- 8. Classic preset: rapid hits on the same anchor push older hits upward via LibAnimate:SlideAnchor.
		NS:DisplayText(nil, "101", 20, "classic", nil, false, "Riptide", "nameplate1", 1, 1, 1)
		local cl1 = _G.__lastNumberFontString
		NS:DisplayText(nil, "202", 20, "classic", nil, false, "Lightning Bolt", "nameplate1", 1, 1, 1)
		local cl2 = _G.__lastNumberFontString
		ok(cl1 and cl2 and cl1.usesLibAnimate and cl2.usesLibAnimate,
			"classic preset uses LibAnimate directly on fontString")
		ok(cl1 and cl1.classicLaneY > 0 and cl2 and cl2.classicLaneY == 0,
			"classic preset pushes older hit upward so rapid hits never overlap")
		local cl1State = libAnimate and cl1 and libAnimate.activeAnimations[cl1]
		ok(cl1State and cl1State.slideStartTime ~= nil,
			"classic preset uses LibAnimate:SlideAnchor directly on fontString to push older hit")
		_G.__now = _G.__now + 0.1
		local clTicked, clErr = tickAll()
		ok(clTicked, "classic preset ticks with LibAnimate without error", clErr)
		ok(cl1 and cl1._point and (cl1._point[3] or 0) > 0 and (cl1._alpha or 0) > 0,
			"classic preset renders directly on fontString with positive Y and alpha")

		-- 9. verticalUp, verticalDown, and rainfall use LibAnimate directly on fontString.
		for _, laStyle in ipairs({ "verticalUp", "verticalDown", "rainfall" }) do
			NS:DisplayText(nil, "303", 20, laStyle, nil, false, "Riptide", "nameplate1", 1, 1, 1)
			local laFs = _G.__lastNumberFontString
			ok(laFs and laFs.usesLibAnimate and libAnimate and libAnimate:IsAnimating(laFs),
				laStyle .. " drives fontString directly with LibAnimate")
			_G.__now = _G.__now + 0.05
			local laTicked, laErr = tickAll()
			ok(laTicked, laStyle .. " ticks with LibAnimate without error", laErr)
			ok(laFs and laFs._point and (laFs._alpha or 0) > 0,
				laStyle .. " renders directly onto fontString._point with positive alpha")
		end

		-- 9b. Regression: LibAnimate never calls GetPoint() on fontString anchored to restricted nameplates.
		do
			_G.__now = _G.__now + 2
			tickAll()
			NS:DisplayText(nil, "777", 20, "classic", nil, false, "Riptide", "nameplate1", 1, 1, 1)
			local restrictedFs = _G.__lastNumberFontString
			if restrictedFs then
				local origGetPoint = restrictedFs.GetPoint
				restrictedFs.GetPoint = function()
					error("Action[FrameMeasurement] failed because[Can't measure restricted regions]")
				end
				_G.__now = _G.__now + 2
				tickAll()
				local okRestricted, errRestricted = pcall(function()
					NS:DisplayText(nil, "888", 20, "classic", nil, false, "Riptide", "nameplate1", 1, 1, 1)
					_G.__now = _G.__now + 0.05
					tickAll()
				end)
				ok(okRestricted, "LibAnimate skips GetPoint() when fontString is anchored to a restricted nameplate",
					errRestricted)
				restrictedFs.GetPoint = origGetPoint
			end
		end

		-- 10. UI polish animations are registered and trigger on dashboard, pages, status, and menus.
		for _, uiAnim in ipairs({ "nsctUiWindowIn", "nsctUiPageIn", "nsctUiCardIn", "nsctUiStatusSlide", "nsctUiMenuIn" }) do
			ok(libAnimate and libAnimate:GetAnimationInfo(uiAnim) ~= nil,
				uiAnim .. " is registered in LibAnimate")
		end
		local dashFrame = _G.NameplateSCTSettingsFrame
		if dashFrame then
			dashFrame:Hide()
			local savedFit = dashFrame.fitScale
			NS:OpenDashboard()
			ok(libAnimate and libAnimate:IsAnimating(dashFrame),
				"opening the dashboard animates NameplateSCTSettingsFrame via LibAnimate")
			eq(dashFrame.fitScale, savedFit, "dashboard entrance preserves fitScale")
			dashFrame:SelectPage("animations")
			local animPage = dashFrame.pages and dashFrame.pages["animations"]
			ok(animPage and libAnimate and libAnimate:IsAnimating(animPage),
				"switching pages animates the new page viewport")
			NS:SetStatus("Saved.", "good")
			ok(dashFrame.statusFrame and libAnimate and libAnimate:IsAnimating(dashFrame.statusFrame),
				"SetStatus animates the footer statusFrame")
			local selectAnchor = CreateFrame("Button", nil, dashFrame)
			selectAnchor:SetSize(180, 28)
			selectAnchor:SetPoint("TOPLEFT", dashFrame, "TOPLEFT", 10, -10)
			NS.W.OpenSelect(selectAnchor, { { value = "a", text = "A" } }, "a", function() end)
			ok(_G.NameplateSCTSelectMenu and libAnimate and libAnimate:IsAnimating(_G.NameplateSCTSelectMenu),
				"opening a select menu animates NameplateSCTSelectMenu")
			dashFrame:Hide()
			if dashFrame._scripts and dashFrame._scripts["OnHide"] then
				dashFrame._scripts["OnHide"](dashFrame)
			end
			ok(libAnimate and not libAnimate:IsAnimating(dashFrame),
				"hiding the dashboard stops LibAnimate on the window")
		end
	end)()
end

--------------------------------------------------------------------------------
-- On-hit procs: Windfury extra attacks, paladin seal damage and weapon enchant procs are
-- spell hits with no cast behind them. They only exist because your swing landed, so strict
-- mode admits them inside that swing's window and nowhere else.
--------------------------------------------------------------------------------

NS.db.profile.displayMode = "nameplates"
NS.db.profile.attributionMode = "strict"
NS:ClearAttribution()
_G.__playerAttackSpeed = 2.0
_G.__unitIsTarget = "nameplate1"
plateFrames.target = plateFrames["nameplate1"]
-- A second unit token that resolves to the same plate: that is what the client's per-alias
-- repeat of one hit looks like from here.
plateFrames["nameplate9"] = plateFrames["nameplate1"]
FireEvent("PLAYER_ENTER_COMBAT")
NS.diagnostics.drawn = 0

_G.__now = 3000.0
FireEvent("PLAYER_SWING", 2.0, 0)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 1, "the white swing draws before its procs")

-- One Windfury proc is two extra attacks, and each hit arrives once per alias of the unit, so
-- the second extra attack must draw while both alias repeats must not.
_G.__now = 3000.02
createdFontStrings = {}
local procOK, procErr = pcall(FireEvent, "UNIT_COMBAT", "nameplate1", "SPELL", "", 220, SCHOOL_MASK_NATURE)
ok(procOK, "a Windfury-style proc does not raise", procErr)
eq(NS.diagnostics.drawn, 2, "the first extra attack of a Windfury proc draws")
local procFS = _G.__lastNumberFontString
ok(procFS and procFS._textColor and procFS._textColor[3] < 0.01,
	"a proc draws as an ability (yellow), not as a white swing")

local duplicatesBefore = NS.diagnostics.duplicates
_G.__now = 3000.025
FireEvent("UNIT_COMBAT", "nameplate9", "SPELL", "", 220, SCHOOL_MASK_NATURE)
eq(NS.diagnostics.drawn, 2, "the alias repeat of that hit draws nothing")
eq(NS.diagnostics.duplicates, duplicatesBefore + 1, "the alias repeat is counted as a duplicate")

_G.__now = 3000.06
createdFontStrings = {}
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 215, SCHOOL_MASK_NATURE)
eq(NS.diagnostics.drawn, 3, "the second extra attack of the same proc draws")
_G.__now = 3000.065
FireEvent("UNIT_COMBAT", "nameplate9", "SPELL", "", 215, SCHOOL_MASK_NATURE)
eq(NS.diagnostics.drawn, 3, "the alias repeat of the second extra attack draws nothing")

-- A fresh swing, then three procs from the same token: the cap allows three per swing.
_G.__now = 3010.0
FireEvent("PLAYER_SWING", 2.0, 0)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 4, "the next white swing draws on the beat")
_G.__now = 3010.02
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 90, SCHOOL_MASK_HOLY)
eq(NS.diagnostics.drawn, 5, "a seal proc on the same swing draws")
_G.__now = 3010.04
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 88, SCHOOL_MASK_HOLY)
eq(NS.diagnostics.drawn, 6, "a second proc of the same swing draws")
-- A proc counts only where your auto attack lands.
plateFrames["nameplate2"] = plateFrames["nameplate2"] or CreateFrame("Frame", "Plate2")
_G.__now = 3010.06
FireEvent("UNIT_COMBAT", "nameplate2", "SPELL", "", 84, SCHOOL_MASK_HOLY)
eq(NS.diagnostics.drawn, 6, "a proc on an off-target plate is not yours")

-- The budget is exactly a Windfury proc's two extra attacks, so a third hit in the window can
-- only be a stranger's.
_G.__now = 3010.07
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 84, SCHOOL_MASK_HOLY)
eq(NS.diagnostics.drawn, 6, "the per-swing proc cap stops a third number")

-- The window itself is 0.10 s. On a fresh swing with no procs admitted yet, a hit at 0.25 s is
-- refused on the window alone — not on the cap.
_G.__now = 3020.0
FireEvent("PLAYER_SWING", 2.0, 0)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 7, "the window-test swing draws its white hit")
_G.__now = 3020.05
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 84, SCHOOL_MASK_HOLY)
eq(NS.diagnostics.drawn, 8, "a proc 0.05 s after the swing is admitted")
_G.__now = 3020.25
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 84, SCHOOL_MASK_HOLY)
eq(NS.diagnostics.drawn, 8, "a proc 0.25 s after the swing is outside the window")

-- The strict promise is unchanged: a spell hit with no swing behind it is somebody else's.
_G.__now = 3030.0
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 400, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 8, "a spell hit with no swing behind it stays refused")
eq(NS.diagnostics.lastDrop, "not your damage", "the refusal is recorded")

-- With no auto attack running there is no proc window at all.
FireEvent("PLAYER_LEAVE_COMBAT")
NS:ClearAttribution()
_G.__now = 3035.0
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 400, SCHOOL_MASK_FIRE)
eq(NS.diagnostics.drawn, 8, "with no auto attack there is no proc window")

-- A swing the client never reported (the attack-speed beat inferred it) authorises its white hit
-- but never a proc: only the swing timer says the swing was yours.
NS:ClearAttribution()
FireEvent("PLAYER_ENTER_COMBAT")
_G.__now = 3040.0
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 8, "a white hit with no pending swing stamp is refused once the client reports swings")
local procsBefore = NS.diagnostics.procs
_G.__now = 3040.02
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 120, SCHOOL_MASK_NATURE)
eq(NS.diagnostics.drawn, 8, "a proc is not admitted without the client's own swing stamp")
eq(NS.diagnostics.procs, procsBefore, "no proc was counted")

-- The white-swing window covers server-confirmation lag (PLAYER_SWING at swing start, WOUND one
-- round trip later): a hit 0.25 s after the stamp is still that swing's. Stranger protection
-- rests on one-number-per-stamp consumption and the plate pin, not on a tight forward window.
NS:ClearAttribution()
FireEvent("PLAYER_ENTER_COMBAT")
_G.__now = 3050.0
FireEvent("PLAYER_SWING", 2.0, 0)
_G.__now = 3050.05
_G.__drawnBeforeSwingWindow = NS.diagnostics.drawn
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, _G.__drawnBeforeSwingWindow + 1, "a hit 0.05 s after your swing stamp is yours")
_G.__now = 3050.50
FireEvent("PLAYER_SWING", 2.0, 0)
_G.__now = 3050.75
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, _G.__drawnBeforeSwingWindow + 2, "a hit 0.25 s after your swing stamp draws (confirmation lag inside PLAYER)")

-- WOUND is the client's one damage string for every kind of white hit (CombatFeedback's
-- vocabulary), so the action cannot split melee from ranged: the pending stamp does. A WOUND
-- draws on whichever stamp is pending — Ranged (2) for auto shot and wand, MainHand (0) /
-- OffHand (1) for melee — one number per stamp. The legacy RANGE string, which the client
-- never sends, keeps its kind discipline for any stamp it is paired with.
NS:ClearAttribution()
FireEvent("PLAYER_ENTER_COMBAT")
_G.__now = 3060.0
FireEvent("PLAYER_SWING", 2.0, 2) -- Ranged
_G.__now = 3060.03
_G.__drawnBeforeKind = NS.diagnostics.drawn
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 210, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, _G.__drawnBeforeKind + 1, "a Ranged stamp authorises the WOUND auto shot")
_G.__now = 3060.06
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 205, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, _G.__drawnBeforeKind + 1, "one Ranged stamp authorises one shot")

_G.__now = 3061.0
FireEvent("PLAYER_SWING", 2.0, 0) -- MainHand
_G.__now = 3061.03
FireEvent("UNIT_COMBAT", "nameplate1", "RANGE", "", 210, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, _G.__drawnBeforeKind + 1, "a melee stamp does not authorise a ranged shot")
_G.__now = 3061.09
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, _G.__drawnBeforeKind + 2, "the melee stamp still authorises the melee hit")

-- Reverse order at real latency: the ranged WOUND lands ~87 ms before its PLAYER_SWING stamp
-- and is confirmed by replay, drawn as the auto shot (autoSpellId path through stamp kind 2).
NS:ClearAttribution()
FireEvent("PLAYER_ENTER_COMBAT")
_G.__now = 3080.0
_G.__drawnBeforeReverse = NS.diagnostics.drawn
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 190, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, _G.__drawnBeforeReverse, "a ranged WOUND before its stamp waits for confirmation")
_G.__now = 3080.087
FireEvent("PLAYER_SWING", 2.0, 2) -- Ranged, 87 ms later
eq(NS.diagnostics.drawn, _G.__drawnBeforeReverse + 1, "the queued ranged WOUND draws when its stamp confirms it")

-- A stamp-admitted melee WOUND answers to the melee switch after attribution: the
-- pre-attribution gate cannot know a WOUND is melee until the stamp says so. Placed here,
-- after the beat-fallback sections, because firing PLAYER_SWING sticks seenSwing for the
-- rest of the session by design.
NS:ClearAttribution()
FireEvent("PLAYER_ENTER_COMBAT")
_G.__now = 3090.0
FireEvent("PLAYER_SWING", 2.0, 0)
NS.diagnostics.drawn = 0
NS.db.profile.showMeleeDamage = false
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 100, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 0, "a stamp-admitted melee WOUND is off when showMeleeDamage is off")
eq(NS.diagnostics.lastDrop, "that kind of damage is off", "the melee WOUND drop names the category")
NS.db.profile.showMeleeDamage = true
NS:ClearAttribution()
_G.__now = 3091.0
NS.diagnostics.drawn = 0
FireEvent("PLAYER_SWING", 2.0, 0)
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 100, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 1, "the stamp-admitted melee WOUND draws again when showMeleeDamage is on")

-- The latency probe narrows both swing windows in game and restores them, so the experiment can be
-- run from the dashboard without a code change.
NS:ClearAttribution()
FireEvent("PLAYER_ENTER_COMBAT")
_G.__now = 3070.0
NS:SetSwingProbe("tight")
_G.__probeDrawn = NS.diagnostics.drawn
FireEvent("PLAYER_SWING", 2.0, 0)
_G.__now = 3070.08
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, _G.__probeDrawn, "the tight probe refuses a hit 0.08 s after the stamp")
NS:SetSwingProbe("normal")
_G.__now = 3071.0
FireEvent("PLAYER_SWING", 2.0, 0)
_G.__now = 3071.08
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, _G.__probeDrawn + 1, "restoring the shipping window draws that hit again")

-- Regression: white swings on Forever must still draw when CanCompareUnitTokens refuses
-- UnitIsUnit (plate == getNamePlateForUnit("target") fallback), when PLAYER_SWING arrives
-- without a prior PLAYER_ENTER_COMBAT, and at 0.15 s latency inside SWING_WINDOW.PLAYER.
; (function()
	NS:ClearAttribution()
	FireEvent("PLAYER_LEAVE_COMBAT")
	local savedCanCompare = C_Secrets.CanCompareUnitTokens
	C_Secrets.CanCompareUnitTokens = function() return false end
	_G.__now = 3075.0
	local beforeRefused = NS.diagnostics.drawn
	FireEvent("PLAYER_SWING", 2.0, 0)
	_G.__now = 3075.04
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 140, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeRefused + 1,
		"white melee hit draws on PLAYER_SWING even when CanCompareUnitTokens refuses comparison and before PLAYER_ENTER_COMBAT")
	C_Secrets.CanCompareUnitTokens = savedCanCompare

	_G.__now = 3076.0
	local beforeLat = NS.diagnostics.drawn
	FireEvent("PLAYER_SWING", 2.0, 0)
	_G.__now = 3076.15
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 145, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeLat + 1,
		"white melee hit 0.15 s after PLAYER_SWING draws under normal latency")
	_G.__now = 3077.0
	FireEvent("PLAYER_SWING", 2.0, 0)
	_G.__now = 3077.25
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 145, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeLat + 2,
		"own hit 0.25 s after PLAYER_SWING draws (server-confirmation lag inside PLAYER)")

	-- Group/raid hardening: another melee player's GLANCING blow must NOT bypass PLAYER_SWING.
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3078.0
	local beforeGlance = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "GLANCING", 95, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeGlance,
		"another player's GLANCING blow without your PLAYER_SWING is refused")
	FireEvent("PLAYER_SWING", 2.0, 0)
	_G.__now = 3078.03
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "GLANCING", 95, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeGlance + 1,
		"your own GLANCING blow with a pending PLAYER_SWING draws")

	-- Dual-wield: MainHand (0) + OffHand (1) stamps never overwrite each other; a 3rd stranger hit is refused.
	_G.__now = 3078.5
	local beforeDW = NS.diagnostics.drawn
	FireEvent("PLAYER_SWING", 2.4, 0) -- MainHand
	_G.__now = 3078.52
	FireEvent("PLAYER_SWING", 1.8, 1) -- OffHand
	_G.__now = 3078.54
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 210, SCHOOL_MASK_PHYSICAL)
	_G.__now = 3078.56
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 105, SCHOOL_MASK_PHYSICAL)
	_G.__now = 3078.58
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 199, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeDW + 2,
		"dual-wield MainHand + OffHand stamps draw both white hits and refuse a 3rd party hit")

	-- Target swap in a group: a swing stamped on nameplate1 cannot be stolen by a stranger hitting nameplate2.
	_G.__now = 3079.0
	local beforeSwap = NS.diagnostics.drawn
	_G.__unitIsTarget = "nameplate1"
	plateFrames.target = plateFrames["nameplate1"]
	FireEvent("PLAYER_SWING", 2.0, 0)
	_G.__unitIsTarget = "nameplate2"
	plateFrames.target = plateFrames["nameplate2"]
	_G.__now = 3079.04
	FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 180, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeSwap,
		"a PLAYER_SWING stamped on nameplate1 cannot be claimed by a group member hitting nameplate2")
	_G.__unitIsTarget = "nameplate1"
	plateFrames.target = plateFrames["nameplate1"]

	-- Heroic Strike consumes only the MainHand stamp; a simultaneous OffHand white hit still draws.
	_G.__now = 3079.5
	local beforeHS = NS.diagnostics.drawn
	FireEvent("PLAYER_SWING", 2.4, 0)
	FireEvent("PLAYER_SWING", 1.8, 1)
	FireCastEvent("UNIT_SPELLCAST_SENT", "player", "Mob", "hs-dw-1", 78)
	FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "hs-dw-1", 78)
	_G.__now = 3079.52
	FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 320, SCHOOL_MASK_PHYSICAL) -- Heroic Strike
	_G.__now = 3079.54
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 115, SCHOOL_MASK_PHYSICAL) -- OffHand white hit
	_G.__now = 3079.56
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 220, SCHOOL_MASK_PHYSICAL) -- stranger hit
	eq(NS.diagnostics.drawn, beforeHS + 2,
		"Heroic Strike consumes MainHand only, letting OffHand white hit draw while refusing a 3rd stranger hit")

	-- Reverse-order delivery: UNIT_COMBAT arriving just before PLAYER_SWING still draws once
	-- PLAYER_SWING confirms within REVERSE; a hit with no PLAYER_SWING ever following never draws.
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3079.70
	local beforeRev = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 165, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeRev,
		"unconfirmed white hit does not draw before PLAYER_SWING arrives")
	_G.__now = 3079.72
	FireEvent("PLAYER_SWING", 2.0, 0)
	eq(NS.diagnostics.drawn, beforeRev + 1,
		"reverse-ordered UNIT_COMBAT draws immediately when PLAYER_SWING arrives 0.02 s later")
	_G.__now = 3079.80
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 165, SCHOOL_MASK_PHYSICAL)
	_G.__now = 3079.95
	FireEvent("PLAYER_SWING", 2.0, 0)
	eq(NS.diagnostics.drawn, beforeRev + 2,
		"reverse-ordered hit 0.15 s before PLAYER_SWING is confirmed inside REVERSE")

	-- A cross-school hit queued behind a Whirlwind cast must NOT be confirmed by the
	-- stamp replay: Priority 3 refused it on school, and Priority 4 must not then
	-- admit it as a white swing when PLAYER_SWING replays it through UNIT_COMBAT.
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3079.97
	FireCastEvent("UNIT_SPELLCAST_SENT", "player", nil, "cast-ww-replay", 1680)
	FireCastEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-ww-replay", 1680)
	local beforeReplay = NS.diagnostics.drawn
	_G.__now = 3079.98
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 400, SCHOOL_MASK_FIRE)
	_G.__now = 3080.0
	FireEvent("PLAYER_SWING", 2.0, 0)
	eq(NS.diagnostics.drawn, beforeReplay,
		"a cross-school hit queued behind an AoE cast is not confirmed by the stamp replay")
	_G.__now = 3080.02
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 400, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeReplay + 1,
		"the matching-school hit after the replay still draws")
end)()

-- The pet interval follows the pet's own attack speed where the client reports it, so a slow pet
-- cannot be flooded with somebody else's hits on its target.
NS:ClearAttribution()
_G.__hasPet = true
_G.__unitIsPetTarget = "nameplate2"
_G.__petAttackSpeed = 2.0
_G.__now = 3080.0
NS.diagnostics.drawn = 0
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 110, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 1, "the first pet hit anchors the pet interval")
_G.__now = 3081.2
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 110, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 1, "a hit inside the pet's own attack period is refused")
_G.__now = 3081.9
FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 110, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 2, "the pet's next swing after its period draws")
_G.__petAttackSpeed = nil
_G.__hasPet = nil
_G.__unitIsPetTarget = nil
NS:ClearAttribution()

-- A direct heal lands with its cast, so strict matches it inside 0.8 s; the HoT tail admits about
-- one number per HoT tick instead of drawing every heal a shared recipient takes for 12 s.
_G.__friendlyUnits = { nameplate1 = true }
_G.__now = 3090.0
_G.__unitIsTarget = "nameplate1"
plateFrames.target = plateFrames["nameplate1"]
NS.diagnostics.drawn = 0
castAt("nameplate1", 774) -- Rejuvenation
_G.__now = 3090.10
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 300, 0)
eq(NS.diagnostics.drawn, 1, "the direct heal draws on its own cast")
_G.__now = 3090.30
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 90, 0)
eq(NS.diagnostics.drawn, 2, "the HoT's first tick draws from the tail")
_G.__now = 3090.60
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 90, 0)
eq(NS.diagnostics.drawn, 2, "another heal inside the HoT tick interval is refused")
_G.__now = 3092.40
FireEvent("UNIT_COMBAT", "nameplate1", "HEAL", "", 90, 0)
eq(NS.diagnostics.drawn, 3, "the next HoT tick after the interval draws")
_G.__friendlyUnits = nil
_G.__unitIsTarget = nil
plateFrames.target = nil
NS:ClearAttribution()

--------------------------------------------------------------------------------
-- A weapon ability rides your next swing and consumes it. The ability's number is the spell hit;
-- the client's separate report of that swing is the converted swing and must draw nothing.
--------------------------------------------------------------------------------

NS.db.profile.attributionMode = "strict"
NS:ClearAttribution()
-- clearAttributionState() resets the auto-attack flags with the cast windows, so re-enter.
FireEvent("PLAYER_ENTER_COMBAT")
_G.__unitIsTarget = "nameplate1"
plateFrames.target = plateFrames["nameplate1"]
NS.diagnostics.drawn = 0
_G.__now = 3100.0
castAt("nameplate1", 2973) -- Raptor Strike
_G.__now = 3100.4
createdFontStrings = {}
FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", 180, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 1, "the Raptor Strike hit draws as the spell")
local raptorFS = _G.__lastNumberFontString
ok(raptorFS and raptorFS._textColor and raptorFS._textColor[3] < 0.01,
	"the Raptor Strike number takes the ability colour, not the white swing colour")

_G.__now = 3100.41
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 5, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 1, "the converted swing draws no number")
eq(NS.diagnostics.lastDrop, "swing converted by an ability", "the converted swing is recorded as such")

-- Forever order: the converted swing arrives as WOUND first. It must not spend the
-- ability's charge (that drew a secret 0 in game) nor the MainHand stamp; the SPELL
-- hit that follows still draws as the real ability, and the next white swing draws.
do
	local nsBase
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__unitIsTarget = "nameplate1"
	plateFrames.target = plateFrames["nameplate1"]
	nsBase = NS.diagnostics.drawn
	_G.__now = 3101.0
	castAt("nameplate1", 78) -- Heroic Strike
	FireEvent("PLAYER_SWING", 2.4, 0)
	_G.__now = 3101.04
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", SECRET, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, nsBase, "the converted swing arriving first draws no number (no secret zero)")
	eq(NS.diagnostics.lastDrop, "swing converted by an ability", "the early converted swing is recorded as such")
	_G.__now = 3101.08
	FireEvent("UNIT_COMBAT", "nameplate1", "SPELL", "", SECRET, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, nsBase + 1, "the Heroic Strike SPELL hit after the converted swing draws the real number")
	_G.__now = 3101.45
	FireEvent("PLAYER_SWING", 2.4, 0)
	_G.__now = 3101.50
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 160, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, nsBase + 2, "the next real white swing draws after the ability landed")
end

-- Once the ability has landed, the next swing is a real white hit again.
_G.__now = 3102.0
FireEvent("PLAYER_SWING", 2.0, 0)
_G.__now = 3102.05
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 160, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 4, "the next white swing draws again after the ability landed (counts include the converted-first block)")

-- A plain offensive cast converts nothing: the white swing stays white.
NS:ClearAttribution()
FireEvent("PLAYER_ENTER_COMBAT")
castAt("nameplate1", 133)
_G.__now = 3110.2
FireEvent("PLAYER_SWING", 2.0, 0)
_G.__now = 3110.25
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 170, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, 5, "a plain cast leaves your white swing alone")

--------------------------------------------------------------------------------
-- A zero amount is never damage: the client reports the swing an ability converted with no number
-- of its own, and Blizzard's own floating text drops those too.
--------------------------------------------------------------------------------

NS:ClearAttribution()
FireEvent("PLAYER_ENTER_COMBAT")
local drawnBeforeZero = NS.diagnostics.drawn
_G.__now = 3200.0
FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 0, SCHOOL_MASK_PHYSICAL)
eq(NS.diagnostics.drawn, drawnBeforeZero, "a zero-amount unit-combat hit does not draw")
eq(NS.diagnostics.lastDrop, "zero damage", "the zero is recorded as such")

NS:DamageEvent("Creature-0-1-2-3-4", "Raptor Strike", 0, 0, SCHOOL_MASK_PHYSICAL, false, 2973, 0, "showSpellDamage")
eq(NS.diagnostics.drawn, drawnBeforeZero, "a zero-amount combat-log hit does not draw")

-- A fully absorbed hit keeps its whole value in `absorbed`, so it is information, not a zero.
local realUnitGUIDZero = UnitGUID
UnitGUID = function(unit)
	if unit == "nameplate1" then return "Creature-0-1-2-3-4" end
	return realUnitGUIDZero(unit)
end
NS:NAME_PLATE_UNIT_ADDED("NAME_PLATE_UNIT_ADDED", "nameplate1")
UnitGUID = realUnitGUIDZero
_G.__now = 3201.0
NS:DamageEvent("Creature-0-1-2-3-4", "Fireball", 0, 0, SCHOOL_MASK_FIRE, false, 133, 250, "showSpellDamage")
eq(NS.diagnostics.drawn, drawnBeforeZero + 1, "a fully absorbed hit still draws its absorbed value")

FireEvent("PLAYER_LEAVE_COMBAT")
NS:ClearAttribution()
_G.__unitIsTarget = nil
plateFrames.target = nil
plateFrames["nameplate2"] = nil
plateFrames["nameplate9"] = nil
_G.__playerAttackSpeed = nil
NS.db.profile.attributionMode = "strict"

--------------------------------------------------------------------------------
-- t6 discriminating reproduction for the Forever melee-white block (t3 ranked
-- hypotheses H1-H6), flipped by t7. Each case pins its rule by drawn-delta plus
-- NS.diagnostics.lastDrop, paired with a control: H1/H2 own hits now draw under
-- the widened PLAYER (0.35s) / REVERSE (0.25s) windows and the FIFO pendingHits
-- queue; H3 wrong-plate and H4 consumed-stamp controls stay refused; the waiting
-- path now surfaces its verbatim "waiting for player swing" reason. Amounts are
-- SECRET on Forever (t2), so cases below use SECRET where a live WOUND would;
-- plain numbers are used only where the drawn text is asserted.
--------------------------------------------------------------------------------

; (function()
	local function drops(reason)
		return NS.diagnostics.dropped[reason] or 0
	end

	NS.db.profile.attributionMode = "strict"
	NS.db.profile.displayMode = "nameplates"
	NS.db.profile.displayOffTargetText = true
	NS.db.profile.showMisses = true
	NS:SetSwingProbe("normal")
	_G.__groupUnits = nil
	_G.__raidUnits = nil
	_G.__hasPet = nil
	_G.__unitIsPetTarget = nil
	_G.__playerHarmfulAuras = nil
	_G.__friendlyUnits = nil
	_G.__hostileUnits = nil
	_G.__unattackableUnits = nil
	_G.__unitThreat = nil
	_G.__playerAttackSpeed = 2.0
	plateFrames["nameplate2"] = plateFrames["nameplate2"] or CreateFrame("Frame", "Plate2T6")
	_G.__unitIsTarget = "nameplate1"
	plateFrames.target = plateFrames["nameplate1"]

	-- H6 settler (registration + handler): PLAYER_SWING must reach its handler and
	-- count a swing. In game the same question is d.swings == 0 with d.events > 0.
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3300.0
	local swingsBefore = NS.diagnostics.swings
	local swingDispatched = FireEvent("PLAYER_SWING", 2.0, 0)
	ok(swingDispatched == true, "H6: PLAYER_SWING is registered and reaches its handler")
	eq(NS.diagnostics.swings, swingsBefore + 1, "H6: a dispatched PLAYER_SWING increments diagnostics.swings")

	-- H1 prime (forward lag): PLAYER_SWING fires at swing start, the server-
	-- confirmed WOUND lands +0.25s later. t7 widened SWING_WINDOW.PLAYER (0.18s ->
	-- 0.35s) to cover confirmation lag, so the own-shaped hit now draws on the stamp.
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3301.0
	FireEvent("PLAYER_SWING", 2.0, 0)
	_G.__now = 3301.25
	local beforeH1 = NS.diagnostics.drawn
	local genericBeforeH1 = drops("not your damage")
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", SECRET, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeH1 + 1,
		"H1 fixed: own WOUND at +0.25s forward lag draws inside the widened PLAYER window")
	eq(drops("not your damage"), genericBeforeH1, "H1 fixed: the generic drop counter no longer climbs for this hit")

	-- H1 vs isMiss split (captain addition): a miss at the SAME +0.25s lag takes
	-- the same stamp gate (converted check skipped for isMiss :4018 is not the
	-- blocker), while a miss at fresh lag draws -- lag, not outcome type, blocks.
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3302.0
	FireEvent("PLAYER_SWING", 2.0, 0)
	_G.__now = 3302.04
	local beforeMissFresh = NS.diagnostics.drawn
	local missesBefore = NS.diagnostics.misses
	FireEvent("UNIT_COMBAT", "nameplate1", "MISS", "", 0, 0)
	eq(NS.diagnostics.drawn, beforeMissFresh + 1, "H1 control: a MISS at fresh +0.04s lag draws on the same stamp")
	eq(NS.diagnostics.misses, missesBefore + 1, "H1 control: the fresh-lag miss is counted as a miss")
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3303.0
	FireEvent("PLAYER_SWING", 2.0, 0)
	_G.__now = 3303.25
	local beforeMissLate = NS.diagnostics.drawn
	local missesBeforeLate = NS.diagnostics.misses
	FireEvent("UNIT_COMBAT", "nameplate1", "MISS", "", 0, 0)
	eq(NS.diagnostics.drawn, beforeMissLate + 1,
		"H1 fixed: a MISS at +0.25s lag draws like the WOUND (lag was the blocker, not outcome type)")
	eq(NS.diagnostics.misses, missesBeforeLate + 1, "H1 fixed: the late miss is counted as a miss")

	-- H1/H6 amplifier: seenSwing is sticky-true (:3558) and ClearAttribution does
	-- not reset it, so the attack-speed beat fallback (:4059+) stays unreachable
	-- for the whole session once any PLAYER_SWING has fired. t7 kept the stickiness
	-- (the fix bets on H1/H2 windows, not on re-enabling the beat inference); the
	-- refusal now carries the distinct waiting reason.
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3304.0
	local beforeSticky = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", SECRET, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeSticky,
		"H6 amplifier: after ClearAttribution a beat-anchored WOUND with no stamp is still refused (seenSwing sticky)")
	eq(NS.diagnostics.lastDrop, "waiting for player swing", "H6 amplifier: the sticky seenSwing refusal carries the distinct waiting reason")

	-- H2 co-prime (reverse lag): WOUND arrives BEFORE its PLAYER_SWING by +0.15s.
	-- t7 widened SWING_WINDOW.REVERSE (0.08s -> 0.25s), so the queued hit is now
	-- confirmed and replayed when the stamp lands.
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3305.0
	local beforeRev = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", SECRET, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeRev, "H2 repro: a reverse-ordered WOUND does not draw before its stamp")
	_G.__now = 3305.15
	FireEvent("PLAYER_SWING", 2.0, 0)
	eq(NS.diagnostics.drawn, beforeRev + 1,
		"H2 fixed: PLAYER_SWING +0.15s after the WOUND confirms and replays the queued hit inside REVERSE")

	-- H2 queue (formerly single-slot pendingHit overwrite): two waiting hits land
	-- before one stamp. t7 queues them FIFO: the stamp confirms the OLDEST hit and
	-- the second stays queued (not silently overwritten) until its own swing or
	-- expiry past REVERSE. One stamp still authorises exactly one number.
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3306.0
	local beforeOverwrite = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 111, SCHOOL_MASK_PHYSICAL)
	_G.__now = 3306.02
	FireEvent("UNIT_COMBAT", "target", "WOUND", "", 222, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeOverwrite, "H2 repro: neither pre-stamp WOUND draws before PLAYER_SWING")
	createdFontStrings = {}
	_G.__now = 3306.04
	FireEvent("PLAYER_SWING", 2.0, 0)
	eq(NS.diagnostics.drawn, beforeOverwrite + 1, "H2 fixed: replay after the stamp draws exactly one of the two waiting hits")
	local replayFS = _G.__lastNumberFontString
	eq(replayFS and replayFS._text, "111",
		"H2 fixed: the replayed hit is the OLDEST waiting hit (111 queued FIFO, not overwritten by 222)")
	_G.__now = 3308.04
	FireEvent("PLAYER_SWING", 2.0, 0)
	eq(NS.diagnostics.drawn, beforeOverwrite + 1,
		"H2 fixed: the queued second hit expires past REVERSE at the next swing instead of drawing late")

	-- H3 plate pin (control, must stay refused post-fix): a stamp pinned to
	-- nameplate1 cannot be claimed by a hit on nameplate2 (:3554-3556 vs :4005),
	-- and the mismatched hit does not consume it -- the matching plate draws after.
	plateFrames.target = plateFrames["nameplate1"]
	_G.__unitIsTarget = "nameplate1"
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3307.0
	FireEvent("PLAYER_SWING", 2.0, 0)
	plateFrames.target = plateFrames["nameplate2"]
	_G.__unitIsTarget = "nameplate2"
	_G.__now = 3307.04
	local beforePin = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", SECRET, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforePin, "H3 control: a fresh-lag hit on the wrong plate cannot claim the stamp")
	eq(NS.diagnostics.lastDrop, "waiting for player swing", "H3 control: the plate-pin refusal carries the distinct waiting reason")
	plateFrames.target = plateFrames["nameplate1"]
	_G.__unitIsTarget = "nameplate1"
	_G.__now = 3307.06
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", SECRET, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforePin + 1, "H3 control: the same stamp still draws for its pinned plate (mismatch did not consume it)")

	-- H4 strand/steal (control): the first WOUND inside the window consumes the
	-- stamp whoever sent it (:4050-4051); a second own-shaped WOUND is refused.
	-- POST-FIX must NOT admit the second hit on the same stamp (one swing, one
	-- number, pin :2608) -- H4 is inherent to a bearer stamp, not a window bug.
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3308.0
	FireEvent("PLAYER_SWING", 2.0, 0)
	_G.__now = 3308.02
	local beforeStrand = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", SECRET, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeStrand + 1, "H4 control: the first hit in the stamp window draws and consumes the stamp")
	_G.__now = 3308.05
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", SECRET, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeStrand + 1, "H4 strand: a second WOUND on the consumed stamp is refused")
	eq(NS.diagnostics.lastDrop, "waiting for player swing", "H4 strand: the stranded hit drops via the distinct waiting reason")

	-- H5 converted overreach: a queued Heroic Strike (age <= NEXT_SWING_PENDING
	-- 3.6s :4029) converts a SWING-action white even before the ability lands.
	-- Unlike H1-H4 this refusal keeps its verbatim reason (:4039). POST-FIX FLIP
	-- only if t7 narrows the pending window; the no-queue control must draw either way.
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__unitIsTarget = "nameplate1"
	plateFrames.target = plateFrames["nameplate1"]
	_G.__now = 3309.0
	castAt("nameplate1", 78) -- Heroic Strike queued, not yet landed
	FireEvent("PLAYER_SWING", 2.0, 0)
	_G.__now = 3309.04
	local beforeConverted = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate1", "SWING", "", 150, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeConverted, "H5 repro: a SWING white is refused while Heroic Strike is queued")
	eq(NS.diagnostics.lastDrop, "swing converted by an ability",
		"H5 repro: the converted refusal keeps its verbatim reason, distinct from the H1 generic waiting path")
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3310.0
	FireEvent("PLAYER_SWING", 2.0, 0)
	_G.__now = 3310.04
	FireEvent("UNIT_COMBAT", "nameplate1", "SWING", "", 150, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeConverted + 1, "H5 control: the same SWING white draws with no next-swing ability queued")

	-- ClassicNumbers diamond cluster: slot 0 at the center, slot 1 on the diamond point
	-- (1,1). Steps are ClassicNumbers' own shape maths (maxWidth*0.75*0.7 scaled by
	-- spacing/0.8, floored by its absolute 24px width / 18px height steps), so the
	-- spacing slider tightens the pile instead of a fixed 68px column. At size 20 the
	-- stub measures "111" at 21px (3 glyphs x 7px) and the height from NSCTFontSize (20),
	-- so widthStep = max(24, max(21,20)*0.75)*0.7*(0.8/0.7) = 19.2 and heightStep =
	-- max(18, 20*0.8)*0.65*(0.8/0.7) = 13.37 (both absolute floors win at size 20); slot 1
	-- sits at (19.2, 13.37) under the 0.8 default scale, and the 4th hit lands on (0,2)
	-- i.e. classicLaneY = 2*13.3714 = 26.74.
	local libAnimate = NS.libAnimate
	local function tickAllT6()
		if finalTick then
			local ticked, tickErr = pcall(finalTick, NS.frame)
			if not ticked then return false, tickErr end
		end
		if libAnimate and libAnimate.driverFrame and libAnimate.driverFrame:IsShown() then
			local driverUpdate = libAnimate.driverFrame._scripts and libAnimate.driverFrame._scripts["OnUpdate"]
			if driverUpdate then
				local okLib, errLib = pcall(driverUpdate, libAnimate.driverFrame)
				if not okLib then return false, errLib end
			end
		end
		return true
	end

	_G.__now = _G.__now + 10
	tickAllT6()
	NS.db.profile.xOffset = 0
	NS.db.profile.yOffset = 0
	NS:DisplayText(nil, "111", 20, "classicnumbers", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local spHit1 = _G.__lastNumberFontString
	NS:DisplayText(nil, "222", 20, "classicnumbers", nil, false, "Lightning Bolt", "nameplate1", 1, 1, 1)
	local spHit2 = _G.__lastNumberFontString
	ok(spHit1 and spHit2 and spHit2.classicLaneX ~= nil and spHit1.classicLaneX ~= nil
		and math.abs(math.abs(spHit2.classicLaneX - spHit1.classicLaneX) - 19.2) < 0.001,
		"spacing pin (diamond): two-hit classicnumbers offset is 19.2px at size 20 under the 0.8 default scale",
		spHit1 and spHit2 and tostring(spHit1.classicLaneX) .. "/" .. tostring(spHit2.classicLaneX))
	NS:DisplayText(nil, "999", 20, "classicnumbers", nil, true, "Lava Burst", "nameplate1", 1, 1, 1)
	local spCrit = _G.__lastNumberFontString
	NS:DisplayText(nil, "444", 20, "classicnumbers", nil, false, "Earth Shock", "nameplate1", 1, 1, 1)
	ok(spHit1 and spCrit and math.abs(spHit1.classicLaneY - 26.7429) < 0.001,
		"spacing pin (diamond): the 4th hit pushes the oldest to diamond height 2*13.37 = 26.74px at size 20",
		spHit1 and tostring(spHit1.classicLaneY))

	-- The scale actually moves widthStep: at 1.0 the same two-hit layout is 24*0.7*1.0/0.7
	-- = 24px, and a missing leaf falls back to the 0.8 default (19.2px).
	_G.__now = _G.__now + 10
	tickAllT6()
	NS.db.profile.animations.classicSpacingScale = 1.0
	NS:DisplayText(nil, "555", 20, "classicnumbers", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local spScale1 = _G.__lastNumberFontString
	NS:DisplayText(nil, "666", 20, "classicnumbers", nil, false, "Lightning Bolt", "nameplate1", 1, 1, 1)
	local spScale2 = _G.__lastNumberFontString
	ok(spScale1 and spScale2 and spScale1.classicLaneX ~= nil and spScale2.classicLaneX ~= nil
		and math.abs(math.abs(spScale2.classicLaneX - spScale1.classicLaneX) - 24) < 0.001,
		"spacing pin: classicSpacingScale 1.0 widens the diamond step to 24px",
		spScale1 and spScale2 and tostring(spScale1.classicLaneX) .. "/" .. tostring(spScale2.classicLaneX))
	_G.__now = _G.__now + 10
	tickAllT6()
	NS.db.profile.animations.classicSpacingScale = nil
	NS:DisplayText(nil, "777", 20, "classicnumbers", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local spNil1 = _G.__lastNumberFontString
	NS:DisplayText(nil, "888", 20, "classicnumbers", nil, false, "Lightning Bolt", "nameplate1", 1, 1, 1)
	local spNil2 = _G.__lastNumberFontString
	ok(spNil1 and spNil2 and spNil1.classicLaneX ~= nil and spNil2.classicLaneX ~= nil
		and math.abs(math.abs(spNil2.classicLaneX - spNil1.classicLaneX) - 19.2) < 0.001,
		"spacing pin: a missing classicSpacingScale leaf falls back to the 0.8 default (19.2px)",
		spNil1 and spNil2 and tostring(spNil1.classicLaneX) .. "/" .. tostring(spNil2.classicLaneX))
	NS.db.profile.animations.classicSpacingScale = 0.8

	-- Roster caps: with a cap set, spawning past it recycles the oldest number so the
	-- on-screen count never exceeds the cap; 0 (unlimited) leaves every number alone.
	_G.__now = _G.__now + 10
	tickAllT6()
	NS.db.profile.animations.classicMaxNumbers = 2
	NS.db.profile.animations.classicNumbersMaxNumbers = 2
	NS:DisplayText(nil, "101", 20, "classic", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local capC1 = _G.__lastNumberFontString
	NS:DisplayText(nil, "202", 20, "classic", nil, false, "Lightning Bolt", "nameplate1", 1, 1, 1)
	local capC2 = _G.__lastNumberFontString
	NS:DisplayText(nil, "303", 20, "classic", nil, false, "Earth Shock", "nameplate1", 1, 1, 1)
	local capC3 = _G.__lastNumberFontString
	ok(capC1 and capC2 and capC3 and capC1:IsShown() == false and capC2:IsShown() == true and capC3:IsShown() == true,
		"classic cap 2: the 3rd spawn recycles the oldest number, keeping the newest two")
	NS:DisplayText(nil, "111", 20, "classicnumbers", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local capN1 = _G.__lastNumberFontString
	NS:DisplayText(nil, "222", 20, "classicnumbers", nil, false, "Lightning Bolt", "nameplate1", 1, 1, 1)
	local capN2 = _G.__lastNumberFontString
	NS:DisplayText(nil, "333", 20, "classicnumbers", nil, false, "Earth Shock", "nameplate1", 1, 1, 1)
	local capN3 = _G.__lastNumberFontString
	ok(capN1 and capN2 and capN3 and capN1:IsShown() == false and capN2:IsShown() == true and capN3:IsShown() == true,
		"classicnumbers cap 2: the 3rd spawn recycles the oldest number, keeping the newest two")
	NS.db.profile.animations.classicMaxNumbers = 0
	NS.db.profile.animations.classicNumbersMaxNumbers = 0

	-- Classic linger: the classic families stretch by their own multiplier on top of the
	-- global speed, while every other style keeps the global lifetime untouched.
	_G.__now = _G.__now + 10
	tickAllT6()
	NS.db.profile.animations.animationspeed = 1
	NS.db.profile.animations.classicLingerScale = 1.25
	NS:DisplayText(nil, "111", 20, "classic", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local lingerClassic = _G.__lastNumberFontString
	NS:DisplayText(nil, "222", 20, "classicnumbers", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local lingerNumbers = _G.__lastNumberFontString
	NS:DisplayText(nil, "333", 20, "verticalUp", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local lingerVertical = _G.__lastNumberFontString
	ok(lingerClassic and math.abs(lingerClassic.animatingDuration - 1.25) < 0.001,
		"classic lifetime is the global speed times the linger multiplier",
		lingerClassic and lingerClassic.animatingDuration)
	ok(lingerNumbers and math.abs(lingerNumbers.animatingDuration - 1.25) < 0.001,
		"classicnumbers lifetime is the global speed times the linger multiplier",
		lingerNumbers and lingerNumbers.animatingDuration)
	ok(lingerVertical and math.abs(lingerVertical.animatingDuration - 1) < 0.001,
		"other styles keep the global lifetime (linger does not leak)",
		lingerVertical and lingerVertical.animatingDuration)

	-- Classic spacing slider: its own leaf multiplies the classic preset's diamond steps.
	_G.__now = _G.__now + 10
	tickAllT6()
	NS.db.profile.animations.classicStackSpacing = 1
	NS:DisplayText(nil, "111", 20, "classic", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local stackTight1 = _G.__lastNumberFontString
	NS:DisplayText(nil, "222", 20, "classic", nil, false, "Lightning Bolt", "nameplate1", 1, 1, 1)
	local stackTight2 = _G.__lastNumberFontString
	-- Capture each gap right after its pair spawns: a later spawn re-lays-out any
	-- number still running, which would rewrite the earlier lanes under the slider.
	local tightGap = stackTight1 and stackTight2 and math.abs(stackTight2.classicLaneX - stackTight1.classicLaneX)
	_G.__now = _G.__now + 10
	tickAllT6()
	NS.db.profile.animations.classicStackSpacing = 2
	NS:DisplayText(nil, "333", 20, "classic", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local stackWide1 = _G.__lastNumberFontString
	NS:DisplayText(nil, "444", 20, "classic", nil, false, "Lightning Bolt", "nameplate1", 1, 1, 1)
	local stackWide2 = _G.__lastNumberFontString
	local wideGap = stackWide1 and stackWide2 and math.abs(stackWide2.classicLaneX - stackWide1.classicLaneX)
	ok(tightGap and wideGap and wideGap > tightGap * 1.9,
		"classic spacing slider scales the diamond step (2x spacing ~ doubles the gap)",
		tostring(tightGap) .. " -> " .. tostring(wideGap))
	NS.db.profile.animations.classicStackSpacing = 1
	NS.db.profile.animations.classicLingerScale = 1.25

	-- Secret-safety: a secret amount is still a string to type(), so the classic layout
	-- must never concatenate or length-count it. Previously it did, which would raise on
	-- Forever the moment a Classic/ClassicNumbers number carried a secret amount.
	_G.__now = _G.__now + 10
	tickAllT6()
	for _, secretStyle in ipairs({ "classic", "classicnumbers" }) do
		for _, case in ipairs({ { SECRET, "table-typed" }, { "1234567890", "string-typed" } }) do
			_G.__now = _G.__now + 10
			tickAllT6()
			-- Size 8 with a 10-char secret: the longest-line fallback is 10 * 8 * 0.6 =
			-- 48px, well past the classicnumbers floor (24) and the classic floor (32), so
			-- if the secret text were ever length-counted the step would rise off its
			-- floor. (A short secret's fallback hides under the floors and proves nothing.)
			local secretOk, secretErr = pcall(function()
				NS:DisplayText(nil, case[1], 8, secretStyle, nil, false, "Riptide", "nameplate1", 1, 1, 1)
			end)
			local secretFs = _G.__lastNumberFontString
			pcall(function()
				NS:DisplayText(nil, "1", 8, secretStyle, nil, false, "Riptide", "nameplate1", 1, 1, 1)
			end)
			ok(secretOk, secretStyle .. " layout handles a " .. case[2] ..
				" secret amount without concatenating it", secretErr)
			-- A plain Lua string cannot raise on concat in the harness, so check the
			-- OBSERVABLE the layout consumes: textWidth is set only from a plain
			-- GetStringWidth read, so a non-nil textWidth on the secret number proves its
			-- secret width reached layout arithmetic. The older number must also sit at
			-- the floor (19.2 for classicnumbers at the 0.8 default, 32 for classic).
			local floorStep = secretStyle == "classic" and 32 or 19.2
			local laneX = secretFs and secretFs.classicLaneX
			ok(secretFs and secretFs.textWidth == nil,
				secretStyle .. " never captures a width for a " .. case[2] .. " secret amount",
				secretFs and tostring(secretFs.textWidth))
			ok(laneX ~= nil and math.abs(laneX - floorStep) < 0.001,
				secretStyle .. " never measures a " .. case[2] .. " secret amount",
				tostring(laneX))
		end
	end

	-- Restore shared state for anything after this section.
	_G.__now = _G.__now + 5
	tickAllT6()
	plateFrames["nameplate2"] = nil
	_G.__playerAttackSpeed = nil
	FireEvent("PLAYER_LEAVE_COMBAT")
	NS:ClearAttribution()
end)()

--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- Live-report pins: white damage (own and pet) discarded as "waiting for player
-- swing" (315 in one copied report), the tight window probe found left at 0.05 s
-- in the saved diagnostics, and pet hits on the player's own target. Each case
-- pins the drawn delta plus the drop reason.
--------------------------------------------------------------------------------
; (function()
	NS.db.profile.attributionMode = "strict"
	NS.db.profile.displayMode = "nameplates"
	NS.db.profile.displayOffTargetText = true
	NS.db.profile.attributePetTargets = true
	NS:SetSwingProbe("normal")
	_G.__unitIsTarget = "nameplate1"
	plateFrames.target = plateFrames["nameplate1"]

	-- Forward lag beyond the old 0.35 s window: the own hit at +0.6 s draws on the stamp.
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3400.0
	FireEvent("PLAYER_SWING", 2.0, 0)
	_G.__now = 3400.6
	local beforeFwd = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeFwd + 1, "live pin: own hit 0.6 s after the stamp draws inside PLAYER")

	-- Reverse lag 0.3 s (hit before its stamp) confirms within REVERSE.
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3402.0
	local beforeRev2 = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 140, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforeRev2, "live pin: reverse-ordered hit waits for its stamp")
	_G.__now = 3402.3
	FireEvent("PLAYER_SWING", 2.0, 0)
	eq(NS.diagnostics.drawn, beforeRev2 + 1, "live pin: hit 0.3 s before its stamp is confirmed and replayed")

	-- Pet striking the player's own target with no player stamp pending: the hit falls
	-- through to the pet interval instead of dying as "waiting for player swing".
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__hasPet = true
	_G.__unitIsPetTarget = "nameplate1"
	_G.__petAttackSpeed = 2.0
	_G.__now = 3404.0
	local beforePetShared = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 110, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforePetShared + 1,
		"live pin: pet hit on the shared target draws on the pet interval with no player stamp")
	_G.__now = 3404.05
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 95, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforePetShared + 1, "live pin: a second hit inside the pet interval stays refused")
	eq(NS.diagnostics.lastDrop, "waiting for player swing",
		"live pin: the refused shared-target hit surfaces the waiting reason")

	-- The victim reported under the literal "pettarget" token: its plate resolves via
	-- includeForbidden and the hit draws on the pet interval.
	NS:ClearAttribution()
	plateFrames["pettarget"] = CreateFrame("Frame", "PlatePetTargetLive")
	_G.__now = 3406.0
	local beforePetToken = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "pettarget", "WOUND", "", 105, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforePetToken + 1,
		"live pin: a hit reported as pettarget draws on its plate via includeForbidden")

	-- Pet-target comparison refused by the client: the plain-name fallback still
	-- admits the pet's hit; a refusal is not read as "not the pet's target".
	NS:ClearAttribution()
	_G.__unitIsPetTarget = nil
	_G.__unitNames = { nameplate2 = "Rabid Wolf", pettarget = "Rabid Wolf" }
	plateFrames["nameplate2"] = CreateFrame("Frame", "PlatePetNameLive")
	local savedCanCompare2 = C_Secrets.CanCompareUnitTokens
	C_Secrets.CanCompareUnitTokens = function(u1, u2) return u2 ~= "pettarget" end
	_G.__now = 3408.0
	local beforePetName = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 115, SCHOOL_MASK_PHYSICAL)
	C_Secrets.CanCompareUnitTokens = savedCanCompare2
	_G.__unitNames = nil
	eq(NS.diagnostics.drawn, beforePetName + 1,
		"live pin: pet hit draws on the plain-name fallback when the pettarget comparison is refused")

	-- Waiting sub-reasons are counted separately, so a report can name the check
	-- that failed instead of one bucket: no stamp, stale stamp, wrong plate.
	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3412.0
	local beforeNoStamp = NS.diagnostics.waitNoStamp or 0
	local beforeUnits = (NS.diagnostics.units or {})["nameplate1"] or 0
	local beforeNoStampDrawn = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.waitNoStamp, beforeNoStamp + 1, "diagnostics pin: a hit with no stamp pending counts as no-stamp")
	eq(NS.diagnostics.drawn, beforeNoStampDrawn, "diagnostics pin: the no-stamp hit does not draw")
	ok(((NS.diagnostics.units or {})["nameplate1"] or 0) > beforeUnits,
		"diagnostics pin: the victim token histogram counts the hit")

	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__now = 3414.0
	FireEvent("PLAYER_SWING", 2.0, 0)
	_G.__now = 3416.0
	local beforeStale = NS.diagnostics.waitStale or 0
	local beforeStaleDrawn = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.waitStale, beforeStale + 1, "diagnostics pin: a hit 2 s after its stamp counts as stale")
	eq(NS.diagnostics.drawn, beforeStaleDrawn, "diagnostics pin: the stale hit does not draw")

	NS:ClearAttribution()
	FireEvent("PLAYER_ENTER_COMBAT")
	_G.__unitIsTarget = "nameplate1"
	plateFrames.target = plateFrames["nameplate1"]
	_G.__now = 3418.0
	FireEvent("PLAYER_SWING", 2.0, 0)
	_G.__unitIsTarget = "nameplate2"
	plateFrames.target = plateFrames["nameplate2"]
	_G.__now = 3418.04
	local beforePlate = NS.diagnostics.waitPlate or 0
	local beforePlateDrawn = NS.diagnostics.drawn
	FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.waitPlate, beforePlate + 1, "diagnostics pin: a fresh stamp on another plate counts as wrong-plate")
	eq(NS.diagnostics.drawn, beforePlateDrawn, "diagnostics pin: the wrong-plate hit does not draw")
	_G.__unitIsTarget = "nameplate1"
	plateFrames.target = plateFrames["nameplate1"]
	_G.__now = 3418.06
	FireEvent("UNIT_COMBAT", "nameplate1", "WOUND", "", 150, SCHOOL_MASK_PHYSICAL)
	eq(NS.diagnostics.drawn, beforePlateDrawn + 1, "diagnostics pin: the mismatched hit did not consume the stamp")

	-- Pet counters move with the name-fallback admission: refusal seen, fallback
	-- matched, pet hit admitted.
	NS:ClearAttribution()
	_G.__unitNames = { nameplate2 = "Rabid Wolf", pettarget = "Rabid Wolf" }
	local savedCanCompare3 = C_Secrets.CanCompareUnitTokens
	C_Secrets.CanCompareUnitTokens = function(u1, u2) return u2 ~= "pettarget" end
	local beforePetRefused = NS.diagnostics.petRefused or 0
	local beforePetFallback = NS.diagnostics.petNameFallback or 0
	local beforePetAdmitted = NS.diagnostics.petAdmitted or 0
	_G.__now = 3420.0
	FireEvent("UNIT_COMBAT", "nameplate2", "WOUND", "", 115, SCHOOL_MASK_PHYSICAL)
	C_Secrets.CanCompareUnitTokens = savedCanCompare3
	_G.__unitNames = nil
	ok((NS.diagnostics.petRefused or 0) > beforePetRefused,
		"diagnostics pin: a refused pettarget comparison is counted")
	ok((NS.diagnostics.petNameFallback or 0) > beforePetFallback,
		"diagnostics pin: a name-fallback match is counted")
	eq(NS.diagnostics.petAdmitted, beforePetAdmitted + 1, "diagnostics pin: the pet admission is counted")

	-- Tight probe self-restores: after its deadline, and on leaving combat.
	NS:ClearAttribution()
	_G.__now = 3410.0
	NS:SetSwingProbe("tight")
	ok(NS:SetSwingProbe() <= 0.06, "live pin: tight probe narrows the window")
	_G.__now = 3410 + 46
	ok(NS:SetSwingProbe() > 0.06, "live pin: tight probe restores itself after its deadline")
	NS:SetSwingProbe("tight")
	FireEvent("PLAYER_REGEN_ENABLED")
	ok(NS:SetSwingProbe() > 0.06, "live pin: leaving combat restores the shipping window from a tight probe")

	_G.__hasPet = nil
	_G.__unitIsPetTarget = nil
	_G.__petAttackSpeed = nil
	plateFrames["pettarget"] = nil
	plateFrames["nameplate2"] = nil
	NS:SetSwingProbe("normal")
	NS:ClearAttribution()
end)()


--------------------------------------------------------------------------------
-- v1.77 widgets: typed slider values, gating, wheel/reset, switch knob, scroll
-- drag and the What's New popup (additive checks, stub-driven through _scripts)
--------------------------------------------------------------------------------

;(function()
	local W = NS.W
	ok(W ~= nil and W.SliderRow ~= nil, "widget toolkit is exposed for the v1.77 checks")

	local function newSlider(initial, minimum, maximum, step, enabledWhen)
		local state = { value = initial }
		local parent = CreateFrame("Frame", nil, UIParent)
		local _, slider = W.SliderRow(parent, 0, "Test slider", minimum, maximum, step,
			function() return state.value end,
			function(v) state.value = v end,
			400, nil, enabledWhen, 50)
		return state, slider
	end

	-- Typed entry: commits, snaps to step, clamps to range, refuses garbage.
	local state, slider = newSlider(50, 0, 100, 5, nil)
	local box = slider and slider.valueBox
	ok(box ~= nil, "the slider exposes its typed-value box")
	if box then
		box:SetText("62")
		box._scripts.OnEditFocusGained(box)
		box._scripts.OnEditFocusLost(box)
		eq(state.value, 60, "typed value snaps to the step (62 -> 60 at step 5)")
		box:SetText("9999")
		box._scripts.OnEnterPressed(box)
		eq(state.value, 100, "typed value above the range clamps to max")
		box:SetText("garbage")
		box._scripts.OnEditFocusLost(box)
		eq(state.value, 100, "garbage typed value is refused (stored value unchanged)")
		box:SetText("")
		box._scripts.OnEditFocusLost(box)
		eq(state.value, 100, "empty typed value is refused")
	end

	-- Wheel stepping, bounds, and the Shift multiplier (stubbed global, restored after).
	if slider and slider._scripts.OnMouseWheel then
		slider._scripts.OnMouseWheel(slider, 1)
		eq(state.value, 100, "wheel up at max stays clamped")
		slider._scripts.OnMouseWheel(slider, -1)
		eq(state.value, 95, "wheel down steps one step")
		local savedShift = _G.IsShiftKeyDown
		_G.IsShiftKeyDown = function() return true end
		slider._scripts.OnMouseWheel(slider, -1)
		eq(state.value, 70, "Shift wheel steps five steps")
		_G.IsShiftKeyDown = savedShift
	end

	-- Right-click reset to the schema default; left-click does nothing.
	if slider and slider._scripts.OnMouseDown then
		slider._scripts.OnMouseDown(slider, "LeftButton")
		eq(state.value, 70, "left mouse-down does not reset the slider")
		slider._scripts.OnMouseDown(slider, "RightButton")
		eq(state.value, 50, "right-click resets the slider to its default")
	end

	-- Gated rows refuse typed entry, wheel and reset alike: the box is disabled
	-- with the slider and every commit path checks the gate.
	local gatedState, gatedSlider = newSlider(50, 0, 100, 5, function() return false end)
	local gatedBox = gatedSlider and gatedSlider.valueBox
	ok(gatedSlider and gatedSlider.isDisabled == true, "gated slider reports disabled")
	ok(gatedBox ~= nil and gatedBox._enabled == false, "gated slider's typed box is disabled with it")
	if gatedBox then
		gatedBox:SetText("10")
		gatedBox._scripts.OnEditFocusLost(gatedBox)
		eq(gatedState.value, 50, "gated slider refuses typed entry")
	end
	if gatedSlider and gatedSlider._scripts.OnMouseWheel then
		gatedSlider._scripts.OnMouseWheel(gatedSlider, -1)
		eq(gatedState.value, 50, "gated slider refuses wheel stepping")
	end
	if gatedSlider and gatedSlider._scripts.OnMouseDown then
		gatedState.value = 80
		gatedSlider._scripts.OnMouseDown(gatedSlider, "RightButton")
		eq(gatedState.value, 80, "gated slider refuses right-click reset")
	end

	-- Switch knob: animates to the target and stops; rests at the inset for its side.
	local switchOn = true
	local switchParent = CreateFrame("Frame", nil, UIParent)
	local switchButton = W.Switch(switchParent, function() return switchOn end, function(v) switchOn = v end)
	local function settleSwitch(button)
		local guard = 0
		while button._scripts and button._scripts.OnUpdate and guard < 20 do
			button._scripts.OnUpdate(button, 0.05)
			guard = guard + 1
		end
	end
	switchButton:Refresh()
	settleSwitch(switchButton)
	eq(switchButton.knobT, 1, "switch knob settles at the on target")
	ok(switchButton._scripts.OnUpdate == nil, "settled switch clears its OnUpdate (no idle cost)")
	ok(switchButton.knob._point and switchButton.knob._point[1] == "LEFT" and switchButton.knob._point[2] == 25,
		"switch knob rests at the on inset (44 - 3 - 16 = 25)", switchButton.knob._point and switchButton.knob._point[2])
	switchButton._scripts.OnClick(switchButton)
	settleSwitch(switchButton)
	eq(switchButton.knobT, 0, "switch knob settles back at the off target")
	ok(switchButton.knob._point and switchButton.knob._point[2] == 3, "switch knob rests at the off inset (3)")
	-- A zero-length tick snaps instead of never clearing.
	switchOn = true
	switchButton:Refresh()
	if switchButton._scripts.OnUpdate then switchButton._scripts.OnUpdate(switchButton, 0) end
	eq(switchButton.knobT, 1, "zero-length switch tick snaps to the target")

	-- Scroll thumb drag clamps the content offset at both ends.
	local scrollParent = CreateFrame("Frame", nil, UIParent)
	local viewport = W.ScrollPage(scrollParent, 200, 100)
	viewport:SetContentHeight(500)
	local thumb = viewport.thumb
	ok(thumb ~= nil, "the scroll page exposes its draggable thumb")
	if thumb then
		local cursorY = 500
		local savedCursor = _G.GetCursorPosition
		_G.GetCursorPosition = function() return 0, cursorY end
		thumb._scripts.OnMouseDown(thumb, "LeftButton")
		cursorY = 0
		if thumb._scripts.OnUpdate then thumb._scripts.OnUpdate(thumb, 0.016) end
		local point = viewport.content._point
		ok(point ~= nil and point[3] ~= nil and point[3] >= 399,
			"scroll drag to the bottom clamps at max offset (400)", point and point[3])
		cursorY = 5000
		if thumb._scripts.OnUpdate then thumb._scripts.OnUpdate(thumb, 0.016) end
		point = viewport.content._point
		ok(point ~= nil and point[3] ~= nil and point[3] <= 1,
			"scroll drag past the top clamps at offset 0", point and point[3])
		_G.GetCursorPosition = savedCursor
	end

	-- What's New popup: forced show builds and shows, seen-version recorded, the
	-- non-forced repeat and the opt-out stay suppressed.
	local savedMeta = _G.GetAddOnMetadata
	_G.GetAddOnMetadata = function() return "1.77" end
	NS.db.profile.showWhatsNew = true
	NS.db.profile.whatsNewSeenVersion = nil
	ok(type(NS.showWhatsNewPopup) == "function", "the What's New popup function exists")
	eq(NS.showWhatsNewPopup(true), true, "forced What's New show succeeds")
	ok(NS.whatsNewFrame ~= nil and NS.whatsNewFrame._shown == true, "forced What's New builds and shows the popup")
	eq(NS.db.profile.whatsNewSeenVersion, "1.77", "showing What's New records the seen version")
	if NS.whatsNewFrame then NS.whatsNewFrame:Hide() end
	eq(NS.showWhatsNewPopup(false), false, "second non-forced What's New show is suppressed for the seen version")
	ok(NS.whatsNewFrame ~= nil and NS.whatsNewFrame._shown == false, "suppressed What's New stays hidden")
	NS.db.profile.whatsNewSeenVersion = nil
	NS.db.profile.showWhatsNew = false
	eq(NS.showWhatsNewPopup(false), false, "opted-out What's New never shows unforced")
	NS.db.profile.showWhatsNew = true
	_G.GetAddOnMetadata = savedMeta
end)()


--------------------------------------------------------------------------------
-- v1.77 migration: arc/sway/wave/zoom/bounce dispatch, crit pop variants, classic
-- stagger, shape-leaf refresh, icon pop and the preview grid lifecycle (additive)
--------------------------------------------------------------------------------

;(function()
	local libAnimate = NS.libAnimate
	local function tickAll()
		local okTick, errTick = pcall(finalTick, NS.frame)
		if not okTick then return false, errTick end
		if libAnimate and libAnimate.driverFrame and libAnimate.driverFrame:IsShown() then
			local driverUpdate = libAnimate.driverFrame._scripts and libAnimate.driverFrame._scripts["OnUpdate"]
			if driverUpdate then
				local okLib, errLib = pcall(driverUpdate, libAnimate.driverFrame)
				if not okLib then return false, errLib end
			end
		end
		return true
	end

	local function definitionOf(fs)
		local state = libAnimate and fs and libAnimate.activeAnimations[fs]
		return state and state.definition or nil
	end

	ok(libAnimate ~= nil, "migration: LibAnimate is attached for the v1.77 style checks")

	-- Every migrated/new registration resolves (bases, crit twins L/R, icon pop).
	local missing
	for _, name in ipairs({ "nsctArcLeft", "nsctArcRight", "nsctArcLeftCrit", "nsctArcRightCrit",
		"nsctSwayLeft", "nsctSwayRight", "nsctSwayLeftCrit", "nsctSwayRightCrit",
		"nsctWaveLeft", "nsctWaveRight", "nsctWaveLeftCrit", "nsctWaveRightCrit",
		"nsctZoomIn", "nsctZoomInCrit", "nsctBounceIn", "nsctBounceInCrit",
		"nsctVerticalUpCrit", "nsctVerticalDownCrit", "nsctClassicRiseCrit", "nsctRainfallCrit",
		"nsctCritPopScale" }) do
		if not (libAnimate and libAnimate:GetAnimationInfo(name)) then missing = name end
	end
	ok(missing == nil, "migration: all arc/sway/wave/zoom/bounce/crit registrations resolve", missing)

	_G.__now = _G.__now + 2
	tickAll()
	NS.db.profile.xOffset = 0
	NS.db.profile.yOffset = 0
	NS.db.profile.xOffsetPersonal = 0
	NS.db.profile.yOffsetPersonal = 0

	-- Arc/sway/wave dispatch to the L/R variant matching the spawn direction.
	for _, style in ipairs({ "arc", "sway", "wave" }) do
		NS:DisplayText(nil, "111", 20, style, nil, false, "Riptide", "nameplate1", 1, 1, 1)
		local fs = _G.__lastNumberFontString
		local prefix = "nsct" .. style:sub(1, 1):upper() .. style:sub(2)
		local expected = libAnimate:GetAnimationInfo(prefix .. (fs and fs.trajectoryDirection < 0 and "Left" or "Right"))
		ok(fs and fs.usesLibAnimate and definitionOf(fs) == expected,
			style .. " dispatch starts LibAnimate with the direction's variant")
		_G.__now = _G.__now + 0.05
		local ticked, tickErr = tickAll()
		ok(ticked, style .. " ticks with LibAnimate without error", tickErr)
	end

	-- Crits run the scale-pop variant: critScaled set, legacy pow path skipped entirely.
	_G.__now = _G.__now + 2
	tickAll()
	NS:DisplayText(nil, "999", 20, "verticalUp", nil, true, "Lava Burst", "nameplate1", 1, 1, 1)
	local critFs = _G.__lastNumberFontString
	ok(critFs and definitionOf(critFs) == libAnimate:GetAnimationInfo("nsctVerticalUpCrit"),
		"crit verticalUp dispatches to the crit-pop variant")
	ok(critFs and critFs.critScaled == true, "crit pop marks critScaled")
	_G.__now = _G.__now + 0.5
	tickAll()
	ok(critFs and critFs._textHeight == nil, "crit pop never writes text height (legacy pow skipped)")
	ok(critFs and critFs.pow == true, "legacy pow branch stays out of the critScaled lifetime")

	-- Non-crits are unchanged: base variant, no critScaled.
	NS:DisplayText(nil, "111", 20, "verticalUp", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local plainFs = _G.__lastNumberFontString
	ok(plainFs and definitionOf(plainFs) == libAnimate:GetAnimationInfo("nsctVerticalUp")
		and plainFs.critScaled == nil, "non-crit verticalUp keeps the base variant with no critScaled")

	-- Icon pop: scale-only twin runs on the pooled icon when invoked for a crit.
	NS.db.profile.showIcon = true
	NS:DisplayText(nil, "555", 20, "verticalUp", nil, true, "Lava Burst", "nameplate1", 1, 1, 1)
	local iconFs = _G.__lastNumberFontString
	if iconFs and iconFs.icon then
		iconFs.icon:Show()
		NS:ApplyCritPop(iconFs)
		local iconState = libAnimate.activeAnimations[iconFs.icon]
		ok(iconState ~= nil and iconState.definition == libAnimate:GetAnimationInfo("nsctCritPopScale"),
			"crit pop animates the spell icon with the scale-only twin")
	else
		ok(false, "crit pop animates the spell icon with the scale-only twin (no icon pooled)")
	end
	NS.db.profile.showIcon = false

	-- Fountain stays legacy by design (per-spawn variance cannot be bucketed flawlessly).
	NS:DisplayText(nil, "111", 20, "fountain", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local fountainFs = _G.__lastNumberFontString
	ok(fountainFs and not fountainFs.usesLibAnimate, "fountain remains on the legacy trajectory")

	-- Classic stagger: first spawn delay 0, the queued second spawn is pushed back.
	_G.__now = _G.__now + 2
	tickAll()
	NS:DisplayText(nil, "111", 20, "classic", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local firstClassic = _G.__lastNumberFontString
	local firstState = libAnimate and firstClassic and libAnimate.activeAnimations[firstClassic]
	eq(firstState and firstState.delay, 0, "classic first spawn has no stagger delay")
	NS:DisplayText(nil, "222", 20, "classic", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local secondClassic = _G.__lastNumberFontString
	local secondState = libAnimate and secondClassic and libAnimate.activeAnimations[secondClassic]
	ok(secondState and (secondState.delay or 0) > 0, "classic second spawn carries a stagger delay",
		secondState and secondState.delay)

	-- Zoom/bounce are selectable styles dispatching to their registrations.
	ok(NS.animationValues ~= nil and NS.animationValues.zoom ~= nil and NS.animationValues.bounce ~= nil,
		"zoom and bounce are exposed as selectable animation styles")
	NS:DisplayText(nil, "111", 20, "zoom", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local zoomFs = _G.__lastNumberFontString
	ok(zoomFs and definitionOf(zoomFs) == libAnimate:GetAnimationInfo("nsctZoomIn"),
		"zoom style dispatches to nsctZoomIn")
	NS:DisplayText(nil, "111", 20, "bounce", nil, true, "Lava Burst", "nameplate1", 1, 1, 1)
	local bounceFs = _G.__lastNumberFontString
	ok(bounceFs and definitionOf(bounceFs) == libAnimate:GetAnimationInfo("nsctBounceInCrit")
		and bounceFs.critScaled == true, "bounce crit dispatches to nsctBounceInCrit")

	-- Shape leaves re-register live: arc sweep fraction tracks arcSweep/verticalDistance.
	local arcControl
	for _, control in ipairs(NS.settingsControls or {}) do
		if control.path == "animations.arcSweep" then arcControl = control end
	end
	ok(arcControl ~= nil, "arc sweep leaf has a declared control")
	if arcControl then
		NS.db.profile.animations.verticalDistance = 75
		arcControl.set(60)
		local arcDef = libAnimate:GetAnimationInfo("nsctArcRight")
		local endTx = arcDef and arcDef.keyframes[#arcDef.keyframes].translateX or nil
		ok(endTx ~= nil and math.abs(endTx - 0.8) < 0.001,
			"arc sweep 60 at travel 75 re-registers tx to 0.8", endTx)
		arcControl.set(30)
	end

	-- Preview grid: spawns through Animate without pool or diagnostics pollution,
	-- zeroes combat offsets, ends parked (never pooled), and never spawns hidden.
	local settingsFrame = _G.NameplateSCTSettingsFrame
	if settingsFrame and settingsFrame.SelectPage then settingsFrame:SelectPage("animations") end
	local containers = NS.previewContainers or {}
	ok(#containers >= 2, "preview grids exist on dashboard and animations pages", #containers)
	local container = containers[1]
	local function previewCell(style)
		for _, cell in ipairs(container.previewCells or {}) do
			if cell.style == style then return cell end
		end
		return nil
	end
	if container and container._scripts and container._scripts.OnUpdate then
		_G.__now = _G.__now + 2
		tickAll()
		local pooledBefore, activeBefore = NS:GetPoolStats()
		local drawnBefore, eventsBefore = NS.diagnostics.drawn or 0, NS.diagnostics.events or 0
		NS.db.profile.xOffset = 50
		NS.db.profile.yOffset = -30
		local cell = previewCell("verticalUp")
		ok(cell ~= nil, "preview grid has a verticalUp cell")
		if cell then
			cell.nextAt = -1
			container._scripts.OnUpdate(container, 0.016)
			local fs = cell.fontString
			ok(fs.preview == true and libAnimate:IsAnimating(fs), "preview spawn animates through the real dispatch")
			ok(fs._point ~= nil and fs._point[2] == 0 and fs._point[3] == 0,
				"preview zeroes combat profile offsets despite xOffset=50/yOffset=-30")
			eq(NS.diagnostics.drawn or 0, drawnBefore, "preview spawn does not touch the drawn counter")
			eq(NS.diagnostics.events or 0, eventsBefore, "preview spawn does not touch the events counter")
			_G.__now = _G.__now + 3
			tickAll()
			local pooledAfter, activeAfter = NS:GetPoolStats()
			eq(pooledAfter, pooledBefore, "preview lifecycle never enters the combat pool")
			eq(activeAfter, activeBefore, "preview lifecycle leaves no animating residue")
		end

		-- Legacy-path preview (fireworks) also spawns and parks cleanly.
		local fireworksCell = previewCell("fireworks")
		if fireworksCell then
			fireworksCell.nextAt = -1
			container._scripts.OnUpdate(container, 0.016)
			local ffs = fireworksCell.fontString
			ok(ffs.preview == true, "fireworks preview spawns on the legacy trajectory")
			_G.__now = _G.__now + 3
			tickAll()
			local pooledFw = NS:GetPoolStats()
			eq(pooledFw, pooledBefore, "fireworks preview never enters the combat pool either")
		end

		-- Hidden grid never spawns (the driver guard); shown again afterwards.
		local arcCell = previewCell("arc")
		if arcCell then
			arcCell.nextAt = -1
			container:Hide()
			container._scripts.OnUpdate(container, 0.016)
			ok(arcCell.fontString._shown == false, "preview loop does not spawn while hidden")
			container:Show()
		end
		-- S-A: preview iterations skip target/dead/strata handling entirely, even with
		-- modOffTargetStrata on (the worst case for stage strata writes).
		local strataCell = previewCell("verticalUp")
		if strataCell then
			local strataCalls = {}
			local stageFrame = strataCell.stage
			local originalSetStrata = stageFrame.SetFrameStrata
			stageFrame.SetFrameStrata = function(self, strata) strataCalls[#strataCalls + 1] = strata end
			local previousModOffTarget = NS.db.profile.modOffTargetStrata
			NS.db.profile.modOffTargetStrata = true
			strataCell.nextAt = -1
			container._scripts.OnUpdate(container, 0.016)
			_G.__now = _G.__now + 0.1
			tickAll()
			eq(#strataCalls, 0, "preview iteration never writes stage strata (modOffTargetStrata on)")
			local pfs = strataCell.fontString
			ok(pfs.targetCheckedAt == nil and pfs.deadCheckedAt == nil,
				"preview iteration never consults the unit caches")
			NS.db.profile.modOffTargetStrata = previousModOffTarget
			stageFrame.SetFrameStrata = originalSetStrata
			_G.__now = _G.__now + 3
			tickAll()
		end

		NS.db.profile.xOffset = 0
		NS.db.profile.yOffset = 0
	else
		ok(false, "preview grid container with a loop driver exists")
	end
end)()


--------------------------------------------------------------------------------
-- Exactness pass: measured LibAnimate-vs-legacy error, crit pop scale, stagger
-- ghost suppression, shadow sync, miss chain, drift/shake/jackpot (additive)
--------------------------------------------------------------------------------

;(function()
	local libAnimate = NS.libAnimate
	-- Reference formulas are Penner's shapes written directly: the harness LibStub
	-- stub for LibEasing-1.0 is identity functions, unfit as a measurement reference.
	local function penInQuad(p) return p * p end
	local function penOutQuad(p) return 1 - (1 - p) ^ 2 end
	local function penOutQuint(p) return 1 - (1 - p) ^ 5 end
	local function penInExpo(p) return 2 ^ (10 * (p - 1)) end
	local function tickDriver()
		local d = libAnimate and libAnimate.driverFrame
		local upd = d and d._scripts and d._scripts["OnUpdate"]
		if upd then return pcall(upd, d) end
		return true
	end
	local function flushAll()
		_G.__now = _G.__now + 2
		pcall(finalTick, NS.frame)
		tickDriver()
	end
	local function definitionOf(fs)
		local state = libAnimate and fs and libAnimate.activeAnimations[fs]
		return state and state.definition or nil
	end

	ok(libAnimate ~= nil, "exactness: LibAnimate available for measurement")
	flushAll()
	NS.db.profile.animations.animationspeed = 1
	-- The classic families stretch by classicLingerScale; this block measures the
	-- underlying curve at the base speed, so pin the multiplier to 1 (a dedicated
	-- check below covers the stretch itself).
	local savedLinger = NS.db.profile.animations.classicLingerScale
	NS.db.profile.animations.classicLingerScale = 1
	NS.db.profile.xOffset = 0
	NS.db.profile.yOffset = 0

	-- Measured error vs legacy formulas at travels 20/75/200 (driver ticks only: the
	-- LibAnimate driver positions these styles, AnimationOnUpdate does not).
	local function alphaInExpoExpected(p) return math.max(0, 1 - penInExpo(p)) end
	local function expected(style, dir, p, travel)
		local ex, ey, ea = 0, penInQuad(p) * travel, alphaInExpoExpected(p)
		if style == "arc" then
			ex = dir * penOutQuint(p) * 30
		elseif style == "sway" then
			ex = dir * math.sin(p * math.pi) * 18
		elseif style == "wave" then
			ex = dir * math.sin(p * math.pi * 2.5) * 22 * (1 - p * 0.15)
		elseif style == "classicnumbers" then
			ey = penOutQuad(p) * travel
			if p < 0.3 then ea = penOutQuint(p / 0.3) else ea = alphaInExpoExpected(p) end
		end
		return ex, ey, math.min(1, math.max(0, ea))
	end
	NS.db.profile.animations.arcSweep = 30
	NS.db.profile.animations.swayWidth = 18
	NS.db.profile.animations.waveWidth = 22
	for _, style in ipairs({ "verticalUp", "arc", "sway", "wave", "classicnumbers" }) do
		local maxPos, maxAlpha = 0, 0
		for _, travel in ipairs({ 20, 75, 200 }) do
			NS.db.profile.animations.verticalDistance = travel
			-- Sliders re-register shape fractions on commit; mirror that here.
			if NS.RefreshShapeAnimations then NS:RefreshShapeAnimations() end
			flushAll()
			local t0 = _G.__now
			NS:DisplayText(nil, "100", 20, style, nil, false, "Riptide", "nameplate1", 1, 1, 1)
			local fs = _G.__lastNumberFontString
			local dir = fs and fs.trajectoryDirection or 1
			for _, p in ipairs({ 0.13, 0.37, 0.62, 0.87 }) do
				_G.__now = t0 + p
				tickDriver()
				local ex, ey, ea = expected(style, dir, p, travel)
				if fs and fs._point then
					local dx = math.abs((fs._point[2] or 0) - ex)
					local dy = math.abs((fs._point[3] or 0) - ey)
					if dx > maxPos then maxPos = dx end
					if dy > maxPos then maxPos = dy end
					local da = math.abs((fs._alpha or 0) - ea)
					if da > maxAlpha then maxAlpha = da end
				end
			end
		end
		print(("MEASURED %s maxPos=%.3fpx maxAlpha=%.4f"):format(style, maxPos, maxAlpha))
		ok(maxPos <= 0.1, style .. " sampled curve within 0.1px of legacy at all travels", maxPos)
		ok(maxAlpha <= 0.005, style .. " sampled alpha within 0.005 of legacy", maxAlpha)
	end
	NS.db.profile.animations.verticalDistance = 75
	NS.db.profile.animations.classicLingerScale = savedLinger
	if NS.RefreshShapeAnimations then NS:RefreshShapeAnimations() end

	-- Crit pop scale vs normalized powSizing inside the pop window (settle exempt).
	local function powNorm(elapsed)
		local duration = 1 / 6
		if elapsed < duration then
			if elapsed / duration < 0.5 then
				return 0.5 + 1.5 * penOutQuint(elapsed / (duration / 2))
			end
			return 2 - (elapsed / duration) ^ 5
		end
		return 1
	end
	flushAll()
	local critT0 = _G.__now
	NS:DisplayText(nil, "999", 20, "verticalUp", nil, true, "Lava Burst", "nameplate1", 1, 1, 1)
	local critFs = _G.__lastNumberFontString
	local maxScaleErr = 0
	for _, p in ipairs({ 0.02, 0.05, 0.09, 0.12, 0.15 }) do
		_G.__now = critT0 + p
		tickDriver()
		local err = math.abs((critFs and critFs._scale or 1) - powNorm(p))
		if err > maxScaleErr then maxScaleErr = err end
	end
	print(("MEASURED critpop maxScaleErr=%.4f"):format(maxScaleErr))
	ok(maxScaleErr <= 0.05, "crit pop scale tracks normalized powSizing in the pop window", maxScaleErr)

	pcall(finalTick, NS.frame)
	-- C3: crit shadow scale syncs from the FontString scale during the pop.
	ok(critFs and critFs.shadow ~= nil and critFs.shadow._scale ~= nil
		and math.abs((critFs.shadow._scale or 1) - (critFs._scale or 1)) < 0.001 and (critFs._scale or 1) > 1.1,
		"crit shadow scale follows the pop scale")

	-- C3b: the shadow is driven by the SAME keyframes as the number, not sampled back a
	-- pass later. Ticking ONLY the LibAnimate driver (our OnUpdate never runs) must still
	-- leave the shadow exactly on the number's scale and alpha at every progress point:
	-- with the old read-back sync the shadow would stay frozen one frame behind.
	flushAll()
	local popSavedShadow = NS.db.profile.textShadow
	local linkT0 = _G.__now
	NS.db.profile.textShadow = true
	NS:DisplayText(nil, "999", 20, "verticalUp", nil, true, "Lava Burst", "nameplate1", 1, 1, 1)
	local linkFs = _G.__lastNumberFontString
	local linkState = libAnimate and linkFs and libAnimate.activeAnimations[linkFs]
	ok(linkState and linkState.linkedScale == linkFs.shadow and linkState.linkedAlpha == linkFs.shadow,
		"a running number hands its shadow to the LibAnimate driver")
	local maxLinkErr = 0
	for _, p in ipairs({ 0.02, 0.05, 0.09, 0.12, 0.15 }) do
		_G.__now = linkT0 + p
		tickDriver()
		local scaleErr = math.abs((linkFs.shadow._scale or 1) - (linkFs._scale or 1))
		local alphaErr = math.abs((linkFs.shadow._alpha or 0) - (linkFs._alpha or 0) * (NS.db.profile.shadow.alpha or 1))
		if scaleErr > maxLinkErr then maxLinkErr = scaleErr end
		if alphaErr > maxLinkErr then maxLinkErr = alphaErr end
	end
	ok(maxLinkErr < 0.001, "driver-only ticks keep the shadow exactly on the number's scale and alpha", maxLinkErr)
	_G.__now = linkT0 + 2
	pcall(finalTick, NS.frame)
	ok(linkFs and linkFs.shadow and not libAnimate:IsAnimating(linkFs),
		"recycling stops the linked animation")
	ok(linkState and linkState.linkedScale == nil and linkState.linkedAlpha == nil and linkState.linkedAlphaMul == nil,
		"released state carries no shadow link")
	NS.db.profile.textShadow = popSavedShadow

	-- Miss/dodge/parry: no crit pop. A miss dispatches with pow = false, so it runs
	-- the pop-free Miss variant (no scale keyframes) and its sibling shadow stays in
	-- lockstep at one scale instead of chasing a scale it cannot follow exactly.
	flushAll()
	NS.db.profile.textShadow = true
	local popT0 = _G.__now
	NS:DisplayText(nil, "DODGE", 20, "verticalUp", nil, false, nil, "nameplate1", 1, 1, 1, "miss")
	local popFs = _G.__lastNumberFontString
	_G.__now = popT0 + 0.04
	tickDriver()
	pcall(finalTick, NS.frame)
	ok(popFs and popFs.pow == false and popFs.usesLibAnimate,
		"miss runs LibAnimate-driven without the crit pop")
	ok(popFs and popFs._textHeight == nil,
		"miss never writes text height (legacy ramp skipped)")
	ok(popFs and popFs.critScaled == nil, "miss never marks critScaled")
	ok(popFs and popFs.shadow and popFs.shadow._scale ~= nil and (popFs._scale or 1) <= 1.001
		and math.abs((popFs.shadow._scale or 1) - (popFs._scale or 1)) < 0.001,
		"miss keeps scale 1 and the shadow in lockstep (no pop)",
		("shadow=%s number=%s"):format(tostring(popFs and popFs.shadow and popFs.shadow._scale),
			tostring(popFs and popFs._scale)))
	NS.db.profile.textShadow = popSavedShadow

	-- C2: stagger ghost suppression — delayed classic spawn held at alpha 0 until its
	-- delay elapses (driver does not reapply kf1 during delay; legacy loop holds 0).
	flushAll()
	NS:DisplayText(nil, "111", 20, "classic", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	NS:DisplayText(nil, "222", 20, "classic", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local delayedFs = _G.__lastNumberFontString
	pcall(finalTick, NS.frame)
	ok(delayedFs and delayedFs.animDelay and delayedFs.animDelay > 0 and (delayedFs._alpha or 1) == 0,
		"delayed classic spawn is held invisible during its stagger delay")
	_G.__now = _G.__now + 0.06
	tickDriver()
	ok(delayedFs and (delayedFs._alpha or 0) > 0, "delayed classic spawn fades in after its delay")

	-- Stage G: miss chain order entrance(Miss) -> headShake -> fadeOut, kind cleared.
	-- Chain transitions defer one frame via C_Timer (pool-identity workaround, see core):
	-- stub it as a queue the checks flush between stages.
	local timerQueue = {}
	local savedTimer = _G.C_Timer
	_G.C_Timer = { After = function(_, fn) timerQueue[#timerQueue + 1] = fn end }
	local function runTimers()
		local pending = timerQueue
		timerQueue = {}
		for _, fn in ipairs(pending) do fn() end
	end
	flushAll()
	local missT0 = _G.__now
	NS:DisplayText(nil, "MISS", 20, "verticalUp", nil, false, nil, "nameplate1", 1, 1, 1, "miss")
	local missFs = _G.__lastNumberFontString
	ok(missFs and definitionOf(missFs) == libAnimate:GetAnimationInfo("nsctVerticalUpMiss"),
		"miss on verticalUp dispatch selects the hold Miss variant")
	ok(missFs and missFs.nsctKind == "miss" and missFs.critScaled == nil,
		"miss kind is threaded without triggering the crit pop")
	_G.__now = missT0 + 0.598
	tickDriver()
	local preTransitionY = missFs and missFs._point and missFs._point[3] or -999
	_G.__now = missT0 + 0.61
	tickDriver()
	runTimers()
	tickDriver()
	local postTransitionY = missFs and missFs._point and missFs._point[3] or 999
	local continuityDelta = math.abs(postTransitionY - preTransitionY)
	print(("MEASURED miss continuity delta=%.3fpx pre=%.3f post=%.3f"):format(continuityDelta, preTransitionY, postTransitionY))
	ok(continuityDelta <= 2, "miss chain anchor is continuous across entrance->shake", continuityDelta)
	ok(missFs and definitionOf(missFs) == libAnimate:GetAnimationInfo("headShake"),
		"miss chain advances to headShake at 60%")
	_G.__now = missT0 + 0.77
	tickDriver()
	runTimers()
	ok(missFs and definitionOf(missFs) == libAnimate:GetAnimationInfo("fadeOut"),
		"miss chain advances to fadeOut at 75%")
	_G.__now = missT0 + 1.1
	tickDriver()
	runTimers()
	pcall(finalTick, NS.frame)
	ok(missFs and not libAnimate:IsAnimating(missFs) and missFs.nsctKind == nil,
		"miss chain completes within the lifetime and kind clears on recycle")
	-- S3: a deferred transition firing after recycle/reuse drops silently (token guard).
	flushAll()
	local raceT0 = _G.__now
	NS:DisplayText(nil, "MISS", 20, "verticalUp", nil, true, nil, "nameplate1", 1, 1, 1, "miss")
	local raceFs = _G.__lastNumberFontString
	_G.__now = raceT0 + 0.61
	tickDriver()
	_G.__now = raceT0 + 2
	pcall(finalTick, NS.frame)
	NS:DisplayText(nil, "100", 20, "verticalUp", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local reusedFs = _G.__lastNumberFontString
	runTimers()
	ok(reusedFs ~= nil and definitionOf(reusedFs) == libAnimate:GetAnimationInfo("nsctVerticalUp"),
		"stale deferred miss transition does not hijack a reused FontString")
	ok(raceFs ~= nil and not libAnimate:IsAnimating(raceFs) or definitionOf(reusedFs) == libAnimate:GetAnimationInfo("nsctVerticalUp"),
		"recycled miss FontString carries no zombie shake")

	_G.C_Timer = savedTimer

	-- Heal/normal dispatches unchanged; classic misses keep the single-run crit variant.
	flushAll()
	NS:DisplayText(nil, "100", 20, "verticalUp", nil, false, nil, "nameplate1", 0, 1, 0, "heal")
	local healFs = _G.__lastNumberFontString
	ok(healFs and definitionOf(healFs) == libAnimate:GetAnimationInfo("nsctVerticalUp"),
		"heal dispatch keeps the base variant")
	NS:DisplayText(nil, "MISS", 20, "classic", nil, true, nil, "nameplate1", 1, 1, 1, "miss")
	local classicMissFs = _G.__lastNumberFontString
	ok(classicMissFs and definitionOf(classicMissFs) == libAnimate:GetAnimationInfo("nsctClassicRiseCrit"),
		"classic miss keeps single-run behaviour (no chain)")

	-- Stage H: drift/shake/jackpot selectable and dispatching; preview grid covers them.
	ok(NS.animationValues.drift ~= nil and NS.animationValues.shake ~= nil and NS.animationValues.jackpot ~= nil,
		"drift, shake and jackpot are selectable styles")
	flushAll()
	NS:DisplayText(nil, "111", 20, "drift", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local driftFs = _G.__lastNumberFontString
	ok(driftFs and definitionOf(driftFs) == libAnimate:GetAnimationInfo("nsctDriftUp"),
		"drift style dispatches to nsctDriftUp")
	NS:DisplayText(nil, "111", 20, "shake", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local shakeFs = _G.__lastNumberFontString
	ok(shakeFs and definitionOf(shakeFs) == libAnimate:GetAnimationInfo("nsctShake"),
		"shake style dispatches to nsctShake")
	NS:DisplayText(nil, "111", 20, "jackpot", nil, true, "Lava Burst", "nameplate1", 1, 1, 1)
	local jackpotFs = _G.__lastNumberFontString
	ok(jackpotFs and definitionOf(jackpotFs) == libAnimate:GetAnimationInfo("nsctJackpotCrit")
		and jackpotFs.critScaled == true, "jackpot crit dispatches to nsctJackpotCrit")
	local containersNow = NS.previewContainers or {}
	ok(containersNow[1] ~= nil and containersNow[1].previewCells ~= nil
		and #containersNow[1].previewCells >= 16,
		"preview grid includes the new styles (16 cells)", containersNow[1] and containersNow[1].previewCells and #containersNow[1].previewCells)

	-- Lib-absent fallback: shake still moves sideways on the legacy trajectory.
	local savedLib = NS.libAnimate
	NS.libAnimate = nil
	flushAll()
	local fbT0 = _G.__now
	NS:DisplayText(nil, "111", 20, "shake", nil, false, "Riptide", "nameplate1", 1, 1, 1)
	local fbFs = _G.__lastNumberFontString
	_G.__now = fbT0 + 0.2
	local fbTicked, fbErr = pcall(finalTick, NS.frame)
	NS.libAnimate = savedLib
	ok(fbTicked and fbFs and not fbFs.usesLibAnimate and fbFs._point and math.abs(fbFs._point[2] or 0) > 0.5,
		"shake legacy fallback moves sideways without LibAnimate", fbErr)
end)()

print(("\n%d checks, %d failed"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
