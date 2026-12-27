--!strict
-- What a match has brought in coins, added up from what the server says after each wave and at the end (CounterModel.Reward),
-- for the line in the fight and the one on the results.

local Catalogue = require(script.Parent.Catalogue)
local CounterModel = require(script.Parent.CounterModel)
local ShopModel = require(script.Parent.ShopModel)

type Fields = { coins: number, parts: { { what: string, coins: number } }, why: string? }
local Earned = {}
Earned.__index = Earned
export type Earned = typeof(setmetatable({} :: Fields, Earned))

local function saysOf(parts: { { what: string, coins: number } }): string
	local list: { string } = {}
	for _, part in parts do
		local title = CounterModel.FOR[part.what]
		if title and part.coins > 0 then
			table.insert(list, if #parts > 1 then `{title} {ShopModel.number(part.coins)}` else title)
		end
	end
	return table.concat(list, ", ")
end

function Earned.new(): Earned
	return setmetatable({ coins = 0, parts = {}, why = nil } :: Fields, Earned)
end

-- Another match begins.
function Earned.begin(self: Earned)
	self.coins, self.parts, self.why = 0, {}, nil
end

-- Takes it in; a gift belongs to no match. Returns the line for the fight, if there is something to say in it.
function Earned.take(self: Earned, reward: CounterModel.Reward): string?
	if reward.kind == "Gift" then
		return nil
	end
	self.coins += reward.coins
	self.why = reward.why or self.why -- one wave that paid less is still to be explained at the end of the run
	for _, line in reward.lines do
		local known = nil
		for _, part in self.parts do
			known = if part.what == line.what then part else known
		end
		if known then
			known.coins += line.coins
		else
			table.insert(self.parts, table.clone(line))
		end
	end
	if reward.kind ~= "Wave" or reward.coins <= 0 then
		return nil
	end
	-- One line in the fight has room for two reasons (waves 5 and 10 can bring four); the results name them all.
	local first = reward.lines[1]
	local says = if #reward.lines > 2 and CounterModel.FOR[first.what] then `{CounterModel.FOR[first.what]} and {#reward.lines - 1} more` else saysOf(reward.lines)
	return `+{ShopModel.number(reward.coins)}  {says}`
end

-- For the results: how many, for what, and why not more. "" where there is nothing to say.
function Earned.lines(self: Earned): (string, string, string)
	local why = if self.why then CounterModel.NOTHING[self.why] or "" else ""
	if self.coins == 0 then
		return "", "", why
	end
	return `+{ShopModel.number(self.coins)} {Catalogue.CURRENCIES.Arena.title}`, saysOf(self.parts), why
end

return Earned
