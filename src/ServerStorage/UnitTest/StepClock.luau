--!strict
-- Where the time of a server frame goes: the time that the functions named below have taken themselves, without what they called, frame by
-- frame. Studio's own profiler shows more, but nobody can read it while two clients fight; this fits on one line of a report.
-- For sessions and experiments only: it replaces the functions in their modules, and puts them back at the end.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VoxelLab = game:GetService("ServerStorage").VoxelLab
local Core = ReplicatedStorage.VoxelCore

export type Frame = {
	length: number, -- seconds since the frame before
	scripts: number, -- of them in the functions below
	step: number, -- in Arena.step with everything it calls
	parts: { { name: string, own: number, calls: number } }, -- the longest first
}
export type StepClock = { cut: () -> Frame, stop: () -> () }

local StepClock = {}

-- None of them waits. Those called for every voxel are left out: looking at the clock would take longer than they do.
local WATCHED: { { any } } = {
	{ VoxelLab.Arena, "step", "request" },
	{
		VoxelLab.World, "sweep", "limit", "take", "crush", "wound", "landed", "endStep", "release", "remove", "spawnLoose", "resolve", "shatter", "hold", "spent",
		"commitAll", "commit",
	},
	{ VoxelLab.Obstacles, "visible", "hit", "wallAt", "normal" },
	{ VoxelLab.Legs, "travel", "steer" },
	{ VoxelLab.Character, "step", "act", "refresh", "updateAll" },
	{ VoxelLab.ArenaPlace, "step", "struck", "holds", "mend" },
	{ VoxelLab.Hazards.Hazards, "step", "struck" },
	{ VoxelLab.Modes.Scene, "step" },
	{ VoxelLab.AI.Director, "step" },
	{ VoxelLab.Net.PlayerBinding, "step" },
	{ VoxelLab.Net.Replicator, "mark", "flush", "step", "damaged" },
	{ Core.Impact, "strike" },
	{ Core.Integrity, "weakCells", "evaluate", "split", "sticks", "loosePlates" },
	{ Core.Connectivity, "label", "weakest" },
	{ Core.BladeSweep, "sweep" },
	{ Core.ClashSweep, "resolve" },
	{ Core.VoxelView, "new", "refresh", "setPoses", "transfer", "materialize", "cover" },
	{ Core.VoxelGrid, "extract", "markWounds", "shrunk", "boneBounds" },
	{ Core.Shatter, "chunks" },
	{ Core.Rubble, "settle" },
	{ Core.Pose, "solve" },
}

-- arena: the one that is running; whoever watches it may have put a step of their own over the class's.
-- now: another clock than os.clock, where that one belongs to a simulation.
function StepClock.start(arena: any, now: (() -> number)?): StepClock
	local clock = now or os.clock
	local own: { [string]: number }, calls: { [string]: number } = {}, {}
	local names: { string }, since: { number } = {}, {}
	local depth, step, stepped = 0, 0, 0
	local before: { { module: any, name: string, f: any } } = {}
	local entries = table.clone(WATCHED)
	table.insert(entries, { arena, "step" })
	for _, entry in entries do
		local module = if entry[1] == arena then arena else (require :: any)(entry[1])
		for i = 2, #entry do
			local name = entry[i]
			local f = rawget(module, name)
			if type(f) ~= "function" or table.isfrozen(module) then
				continue
			end
			local label = `{if module == arena then "Arena" else entry[1].Name}.{name}`
			local isStep = label == "Arena.step"
			table.insert(before, { module = module, name = name, f = f })
			module[name] = function(...)
				local at = clock()
				if depth > 0 then
					own[names[depth]] = (own[names[depth]] or 0) + at - since[depth]
				end
				depth += 1
				local level = depth
				names[level], since[level] = label, at
				calls[label] = (calls[label] or 0) + 1
				stepped = if isStep then at else stepped
				local results = table.pack(f(...))
				at = clock()
				if depth >= level then -- else a frame was cut in between
					own[label] = (own[label] or 0) + at - since[level]
					depth = level - 1
					if depth > 0 then
						since[depth] = at
					end
				end
				step += if isStep then at - stepped else 0
				return table.unpack(results, 1, results.n)
			end
		end
	end
	local last = clock()
	return {
		-- Ends a frame: what has happened since the last call.
		cut = function(): Frame
			local at = clock()
			local frame: Frame = { length = at - last, scripts = 0, step = step, parts = {} }
			for name, seconds in own do
				frame.scripts += seconds
				table.insert(frame.parts, { name = name, own = seconds, calls = calls[name] })
			end
			table.sort(frame.parts, function(a, b): boolean
				return a.own > b.own or (a.own == b.own and a.name < b.name)
			end)
			table.clear(own)
			table.clear(calls)
			depth, step, last = 0, 0, at
			return frame
		end,
		stop = function()
			for _, b in before do
				b.module[b.name] = b.f
			end
			table.clear(before)
		end,
	}
end

-- One line: "411 ms: ours 155 (World.sweep 40 in 1, Impact.strike 31 in 1, ...), the rest 256".
function StepClock.tell(frame: Frame, most: number?): string
	local told: { string } = {}
	for i = 1, math.min(most or 6, #frame.parts) do
		local p = frame.parts[i]
		if p.own * 1000 < 0.5 then
			break
		end
		table.insert(told, string.format("%s %.0f in %d", p.name, p.own * 1000, p.calls))
	end
	return string.format("%.0f ms: ours %.0f%s, the rest %.0f", frame.length * 1000, frame.scripts * 1000,
		if #told > 0 then ` ({table.concat(told, ", ")})` else "", (frame.length - frame.scripts) * 1000)
end

return StepClock
