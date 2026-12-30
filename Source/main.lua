import "CoreLibs/graphics"
import "settings"
import "intro"
import "tutorial"

-- =============================
-- Dice Visual & Game Config  --
-- =============================
local SHAPE_SIZE = 100 -- Default base size for shapes
local diceVisuals = {
	Coin = {size = SHAPE_SIZE, spacing = 1.0},
	d4 = {size = SHAPE_SIZE, spacing = .8},
	d6 = {size = SHAPE_SIZE, spacing = 1.0},
	d8 = {size = SHAPE_SIZE, spacing = 1.1},
	d10 = {size = SHAPE_SIZE, spacing = 1.1},
	d12 = {size = SHAPE_SIZE, spacing = 1.1},
	d20 = {size = SHAPE_SIZE, spacing = 1.1},
	d100 = {size = SHAPE_SIZE, spacing = 1.1},
}

local gfx <const> = playdate.graphics
local SCREEN_WIDTH <const> = 400
local SCREEN_HEIGHT <const> = 240

-- Define our dice types
local diceTypes = {
	{name = "Coin", sides = 2},
	{name = "d4", sides = 4, shape = "triangle"},
	{name = "d6", sides = 6, shape = "square"},
	{name = "d8", sides = 8, shape = "octagon"},
	{name = "d10", sides = 10, shape = "pentagon"},
	{name = "d12", sides = 12, shape = "dodecagon"},
	{name = "d20", sides = 20, shape = "icosahedron"},
	{name = "d100", sides = 100, shape = "pentacontagon"}
}

-- Variables to store our current state
local currentNumber = 0
local DEFAULT_DICE_INDEX <const> = 7 -- d20, for the first launch and the tutorial
local currentDiceIndex = DEFAULT_DICE_INDEX
local currentDice = diceTypes[currentDiceIndex]

-- Sound effect deviation values
local MIN_DEVIATION = 0.7 -- Minimum playback rate (increased variation)
local MAX_DEVIATION = 1.3 -- Maximum playback rate (increased variation)

-- Sound file paths
local ROLL_SOUND_PATH = "sound/roll_adpcm.wav"
local FLIP_SOUND_PATH = "sound/flip_adpcm.wav"

-- Roll animation: a quick hop and rattle, then a bold outline when it lands.
-- Every die picks its own values from these ranges on every roll
local ROLL_TIME_MIN, ROLL_TIME_MAX = 220, 300 -- ms
local PAIR_GAP_MIN, PAIR_GAP_MAX = 50, 90 -- ms between two dice landing
local HOP_MIN, HOP_MAX = 4, 8 -- any higher and it bumps into the die name
local SHAKE_MIN, SHAKE_MAX = 2, 4
local THUD_TIME = 50 -- ms with a 3px outline after landing, 2 or 3 frames
local SETTLE_TIME = 40 -- ms at 2px after that, 2 frames
local FLICKER_TIME = 40 -- ms between numbers while rolling

-- How long the second die takes to slide out from behind the first, or back in
local SLIDE_TIME = 180 -- ms

-- Switching dice slides the old one off one side while the new one follows it in
local SWITCH_TIME = 200 -- ms
local SWITCH_DISTANCE = 320 -- far enough that two dice side by side clear the screen

-- Font file paths
local FONT_UI_PATH = "fonts/Roobert-20-Medium"
local FONT_RESULT_PATH = "fonts/Roobert-24-Medium"

-- Prompt text
local ROLL_PROMPT = "A: Roll"
local CHANGE_PROMPT = "Left/Right: Change"

-- Font variables
local fontUI = nil
local fontResult = nil

-- Advantage/disadvantage state
local advantageMode = nil -- nil, "advantage", or "disadvantage"
local advantageNumber = 0

-- Sliding the second die in and out. 0 is tucked away, 1 is fully out
local slideFrom, slideTo, slideStart = 0, 0, 0
local leavingNumber = 0 -- what the second die shows while it slides away

-- Sliding between dice when you switch
local switchFrom, switchStart = 0, 0
local leavingDice = nil -- what was on screen before the switch

-- Recent rolls, newest first. Settings decides how many to show
local MAX_HISTORY = 9
local rollHistory = {}

-- When the current roll started, nil if nothing has been rolled
local rollStart = nil
local motions = {} -- how each die is moving, left one first

-- Shape drawing functions
local solidShape = false -- fill in the die so it covers whatever's behind it

local function drawShapePolygon(polygon)
	if solidShape then
		polygon:close()
		gfx.setColor(gfx.getBackgroundColor())
		gfx.fillPolygon(polygon)
		gfx.setColor(gfx.kColorBlack)
	end
	gfx.drawPolygon(polygon)
end

local function drawSquare(x, y, size)
	-- Scale up so the diagonal matches the diameter of polygons
	local scale = math.sqrt(2)
	local halfSize = (size * scale) / 2
	if solidShape then
		gfx.setColor(gfx.getBackgroundColor())
		gfx.fillRect(x - halfSize, y - halfSize, size * scale, size * scale)
		gfx.setColor(gfx.kColorBlack)
	end
	gfx.drawRect(x - halfSize, y - halfSize, size * scale, size * scale)
end

local function drawTriangle(x, y, size)
	-- Scale up so the height matches the diameter of polygons
	local scale = 1.15
	local s = size * scale
	local p1 = playdate.geometry.point.new(x, y - s/2)  -- top
	local p2 = playdate.geometry.point.new(x - s/2, y + s/2)  -- bottom left
	local p3 = playdate.geometry.point.new(x + s/2, y + s/2)   -- bottom right
	
	if p1 and p2 and p3 then
		local points = {p1, p2, p3}
		table.insert(points, playdate.geometry.point.new(p1.x, p1.y))
		local polygon = playdate.geometry.polygon.new(points)
		if polygon then
			drawShapePolygon(polygon)
		end
	end
end

local function drawPentagon(x, y, size)
	local points = {}
	for i = 0, 4 do
		local angle = (i * 2 * math.pi / 5) - math.pi/2
		table.insert(points, playdate.geometry.point.new(
			x + size * math.cos(angle),
			y + size * math.sin(angle)
		))
	end
	table.insert(points, points[1])
	local polygon = playdate.geometry.polygon.new(points)
	drawShapePolygon(polygon)
end

local function drawOctagon(x, y, size)
	local points = {}
	for i = 0, 7 do
		local angle = (i * 2 * math.pi / 8) - math.pi/8
		table.insert(points, playdate.geometry.point.new(
			x + size * math.cos(angle),
			y + size * math.sin(angle)
		))
	end
	table.insert(points, points[1])
	local polygon = playdate.geometry.polygon.new(points)
	drawShapePolygon(polygon)
end

local function drawDodecagon(x, y, size)
	-- Draw a hexagon for a more visually distinct d12
	local points = {}
	for i = 0, 5 do
		local angle = (i * 2 * math.pi / 6)
		table.insert(points, playdate.geometry.point.new(
			x + size * math.cos(angle),
			y + size * math.sin(angle)
		))
	end
	table.insert(points, points[1])
	local polygon = playdate.geometry.polygon.new(points)
	drawShapePolygon(polygon)
end

local function drawIcosahedron(x, y, size)
	-- Draw a decagon (10-sided polygon) for the d20
	local points = {}
	for i = 0, 9 do
		local angle = (i * 2 * math.pi / 10)
		table.insert(points, playdate.geometry.point.new(
			x + size * math.cos(angle),
			y + size * math.sin(angle)
		))
	end
	table.insert(points, points[1])
	local polygon = playdate.geometry.polygon.new(points)
	drawShapePolygon(polygon)
end

local function drawPentacontagon(x, y, size)
	local points = {}
	for i = 0, 49 do
		local angle = (i * 2 * math.pi / 50)
		table.insert(points, playdate.geometry.point.new(
			x + size * math.cos(angle),
			y + size * math.sin(angle)
		))
	end
	table.insert(points, points[1])
	local polygon = playdate.geometry.polygon.new(points)
	drawShapePolygon(polygon)
end

-- How far the back of the coin peeks out, so it has some thickness
local COIN_EDGE_X, COIN_EDGE_Y = 4, 2

-- x and y are the center of the face
local function drawCoin(x, y, width, size)
	local left, top = x - width/2, y - size/2

	-- The back edge stays thin, even when the coin lands
	local lineWidth = gfx.getLineWidth()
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

-- Map shape names to draw functions. The coin isn't here since drawDie handles it
local shapeDrawFunctions = {
	square = drawSquare,
	triangle = drawTriangle,
	pentagon = drawPentagon,
	octagon = drawOctagon,
	dodecagon = drawDodecagon,
	icosahedron = drawIcosahedron,
	pentacontagon = drawPentacontagon
}

-- Plays the roll or flip sound using the player's settings
local function playDiceSound()
	local rate = 1
	if Settings.get("varyPitch") then
		rate = MIN_DEVIATION + (math.random() * (MAX_DEVIATION - MIN_DEVIATION))
	end
	local volume = Settings.getVolume()
	local diceSound = currentDice.name == "Coin" and flipSound or rollSound
	if diceSound and volume > 0 then
		diceSound:setVolume(volume)
		diceSound:setRate(rate)
		diceSound:play()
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

local function randomBetween(low, high)
	return low + math.random() * (high - low)
end

local function newMotion()
	return {
		time = randomBetween(ROLL_TIME_MIN, ROLL_TIME_MAX),
		hop = randomBetween(HOP_MIN, HOP_MAX),
		bounces = math.random(1, 2),
		shake = randomBetween(SHAKE_MIN, SHAKE_MAX) * (math.random(1, 2) == 1 and 1 or -1),
		wiggles = randomBetween(2.5, 4.5),
		flips = math.random(2, 4), -- only coins use this
		number = math.random(1, currentDice.sides),
		step = 0,
	}
end

local function startRoll(now)
	rollStart = now
	motions = {newMotion()}
	if advantageMode then
		motions[2] = newMotion()
		-- Hold one back so they never land together
		local late = motions[math.random(1, 2)]
		local early = late == motions[1] and motions[2] or motions[1]
		late.time = early.time + randomBetween(PAIR_GAP_MIN, PAIR_GAP_MAX)
	end
end

local function isRolling()
	if not rollStart then return false end
	local elapsed = playdate.getCurrentTimeMilliseconds() - rollStart
	for _, motion in ipairs(motions) do
		if elapsed < motion.time then return true end
	end
	return false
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
	-- The front die keeps the number it was showing
	currentNumber, leavingNumber = getPairNumbers()
	if mode then
		leavingNumber = 0
		motions[2] = nil -- the second die starts out blank
	end
	advantageMode = mode
	advantageNumber = 0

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
		leavingDice = {dice = currentDice, slide = getSlide(), left = left, right = right, direction = direction}
		-- Start from wherever the old one is, in case it was still sliding in
		switchFrom = getSwitchShift() + direction * SWITCH_DISTANCE
		switchStart = playdate.getCurrentTimeMilliseconds()
	else
		switchFrom = 0
	end

	currentDiceIndex = (index - 1) % #diceTypes + 1
	currentDice = diceTypes[currentDiceIndex]
	rollStart = nil
	currentNumber = 0
	advantageNumber = 0
	advantageMode = nil
	slideFrom, slideTo, leavingNumber = 0, 0, 0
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

local function setupSettings()
	Settings.load()
	Intro.hold() -- again, in case dark mode just flipped the screen

	-- Pick up where we left off
	if Settings.get("rememberDie") then
		for i, dice in ipairs(diceTypes) do
			if dice.name == Settings.getLastDie() then
				currentDiceIndex = i
				currentDice = dice
			end
		end
	end

	-- Play a sample so you can hear what you picked
	Settings.onChange = function(key)
		if key == "volume" or key == "varyPitch" then
			playDiceSound()
		end
	end

	Settings.onReplayTutorial = startTutorial
	if Settings.needsTutorial() then
		startTutorial()
	end

	playdate.getSystemMenu():addMenuItem("settings", Settings.open)
	playdate.gameWillTerminate = saveSettings
	playdate.deviceWillSleep = saveSettings
end

local function loadGame()
	playdate.display.setRefreshRate(50) -- Sets framerate to 50 fps
	math.randomseed(playdate.getSecondsSinceEpoch()) -- seed for math.random
	setupSettings()

	-- Load sounds
	rollSound = playdate.sound.sampleplayer.new(ROLL_SOUND_PATH)
	flipSound = playdate.sound.sampleplayer.new(FLIP_SOUND_PATH)
	if not rollSound or not flipSound then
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
		elseif justPressed(playdate.kButtonDown) then
			setAdvantageMode(advantageMode ~= "disadvantage" and "disadvantage" or nil)
		end
	else
		advantageMode = nil
		advantageNumber = 0
	end

	-- Check if A button was just pressed
	if justPressed(playdate.kButtonA) then
		if Tutorial.isLastStep() then
			Tutorial.finish()
		end
		local uptime = playdate.getCurrentTimeMilliseconds()
		currentNumber = (math.random(1, currentDice.sides) + math.floor(uptime / 1000)) % currentDice.sides + 1
		if advantageMode then
			advantageNumber = (math.random(1, currentDice.sides) + math.floor(uptime / 500)) % currentDice.sides + 1
		else
			advantageNumber = 0
		end
		if not Tutorial.isActive() then -- practice rolls don't count
			recordRoll()
		end
		-- Play sound
		playDiceSound()
		startRoll(uptime)
		if Welcome.isActive() then
			-- The spinning d20 is the one rolling, so land when it stops
			motions[1].time = Welcome.roll(uptime)
		end
	end

	-- Handle D-pad navigation (left/right)
	if justPressed(playdate.kButtonRight) then
		selectDie(currentDiceIndex + 1, 1)
	end
	if justPressed(playdate.kButtonLeft) then
		selectDie(currentDiceIndex - 1, -1)
	end

	Tutorial.update(isRolling() or getSlide() ~= slideTo or getSwitchShift() ~= 0)
end

-- Draws one die and its number. Index picks which motion it follows, nil keeps it still
local function drawDie(dice, index, x, y, size, number, solid)
	local isCoin = dice.name == "Coin"
	local text = ""
	if number > 0 then
		text = isCoin and (number == 1 and "HEADS" or "TAILS") or tostring(number)
	end

	local motion = rollStart and index and motions[index]
	local elapsed = motion and playdate.getCurrentTimeMilliseconds() - rollStart
	local rolling = motion and elapsed < motion.time
	local coinWidth = size

	if rolling then
		local progress = elapsed / motion.time
		local settle = 1 - progress
		local bounce = math.abs(math.sin(math.pi * motion.bounces * progress))
		if progress * motion.bounces > 1 then bounce = bounce * 0.5 end -- second bounce is smaller
		y = math.floor(y - motion.hop * bounce + 0.5)
		x = math.floor(x + motion.shake * math.sin(2 * math.pi * motion.wiggles * progress) * settle + 0.5)

		-- Never the same number twice in a row, or small dice look stuck
		local step = math.floor(elapsed / FLICKER_TIME)
		if step ~= motion.step then
			motion.step = step
			motion.number = (motion.number - 1 + math.random(1, dice.sides - 1)) % dice.sides + 1
		end
		text = isCoin and "" or tostring(motion.number)
		coinWidth = math.max(4, size * math.abs(math.cos(math.pi * motion.flips * progress)))
	elseif motion then
		-- Thick outline on landing, then ease back to normal
		local landed = elapsed - motion.time
		if landed < THUD_TIME then
			gfx.setLineWidth(3)
		elseif landed < THUD_TIME + SETTLE_TIME then
			gfx.setLineWidth(2)
		end
	end

	if isCoin then
		-- Squashing it side to side makes it look like it's flipping
		x = x - COIN_EDGE_X / 2 -- keep the whole coin, edge included, centered
		drawCoin(x, y, coinWidth, size)
	else
		solidShape = solid
		shapeDrawFunctions[dice.shape](x, y, size/2)
		solidShape = false
	end
	gfx.setLineWidth(1)

	local font = isCoin and fontUI or fontResult
	if not font then return end
	if dice.shape == "triangle" then y = y + size * 0.15 end
	font:drawText(text, x - font:getTextWidth(text)/2, y - font:getHeight()/2)
end

-- Draws a die, or two side by side if the second one is out at all
local function drawDice(dice, x, slide, left, right, isLeaving)
	local y = SCREEN_HEIGHT / 2 - 10
	local visuals = diceVisuals[dice.name] or {size = SHAPE_SIZE, spacing = 1.0}
	local offset = 0
	if slide > 0 then
		-- The right one is drawn first so it slides behind the left
		offset = visuals.size * visuals.spacing / 2
		if slide < 1 then
			offset = math.floor(offset * slide + 0.5)
		end
		drawDie(dice, not isLeaving and 2 or nil, x + offset, y, visuals.size, right)
	end
	drawDie(dice, not isLeaving and 1 or nil, x - offset, y, visuals.size, left, slide > 0 and slide < 1)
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
	drawHistory(isRolling() and not Tutorial.isActive())

	local shift = getSwitchShift()
	if shift ~= 0 then
		local x = SCREEN_WIDTH / 2 + shift - leavingDice.direction * SWITCH_DISTANCE
		drawDice(leavingDice.dice, x, leavingDice.slide, leavingDice.left, leavingDice.right, true)
	end
	local left, right = getPairNumbers()
	drawDice(currentDice, SCREEN_WIDTH / 2 + shift, getSlide(), left, right)

	if Tutorial.isActive() then
		Tutorial.draw(fontUI)
		return
	end
	gfx.setFont(fontUI)
	local rollTextWidth = fontUI:getTextWidth(ROLL_PROMPT)
	local changeTextWidth = fontUI:getTextWidth(CHANGE_PROMPT)
	gfx.drawText(ROLL_PROMPT, (SCREEN_WIDTH - rollTextWidth) / 2, SCREEN_HEIGHT - 60)
	gfx.drawText(CHANGE_PROMPT, (SCREEN_WIDTH - changeTextWidth) / 2, SCREEN_HEIGHT - 35)
end

-- Initialize the game
loadGame()

-- Main update function
function playdate.update()
	if Settings.isOpen() then
		Settings.update()
		Settings.draw(fontUI)
	else
		updateGame()
		local demo = Tutorial.getDemo()
		Settings.previewDarkMode(demo ~= nil and demo.dark)
		drawGame()
		Intro.draw()
	end
end