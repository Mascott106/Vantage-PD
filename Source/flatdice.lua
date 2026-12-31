import "CoreLibs/graphics"

local gfx <const> = playdate.graphics
local unpack <const> = table.unpack

-- The 2D dice. They're picked to look distinct on a small screen, not to be accurate
local RADIUS <const> = 50

-- The corners go around a circle, starting from the given angle in degrees
local function makeShape(count, start, spacing)
	local shape = {spacing = spacing, labelDrop = 0}
	for i = 0, count - 1 do
		local angle = math.rad(start + i * 360 / count)
		shape[#shape + 1] = RADIUS * math.cos(angle)
		shape[#shape + 1] = RADIUS * math.sin(angle)
	end
	return shape
end

local shapes <const> = {
	-- The triangle's number sits low, where there's more room
	d4 = {0, -29, 29, 29, -29, 29, spacing = 80, labelDrop = 15},
	d6 = makeShape(4, 45, 100),
	d8 = makeShape(8, 22.5, 110),
	d10 = makeShape(5, -90, 110),
	d12 = makeShape(6, 0, 110),
	d20 = makeShape(10, 0, 110),
	d100 = {circle = true, spacing = 110, labelDrop = 0},
}

FlatDice = {}

-- How far apart two of them sit
function FlatDice.getSpacing(name)
	return shapes[name].spacing
end

local points <const> = {} -- reused for every die

-- Draws a die and returns where the middle of its number goes
function FlatDice.draw(name, x, y, lineWidth)
	local shape = shapes[name]
	if shape.circle then
		-- Fill it in first so it covers whatever's behind it
		gfx.setColor(gfx.getBackgroundColor())
		gfx.fillCircleAtPoint(x, y, RADIUS)
		gfx.setColor(gfx.kColorBlack)
		gfx.setLineWidth(lineWidth)
		gfx.drawCircleAtPoint(x, y, RADIUS)
		gfx.setLineWidth(1)
		return x, y + shape.labelDrop
	end

	for i = 1, #shape, 2 do
		points[i], points[i + 1] = x + shape[i], y + shape[i + 1]
	end

	-- Fill it in first so it covers whatever's behind it
	gfx.setColor(gfx.getBackgroundColor())
	gfx.fillPolygon(unpack(points, 1, #shape))
	gfx.setColor(gfx.kColorBlack)
	gfx.setLineWidth(lineWidth)
	gfx.drawPolygon(unpack(points, 1, #shape))
	gfx.setLineWidth(1)

	return x, y + shape.labelDrop
end
