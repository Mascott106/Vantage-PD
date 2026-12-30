import "CoreLibs/graphics"
import "welcome"

local gfx <const> = playdate.graphics

local RESULT_TIME <const> = 800 -- ms to look at a roll before moving on

-- A quick walkthrough on the real dice screen. Each step waits for one of its
-- buttons, lets the dice finish moving, then goes to the next one.
-- The last step ends the tutorial, and its roll is a real one
local steps <const> = {
	{lines = {"Welcome to Vantage", "Press A to Roll"}, buttons = {playdate.kButtonA}, pause = RESULT_TIME},
	{lines = {"Press Up for Advantage"}, buttons = {playdate.kButtonUp}},
	{lines = {"Press A to Roll", "Higher value counts"}, buttons = {playdate.kButtonA}, pause = RESULT_TIME},
	{lines = {"Left/Right to Change"}, buttons = {playdate.kButtonLeft, playdate.kButtonRight}},
	{lines = {"Settings in the menu", "Press A to Roll"}, buttons = {playdate.kButtonA}},
}

-- The last step loops through these to show what's in the settings.
-- It's only for show, nothing gets changed or saved
local demo <const> = {
	{name = "plain", time = 800}, -- ms
	{name = "history", time = 1400},
	{name = "plain", time = 800},
	{name = "dark", time = 1400},
}

local currentStep = nil -- nil when the tutorial isn't running
local hasPressed = false -- true once this step's button has been used
local settledAt = nil -- when the dice stopped moving after that
local stepStart = 0
local onDone = nil

Tutorial = {}

local function goToStep(step)
	currentStep = step
	stepStart = playdate.getCurrentTimeMilliseconds()
	hasPressed = false
	settledAt = nil
end

function Tutorial.isActive()
	return currentStep ~= nil
end

function Tutorial.isLastStep()
	return currentStep == #steps
end

-- Which part of the settings demo is showing, nil when there isn't one
function Tutorial.getDemo()
	if not Tutorial.isLastStep() then return nil end
	local total = 0
	for _, part in ipairs(demo) do total = total + part.time end
	local elapsed = (playdate.getCurrentTimeMilliseconds() - stepStart) % total
	for _, part in ipairs(demo) do
		if elapsed < part.time then return part.name end
		elapsed = elapsed - part.time
	end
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
	if hasPressed or Welcome.isDropping() then return false end
	for _, allowed in ipairs(steps[currentStep].buttons) do
		if allowed == button then return true end
	end
	return false
end

-- Run this after the dice have handled their buttons. isBusy means they're still moving
function Tutorial.update(isBusy)
	if not currentStep then return end

	for _, button in ipairs(steps[currentStep].buttons) do
		if Tutorial.allows(button) and playdate.buttonJustPressed(button) then hasPressed = true end
	end
	if not hasPressed or isBusy then return end

	local now = playdate.getCurrentTimeMilliseconds()
	settledAt = settledAt or now
	if now - settledAt >= (steps[currentStep].pause or 0) then
		goToStep(currentStep + 1)
	end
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
	gfx.drawTextAligned(lines[1], 200, 180, kTextAlignment.center)
	if not Welcome.isDropping() then -- no point asking for a roll before the die shows up
		gfx.drawTextAligned(lines[2], 200, 205, kTextAlignment.center)
	end
end
