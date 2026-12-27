--!strict
-- What an Epic weapon look has of its own besides its shape: the colours of its trail, of its sparks and of its wave, and a few
-- short rays where it clashes or takes something off. One entry per look, by the id in WeaponLooks; whatever an entry leaves
-- out, and every look without one, is shown as always. Pure.
--
-- It must never change what one can read in a fight. So an entry has colours and nothing else: where a trail, a spark or a wave
-- is, how large, how many and for how long is the same for every look (CombatFeel, CombatEffects, CombatWaves), and the
-- colours are as bright as the usual ones, neither harder to see nor a lamp. V_Styles_Test holds each entry to that.

export type Wave = { read middle: Color3, read ends: Color3 }
export type Style = {
	trail: ColorSequence?, sparks: ColorSequence?,
	rays: ColorSequence?, -- only where Styles.RAYS says
	wave: Wave?, -- of a weapon whose ultimate is one
}

local Styles = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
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
	-- First light: white that turns to pale gold, and no orange, which is what usual sparks are.
	Daybreak = table.freeze({
		trail = ColorSequence.new(rgb(255, 250, 236), rgb(222, 188, 112)),
		sparks = ColorSequence.new(rgb(255, 250, 232), rgb(238, 196, 100)),
		rays = ColorSequence.new(rgb(255, 246, 214), rgb(244, 208, 124)),
		wave = table.freeze({ middle = rgb(255, 250, 232), ends = rgb(240, 186, 84) }),
	}),
}) :: { [string]: Style }

-- That of a weapon in somebody's hand: of its look, if this is the weapon that the blow was struck with.
function Styles.of(look: string?, held: string?, weapon: string?): Style?
	return if look and held == weapon then Styles.all[look] else nil
end

return Styles
