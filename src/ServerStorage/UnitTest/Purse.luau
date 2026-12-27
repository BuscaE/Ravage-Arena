--!strict
-- What waves and matches owe each player, worked out beside the shop from what the session has counted, and held against what
-- the player's own client was told: for sessions with real clients (MatchSession). It reads the numbers of Rewards but nothing
-- of how the shop goes about it. V_Purse_Test shows that it sees a payment too much, too little and one that is only said.

local CounterModel = require(game:GetService("ReplicatedStorage").VoxelNet.CounterModel)
local VoxelLab = game:GetService("ServerStorage").VoxelLab
local Report = require(VoxelLab.Modes.Report)
local Rewards = require(VoxelLab.Shop.Rewards)

type Person = {
	view: CounterModel.View?, coins: number, -- as they were when it was last settled, with what was given and spent since
	rewards: { CounterModel.Reward }, answers: { CounterModel.Answer }, matches: number, -- in a row against the same one
}
type Fields = { people: { [number]: Person }, reports: { Report.Report } }
-- due, got: coins for waves and matches; text: all of it in a line.
export type Settled = { ok: boolean, due: number, got: number, text: string }

local Purse = {}
Purse.__index = Purse
export type Purse = typeof(setmetatable({} :: Fields, Purse))

local PLAYED = { wave = true, great = true, match = true, won = true } :: { [string]: boolean }

function Purse.new(): Purse
	return setmetatable({ people = {}, reports = {} } :: Fields, Purse)
end

function Purse.person(self: Purse, id: number): Person
	local p = self.people[id]
	if not p then
		p = { view = nil, coins = 0, rewards = {}, answers = {}, matches = 0 }
		self.people[id] = p
	end
	return p
end

local function arena(p: Person): number
	return if p.view and p.view.coins then p.view.coins.Arena or 0 else 0
end

-- What this client has got from the shop.
function Purse.told(self: Purse, id: number, message: CounterModel.Message)
	local p = self:person(id)
	if message.account then
		p.view = message.account
	elseif message.answer then
		table.insert(p.answers, message.answer)
	elseif message.reward then
		table.insert(p.rewards, message.reward)
	end
end

-- From here on it counts: what is in the account now is where it begins.
function Purse.begin(self: Purse, id: number)
	local p = self:person(id)
	p.coins = arena(p)
	table.clear(p.rewards)
end

-- Coins that came or went for another reason.
function Purse.moved(self: Purse, id: number, coins: number)
	self:person(id).coins += coins
end

function Purse.report(self: Purse, report: Report.Report)
	table.insert(self.reports, report)
end

-- What this report owes that player, and whether they must hear of it although it is nothing.
local function owed(p: Person, report: Report.Report, id: number): (number, boolean)
	for _, share in report.shares do
		if share.id ~= id then
			continue
		elseif report.kind == "Wave" then
			if not report.won or share.felled + share.helped == 0 then
				return 0, false
			end
			local cleared, great = Rewards.wave(report.wave or 0, report.boss == true, report.difficulty)
			if not report.earned then -- some of them never came: those who fell count
				local fell, lost = 0, report.lost or 0
				for _, one in report.shares do
					fell += one.felled
				end
				return if lost > 0 then cleared * fell // (fell + lost) else 0, true
			end
			return cleared + great, true
		elseif report.won then
			p.matches += 1
			local played, more, why = Rewards.match(report, share)
			if p.matches > Rewards.RIVAL.times then
				return math.floor(played * Rewards.RIVAL.share) + math.floor(more * Rewards.RIVAL.share), true
			end
			return played + more, played + more > 0 or why ~= nil
		end
	end
	return 0, false
end

-- Whether these players have got what all reports since the last time owe them, each once, and have it in their accounts.
function Purse.settle(self: Purse, ids: { number }): { [number]: Settled }
	local out: { [number]: Settled } = {}
	for _, id in ids do
		local p = self:person(id)
		local due, words = 0, 0
		for _, report in self.reports do
			local coins, told = owed(p, report, id)
			due += coins
			words += if told then 1 else 0
		end
		local got, other, heard, sums = 0, 0, 0, true
		for _, reward in p.rewards do
			local played, all = 0, 0
			for _, line in reward.lines do
				all += line.coins
				played += if PLAYED[line.what] then line.coins else 0
			end
			got += played
			other += all - played
			heard += if played > 0 or reward.why then 1 else 0
			sums = sums and all == reward.coins
		end
		local has, should = arena(p), p.coins + got + other
		out[id] = {
			ok = got == due and heard == words and sums and has == should, due = due, got = got,
			text = `{got} of {due} coins for {#self.reports} waves or matches, in {heard} of {words} messages, {other} for tasks; {has} in the account, {should} expected`,
		}
		p.coins = has
		table.clear(p.rewards)
	end
	table.clear(self.reports)
	return out
end

return Purse
