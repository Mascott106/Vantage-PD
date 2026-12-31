local snd <const> = playdate.sound

local enabled = true

local function makeSynth(attack, decay, release)
	local synth = snd.synth.new(snd.kWaveTriangle)
	synth:setADSR(attack, decay, 0, release)
	return synth
end

local tickSynth = makeSynth(0.002, 0.025, 0.01)
local blipFirst = makeSynth(0.003, 0.05, 0.025)
local blipSecond = makeSynth(0.003, 0.055, 0.025)

NavSound = {}

function NavSound.setEnabled(isEnabled)
	enabled = isEnabled
end

-- Soft tick for switching dice or moving through menus
function NavSound.move()
	if not enabled then return end
	tickSynth:playNote(520, 0.18, 0.02)
end

-- Higher pair for advantage, lower pair for disadvantage, soft neutral blip for off
function NavSound.advantage(mode)
	if not enabled then return end
	if mode == "advantage" then
		local now = snd.getCurrentTime()
		blipFirst:playNote(523, 0.2, 0.035, now)
		blipSecond:playNote(659, 0.2, 0.04, now + 0.045)
	elseif mode == "disadvantage" then
		local now = snd.getCurrentTime()
		blipFirst:playNote(494, 0.2, 0.035, now)
		blipSecond:playNote(392, 0.2, 0.04, now + 0.045)
	else
		blipFirst:playNote(440, 0.15, 0.03)
	end
end

-- Brighter blip for changing a setting or opening an item
function NavSound.confirm()
	if not enabled then return end
	blipFirst:playNote(660, 0.2, 0.035)
end

-- Softer lower blip for backing out
function NavSound.back()
	if not enabled then return end
	blipFirst:playNote(392, 0.18, 0.04)
end
