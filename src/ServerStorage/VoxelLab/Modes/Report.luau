--!strict
-- What everybody has done in one wave of a run, or in a whole match against each other, as a plain table for whoever wants to
-- make something of it. All of it is counted by the server, and the time only runs while there is a fight. Pure.

local SessionModel = require(game:GetService("ReplicatedStorage").VoxelNet.SessionModel)
local Tally = require(script.Parent.Tally)

-- Of one player, for this wave or match only.
export type Share = {
	id: number, -- UserId
	felled: number, monsters: number, helped: number, falls: number, limbs: number, parries: number, rounds: number,
	-- How often they struck, and how often that wounded somebody (one long cut can count more than once). Who has neither, nor a
	-- parry, has only stood there.
	blows: number, hits: number,
	victims: { [number]: number }, -- UserId -> how often they felled that player
	wounded: { [number]: boolean }, -- UserIds of the players they have wounded
	present: number, stood: number, -- seconds of the fight in which they took part, and in which they stood
	alive: boolean, left: boolean, -- stands at the end of it; went before that
}
export type Report = {
	match: number, -- the how manieth of this server; no two are the same
	kind: "Wave" | "Match", mode: string, difficulty: string, format: string,
	won: boolean, -- the wave is won, or the match was decided
	seconds: number, -- of the fight
	shares: { Share }, -- of everybody who took part, in the order in which they came
	-- Waves only. total: how many belonged to it; lost: how many of them were taken out because they never came near anybody;
	-- earned: none. counted: the wave that counts for the best one, as in Records.
	wave: number?, boss: boolean?, total: number?, lost: number?, earned: boolean?, counted: number?,
	-- Matches only, as in SessionModel.Results; "Closed": the server went down.
	why: string?, winner: number?,
}
type Time = { present: number, stood: number, alive: boolean, here: boolean }
type Fields = { tally: Tally.Tally, seconds: number, times: { [number]: Time } }

local Report = {}
Report.__index = Report
export type Part = typeof(setmetatable({} :: Fields, Report))

-- Phases of a course in which there is a fight.
Report.FIGHT = table.freeze({ Fight = true, Overtime = true }) :: { [string]: boolean }

function Report.new(tally: Tally.Tally): Part
	return setmetatable({ tally = tally, seconds = 0, times = {} } :: Fields, Report)
end

-- The fight has gone on for dt seconds with these in it (Session.Someone).
function Report.step(self: Part, dt: number, players: { any })
	self.seconds += dt
	self:look(players)
	for _, p in players do
		local time = self.times[p.id]
		time.present += dt
		time.stood += if p.alive then dt else 0
	end
end

-- Who is here now, and who of them stands.
function Report.look(self: Part, players: { any })
	for _, time in self.times do
		time.here, time.alive = false, false
	end
	for _, p in players do
		self.tally:enter(p.id, p.name)
		local time = self.times[p.id] or { present = 0, stood = 0, alive = false, here = false }
		self.times[p.id] = time
		time.here, time.alive = true, p.alive
	end
end

function Report.shares(self: Part): { Share }
	local out: { Share } = {}
	for _, id in self.tally.order do
		local e, time = self.tally.entries[id], self.times[id]
		if time then -- else gone before there was a fight
			table.insert(out, {
				id = id, felled = e.kills, monsters = e.monsters, helped = e.helped, falls = e.falls, limbs = e.limbs, parries = e.parries, rounds = e.rounds,
				blows = e.blows, hits = e.hits, victims = table.clone(e.victims), wounded = table.clone(e.wounded),
				present = time.present, stood = time.stood, alive = time.alive, left = not time.here,
			})
		end
	end
	return out
end

-- The table itself; it is made for this one time and belongs to whoever gets it.
function Report.of(self: Part, number: number, match: SessionModel.Match, won: boolean): Report
	return {
		match = number, kind = if match.mode == "Endless" then "Wave" else "Match", mode = match.mode, difficulty = match.difficulty, format = match.format,
		won = won, seconds = self.seconds, shares = self:shares(),
	}
end

return Report
