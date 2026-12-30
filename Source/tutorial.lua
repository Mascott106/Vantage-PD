import "CoreLibs/graphics"

local gfx <const> = playdate.graphics

-- A quick walkthrough on the real dice screen. Each step waits for one of its
-- buttons, lets the dice finish moving, then goes to the next one.
-- The last step has no buttons of its own, A just wraps things up
local steps <const> = {
	{text = "Press A to roll", buttons = {playdate.kButtonA}},
	{text = "Press Up for advantage", buttons = {playdate.kButtonUp}},
	{text = "A: Roll both. Left one counts", buttons = {playdate.kButtonA}},
	{text = "Left/Right: Change", buttons = {playdate.kButtonLeft, playdate.kButtonRight}},
	{text = "Settings are in the Menu", buttons = {}},
}

local currentStep = nil -- nil when the tutorial isn't running
local hasPressed = false -- true once this step's button has been used
local onDone = nil

Tutorial = {}

function Tutorial.isActive()
	return currentStep ~= nil
end

-- Calls whenDone after the last step or a skip
function Tutorial.start(whenDone)
	currentStep = 1
	hasPressed = false
	onDone = whenDone
end

function Tutorial.stop()
	currentStep = nil
	if onDone then onDone() end
end

-- Whether the dice should react to this button right now
function Tutorial.allows(button)
	if not currentStep then return true end
	if hasPressed then return false end
	for _, allowed in ipairs(steps[currentStep].buttons) do
		if allowed == button then return true end
	end
	return false
end

-- Run this after the dice have handled their buttons. isBusy means they're still moving
function Tutorial.update(isBusy)
	if not currentStep then return end

	local isLastStep = currentStep == #steps
	if playdate.buttonJustPressed(playdate.kButtonB) or (isLastStep and playdate.buttonJustPressed(playdate.kButtonA)) then
		Tutorial.stop()
		return
	end

	for _, button in ipairs(steps[currentStep].buttons) do
		if playdate.buttonJustPressed(button) then hasPressed = true end
	end
	if hasPressed and not isBusy then
		currentStep = currentStep + 1
		hasPressed = false
	end
end

-- Goes where the usual button prompts would be
function Tutorial.draw(font)
	if not currentStep then return end
	gfx.setFont(font)
	local hint = currentStep == #steps and "A: Done" or "B: Skip"
	gfx.drawTextAligned(steps[currentStep].text, 200, 180, kTextAlignment.center)
	gfx.drawTextAligned(hint .. "    " .. currentStep .. "/" .. #steps, 200, 205, kTextAlignment.center)
end
