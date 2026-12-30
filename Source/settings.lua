import "CoreLibs/graphics"

local gfx <const> = playdate.graphics

local SAVE_FILE <const> = "settings"
local SCREEN_WIDTH <const> = 400
local ROW_HEIGHT <const> = 27
local FIRST_ROW_Y <const> = 42
local MARGIN <const> = 20

-- Want another setting? Add a default here and a row below, then read it with Settings.get
local values = {
	darkMode = false,
	volume = 3,
	varyPitch = true,
	rememberDie = true,
	rollHistory = 0,
}

local rows = {
	{key = "darkMode", label = "Dark mode", values = {false, true}, names = {"Off", "On"}},
	{key = "volume", label = "Sound", values = {0, 1, 2, 3}, names = {"Off", "Low", "Medium", "High"}},
	{key = "varyPitch", label = "Vary pitch", values = {false, true}, names = {"Off", "On"}},
	{key = "rememberDie", label = "Remember die", values = {false, true}, names = {"Off", "On"}},
	{key = "rollHistory", label = "Roll history", values = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9}, names = {"0", "1", "2", "3", "4", "5", "6", "7", "8", "9"}},
	{key = "replayTutorial", label = "Replay tutorial"}, -- no values, so A runs it instead
}

local VOLUME_LEVELS <const> = {[0] = 0, [1] = 0.25, [2] = 0.5, [3] = 1}

local lastDie = nil
local tutorialDone = false
local selectedRow = 1
local isOpen = false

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

local function applyDisplay()
	playdate.display.setInverted(values.darkMode)
end

-- Shows the opposite of the dark mode setting without changing it
function Settings.previewDarkMode(flipped)
	playdate.display.setInverted(values.darkMode ~= flipped)
end

function Settings.get(key)
	return values[key]
end

function Settings.getVolume()
	return VOLUME_LEVELS[values.volume]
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
	applyDisplay()
end

function Settings.isOpen()
	return isOpen
end

function Settings.open()
	selectedRow = 1
	isOpen = true
	applyDisplay() -- the tutorial might be previewing dark mode
end

local function close()
	isOpen = false
	Settings.save()
end

local function changeSelected(step)
	local row = rows[selectedRow]
	if not row.values then return end
	local index = valueIndex(row, values[row.key])
	values[row.key] = row.values[(index - 1 + step) % #row.values + 1]
	applyDisplay()
	if Settings.onChange then
		Settings.onChange(row.key)
	end
end

function Settings.update()
	if playdate.buttonJustPressed(playdate.kButtonB) then
		close()
	elseif playdate.buttonJustPressed(playdate.kButtonA) and rows[selectedRow].key == "replayTutorial" then
		close()
		if Settings.onReplayTutorial then
			Settings.onReplayTutorial()
		end
	elseif playdate.buttonJustPressed(playdate.kButtonUp) then
		selectedRow = (selectedRow - 2) % #rows + 1
	elseif playdate.buttonJustPressed(playdate.kButtonDown) then
		selectedRow = selectedRow % #rows + 1
	elseif playdate.buttonJustPressed(playdate.kButtonLeft) then
		changeSelected(-1)
	elseif playdate.buttonJustPressed(playdate.kButtonRight) or playdate.buttonJustPressed(playdate.kButtonA) then
		changeSelected(1)
	end
end

function Settings.draw(font)
	gfx.clear()
	if not font then return end
	gfx.setFont(font)

	local textOffset = (ROW_HEIGHT - font:getHeight()) / 2
	gfx.drawTextAligned("Settings", SCREEN_WIDTH / 2, 8, kTextAlignment.center)

	-- Comes from pdxinfo, so there's nothing to update here for a new release
	local smallFont = gfx.getSystemFont()
	smallFont:drawTextAligned("v" .. playdate.metadata.version, SCREEN_WIDTH - MARGIN, 12, kTextAlignment.right)

	for i, row in ipairs(rows) do
		local y = FIRST_ROW_Y + (i - 1) * ROW_HEIGHT
		local valueText = row.values and row.names[valueIndex(row, values[row.key])] or ""
		if i == selectedRow then
			if row.values then
				valueText = "< " .. valueText .. " >"
			end
			gfx.fillRoundRect(MARGIN - 10, y, SCREEN_WIDTH - (MARGIN - 10) * 2, ROW_HEIGHT, 6)
			gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
		end
		gfx.drawText(row.label, MARGIN, y + textOffset)
		gfx.drawTextAligned(valueText, SCREEN_WIDTH - MARGIN, y + textOffset, kTextAlignment.right)
		gfx.setImageDrawMode(gfx.kDrawModeCopy)
	end

	local hint = rows[selectedRow].values and "A: Change    B: Done" or "A: Start    B: Done"
	gfx.drawTextAligned(hint, SCREEN_WIDTH / 2, 205, kTextAlignment.center)
end
