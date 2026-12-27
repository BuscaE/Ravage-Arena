--!strict
-- What the arena shows and sounds by itself: the bars and doors of the gates, the barricades that break and stand again, the light of
-- the fires. The server writes down what happened and when (GateMotion); how it looks is decided here, and whether anything
-- can be passed is not.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GateMotion = require(ReplicatedStorage.VoxelNet.GateMotion)
local HazardMotion = require(ReplicatedStorage.VoxelNet.HazardMotion)

local BARS = "Grille" -- the group of a gate that hangs on a chain; all others are leaves of a door
local LOOK = 1 -- seconds between two looks for gates and fires; they come and go with their arena
local FRESH = 0.5 -- seconds after which something is over: whoever joins later neither sees nor hears it
local FLICKER, QUICK = 0.18, 5 -- share of a fire's light that comes and goes, and how fast

type Voice = { name: string, volume: number, speed: number } -- a recording of Feedback.SOUNDS
local SOUNDS: { [string]: { Voice } } = {
	Pull = { { name = "clash", volume = 0.3, speed = 0.5 }, { name = "step", volume = 0.35, speed = 0.6 } }, -- a tug at the chain
	Fall = { { name = "clash", volume = 0.85, speed = 0.45 }, { name = "crush", volume = 0.9, speed = 0.55 }, { name = "quake", volume = 0.35, speed = 1.7 } },
	Open = { { name = "draw", volume = 0.4, speed = 0.35 }, { name = "step", volume = 0.45, speed = 0.45 } }, -- a leaf that gets going
	Shut = { { name = "crush", volume = 0.6, speed = 0.7 }, { name = "step", volume = 0.6, speed = 0.55 } },
	Break = { { name = "snap", volume = 1, speed = 0.6 }, { name = "snap", volume = 0.7, speed = 1.05 }, { name = "crush", volume = 0.8, speed = 0.85 } },
	Stand = { { name = "step", volume = 0.6, speed = 0.7 } },
}
-- Where dust rises, in studs from the thing itself, and how much at each point.
local DUST: { [string]: { count: number, at: { Vector3 } } } = {
	Fall = { count = 14, at = { Vector3.new(-5, 0.2, 1.2), Vector3.new(0, 0.2, 1.2), Vector3.new(5, 0.2, 1.2) } },
	Break = { count = 16, at = { Vector3.new(-3, 2, 0), Vector3.new(3, 2, 0) } },
	Stand = { count = 8, at = { Vector3.new(-3, 0.3, 0), Vector3.new(3, 0.3, 0) } },
}

type Find = (tag: string) -> { any }
type Fields = {
	effects: any?, sound: any?, find: Find, looked: number, gates: { any }, glows: { any }, sites: { any },
	height: { [any]: number }, -- of a gate's bars as drawn
	pulls: { [any]: number }, -- of a rising gate that have been heard
	since: { [any]: number }, -- of a barricade's last change that was seen; negative if it broke then
	home: { [BasePart]: CFrame }, -- where a bar stands while its gate is shut
	bright: { [any]: number }, -- of a light as the server made it
}

local ArenaView = {}
ArenaView.__index = ArenaView
export type ArenaView = typeof(setmetatable({} :: Fields, ArenaView))

-- effects: CombatEffects, sound: CombatSound; without them it is still and clean.
function ArenaView.new(effects: any?, sound: any?, find: Find?): ArenaView
	return setmetatable({
		effects = effects, sound = sound, find = find or function(tag: string): { any }
			return CollectionService:GetTagged(tag)
		end, looked = -math.huge, gates = {}, glows = {}, sites = {},
		height = {}, pulls = {}, since = {}, home = {}, bright = {},
	} :: Fields, ArenaView)
end

local function happen(self: ArenaView, what: string, at: CFrame)
	if self.sound then
		for _, v in SOUNDS[what] do
			self.sound:play(v.name, at.Position + Vector3.yAxis * 2, v.volume, v.speed)
		end
	end
	local dust = DUST[what]
	if self.effects and dust then
		for _, offset in dust.at do
			self.effects:burst("dust", (at * CFrame.new(offset)).Position, Vector3.yAxis, dust.count)
		end
	end
end

-- Where a leaf or the bars of a gate are; nil: this model does not move. The bars of the Colosseum say nothing of their way: they go up.
local function placed(group: any, home: CFrame, frame: CFrame, height: number, share: number): CFrame?
	if group.Name == BARS then
		local by = group:GetAttribute("by")
		return home + (if by then frame:VectorToWorldSpace(by) * (height / GateMotion.LIFT) else Vector3.yAxis * height)
	end
	local move = { by = group:GetAttribute("by"), about = group:GetAttribute("about"), axis = group:GetAttribute("axis"), turn = group:GetAttribute("turn") }
	if not move.by and not move.turn then
		return nil
	end
	return frame * HazardMotion.moved(move :: any, share) * frame:Inverse() * home
end

local function slide(self: ArenaView, gate: any, now: number)
	if not gate.PrimaryPart then
		return -- not all of it has arrived
	end
	local frame, bars = gate.PrimaryPart.CFrame, gate:FindFirstChild(BARS) ~= nil
	local up, seconds = gate:GetAttribute("Up") == true, now - (gate:GetAttribute("Since") or 0)
	local height, before = GateMotion.height(up, seconds), self.height[gate]
	local share = GateMotion.leaf(up, seconds)
	self.height[gate] = height
	if before ~= height or self.looked == now then -- what arrives late is found with the next look
		for _, group in gate:GetChildren() do
			for _, part in if group:IsA("Model") then group:GetChildren() else {} do
				if part:IsA("BasePart") then
					local home = self.home[part] or part.CFrame -- the server never moves them
					local at = placed(group, home, frame, height, share)
					if not at then
						break
					end
					self.home[part] = home
					if part.CFrame ~= at then
						part.CFrame = at
					end
				end
			end
		end
	end
	if before and before > 0 and height == 0 and seconds < GateMotion.FALL + FRESH then
		happen(self, if bars then "Fall" else "Shut", frame)
	end
	local pull = if not up then 0 elseif bars then math.min(GateMotion.PULLS, math.floor(seconds / GateMotion.RISE * GateMotion.PULLS) + 1) else 1
	if pull > (self.pulls[gate] or 0) and seconds < GateMotion.RISE then
		happen(self, if bars then "Pull" else "Open", frame)
	end
	self.pulls[gate] = pull
end

local function watch(self: ArenaView, site: any, now: number)
	local since, stands = site:GetAttribute("Since") or 0, site:GetAttribute("Stands") == true
	local change, before = if stands then since else -since, self.since[site]
	if change ~= before then
		self.since[site] = change
		-- those that stand when they are first seen have not just been raised
		if now - since < FRESH and (before or not stands) then
			happen(self, if stands then "Stand" else "Break", site.CFrame)
		end
	end
end

-- What is gone takes along what is known of it. (Not by weak tables: the engine may drop an entry whose part is still there, and
-- then an open door would be taken for a shut one.)
local function forget(self: ArenaView)
	for _, known in { self.height, self.pulls, self.since, self.home, self.bright } :: { { [any]: any } } do
		for thing in known do
			if not thing.Parent then
				known[thing] = nil
			end
		end
	end
end

-- Each frame. now: the server's time.
function ArenaView.frame(self: ArenaView, now: number)
	if now - self.looked >= LOOK then
		self.looked = now
		forget(self)
		self.gates, self.glows, self.sites = self.find(GateMotion.TAG), self.find(GateMotion.GLOW), self.find(GateMotion.BARRICADE)
	end
	for _, gate in self.gates do
		if gate.Parent then -- else its arena has been taken down since the last look
			slide(self, gate, now)
		end
	end
	for _, site in self.sites do
		if site.Parent then
			watch(self, site, now)
		end
	end
	local still = GuiService.ReducedMotionEnabled
	for i, light in self.glows do
		if not light.Parent then
			continue
		end
		local bright = self.bright[light] or light.Brightness
		self.bright[light] = bright
		-- noise reckons with 32 bits: as large as the server time is, every moment would be the same to it
		light.Brightness = if still then bright else bright * (1 + FLICKER * math.noise(now % 1000 * QUICK, i * 7.3))
	end
end

return ArenaView
