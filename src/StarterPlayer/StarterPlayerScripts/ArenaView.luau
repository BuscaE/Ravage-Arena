--!strict
-- What moves in the arena without anybody touching it: the bars of the gates, by what the server wrote on them, and the
-- light of the fires. Looks only: whether a gate can be passed is the server's.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GateMotion = require(ReplicatedStorage.VoxelNet.GateMotion)

local LOOK = 1 -- seconds between two looks for gates and fires; they come with the arena and stay
local FLICKER, QUICK = 0.22, 5 -- share of a fire's light that comes and goes, and how fast

type Find = (tag: string) -> { any }
type Fields = {
	find: Find, looked: number, gates: { any }, glows: { any },
	height: { [any]: number }, -- of a gate's bars as drawn
	home: { [BasePart]: CFrame }, -- where a bar stands while its gate is shut
	bright: { [any]: number }, -- of a light as the server made it
}

local ArenaView = {}
ArenaView.__index = ArenaView
export type ArenaView = typeof(setmetatable({} :: Fields, ArenaView))

function ArenaView.new(find: Find?): ArenaView
	return setmetatable({
		find = find or function(tag: string): { any }
			return CollectionService:GetTagged(tag)
		end, looked = -math.huge, gates = {}, glows = {},
		-- a gate that is gone takes what is known of it along
		height = setmetatable({}, { __mode = "k" }) :: any, home = setmetatable({}, { __mode = "k" }) :: any, bright = setmetatable({}, { __mode = "k" }) :: any,
	} :: Fields, ArenaView)
end

local function slide(self: ArenaView, gate: any, now: number)
	local bars = gate:FindFirstChild("Grille")
	if not bars then
		return -- not all of it has arrived
	end
	local height = GateMotion.height(gate:GetAttribute("Up") == true, now - (gate:GetAttribute("Since") or 0))
	local moved = self.height[gate] ~= height
	self.height[gate] = height
	for _, bar in bars:GetChildren() do
		if not self.home[bar] then
			self.home[bar] = bar.CFrame -- the server never moves them
			moved = moved or height > 0
		end
	end
	if moved then
		for _, bar in bars:GetChildren() do
			bar.CFrame = self.home[bar] + Vector3.yAxis * height
		end
	end
end

-- Each frame. now: the server's time.
function ArenaView.frame(self: ArenaView, now: number)
	if now - self.looked >= LOOK then
		self.looked = now
		self.gates, self.glows = self.find(GateMotion.TAG), self.find(GateMotion.GLOW)
	end
	for _, gate in self.gates do
		slide(self, gate, now)
	end
	local still = GuiService.ReducedMotionEnabled
	for i, light in self.glows do
		local bright = self.bright[light] or light.Brightness
		self.bright[light] = bright
		light.Brightness = if still then bright else bright * (1 + FLICKER * math.noise(now * QUICK, i * 7.3))
	end
end

return ArenaView
