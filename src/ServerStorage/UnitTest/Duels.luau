--!strict
-- One player against another, both stand-ins of the same skill, each with one weapon: whether a weapon is the better choice,
-- and what decides between two. For balance only. No walls: nobody leaves a ring. A duel follows from its seed alone.

local Lab = game:GetService("ServerStorage").VoxelLab
local Core = game:GetService("ReplicatedStorage").VoxelCore
local CombatState = require(Core.CombatState)
local Vitals = require(Core.Vitals)
local Weapons = require(Core.Weapons)
local Arena = require(Lab.Arena)
local StandIns = require(script.Parent.StandIns)

export type Side = { weapon: string, style: string }
export type Options = {
	a: Side, b: Side, skill: string, seed: number,
	swap: boolean?, -- b comes first into the arena and stands where a would
	seconds: number?, dt: number?,
	saved: boolean?, -- nobody uses an ultimate
}
-- One blow that did something. state: what the other was doing as it came. grown: with a weapon that an ultimate had made larger.
export type Hit = { by: string, move: string, state: string, cells: number, apart: number, at: number, grown: boolean }
export type Result = {
	winner: string, -- "a", "b", or "none"
	how: string, -- cause of the death, or "Time"
	time: number, hits: { Hit },
	last: Hit?, -- the blow it died of
	most: Hit?, -- the blow that took most from the one who lost
	first: string?, -- who drew blood first
	whole: { a: number, b: number }, -- share of the body that is left
	swings: { a: number, b: number }, blocked: { a: number, b: number }, parried: { a: number, b: number }, -- blows of its own that were
	rolls: { a: number, b: number }, ultimates: { a: number, b: number }, full: { a: number?, b: number? }, -- when a meter was full first
}

local Duels = {}

Duels.STYLES = { "Allround", "Varied", "Masher", "Blocker", "Roller", "Spacer" }

local FLAT = Vector3.new(1, 0, 1)
local APART, RING = 7, 20 -- studs from the middle at which they begin, and at which the ground ends
local EVEN = 0.05 -- as in Modes/Duel: share of the body by which one must have kept more when the time is over
-- When somebody uses what the meter bought: how near and how far the other may be. As AI/Mastery has it.
local USE: { [string]: { near: number, far: number, pitch: number } } = {
	AirSlash = { near = 4, far = 20, pitch = -0.1 }, FlashDash = { near = 3.5, far = 9, pitch = -0.1 }, Titan = { near = 6, far = 16, pitch = 0 },
}
local GROWN = 5 -- studs farther that somebody strikes with a weapon that has grown

local function folder(): Folder
	local f = Instance.new("Folder")
	f.Parent = workspace
	return f
end

-- What somebody is doing, as far as it matters to whoever strikes them now. why: what staggered them.
local STATES: { [string]: string } = { Idle = "Free", Windup = "Winding", Active = "Striking", Recovery = "Recovering", Recoil = "Stopped" }
local function stateOf(f: any, clock: number, why: string?): string
	local a, phase = f.machine.action, CombatState.phase(f.machine, clock) :: string
	if phase == "Stagger" then
		return if a.move == "Parried" then "Parried" else why or "Staggered"
	elseif phase == "Guard" then
		return if a.releasedAt then "Free" else "Guarding"
	end
	return STATES[phase] or phase
end

function Duels.fight(o: Options): Result
	local dt = o.dt or 1 / 60
	local arena: any = Arena.new(folder(), { hidden = folder() })
	local names = if o.swap then { "b", "a" } else { "a", "b" }
	local f: { [string]: any }, who: { [string]: any }, nameOf: { [number]: string } = {}, {}, {}
	for i, name in names do
		local side: Side = if name == "a" then o.a else o.b
		local z = if i == 1 then APART else -APART
		local fighter = arena:spawn({ kitName = "Player", weapon = side.weapon, loadout = { side.weapon }, frame = CFrame.lookAt(Vector3.new(0, 0, z), Vector3.zero) })
		StandIns.confine(fighter.character, RING)
		-- the numbers somebody draws belong to a or b, not to the place, so that a swapped duel is another one only by its places
		who[name] = StandIns.new(arena, fighter, side.style, o.skill, o.seed * 2 + (if name == "a" then 0 else 1))
		f[name], nameOf[fighter.id] = fighter, name
	end
	local r: Result = {
		winner = "none", how = "Time", time = 0, hits = {}, last = nil, most = nil, first = nil, whole = { a = 1, b = 1 },
		swings = { a = 0, b = 0 }, blocked = { a = 0, b = 0 }, parried = { a = 0, b = 0 }, rolls = { a = 0, b = 0 },
		ultimates = { a = 0, b = 0 }, full = {},
	}
	local states: { [string]: string }, why: { [string]: string? } = {}, {} -- before the step
	local blows: { [string]: { id: number, move: string, hit: Hit?, stopped: boolean } } = {
		a = { id = -1, move = "", hit = nil, stopped = false }, b = { id = -1, move = "", hit = nil, stopped = false },
	}
	local apart = 0
	arena.listener.damaged = function(victim: any, list: { number }, _, by: number?)
		local name, striker = nameOf[victim.id], if by then nameOf[by] else nil
		if not striker or #list == 0 or striker == name then
			return
		end
		local blow = blows[striker]
		local hit: Hit = blow.hit or { by = striker, move = blow.move, state = states[name], cells = 0, apart = apart, at = r.time, grown = f[striker].growth ~= nil }
		if not blow.hit then
			blow.hit = hit
			table.insert(r.hits, hit)
		end
		hit.cells += #list
		why[name] = if hit.move == "Kick" then "Kicked" else "Struck"
	end
	arena.listener.clash = function(_, striker: any, guard: any)
		local action, name = guard and guard.machine.action, nameOf[striker.id]
		if action and action.kind == "Guard" and not blows[name].stopped then
			blows[name].stopped = true
			r.blocked[name] += 1
			local answer = striker.machine.action
			r.parried[name] += if answer and answer.kind == "Stagger" and answer.move == "Parried" then 1 else 0
		end
	end
	arena:step(dt)
	local voxels = { a = f.a.character.structure.grid.count, b = f.b.character.structure.grid.count }
	while r.time < (o.seconds or 120) and f.a.status.alive and f.b.status.alive do
		local between = (f.b.character.now.frame.Position - f.a.character.now.frame.Position) * FLAT
		apart = between.Magnitude
		for _, name in names do
			local me, them = f[name], f[if name == "a" then "b" else "a"]
			local weapon = me.character.now.weapon
			local what = if weapon then Weapons.get(weapon).ultimate else nil
			local ready = what ~= nil and Vitals.full(me.vitals, weapon)
			if ready and not r.full[name] then
				r.full[name] = r.time
			end
			local grown = me.growth ~= nil
			local use = if ready and not o.saved and not grown then USE[what :: string] else nil
			local seen = who[name].history[1]
			if use and seen and apart > use.near and apart < use.far and not me.machine.action and seen.action ~= "Roll"
				and me.character.now.frame.LookVector:Dot((if name == "a" then between else -between).Unit) > 0.95
				and arena:request(me, { kind = "Attack", move = what, pitch = use.pitch }) then
				r.ultimates[name] += 1
			end
			if grown then
				who[name].depth, who[name].sideAt = GROWN, who[name].clock + 0.1
			end
			local rolls = who[name].rolls
			StandIns.step(who[name], arena, them, dt)
			r.rolls[name] += who[name].rolls - rolls
		end
		for name, fighter in f do
			local a = fighter.machine.action
			if a and a.kind == "Attack" and a.id ~= blows[name].id then
				blows[name] = { id = a.id, move = a.move, hit = nil, stopped = false }
				r.swings[name] += 1
			end
			states[name] = stateOf(fighter, arena.clock, why[name])
		end
		arena:step(dt)
		r.time += dt
	end
	for name, fighter in f do
		r.whole[name] = fighter.character.structure.grid.count / voxels[name]
	end
	local a, b = f.a.status, f.b.status
	if a.alive ~= b.alive then
		r.winner = if a.alive then "a" else "b"
		r.how = (if a.alive then b.cause else a.cause) or "Unknown"
	elseif not a.alive then
		r.how = "Both"
	elseif math.abs(r.whole.a - r.whole.b) >= EVEN then
		r.winner = if r.whole.a > r.whole.b then "a" else "b"
	end
	r.first = if r.hits[1] then r.hits[1].by else nil
	for _, hit in r.hits do
		if hit.by == r.winner then
			r.last = hit
			r.most = if r.most and r.most.cells >= hit.cells then r.most else hit
		end
	end
	return r
end

return Duels
