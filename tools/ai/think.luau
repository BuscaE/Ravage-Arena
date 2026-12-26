-- What a decision costs: the spread of the times of single decisions, by opponent. On a busy computer the low end says more
-- than the mean. kinds= seeds= secs=
local Bouts = require(game:GetService("ServerStorage").UnitTest.Bouts)
local Brain = require(game:GetService("ServerStorage").VoxelLab.AI.Brain)
local times: { number } = {}
local think = Brain.think
Brain.think = function(self, now)
	local before = os.clock()
	think(self, now)
	table.insert(times, os.clock() - before)
end
local i = 0
for _, kind in ("__kinds__"):split(",") do
	i += 1
	if i % __N__ ~= __K__ - 1 then continue end
	table.clear(times)
	for seed = 1, __seeds__ do
		Bouts.fight({ kind = kind, style = "Allround", seed = seed, seconds = __secs__, sparring = true })
	end
	table.sort(times)
	local function at(share: number): number
		return times[math.max(1, math.ceil(#times * share))] * 1000
	end
	print(string.format("T %-12s %5d decisions | ms: 10%% %.3f, median %.3f, 90%% %.3f, 99%% %.3f", kind, #times, at(0.1), at(0.5), at(0.9), at(0.99)))
end
