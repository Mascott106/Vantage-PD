-- Detects a deliberate wrist shake using frame-to-frame accelerometer deltas.
-- Requiring several spikes in a short window filters out gentle tilts and setting
-- the Playdate down on a table, and the sensor stays off whenever not needed
local THRESHOLD_SQ <const> = 1.1 * 1.1 -- g-force delta squared per frame
local WINDOW_SIZE <const> = 14 -- ~280ms at 50 fps
local REQUIRED_HITS <const> = 3 -- spikes needed inside the window
local COOLDOWN_MS <const> = 700 -- ignore the tail end of the same shake

local active = false
local lastX, lastY, lastZ = nil, nil, nil
local hits = {}
local head = 1
local hitCount = 0
local lastTrigger = 0

local function reset()
	lastX, lastY, lastZ = nil, nil, nil
	for i = 1, WINDOW_SIZE do
		hits[i] = 0
	end
	head = 1
	hitCount = 0
end
reset()

Shake = {}

function Shake.setActive(shouldRun)
	shouldRun = not not shouldRun
	if shouldRun == active then return end
	active = shouldRun
	reset()
	lastTrigger = 0 -- each start is a fresh session, so no leftover cooldown
	if active then
		playdate.startAccelerometer()
	else
		playdate.stopAccelerometer()
	end
end

-- Call once per frame while active. Returns true on the frame a shake triggers
function Shake.update()
	if not active then return false end

	local x, y, z = playdate.readAccelerometer()
	if not x then return false end

	if not lastX then
		lastX, lastY, lastZ = x, y, z
		return false
	end

	local dx, dy, dz = x - lastX, y - lastY, z - lastZ
	lastX, lastY, lastZ = x, y, z

	local now = playdate.getCurrentTimeMilliseconds()
	if now - lastTrigger < COOLDOWN_MS then
		return false
	end

	local hit = (dx * dx + dy * dy + dz * dz >= THRESHOLD_SQ) and 1 or 0
	hitCount = hitCount - hits[head] + hit
	hits[head] = hit
	head = head % WINDOW_SIZE + 1

	if hitCount >= REQUIRED_HITS then
		lastTrigger = now
		reset()
		lastX, lastY, lastZ = x, y, z
		return true
	end
	return false
end
