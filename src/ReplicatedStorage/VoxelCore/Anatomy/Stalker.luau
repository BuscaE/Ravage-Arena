--!strict
-- A hunter on four legs. Each leg it loses costs it speed: on three it limps, on two it drags itself, on fewer it dies.

local BodyPlan = require(script.Parent.Parent.BodyPlan)

local HEAD, TORSO, JAW, TAIL = 1, 2, 7, 8
local FRONT_LEFT, FRONT_RIGHT, BACK_LEFT, BACK_RIGHT = 3, 4, 5, 6
local span, limb = BodyPlan.span, BodyPlan.limb
-- The spine runs along Z; 0 is the front end.
local CHEST, HIPS = span("Chest", 0, 0.6, "Z"), span("Pelvis", 0.4, 1, "Z")

local regions: { [string]: number } = {
	Pelvis = TORSO, Spine = TORSO, Chest = TORSO, Neck = HEAD, Head = HEAD, Jaw = JAW, Tail1 = TAIL, Tail2 = TAIL, Tail3 = TAIL,
}
local limbs: { [string]: BodyPlan.Limb } = {
	Jaw = { kind = "Jaw", upper = "Head", lower = "Jaw", side = 0, grip = "Jaw" },
}
local parts: { BodyPlan.Part } = {
	{ name = "Torso", kind = "Vital", region = TORSO, keep = 0.5, link = { from = CHEST, to = HIPS, keep = 0.25 }, cause = "TorsoSplit" },
	{ name = "Head", kind = "Vital", region = HEAD, keep = 0.5, link = { from = span("Head", 0, 0.6, "Z"), to = CHEST, keep = BodyPlan.LINK_KEEP }, cause = "HeadLost",
		whole = span("Head"), split = "HeadSplit" },
	{ name = "Jaw", kind = "Other", region = JAW, keep = 0.5 },
	{ name = "Tail", kind = "Other", region = TAIL, keep = 0.5 },
}
local feet: { string } = {}
for _, leg in { { "FrontLeft", FRONT_LEFT, -1 }, { "FrontRight", FRONT_RIGHT, 1 }, { "BackLeft", BACK_LEFT, -1 }, { "BackRight", BACK_RIGHT, 1 } } :: { { any } } do
	local name: string, region: number, side: number = leg[1], leg[2], leg[3]
	local front = string.sub(name, 1, 5) == "Front"
	local paw = name .. "Paw"
	regions[name .. "Upper"], regions[name .. "Lower"], regions[paw] = region, region, region
	limbs[name .. "Leg"] = {
		kind = "Leg", upper = name .. "Upper", lower = name .. "Lower", tail = paw, side = side, grip = if front then paw else nil,
	}
	table.insert(parts, limb(name .. "Leg", "Leg", region, paw, if front then CHEST else HIPS))
	table.insert(feet, paw)
end

return {
	name = "Stalker",
	regions = regions, core = TORSO,
	feet = feet, limbs = limbs, parts = parts,
	gaits = { [4] = "Normal", [3] = "Limp", [2] = "Crawl" },
	plateKeep = 0.4,
	animator = "Quadruped",
	natural = { "StalkerClaws" },
	eyes = "Head",
	radius = 2.6, weight = 1.5, clings = 1,
	-- So slender a trunk one Chop from the side would go right through. The neck is the way to end it, but not with one blow
	-- into its first leap.
	firm = { Chest = 4.5, Spine = 4.5, Pelvis = 4.5, Neck = 3, Head = 3 },
} :: BodyPlan.Anatomy
