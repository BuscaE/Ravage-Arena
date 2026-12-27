--!strict
-- What an Epic weapon look has of its own besides its shape: the colours of its trail, of its sparks and of its wave, and a few
-- short rays where it clashes or takes something off. One entry per look, by the id in WeaponLooks; whatever an entry leaves
-- out, and every look without one, is shown as always. Pure.
--
-- It must never change what one can read in a fight. So an entry has colours and nothing else: where a trail, a spark or a wave
-- is, how large, how many and for how long is the same for every look (CombatFeel, CombatEffects, CombatWaves), and the
-- colours are neither harder to see on any ground than the usual ones nor a lamp. V_Styles_Test holds each entry to that, and
-- to the other half of it: that from fifteen studs away one knows at once which look it is. What tells it is a full colour, not a
-- bright one: next to white, on sand, pale gold is white as well.

export type Wave = { read middle: Color3, read ends: Color3 }
export type Style = {
	trail: { ColorSequence }?, -- stripes side by side, the last at the tip; together they are as wide as the usual trail
	sparks: ColorSequence?,
	rays: ColorSequence?, -- only where Styles.RAYS says
	wave: Wave?, -- of a weapon whose ultimate is one
}

local Styles = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Of a stripe: where it is new, a third of its time later, and where it goes.
local function fading(new: Color3, soon: Color3, old: Color3): ColorSequence
	return ColorSequence.new({ ColorSequenceKeypoint.new(0, new), ColorSequenceKeypoint.new(0.35, soon), ColorSequenceKeypoint.new(1, old) })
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
}) :: { [string]: Style }

-- That of a weapon in somebody's hand: of its look, if this is the weapon that the blow was struck with.
function Styles.of(look: string?, held: string?, weapon: string?): Style?
	return if look and held == weapon then Styles.all[look] else nil
end

return Styles
