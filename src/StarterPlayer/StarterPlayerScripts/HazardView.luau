--!strict
-- The dangers of the arena as they are seen and heard. The server writes down when a round began (HazardMotion); from that the
-- parts are moved here, the sign on the ground is lit, and what happens gets its dust and its sound. Whom a danger meets is not
-- decided here.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HazardMotion = require(ReplicatedStorage.VoxelNet.HazardMotion)

local LOOK = 1 -- seconds between two looks for dangers; they come with the arena
local FRESH = 0.5 -- seconds after which something is over: whoever joins later neither sees nor hears it
local SINK, DEPTH = 1.5, 2 -- seconds in which rubble goes into the ground when the arena is cleaned, and studs
local VEIL = 0.35 -- transparency of the plates while they fill: the ground, and what lies on it, stay visible

type Voice = { name: string, volume: number, speed: number } -- a recording of Feedback.SOUNDS
-- dust: at so many places along the danger so many grains; ring: a wave of dust on the ground, studs wide for each stud of the danger.
type Event = { voices: { Voice }, dust: { places: number, count: number, high: number }?, ring: number?, flash: number? }
local TICK: Voice = { name = "clash", volume = 0.22, speed = 0.75 }
-- What happens when a danger comes into a state, by kind. Strike: it begins to harm. Hurt: a blow weakened it.
local EVENTS: { [string]: { [string]: Event } } = {
	Spikes = {
		Warning = { voices = { { name = "draw", volume = 0.4, speed = 0.6 } } },
		Strike = {
			voices = { { name = "draw", volume = 0.9, speed = 1.15 }, { name = "clash", volume = 0.6, speed = 0.8 } },
			dust = { places = 4, count = 5, high = 0.3 },
		},
		Deactivation = { voices = { { name = "draw", volume = 0.45, speed = 0.7 } } },
	},
	FallingPillar = {
		Hurt = { voices = { { name = "crush", volume = 0.8, speed = 0.7 }, { name = "snap", volume = 0.6, speed = 0.7 } }, dust = { places = 1, count = 14, high = 3 } },
		Warning = { voices = { { name = "snap", volume = 1, speed = 0.45 }, { name = "crush", volume = 0.7, speed = 0.5 } }, dust = { places = 1, count = 18, high = 2 } },
		Activation = { voices = { { name = "swing", volume = 0.9, speed = 0.4 }, { name = "snap", volume = 0.8, speed = 0.6 } } },
		Active = {
			voices = { { name = "quake", volume = 1, speed = 0.9 }, { name = "crush", volume = 1, speed = 0.5 } },
			dust = { places = 6, count = 14, high = 0.6 }, ring = 1,
		},
	},
	FallingStone = {
		Warning = { voices = { { name = "crush", volume = 0.45, speed = 0.6 } }, dust = { places = 3, count = 6, high = 12 } }, -- grit comes first
		Activation = { voices = { { name = "swing", volume = 0.8, speed = 0.45 } } },
		Strike = {
			voices = { { name = "quake", volume = 0.9, speed = 1.1 }, { name = "crush", volume = 1, speed = 0.6 } },
			dust = { places = 5, count = 12, high = 0.5 }, ring = 1.3,
		},
	},
	SpikePit = {
		Warning = { voices = { { name = "clash", volume = 0.5, speed = 0.4 } }, dust = { places = 2, count = 4, high = 0.3 } },
		Activation = { voices = { { name = "clash", volume = 0.9, speed = 0.42 }, { name = "crush", volume = 0.6, speed = 0.5 } }, dust = { places = 3, count = 6, high = 0.3 } },
		Cooldown = { voices = { { name = "clash", volume = 0.7, speed = 0.5 }, { name = "step", volume = 0.6, speed = 0.6 } } },
	},
	Press = {
		Warning = { voices = { { name = "clash", volume = 0.45, speed = 0.45 } } },
		Strike = {
			voices = { { name = "quake", volume = 0.9, speed = 1.2 }, { name = "clash", volume = 0.9, speed = 0.4 }, { name = "crush", volume = 0.8, speed = 0.6 } },
			dust = { places = 4, count = 6, high = 0.4 }, ring = 1.2,
		},
		Deactivation = { voices = { { name = "clash", volume = 0.4, speed = 0.5 } } },
	},
	Crusher = {
		Warning = { voices = { { name = "clash", volume = 0.5, speed = 0.42 } } },
		Activation = { voices = { { name = "clash", volume = 1, speed = 0.5 }, { name = "quake", volume = 0.6, speed = 1.5 } }, dust = { places = 3, count = 8, high = 0.4 } },
		Deactivation = { voices = { { name = "clash", volume = 0.4, speed = 0.5 } } },
	},
	Bulkhead = {
		Warning = { voices = { { name = "clash", volume = 0.5, speed = 0.45 } } },
		Active = { voices = { { name = "clash", volume = 1, speed = 0.4 }, { name = "quake", volume = 0.7, speed = 1.3 } }, dust = { places = 1, count = 18, high = 0.3 } },
		Deactivation = { voices = { { name = "clash", volume = 0.5, speed = 0.5 } } },
	},
	Steam = { Warning = { voices = { { name = "swing", volume = 0.4, speed = 1.6 } } }, Active = { voices = { { name = "swing", volume = 0.9, speed = 0.7 } } } },
	ElectricFloor = {
		Warning = { voices = { { name = "snap", volume = 0.3, speed = 1.9 } } },
		Strike = { voices = { { name = "snap", volume = 0.9, speed = 1.7 }, { name = "clash", volume = 0.5, speed = 1.6 } }, flash = 0.5 },
	},
	Barrier = {
		Warning = { voices = { { name = "draw", volume = 0.35, speed = 0.45 } } },
		Strike = { voices = { { name = "draw", volume = 0.9, speed = 0.55 }, { name = "clash", volume = 0.4, speed = 1.8 } }, flash = 0.4 },
		Deactivation = { voices = { { name = "draw", volume = 0.5, speed = 0.4 } } },
	},
	Sweep = {
		Warning = { voices = { { name = "draw", volume = 0.6, speed = 0.4 } } },
		Strike = { voices = { { name = "draw", volume = 0.9, speed = 0.8 } } },
		Deactivation = { voices = { { name = "draw", volume = 0.4, speed = 0.4 } } },
	},
	FireVent = {
		Warning = { voices = { { name = "swing", volume = 0.5, speed = 1.7 } } },
		Strike = { voices = { { name = "swing", volume = 1, speed = 0.55 }, { name = "quake", volume = 0.3, speed = 2 } }, flash = 0.5 },
	},
	CrumblingGround = {
		Warning = { voices = { { name = "snap", volume = 0.7, speed = 0.5 }, { name = "crush", volume = 0.5, speed = 0.7 } }, dust = { places = 3, count = 6, high = 0.3 } },
		Active = { voices = { { name = "crush", volume = 1, speed = 0.5 }, { name = "quake", volume = 0.6, speed = 1.3 } }, dust = { places = 6, count = 10, high = 0.4 } },
	},
	Drum = {
		Warning = { voices = { { name = "crush", volume = 0.6, speed = 1.3 }, { name = "swing", volume = 0.7, speed = 1.8 } } },
		Active = {
			voices = { { name = "quake", volume = 1, speed = 0.75 }, { name = "crush", volume = 1, speed = 0.45 }, { name = "clash", volume = 0.8, speed = 0.5 } },
			dust = { places = 6, count = 14, high = 1 }, ring = 1.4, flash = 1,
		},
	},
	Ruin = {
		Warning = { voices = { { name = "snap", volume = 0.8, speed = 0.5 }, { name = "crush", volume = 0.6, speed = 0.6 } }, dust = { places = 3, count = 8, high = 9 } },
		Strike = {
			voices = { { name = "quake", volume = 0.9, speed = 1.1 }, { name = "crush", volume = 1, speed = 0.6 } },
			dust = { places = 5, count = 12, high = 0.5 }, ring = 1.2,
		},
	},
	RingGate = {
		Warning = { voices = { { name = "clash", volume = 0.4, speed = 0.5 } } },
		Activation = { voices = { { name = "clash", volume = 0.9, speed = 0.55 }, { name = "draw", volume = 0.8, speed = 0.6 } }, dust = { places = 1, count = 14, high = 0.3 } },
		Deactivation = { voices = { { name = "clash", volume = 0.5, speed = 0.45 } } },
	},
}
EVENTS.HighPress = EVENTS.Press
EVENTS.HurledStone = {
	Warning = { voices = { { name = "snap", volume = 0.7, speed = 0.4 }, { name = "swing", volume = 0.6, speed = 0.35 } } }, -- a rope runs out, far away
	Activation = EVENTS.FallingStone.Activation, Strike = EVENTS.FallingStone.Strike,
}
-- What streams out of a danger as long as it is in a state: every so many seconds so many grains from a point of the piece, along
-- its -Z (or upwards), with a voice each time that many have come.
type Stream = { every: number, count: number, point: string, up: boolean?, color: Color3, voice: Voice?, each: number }
local WHITE, FLAME = Color3.fromRGB(232, 236, 238), Color3.fromRGB(255, 240, 170) -- no orange: that is open flesh
local STREAMS: { [string]: { [string]: Stream } } = {
	Steam = {
		Warning = { every = 0.16, count = 2, point = "Nozzle", color = WHITE, voice = { name = "swing", volume = 0.25, speed = 1.9 }, each = 2 },
		Active = { every = 0.05, count = 5, point = "Nozzle", color = WHITE, voice = { name = "swing", volume = 0.6, speed = 0.8 }, each = 6 },
	},
	FireVent = {
		Warning = { every = 0.2, count = 2, point = "Mouth", up = true, color = WHITE, voice = { name = "swing", volume = 0.25, speed = 2 }, each = 2 },
		Active = { every = 0.08, count = 4, point = "Mouth", up = true, color = FLAME, voice = { name = "swing", volume = 0.6, speed = 0.6 }, each = 5 },
	},
	Drum = { Warning = { every = 0.12, count = 3, point = "Leak", up = true, color = WHITE, voice = { name = "swing", volume = 0.45, speed = 2.1 }, each = 2 } },
	Sweep = { Activation = { every = 0.25, count = 0, point = "", color = WHITE, voice = { name = "draw", volume = 0.35, speed = 0.5 }, each = 1 } },
}
-- Groups that are there only at times.
type Look = { state: HazardMotion.State, strength: number, gone: boolean }
local function live(o: Look): boolean
	return o.state == "Activation" or o.state == "Active"
end
local function falls(o: Look): boolean
	return o.state == "Activation"
end
local function lies(o: Look): boolean
	return o.state == "Active" or o.state == "Deactivation"
end
local function before(o: Look): boolean
	return not o.gone and (o.state == "Idle" or o.state == "Warning" or o.state == "Activation")
end
local function after(o: Look): boolean
	return not before(o)
end
local SHOWN: { [string]: { [string]: (Look) -> boolean } } = {
	ElectricFloor = { Arcs = live },
	Barrier = { Field = live },
	Sweep = { Beam = live },
	FireVent = { Flames = live },
	CrumblingGround = { Slab = before, Broken = after },
	Drum = { Drum = before, Scorch = after },
	Ruin = { Stones = falls, Shards = lies },
	FallingStone = { Stone = falls, Shards = lies },
	HurledStone = { Stone = falls, Shards = lies },
	FallingPillar = {
		Falls = before,
		Cracks = function(o) return not o.gone and (o.state == "Warning" or (o.state == "Idle" and o.strength < 0.7)) end,
		Rubble = after,
	},
}
local CLEAR: { [string]: number } = { Field = 0.45, Beam = 0.1, Flames = 0.25 } -- transparency of what is light and no thing

type Group = { name: string, parts: { BasePart }, home: { CFrame }, move: HazardMotion.Move?, shown: ((Look) -> boolean)?, seen: boolean? }
type Seen = { state: HazardMotion.State, struck: boolean, ticks: number, strength: number }
type Danger = {
	kind: string, size: Vector3, times: HazardMotion.Times, origin: CFrame,
	groups: { Group }, count: number,
	share: number, heading: number, sunk: number, -- as drawn
	last: Seen?,
	glow: number, fill: number,
	next: number, puffs: number, -- of what streams out of it: when, and how many so far
}
type Find = (tag: string) -> { any }
type Fields = { effects: any?, sound: any?, find: Find, looked: number, models: { any }, known: { [any]: Danger } }

local HazardView = {}
HazardView.__index = HazardView
export type HazardView = typeof(setmetatable({} :: Fields, HazardView))

-- effects: CombatEffects, sound: CombatSound; without them it is still and clean.
function HazardView.new(effects: any?, sound: any?, find: Find?): HazardView
	local self: HazardView = setmetatable({
		effects = effects, sound = sound, find = find or function(tag: string): { any }
			return CollectionService:GetTagged(tag)
		end, looked = -math.huge, models = {}, known = setmetatable({}, { __mode = "k" }) :: any,
	} :: Fields, HazardView)
	if not find then
		CollectionService:GetInstanceAddedSignal(HazardMotion.TAG):Connect(function()
			self.looked = -math.huge -- what is cast in the middle of a fight warns already
		end)
	end
	return self
end

-- What does not change about it. nil: not all of it has arrived.
local function meet(model: any): Danger?
	local origin, kind, size = model.PrimaryPart, model:GetAttribute("Kind"), model:GetAttribute("Size")
	local times: { [string]: any } = {}
	for _, state in HazardMotion.ORDER do
		times[state] = model:GetAttribute(state)
	end
	if not (origin and kind and size and times.Warning and times.Cooldown) then
		return nil
	end
	local danger: Danger = {
		kind = kind :: any, size = size, times = times :: any, origin = origin.CFrame, groups = {}, count = -1,
		share = 0, heading = 0, sunk = 0, last = nil, glow = -1, fill = -1, next = 0, puffs = 0,
	}
	return danger
end

-- Its parts as the server built them: it never moves them, so what they stand at when they arrive is where they rest.
local function gather(danger: Danger, model: any)
	local parts = 0
	for _, child in model:GetChildren() do
		parts += if child:IsA("Model") and child.Name ~= "Sign" then #child:GetChildren() else 0
	end
	if parts == danger.count then
		return
	end
	danger.count = parts
	local home: { [BasePart]: CFrame } = {}
	for _, g in danger.groups do
		for i, p in g.parts do
			home[p] = g.home[i]
		end
	end
	danger.groups = {}
	for _, child in model:GetChildren() do
		if not child:IsA("Model") or child.Name == "Sign" then
			continue
		end
		local by, turn = child:GetAttribute("by"), child:GetAttribute("turn")
		local shown = if SHOWN[danger.kind] then SHOWN[danger.kind][child.Name] else nil
		local g: Group = {
			name = child.Name, parts = {}, home = {}, shown = shown, seen = nil,
			move = if by or turn then { by = by, about = child:GetAttribute("about"), axis = child:GetAttribute("axis"), turn = turn } else nil,
		}
		if g.move or shown then
			for _, p in child:GetDescendants() do
				if p:IsA("BasePart") then
					table.insert(g.parts, p)
					table.insert(g.home, home[p] or p.CFrame)
				end
			end
			table.insert(danger.groups, g)
		end
	end
	danger.share = -1 -- all of it is put into its place again
end

-- high: it happens so many studs above the ground, and nothing of it there.
local function happen(self: HazardView, danger: Danger, model: any, what: string, high: number?)
	local event = EVENTS[danger.kind] and EVENTS[danger.kind][what]
	if not event then
		return
	end
	-- what falls is loud where it lands, and until then where it stands
	local sign = model:FindFirstChild("Sign")
	local lands = sign and sign.PrimaryPart and (what == "Active" or #HazardMotion.areas(danger.kind, danger.size) == 1)
	local at: CFrame = (if lands then sign.PrimaryPart.CFrame else danger.origin) + Vector3.yAxis * (high or 0)
	local size: Vector3 = if lands then sign:GetAttribute("Size") or danger.size else danger.size
	if self.sound then
		for _, v in event.voices do
			self.sound:play(v.name, at.Position + Vector3.yAxis * 2, v.volume, v.speed)
		end
	end
	if self.effects and event.dust then
		local dust = event.dust
		for i = 1, dust.places do
			local along, across = (i - 0.5) / dust.places - 0.5, (i * 0.618) % 1 - 0.5
			self.effects:burst("dust", (at * CFrame.new(across * size.X, dust.high, along * size.Z)).Position, Vector3.yAxis, dust.count)
		end
	end
	if self.effects and event.flash then
		self.effects:flash(at.Position + Vector3.yAxis * 2, event.flash)
	end
	if self.effects and event.ring and not high then
		self.effects:ring(at.Position + Vector3.yAxis * 0.3, event.ring * math.max(size.X, size.Z) / 2, true)
	end
end

local function stream(self: HazardView, danger: Danger, model: any, state: HazardMotion.State, now: number)
	local s = STREAMS[danger.kind] and STREAMS[danger.kind][state]
	if not s or now < danger.next then
		return
	end
	danger.next, danger.puffs = now + s.every, danger.puffs + 1
	local point = model.PrimaryPart:FindFirstChild(s.point)
	local at = if point then danger.origin * point.CFrame else danger.origin
	if self.effects and s.count > 0 then
		self.effects:burst("dust", at.Position, if s.up then Vector3.yAxis else danger.origin.LookVector, s.count, s.color)
	end
	if self.sound and s.voice and danger.puffs % s.each == 0 then
		self.sound:play(s.voice.name, at.Position, s.voice.volume, s.voice.speed)
	end
end

local function light(danger: Danger, model: any, fill: number, glow: number)
	local sign = model:FindFirstChild("Sign")
	local teeth, plates = sign and sign:FindFirstChild("Teeth"), sign and sign:FindFirstChild("Fill")
	if not plates or not teeth or not sign.PrimaryPart or (math.abs(danger.glow - glow) < 0.01 and danger.fill == fill) then
		return
	end
	local dark = glow <= 0
	if dark ~= (danger.glow <= 0) or danger.fill < 0 then
		for _, group in { teeth, plates } do
			for _, p in group:GetChildren() do
				p.Material = if dark then Enum.Material.SmoothPlastic else Enum.Material.Neon
				p.Transparency = if group == teeth then 0 elseif dark then 1 else VEIL
			end
		end
	end
	local color = HazardMotion.SOOT:Lerp(HazardMotion.YELLOW, glow)
	for _, group in { teeth, plates } do
		for _, p in group:GetChildren() do
			p.Color = color
		end
	end
	if not dark and danger.fill ~= fill then
		local size = sign:GetAttribute("Size") or danger.size
		local places = HazardMotion.rim(size, fill * math.min(size.X, size.Z) / 2)
		for i, p in plates:GetChildren() do
			local place = places[i]
			if place then
				p.Size, p.CFrame = place.size, sign.PrimaryPart.CFrame * place.at
			end
		end
	end
	danger.fill, danger.glow = fill, glow
end

local function draw(danger: Danger, share: number, heading: number, sunk: number, look: Look)
	local moved = share ~= danger.share or heading ~= danger.heading or sunk ~= danger.sunk
	local turn = CFrame.Angles(0, math.rad(heading), 0)
	local origin, back = danger.origin, danger.origin:Inverse()
	for _, g in danger.groups do
		local seen = if g.shown then g.shown(look) else true
		if g.shown and seen ~= g.seen then
			for _, p in g.parts do
				p.Transparency = if seen then CLEAR[g.name] or 0 else 1
			end
		end
		-- What moves goes its way in the heading, whatever its parts are like at rest; what comes out lies in the heading.
		if seen and (moved or not g.seen) then
			local by = if g.move
				then origin * turn * HazardMotion.moved(g.move, share) * turn:Inverse() * back
				else origin * turn * CFrame.new(0, -DEPTH * sunk, 0) * back
			for i, p in g.parts do
				p.CFrame = by * g.home[i]
			end
		end
		g.seen = seen
	end
	danger.share, danger.heading, danger.sunk = share, heading, sunk
end

local function show(self: HazardView, model: any, now: number, still: boolean)
	local danger = self.known[model] or meet(model)
	if not danger then
		return
	end
	self.known[model] = danger
	local since, gone = model:GetAttribute("Since"), model:GetAttribute("Gone")
	local strength, heading = model:GetAttribute("Strength") or 1, model:GetAttribute("Heading") or 0
	local kind, times = danger.kind, danger.times
	local seconds = if since then now - since else -1
	local state, inside = HazardMotion.at(times, seconds)
	local from, held = HazardMotion.harms(kind, times), model:GetAttribute("Held")
	from = if held then math.min(from, HazardMotion.comes(kind, times, held)) else from
	local struck, ticks = seconds >= from and state ~= "Idle", HazardMotion.ticks(kind, times, seconds)
	-- What lies about for good is cleared away; what comes again and again goes by itself.
	local sunk = if gone then now - gone elseif state == "Deactivation" and times.Deactivation < HazardMotion.EVER then inside - times.Deactivation + SINK else 0
	draw(danger, HazardMotion.share(kind, times, seconds, held), heading, math.clamp(sunk / SINK, 0, 1), {
		state = state, strength = strength, gone = gone ~= nil,
	})
	local fill, glow = HazardMotion.sign(kind, times, seconds)
	light(danger, model, fill, if still and glow > 0 then 1 else glow)

	stream(self, danger, model, state, now)

	local last: Seen? = danger.last
	danger.last = { state = state, struck = struck, ticks = ticks, strength = strength }
	if not last and model:GetAttribute("Cast") and state == "Warning" then
		last = { state = "Idle", struck = false, ticks = 0, strength = strength } -- it was not there before
	end
	if not last then
		return -- what was there before anybody looked has not just happened
	end
	if state ~= last.state and inside < FRESH then
		happen(self, danger, model, state)
	end
	if struck and not last.struck and seconds - from < FRESH then
		happen(self, danger, model, "Strike", if held then danger.size.Y * (1 - held) else nil)
	end
	if strength < last.strength and state == "Idle" then
		happen(self, danger, model, "Hurt")
	end
	if ticks > last.ticks and self.sound then
		local at = model:FindFirstChild("Sign")
		local place = if at and at.PrimaryPart then at.PrimaryPart.CFrame else danger.origin
		self.sound:play(TICK.name, place.Position + Vector3.yAxis, TICK.volume, TICK.speed * (1 + 0.08 * ticks))
	end
end

-- Each frame. now: the server's time.
function HazardView.frame(self: HazardView, now: number)
	if now - self.looked >= LOOK then
		self.looked = now
		self.models = self.find(HazardMotion.TAG)
		for _, model in self.models do
			local danger = self.known[model]
			if danger then
				gather(danger, model)
			end
		end
	end
	local still = GuiService.ReducedMotionEnabled
	for _, model in self.models do
		if not model.Parent then
			continue -- its arena has been taken down since the last look
		end
		show(self, model, now, still)
		local danger = self.known[model]
		if danger and (danger.count < 0 or model:GetAttribute("Cast")) then -- of what is cast a part may arrive later
			gather(danger, model)
		end
	end
end

return HazardView
