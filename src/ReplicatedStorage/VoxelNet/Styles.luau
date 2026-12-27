--!strict
-- What an Epic weapon look has of its own besides its shape: the colours of its trail, of its sparks and of its wave, and a few
-- short rays where it clashes or takes something off. One entry per look, by the id in WeaponLooks; whatever an entry leaves
-- out, and every look without one, is shown as always. Pure.
--
-- It must never change what one can read in a fight. So an entry has colours, and may share out what there is in another way:
-- where a trail, a spark or a wave is, how large, how many and for how long is the same for every look (CombatFeel,
-- CombatEffects, CombatWaves), nothing covers more than the usual, and the tip of a trail, which shows how far the weapon cuts, is
-- as easy to see on every ground. V_Styles_Test holds each entry to that, and to the other half of it: that from fifteen studs
-- away one knows at once which look it is. What tells it is a full colour, not a bright one: next to white, on sand, pale gold is
-- white as well, and whatever glows in a pale colour burns out to white.

export type Wave = { read middle: Color3, read ends: Color3 }
-- A stripe of a trail. width: its share of the whole. clear: how much of what is behind shows through, by age. Such stripes
-- are laid on what is behind them; the usual ones are half light, which makes pink of violet on sand.
export type Line = { read width: number, read clear: NumberSequence }
-- Images of a dash. They wear a pointed hood and go out from the feet upwards.
export type Ghost = { read body: Color3, read hood: Color3 }
-- Of a weapon that grows: the parts of its look with these names move `by` studs away from the axis through `middle`, along
-- the head and forwards only, both in the weapon's own size.
export type Giant = { read names: string, read middle: Vector3, read by: number }
export type Style = {
	trail: { ColorSequence }?, -- stripes side by side, the last at the tip; together they are as wide as the usual trail
	lines: { Line }?, -- one for each stripe; without them all are as wide as each other and fade like the usual trail
	sparks: ColorSequence?,
	rays: ColorSequence?, -- only where Styles.RAYS says
	flash: Color3?, -- where two weapons clash
	wave: Wave?, -- of a weapon whose ultimate is one
	ghost: Ghost?, giant: Giant?,
	ground: Wave?, -- cracks in the ground for a moment, where the weapon comes down
}

local Styles = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Of a stripe: where it is new, a third of its time later, and where it goes.
local function fading(new: Color3, soon: Color3, old: Color3): ColorSequence
	return ColorSequence.new({ ColorSequenceKeypoint.new(0, new), ColorSequenceKeypoint.new(0.35, soon), ColorSequenceKeypoint.new(1, old) })
end

local function clear(...: number): NumberSequence
	local keys, given = {}, { ... } -- age, how clear, age ...
	for i = 1, #given, 2 do
		table.insert(keys, NumberSequenceKeypoint.new(given[i], given[i + 1]))
	end
	return NumberSequence.new(keys)
end

-- The usual colours: what a style is measured against.
Styles.PLAIN = table.freeze({
	trail = ColorSequence.new(rgb(235, 243, 255), rgb(150, 170, 200)),
	sparks = ColorSequence.new(rgb(255, 236, 190), rgb(255, 140, 40)),
	wave = table.freeze({ middle = rgb(255, 244, 222), ends = rgb(255, 122, 40) }),
})

-- Kinds of blow (Feedback.KINDS) that throw rays: rare ones, and those that everybody near should notice anyway.
Styles.RAYS = table.freeze({ Clash = true, Sever = true, ArmorBreak = true }) :: { [string]: boolean }

Styles.all = table.freeze({
	-- A sunrise: nearly white, then gold, then deep amber towards the tip, and all of it deeper as it goes. No red, which is
	-- what wounds are.
	Daybreak = table.freeze({
		trail = table.freeze({
			fading(rgb(255, 244, 206), rgb(255, 226, 140), rgb(236, 186, 92)),
			fading(rgb(255, 210, 72), rgb(255, 190, 48), rgb(232, 150, 44)),
			fading(rgb(255, 174, 44), rgb(250, 156, 38), rgb(222, 132, 24)),
		}),
		sparks = ColorSequence.new(rgb(255, 190, 46), rgb(240, 140, 16)),
		rays = ColorSequence.new(rgb(255, 202, 66), rgb(250, 152, 20)),
		wave = table.freeze({ middle = rgb(255, 228, 140), ends = rgb(255, 176, 44) }),
	}),
	-- Smoke in glass, and quiet: a cold line at either edge and next to nothing between them, as if a pane had been cut through the
	-- air. The lines stay as they are and then go out at once.
	PhantomEdge = table.freeze({
		trail = table.freeze({
			fading(rgb(110, 30, 230), rgb(100, 20, 220), rgb(74, 16, 170)),
			fading(rgb(120, 90, 220), rgb(100, 70, 200), rgb(80, 50, 170)),
			fading(rgb(122, 34, 245), rgb(108, 20, 235), rgb(78, 16, 180)),
		}),
		lines = table.freeze({
			table.freeze({ width = 0.1, clear = clear(0, 0.5, 0.6, 0.55, 0.8, 1, 1, 1) }),
			table.freeze({ width = 0.76, clear = clear(0, 0.86, 0.5, 0.95, 0.8, 1, 1, 1) }),
			table.freeze({ width = 0.14, clear = clear(0, 0.32, 0.6, 0.38, 0.85, 1, 1, 1) }),
		}),
		sparks = ColorSequence.new(rgb(130, 50, 255), rgb(80, 20, 190)),
		rays = fading(rgb(150, 80, 255), rgb(110, 24, 235), rgb(70, 16, 170)), -- a candle that is blown out
		flash = rgb(110, 40, 230),
		ghost = table.freeze({ body = rgb(70, 16, 170), hood = rgb(100, 30, 200) }),
	}),
	-- A dark world with green light in its cracks, and heavy: little is seen of its way, only the rim shines, but the ground answers.
	Worldbreaker = table.freeze({
		trail = table.freeze({
			fading(rgb(6, 84, 44), rgb(4, 72, 38), rgb(4, 56, 30)),
			fading(rgb(0, 150, 72), rgb(0, 130, 62), rgb(0, 96, 46)),
			fading(rgb(20, 225, 100), rgb(0, 200, 86), rgb(0, 150, 66)),
		}),
		lines = table.freeze({
			table.freeze({ width = 0.35, clear = clear(0, 0.85, 0.5, 0.95, 0.7, 1, 1, 1) }),
			table.freeze({ width = 0.4, clear = clear(0, 0.8, 0.5, 0.93, 0.7, 1, 1, 1) }),
			table.freeze({ width = 0.25, clear = clear(0, 0.25, 0.4, 0.45, 0.75, 1, 1, 1) }),
		}),
		sparks = ColorSequence.new(rgb(20, 215, 96), rgb(0, 130, 62)),
		rays = fading(rgb(50, 235, 120), rgb(0, 200, 90), rgb(0, 120, 58)),
		flash = rgb(0, 190, 90),
		giant = table.freeze({ names = "^Plate%d$", middle = Vector3.new(0.32, 0, -3), by = 0.06 }),
		ground = table.freeze({ middle = rgb(0, 190, 88), ends = rgb(0, 150, 70) }),
	}),
}) :: { [string]: Style }

-- What an Epic character has besides its shape. Colours and names only: how it breathes, how high its smoke rises and how soon it is
-- dark is the same for all (Adorn, CombatGlow).
export type Smoke = { read on: string, read color: Color3 } -- on: the ornament from which it rises
export type Body = {
	read cold: Color3, -- of what shone, once it has left the living body
	read low: Color3?, -- of what shines where its breath is lowest; without it nothing breathes. Not the same colour times a share: on
	-- the screen the strongest channel of Neon burns out and stays full while the others sink, so a gold would turn to the orange of wounds
	read smoke: Smoke?,
}
Styles.COLD = rgb(46, 44, 48) -- of a skin without an entry
Styles.bodies = table.freeze({
	BrimstoneTyrant = table.freeze({
		cold = rgb(52, 48, 50),
		low = rgb(133, 123, 0), -- on the screen nine tenths of its gold (200, 130, 0)
		smoke = table.freeze({ on = "Pool", color = rgb(196, 186, 140) }),
	}),
}) :: { [string]: Body }

-- That of a weapon in somebody's hand: of its look, if this is the weapon that the blow was struck with.
function Styles.of(look: string?, held: string?, weapon: string?): Style?
	return if look and held == weapon then Styles.all[look] else nil
end

return Styles
