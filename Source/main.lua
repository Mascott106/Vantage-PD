import "CoreLibs/graphics"
import "polyhedra"
import "flatdice"
import "settings"
import "navsound"
import "shake"
import "intro"
import "tutorial"

-- =============================
-- Dice Visual & Game Config  --
-- =============================
local DICE_Y = 111 -- middle of the dice
local PAIR_SPACING = 106 -- between two 3D dice side by side
local COIN_SIZE = 100

-- In 3D, the d100 is two d10s with the result between them. With advantage or disadvantage
-- there are two rows of that, so everything gets smaller to fit
local D100_RADIUS, D100_SMALL_RADIUS = 45, 34
local D100_SPREAD, D100_SMALL_SPREAD = 68, 60 -- from the result to each d10
local D100_ROW_SHIFT = 32 -- how far each row moves from the middle
local D100_ROWS_DROP = 5 -- two rows sit a little lower, to stay clear of the name

local gfx <const> = playdate.graphics
local SCREEN_WIDTH <const> = 400
local SCREEN_HEIGHT <const> = 240

-- Define our dice types
local diceTypes = {
	{name = "Coin", sides = 2},
	{name = "d4", sides = 4},
	{name = "d6", sides = 6},
	{name = "d8", sides = 8},
	{name = "d10", sides = 10, tightFit = true}, -- needs a smaller number in 3D
	{name = "d12", sides = 12},
	{name = "d20", sides = 20, tightFit = true},
	{name = "d100", sides = 100}
}

-- Variables to store our current state
local currentNumber = 0
local DEFAULT_DICE_INDEX <const> = 7 -- d20, for the first launch and the tutorial
local currentDiceIndex = DEFAULT_DICE_INDEX
local currentDice = diceTypes[currentDiceIndex]

-- Sound effect deviation values
local MIN_DEVIATION = 0.7 -- Minimum playback rate (increased variation)
local MAX_DEVIATION = 1.3 -- Maximum playback rate (increased variation)
local MIN_VOLUME = 0.82 -- quietest a roll gets when pitch variation is on

-- Sound file paths and multi-dice layering
local ROLL_SOUND_PATH = "sound/roll_adpcm.wav"
local FLIP_SOUND_PATH = "sound/flip_adpcm.wav"
local MAX_ROLL_VOICES <const> = 4 -- up to four d10s on a 3D d100 with advantage/disadvantage
local STEREO_PAN <const> = 0.22 -- subtle left/right spread on headphones for multi-die rolls
local rollSounds = {}
local flipSound = nil

-- Roll animation: a hop, a rattle and a tumble, then a bold outline when it lands.
-- Every die picks its own values from these ranges on every roll
local ROLL_TIME_MIN, ROLL_TIME_MAX = 450, 600 -- ms
local QUICK_TIME_MIN, QUICK_TIME_MAX = 220, 300 -- for coins and 2D dice, since they don't tumble
local PAIR_GAP_MIN, PAIR_GAP_MAX = 50, 90 -- ms between two dice landing
local FOUR_GAP_MIN, FOUR_GAP_MAX = 70, 120 -- a bit more room when four dice are out
local START_GAP_MIN, START_GAP_MAX = 30, 70 -- ms between dice starting to move
local MIN_ROLL <const> = 220 -- a late starter still gets this long to tumble
local HOP_MIN, HOP_MAX = 2, 5 -- any higher than 5 and it bumps into the die name
local SHAKE_MIN, SHAKE_MAX = 1, 5
local THUD_TIME = 50 -- ms with a 3px outline after landing, 2 or 3 frames
local SETTLE_TIME = 40 -- ms at 2px after that, 2 frames
local FLICKER_TIME = 40 -- ms between numbers while a 2D die rolls
local CRIT_SUCCESS_TIME <const> = 520 -- ms for the nat 20 sparkle burst
local CRIT_FAIL_TIME <const> = 380 -- ms for the nat 1 shudder

-- How long the second die (or d100 row) takes to slide out from behind the first, or back in
local SLIDE_TIME = 180 -- ms

-- Switching dice slides the old one off one side while the new one follows it in
local SWITCH_TIME = 200 -- ms
local SWITCH_DISTANCE = 320 -- far enough that two dice side by side clear the screen

-- Font file paths
local FONT_UI_PATH = "fonts/Roobert-20-Medium"
local FONT_RESULT_PATH = "fonts/Roobert-24-Medium"

-- Prompt text and die selector pips
local ROLL_PROMPT = "A: Roll"
local SHAKE_ROLL_PROMPT = "A / Shake: Roll"
local PIPS_Y <const> = SCREEN_HEIGHT - 22
local PIP_SPACING <const> = 14
local PIP_ARROW_GAP <const> = 16

-- Font variables
local fontUI = nil
local fontResult = nil

-- Advantage/disadvantage state
local advantageMode = nil -- nil, "advantage", or "disadvantage"
local advantageNumber = 0

-- Sliding the second die in and out. 0 is tucked away, 1 is fully out
local slideFrom, slideTo, slideStart = 0, 0, 0
local leavingNumber = 0 -- what the second die shows while it slides away
local bottomRowWon = false -- only for the 3D d100, where either row can be the one that counts

-- Sliding between dice when you switch
local switchFrom, switchStart = 0, 0
local leavingDice = nil -- what was on screen before the switch

-- Recent rolls, newest first. Settings decides how many to show
local MAX_HISTORY = 9
local rollHistory = {}

-- When the current roll started, nil if nothing has been rolled
local rollStart = nil
local shakeReadyAt = 0 -- no shake roll before this, so the result stays up for a moment
local SHAKE_READ_TIME <const> = 700 -- ms after the dice have settled
local motions = {} -- how each die is moving, left one first. The 3D d100 has two for each row
local tilts = {} -- how each die sits, in the same order, so they don't all look the same

-- Critical feedback for d20 natural 20 / natural 1 once all dice in the roll land
local pendingCrit = nil -- "success", "fail", or nil
local critType = nil
local critStart = nil

local function clearCrit()
	pendingCrit = nil
	critType = nil
	critStart = nil
end

local function hasActiveCrit()
	if not critType or not critStart then return false end
	local duration = critType == "success" and CRIT_SUCCESS_TIME or CRIT_FAIL_TIME
	return playdate.getCurrentTimeMilliseconds() - critStart < duration
end

local function getCritProgress()
	if not critType or not critStart then return nil end
	local duration = critType == "success" and CRIT_SUCCESS_TIME or CRIT_FAIL_TIME
	local progress = (playdate.getCurrentTimeMilliseconds() - critStart) / duration
	if progress >= 1 then
		critType = nil
		critStart = nil
		return nil
	end
	return progress
end

-- Only redraw when something changes or is animating, so the Memory LCD saves battery while idle
local needsRedraw = true
local wasAnimating = false

local function markDirty()
	needsRedraw = true
end

-- How far the back of the coin peeks out, so it has some thickness
local COIN_EDGE_X, COIN_EDGE_Y = 4, 2

-- x and y are the center of the face
local function drawCoin(x, y, width, size)
	local left, top = x - width/2, y - size/2

	-- The back edge stays thin, even when the coin lands
	local lineWidth = gfx.getLineWidth()
	gfx.setColor(gfx.kColorBlack)
	gfx.setLineWidth(1)
	if width < 16 then
		-- Nearly edge-on, so fill in the side to keep it one solid piece
		for i = 0, COIN_EDGE_X do
			gfx.fillEllipseInRect(left + i, top + i * COIN_EDGE_Y / COIN_EDGE_X, width, size)
		end
	else
		gfx.drawEllipseInRect(left + COIN_EDGE_X, top + COIN_EDGE_Y, width, size)
	end
	gfx.setLineWidth(lineWidth)

	gfx.setColor(gfx.getBackgroundColor())
	gfx.fillEllipseInRect(left, top, width, size)
	gfx.setColor(gfx.kColorBlack)
	gfx.drawEllipseInRect(left, top, width, size)
end

local function randomBetween(low, high)
	return low + math.random() * (high - low)
end

-- How many dice it takes to make one result
local function getDicePerResult()
	return currentDice.name == "d100" and Settings.get("dice3D") and 2 or 1
end

local function randomPitch()
	if not Settings.get("varyPitch") then return 1 end
	return randomBetween(MIN_DEVIATION, MAX_DEVIATION)
end

-- Same switch as pitch, so turning that off keeps every roll at full volume
local function randomVolume(base)
	if not Settings.get("varyPitch") then return base end
	return base * randomBetween(MIN_VOLUME, 1)
end

-- Plays one roll sound per physical die (or a single coin flip), synced to each
-- die's start delay with individual pitch, volume, and subtle left/right pan
local function playDiceSound(rolls)
	if currentDice.name == "Coin" then
		if flipSound then
			local volume = randomVolume(1)
			flipSound:setVolume(volume, volume)
			flipSound:setRate(randomPitch())
			flipSound:play()
		end
		return
	end

	if #rollSounds == 0 then return end
	local count = math.min(#rollSounds, rolls and #rolls or getDicePerResult() * (advantageMode and 2 or 1))
	local volume = 1 / (count ^ 0.35) -- 1.0 for 1 die, ~0.78 for 2, ~0.62 for 4
	local now = playdate.sound.getCurrentTime()
	local previewDelay = 0

	for i = 1, #rollSounds do
		local player = rollSounds[i]
		player:stop()
		if i <= count then
			local delay
			if rolls then
				delay = (rolls[i].delay or 0) / 1000
			else
				if i > 1 then
					previewDelay = previewDelay + randomBetween(START_GAP_MIN, START_GAP_MAX) / 1000
				end
				delay = previewDelay
			end
			local level = randomVolume(volume)
			local leftVol, rightVol = level, level
			if count > 1 then
				-- Odd indices sit on the left, even on the right (both advantage pairs and d100 rows)
				if i % 2 == 1 then
					rightVol = level * (1 - STEREO_PAN)
				else
					leftVol = level * (1 - STEREO_PAN)
				end
			end
			player:playAt(now + delay, leftVol, rightVol, randomPitch())
		end
	end
end

-- Adds the latest roll to the history, using whichever die counts
local function recordRoll()
	local result = currentNumber
	local suffix = "" -- A or D, so you can tell how it was rolled later
	if advantageMode == "advantage" then
		result = math.max(currentNumber, advantageNumber)
		suffix = " A"
	elseif advantageMode == "disadvantage" then
		result = math.min(currentNumber, advantageNumber)
		suffix = " D"
	end

	local entry = currentDice.name .. ": " .. result .. suffix
	if currentDice.name == "Coin" then
		entry = result == 1 and "Heads" or "Tails"
	end
	table.insert(rollHistory, 1, entry)
	rollHistory[MAX_HISTORY + 2] = nil -- one spare to show while the newest is still rolling
end

local function newMotion()
	local isQuick = currentDice.name == "Coin" or not Settings.get("dice3D")
	return {
		time = isQuick and randomBetween(QUICK_TIME_MIN, QUICK_TIME_MAX) or randomBetween(ROLL_TIME_MIN, ROLL_TIME_MAX),
		delay = 0, -- ms to sit still before this die starts moving
		hop = randomBetween(HOP_MIN, HOP_MAX),
		bounces = math.random(1, 2),
		shake = randomBetween(SHAKE_MIN, SHAKE_MAX) * (math.random(1, 2) == 1 and 1 or -1),
		wiggles = randomBetween(2, 6),
		wigglePhase = math.random() * 2 * math.pi,
		flips = math.random(2, 4), -- only coins use this
		axis = Polyhedra.randomAxis(), -- for 3D dice
		number = math.random(1, currentDice.sides), -- what a 2D die is flickering through
		step = 0,
	}
end

local function newTilt()
	if currentDice.name == "Coin" then return nil end
	if currentDice.name == "d100" then
		return Polyhedra.randomTilt("d10", 0.5) -- numbers this small need all the room they can get
	end
	return Polyhedra.randomTilt(currentDice.name)
end

-- Enough for the most dice we ever show
local function newTilts()
	return {newTilt(), newTilt(), newTilt(), newTilt()}
end

local function startRoll(now)
	rollStart = now
	motions = {}
	for i = 1, getDicePerResult() * (advantageMode and 2 or 1) do
		motions[i] = newMotion()
		motions[i].oldTilt = tilts[i]
		tilts[i] = newTilt()
	end

	-- Space out the landings in a random order so no two hit together
	local gapMin, gapMax = PAIR_GAP_MIN, PAIR_GAP_MAX
	if #motions >= 4 then
		gapMin, gapMax = FOUR_GAP_MIN, FOUR_GAP_MAX
	end
	local waiting = {table.unpack(motions)}
	local last = table.remove(waiting, math.random(#waiting))
	while #waiting > 0 do
		local nextUp = table.remove(waiting, math.random(#waiting))
		nextUp.time = last.time + randomBetween(gapMin, gapMax)
		last = nextUp
	end

	-- And start them a little apart too, in a different random order
	if #motions > 1 then
		local starting = {table.unpack(motions)}
		local delay = 0
		while #starting > 0 do
			local motion = table.remove(starting, math.random(#starting))
			-- Leave enough time to tumble, even if this one lands first
			motion.delay = math.min(delay, math.max(0, motion.time - MIN_ROLL))
			delay = delay + randomBetween(START_GAP_MIN, START_GAP_MAX)
		end
	end
end

-- Whether any of these are still moving
local function isRolling(rolls)
	if not rollStart then return false end
	local elapsed = playdate.getCurrentTimeMilliseconds() - rollStart
	for _, motion in ipairs(rolls) do
		if elapsed < motion.time then return true end
	end
	return false
end

-- Includes the brief landing thud and settle after the dice stop tumbling
local function hasActiveMotion()
	if not rollStart then return false end
	local elapsed = playdate.getCurrentTimeMilliseconds() - rollStart
	for _, motion in ipairs(motions) do
		if elapsed < motion.time + THUD_TIME + SETTLE_TIME then return true end
	end
	return false
end

-- Shakes wait until every die has landed, then a bit longer so you can read the number
local function lockShakesUntilRead()
	local longest = 0
	for _, motion in ipairs(motions) do
		if motion.time > longest then longest = motion.time end
	end
	shakeReadyAt = rollStart + longest + THUD_TIME + SETTLE_TIME + SHAKE_READ_TIME
end

-- How far out the second die is, from 0 to 1
local function getSlide()
	local progress = (playdate.getCurrentTimeMilliseconds() - slideStart) / SLIDE_TIME
	if progress >= 1 then return slideTo end
	local eased = 1 - (1 - progress) ^ 2
	return slideFrom + (slideTo - slideFrom) * eased
end

-- The numbers on the left and right dice. The one that counts goes on the left
local function getPairNumbers()
	if advantageNumber == 0 then
		return currentNumber, advantageMode and 0 or leavingNumber
	end
	local high = math.max(currentNumber, advantageNumber)
	local low = math.min(currentNumber, advantageNumber)
	if advantageMode == "disadvantage" then
		return low, high
	end
	return high, low
end

local function setAdvantageMode(mode)
	clearCrit()
	-- The front die keeps the number it was showing
	currentNumber, leavingNumber = getPairNumbers()
	if mode then
		leavingNumber = 0
		-- The second die starts out blank
		for i = #motions, getDicePerResult() + 1, -1 do
			motions[i] = nil
		end
	end
	advantageMode = mode
	advantageNumber = 0
	if getSlide() == 0 then
		bottomRowWon = false -- new rows always come in underneath
	end

	local target = mode and 1 or 0
	if target ~= slideTo then
		slideFrom = getSlide()
		slideTo = target
		slideStart = playdate.getCurrentTimeMilliseconds()
	end
end

-- How far the current die still has to slide after a switch, 0 once it's in place
local function getSwitchShift()
	local progress = (playdate.getCurrentTimeMilliseconds() - switchStart) / SWITCH_TIME
	if progress >= 1 then return 0 end
	return math.floor(switchFrom * (1 - progress) ^ 2 + 0.5)
end

-- Switches to another die with a clean slate, wrapping around at either end.
-- Direction is where the new one comes in from: 1 for the right, -1 for the left, nil to just swap
local function selectDie(index, direction)
	if direction then
		local left, right = getPairNumbers()
		leavingDice = {dice = currentDice, slide = getSlide(), left = left, right = right, direction = direction, bottomRowWon = bottomRowWon, tilts = tilts}
		-- Start from wherever the old one is, in case it was still sliding in
		switchFrom = getSwitchShift() + direction * SWITCH_DISTANCE
		switchStart = playdate.getCurrentTimeMilliseconds()
	else
		switchFrom = 0
	end

	currentDiceIndex = (index - 1) % #diceTypes + 1
	currentDice = diceTypes[currentDiceIndex]
	rollStart = nil
	motions = {}
	shakeReadyAt = 0 -- nothing to read on a die you just switched to
	clearCrit()
	tilts = newTilts()
	currentNumber = 0
	advantageNumber = 0
	advantageMode = nil
	slideFrom, slideTo, leavingNumber = 0, 0, 0
	bottomRowWon = false
end

local SAMPLE_HISTORY <const> = {"d20: 17", "d6: 4", "Heads"} -- for the tutorial

local function drawHistory(rolling)
	local font = gfx.getSystemFont()
	local entries, count = rollHistory, Settings.get("rollHistory")
	local demo = Tutorial.getDemo()
	if demo then
		entries, count = SAMPLE_HISTORY, demo.history and #SAMPLE_HISTORY or 0
	end
	-- Don't give away the result before the die lands
	local skip = rolling and 1 or 0
	for i = 1, math.min(count, #entries - skip) do
		font:drawText(entries[i + skip], 8, 8 + (i - 1) * 18)
	end
end

-- Top right corner. The arrow points the same way as the button that turns the mode on
local function drawModeLabel()
	if not advantageMode then return end
	local font = gfx.getSystemFont()
	local isUp = advantageMode == "advantage"
	local text = isUp and "Advantage" or "Disadvantage"
	local x = SCREEN_WIDTH - 8 - font:getTextWidth(text)
	font:drawText(text, x, 8)

	local left, middle, right = x - 16, x - 11, x - 6
	local top, bottom = 12, 20
	if isUp then
		gfx.fillTriangle(middle, top, left, bottom, right, bottom)
	else
		gfx.fillTriangle(middle, bottom, left, top, right, top)
	end
end

local dieBeforeTutorial = nil

local function saveSettings()
	-- The tutorial borrows the d20, so save the die you actually had
	local index = Tutorial.isActive() and dieBeforeTutorial or currentDiceIndex
	Settings.save(diceTypes[index].name)
end

local function finishTutorial()
	Settings.finishTutorial()
	saveSettings()
end

local function startTutorial()
	-- Replaying it partway through shouldn't forget your die
	if not Tutorial.isActive() then
		dieBeforeTutorial = currentDiceIndex
	end
	selectDie(DEFAULT_DICE_INDEX)
	Tutorial.start(finishTutorial)
end

local function syncAccelerometer()
	Shake.setActive(not Settings.isOpen() and Settings.get("shakeToRoll"))
end

local function setupSettings()
	Settings.load()
	Intro.hold() -- again, in case dark mode just flipped the screen
	syncAccelerometer()

	-- Pick up where we left off
	if Settings.get("rememberDie") then
		for i, dice in ipairs(diceTypes) do
			if dice.name == Settings.getLastDie() then
				currentDiceIndex = i
				currentDice = dice
			end
		end
	end

	tilts = newTilts()

	local darkModeMenuItem, shakeMenuItem

	Settings.onChange = function(key)
		if key == "varyPitch" then
			playDiceSound() -- so you can hear what you picked
		elseif key == "dice3D" then
			-- 2D and 3D roll differently, so land anything still moving
			rollStart = nil
			motions = {}
			shakeReadyAt = playdate.getCurrentTimeMilliseconds() + SHAKE_READ_TIME
			clearCrit()
			bottomRowWon = false -- 2D puts the winner first, so keep it first in 3D too
		elseif key == "darkMode" and darkModeMenuItem then
			if darkModeMenuItem:getValue() ~= Settings.get("darkMode") then
				darkModeMenuItem:setValue(Settings.get("darkMode"))
			end
		elseif key == "shakeToRoll" then
			if shakeMenuItem and shakeMenuItem:getValue() ~= Settings.get("shakeToRoll") then
				shakeMenuItem:setValue(Settings.get("shakeToRoll"))
			end
			syncAccelerometer()
		end
	end

	Settings.onReplayTutorial = startTutorial
	if Settings.needsTutorial() then
		startTutorial()
	end

	local menu = playdate.getSystemMenu()
	menu:addMenuItem("settings", function()
		if Tutorial.isLastStep() then
			Tutorial.finish()
		end
		clearCrit()
		Shake.setActive(false)
		Settings.open()
		needsRedraw = true
	end)
	darkModeMenuItem = menu:addCheckmarkMenuItem("dark mode", Settings.get("darkMode"), function(value)
		Settings.set("darkMode", value == true)
		saveSettings()
		needsRedraw = true
	end)
	shakeMenuItem = menu:addCheckmarkMenuItem("shake", Settings.get("shakeToRoll"), function(value)
		Settings.set("shakeToRoll", value == true)
		saveSettings()
		needsRedraw = true
	end)
	playdate.gameWillPause = function()
		Shake.setActive(false)
	end
	playdate.gameWillTerminate = function()
		Shake.setActive(false)
		saveSettings()
	end
	playdate.deviceWillSleep = function()
		Shake.setActive(false)
		saveSettings()
	end
	playdate.gameWillResume = function()
		syncAccelerometer()
		markDirty()
	end
	playdate.deviceDidUnlock = function()
		syncAccelerometer()
		markDirty()
	end
end

local function loadGame()
	playdate.display.setRefreshRate(50) -- Sets framerate to 50 fps
	math.randomseed(playdate.getSecondsSinceEpoch()) -- seed for math.random
	setupSettings()

	-- Load sounds (one shared sample with four players so layered dice share memory)
	local rollSample = playdate.sound.sample.new(ROLL_SOUND_PATH)
	if rollSample then
		for i = 1, MAX_ROLL_VOICES do
			rollSounds[i] = playdate.sound.sampleplayer.new(rollSample)
		end
	end
	flipSound = playdate.sound.sampleplayer.new(FLIP_SOUND_PATH)
	if #rollSounds == 0 or not flipSound then
		print("Error: Failed to load sound files.")
	end

	-- Load fonts
	fontUI = playdate.graphics.font.new(FONT_UI_PATH)
	fontResult = playdate.graphics.font.new(FONT_RESULT_PATH)
	if not fontUI or not fontResult then
		print("Error: Failed to load font files.")
	end
end

-- Like buttonJustPressed, but the tutorial can hold some buttons back
local function justPressed(button)
	return Tutorial.allows(button) and playdate.buttonJustPressed(button)
end

local function updateGame()
	-- Toggle advantage/disadvantage
	if currentDice.name ~= "Coin" then
		if justPressed(playdate.kButtonUp) then
			setAdvantageMode(advantageMode ~= "advantage" and "advantage" or nil)
			NavSound.advantage(advantageMode)
			needsRedraw = true
		elseif justPressed(playdate.kButtonDown) then
			setAdvantageMode(advantageMode ~= "disadvantage" and "disadvantage" or nil)
			NavSound.advantage(advantageMode)
			needsRedraw = true
		end
	else
		advantageMode = nil
		advantageNumber = 0
	end

	-- Check if A button was pressed or the Playdate was shaken
	local shook = Shake.update()
	if shook and (hasActiveMotion() or playdate.getCurrentTimeMilliseconds() < shakeReadyAt) then
		shook = false -- still rolling, or still showing the number
	end
	if justPressed(playdate.kButtonA) or (shook and Tutorial.allows(playdate.kButtonA)) then
		if Tutorial.isLastStep() then
			Tutorial.finish()
		end
		local uptime = playdate.getCurrentTimeMilliseconds()
		currentNumber = math.random(1, currentDice.sides)
		if advantageMode then
			advantageNumber = math.random(1, currentDice.sides)
			if Tutorial.isActive() and currentDice.name == "d20" then
				-- Guarantee a crit and keep the pair distinct during the tutorial
				if advantageMode == "advantage" then
					currentNumber = 20
					advantageNumber = math.random(1, 19)
				elseif advantageMode == "disadvantage" then
					currentNumber = 1
					advantageNumber = math.random(2, 20)
				end
			end
			-- The rows stay in the order they were rolled
			bottomRowWon = getDicePerResult() == 2 and getPairNumbers() ~= currentNumber
		else
			advantageNumber = 0
		end
		if not Tutorial.isActive() then -- practice rolls don't count
			recordRoll()
		end
		clearCrit()
		if currentDice.name == "d20" then
			local result = getPairNumbers()
			if result == 20 then
				pendingCrit = "success"
			elseif result == 1 then
				pendingCrit = "fail"
			end
		end
		startRoll(uptime)
		if Welcome.isActive() then
			-- The spinning d20 is the one rolling, so land when it stops
			motions[1].time = Welcome.roll(uptime)
			tilts[1] = Polyhedra.makeTilt("d20") -- it always stops level
		end
		playDiceSound(motions)
		lockShakesUntilRead()
		needsRedraw = true
	end

	-- Fire critical feedback once all dice in the roll have landed
	if pendingCrit and not isRolling(motions) then
		critType = pendingCrit
		critStart = playdate.getCurrentTimeMilliseconds()
		pendingCrit = nil
		NavSound.critical(critType)
		needsRedraw = true
	end

	-- Handle D-pad navigation (left/right)
	if justPressed(playdate.kButtonRight) then
		selectDie(currentDiceIndex + 1, 1)
		NavSound.move()
		needsRedraw = true
	end
	if justPressed(playdate.kButtonLeft) then
		selectDie(currentDiceIndex - 1, -1)
		NavSound.move()
		needsRedraw = true
	end

	if Tutorial.update(isRolling(motions) or getSlide() ~= slideTo or getSwitchShift() ~= 0, shook) then
		needsRedraw = true
	end
end

local STILL <const> = {0, 0, 1} -- any axis works when it isn't spinning

-- Digits sit a bit high in their line, so this evens them out.
-- Hollow ones are for rolls that don't count
local function drawNumber(font, text, x, y, hollow)
	local height = font:getHeight()
	local width = font:getTextWidth(text)
	x = math.floor(x - width / 2 + 0.5)
	y = math.floor(y - height / 2 + height // 10 + 0.5)
	if not hollow then
		font:drawText(text, x, y)
		return
	end

	-- Nudge it each way for the outline, then clear out the middle
	font:drawText(text, x - 1, y)
	font:drawText(text, x + 1, y)
	font:drawText(text, x, y - 1)
	font:drawText(text, x, y + 1)
	gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
	font:drawText(text, x, y)
	gfx.setImageDrawMode(gfx.kDrawModeCopy)
end

-- Works out where a die is in its roll. Motion is nil if it's just sitting there.
-- Gives back its position, how far through the roll it is (nil once it lands) and its outline
local function followMotion(motion, x, y)
	if not motion or not rollStart then return x, y, nil, 1 end
	local elapsed = playdate.getCurrentTimeMilliseconds() - rollStart

	if elapsed < motion.time then
		local delay = motion.delay or 0
		if elapsed < delay then
			return x, y, 0, 1 -- waiting its turn, so sit still and hide the number
		end
		local span = motion.time - delay
		local progress = span > 0 and (elapsed - delay) / span or 1
		local bounce = math.abs(math.sin(math.pi * motion.bounces * progress))
		if progress * motion.bounces > 1 then bounce = bounce * 0.5 end -- second bounce is smaller
		-- Ease the wiggle in, so a phase offset doesn't jump the die sideways on the first frame
		local ease = math.min(1, progress / 0.15)
		y = math.floor(y - motion.hop * bounce + 0.5)
		x = math.floor(x + motion.shake * math.sin(2 * math.pi * motion.wiggles * progress + (motion.wigglePhase or 0)) * (1 - progress) * ease + 0.5)
		return x, y, progress, 1
	end

	-- Thick outline on landing, then ease back to normal
	local landed = elapsed - motion.time
	if landed < THUD_TIME then return x, y, nil, 3 end
	if landed < THUD_TIME + SETTLE_TIME then return x, y, nil, 2 end
	return x, y, nil, 1
end

local function drawFlippingCoin(motion, x, y, number)
	local progress, lineWidth
	x, y, progress, lineWidth = followMotion(motion, x, y)
	x = x - COIN_EDGE_X / 2 -- keep the whole coin, edge included, centered

	-- Squashing it side to side makes it look like it's flipping
	local width = COIN_SIZE
	if progress then
		width = math.max(4, COIN_SIZE * math.abs(math.cos(math.pi * motion.flips * progress)))
	end
	gfx.setLineWidth(lineWidth)
	drawCoin(x, y, width, COIN_SIZE)
	gfx.setLineWidth(1)

	if not progress and number > 0 then
		local text = number == 1 and "HEADS" or "TAILS"
		local textWidth = fontUI:getTextWidth(text)
		local textX = math.floor(x - textWidth / 2 + 0.5)
		local textY = math.floor(y - fontUI:getHeight() / 2 + 0.5)
		fontUI:drawText(text, textX, textY)
	end
end

-- Draws a die with its number on the front. The number waits until it lands
local function drawDie(solid, motion, tilt, x, y, radius, font, text, hollow)
	local progress, lineWidth
	x, y, progress, lineWidth = followMotion(motion, x, y)

	-- One full turn, slowing down as it goes, so it always ends up back at rest
	local turned = progress and 1 - (1 - progress) ^ 2 or 0
	if progress then
		tilt = Polyhedra.blendTilts(motion.oldTilt, tilt, turned)
	end
	local labelX, labelY = Polyhedra.draw(solid, x, y, radius, tilt, 2 * math.pi * turned, progress and motion.axis or STILL, lineWidth)
	if not progress then
		drawNumber(font, text, labelX, labelY, hollow)
	end
end

-- The 2D version. Its number flickers while it rolls
local function drawFlatDie(dice, motion, x, y, number, hollow)
	local progress, lineWidth
	x, y, progress, lineWidth = followMotion(motion, x, y)
	local labelX, labelY = FlatDice.draw(dice.name, x, y, lineWidth)
	if progress then
		-- Never the same number twice in a row, or small dice look stuck
		local step = progress * (motion.time - (motion.delay or 0)) // FLICKER_TIME
		if step ~= motion.step then
			motion.step = step
			motion.number = (motion.number - 1 + math.random(1, dice.sides - 1)) % dice.sides + 1
		end
		number = motion.number
	end
	if number > 0 then
		drawNumber(fontResult, tostring(number), labelX, labelY, hollow)
	end
end

-- Two d10s with the result between them, like 50, 52, 2. A 00 and a 0 make 100
local function drawD100Row(x, y, slide, number, tensMotion, onesMotion, tensTilt, onesTilt, showResult, doesntCount)
	local radius = D100_RADIUS + (D100_SMALL_RADIUS - D100_RADIUS) * slide
	local spread = math.floor(D100_SPREAD + (D100_SMALL_SPREAD - D100_SPREAD) * slide + 0.5)
	-- These are too small to hollow out, so go from bold to thin instead
	local font = gfx.getSystemFont(doesntCount and gfx.font.kVariantNormal or gfx.font.kVariantBold)
	local tens, ones, result = "", "", ""
	if number > 0 then
		tens = string.format("%d0", number // 10 % 10)
		ones = tostring(number % 10)
		result = tostring(number)
	end
	drawDie("d10", tensMotion, tensTilt, x - spread, y, radius, font, tens)
	drawDie("d10", onesMotion, onesTilt, x + spread, y, radius, font, ones)

	-- Don't give it away until both have landed
	local _, _, tensProgress = followMotion(tensMotion, x, y)
	local _, _, onesProgress = followMotion(onesMotion, x, y)
	if showResult and not tensProgress and not onesProgress then
		drawNumber(fontResult, result, x, y, doesntCount)
	end
end

-- Drawn behind the dice so the dice's white fills cleanly mask any inner overlap
local function drawCritEffect(x, y, baseRadius, kind, progress)
	gfx.setColor(gfx.kColorBlack)
	if kind == "success" then
		local eased = 1 - (1 - progress) ^ 2
		-- 8 radial rays angled away from the top die name and bottom prompts
		local inner = baseRadius - 2 + 18 * progress ^ 1.5
		local outer = baseRadius + 3 + 13 * eased
		if outer > inner then
			gfx.setLineWidth(progress < 0.35 and 2 or 1)
			for i = 0, 7 do
				local angle = (i + 0.5) * math.pi / 4
				local c, s = math.cos(angle), math.sin(angle)
				gfx.drawLine(
					math.floor(x + inner * c + 0.5), math.floor(y + inner * s + 0.5),
					math.floor(x + outer * c + 0.5), math.floor(y + outer * s + 0.5)
				)
			end
			gfx.setLineWidth(1)
		end
		-- 4 twinkling 4-point sparkles between the rays
		if progress > 0.12 and progress < 0.92 then
			local t = (progress - 0.12) / 0.8
			local size = math.floor(4 * math.sin(math.pi * t) + 0.5)
			if size >= 1 then
				local dist = baseRadius + 10 + 5 * t
				for i = 0, 3 do
					local angle = (i + 0.5) * math.pi / 2
					local sx = math.floor(x + dist * math.cos(angle) + 0.5)
					local sy = math.floor(y + dist * math.sin(angle) + 0.5)
					gfx.drawLine(sx - size, sy, sx + size, sy)
					gfx.drawLine(sx, sy - size, sx, sy + size)
				end
			end
		end
	elseif kind == "fail" then
		-- Comic tremor arcs flanking the shuddering die (Playdate drawArc: 0=top, clockwise)
		local decay = 1 - progress
		local span = math.floor(18 * decay + 0.5)
		if span >= 3 then
			local r1 = baseRadius + 7
			local r2 = baseRadius + 12
			gfx.drawArc(x, y, r1, 270 - span, 270 + span)
			gfx.drawArc(x, y, r1, 90 - span, 90 + span)
			if progress < 0.65 then
				local outerSpan = math.floor(12 * (1 - progress / 0.65) + 0.5)
				if outerSpan >= 3 then
					gfx.drawArc(x, y, r2, 270 - outerSpan, 270 + outerSpan)
					gfx.drawArc(x, y, r2, 90 - outerSpan, 90 + outerSpan)
				end
			end
		end
	end
end

-- Draws a die, or two if the second one is out at all. The first one is the one that counts.
-- The second is drawn first so it slides out from behind
local function drawDice(dice, x, slide, first, second, rolls, sitting, firstBelow, critDx, critDy)
	critDx, critDy = critDx or 0, critDy or 0
	if dice.name == "Coin" then
		drawFlippingCoin(rolls[1], x, DICE_Y, first)
		return
	end

	-- Wait for both to land before showing which one lost
	local secondLost = second > 0 and not isRolling(rolls)

	if not Settings.get("dice3D") then
		local offset = math.floor(FlatDice.getSpacing(dice.name) / 2 * slide + 0.5)
		if slide > 0 then
			drawFlatDie(dice, rolls[2], x + offset, DICE_Y, second, secondLost)
		end
		drawFlatDie(dice, rolls[1], x - offset + critDx, DICE_Y + critDy, first)
		return
	end

	if dice.name == "d100" then
		-- No room to go sideways, so the second row slides down instead
		local y = DICE_Y + D100_ROWS_DROP * slide
		local shift = D100_ROW_SHIFT * slide * (firstBelow and -1 or 1)
		if slide > 0 then
			-- Its result would run into the other one on the way
			drawD100Row(x, math.floor(y + shift + 0.5), slide, second, rolls[3], rolls[4], sitting[3], sitting[4], slide == 1, secondLost)
		end
		drawD100Row(x, math.floor(y - shift + 0.5), slide, first, rolls[1], rolls[2], sitting[1], sitting[2], true)
		return
	end

	local radius = Polyhedra.RADIUS[dice.name]
	local font = dice.tightFit and fontUI or fontResult
	local offset = math.floor(PAIR_SPACING / 2 * slide + 0.5)
	if slide > 0 then
		drawDie(dice.name, rolls[2], sitting[2], x + offset, DICE_Y, radius, font, second > 0 and tostring(second) or "", secondLost)
	end
	drawDie(dice.name, rolls[1], sitting[1], x - offset + critDx, DICE_Y + critDy, radius, font, first > 0 and tostring(first) or "")
end

-- Row of pips with small arrows showing where the current die sits in the lineup
local function drawDiePips()
	local count = #diceTypes
	local firstX = (SCREEN_WIDTH - (count - 1) * PIP_SPACING) / 2
	local lastX = firstX + (count - 1) * PIP_SPACING
	local y = PIPS_Y

	gfx.setColor(gfx.kColorBlack)
	gfx.setLineWidth(1)

	local leftArrowX = firstX - PIP_ARROW_GAP
	local rightArrowX = lastX + PIP_ARROW_GAP
	gfx.fillTriangle(leftArrowX - 5, y, leftArrowX, y - 4, leftArrowX, y + 4)
	gfx.fillTriangle(rightArrowX + 5, y, rightArrowX, y - 4, rightArrowX, y + 4)

	for i = 1, count do
		local x = firstX + (i - 1) * PIP_SPACING
		if i == currentDiceIndex then
			gfx.fillCircleAtPoint(x, y, 4)
		else
			gfx.drawCircleAtPoint(x, y, 3)
		end
	end
end

local function drawGame()
	gfx.clear()
	
	if not fontUI then return end
	if Welcome.isActive() then
		Welcome.draw()
		Tutorial.draw(fontUI)
		return
	end
	gfx.setFont(fontUI)
	
	local diceText = currentDice.name
	local diceTextWidth = fontUI:getTextWidth(diceText)
	local diceX = (SCREEN_WIDTH - diceTextWidth) / 2
	local diceY = 24
	gfx.drawText(diceText, diceX, diceY)

	drawModeLabel()

	-- Practice rolls aren't in the history, so there's nothing to hide
	drawHistory(isRolling(motions) and not Tutorial.isActive())

	local shift = getSwitchShift()
	if shift ~= 0 then
		local x = SCREEN_WIDTH / 2 + shift - leavingDice.direction * SWITCH_DISTANCE
		drawDice(leavingDice.dice, x, leavingDice.slide, leavingDice.left, leavingDice.right, {}, leavingDice.tilts, leavingDice.bottomRowWon)
	end
	local left, right = getPairNumbers()
	local slide = getSlide()
	local critProgress = getCritProgress()
	local critDx, critDy = 0, 0
	if critProgress then
		local is3D = Settings.get("dice3D")
		local spacing = is3D and PAIR_SPACING or FlatDice.getSpacing(currentDice.name)
		local offset = math.floor(spacing / 2 * slide + 0.5)
		local baseRadius = is3D and Polyhedra.RADIUS[currentDice.name] or 50
		if critType == "fail" then
			local decay = 1 - critProgress
			critDx = math.floor(5 * math.sin(6 * math.pi * critProgress) * decay + 0.5)
			critDy = math.floor(2 * math.sin(math.pi * critProgress) + 0.5)
		end
		drawCritEffect(SCREEN_WIDTH / 2 + shift - offset, DICE_Y, baseRadius, critType, critProgress)
	end
	drawDice(currentDice, SCREEN_WIDTH / 2 + shift, slide, left, right, motions, tilts, bottomRowWon, critDx, critDy)

	if Tutorial.isActive() then
		Tutorial.draw(fontUI)
		return
	end
	gfx.setFont(fontUI)
	local rollPrompt = Settings.get("shakeToRoll") and SHAKE_ROLL_PROMPT or ROLL_PROMPT
	local rollTextWidth = fontUI:getTextWidth(rollPrompt)
	gfx.drawText(rollPrompt, (SCREEN_WIDTH - rollTextWidth) / 2, SCREEN_HEIGHT - 60)
	drawDiePips()
end

local function isAnimating()
	return Intro.isActive() or Welcome.isActive() or hasActiveMotion() or hasActiveCrit() or getSlide() ~= slideTo or getSwitchShift() ~= 0
end

-- Initialize the game
loadGame()

-- Main update function
function playdate.update()
	if Settings.isOpen() then
		if Settings.update() then
			needsRedraw = true
		end
		if Settings.isOpen() then
			if needsRedraw then
				Settings.draw(fontUI)
				needsRedraw = false
			end
			return
		end
		-- Settings just closed: redraw the game right away without re-handling this frame's button press
		syncAccelerometer()
		needsRedraw = true
	else
		updateGame()
	end

	local animating = isAnimating()
	if needsRedraw or animating or wasAnimating then
		local demo = Tutorial.getDemo()
		Settings.previewDarkMode(demo ~= nil and demo.dark)
		drawGame()
		Intro.draw()
		needsRedraw = false
	end
	wasAnimating = animating
end