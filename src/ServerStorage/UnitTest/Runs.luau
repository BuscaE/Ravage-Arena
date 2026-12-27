--!strict
-- Waves of an endless run against a stand-in, as fast as the computer can: for setting the numbers of Difficulty. The body
-- is whole again before every wave, so each can be played by itself, and how far somebody comes follows from what they
-- survive. On a bare ring, where those who come walk in from a few sides, or (`look`) in the arena that the game would
-- choose for that wave, with its walls, gates and traps.

local Lab = game:GetService("ServerStorage").VoxelLab
local Arena = require(Lab.Arena)
local Encounters = require(Lab.Encounters.Encounters)
local Configure = require(Lab.Arenas.Configure)
local Guide = require(Lab.Arenas.Guide)
local Scene = require(Lab.Modes.Scene)
local Venue = require(Lab.Modes.Venue)
local Legs = require(Lab.Legs)
local Director = require(Lab.AI.Director)
local Waves = require(Lab.Modes.Waves)
local StandIns = require(script.Parent.StandIns)

export type Result = {
	wave: number, theme: string, count: number, -- how many came
	won: boolean, fell: boolean, -- neither: time was up
	time: number, limbs: number, most: number, -- seconds; arms and legs lost; opponents that stood at once
	layout: string?, traps: number, theirs: number, -- times that a trap has hurt the stand-in, and one of those who came
	cause: string?, blows: number, last: string?, -- what it died of, how many blows had reached it by then, and whose was the last: Raider/Chop
	fallen: number, -- opponents that went over an edge
	silence: number, quiet: string?, -- the longest time, in seconds, in which somebody stood there and nobody struck; who and where they were
	astray: number, gone: number, -- opponents that Encounters would have let in anew, and taken out, because they came near nobody
}
export type Options = {
	difficulty: string, wave: number, seed: number, style: string, skill: string, seconds: number?,
	arena: string?, look: ((folder: Instance) -> ())?, -- in this arena; look is t.here.look, which makes its parts solid
}

local Runs = {}

local DT = 1 / 30 -- half the steps of the game: blows are swept, and it takes half the time
local FLAT = Vector3.new(1, 0, 1)
local FROM, RING = 22, 30 -- studs from the middle at which they come in, and at which the ground ends
local EDGE = -3 -- whoever is so low has gone over an edge
local ENTRY = 0.9 -- seconds between two who come in

local function folder(): Folder
	local f = Instance.new("Folder")
	f.Parent = workspace
	return f
end

-- The arena of this wave, and somebody in it who finds their way round walls and out of most traps.
local HEEDS = { Novice = 0.6, Average = 0.85, Good = 0.97 } -- share of the traps that somebody sees coming
local WARNED = 0.9 -- seconds before a trap strikes at which they do something about it
local function inside(o: Options, source: any, arena: any): any
	local random = Random.new(o.seed * 17 + o.wave)
	local wish = Venue.wish({ mode = "Endless", difficulty = o.difficulty } :: any, o.wave, source, random)
	local configuration = Configure.pick(require((Lab.Arenas :: any)[o.arena :: string]) :: any, o.seed * 10 + o.wave, {}, wish)
	local built, net = folder(), folder()
	local who: any = nil
	local scene: any = Scene.new({
		arena = arena, center = CFrame.identity, folder = built, net = net, light = false,
		isPlayer = function(f: any) return f == who end, awake = function(f: any) return f == who end,
	})
	scene:build(configuration)
	local look = o.look :: (Instance) -> ()
	look(built)
	local place, solid = scene.place, 0
	local guide = Guide.new(function(from: Vector3, to: Vector3, radius: number, heavy: boolean): (Vector3?, boolean)
		return place:way(from, to, radius, heavy)
	end)
	local heeds: { [any]: { yes: boolean, at: number } } = {}
	local stage = { scene = scene, name = `{configuration.arena}/{configuration.layout}`, enemy = nil :: any }
	function stage.steer(legs: any, wish: Vector3, face: number, ...: any)
		local here = who.character.now.frame.Position
		local danger = scene.hazards:danger(here, 1.2, WARNED)
		if danger then
			local known = heeds[danger.trap]
			if not known or scene.clock - known.at > 4 then
				known = { yes = random:NextNumber() < HEEDS[o.skill], at = scene.clock }
				heeds[danger.trap] = known
			end
			if known.yes and danger.due and danger.due <= WARNED then
				return Legs.steer(legs, danger.way, face, ...)
			end
		end
		return Legs.steer(legs, if stage.enemy then guide:turn(who, wish, stage.enemy.character.now.frame.Position, scene.clock) else wish, face, ...)
	end
	function stage.enter(f: any)
		who = f
	end
	local steps = 0
	function stage.step()
		steps += 1
		if steps % 4 == 0 then
			task.wait(4 * DT) -- gates go by the clock of the server, which stands still here between two waits
		end
		local stamp = 0
		for i, gate in place.gates do
			stamp += if gate.bar.CanCollide then 2 ^ i else 0
		end
		for i, b in place.barricades do
			stamp += if b.model then 2 ^ (i + 8) else 0
		end
		if stamp ~= solid then
			solid = stamp
			look(built)
		end
		scene:step(DT)
	end
	return stage
end

function Runs.wave(o: Options): Result
	local source = Waves.new(o.difficulty, o.seed)
	local fight = source(o.wave, 1)
	local arena: any = Arena.new(folder(), { hidden = folder() })
	local stage = if o.look then inside(o, source, arena) else nil
	local director: any = if stage then stage.scene.director
		else Director.new(arena, { seed = o.seed * 100 + o.wave, attackers = fight.attackers, visible = function() return true end, rouse = true })
	local fighter = arena:spawn({ kitName = "Player", weapon = "Longsword", loadout = { "Longsword", "Katana" }, frame = if stage then stage.scene:start() else CFrame.identity })
	local person: any = StandIns.new(arena, fighter, o.style, o.skill, o.seed * 100 + o.wave)
	if stage then
		stage.enter(fighter)
		person.legs.steer = stage.steer
		stage.scene:call(fight)
		stage.scene:begin(fight)
	else
		StandIns.confine(fighter.character, RING - 4)
	end
	local rng = Random.new(o.seed * 31 + o.wave)
	local turn = rng:NextNumber(0, 2 * math.pi)
	local r: Result = { wave = o.wave, theme = fight.theme, count = #fight.comers, won = false, fell = false, time = 0, limbs = 0, most = 0, layout = if stage then stage.name else nil, traps = 0, theirs = 0, astray = 0, gone = 0, blows = 0, fallen = 0, silence = 0 }
	local lastBlow = -1
	arena.listener.damaged = function(f: any, cells: { number }, _, by: number?)
		if f == fighter and #cells > 0 and r.time - lastBlow > 0.25 then
			r.blows += 1
			lastBlow = r.time
		end
		if f == fighter and #cells > 0 then
			r.last = "Trap"
			for _, other in arena.fighters do
				if other.id == by then
					local action = other.machine.action
					r.last = `{other.kitName}/{if action then action.move or action.kind else "-"}`
				end
			end
		end
		if by == nil and f == fighter then
			r.traps += 1
		elseif by == nil then
			r.theirs += 1
		end
	end
	arena.listener.impact = function(e: any)
		if stage then
			stage.scene:struck(e)
		end
	end
	local came, nextAt, here = 0, 0, {} :: { any }
	local idle: { [any]: number } = {}
	local struckAt = 0
	while r.time < (o.seconds or 120) do
		local standing, enemy, nearest = 0, nil :: any, math.huge
		for i = #here, 1, -1 do
			local f = here[i].fighter
			if f and f.status.alive then
				standing += 1
				if stage then
					local mood, was = stage.scene:mood(here[i]), idle[here[i]] or 0
					local is = if mood == "Busy" then 0 else was + DT
					idle[here[i]] = is
					r.astray += if is >= Encounters.ASTRAY and was < Encounters.ASTRAY then 1 else 0
					r.gone += if mood == "Lost" and is >= Encounters.GONE and was < Encounters.GONE then 1 else 0
				end
				local gap = ((f.character.now.frame.Position - fighter.character.now.frame.Position) * FLAT).Magnitude
				if gap < nearest then
					enemy, nearest = f, gap
				end
			else
				r.fallen += if f and f.character.now.frame.Position.Y < EDGE then 1 else 0
				director:remove(table.remove(here, i))
			end
		end
		r.most = math.max(r.most, standing)
		local strikes = standing == 0
		for _, f in arena.fighters do
			strikes = strikes or (f.machine.action ~= nil and f.machine.action.kind == "Attack")
		end
		struckAt = if strikes then r.time else struckAt
		if enemy and r.time - struckAt > r.silence then
			local a, b = fighter.character.now.frame.Position, enemy.character.now.frame.Position
			r.silence, r.quiet = r.time - struckAt, string.format("%s at %.0f %.0f %.0f, player at %.0f %.0f %.0f, until %.0f s", enemy.kitName, b.X, b.Y, b.Z, a.X, a.Y, a.Z, r.time)
		end
		if came < #fight.comers and standing < fight.together and r.time >= nextAt then
			came += 1
			nextAt = r.time + ENTRY
			local angle = turn + (came % fight.entrances) * 2 * math.pi / fight.entrances
			local at = Vector3.new(math.sin(angle), 0, math.cos(angle)) * FROM
			local spawn: any = table.clone(fight.comers[came])
			spawn.frame = CFrame.lookAt(at, fighter.character.now.frame.Position * FLAT)
			local foe = if stage then stage.scene:enter(fight.comers[came]) else director:add(spawn)
			if not stage then
				StandIns.confine(foe.fighter.character, RING)
			end
			table.insert(here, foe)
			enemy = enemy or foe.fighter
			standing += 1
		end
		if standing == 0 or not fighter.status.alive then
			break
		end
		if stage then
			stage.enemy = enemy
			stage.step()
		else
			director:step(DT)
		end
		StandIns.step(person, arena, enemy, DT)
		arena:step(DT)
		r.time += DT
	end
	r.fell = not fighter.status.alive
	r.won = not r.fell and came == #fight.comers and #here == 0
	r.limbs = 4 - fighter.status.arms - fighter.status.legs
	r.cause = fighter.status.cause
	director:clear()
	if stage then
		stage.scene:clear()
	end
	arena:clear()
	return r
end

return Runs
