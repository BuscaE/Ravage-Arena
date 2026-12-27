--!strict
-- A heavy ape: the biped's frame, with a jaw, and fingers that close around what it seizes. It is too heavy to hop: with
-- one leg it goes on over its knuckles.

local BodyPlan = require(script.Parent.Parent.BodyPlan)
local Biped = require(script.Parent.Biped)

local regions = table.clone(Biped.regions)
regions.Jaw, regions.LeftFingers, regions.RightFingers = regions.Head, regions.LeftHand, regions.RightHand

local Ravager: BodyPlan.Anatomy = table.clone(Biped)
Ravager.name = "Ravager"
Ravager.regions = regions
Ravager.gaits = { [2] = "Normal", [1] = "Limp" }
Ravager.natural = { "RavagerFists", "Kick" } -- the kick is what is left to it without arms
Ravager.radius, Ravager.weight, Ravager.clings = 2.4, 3, 1
-- It stands on its arms and holds them out in front, so they are hit most. They have to be worked on: three to five clean sword
-- blows at one place, where a cut across is only 9 to 16 voxels.
local FIRM = 2.5
-- Its legs are short and not held out: they have to be worked on as well, or it is on its knuckles after five seconds.
local LEGS = 1.8
Ravager.firm = {
	LeftUpperArm = FIRM, LeftForearm = FIRM, LeftHand = FIRM, RightUpperArm = FIRM, RightForearm = FIRM, RightHand = FIRM,
	LeftThigh = LEGS, LeftShin = LEGS, RightThigh = LEGS, RightShin = LEGS,
}
-- A hammer is the best at it: two or three swings. Only one that comes down squarely on the shoulder needs no second.
Ravager.dense = { LeftUpperArm = 3.2, LeftForearm = 1.6, RightUpperArm = 3.2, RightForearm = 1.6 }
return Ravager
