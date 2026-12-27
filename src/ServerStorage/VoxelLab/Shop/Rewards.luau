--!strict
-- What playing pays, in Arena Coins. The session reports each wave and each match when it is over, with what the server itself
-- has counted (Tally); nothing in it was said by a client. All the numbers are here. The aim is about ten coins a minute for
-- an average hand, whatever is played, more for whoever gets far, and nothing for whoever stands still
-- (docs/ravage-shop-plan.md, part 5).

local CounterModel = require(game:GetService("ReplicatedStorage").VoxelNet.CounterModel)
local Account = require(script.Parent.Account)

type Change = Account.Change
type Reward = CounterModel.Reward
-- What one of them has done in this wave or match and in no other.
export type Share = {
	id: number, -- UserId
	felled: number, monsters: number, helped: number, falls: number, limbs: number, parries: number, rounds: number,
	blows: number, hits: number, -- struck, and wounded somebody with it; one long cut can count more than once
	victims: { [number]: number }, -- players it has felled, by UserId
	wounded: { [number]: boolean }, -- players
	present: number, stood: number, -- seconds of the fighting: took part, had a living body
	alive: boolean, left: boolean,
}
export type Report = {
	match: number, -- the how manieth on this server
	kind: "Wave" | "Match", mode: string, difficulty: string, format: string,
	wave: number?, boss: boolean?, -- Endless
	counted: number?, -- Endless: the best wave of the run by now, the one that is fought included; one that was not earned does not raise it
	won: boolean, earned: boolean, -- earned: nobody had to be taken out
	why: string?, winner: number?, -- of a match
	seconds: number,
	shares: { Share },
}
export type Io = {
	put: (id: number, change: Change) -> (string?, number?), -- Accounts.put
	of: (id: number) -> Account.Account?,
	date: () -> number, -- days since 1970
	server: string, -- no other server has this name
}
type Fields = {
	io: Io,
	taken: { [string]: boolean }, -- reports
	reached: { [number]: number }, -- match -> `counted` of the last wave that was won
	rivals: { [number]: { id: number, times: number } }, -- the single player it has fought so many times in a row
}

local Rewards = {}
Rewards.__index = Rewards
export type Rewards = typeof(setmetatable({} :: Fields, Rewards))

local CURRENCY = "Arena"
-- A wave pays FIRST and its number, at most MOST, and GREAT more for a great opponent; all of it times the difficulty.
Rewards.FIRST, Rewards.MOST, Rewards.GREAT = 8, 28, 10
Rewards.TIMES = { Easy = 0.8, Normal = 1, Hard = 1.5 } :: { [string]: number }
-- Marks: the first time that a run gets as far as this, for each difficulty.
Rewards.MARKS = { { wave = 5, coins = 50 }, { wave = 10, coins = 100 }, { wave = 15, coins = 200 }, { wave = 20, coins = 300 } }
Rewards.WELCOME = 150
-- Against players. minute: for each minute, to whoever has wounded somebody, so that a weaker hand has something as well.
Rewards.DUEL = { played = 12, won = 8 }
Rewards.ALL = { minute = 3, kill = 4, help = 2, won = 10, same = 3 } -- same: so often one victim counts
Rewards.MINUTE = { played = 10, won = 15 } -- the most that a minute of fighting pays, and to who has won
Rewards.DAY = 600 -- the most in a day
Rewards.RIVAL = { times = 3, share = 1 / 3 } -- after so many matches in a row against the same single player

-- Tasks: every day one of each row, the same for everybody, and every one can be done alone. what: a number of Account.day.did.
type Task = { what: string, goal: number, coins: number, title: string }
local function task(title: string, what: string, goal: number): Task
	return { title = title, what = what, goal = goal, coins = 50 }
end
Rewards.TASKS = {
	{ task("Parry eight blows", "parries", 8), task("Take ten limbs", "limbs", 10), task("Parry fifteen blows", "parries", 15), task("Take six limbs", "limbs", 6) },
	{ task("Fell twelve opponents", "felled", 12), task("Fell twenty opponents", "felled", 20), task("Fell two monsters", "monsters", 2) },
	{
		task("Clear wave four", "wave", 4), task("Clear eight waves", "waves", 8), task("Beat a great opponent", "great", 1),
		task("Clear wave six", "wave", 6), task("Clear twelve waves", "waves", 12),
	},
}
Rewards.TOGETHER = 50 -- for all three

function Rewards.tasks(date: number): { Task }
	local out: { Task } = {}
	for i, row in Rewards.TASKS do
		out[i] = row[date % #row + 1]
	end
	return out
end

-- How far this account is with the tasks of the day.
function Rewards.progress(account: Account.Account?, date: number): { CounterModel.Task }
	local out: { CounterModel.Task } = {}
	for i, one in Rewards.tasks(date) do
		local did = if account and account.day.date == date then account.day.did[one.what] or 0 else 0
		out[i] = { title = one.title, count = math.min(did, one.goal), goal = one.goal, coins = one.coins }
	end
	return out
end

function Rewards.new(io: Io): Rewards
	return setmetatable({ io = io, taken = {}, reached = {}, rivals = {} } :: Fields, Rewards)
end

-- What a wave pays whoever had a part in it: for clearing it, and for a great opponent.
function Rewards.wave(wave: number, boss: boolean, difficulty: string): (number, number)
	local times = Rewards.TIMES[difficulty] or 1
	return math.round(math.min(Rewards.FIRST + wave, Rewards.MOST) * times), if boss then math.round(Rewards.GREAT * times) else 0
end

-- What a match against players pays this one: for playing, for winning; or why nothing. Before the limit of the day.
function Rewards.match(report: Report, share: Share): (number, number, string?)
	if share.left then
		return 0, 0, "left"
	elseif not next(share.wounded) then
		return 0, 0, "idle"
	end
	local won = report.winner == share.id
	local played, more = 0, 0
	if report.mode == "Duel" then
		for _, other in report.shares do
			if other.id ~= share.id and not (share.wounded[other.id] and other.wounded[share.id]) then
				return 0, 0, "blood"
			end
		end
		played, more = Rewards.DUEL.played, if won then Rewards.DUEL.won else 0
	else
		local all = Rewards.ALL
		played = math.floor(share.present / 60 * all.minute) + share.helped * all.help
		for _, times in share.victims do
			played += math.min(times, all.same) * all.kill
		end
		more = if won then all.won else 0
	end
	local most = math.floor(share.present / 60 * (if won then Rewards.MINUTE.won else Rewards.MINUTE.played))
	played = math.min(played, most)
	return played, math.min(more, most - played), nil
end

-- Whether this is one more match in a row against the same single player than is paid in full.
local function rival(self: Rewards, report: Report, share: Share): boolean
	local other = if #report.shares == 2 then report.shares[if report.shares[1] == share then 2 else 1].id else 0
	local before = self.rivals[share.id]
	local times = if before and before.id == other and other ~= 0 then before.times + 1 else 1
	self.rivals[share.id] = { id = other, times = times }
	return times > Rewards.RIVAL.times
end

-- A wave that this one has earned something with.
local function earned(report: Report, share: Share): boolean
	return report.kind == "Wave" and report.won and report.earned and share.felled + share.helped > 0
end

-- What counts for the tasks: so much more, and as far as this.
local function deeds(report: Report, share: Share): ({ [string]: number }, { [string]: number })
	local add: { [string]: number } = { limbs = share.limbs, parries = share.parries, felled = share.felled, monsters = share.monsters }
	local most: { [string]: number } = {}
	if earned(report, share) then
		add.waves, add.great, most.wave = 1, if report.boss then 1 else 0, report.wave or 0
	end
	for what, n in table.clone(add) do
		if n == 0 then
			add[what] = nil
		end
	end
	return add, most
end

-- A wave or a match is over: pays everybody their part, and gives what each has got, for the screen. A report that comes again
-- pays nothing: it is known here, and every payment has an id made of server, match and wave.
function Rewards.take(self: Rewards, report: Report): { [number]: Reward }
	local out: { [number]: Reward } = {}
	local key = `{self.io.server}:{report.match}.{report.wave or 0}`
	if self.taken[key] then
		return out
	end
	self.taken[key] = true
	local date = self.io.date()
	local before, counted = self.reached[report.match] or 0, report.counted or 0
	if report.kind == "Wave" and report.won then
		self.reached[report.match] = math.max(before, counted)
	end
	for _, share in report.shares do
		local reward: Reward = { kind = report.kind, coins = 0, lines = {}, why = nil }
		-- One line of the reward. Of an account that is not known yet nobody can say how much it will be: all of it, most likely.
		local function pay(what: string, coins: number, change: Change): number
			local why, paid = self.io.put(share.id, change)
			local got: number = if why then 0 else (paid or coins)
			if got > 0 then
				reward.coins += got
				table.insert(reward.lines, { what = what, coins = got })
			end
			return got
		end
		local function earn(what: string, coins: number, id: string, once: string?, daily: { source: string, most: number }?): number
			return if coins <= 0 then 0 else pay(what, coins, { kind = "earn", id = `{key}:{id}`, currency = CURRENCY, coins = coins, once = once, daily = daily })
		end
		if earned(report, share) then
			local cleared, great = Rewards.wave(report.wave or 1, report.boss == true, report.difficulty)
			earn("wave", cleared, "wave")
			earn("great", great, "great")
			for _, mark in Rewards.MARKS do
				if before < mark.wave and counted >= mark.wave then
					earn("mark", mark.coins, `mark{mark.wave}`, `{report.difficulty}:{mark.wave}`)
				end
			end
		elseif report.kind == "Match" then
			local again = rival(self, report, share)
			local played, more, why = Rewards.match(report, share)
			if again then
				played, more = math.floor(played * Rewards.RIVAL.share), math.floor(more * Rewards.RIVAL.share)
			end
			local daily = { source = "versus", most = Rewards.DAY }
			local got = earn("match", played, "match", nil, daily) + earn("won", more, "won", nil, daily)
			reward.why = why or (if got < played + more then "day" elseif again then "again" else nil)
		end
		local add, most = deeds(report, share)
		if next(add) or next(most) then
			pay("tasks", 0, {
				kind = "did", id = `{key}:did`, currency = CURRENCY, date = date, add = add, most = most,
				tasks = Rewards.tasks(date) :: any, all = Rewards.TOGETHER,
			})
		end
		if reward.coins > 0 or reward.why then
			out[share.id] = reward
		end
	end
	return out
end

-- Somebody is here whose account is known: the first time ever there is a gift.
function Rewards.welcome(self: Rewards, id: number): Reward?
	local account = self.io.of(id)
	if not account or account.marks.First then
		return nil
	end
	local why, paid = self.io.put(id, { kind = "earn", id = `{self.io.server}:first`, currency = CURRENCY, coins = Rewards.WELCOME, once = "First" })
	return if why or not paid or paid == 0 then nil else { kind = "Gift", coins = paid, lines = { { what = "first", coins = paid } }, why = nil }
end

return Rewards
