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
return Ravager
