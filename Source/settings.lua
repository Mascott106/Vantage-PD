import "CoreLibs/graphics"
import "navsound"

local gfx <const> = playdate.graphics

local SAVE_FILE <const> = "settings"
local SCREEN_WIDTH <const> = 400
-- Letters are 26px tall with the tails on p and y, so this leaves room around the highlight
local ROW_HEIGHT <const> = 32
local FIRST_ROW_Y <const> = 36
local ROWS_VISIBLE <const> = 5 -- any more than this and it scrolls
local HIGHLIGHT_X <const> = 22 -- leaves space on the right for the scroll arrows
local HIGHLIGHT_PADDING <const> = 10
local MARGIN <const> = 20
local HINT_Y <const> = 206

-- Want another setting? Add a default here and a row below, then read it with Settings.get
local values = {
	darkMode = false,
	dice3D = true,
	varyPitch = true,
	navSounds = true,
	shakeToRoll = false,
	rememberDie = true,
	rollHistory = 0,
}

local rows = {
	{key = "darkMode", label = "Dark mode", values = {false, true}, names = {"Off", "On"}},
	{key = "dice3D", label = "Dice", values = {true, false}, names = {"3D", "2D"}},
	{key = "rollHistory", label = "Roll history", values = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9}, names = {"0", "1", "2", "3", "4", "5", "6", "7", "8", "9"}},
	{key = "varyPitch", label = "Vary pitch", values = {false, true}, names = {"Off", "On"}},
	{key = "navSounds", label = "Navigation sounds", values = {false, true}, names = {"Off", "On"}},
	{key = "shakeToRoll", label = "Shake to roll", values = {false, true}, names = {"Off", "On"}},
	{key = "rememberDie", label = "Remember die", values = {false, true}, names = {"Off", "On"}},
	-- These have no values, so A opens them instead
	{key = "replayTutorial", label = "Replay tutorial", hint = "A: Start    B: Done"},
	{key = "credits", label = "Credits", hint = "A: View    B: Done"},
}

-- The README has the links for these
local credits <const> = {
	{"Coin sound", "Coin Flip by bone666138, CC BY 4.0"},
	{"", "(edited for the app)"},
	{"Dice sound", "D20 Rolling by SeanMPorio, CC0"},
	{"d20 art", "Twenty sided dice by wirelizard, CC0"},
	{"Font", "Roobert, Playdate SDK, CC BY 4.0"},
	{"Logo font", "League Spartan, SIL OFL"},
	{"", "by The League of Moveable Type"},
}
local CREDITS_Y <const> = 70
local CREDITS_LINE_HEIGHT <const> = 25
local CREDITS_VISIBLE <const> = 5 -- any more than this and it scrolls
local MAX_CREDITS_SCROLL <const> = math.max(0, #credits - CREDITS_VISIBLE)

local lastDie = nil
local tutorialDone = false
local selectedRow = 1
local rowScroll = 0 -- how many rows are hidden above the top
local isOpen = false
local showingCredits = false
local creditsScroll = 0 -- how many lines are hidden above the top

Settings = {
	onChange = nil, -- called with the key of whatever just changed
	onReplayTutorial = nil
}

local function valueIndex(row, value)
	for i, option in ipairs(row.values) do
		if option == value then return i end
	end
	return nil
end

local function setDisplayInverted(inverted)
	if playdate.display.getInverted() ~= inverted then
		playdate.display.setInverted(inverted)
	end
end

local function applyDisplay()
	setDisplayInverted(values.darkMode)
end

-- Shows the opposite of the dark mode setting without changing it
function Settings.previewDarkMode(flipped)
	setDisplayInverted(values.darkMode ~= (not not flipped))
end

function Settings.get(key)
	return values[key]
end

function Settings.set(key, value)
	if values[key] == value then return end
	values[key] = value
	NavSound.setEnabled(values.navSounds)
	applyDisplay()
	if Settings.onChange then
		Settings.onChange(key)
	end
end

function Settings.getLastDie()
	return lastDie
end

function Settings.needsTutorial()
	return not tutorialDone
end

-- Remember to save afterwards
function Settings.finishTutorial()
	tutorialDone = true
end

function Settings.save(dieName)
	lastDie = dieName or lastDie
	local data = {lastDie = lastDie, tutorialDone = tutorialDone}
	for key, value in pairs(values) do
		data[key] = value
	end
	playdate.datastore.write(data, SAVE_FILE)
end

function Settings.load()
	local saved = playdate.datastore.read(SAVE_FILE)
	if saved then
		-- Skip anything we don't recognize so an old or odd save can't break things
		for _, row in ipairs(rows) do
			if row.values and valueIndex(row, saved[row.key]) then
				values[row.key] = saved[row.key]
			end
		end
		lastDie = saved.lastDie
		-- Saves from before the tutorial don't have this, and those players know their way around
		tutorialDone = saved.tutorialDone ~= false
	end
	NavSound.setEnabled(values.navSounds)
	applyDisplay()
end

function Settings.isOpen()
	return isOpen
end

function Settings.open()
	selectedRow = 1
	rowScroll = 0
	showingCredits = false
	isOpen = true
	applyDisplay() -- the tutorial might be previewing dark mode
end

local function close()
	isOpen = false
	Settings.save()
end

local function changeSelected(step)
	local row = rows[selectedRow]
	if not row.values then return false end
	local index = valueIndex(row, values[row.key])
	values[row.key] = row.values[(index - 1 + step) % #row.values + 1]
	NavSound.setEnabled(values.navSounds)
	applyDisplay()
	if Settings.onChange then
		Settings.onChange(row.key)
	end
	if row.key ~= "varyPitch" then -- varyPitch previews the dice roll sound instead
		NavSound.confirm()
	end
	return true
end

-- Returns true if the menu state changed and needs a redraw
function Settings.update()
	if showingCredits then
		if playdate.buttonJustPressed(playdate.kButtonB) then
			showingCredits = false
			NavSound.back()
			return true
		elseif playdate.buttonJustPressed(playdate.kButtonUp) then
			local before = creditsScroll
			creditsScroll = math.max(creditsScroll - 1, 0)
			if creditsScroll ~= before then
				NavSound.move()
				return true
			end
			return false
		elseif playdate.buttonJustPressed(playdate.kButtonDown) then
			local before = creditsScroll
			creditsScroll = math.min(creditsScroll + 1, MAX_CREDITS_SCROLL)
			if creditsScroll ~= before then
				NavSound.move()
				return true
			end
			return false
		end
		return false
	end

	local changed = false
	if playdate.buttonJustPressed(playdate.kButtonB) then
		close()
		NavSound.back()
		changed = true
	elseif playdate.buttonJustPressed(playdate.kButtonA) and rows[selectedRow].key == "replayTutorial" then
		close()
		NavSound.confirm()
		if Settings.onReplayTutorial then
			Settings.onReplayTutorial()
		end
		changed = true
	elseif playdate.buttonJustPressed(playdate.kButtonA) and rows[selectedRow].key == "credits" then
		showingCredits = true
		creditsScroll = 0
		NavSound.confirm()
		changed = true
	elseif playdate.buttonJustPressed(playdate.kButtonUp) then
		selectedRow = (selectedRow - 2) % #rows + 1
		NavSound.move()
		changed = true
	elseif playdate.buttonJustPressed(playdate.kButtonDown) then
		selectedRow = selectedRow % #rows + 1
		NavSound.move()
		changed = true
	elseif playdate.buttonJustPressed(playdate.kButtonLeft) then
		changed = changeSelected(-1)
	elseif playdate.buttonJustPressed(playdate.kButtonRight) or playdate.buttonJustPressed(playdate.kButtonA) then
		changed = changeSelected(1)
	end

	-- Keep the selected row on screen
	rowScroll = math.max(math.min(rowScroll, selectedRow - 1), selectedRow - ROWS_VISIBLE)
	return changed
end

-- Little arrows on the right when there's more to see. Each y is the middle of the arrow
local function drawScrollArrows(hasMoreAbove, hasMoreBelow, topY, bottomY)
	local x = SCREEN_WIDTH - 10
	if hasMoreAbove then
		gfx.fillTriangle(x, topY - 4, x - 5, topY + 3, x + 5, topY + 3)
	end
	if hasMoreBelow then
		gfx.fillTriangle(x, bottomY + 4, x - 5, bottomY - 3, x + 5, bottomY - 3)
	end
end

local function drawCredits()
	gfx.drawTextAligned("Vantage PD", SCREEN_WIDTH / 2, 2, kTextAlignment.center)
	gfx.drawTextAligned("by Scott Mendenko", SCREEN_WIDTH / 2, 31, kTextAlignment.center)

	local smallFont = gfx.getSystemFont()
	for line = 1, math.min(CREDITS_VISIBLE, #credits) do
		local credit = credits[line + creditsScroll]
		local y = CREDITS_Y + (line - 1) * CREDITS_LINE_HEIGHT
		smallFont:drawText(credit[1], MARGIN, y)
		smallFont:drawTextAligned(credit[2], SCREEN_WIDTH - MARGIN, y, kTextAlignment.right)
	end

	local lastLineY = CREDITS_Y + (CREDITS_VISIBLE - 1) * CREDITS_LINE_HEIGHT
	drawScrollArrows(creditsScroll > 0, creditsScroll < MAX_CREDITS_SCROLL, CREDITS_Y + 8, lastLineY + 8)

	local hint = MAX_CREDITS_SCROLL > 0 and "Up/Down: Scroll    B: Back" or "B: Back"
	gfx.drawTextAligned(hint, SCREEN_WIDTH / 2, HINT_Y, kTextAlignment.center)
end

function Settings.draw(font)
	gfx.clear()
	if not font then return end
	gfx.setFont(font)
	gfx.setColor(gfx.kColorBlack)
	if showingCredits then
		drawCredits()
		return
	end

	gfx.drawTextAligned("Settings", SCREEN_WIDTH / 2, 2, kTextAlignment.center)

	-- Comes from pdxinfo, so there's nothing to update here for a new release
	local smallFont = gfx.getSystemFont()
	smallFont:drawTextAligned("v" .. playdate.metadata.version, SCREEN_WIDTH - MARGIN, 8, kTextAlignment.right)

	local textLeft = HIGHLIGHT_X + HIGHLIGHT_PADDING
	local textRight = SCREEN_WIDTH - textLeft
	for line = 1, math.min(ROWS_VISIBLE, #rows) do
		local i = line + rowScroll
		local row = rows[i]
		local y = FIRST_ROW_Y + (line - 1) * ROW_HEIGHT
		local valueText = row.values and row.names[valueIndex(row, values[row.key])] or ""
		if i == selectedRow then
			if row.values then
				valueText = "< " .. valueText .. " >"
			end
			gfx.fillRoundRect(HIGHLIGHT_X, y + 1, SCREEN_WIDTH - HIGHLIGHT_X * 2, ROW_HEIGHT - 1, 6)
			gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
		end
		gfx.drawText(row.label, textLeft, y)
		gfx.drawTextAligned(valueText, textRight, y, kTextAlignment.right)
		gfx.setImageDrawMode(gfx.kDrawModeCopy)
	end

	local lastRowY = FIRST_ROW_Y + (ROWS_VISIBLE - 1) * ROW_HEIGHT
	drawScrollArrows(rowScroll > 0, rowScroll < #rows - ROWS_VISIBLE, FIRST_ROW_Y + 16, lastRowY + 16)

	local hint = rows[selectedRow].hint or "A: Change    B: Done"
	gfx.drawTextAligned(hint, SCREEN_WIDTH / 2, HINT_Y, kTextAlignment.center)
end
