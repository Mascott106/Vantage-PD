import "CoreLibs/graphics"

local gfx <const> = playdate.graphics

-- Picks up from the last launch frame and opens a circle onto the app.
-- It's only drawn on top, so the app is already listening for buttons underneath.
local DURATION <const> = 450 -- ms
local CENTER_X <const> = 200
local CENTER_Y <const> = 110
local END_RADIUS <const> = 242 -- far enough to clear the corners

local launchImage = gfx.image.new("SystemAssets/launchImage")
local stencil = gfx.image.new(400, 240, gfx.kColorWhite)
local startTime = nil

Intro = {}

local function drawLaunchImage()
	-- Dark mode flips the whole screen, so flip this back to match the launch frame
	if playdate.display.getInverted() then
		gfx.setImageDrawMode(gfx.kDrawModeInverted)
	end
	launchImage:draw(0, 0)
	gfx.setImageDrawMode(gfx.kDrawModeCopy)
end

-- Keeps the launch frame on screen while the app is still loading
function Intro.hold()
	if launchImage then
		drawLaunchImage()
		playdate.display.flush()
	end
end

function Intro.isActive()
	return launchImage ~= nil
end

function Intro.draw()
	if not launchImage then return end

	-- Any button skips it
	local _, pressed = playdate.getButtonState()
	startTime = startTime or playdate.getCurrentTimeMilliseconds()
	local progress = (playdate.getCurrentTimeMilliseconds() - startTime) / DURATION
	if progress >= 1 or pressed ~= 0 then
		launchImage = nil
		stencil = nil
		return
	end

	-- The launch frame only gets drawn where the stencil is white
	local radius = END_RADIUS * progress * progress
	gfx.setColor(gfx.kColorBlack)
	if radius >= 1 then
		gfx.pushContext(stencil)
			gfx.fillCircleAtPoint(CENTER_X, CENTER_Y, radius)
		gfx.popContext()
	end

	gfx.setStencilImage(stencil)
	drawLaunchImage()
	gfx.clearStencil()

	if radius >= 1 then
		gfx.drawCircleAtPoint(CENTER_X, CENTER_Y, radius)
	end
end

-- The screen starts out blank, so put it back right away
Intro.hold()
