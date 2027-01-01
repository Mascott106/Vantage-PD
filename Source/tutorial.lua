import "CoreLibs/graphics"
import "welcome"

local gfx <const> = playdate.graphics

local RESULT_TIME <const> = 800 -- ms to look at a roll before moving on

-- A quick walkthrough on the real dice screen. Each step waits for one of its
-- buttons, lets the dice finish moving, then goes to the next one.
-- The last step ends the tutorial, and its roll is a real one
local steps <const> = {
	{lines = {"Welcome to Vantage PD", "Press A to Roll"}, buttons = {playdate.kButtonA}, pause = RESULT_TIME},
	{lines = {"Press Up for Advantage"}, buttons = {playdate.kButtonUp}},
	{lines = {"Press A to Roll", "Higher Value Counts"}, buttons = {playdate.kButtonA}, pause = RESULT_TIME},
	{lines = {"Press Down for Disadvantage"}, buttons = {playdate.kButtonDown}},
	{lines = {"Press A to Roll", "Lower Value Counts"}, buttons = {playdate.kButtonA}, pause = RESULT_TIME},
	{lines = {"Press Left/Right to Change"}, buttons = {playdate.kButtonLeft, playdate.kButtonRight}},
	{lines = {"Extra Settings in Menu", "Press A to Roll"}, buttons = {playdate.kButtonA}},
}

-- The last step loops through these to show what's in the settings.
-- It's only for show, nothing gets changed or saved
local demo <const> = {
	{history = false, dark = false},
	{history = true, dark = false},
	{history = true, dark = true},
	{history = false, dark = true},
}
local DEMO_TIME <const> = 1200 -- ms for each one

local currentStep = nil -- nil when the tutorial isn't running
local hasPressed = false -- true once this step's button has been used
local settledAt = nil -- when the dice stopped moving after that
local stepStart = 0
local onDone = nil
local lastDemoIndex = nil
local lastWatching = nil

Tutorial = {}

local function goToStep(step)
	currentStep = step
	stepStart = playdate.getCurrentTimeMilliseconds()
	hasPressed = false
	settledAt = nil
	lastDemoIndex = nil
	lastWatching = nil
end

function Tutorial.isActive()
	return currentStep ~= nil
end

function Tutorial.isLastStep()
	return currentStep == #steps
end

-- What the settings demo is showing right now, nil when there isn't one
function Tutorial.getDemo()
	if not Tutorial.isLastStep() then return nil end
	local elapsed = playdate.getCurrentTimeMilliseconds() - stepStart
	return demo[elapsed // DEMO_TIME % #demo + 1]
end

-- True while there's something to watch first: the die dropping in at the start,
-- or the first time through the settings demo
local function isWatching()
	if Tutorial.isLastStep() then
		return playdate.getCurrentTimeMilliseconds() - stepStart < #demo * DEMO_TIME
	end
	return Welcome.isDropping()
end

-- Calls whenDone at the end
function Tutorial.start(whenDone)
	goToStep(1)
	onDone = whenDone
	Welcome.start()
end

function Tutorial.finish()
	currentStep = nil
	if onDone then onDone() end
end

-- Whether the dice should react to this button right now
function Tutorial.allows(button)
	if not currentStep then return true end
	if hasPressed then return false end
	-- The last step is showing settings, so changing dice can happen right away
	if Tutorial.isLastStep() and (button == playdate.kButtonLeft or button == playdate.kButtonRight) then
		return true
	end
	if isWatching() then return false end
	for _, allowed in ipairs(steps[currentStep].buttons) do
		if allowed == button then return true end
	end
	return false
end

-- Run this after the dice have handled their buttons. isBusy means they're still moving.
-- shook is true if the player rolled by shaking on this frame.
-- Returns true if what the tutorial shows on screen changed
function Tutorial.update(isBusy, shook)
	if not currentStep then return false end

	for _, button in ipairs(steps[currentStep].buttons) do
		if Tutorial.allows(button) and (playdate.buttonJustPressed(button) or (shook and button == playdate.kButtonA)) then
			hasPressed = true
		end
	end

	local changed = false
	if Tutorial.isLastStep() then
		local demoIndex = (playdate.getCurrentTimeMilliseconds() - stepStart) // DEMO_TIME % #demo + 1
		local watching = isWatching()
		if demoIndex ~= lastDemoIndex or watching ~= lastWatching then
			lastDemoIndex = demoIndex
			lastWatching = watching
			changed = true
		end
	end

	if not hasPressed or isBusy then return changed end

	local now = playdate.getCurrentTimeMilliseconds()
	settledAt = settledAt or now
	if now - settledAt >= (steps[currentStep].pause or 0) then
		goToStep(currentStep + 1)
		return true
	end
	return changed
end

-- Goes where the usual button prompts would be
function Tutorial.draw(font)
	if not currentStep then return end
	gfx.setFont(font)
	local lines = steps[currentStep].lines
	if #lines == 1 then
		gfx.drawTextAligned(lines[1], 200, 192, kTextAlignment.center)
		return
	end
	-- A bit further apart than the usual prompts, so the g in Vantage stays clear of the line below
	gfx.drawTextAligned(lines[1], 200, 177, kTextAlignment.center)
	if not isWatching() then -- don't ask for a roll until it'll do something
		gfx.drawTextAligned(lines[2], 200, 209, kTextAlignment.center)
	end
end
