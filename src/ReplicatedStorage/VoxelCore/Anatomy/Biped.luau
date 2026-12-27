--!strict
-- Two arms, two legs, a head: players and human opponents, and the frame of every larger thing that walks upright.

local BodyPlan = require(script.Parent.Parent.BodyPlan)

local HEAD, TORSO, LEFT_ARM, RIGHT_ARM, LEFT_LEG, RIGHT_LEG = 1, 2, 3, 4, 5, 6
local span, limb = BodyPlan.span, BodyPlan.limb
local CHEST, HIPS = span("Torso", 0.6, 1), span("Pelvis", 0, 0.5)

return {
	name = "Biped",
	regions = {
		Head = HEAD, Neck = HEAD, Torso = TORSO, Pelvis = TORSO,
		LeftUpperArm = LEFT_ARM, LeftForearm = LEFT_ARM, LeftHand = LEFT_ARM,
		RightUpperArm = RIGHT_ARM, RightForearm = RIGHT_ARM, RightHand = RIGHT_ARM,
		LeftThigh = LEFT_LEG, LeftShin = LEFT_LEG, LeftFoot = LEFT_LEG,
		RightThigh = RIGHT_LEG, RightShin = RIGHT_LEG, RightFoot = RIGHT_LEG,
	},
	core = TORSO,
	feet = { "LeftFoot", "RightFoot" },
	limbs = {
		RightArm = { kind = "Arm", upper = "RightUpperArm", lower = "RightForearm", tail = "RightHand", side = 1, grip = "RightHand" },
		LeftArm = { kind = "Arm", upper = "LeftUpperArm", lower = "LeftForearm", tail = "LeftHand", side = -1, grip = "LeftHand" },
		RightLeg = { kind = "Leg", upper = "RightThigh", lower = "RightShin", tail = "RightFoot", side = 1 },
		LeftLeg = { kind = "Leg", upper = "LeftThigh", lower = "LeftShin", tail = "LeftFoot", side = -1 },
	},
	parts = {
		{ name = "Torso", kind = "Vital", region = TORSO, keep = 0.5, link = { from = CHEST, to = HIPS, keep = 0.25 }, cause = "TorsoSplit" },
		{ name = "Head", kind = "Vital", region = HEAD, keep = 0.5, link = { from = span("Head", 0.4, 1), to = CHEST, keep = BodyPlan.LINK_KEEP }, cause = "HeadLost",
			whole = span("Head"), split = "HeadSplit" },
		limb("LeftArm", "Arm", LEFT_ARM, "LeftHand", CHEST), limb("RightArm", "Arm", RIGHT_ARM, "RightHand", CHEST),
		limb("LeftLeg", "Leg", LEFT_LEG, "LeftFoot", HIPS), limb("RightLeg", "Leg", RIGHT_LEG, "RightFoot", HIPS),
	},
	gaits = { [2] = "Normal", [1] = "Hop" },
	plateKeep = 0.4,
	animator = "Biped",
	natural = { "Kick" },
	eyes = "Head",
	radius = 1.1, weight = 1,
} :: BodyPlan.Anatomy
