--------------------------------------------------------------------------------
-- NameplateSCT options: widget toolkit
--------------------------------------------------------------------------------
-- Visual language adapted from PlateSCT's "Ember" settings design: neutral near-black
-- surfaces, a single amber accent, Source Sans 3 typography, 32px control rows and
-- 12px row padding. Deliberately self-contained (no AceGUI, no SetBackdrop, no
-- retail-only menu API) so the same code path runs on Era through Midnight.

---@class NameplateSCT
---@field selectMenu Frame?
---@field selectCatcher Button?
---@field selectMenuRows table?
local NS = _G.NameplateSCT
if not NS then return end

local W = {}
NS.W = W

local L = NS.L
local function tr(key)
	return (L and rawget(L, key)) or key
end

local MEDIA = "Interface\\AddOns\\NameplateSCT\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"

-- Palette: sampled from this addon's own logo (logo.jpeg), not from PlateSCT.
-- The artwork is a neutral near-black plate (#0C0C0E) with a white wordmark
-- (#FEFEFE) and the SCT mark running red-orange -> orange -> amber across the
-- S, the C and the T (#FC3F01 -> #FB7D02 -> #FC9601, medians over each letter).
-- So the surfaces are neutral steps up from that plate, the accent sits between
-- the C and the T, hover lands on the T amber, and the S red-orange is reserved
-- for danger states.
local C = {
	-- surfaces (neutral steps up from the logo plate #0C0C0E)
	window = { 0.071, 0.071, 0.078, 1 },
	sidebar = { 0.055, 0.055, 0.063, 1 },
	drawer = { 0.043, 0.043, 0.051, 1 },
	edge = { 0.212, 0.212, 0.224, 1 },
	line = { 0.157, 0.157, 0.169, 1 },
	field = { 0.129, 0.129, 0.141, 1 },
	fieldHover = { 0.173, 0.173, 0.184, 1 },
	navActive = { 0.173, 0.173, 0.184, 1 },
	hover = { 0.125, 0.125, 0.137, 1 },
	card = { 0.114, 0.114, 0.125, 1 },

	-- brand (SCT gradient S #FC3F01 / C #FB7D02 / T #FC9601; accent between C and T)
	accent = { 1.000, 0.553, 0.004, 1 },
	accentHover = { 0.988, 0.588, 0.004, 1 },
	accentDown = { 0.984, 0.490, 0.008, 1 },
	onAccent = { 0.055, 0.047, 0.039, 1 },
	yellow = { 0.996, 0.627, 0.000, 1 },
	red = { 0.988, 0.247, 0.004, 1 },

	-- type (logo white #FEFEFE, neutral greys)
	text = { 0.929, 0.933, 0.941 },
	bright = { 0.996, 0.996, 0.996 },
	navText = { 0.796, 0.800, 0.808 },
	muted = { 0.635, 0.639, 0.647 },
	dim = { 0.545, 0.549, 0.557 },
	disabledText = { 0.380, 0.380, 0.388 },

	-- states (warning tinted from the S red-orange; good stays green -- the logo
	-- has no green, and a pass state must not read as the amber warning)
	warning = { 0.180, 0.063, 0.031, 1 },
	warningText = { 1.000, 0.769, 0.702 },
	good = { 0.435, 0.816, 0.545 },
	switchOff = { 0.208, 0.208, 0.220, 1 },
	knobOn = { 0.090, 0.067, 0.039, 1 },
	knobOff = { 0.592, 0.592, 0.604, 1 },
	black = { 0, 0, 0, 1 },
}
W.C = C

local CJK = { koKR = true, zhCN = true, zhTW = true }

local function rgb(c)
	return c[1], c[2], c[3], c[4] or 1
end

function W.FontPath(role)
	local locale = GetLocale and GetLocale()
	if locale == "zhCN" or locale == "zhTW" then
		-- Bundled WenQuanYi Micro Hei (Apache-2.0; licence in Media/Fonts/): one file with
		-- full Simplified and Traditional Han coverage, the same approach TacoTip uses.
		-- Settings text then renders identically on CN and TW clients instead of depending
		-- on whichever face the client assigned STANDARD_TEXT_FONT.
		return MEDIA .. "Fonts\\WenQuanYiMicroHei.ttf"
	end
	if CJK[locale] then
		return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
	end
	local files = {
		regular = "SourceSans3-Regular.ttf",
		medium = "SourceSans3-Medium.ttf",
		semibold = "SourceSans3-Semibold.ttf",
	}
	return MEDIA .. "Fonts\\" .. (files[role] or files.regular)
end

-- Touch each bundled font at load: the client streams a font on first use and text
-- laid out before that can stay blank.
do
	local loader = CreateFrame("Frame")
	loader:Hide()
	for _, file in ipairs({ "SourceSans3-Regular.ttf", "SourceSans3-Medium.ttf", "SourceSans3-Semibold.ttf", "WenQuanYiMicroHei.ttf" }) do
		local probe = loader:CreateFontString(nil, "ARTWORK")
		pcall(probe.SetFont, probe, MEDIA .. "Fonts\\" .. file, 13, "")
		probe:SetText("Aa")
	end
end

-- Fonts are always set on a region this addon owns. Never on a shared font object
-- (GameFontNormal, GameFontHighlight, ...) and never by assigning STANDARD_TEXT_FONT: those
-- are used by the whole client, so writing them repaints action bars, chat and tooltips.
-- The harness fails the build if such a write ever appears.
function W.SetFont(region, role, size, flags)
	region:SetFont(W.FontPath(role), size or 13, flags or "")
end

--------------------------------------------------------------------------------
-- Painting
--------------------------------------------------------------------------------

-- Two stacked fills: the larger one in the ring colour reads as a 1px border around
-- the inset fill. A single outlined rect would paint over the panel instead.
function W.Panel(frame, fillColor, ringColor)
	local inset = ringColor and 1 or 0

	if ringColor then
		local ring = frame:CreateTexture(nil, "BACKGROUND", nil, 0)
		ring:SetAllPoints(frame)
		ring:SetTexture(WHITE)
		ring:SetVertexColor(rgb(ringColor))
		frame._ring = ring
	end

	local fill = frame:CreateTexture(nil, "BACKGROUND", nil, ringColor and 1 or 0)
	if inset > 0 then
		fill:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
		fill:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
	else
		fill:SetAllPoints(frame)
	end
	fill:SetTexture(WHITE)
	fill:SetVertexColor(rgb(fillColor or C.field))
	frame._fill = fill

	return frame
end

function W.Recolor(frame, color)
	if frame and frame._fill then frame._fill:SetVertexColor(rgb(color)) end
end

function W.Divider(parent, y, width)
	local line = parent:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(rgb(C.line))
	line:SetHeight(1)
	line:SetWidth(width)
	line:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
	return line
end

--------------------------------------------------------------------------------
-- Text
--------------------------------------------------------------------------------

function W.Text(parent, text, x, y, width, role, size, color)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	W.SetFont(fs, role or "regular", size or 13)
	fs:SetJustifyH("LEFT")
	fs:SetTextColor(rgb(color or C.text))
	fs:SetText(text)
	if width then
		fs:SetWidth(width)
		fs:SetWordWrap(true)
	end
	if x then
		fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
	end
	return fs
end

function W.Title(parent, text, x, y)
	local fs = W.Text(parent, text, x, y, nil, "semibold", 18, C.bright)
	return fs
end

function W.Upper(parent, text, x, y, color)
	local locale = GetLocale and GetLocale()
	local isCJK = CJK[locale]
	local fs = W.Text(parent, isCJK and text or string.upper(text), x, y, nil, "semibold", isCJK and 11 or 10, color or C.dim)
	return fs
end

-- Section header: a translucent accent band with a solid pill, the small-caps label
-- and a hairline rule to the right edge. The 22px band height is the contract the
-- Settings section() helper advances past (y - 26), so it must not change.
function W.Section(parent, text, y, width)
	local bandWidth = width or 0
	local band = parent:CreateTexture(nil, "BACKGROUND")
	band:SetSize(bandWidth, 22)
	band:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
	band:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.12)

	local pill = parent:CreateTexture(nil, "ARTWORK")
	pill:SetSize(4, 16)
	pill:SetPoint("LEFT", band, "LEFT", 2, 0)
	pill:SetColorTexture(rgb(C.accent))

	local label = W.Upper(parent, text, 0, y, C.bright)
	label:ClearAllPoints()
	label:SetPoint("LEFT", pill, "RIGHT", 7, 0)

	local rule = parent:CreateTexture(nil, "ARTWORK")
	rule:SetColorTexture(rgb(C.line))
	rule:SetHeight(1)
	rule:SetPoint("LEFT", label, "RIGHT", 10, 0)
	rule:SetPoint("RIGHT", band, "RIGHT", -4, 0)
	return label
end

--------------------------------------------------------------------------------
-- Buttons
--------------------------------------------------------------------------------

local function PaintButtonState(button, color, textColor)
	W.Recolor(button, color)
	local label = button and button.label
	if label then label:SetTextColor(rgb(textColor or C.text)) end
end

function W.Button(parent, label, width, height, onClick, style)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(width, height or 32)
	W.Panel(button, C.field, C.edge)

	local fs = button:CreateFontString(nil, "OVERLAY")
	W.SetFont(fs, "medium", 13)
	fs:SetPoint("CENTER", 0, 0)
	fs:SetText(label)
	fs:SetTextColor(rgb(C.text))
	button.label = fs

	if style == "accent" then
		PaintButtonState(button, C.accent, C.onAccent)
	elseif style == "quiet" then
		PaintButtonState(button, C.sidebar, C.muted)
		if button._ring then button._ring:SetVertexColor(rgb(C.line)) end
	end

	button:SetScript("OnEnter", function(self)
		PaintButtonState(self, style == "accent" and C.accentHover or C.fieldHover,
			style == "accent" and C.onAccent or C.bright)
		if self.tooltip then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.tooltip, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	button:SetScript("OnLeave", function(self)
		if style == "accent" then
			PaintButtonState(self, C.accent, C.onAccent)
		elseif style == "quiet" then
			PaintButtonState(self, C.sidebar, C.muted)
		else
			PaintButtonState(self, C.field, C.text)
		end
		GameTooltip:Hide()
	end)
	button:SetScript("OnMouseDown", function(self)
		PaintButtonState(self, style == "accent" and C.accentDown or C.line,
			style == "accent" and C.onAccent or C.bright)
	end)
	button:SetScript("OnClick", onClick or function() end)

	return button
end

function W.NavButton(parent, label, width, height, onClick)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(width, height or 34)
	W.Panel(button, C.sidebar, nil)

	local bar = button:CreateTexture(nil, "ARTWORK")
	bar:SetColorTexture(rgb(C.accent))
	bar:SetWidth(2)
	bar:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
	bar:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
	bar:Hide()
	button.bar = bar

	local fs = button:CreateFontString(nil, "OVERLAY")
	W.SetFont(fs, "medium", 13)
	fs:SetPoint("LEFT", 14, 0)
	fs:SetText(label)
	fs:SetTextColor(rgb(C.navText))
	button.label = fs

	button:SetScript("OnEnter", function(self)
		if not self.selected then W.Recolor(self, C.hover); self.label:SetTextColor(rgb(C.bright)) end
	end)
	button:SetScript("OnLeave", function(self)
		if not self.selected then W.Recolor(self, C.sidebar); self.label:SetTextColor(rgb(C.navText)) end
	end)
	button:SetScript("OnClick", onClick or function() end)

	function button:SetSelected(selected)
		self.selected = selected
		W.Recolor(self, selected and C.navActive or C.sidebar)
		self.label:SetTextColor(rgb(selected and C.bright or C.navText))
		if selected then self.bar:Show() else self.bar:Hide() end
	end

	return button
end

function W.CloseButton(parent, onClick)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(28, 28)
	W.Panel(button, C.window, nil)
	local fs = button:CreateFontString(nil, "OVERLAY")
	W.SetFont(fs, "medium", 16)
	fs:SetPoint("CENTER", 0, -1)
	fs:SetText("×")
	fs:SetTextColor(rgb(C.muted))
	button:SetScript("OnEnter", function(self) W.Recolor(self, C.field); fs:SetTextColor(rgb(C.bright)) end)
	button:SetScript("OnLeave", function(self) W.Recolor(self, C.window); fs:SetTextColor(rgb(C.muted)) end)
	button:SetScript("OnClick", onClick)
	return button
end

--------------------------------------------------------------------------------
-- Selection menu: exactly one popup for the whole addon
--------------------------------------------------------------------------------
-- Selection rows open this menu instead of cycling one step per click, which is workable
-- for two values and unusable for a font list. One menu object and one click-catcher are
-- created for the whole window, so two menus can never appear: opening another selection
-- re-anchors and reuses the same frame. Picking a value, ESC, a click anywhere else, or
-- hiding the settings window closes it.

local MENU_ROW_HEIGHT = 26
local MENU_MAX_ROWS = 9
local MENU_PAD = 4

local menu, catcher
local menuRows = {}
local menuState = { options = {}, selected = nil, onPick = nil, anchor = nil, offset = 0 }

local function visibleMenuRows()
	return math.min(#menuState.options, MENU_MAX_ROWS)
end

local function hideMenu()
	if NS.libAnimate and menu then NS.libAnimate:Stop(menu) end
	if menu then menu:Hide() end
	if catcher then catcher:Hide() end
end
W.CloseSelect = hideMenu

local function renderMenu()
	if not menu then return end
	local first = menuState.offset + 1

	for index, row in ipairs(menuRows) do
		local option = menuState.options[first + index - 1]
		if option then
			row.option = option
			row.label:SetText(option.text or tostring(option.value))
			row.label:ClearAllPoints()
			row.label:SetPoint("LEFT", option.swatch and 32 or 12, 0)

			if option.swatch then
				local red, green, blue = NS.hexToRGB(option.swatch)
				row.swatch:SetVertexColor(red, green, blue)
				row.swatch:Show()
			else
				row.swatch:Hide()
			end

			if option.value == menuState.selected then row.mark:Show() else row.mark:Hide() end
			W.Recolor(row, C.window)
			row.label:SetTextColor(rgb(C.text))
			row:Show()
		else
			row.option = nil
			row:Hide()
		end
	end
end

local function ensureMenu()
	if menu then return end

	catcher = CreateFrame("Button", nil, UIParent)
	catcher:SetAllPoints(UIParent)
	catcher:SetFrameStrata("FULLSCREEN_DIALOG")
	catcher:RegisterForClicks("AnyUp")
	catcher:SetScript("OnClick", hideMenu)
	catcher:Hide()

	menu = CreateFrame("Frame", "NameplateSCTSelectMenu", UIParent)
	menu:SetFrameStrata("FULLSCREEN_DIALOG")
	menu:SetFrameLevel(30)
	menu:SetClampedToScreen(true)
	menu:EnableMouseWheel(true)
	menu:Hide()
	W.Panel(menu, C.window, C.edge)

	-- Exposed for the harness: it asserts there is one menu and one catcher, ever.
	NS.selectMenu = menu
	NS.selectCatcher = catcher

	for index = 1, MENU_MAX_ROWS do
		local row = CreateFrame("Button", nil, menu)
		row:SetHeight(MENU_ROW_HEIGHT)
		row:SetPoint("TOPLEFT", 1, -MENU_PAD - (index - 1) * MENU_ROW_HEIGHT)
		row:SetPoint("TOPRIGHT", -1, -MENU_PAD - (index - 1) * MENU_ROW_HEIGHT)
		W.Panel(row, C.window, nil)

		local swatch = row:CreateTexture(nil, "ARTWORK")
		swatch:SetSize(12, 12)
		swatch:SetPoint("LEFT", 12, 0)
		swatch:SetTexture(WHITE)
		swatch:Hide()
		row.swatch = swatch

		local mark = row:CreateTexture(nil, "ARTWORK")
		mark:SetWidth(2)
		mark:SetPoint("TOPLEFT", 0, 0)
		mark:SetPoint("BOTTOMLEFT", 0, 0)
		mark:SetColorTexture(rgb(C.accent))
		mark:Hide()
		row.mark = mark

		local label = row:CreateFontString(nil, "OVERLAY")
		W.SetFont(label, "regular", 13)
		label:SetPoint("LEFT", 12, 0)
		label:SetPoint("RIGHT", -10, 0)
		label:SetJustifyH("LEFT")
		label:SetWordWrap(false)
		label:SetTextColor(rgb(C.text))
		row.label = label

		row:SetScript("OnEnter", function(self)
			W.Recolor(self, C.fieldHover)
			self.label:SetTextColor(rgb(C.bright))
		end)
		row:SetScript("OnLeave", function(self)
			W.Recolor(self, C.window)
			self.label:SetTextColor(rgb(C.text))
		end)
		row:SetScript("OnClick", function(self)
			if not self.option then return end
			local pick = menuState.onPick
			local value = self.option.value
			hideMenu()
			if pick then pick(value) end
		end)
		menuRows[index] = row
	end

	-- Exposed for the harness: it proves a second selection reuses these rows.
	NS.selectMenuRows = menuRows

	menu:SetScript("OnMouseWheel", function(_, delta)
		local maximum = math.max(0, #menuState.options - MENU_MAX_ROWS)
		menuState.offset = math.max(0, math.min(maximum, menuState.offset - delta))
		renderMenu()
	end)
	menu:SetScript("OnHide", function() if catcher then catcher:Hide() end end)
end

---@param anchor Frame
---@param options table
---@param selected any
---@param onPick function
function W.OpenSelect(anchor, options, selected, onPick)
	ensureMenu()
	menuState.options = options or {}
	menuState.selected = selected
	menuState.onPick = onPick
	menuState.anchor = anchor
	menuState.offset = 0

	for index, option in ipairs(menuState.options) do
		if option.value == selected then
			if index > MENU_MAX_ROWS then menuState.offset = index - MENU_MAX_ROWS end
			break
		end
	end

	local width = math.max(180, (anchor and anchor:GetWidth()) or 180)
	-- Measure with a real font string: byte length (#text) overestimates CJK labels ~3x
	-- and truncates them at the cap. Fall back to a byte estimate only if measuring fails.
	for _, option in ipairs(menuState.options) do
		local text = option.text or tostring(option.value)
		local measured
		if menuRows and menuRows[1] and menuRows[1].label then
			local label = menuRows[1].label
			local ok, value = pcall(function()
				label:SetText(text)
				return label:GetStringWidth()
			end)
			if ok and type(value) == "number" and value > 0 then measured = value end
		end
		local estimated = measured
			and (math.ceil(measured) + (option.swatch and 52 or 34))
			or (math.ceil(#text * 7) + (option.swatch and 44 or 26))
		if estimated > width then width = estimated end
	end
	if width > 360 then width = 360 end
	menu:SetSize(width, visibleMenuRows() * MENU_ROW_HEIGHT + MENU_PAD * 2)
	menu:ClearAllPoints()
	if anchor then menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4) end

	renderMenu()
	catcher:Show()
	menu:Show()
	if menu.Raise then menu:Raise() end
	if NS.libAnimate and anchor then
		NS.libAnimate:Animate(menu, "nsctUiMenuIn", { duration = 0.12, distance = 6 })
	end
end

---@return boolean
function W.IsSelectOpen()
	return menu ~= nil and menu:IsShown()
end

--------------------------------------------------------------------------------
-- Row enablement
--------------------------------------------------------------------------------
-- A row whose parent option is off greys out and stops taking clicks, instead of quietly
-- writing a setting nothing reads.

local function refreshEnabledState(control)
	local predicate = control.enabledPredicate
	local enabled = (not predicate) or predicate() and true or false
	control:SetAlpha(enabled and 1 or 0.4)
	if control.Enable and control.Disable then
		if enabled then control:Enable() else control:Disable() end
	end
	control.isDisabled = not enabled
	return enabled
end
W.RefreshEnabled = refreshEnabledState

-- Background highlight for a settings row, so the whole line reads as one control.
local function rowHover(row)
	local fill = row:CreateTexture(nil, "BACKGROUND")
	fill:SetAllPoints(row)
	fill:SetColorTexture(rgb(C.hover))
	fill:SetAlpha(0.55)
	fill:Hide()
	row:EnableMouse(true)
	row:SetScript("OnEnter", function() fill:Show() end)
	row:SetScript("OnLeave", function() fill:Hide() end)

	-- A hairline under every row: on a 1200px surface the eye needs the separation.
	local rule = row:CreateTexture(nil, "ARTWORK")
	rule:SetHeight(1)
	rule:SetColorTexture(rgb(C.line))
	rule:SetAlpha(0.6)
	rule:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
	rule:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)

	return fill
end

--------------------------------------------------------------------------------
-- Switch (toggle)
--------------------------------------------------------------------------------

function W.Switch(parent, get, set, tooltip)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(44, 22)
	W.Panel(button, C.switchOff, C.edge)

	local knob = button:CreateTexture(nil, "ARTWORK")
	knob:SetSize(16, 16)
	knob:SetTexture(WHITE)
	knob:SetVertexColor(rgb(C.knobOff))
	button.knob = knob

	-- The knob slides instead of teleporting: knobT is 0 (off) .. 1 (on) and the knob is
	-- always LEFT-anchored at lerp(3, 25, knobT) -- 44px switch, 3px inset, 16px knob.
	-- State lives on the button, so a click animates through OnUpdate and stops itself.
	button.knobT = 0
	button.knobTarget = 0

	local function placeKnob(btn)
		local t = btn.knobT or 0
		btn.knob:ClearAllPoints()
		btn.knob:SetPoint("LEFT", btn, "LEFT", 3 + 22 * t, 0)
	end
	placeKnob(button)

	function button:Refresh()
		local on = get() and true or false
		self.on = on
		self.knobTarget = on and 1 or 0
		W.Recolor(self, on and C.accent or C.switchOff)
		self.knob:SetVertexColor(rgb(on and C.knobOn or C.knobOff))
		placeKnob(self)
		if (self.knobT or 0) ~= self.knobTarget then
			self:SetScript("OnUpdate", function(btn, elapsed)
				-- A zero-length tick (first frame, paused driver) settles instantly instead
				-- of spinning forever without ever reaching the target.
				if not elapsed or elapsed <= 0 then
					btn.knobT = btn.knobTarget
				else
					local step = elapsed / 0.12
					if btn.knobT < btn.knobTarget then
						btn.knobT = math.min(btn.knobTarget, btn.knobT + step)
					elseif btn.knobT > btn.knobTarget then
						btn.knobT = math.max(btn.knobTarget, btn.knobT - step)
					end
				end
				placeKnob(btn)
				if btn.knobT == btn.knobTarget then btn:SetScript("OnUpdate", nil) end
			end)
		end
		refreshEnabledState(self)
	end

	button:SetScript("OnClick", function(self)
		if self.isDisabled then return end
		set(not (get() and true or false))
		self:Refresh()
	end)
	button:SetScript("OnEnter", function(self)
		if self.tooltip then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.tooltip, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	button.tooltip = tooltip
	return button
end

-- A labelled row with the switch on the right.
function W.ToggleRow(parent, y, label, get, set, width, tooltip, isEnabled)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(width, 44)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
	rowHover(row)

	local fs = W.Text(row, label, 0, 0, width - 60, "medium", 14, C.text)
	fs:ClearAllPoints()
	fs:SetPoint("LEFT", row, "LEFT", 0, 0)

	local switch = W.Switch(row, get, set, tooltip)
	switch:SetPoint("RIGHT", row, "RIGHT", 0, 0)
	switch.enabledPredicate = isEnabled
	switch:Refresh()

	return row, switch
end

--------------------------------------------------------------------------------
-- Slider
--------------------------------------------------------------------------------

---@param defaultValue number? Schema default for this path; enables the modified dot and right-click reset.
function W.SliderRow(parent, y, label, minValue, maxValue, step, get, set, width, formatter, isEnabled, defaultValue)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(width, 52)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
	rowHover(row)

	local fs = W.Text(row, label, nil, 0, width - 150, "medium", 14, C.text)
	fs:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 8)

	local sliderWidth = width - 8
	local slider = CreateFrame("Slider", nil, row)
	slider:SetOrientation("HORIZONTAL")
	slider:SetSize(sliderWidth, 14)
	slider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 6)
	slider:SetMinMaxValues(minValue, maxValue)
	slider:SetValueStep(step)
	pcall(slider.SetObeyStepOnDrag, slider, true)

	-- Progress-bar shell: the same ring-and-inset painting W.Panel uses, so the track
	-- reads as a bar with an edge instead of a flat field behind the thumb.
	local trackRing = slider:CreateTexture(nil, "BACKGROUND", nil, 0)
	trackRing:SetAllPoints(slider)
	trackRing:SetTexture(WHITE)
	trackRing:SetVertexColor(rgb(C.edge))

	local track = slider:CreateTexture(nil, "BACKGROUND", nil, 1)
	track:SetPoint("TOPLEFT", slider, "TOPLEFT", 1, -1)
	track:SetPoint("BOTTOMRIGHT", slider, "BOTTOMRIGHT", -1, 1)
	track:SetTexture(WHITE)
	track:SetVertexColor(rgb(C.field))

	-- Progress fill inside the track, with a gloss line along its top. Textures, not a
	-- StatusBar: the slider keeps its own value semantics for the harness and the client.
	-- The fill spans the bar's inner height and the thumb is logo white, so the filled
	-- length reads at a glance instead of hiding behind an accent-coloured thumb.
	local fill = slider:CreateTexture(nil, "ARTWORK")
	fill:SetHeight(10)
	fill:SetTexture(WHITE)
	fill:SetVertexColor(rgb(C.accent))
	fill:SetPoint("LEFT", slider, "LEFT", 2, 0)

	local gloss = slider:CreateTexture(nil, "ARTWORK")
	gloss:SetHeight(3)
	gloss:SetTexture(WHITE)
	gloss:SetVertexColor(1, 1, 1, 0.3)
	gloss:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, -1)

	local thumb = slider:CreateTexture(nil, "OVERLAY")
	thumb:SetSize(10, 20)
	thumb:SetTexture(WHITE)
	thumb:SetVertexColor(rgb(C.bright))
	slider:SetThumbTexture(thumb)

	-- Fill states: accent at rest, the T amber on hover, the deeper C orange while
	-- dragging. The white thumb stays in all three, so bar and handle never merge.
	local fillHovered = false
	local fillDragging = false
	local function paintFill()
		local color = C.accent
		if fillDragging then color = C.accentDown
		elseif fillHovered then color = C.accentHover end
		fill:SetVertexColor(rgb(color))
	end

	-- The value is an editable field, not a label: type a number, press Enter, done.
	local valueBox = CreateFrame("EditBox", nil, row)
	valueBox:SetSize(62, 22)
	valueBox:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, 9)
	valueBox:SetAutoFocus(false)
	W.SetFont(valueBox, "medium", 13)
	valueBox:SetTextColor(rgb(C.muted))
	valueBox:SetTextInsets(6, 6, 0, 0)
	valueBox:SetJustifyH("RIGHT")
	W.Panel(valueBox, C.field, C.edge)
	-- Exposed like SelectRow's valueText: the harness drives typed entry through it.
	slider.valueBox = valueBox

	-- Shown when the value differs from its schema default.
	local dot = row:CreateTexture(nil, "ARTWORK")
	dot:SetSize(6, 6)
	dot:SetTexture(WHITE)
	dot:SetVertexColor(rgb(C.accent))
	dot:SetPoint("RIGHT", valueBox, "LEFT", -6, 0)
	dot:Hide()

	local editing = false
	local cancelEdit = false

	local function snapValue(value)
		return math.floor(value / step + 0.5) * step
	end

	local function updateFill(value)
		local ratio = 0
		if maxValue > minValue then ratio = (value - minValue) / (maxValue - minValue) end
		if ratio < 0 then ratio = 0 elseif ratio > 1 then ratio = 1 end
		local fillWidth = math.max(0, (sliderWidth - 4) * ratio)
		fill:SetWidth(fillWidth)
		gloss:SetWidth(fillWidth)
	end

	local function updateModified(value)
		local modified = false
		if defaultValue ~= nil then
			modified = math.abs(snapValue(value) - defaultValue) > 0.000001
		end
		if modified then dot:Show() else dot:Hide() end
	end

	local function show(value)
		updateFill(value)
		updateModified(value)
		-- Never overwrite what the player is typing; Refresh runs on every change elsewhere.
		if not editing then
			valueBox:SetText(formatter and formatter(value) or tostring(value))
		end
	end

	-- One commit path for typing, the wheel and right-click reset: clamp, snap exactly
	-- as OnValueChanged does, then write under the updating guard so the programmatic
	-- SetValue back into the slider cannot re-enter set().
	local function commitValue(value)
		-- Gated rows (combat-log-only, client-only, dependent toggles) must stay
		-- unwritable by typing too, not only by dragging: the box is disabled below
		-- and every commit path funnels through here.
		if slider.isDisabled then return end
		if type(value) ~= "number" then return end
		if value < minValue then value = minValue end
		if value > maxValue then value = maxValue end
		value = snapValue(value)
		if slider.updating then return end
		slider.updating = true
		slider:SetValue(value)
		set(value)
		slider.updating = false
		show(value)
	end

	slider:SetScript("OnValueChanged", function(self, value)
		value = snapValue(value)
		show(value)
		if slider.updating or slider.isDisabled then return end
		slider.updating = true
		set(value)
		slider.updating = false
	end)

	slider:EnableMouseWheel(true)
	slider:SetScript("OnMouseWheel", function(self, delta)
		if self.isDisabled then return end
		local multiplier = 1
		if type(_G.IsShiftKeyDown) == "function" and _G.IsShiftKeyDown() then multiplier = 5 end
		commitValue((tonumber(get()) or minValue) + (delta or 0) * step * multiplier)
	end)

	slider:SetScript("OnMouseDown", function(self, button)
		if button == "LeftButton" then
			if not self.isDisabled then
				fillDragging = true
				paintFill()
			end
			return
		end
		if button ~= "RightButton" then return end
		if defaultValue == nil or self.isDisabled then return end
		commitValue(defaultValue)
		self:Refresh()
	end)

	slider:SetScript("OnMouseUp", function()
		if fillDragging then
			fillDragging = false
			paintFill()
		end
	end)

	slider:SetScript("OnEnter", function(self)
		if self.isDisabled then return end
		fillHovered = true
		paintFill()
	end)

	slider:SetScript("OnLeave", function()
		fillHovered = false
		paintFill()
	end)

	local function commitBox()
		local cleaned = tostring(valueBox:GetText() or ""):gsub("[^%d%.%-]", "")
		local num = tonumber(cleaned)
		if num == nil then
			show(get() or minValue)
			return
		end
		commitValue(num)
		show(get() or minValue)
	end

	valueBox:SetScript("OnEditFocusGained", function(self)
		editing = true
		if self._ring then self._ring:SetVertexColor(rgb(C.accent)) end
	end)
	valueBox:SetScript("OnEditFocusLost", function(self)
		editing = false
		if self._ring then self._ring:SetVertexColor(rgb(C.edge)) end
		if cancelEdit then
			cancelEdit = false
			show(get() or minValue)
			return
		end
		commitBox()
	end)
	valueBox:SetScript("OnEnterPressed", function(self)
		commitBox()
		self:ClearFocus()
	end)
	valueBox:SetScript("OnEscapePressed", function(self)
		cancelEdit = true
		self:ClearFocus()
		show(get() or minValue)
	end)

	function slider:Refresh()
		-- A saved value outside the range (older profile, hand-edited variables) clamps
		-- here, so the fill, the box and the slider all agree instead of showing 500/200.
		local current = get()
		if type(current) ~= "number" then current = defaultValue or minValue end
		if current < minValue then current = minValue end
		if current > maxValue then current = maxValue end
		self.updating = true
		self:SetValue(current)
		self.updating = false
		show(current)
		refreshEnabledState(self)
		-- The typed value obeys the same gate as the dragger, dimmed the same way.
		refreshEnabledState(valueBox)
	end

	slider.enabledPredicate = isEnabled
	valueBox.enabledPredicate = isEnabled
	slider:Refresh()
	return row, slider
end

--------------------------------------------------------------------------------
-- Select row (opens the shared menu above)
--------------------------------------------------------------------------------

function W.SelectRow(parent, y, label, options, get, set, width, isEnabled)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(width, 44)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
	rowHover(row)

	local buttonWidth = math.max(180, math.min(width - 150, math.max(math.floor(width * 0.52), 260)))
	local labelWidth = math.max(80, width - buttonWidth - 12)
	do
		local labelText = W.Text(row, label, 0, 0, labelWidth, "medium", 14, C.text)
		labelText:ClearAllPoints()
		labelText:SetPoint("LEFT", row, "LEFT", 0, 0)
	end

	local button = CreateFrame("Button", nil, row)
	button:SetSize(buttonWidth, 30)
	button:SetPoint("RIGHT", row, "RIGHT", 0, 0)
	W.Panel(button, C.field, C.edge)

	local valueText = button:CreateFontString(nil, "OVERLAY")
	W.SetFont(valueText, "medium", 13)
	valueText:SetPoint("LEFT", 10, 0)
	valueText:SetPoint("RIGHT", -24, 0)
	valueText:SetJustifyH("LEFT")
	valueText:SetWordWrap(false)
	valueText:SetTextColor(rgb(C.text))
	button.valueText = valueText

	local chevron = button:CreateTexture(nil, "OVERLAY")
	chevron:SetSize(10, 6)
	chevron:SetPoint("RIGHT", -8, 0)
	chevron:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
	chevron:SetVertexColor(rgb(C.muted))

	local function currentText()
		local value = get()
		for _, entry in ipairs(options) do
			if entry.value == value then return entry.text or tostring(value) end
		end
		return tostring(value)
	end

	function button:Refresh()
		valueText:SetText(currentText())
		refreshEnabledState(self)
	end

	button.enabledPredicate = isEnabled
	button:Refresh()

	button:SetScript("OnClick", function(self)
		if self.isDisabled then return end
		-- Clicking the row whose menu is already open closes it; anything else reuses the
		-- one menu and re-anchors it instead of opening a second popup.
		if menu and menu:IsShown() and menuState.anchor == self then
			hideMenu()
			return
		end
		W.OpenSelect(self, options, get(), function(value)
			set(value)
			self:Refresh()
		end)
	end)
	button:SetScript("OnEnter", function(self)
		if not self.isDisabled then W.Recolor(self, C.fieldHover) end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(tr("Click to choose"), 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function(self)
		if not self.isDisabled then W.Recolor(self, C.field) end
		GameTooltip:Hide()
	end)
	return row, button
end

--------------------------------------------------------------------------------
-- Edit box
--------------------------------------------------------------------------------

function W.EditRow(parent, y, label, get, set, width, onCommit, isEnabled)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(width, 52)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
	rowHover(row)

	local fs = W.Text(row, label, nil, 0, width, "medium", 14, C.text)
	fs:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 6)

	local box = CreateFrame("EditBox", nil, row)
	box:SetSize(width - 8, 28)
	box:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2)
	box:SetAutoFocus(false)
	W.SetFont(box, "regular", 13)
	box:SetTextColor(rgb(C.text))
	box:SetTextInsets(8, 8, 0, 0)
	box:SetMaxLetters(4096)
	W.Panel(box, C.field, C.edge)

	local function commit(value)
		if onCommit and not onCommit(value) then
			-- Invalid input: keep focus, flag the field red, leave the profile untouched.
			if box._ring then box._ring:SetVertexColor(rgb(C.red)) end
			return false
		end
		if box._ring then box._ring:SetVertexColor(rgb(C.edge)) end
		set(value)
		return true
	end

	box:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
		if box._ring then box._ring:SetVertexColor(rgb(C.edge)) end
		self:SetText(get() or "")
	end)
	box:SetScript("OnEnterPressed", function(self)
		if commit(self:GetText() or "") then self:ClearFocus() end
	end)
	box:SetScript("OnEditFocusLost", function(self)
		if self:GetText() ~= (get() or "") then commit(self:GetText() or "") end
	end)
	box:SetScript("OnEditFocusGained", function(self)
		if box._ring then box._ring:SetVertexColor(rgb(C.accent)) end
	end)

	function box:Refresh()
		self:SetText(get() or "")
		if self._ring then self._ring:SetVertexColor(rgb(C.edge)) end
		refreshEnabledState(self)
	end
	box.enabledPredicate = isEnabled
	box:Refresh()

	return row, box
end

--------------------------------------------------------------------------------
-- Multi-line text box
--------------------------------------------------------------------------------
-- A bare multi-line EditBox draws outside its own bounds and can swallow clicks meant
-- for the page below. A native ScrollFrame clips the edit box to the box bounds, so long
-- exported, imported or filtered blocks stay inside and the rest of the page remains
-- clickable.

---@param parent Frame
---@param x number
---@param y number
---@param width number
---@param height number
---@param fontRole string?
---@param fontSize number?
---@return EditBox box
function W.MultiLineBox(parent, x, y, width, height, fontRole, fontSize)
	local scroll = CreateFrame("ScrollFrame", nil, parent)
	scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
	scroll:SetSize(width, height)
	scroll:EnableMouseWheel(true)
	if scroll.SetClipsChildren then scroll:SetClipsChildren(true) end

	local box = CreateFrame("EditBox", nil, scroll)
	box:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
	-- The scroll child must be at least as tall as its content or the ScrollFrame has
	-- nothing to scroll (sizing it to the viewport was the old bug: range stayed 0).
	-- Grow on text change and refresh the scroll range so long blocks remain reachable.
	box:SetSize(width, height)
	box:SetMultiLine(true)
	box:SetAutoFocus(false)
	box:SetMaxLetters(65535)
	W.SetFont(box, fontRole or "regular", fontSize or 12)
	box:SetTextInsets(8, 8, 6, 6)
	box:SetTextColor(C.text[1], C.text[2], C.text[3])
	W.Panel(box, C.field, C.edge)
	box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	scroll:SetScrollChild(box)
	box.scrollFrame = scroll

	local function refreshScrollRange()
		local text = box:GetText() or ""
		local lines = 1
		for _ in text:gmatch("\n") do lines = lines + 1 end
		-- ~15px per 12px line (insets included); never shrink below the viewport.
		local needed = math.max(height, lines * 15 + 12)
		if box:GetHeight() ~= needed then box:SetHeight(needed) end
		if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
	end
	box:SetScript("OnTextChanged", refreshScrollRange)
	box.RefreshScrollRange = refreshScrollRange
	refreshScrollRange()
	return box
end

--------------------------------------------------------------------------------
-- Colour row: the hex field plus a swatch that opens the preset palette
--------------------------------------------------------------------------------
-- The palette is the same single menu the other selectors use, so there is still exactly
-- one popup in the addon; picking a swatch writes the hex value directly.

local COLOUR_PRESETS = {
	{ value = "ffffff", text = tr("White"), rawText = "White", swatch = "ffffff" },
	{ value = "c0c0c0", text = tr("Silver"), rawText = "Silver", swatch = "c0c0c0" },
	{ value = "808080", text = tr("Grey"), rawText = "Grey", swatch = "808080" },
	{ value = "404040", text = tr("Dark grey"), rawText = "Dark grey", swatch = "404040" },
	{ value = "000000", text = tr("Black"), rawText = "Black", swatch = "000000" },
	{ value = "e74c3c", text = tr("Crimson"), rawText = "Crimson", swatch = "e74c3c" },
	{ value = "ff0000", text = tr("Red"), rawText = "Red", swatch = "ff0000" },
	{ value = "ff8000", text = tr("Orange"), rawText = "Orange", swatch = "ff8000" },
	{ value = "ff8d0a", text = tr("NameplateSCT orange"), rawText = "NameplateSCT orange", swatch = "ff8d0a" },
	{ value = "f1c40f", text = tr("Gold"), rawText = "Gold", swatch = "f1c40f" },
	{ value = "ffff00", text = tr("Yellow"), rawText = "Yellow", swatch = "ffff00" },
	{ value = "80ff00", text = tr("Lime"), rawText = "Lime", swatch = "80ff00" },
	{ value = "2ecc71", text = tr("Emerald"), rawText = "Emerald", swatch = "2ecc71" },
	{ value = "00ff00", text = tr("Green"), rawText = "Green", swatch = "00ff00" },
	{ value = "1abc9c", text = tr("Teal"), rawText = "Teal", swatch = "1abc9c" },
	{ value = "00ffff", text = tr("Cyan"), rawText = "Cyan", swatch = "00ffff" },
	{ value = "0080ff", text = tr("Sky"), rawText = "Sky", swatch = "0080ff" },
	{ value = "0000ff", text = tr("Blue"), rawText = "Blue", swatch = "0000ff" },
	{ value = "9b59b6", text = tr("Amethyst"), rawText = "Amethyst", swatch = "9b59b6" },
	{ value = "8000ff", text = tr("Purple"), rawText = "Purple", swatch = "8000ff" },
	{ value = "ff00ff", text = tr("Magenta"), rawText = "Magenta", swatch = "ff00ff" },
	{ value = "ff0080", text = tr("Pink"), rawText = "Pink", swatch = "ff0080" },
	{ value = "c69c6d", text = tr("Tan"), rawText = "Tan", swatch = "c69c6d" },
	{ value = "8b4513", text = tr("Brown"), rawText = "Brown", swatch = "8b4513" },
}
W.COLOUR_PRESETS = COLOUR_PRESETS

function W.ColourRow(parent, y, label, get, set, width, onCommit, isEnabled)
	local row, box = W.EditRow(parent, y, label, get, set, width, onCommit, isEnabled)

	local swatch = CreateFrame("Button", nil, row)
	swatch:SetSize(22, 22)
	swatch:SetPoint("RIGHT", row, "RIGHT", -2, 9)
	W.Panel(swatch, C.field, C.edge)

	local fill = swatch:CreateTexture(nil, "ARTWORK")
	fill:SetAllPoints(swatch)
	fill:SetTexture(WHITE)

	box:SetWidth(width - 36)

	local function paint()
		local hex = tostring(get() or "ffffff"):gsub("#", "")
		local red, green, blue = NS.hexToRGB(hex)
		fill:SetVertexColor(red, green, blue)
	end

	function swatch:Refresh()
		paint()
		refreshEnabledState(self)
	end

	swatch:SetScript("OnClick", function(self)
		if self.isDisabled then return end
		W.OpenSelect(self, COLOUR_PRESETS, tostring(get() or ""):gsub("#", ""):lower(),
			function(value)
				set(value)
				paint()
				if box.Refresh then box:Refresh() end
			end)
	end)
	swatch:SetScript("OnEnter", function(self)
		W.Recolor(self, C.fieldHover)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(tr("Pick a colour, or type a hex value below"), 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	swatch:SetScript("OnLeave", function(self)
		W.Recolor(self, C.field)
		GameTooltip:Hide()
	end)

	paint()
	swatch:Refresh()
	return row, box, swatch
end

--------------------------------------------------------------------------------
-- Image
--------------------------------------------------------------------------------

function W.Image(parent, path, width, height, x, y)
	local texture = parent:CreateTexture(nil, "ARTWORK")
	texture:SetSize(width, height)
	if x then texture:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y) end
	texture:SetTexture(path)
	texture:SetTexCoord(0, 1, 0, 1)
	return texture
end

--------------------------------------------------------------------------------
-- Scrolling page
--------------------------------------------------------------------------------
-- The settings surface outgrew one screen, so every page scrolls. The wheel drives it
-- and a slim gold thumb reports the position; no Blizzard scroll template, so the page
-- looks the same on every client.

function W.ScrollPage(parent, width, height)
	local viewport = CreateFrame("Frame", nil, parent)
	viewport:SetSize(width, height)
	viewport:SetClampedToScreen(false)
	-- Children draw outside their parent unless the frame clips them, so a scrolled page
	-- would spill rows past the bottom of the window. Clipping is what makes the viewport a
	-- viewport.
	if viewport.SetClipsChildren then viewport:SetClipsChildren(true) end

	local content = CreateFrame("Frame", nil, viewport)
	content:SetPoint("TOPLEFT", viewport, "TOPLEFT", 0, 0)
	content:SetSize(width - 12, 1)

	local state = { offset = 0, contentHeight = 0 }

	local track = viewport:CreateTexture(nil, "BACKGROUND")
	track:SetWidth(4)
	track:SetColorTexture(rgb(C.field))
	track:SetAlpha(0.9)
	track:SetPoint("TOPRIGHT", viewport, "TOPRIGHT", 0, 0)
	track:SetPoint("BOTTOMRIGHT", viewport, "BOTTOMRIGHT", 0, 0)

	-- The thumb is a frame so it can be dragged; a texture alone takes no mouse input.
	local thumb = CreateFrame("Frame", nil, viewport)
	thumb:SetWidth(4)
	thumb:EnableMouse(true)
	local thumbFill = thumb:CreateTexture(nil, "ARTWORK")
	thumbFill:SetAllPoints(thumb)
	thumbFill:SetColorTexture(rgb(C.accent))
	thumb:SetPoint("TOPRIGHT", viewport, "TOPRIGHT", 0, 0)
	thumb:Hide()

	local function clamp()
		local maximum = math.max(0, state.contentHeight - height)
		if state.offset < 0 then state.offset = 0 end
		if state.offset > maximum then state.offset = maximum end
		return maximum
	end

	local function apply()
		local maximum = clamp()
		content:ClearAllPoints()
		content:SetPoint("TOPLEFT", viewport, "TOPLEFT", 0, state.offset)

		if maximum <= 0 or state.contentHeight <= 0 then
			thumb:Hide()
			return
		end

		local thumbHeight = math.max(32, height * (height / state.contentHeight))
		local travel = height - thumbHeight
		local startY = -travel * (state.offset / maximum)

		thumb:Show()
		thumb:SetHeight(thumbHeight)
		thumb:ClearAllPoints()
		thumb:SetPoint("TOPRIGHT", viewport, "TOPRIGHT", 0, startY)
	end


	local dragging = false
	local dragStartCursorY = 0
	local dragStartOffset = 0

	thumb:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		if type(_G.GetCursorPosition) ~= "function" then return end
		local _, cursorY = _G.GetCursorPosition()
		if type(cursorY) ~= "number" then return end
		dragging = true
		dragStartCursorY = cursorY
		dragStartOffset = state.offset
		self:SetScript("OnUpdate", function(thmb)
			-- Releasing outside the thumb still ends the drag next tick.
			if type(_G.IsMouseButtonDown) == "function" and not _G.IsMouseButtonDown("LeftButton") then
				dragging = false
				thmb:SetScript("OnUpdate", nil)
				return
			end
			if not dragging then return end
			if type(_G.GetCursorPosition) ~= "function" then return end
			local _, currentY = _G.GetCursorPosition()
			if type(currentY) ~= "number" then return end
			local maximum = math.max(0, state.contentHeight - height)
			if maximum <= 0 then return end
			local thumbHeight = math.max(32, height * (height / state.contentHeight))
			local travel = height - thumbHeight
			if travel <= 0 then return end
			local scale = 1
			if thmb.GetEffectiveScale then
				local ok, effective = pcall(thmb.GetEffectiveScale, thmb)
				if ok and type(effective) == "number" and effective > 0 then scale = effective end
			end
			-- Cursor Y grows upward, so dragging down (a smaller Y) scrolls further down.
			local cursorDelta = (dragStartCursorY - currentY) / scale
			state.offset = dragStartOffset + cursorDelta * (maximum / travel)
			apply()
		end)
	end)
	thumb:SetScript("OnMouseUp", function(self)
		dragging = false
		self:SetScript("OnUpdate", nil)
	end)

	viewport:EnableMouseWheel(true)
	viewport:SetScript("OnMouseWheel", function(_, delta)
		-- Positive delta is a wheel-up notch, which scrolls toward the top of the page.
		state.offset = state.offset - (delta or 0) * 60
		apply()
	end)

	function viewport:SetContentHeight(total)
		state.contentHeight = math.max(0, total)
		apply()
	end

	function viewport:ResetScroll()
		state.offset = 0
		apply()
	end

	viewport.content = content
	viewport.thumb = thumb
	return viewport
end
