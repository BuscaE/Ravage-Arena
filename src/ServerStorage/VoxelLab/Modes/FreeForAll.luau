--!strict
-- Free For All: two to eight, everybody against everybody and the arena against all. It ends with so many kills, with the time,
-- or with the last one standing, as the match says. Is it even at the end, the next kill decides; after OVERTIME seconds
-- without one nobody has won. Whoever falls is back after RETURN seconds, and no blow counts against them for SHIELD seconds,
-- unless they strike first. Pure.

local SessionModel = require(game:GetService("ReplicatedStorage").VoxelNet.SessionModel)
local Course = require(script.Parent.Course)

export type Ground = { begin: () -> (), ended: () -> () } -- the dangers wake, and rest
type Fields = {
	io: Course.Io, ground: Ground, format: SessionModel.Format, clock: number, ends: number?,
	state: any, outcome: Course.Outcome?, ending: Course.Outcome?, -- what it will be when the end has been seen
	shield: { [number]: number }, -- until when a body cannot be hurt; none: it has not been seen yet, and is safe
	bodies: { [number]: number }, -- by player: the body that was seen last
}

local FreeForAll = {}
FreeForAll.__index = FreeForAll
export type FreeForAll = typeof(setmetatable({} :: Fields, FreeForAll))

FreeForAll.READY = 5 -- seconds to look round, nobody can be hurt
FreeForAll.RETURN, FreeForAll.SHIELD = 4, 1.5
FreeForAll.OVERTIME = 60
FreeForAll.OVER = 4 -- seconds the end is left to be seen
FreeForAll.LAST = "Last" -- the format in which nobody comes back

function FreeForAll.new(io: Course.Io, format: SessionModel.Format, ground: Ground): FreeForAll
	return setmetatable({
		io = io, ground = ground, format = format, clock = 0, ends = nil, outcome = nil, ending = nil, shield = {}, bodies = {},
		state = {
			phase = "Empty", title = format.title, wave = 0, left = 0, kinds = {}, boss = false,
			returns = if format.id == FreeForAll.LAST then 0 else FreeForAll.RETURN, round = 0, goal = format.goal, won = 0,
		},
	} :: Fields, FreeForAll)
end

local function enter(self: FreeForAll, phase: string, seconds: number)
	self.ends = self.clock + seconds
	self.state.phase, self.state.seconds = phase, seconds
	self.io.told()
end

-- The one with the most kills of these, if nobody else has as many.
local function leader(self: FreeForAll, players: { Course.Player }): number?
	local best: number?, most, even = nil, -1, false
	for _, p in players do
		local e = self.io.tally.entries[p.id]
		local kills = if e then e.kills else 0
		if kills > most then
			best, most, even = p.id, kills, false
		elseif kills == most then
			even = true
		end
	end
	return if even then nil else best
end

local function over(self: FreeForAll, why: string, winner: number)
	self.ending = { why = why, wave = 0, winner = winner }
	self.state.won = winner
	self.ground.ended()
	enter(self, "Over", FreeForAll.OVER)
end

local function decide(self: FreeForAll, players: { Course.Player }, standing: { Course.Player })
	local state, overtime = self.state, self.state.phase == "Overtime"
	local due = self.clock >= (self.ends or math.huge)
	if self.format.id == FreeForAll.LAST then
		if #standing <= 1 then
			over(self, if standing[1] then "Last" else "Draw", if standing[1] then standing[1].id else 0)
			return
		end
	else
		local first = leader(self, players)
		if first and (overtime or (state.goal > 0 and self.io.tally.entries[first].kills >= state.goal)) then
			over(self, if overtime then "Time" else "Goal", first)
			return
		end
		for _, p in players do -- two have got there with the same blow
			due = due or (not overtime and state.goal > 0 and self.io.tally.entries[p.id].kills >= state.goal)
		end
	end
	if due then
		local first = leader(self, if self.format.id == FreeForAll.LAST then standing else players)
		if first then
			over(self, "Time", first)
		elseif overtime then
			over(self, "Draw", 0)
		else
			enter(self, "Overtime", FreeForAll.OVERTIME)
		end
	end
end

function FreeForAll.step(self: FreeForAll, dt: number)
	if self.outcome then
		return
	end
	self.clock += dt
	local players: { Course.Player }, standing: { Course.Player } = self.io.players(), {}
	for _, p in players do
		if p.alive then
			table.insert(standing, p)
			if self.bodies[p.id] ~= p.fighter then
				self.bodies[p.id], self.shield[p.id] = p.fighter, self.clock + FreeForAll.SHIELD
			end
		end
	end
	if #standing ~= self.state.left then
		self.state.left = #standing
		self.io.told()
	end
	local phase = self.state.phase
	if phase == "Over" then
		if self.clock >= (self.ends or 0) or #players == 0 then
			self.outcome = self.ending
		end
	elseif #players < 2 then -- the others have gone
		over(self, "Left", if players[1] then players[1].id else 0)
	elseif phase == "Empty" then
		enter(self, "Ready", FreeForAll.READY)
	elseif phase == "Ready" then
		local late = self.clock - (self.ends or 0)
		if late >= 0 and Course.sighted(players, late) then
			enter(self, "Fight", self.format.seconds)
			self.ground.begin()
		end
	else
		decide(self, players, standing)
	end
end

function FreeForAll.admits(self: FreeForAll, _: number, fallen: number?): boolean
	local phase = self.state.phase
	if self.format.id == FreeForAll.LAST then
		return phase == "Ready" and fallen == nil
	end
	return phase ~= "Over" and (fallen or math.huge) >= FreeForAll.RETURN
end

function FreeForAll.stance(self: FreeForAll, id: number): (string?, boolean)
	local phase, shield = self.state.phase, self.shield[id]
	return nil, (phase ~= "Fight" and phase ~= "Overtime") or shield == nil or self.clock < shield
end

function FreeForAll.struck(self: FreeForAll, id: number)
	if self.shield[id] then
		self.shield[id] = 0
	end
end

function FreeForAll.fell(self: FreeForAll, fall: Course.Fall)
	if fall.player then
		self.shield[fall.player] = nil -- the next body is safe from its first moment on
	end
end

function FreeForAll.left(self: FreeForAll, id: number)
	self.shield[id], self.bodies[id] = nil, nil
end

return FreeForAll
