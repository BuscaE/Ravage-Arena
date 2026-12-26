--!strict
-- Fights between opponents and stand-ins, run as fast as the computer can, and what came of them. For tests, balance and
-- tools/bouts.sh. No walls: nobody leaves a ring.

local Lab = game:GetService("ServerStorage").VoxelLab
local Kit = require(game:GetService("ReplicatedStorage").VoxelCore.Kit)
local Arena = require(Lab.Arena)
local Archetypes = require(Lab.AI.Archetypes)
local Director = require(Lab.AI.Director)
local StandIns = require(script.Parent.StandIns)

export type Options = {
	kind: string, personality: string?, -- the opponent
	style: string, skill: string?, weapon: string?, -- who fights it (StandIns)
	seed: number, seconds: number?, distance: number?, ring: number?,
	spawn: { [string]: any }?, -- more fields of Director.Spawn
	sparring: boolean?, -- bodies that no weapon can cut: the bout lasts until time is up
	each: ((clock: number, opponent: any, player: any) -> ())?, -- every step
}
-- One blow: whose, when it began and what became of it.
export type Blow = { at: number, own: boolean, move: string, landed: boolean, blocked: boolean, parried: boolean }
export type Result = {
	blows: { Blow },
	time: number, won: boolean, lost: boolean, -- as the opponent sees it; neither: time was up
	attacks: number, guards: number, feints: number, kicks: number, rolls: number, requests: number, refused: number,
	first: number?, -- seconds to its first attack
	distance: number, -- mean gap between the two once they have met, studs
	retreat: number, -- share of the time it gives ground
	hits: number, taken: number, -- blows that cut or crushed something, on either side
	swings: number, blocked: number, -- of the stand-in, and how many of them met its guard
	limbs: number, own: number, -- arms and legs the stand-in lost, and its own
	thinkMs: number,
}

local Bouts = {}

local DT = 1 / 60
local FLAT = Vector3.new(1, 0, 1)

local function folder(): Folder
	local f = Instance.new("Folder")
	f.Parent = workspace
	return f
end

-- The same body, of something no weapon can break. Blows that reach it still shake it.
local unbreakable: { [string]: any } = {}
local function hardened(name: string): any
	local kit = unbreakable[name]
	if not kit then
		local real = Kit.get(name)
		kit = table.clone(real)
		kit.build = function(resolution: number, base: number, durability: number)
			local grid: any, rig = real.build(resolution, base, durability)
			grid.damage = function(): boolean
				return false
			end
			return grid, rig
		end
		unbreakable[name] = kit
	end
	return kit
end

function Bouts.fight(o: Options): Result
	local arena: any = Arena.new(folder(), { hidden = folder() })
	local r: Result = {
		blows = {}, time = 0, won = false, lost = false, attacks = 0, guards = 0, feints = 0, kicks = 0, rolls = 0, requests = 0, refused = 0, first = nil,
		distance = 0, retreat = 0, hits = 0, taken = 0, swings = 0, blocked = 0, limbs = 0, own = 0, thinkMs = 0,
	}
	local director: any = Director.new(arena, {
		seed = o.seed, visible = function() return true end,
		onRequest = function(_, intent, ok)
			r.requests += 1
			if not ok then
				r.refused += 1
			elseif intent.kind == "Attack" then
				r.attacks += 1
				r.first = r.first or r.time
				r.kicks += if intent.move == "Kick" then 1 else 0
			elseif intent.kind == "GuardUp" then
				r.guards += 1
			elseif intent.kind == "Feint" then
				r.feints += 1
			elseif intent.kind == "Roll" then
				r.rolls += 1
			end
		end,
	})
	local spawn: { [string]: any } = table.clone(o.spawn or {})
	spawn.kind, spawn.personality, spawn.frame = o.kind, o.personality, CFrame.identity
	if o.sparring then
		spawn.kit = hardened(Archetypes[o.kind].kit)
	end
	local opponent = director:add(spawn)
	local enemy = opponent.fighter
	local weapon = o.weapon or "Longsword"
	local fighter = arena:spawn({
		kitName = "Player", kit = if o.sparring then hardened("Player") else nil, weapon = weapon, loadout = { weapon, if weapon == "Longsword" then "Katana" else "Longsword" },
		frame = CFrame.lookAt(Vector3.new(0, 0, -(o.distance or 16)), Vector3.zero),
	})
	local person = StandIns.new(arena, fighter, o.style, o.skill or "Average", o.seed)
	local ring = o.ring or 24
	StandIns.confine(enemy.character, ring)
	StandIns.confine(fighter.character, ring)
	arena.listener.damaged = function(f: any, cells: { number })
		if #cells > 0 then
			if f == fighter then r.hits += 1 else r.taken += 1 end
		end
	end
	-- the blow each of the two is striking or has struck last, and how its victim had been shaken before
	local running: { [any]: { blow: Blow, id: number, flinch: any } } = {}
	arena.listener.clash = function(_, a: any, b: any)
		local action = b and b.machine.action
		if action and action.kind == "Guard" then
			local mine = running[a]
			if mine then
				mine.blow.blocked = true
				mine.blow.parried = a.machine.action ~= nil and a.machine.action.kind == "Stagger"
			end
			if a == fighter and b == enemy then
				r.blocked += 1
			end
		end
	end
	local steps = 0
	local met, engaged = false, 0 -- the walk up to each other says nothing about the distance somebody keeps
	for _ = 1, math.floor((o.seconds or 40) / DT) do
		StandIns.step(person, arena, enemy, DT)
		director:step(DT)
		for striker, victim in { [fighter] = enemy, [enemy] = fighter } :: { [any]: any } do
			local action = striker.machine.action
			local mine = running[striker]
			if action and action.kind == "Attack" and not (mine and mine.id == action.id) then
				mine = {
					id = action.id, flinch = victim.character.now.flinch,
					blow = { at = r.time, own = striker == enemy, move = action.move, landed = false, blocked = false, parried = false },
				}
				running[striker] = mine
				table.insert(r.blows, mine.blow)
				r.swings += if striker == fighter then 1 else 0
			end
		end
		arena:step(DT)
		for striker, victim in { [fighter] = enemy, [enemy] = fighter } :: { [any]: any } do
			local mine = running[striker]
			if mine and victim.character.now.flinch ~= mine.flinch then
				mine.blow.landed = true
			end
		end
		r.time += DT
		steps += 1
		local gap = ((enemy.character.now.frame.Position - fighter.character.now.frame.Position) * FLAT).Magnitude
		met = met or gap < 9
		if met then
			engaged += 1
			r.distance += gap
		end
		r.retreat += if opponent.brain and opponent.brain.state == "Retreat" then 1 else 0
		if o.each then
			o.each(r.time, opponent, person)
		end
		if not fighter.status.alive or not enemy.status.alive then
			break
		end
	end
	r.distance /= math.max(engaged, 1)
	r.retreat /= steps
	r.won, r.lost = not fighter.status.alive, not enemy.status.alive
	r.limbs = 4 - fighter.status.arms - fighter.status.legs
	r.own = 4 - enemy.status.arms - enemy.status.legs
	r.thinkMs = director.stats.thinkTime / math.max(director.stats.thinks, 1) * 1000
	director:clear()
	arena:clear()
	return r
end

-- Sums over bouts. Add with +=, read with Bouts.line.
export type Total = { bouts: number, won: number, lost: number, time: number, first: number, firsts: number, sums: { [string]: number }, times: { number } }

function Bouts.total(): Total
	return { bouts = 0, won = 0, lost = 0, time = 0, first = 0, firsts = 0, sums = {}, times = {} }
end

function Bouts.add(total: Total, r: Result)
	total.bouts += 1
	total.won += if r.won then 1 else 0
	total.lost += if r.lost and not r.won then 1 else 0
	total.time += r.time
	table.insert(total.times, r.time)
	if r.first then
		total.first, total.firsts = total.first + r.first, total.firsts + 1
	end
	for key, value in r :: any do
		if type(value) == "number" then
			total.sums[key] = (total.sums[key] or 0) + value * (if key == "distance" or key == "retreat" then r.time else 1)
		end
	end
end

export type Numbers = {
	bouts: number, winRate: number, lossRate: number, seconds: number, median: number, first: number, attacks: number, guards: number,
	distance: number, retreat: number, blocked: number, hits: number, taken: number, kicks: number, feints: number, rolls: number, limbs: number, own: number, thinkMs: number,
}
-- attacks, guards, kicks, feints and rolls per minute; hits and limbs per bout; blocked and retreat are shares.
function Bouts.numbers(t: Total): Numbers
	local s = t.sums
	local function minute(key: string): number
		return (s[key] or 0) / math.max(t.time, 1e-6) * 60
	end
	table.sort(t.times)
	return {
		bouts = t.bouts, winRate = t.won / t.bouts, lossRate = t.lost / t.bouts, seconds = t.time / t.bouts, median = t.times[math.ceil(#t.times / 2)],
		first = if t.firsts > 0 then t.first / t.firsts else math.huge,
		attacks = minute("attacks"), guards = minute("guards"), kicks = minute("kicks"), feints = minute("feints"), rolls = minute("rolls"),
		distance = s.distance / t.time, retreat = s.retreat / t.time, blocked = s.blocked / math.max(s.swings, 1),
		hits = s.hits / t.bouts, taken = s.taken / t.bouts, limbs = s.limbs / t.bouts, own = s.own / t.bouts, thinkMs = s.thinkMs / t.bouts,
	}
end

function Bouts.line(name: string, t: Total): string
	local n = Bouts.numbers(t)
	return string.format(
		"%-34s n=%-3d wins %3.0f%% loses %3.0f%% | %5.1f s (median %5.1f) | first %4.1f s | /min: attacks %5.1f guards %5.1f kicks %4.1f feints %4.1f rolls %4.1f | gap %4.1f retreat %3.0f%% | blocked %3.0f%% | hits %.1f taken %.1f | limbs %.1f own %.1f | think %.3f ms",
		name, n.bouts, n.winRate * 100, n.lossRate * 100, n.seconds, n.median, n.first, n.attacks, n.guards, n.kicks, n.feints, n.rolls,
		n.distance, n.retreat * 100, n.blocked * 100, n.hits, n.taken, n.limbs, n.own, n.thinkMs)
end

return Bouts
