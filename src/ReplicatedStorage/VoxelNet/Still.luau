--!strict
-- For a photograph, in Studio only (ProbeClient's "freeze"): bodies and whatever shines, as they are at one moment, also on a
-- computer that draws eight pictures a second. It knows trails and emitters only, not whose they are, so a new effect needs
-- nothing here.
--
-- Nothing in it goes by the clock of a frame. Until the moment comes the world runs in small steps, however long a frame
-- takes, and stops in the middle of one if need be. A trail cannot be stopped by the engine: its pieces grow older and go, by a
-- clock that nobody can read. So where it was is noted at every step, and at the end it is laid down anew in pieces that live
-- long, each in the one colour of its age. What would be thrown is noted too, thrown at the end, and brought to its age within a few
-- frames.

local STEP, MOST = 1 / 120, 60 -- seconds of a step; steps in one frame
local LONG = 20 -- seconds that a trail can live: the engine allows no more
local LAID, MOVED = 3, 6 -- frames after which the pieces are drawn out, and have been
local RIPE = 5 -- frames in which sparks come to their age
local SLOW = 0.01 -- how fast they are as they are thrown: nothing says that the engine throws any where time stands

type Sample = { time: number, inner: Vector3, outer: Vector3, live: boolean }
type Piece = { ends: { Attachment }, inner: Vector3, outer: Vector3 }
type Thrown = { emitter: ParticleEmitter, count: number, time: number }
type Ripening = { emitter: ParticleEmitter, age: number, aged: number, pace: number }
type Fields = {
	world: any, feel: any, waves: any, roots: { Instance },
	now: number?, -- of the world
	held: number?, -- when it was stopped, by the same time
	ways: { [Trail]: { Sample } },
	thrown: { [ParticleEmitter]: Thrown },
	paces: { [ParticleEmitter]: number }, -- how fast each was before it was stopped
	pace: number, -- what the effects thought of this computer
	pieces: { Piece }, ripening: { Ripening }, frames: number, last: number,
	anchor: Part?,
}

local Still = {}
Still.__index = Still
export type Still = typeof(setmetatable({} :: Fields, Still))
Still.STEP = STEP

local function placeOf(at: Attachment?): Vector3
	local a = at :: Attachment
	return (a.Parent :: BasePart).CFrame * a.Position
end

local function colorAt(color: ColorSequence, time: number): Color3
	local keys = color.Keypoints
	for i = 2, #keys do
		local a, b = keys[i - 1], keys[i]
		if time <= b.Time then
			return a.Value:Lerp(b.Value, (time - a.Time) / math.max(1e-6, b.Time - a.Time))
		end
	end
	return keys[#keys].Value
end

local function numberAt(numbers: NumberSequence, time: number): number
	local keys = numbers.Keypoints
	for i = 2, #keys do
		local a, b = keys[i - 1], keys[i]
		if time <= b.Time then
			return a.Value + (b.Value - a.Value) * (time - a.Time) / math.max(1e-6, b.Time - a.Time)
		end
	end
	return keys[#keys].Value
end

local function each(self: Still, class: string, visit: (any) -> ())
	for _, root in self.roots do
		for _, d in root:GetDescendants() do
			if d:IsA(class) then
				visit(d)
			end
		end
	end
end

local function note(self: Still, now: number)
	for trail, way in self.ways do
		if trail.Attachment0 and trail.Attachment1 and trail.Parent then
			table.insert(way, { time = now, inner = placeOf(trail.Attachment0), outer = placeOf(trail.Attachment1), live = trail.Enabled })
			while now - way[1].time > trail.Lifetime do
				table.remove(way, 1)
			end
		end
	end
end

-- From now on the world, the trails and the waves of this screen run through this, until release(). due: asked after every step
-- whether this is the moment.
function Still.new(world: any, feel: any, waves: any, roots: { Instance }, due: (now: number) -> boolean): Still
	local self: Still = setmetatable({
		world = world, feel = feel, waves = waves, roots = roots, now = nil, held = nil, ways = {}, thrown = {}, paces = {}, pace = feel.effects.pace,
		pieces = {}, ripening = {}, frames = 0, last = 0, anchor = nil,
	} :: Fields, Still)
	local render, follow, fly, told = world.render, feel.frame, waves.frame, waves.told
	rawset(world, "render", function(_, now: number)
		if self.held then
			return
		end
		each(self, "Trail", function(trail)
			self.ways[trail] = self.ways[trail] or {}
		end)
		local from = self.now or now - STEP
		local steps = math.clamp(math.ceil((now - from) / STEP), 1, MOST)
		for i = 1, steps do
			local t = from + (now - from) * i / steps
			self.now = t
			render(world, t)
			follow(feel, (now - from) / steps)
			fly(waves, t)
			note(self, t)
			if due(t) then
				self:hold(t)
				return
			end
		end
	end)
	rawset(feel, "frame", function() end)
	rawset(waves, "frame", function() end)
	rawset(waves, "told", function(_, e: any, now: number)
		told(waves, e, self.now or now)
	end)
	feel.effects.pace = STEP -- a slow computer goes without the rarer effects, but shall be able to show them
	feel.effects.thrown = function(emitter: ParticleEmitter, count: number)
		if not self.held then
			self.thrown[emitter] = { emitter = emitter, count = count, time = self.now or 0 }
		end
	end
	return self
end

-- One trail as it is at that time.
local function lay(self: Still, trail: Trail, way: { Sample }, now: number)
	local life = trail.Lifetime
	for i = 2, #way do
		local a, b = way[i - 1], way[i]
		local age = (now - (a.time + b.time) / 2) / life
		if a.live and b.live and age < 1 and (b.outer - a.outer).Magnitude + (b.inner - a.inner).Magnitude > 1e-3 then
			local piece = trail:Clone()
			local ends: { Attachment } = {}
			for n, place in { a.inner, a.outer } do
				local at = Instance.new("Attachment")
				at.Position = place
				at.Parent = self.anchor
				ends[n] = at
			end
			piece.Name = "Held"
			piece.Attachment0, piece.Attachment1 = ends[1], ends[2]
			piece.Lifetime, piece.MinLength = LONG, 0
			piece.Color, piece.Transparency = ColorSequence.new(colorAt(trail.Color, age)), NumberSequence.new(numberAt(trail.Transparency, age))
			piece.Enabled = true
			piece.Parent = self.anchor
			table.insert(self.pieces, { ends = ends, inner = b.inner, outer = b.outer })
		end
	end
end

-- The moment has come.
function Still.hold(self: Still, now: number)
	self.held = now
	local anchor = Instance.new("Part")
	anchor.Name = "Held"
	anchor.Anchored, anchor.Transparency, anchor.Size, anchor.CFrame = true, 1, Vector3.one * 0.1, CFrame.identity
	anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = false, false, false
	anchor.Parent = self.roots[#self.roots]
	self.anchor = anchor
	for trail, way in self.ways do
		lay(self, trail, way, now)
		trail.Enabled = false
		trail:Clear()
	end
	each(self, "ParticleEmitter", function(emitter)
		self.paces[emitter] = emitter.TimeScale
		emitter.TimeScale = 0
	end)
	for emitter, t in self.thrown do
		local age = now - t.time
		if age < emitter.Lifetime.Max then
			emitter:Clear()
			emitter.TimeScale = SLOW
			emitter:Emit(t.count)
			table.insert(self.ripening, { emitter = emitter, age = age, aged = 0, pace = SLOW })
		end
	end
end

-- A blow that is only shown, and the picture of it so many seconds later.
function Still.blow(self: Still, e: any, age: number)
	local now = self.now or 0
	self.feel:blow(e)
	self.feel.effects:frame(age)
	self:hold(now + age)
end

-- Once per frame. dt: what the last one took. True: the picture is ready.
function Still.frame(self: Still, dt: number): boolean
	if not self.held then
		return false
	end
	self.frames += 1
	if self.frames == LAID then
		for _, piece in self.pieces do
			piece.ends[1].Position, piece.ends[2].Position = piece.inner, piece.outer
		end
	end
	for _, r in self.ripening do
		-- Whether the engine goes by this frame's time or by that of the last one is not known: rather too young than gone.
		r.aged += r.pace * math.max(dt, self.last)
		local left = RIPE + 1 - self.frames
		r.pace = if left > 0 then math.clamp((r.age - r.aged) / left / math.max(dt, 1e-3), 0, 1) else 0
		r.emitter.TimeScale = r.pace
	end
	self.last = dt
	return self.frames >= math.max(MOVED, RIPE + 1)
end

-- Everything goes on.
function Still.release(self: Still)
	rawset(self.world, "render", nil)
	rawset(self.feel, "frame", nil)
	rawset(self.waves, "frame", nil)
	rawset(self.waves, "told", nil)
	self.feel.effects.thrown = nil
	self.feel.effects.pace = self.pace
	for emitter, pace in self.paces do
		emitter.TimeScale = pace
	end
	if self.anchor then
		self.anchor:Destroy()
	end
end

return Still
