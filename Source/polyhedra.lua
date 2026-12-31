import "CoreLibs/graphics"

local gfx <const> = playdate.graphics
local cos <const>, sin <const>, rad <const> = math.cos, math.sin, math.rad
local unpack <const> = table.unpack

-- The 3D dice. Each one is a list of corners plus the direction each side faces,
-- and the sides and edges get worked out from those when the app loads.
-- Corners are stored the way the die sits at rest, so spinning by a full turn
-- always brings it back to the same spot
local FULL_TURN <const> = 2 * math.pi
local GOLDEN <const> = (1 + math.sqrt(5)) / 2

local function dot(a, b)
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

local function cross(a, b)
	return {a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1]}
end

local function scaled(a, scale)
	return {a[1] * scale, a[2] * scale, a[3] * scale}
end

local function minus(a, b)
	return {a[1] - b[1], a[2] - b[2], a[3] - b[3]}
end

local function normalized(a)
	return scaled(a, 1 / math.sqrt(dot(a, a)))
end

local function average(points)
	local x, y, z = 0, 0, 0
	for _, p in ipairs(points) do
		x, y, z = x + p[1], y + p[2], z + p[3]
	end
	return {x / #points, y / #points, z / #points}
end

-- Every mix of plus and minus for each point, with x, y and z taking turns
local function mirrored(...)
	local points, seen = {}, {}
	for _, p in ipairs({...}) do
		for turn = 0, 2 do
			local a, b, c = p[turn % 3 + 1], p[(turn + 1) % 3 + 1], p[(turn + 2) % 3 + 1]
			for signs = 0, 7 do
				local x = signs & 1 == 0 and a or -a
				local y = signs & 2 == 0 and b or -b
				local z = signs & 4 == 0 and c or -c
				local key = string.format("%.2f %.2f %.2f", x + 0.0, y + 0.0, z + 0.0):gsub("%-0%.00", "0.00")
				if not seen[key] then
					seen[key] = true
					points[#points + 1] = {x, y, z}
				end
			end
		end
	end
	return points
end

-- The d10 is the odd one out: a point at each end and a zigzag around the middle
local function makeD10()
	local tip, width = 1.1, 1
	local zigzag = tip * math.tan(math.pi / 10) ^ 2 -- just enough to keep the sides flat
	local corners, sides = {{0, 0, tip}, {0, 0, -tip}}, {}
	for i = 0, 9 do
		local angle = i * math.pi / 5
		local x, y, up = math.cos(angle), math.sin(angle), i % 2 == 0 and 1 or -1
		corners[#corners + 1] = {width * x, width * y, -up * zigzag}
		sides[#sides + 1] = {(tip + zigzag) * x, (tip + zigzag) * y, up * width}
	end
	return corners, sides
end

local function turnedX(p, angle)
	local cos, sin = math.cos(angle), math.sin(angle)
	return {p[1], p[2] * cos - p[3] * sin, p[2] * sin + p[3] * cos}
end

local function turnedY(p, angle)
	local cos, sin = math.cos(angle), math.sin(angle)
	return {p[1] * cos + p[3] * sin, p[2], p[3] * cos - p[1] * sin}
end

-- The corners that touch a side, in order around it
local function findSide(corners, direction)
	local furthest = -math.huge
	for _, corner in ipairs(corners) do
		furthest = math.max(furthest, dot(corner, direction))
	end
	local side, points = {}, {}
	for i, corner in ipairs(corners) do
		if dot(corner, direction) > furthest - 0.001 then
			side[#side + 1] = i
			points[#points + 1] = corner
		end
	end

	local middle = average(points)
	local across = minus(points[1], middle)
	local along = cross(direction, across)
	local angles = {}
	for i, index in ipairs(side) do
		local p = minus(points[i], middle)
		angles[index] = math.atan(dot(p, along), dot(p, across))
	end
	table.sort(side, function(a, b) return angles[a] < angles[b] end)
	return side, middle
end

-- Turns the first side to face you, then leans the die by pitch and yaw (in degrees)
-- so you can see around it. edgeUp puts a flat edge at the top instead of a corner
local function makeSolid(corners, directions, options)
	local size = 0
	for _, corner in ipairs(corners) do
		size = math.max(size, math.sqrt(dot(corner, corner)))
	end

	local front = normalized(directions[1])
	local side, middle = findSide(corners, front)
	local top = corners[options.top or side[1]]
	if options.edgeUp then
		top = average({corners[side[1]], corners[side[2]]})
	end
	local down = normalized(minus(middle, top))
	local sideways = cross(down, front)

	local function settle(p, scale)
		p = {dot(p, sideways) * scale, dot(p, down) * scale, dot(p, front) * scale}
		return turnedY(turnedX(p, math.rad(options.pitch or 0)), math.rad(options.yaw or 0))
	end

	local solid = {corners = {}, directions = {}, sides = {}, edges = {}}
	for i, corner in ipairs(corners) do
		solid.corners[i] = settle(corner, 1 / size)
	end
	local edges = {}
	for i, direction in ipairs(directions) do
		solid.directions[i] = settle(normalized(direction), 1)
		local corner = findSide(solid.corners, solid.directions[i])
		solid.sides[i] = corner
		for j, a in ipairs(corner) do
			local b = corner[j % #corner + 1]
			local key = math.min(a, b) * 100 + math.max(a, b)
			if edges[key] then
				edges[key][4] = i
			else
				edges[key] = {a, b, i}
				solid.edges[#solid.edges + 1] = edges[key]
			end
		end
	end

	-- Numbers go in the middle of the front side, or a little lower where it's narrow
	local label = settle(middle, 1 / size)
	solid.label = {label[1], label[2] + (options.labelDrop or 0), label[3]}
	solid.mirrorYaw = -2 * (options.yaw or 0) -- turning this far leans it the other way
	return solid
end

local ICOSAHEDRON <const> = mirrored({0, 1, GOLDEN})
local DODECAHEDRON <const> = mirrored({1, 1, 1}, {0, GOLDEN, 1 / GOLDEN})
local CUBE <const> = mirrored({1, 1, 1})
local OCTAHEDRON <const> = mirrored({1, 0, 0})
local TETRAHEDRON <const> = {{1, 1, 1}, {1, -1, -1}, {-1, 1, -1}, {-1, -1, 1}}
local TETRAHEDRON_SIDES <const> = {{-1, -1, -1}, {-1, 1, 1}, {1, -1, 1}, {1, 1, -1}}
local D10_CORNERS <const>, D10_SIDES <const> = makeD10()

local solids <const> = {
	d4 = makeSolid(TETRAHEDRON, TETRAHEDRON_SIDES, {pitch = -8, yaw = 30}),
	d6 = makeSolid(CUBE, OCTAHEDRON, {pitch = -20, yaw = 25, edgeUp = true}),
	d8 = makeSolid(OCTAHEDRON, CUBE, {pitch = 14, yaw = 8}),
	d10 = makeSolid(D10_CORNERS, D10_SIDES, {pitch = 12, top = 1, labelDrop = 0.065}),
	d12 = makeSolid(DODECAHEDRON, ICOSAHEDRON, {}),
	d20 = makeSolid(ICOSAHEDRON, DODECAHEDRON, {labelDrop = 0.06}),
}

Polyhedra = {}

-- From the middle to the furthest corner. They're picked so the dice look about the same size
Polyhedra.RADIUS = {d4 = 62, d6 = 56, d8 = 57, d10 = 54, d12 = 52, d20 = 58}

-- The most each die can be off from its usual resting angle, in degrees.
-- The d10 and d20 barely have room for their numbers, so they hardly roll
local WOBBLE <const> = {
	d4 = {yaw = 8, pitch = 5, roll = 9},
	d6 = {yaw = 8, pitch = 6, roll = 9},
	d8 = {yaw = 8, pitch = 5, roll = 8},
	d10 = {yaw = 10, pitch = 4, roll = 3},
	d12 = {yaw = 9, pitch = 9, roll = 10},
	d20 = {yaw = 9, pitch = 6, roll = 0},
}

-- Turns by yaw, then pitch, then roll. Gives back the three rows of the matrix
local function computeTurn(tilt)
	local yaw, pitch, roll = rad(tilt.yaw), rad(tilt.pitch), rad(tilt.roll)
	local cy, sy = cos(yaw), sin(yaw)
	local cp, sp = cos(pitch), sin(pitch)
	local cr, sr = cos(roll), sin(roll)
	return cr * cy - sr * sp * sy, -sr * cp, cr * sy + sr * sp * cy,
		sr * cy + cr * sp * sy, cr * cp, sr * sy - cr * sp * cy,
		-cp * sy, sp, cp * cy
end

local function getTurn(tilt)
	local turn = tilt.turn
	if turn then
		return turn[1], turn[2], turn[3], turn[4], turn[5], turn[6], turn[7], turn[8], turn[9]
	end
	return computeTurn(tilt)
end

-- How a die sits once it lands, compared to its usual resting angle
function Polyhedra.makeTilt(name, yaw, pitch, roll)
	local tilt = {yaw = yaw or 0, pitch = pitch or 0, roll = roll or 0}

	-- Leaning puts it off to one side, so find what it takes to center it
	local xx, xy, xz, yx, yy, yz, zx, zy, zz = computeTurn(tilt)
	tilt.turn = {xx, xy, xz, yx, yy, yz, zx, zy, zz}
	local left, right, top, bottom = 1, -1, 1, -1
	for _, corner in ipairs(solids[name].corners) do
		local x = xx * corner[1] + xy * corner[2] + xz * corner[3]
		local y = yx * corner[1] + yy * corner[2] + yz * corner[3]
		left, right = math.min(left, x), math.max(right, x)
		top, bottom = math.min(top, y), math.max(bottom, y)
	end
	tilt.x, tilt.y = -(left + right) / 2, -(top + bottom) / 2
	return tilt
end

-- A little different every time, and half of them lean the other way.
-- An amount under 1 tones it down
function Polyhedra.randomTilt(name, amount)
	local wobble = WOBBLE[name]
	local function upTo(most) return (math.random() * 2 - 1) * most * (amount or 1) end
	local yaw = math.random(1, 2) == 1 and solids[name].mirrorYaw or 0
	return Polyhedra.makeTilt(name, yaw + upTo(wobble.yaw), upTo(wobble.pitch), upTo(wobble.roll))
end

-- Reused for every die so drawing doesn't leave a pile of tables behind
local xs, ys, facing, outline, blended = {}, {}, {}, {}, {}

-- Partway between two tilts. Only good until the next call
function Polyhedra.blendTilts(from, to, amount)
	blended.yaw = from.yaw + (to.yaw - from.yaw) * amount
	blended.pitch = from.pitch + (to.pitch - from.pitch) * amount
	blended.roll = from.roll + (to.roll - from.roll) * amount
	blended.x = from.x + (to.x - from.x) * amount
	blended.y = from.y + (to.y - from.y) * amount
	return blended
end

-- Draws a die spun around an axis, which should be 1 long. An angle of 0 is at rest.
-- lineWidth only thickens the outside. Returns where the middle of its number goes
function Polyhedra.draw(name, x, y, radius, tilt, angle, axis, lineWidth)
	local solid = solids[name]
	x, y = x + radius * tilt.x, y + radius * tilt.y

	-- Spin first, then tilt
	local xx, xy, xz, yx, yy, yz, zx, zy, zz = getTurn(tilt)
	local label = solid.label
	local labelX = x + radius * (xx * label[1] + xy * label[2] + xz * label[3])
	local labelY = y + radius * (yx * label[1] + yy * label[2] + yz * label[3])
	if angle ~= 0 then
		local c, s = cos(angle), sin(angle)
		local ax, ay, az = axis[1], axis[2], axis[3]
		local rest = 1 - c
		local axx, axy, axz = c + ax * ax * rest, ax * ay * rest - az * s, ax * az * rest + ay * s
		local ayx, ayy, ayz = ay * ax * rest + az * s, c + ay * ay * rest, ay * az * rest - ax * s
		local azx, azy, azz = az * ax * rest - ay * s, az * ay * rest + ax * s, c + az * az * rest
		xx, xy, xz = xx * axx + xy * ayx + xz * azx, xx * axy + xy * ayy + xz * azy, xx * axz + xy * ayz + xz * azz
		yx, yy, yz = yx * axx + yy * ayx + yz * azx, yx * axy + yy * ayy + yz * azy, yx * axz + yy * ayz + yz * azz
		zx, zy, zz = zx * axx + zy * ayx + zz * azx, zx * axy + zy * ayy + zz * azy, zx * axz + zy * ayz + zz * azz
	end

	for i, corner in ipairs(solid.corners) do
		local cx, cy, cz = corner[1], corner[2], corner[3]
		xs[i] = x + radius * (xx * cx + xy * cy + xz * cz)
		ys[i] = y + radius * (yx * cx + yy * cy + yz * cz)
	end

	-- Fill in the sides facing you, so the die covers whatever's behind it
	gfx.setColor(gfx.getBackgroundColor())
	for i, direction in ipairs(solid.directions) do
		facing[i] = zx * direction[1] + zy * direction[2] + zz * direction[3] > 0.001
		if facing[i] then
			local side = solid.sides[i]
			for j, corner in ipairs(side) do
				outline[j * 2 - 1], outline[j * 2] = xs[corner], ys[corner]
			end
			gfx.fillPolygon(unpack(outline, 1, #side * 2))
		end
	end

	gfx.setColor(gfx.kColorBlack)
	for _, edge in ipairs(solid.edges) do
		local a, b = edge[1], edge[2]
		local first, second = facing[edge[3]], facing[edge[4]]
		if first or second then
			gfx.setLineWidth(first ~= second and lineWidth or 1)
			gfx.drawLine(xs[a], ys[a], xs[b], ys[b])
		end
	end
	gfx.setLineWidth(1)

	return labelX, labelY
end
-- A random direction to tumble in, mostly toward or away from you
function Polyhedra.randomAxis()
	local angle = math.random() * FULL_TURN
	return normalized({math.cos(angle), math.sin(angle), math.random() * 0.6 - 0.3})
end
