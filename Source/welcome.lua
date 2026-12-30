import "CoreLibs/easing"
import "polyhedra"
import "settings"

-- The spinning d20 that opens the tutorial. It drops in, spins until you roll,
-- then stops the same way the regular d20 sits, so the real die can take over
-- without a jump
local DROP_TIME <const> = 900 -- ms
local SPIN_TIME <const> = 2400 -- ms for one full turn while it waits
local STOP_TIME <const> = 800 -- ms from pressing A to showing the number
local HOP <const> = 20 -- how high it jumps when you roll
local CENTER_X <const> = 200
local CENTER_Y <const> = 111 -- same as DICE_Y in main.lua
local START_Y <const> = -60
local FULL_TURN <const> = 2 * math.pi

-- It spins around a tilted line so you see every side
local axisLength <const> = math.sqrt(0.4 ^ 2 + 0.9 ^ 2 + 0.25 ^ 2)
local AXIS <const> = {0.4 / axisLength, 0.9 / axisLength, 0.25 / axisLength}

local LEVEL <const> = Polyhedra.makeTilt("d20")

-- For 2D dice it stops point first instead, since that gives it the same outline as the flat d20
local POINT_FIRST <const> = Polyhedra.makeTilt("d20", 0, -37.377, 18)
local POINT_FIRST_RADIUS <const> = 25 * math.sqrt(5)
local active = false
local dropStart = nil
local stopStart = nil
local stopFrom, stopTurn = 0, 0

Welcome = {}

function Welcome.start()
	active = true
	dropStart = nil
	stopStart = nil
end

function Welcome.isActive()
	if stopStart and playdate.getCurrentTimeMilliseconds() - stopStart >= STOP_TIME then
		active = false
	end
	return active
end

-- True until it has landed and can be rolled
function Welcome.isDropping()
	return active and (not dropStart or playdate.getCurrentTimeMilliseconds() - dropStart < DROP_TIME)
end

local function spinAngle(now)
	return (now - dropStart) / SPIN_TIME * FULL_TURN
end

-- Winds the spin down. Returns how long that takes
function Welcome.roll(now)
	stopStart = now
	stopFrom = spinAngle(now) % FULL_TURN
	-- A full turn is where it faces you, so go to the next one that isn't too close
	stopTurn = FULL_TURN - stopFrom
	if stopTurn < math.pi then stopTurn = stopTurn + FULL_TURN end
	return STOP_TIME
end

function Welcome.draw()
	local now = playdate.getCurrentTimeMilliseconds()
	if not dropStart then
		if Intro.isActive() then return end -- let the launch animation clear out first
		dropStart = now
	end

	local y = CENTER_Y
	local angle = spinAngle(now)
	if stopStart then
		local progress = math.min((now - stopStart) / STOP_TIME, 1)
		angle = stopFrom + stopTurn * (1 - (1 - progress) ^ 2)
		y = y - HOP * math.sin(math.pi * progress)
	elseif Welcome.isDropping() then
		y = playdate.easingFunctions.outBounce(now - dropStart, START_Y, CENTER_Y - START_Y, DROP_TIME)
	end
	if Settings.get("dice3D") then
		Polyhedra.draw("d20", CENTER_X, y, Polyhedra.RADIUS.d20, LEVEL, angle, AXIS, 1)
	else
		Polyhedra.draw("d20", CENTER_X, y, POINT_FIRST_RADIUS, POINT_FIRST, angle, AXIS, 1)
	end
end
