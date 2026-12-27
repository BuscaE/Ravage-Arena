--!strict
-- A giant in plates. Its life is the core in its chest: legs, arms and even the head only cost it what they were good for.
-- Without a leg it falls to its knees, and what was out of reach comes down to the players.

local BodyPlan = require(script.Parent.Parent.BodyPlan)
local Biped = require(script.Parent.Biped)

local CORE = 7 -- a region of its own, after the biped's six
local regions = table.clone(Biped.regions)
regions.Core = CORE

local parts: { BodyPlan.Part } = {
	{ name = "Core", kind = "Vital", region = CORE, keep = 0.5, cause = "CoreLost" },
}
for _, part in Biped.parts do
	local own = table.clone(part)
	if own.name == "Head" then
		own.kind, own.cause, own.whole, own.split = "Other", nil, nil, nil
	end
	table.insert(parts, own)
end

local Colossus: BodyPlan.Anatomy = table.clone(Biped)
Colossus.name = "Colossus"
Colossus.regions = regions
Colossus.parts = parts
Colossus.rests = { "Pelvis" }
Colossus.gaits = { [2] = "Normal", [1] = "Kneel", [0] = "Kneel" }
Colossus.natural = { "ColossusFists" }
Colossus.radius, Colossus.weight = 3, 10
-- Measured at a leg, ten ways of going at it: 3.1 swings of a hammer (2 to 4) or 5.4 slashes of a longsword (4 to 6) bring it down.
-- On its knees, struck where the core shines through its chest: 4 Smashes, 5 to 7 Chops, 5 to 8 swings of a hammer or 10 to 14
-- slashes. Without `dense` one Smash did it.
Colossus.clings = 1.3
Colossus.dense = { Torso = 3, Pelvis = 3, Core = 10 }
return Colossus
