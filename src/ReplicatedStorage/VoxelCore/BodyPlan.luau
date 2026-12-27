--!strict
-- What a body consists of, as data. Each module in Anatomy describes one kind of body in these terms: which bones it has
-- and what they are for. Kit reads a character's voxels and applies its anatomy to them. Nothing here names a bone.

local Integrity = require(script.Parent.Integrity)

-- The flesh of one bone between two fractions of its length: upwards along Y, or from front to back along Z.
export type Span = { bone: string, from: number, to: number, along: ("Y" | "Z")? }
export type Limb = {
	kind: "Arm" | "Leg" | "Jaw",
	upper: string, lower: string, tail: string?, -- bones; tail: hand or foot
	side: number, -- +1 right, -1 left, 0 in the middle
	-- Entry of the kit data's `grips` with the point where the limb holds or strikes. nil: the middle of the sole.
	grip: string?,
}
export type Part = {
	name: string, kind: Integrity.Kind, region: number,
	keep: number, -- fraction of its voxels that must remain
	tip: Span?, tipKeep: number?,
	link: { from: Span, to: Span, keep: number }?,
	cause: string?, -- of death, for Vital parts
	whole: Span?, split: string?, -- flesh that must also hang together by itself (Integrity.Part), and the cause of death when it does not
}
export type Anatomy = {
	name: string,
	regions: { [string]: number }, -- bone -> region; Torso is 2 in every body, 16 and more are plates
	core: number, -- the region that is the body itself when a cut divides it
	feet: { string }, -- bones that stand on the ground
	rests: { string }?, -- bones it lies on once it has no leg left
	limbs: { [string]: Limb }, -- what moves, holds and strikes
	parts: { Part }, -- vital ones first: the first that fails is the cause of death
	gaits: { [number]: Integrity.Gait }, -- by the number of legs that work; none given = it does not live on so few
	plateKeep: number, -- fraction of an armour plate below which the rest of it falls off
	animator: string, -- module in Anim with new(spec); the body stands still while there is none
	natural: { string }, -- weapons that are part of the body
	eyes: string, -- the bone it sees with
	radius: number, -- studs around its middle that belong to it
	weight: number, -- 1 = a human; a blow shoves a body that much less
	-- How firmly its flesh holds a blade: one sticks after DamageProfile.depth / clings square studs. nil, as in everybody of
	-- a man's size: it passes through.
	clings: number?,
	firm: { [string]: number }?, -- by bone: how many times as firmly as `clings` it holds one there; nil: 1
	dense: { [string]: number }?, -- by bone: how many times as much a blunt blow must be worth to crush the same of it; nil: 1
}

local BodyPlan = {}

function BodyPlan.span(bone: string, from: number?, to: number?, along: ("Y" | "Z")?): Span
	return { bone = bone, from = from or 0, to = to or 1, along = along }
end

-- Shares of a limb that must remain for it to work, as for the first humanoid.
BodyPlan.LINK_KEEP, BodyPlan.LIMB_KEEP, BodyPlan.TIP_KEEP = 1 / 3, 1 / 3, 0.4

-- An arm or a leg: it works while enough of it, and of its hand or foot, holds on to the trunk well enough.
function BodyPlan.limb(name: string, kind: Integrity.Kind, region: number, tail: string, anchor: Span): Part
	local tip = BodyPlan.span(tail)
	return {
		name = name, kind = kind, region = region, keep = BodyPlan.LIMB_KEEP, tip = tip, tipKeep = BodyPlan.TIP_KEEP,
		link = { from = tip, to = anchor, keep = BodyPlan.LINK_KEEP },
	}
end

return BodyPlan
