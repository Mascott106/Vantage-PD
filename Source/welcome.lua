import "CoreLibs/graphics"
import "CoreLibs/easing"

local gfx <const> = playdate.graphics

-- The spinning d20 that opens the tutorial. It drops in, spins until you roll,
-- then stops point first. From there its outline is the same 10-sided shape
-- as the regular d20, so the real die can take over without a jump
local DROP_TIME <const> = 900 -- ms
local SPIN_TIME <const> = 2400 -- ms for one full turn while it waits
local STOP_TIME <const> = 800 -- ms from pressing A to showing the number
local HOP <const> = 20 -- how high it jumps when you roll
local CENTER_X <const> = 200
local CENTER_Y <const> = 110
local START_Y <const> = -60
local FULL_TURN <const> = 2 * math.pi

-- The outline should end up as wide as the regular d20, which has a radius of 50
local RING <const> = 2 / math.sqrt(5)
local RADIUS <const> = 50 / RING

-- Corners: one in front, two rings of five, and one in back
local corners <const> = {{0, 0, 1}}
for ring = 0, 1 do
	for i = 0, 4 do
		local angle = (i * 2 + ring) * math.pi / 5
		corners[#corners + 1] = {RING * math.cos(angle), RING * math.sin(angle), (1 - ring * 2) / math.sqrt(5)}
	end
end
corners[12] = {0, 0, -1}

local faces <const> = {}
for i = 0, 4 do
	local front, nextFront = 2 + i, 2 + (i + 1) % 5
	local back, nextBack = 7 + i, 7 + (i + 1) % 5
	faces[#faces + 1] = {1, front, nextFront}
	faces[#faces + 1] = {front, back, nextFront}
	faces[#faces + 1] = {back, nextBack, nextFront}
	faces[#faces + 1] = {12, back, nextBack}
end

-- It spins around a tilted line so you see every side
local axisLength <const> = math.sqrt(0.4 ^ 2 + 0.9 ^ 2 + 0.25 ^ 2)
local AXIS_X <const>, AXIS_Y <const>, AXIS_Z <const> = 0.4 / axisLength, 0.9 / axisLength, 0.25 / axisLength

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

local function drawD20(x, y, angle)
	local cos, sin = math.cos(angle), math.sin(angle)
	local xs, ys, zs = {}, {}, {}
	for i, corner in ipairs(corners) do
		local cx, cy, cz = corner[1], corner[2], corner[3]
		local along = (AXIS_X * cx + AXIS_Y * cy + AXIS_Z * cz) * (1 - cos)
		xs[i] = x + RADIUS * (cx * cos + (AXIS_Y * cz - AXIS_Z * cy) * sin + AXIS_X * along)
		ys[i] = y + RADIUS * (cy * cos + (AXIS_Z * cx - AXIS_X * cz) * sin + AXIS_Y * along)
		zs[i] = cz * cos + (AXIS_X * cy - AXIS_Y * cx) * sin + AXIS_Z * along
	end

	-- Only the sides facing you
	for _, face in ipairs(faces) do
		local a, b, c = face[1], face[2], face[3]
		if zs[a] + zs[b] + zs[c] > 0 then
			gfx.drawLine(xs[a], ys[a], xs[b], ys[b])
			gfx.drawLine(xs[b], ys[b], xs[c], ys[c])
			gfx.drawLine(xs[c], ys[c], xs[a], ys[a])
		end
	end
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
	drawD20(CENTER_X, y, angle)
end
