-- How long a player has to answer a blow with a roll: an opponent strikes one blow with its own brain, body and tempo at a
-- player behind a simulated connection, who sees it begin on their own screen and rolls so many seconds later.
-- For tests and tools/dodge.sh. No physics, no walls.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Lab = game:GetService("ServerStorage").VoxelLab
local CombatState = require(Core.CombatState)
local Kit = require(Core.Kit)
local Weapons = require(Core.Weapons)
local Archetypes = require(Lab.AI.Archetypes)
local Director = require(Lab.AI.Director)
local Mind = require(Lab.AI.Mind)
local Wire = require(script.Parent.Wire)

local Dodge = {}

local DT = 1 / 60
local WATCH = 0.5 -- seconds the opponent looks at the player before it strikes
local KICK = { move = "Kick", pitch = 0, yaw = 0, near = 2.2, far = 2.6 }

-- yaw of a roll, seen from the body (Pose.Action.yaw)
Dodge.WAYS = { "back", "left", "right" }
local YAW = { back = 0, left = math.pi / 2, right = -math.pi / 2, forward = math.pi }

-- The blows an opponent opens with, one of each move: the one struck from the least distance, which is the hardest to get
-- away from. { { weapon, strike } }, in a fixed order.
function Dodge.strikes(kind)
	local a = Archetypes[kind]
	local list = {}
	for _, weapon in a.loadout do
		local best = {}
		for _, s in a.strikes[weapon] or {} do
			local known = best[s.move]
			if table.find(Weapons.get(weapon).openers, s.move) and (not known or s.near + s.far < known.near + known.far) then
				best[s.move] = s
			end
		end
		for _, move in Weapons.get(weapon).openers do
			if best[move] then
				table.insert(list, { weapon = weapon, strike = best[move] })
			end
		end
	end
	table.insert(list, { weapon = a.weapon, strike = KICK })
	return list
end

-- One blow, one roll. o: kind, weapon, strike, latency (seconds each way), press (seconds after the player sees the windup
-- begin; nil: stands still), way, and to take the dodge apart: pinned (the roll does not carry the body, so only its window
-- can save it) or open (the roll has no window, so only leaving the reach can).
-- windup: seconds the blow is drawn back, in place of what the opponent's tempo makes of it.
-- Returns hit, evaded, windup (as the server has it) and sight (seconds the windup is seen before the blade is live).
function Dodge.try(o)
	local a = Archetypes[o.kind]
	local s = o.strike
	local gap = (s.near + s.far) / 2
	local place = CFrame.new(0, 0, 0)
	local toPlayer = Vector3.new(0, 0, 1)
	local home = CFrame.lookAlong(Vector3.new(0, 0, -gap), Mind.turned(toPlayer, s.yaw))
	local director, enemy
	local P = Wire.player(o.latency, {
		pinned = o.pinned, kit = Kit.get, place = function() return place end,
		spawn = function(_, frame) return { kitName = "Player", frame = frame, weapon = "Longsword" } end,
		think = function() if director then director:step(DT) end end,
	})
	local S, me = P.S, P.fighter
	director = Director.new(S.arena, { seed = 1, visible = function() return true end })
	local loadout = { o.weapon }
	for _, name in a.loadout do
		if name ~= o.weapon then table.insert(loadout, name) end
	end
	enemy = director:add({ kind = o.kind, frame = home, loadout = loadout })
	local it, brain = enemy.fighter, enemy.brain
	if o.windup then
		it.tempo = o.windup / Weapons.get(if s.move == "Kick" then "Kick" else o.weapon).moves[s.move].startup
	end
	local hit, evaded, armed = false, false, false
	local tell = S.arena.listener.impact
	S.arena.listener.impact = function(e)
		tell(e)
		if armed and e.on == me.id then
			if e.kind == "Evaded" then evaded = true else hit = true end
		end
	end
	local evading = CombatState.evading
	if o.open then
		CombatState.evading = function() return false end
	end
	local ok, result = pcall(function()
		for _ = 1, WATCH / DT do -- it stands where it will strike from, and has seen the player for a while
			brain.nextAttack, brain.breathUntil = math.huge, math.huge
			it.character.now.frame = home
			P.step()
		end
		it.character.now.frame = home
		if it.machine.action then S.arena:request(it, { kind = "GuardDown" }) end
		local began, why = S.arena:request(it, { kind = "Attack", move = s.move, pitch = s.pitch })
		assert(began, `{o.kind} {s.move}: {why}`)
		local action = it.machine.action
		assert(action.kind == "Attack" and action.move == s.move, "it strikes")
		brain.swing = {
			id = action.id, target = me, flinch = -1, plan = { s.move }, step = 1, asked = 0, pitch = s.pitch, yaw = s.yaw, stopped = false,
			met = "Stand", gap = gap, feintAt = nil,
		}
		armed = true
		local seen, live, pressed, late = nil, nil, false, false
		local finish = S.clock + action.startup + Weapons.get(action.weapon).moves[s.move].active + 2 * o.latency + 0.35
		while S.clock < finish do
			local shown = P.world.fighters[it.id].state
			if shown.action and shown.action.kind == "Attack" then
				seen = seen or S.clock
				live = live or (if shown.actionT >= shown.action.startup then S.clock else nil)
			end
			if o.press and seen and not pressed and S.clock - seen >= o.press - 1e-6 then
				pressed = true
				late = not P.roll(YAW[o.way or "back"]) -- struck before the press: a staggered body does not roll
			end
			P.step()
		end
		assert(hit or not late, "only a blow that has landed may keep the player from rolling")
		return { hit = hit, evaded = evaded, windup = action.startup, sight = (live or S.clock) - (seen or S.clock) }
	end)
	CombatState.evading = evading
	director:clear()
	S.destroy()
	return if ok then result else error(result, 0)
end

-- The moments, in seconds after the windup is first seen, at which a roll saves the player: the last span of them, `from` to
-- `to` to the frame, and `more`, the seconds in all earlier ones as far as looking every STEP finds them. A roll can come too
-- early as well: its window is over and the body not yet out of reach. nil: no such moment.
-- by: what the latest one was saved by, its "window" or being out of "reach".
local STEP = 4 -- frames
function Dodge.span(o)
	local try = table.clone(o)
	local by = {}
	local function saved(frames)
		try.press = frames * DT
		local r = Dodge.try(try)
		by[frames] = if r.evaded then "window" else "reach"
		return not r.hit, r
	end
	local spans = {}
	local first, r = saved(0)
	local open = first
	if first then table.insert(spans, { 0, 0 }) end
	for frames = STEP, math.ceil((r.sight + 0.2) / DT), STEP do
		local good = saved(frames)
		if good and open then
			spans[#spans][2] = frames
		elseif good then
			table.insert(spans, { frames, frames })
		end
		open = good
	end
	local span = spans[#spans]
	if not span then
		return nil
	end
	local from, to = span[1], span[2]
	for frames = to + 1, to + STEP - 1 do
		if not saved(frames) then break end
		to = frames
	end
	for frames = from - 1, math.max(from - STEP + 1, 0), -1 do
		if not saved(frames) then break end
		from = frames
	end
	local more = 0
	for i = 1, #spans - 1 do more += (spans[i][2] - spans[i][1] + STEP) * DT end
	return { from = from * DT, to = to * DT, more = more, by = by[to], sight = r.sight, windup = r.windup }
end

return Dodge
