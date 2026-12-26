--!strict
-- Waves of an endless run against a stand-in, as fast as the computer can: for setting the numbers of Difficulty. The body
-- is whole again before every wave, so each can be played by itself, and how far somebody comes follows from what they
-- survive. No walls, no traps; those who come walk in from a few sides.

local Lab = game:GetService("ServerStorage").VoxelLab
local Arena = require(Lab.Arena)
local Director = require(Lab.AI.Director)
local Waves = require(Lab.Modes.Waves)
local StandIns = require(script.Parent.StandIns)

export type Result = {
	wave: number, theme: string, count: number, -- how many came
	won: boolean, fell: boolean, -- neither: time was up
	time: number, limbs: number, most: number, -- seconds; arms and legs lost; opponents that stood at once
}

local Runs = {}

local DT = 1 / 30 -- half the steps of the game: blows are swept, and it takes half the time
local FLAT = Vector3.new(1, 0, 1)
local FROM, RING = 22, 30 -- studs from the middle at which they come in, and at which the ground ends
local ENTRY = 0.9 -- seconds between two who come in

local function folder(): Folder
	local f = Instance.new("Folder")
	f.Parent = workspace
	return f
end

function Runs.wave(o: { difficulty: string, wave: number, seed: number, style: string, skill: string, seconds: number? }): Result
	local fight = Waves.new(o.difficulty, o.seed)(o.wave, 1)
	local arena: any = Arena.new(folder(), { hidden = folder() })
	local director: any = Director.new(arena, { seed = o.seed * 100 + o.wave, attackers = fight.attackers, visible = function() return true end, rouse = true })
	local fighter = arena:spawn({ kitName = "Player", weapon = "Longsword", loadout = { "Longsword", "Katana" }, frame = CFrame.identity })
	local person = StandIns.new(arena, fighter, o.style, o.skill, o.seed * 100 + o.wave)
	StandIns.confine(fighter.character, RING - 4)
	local rng = Random.new(o.seed * 31 + o.wave)
	local turn = rng:NextNumber(0, 2 * math.pi)
	local r: Result = { wave = o.wave, theme = fight.theme, count = #fight.comers, won = false, fell = false, time = 0, limbs = 0, most = 0 }
	local came, nextAt, here = 0, 0, {} :: { any }
	while r.time < (o.seconds or 120) do
		local standing, enemy, nearest = 0, nil :: any, math.huge
		for i = #here, 1, -1 do
			local f = here[i].fighter
			if f and f.status.alive then
				standing += 1
				local gap = ((f.character.now.frame.Position - fighter.character.now.frame.Position) * FLAT).Magnitude
				if gap < nearest then
					enemy, nearest = f, gap
				end
			else
				director:remove(table.remove(here, i))
			end
		end
		r.most = math.max(r.most, standing)
		if came < #fight.comers and standing < fight.together and r.time >= nextAt then
			came += 1
			nextAt = r.time + ENTRY
			local angle = turn + (came % fight.entrances) * 2 * math.pi / fight.entrances
			local at = Vector3.new(math.sin(angle), 0, math.cos(angle)) * FROM
			local spawn: any = table.clone(fight.comers[came])
			spawn.frame = CFrame.lookAt(at, fighter.character.now.frame.Position * FLAT)
			local foe = director:add(spawn)
			StandIns.confine(foe.fighter.character, RING)
			table.insert(here, foe)
			enemy = enemy or foe.fighter
			standing += 1
		end
		if standing == 0 or not fighter.status.alive then
			break
		end
		StandIns.step(person, arena, enemy, DT)
		director:step(DT)
		arena:step(DT)
		r.time += DT
	end
	r.fell = not fighter.status.alive
	r.won = not r.fell and came == #fight.comers and #here == 0
	r.limbs = 4 - fighter.status.arms - fighter.status.legs
	director:clear()
	arena:clear()
	return r
end

return Runs
