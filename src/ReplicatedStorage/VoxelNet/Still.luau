--!strict
-- For a photograph, in Studio only (ProbeClient's "freeze"): whatever shines stands still as it is at one moment, the trails
-- with the colours of their age, and every particle where it is. It knows trails and emitters only, not whose they are, so a new
-- effect needs nothing here.
--
-- The engine can stop particles, but not a trail: its pieces grow older and go. So every trail lives long from the beginning,
-- and only looks as short as it is; once it is held, its colours and its fading wander along with the age of its pieces.

local LONG = 20 -- seconds that a trail can live: the engine allows no more
local STEP = 1e-4 -- of that, between what is hidden and what is seen

type Kept = { life: number, color: ColorSequence, fading: NumberSequence, given: ColorSequence? }
type Fields = {
	roots: { Instance },
	trails: { [Trail]: Kept }, -- as they are without this
	emitters: { [ParticleEmitter]: number }, -- how fast each was
	since: number?, -- when it was held
}

local Still = {}
Still.__index = Still
export type Still = typeof(setmetatable({} :: Fields, Still))
Still.LONG = LONG

-- The colours of a trail that lives `life` seconds, for one that lives LONG, `held` seconds after it was stopped.
function Still.color(color: ColorSequence, life: number, held: number): ColorSequence
	local keys = color.Keypoints
	local list = { ColorSequenceKeypoint.new(0, keys[1].Value) }
	for _, key in keys do
		table.insert(list, ColorSequenceKeypoint.new(math.min(1, (held + key.Time * life) / LONG), key.Value))
	end
	table.insert(list, ColorSequenceKeypoint.new(1, keys[#keys].Value))
	return ColorSequence.new(list)
end

-- The same for how it fades. What has been drawn since it was stopped is not seen, nor what had gone by then.
function Still.fading(fading: NumberSequence, life: number, held: number): NumberSequence
	local list = {}
	if held / LONG > STEP then
		table.insert(list, NumberSequenceKeypoint.new(0, 1))
		table.insert(list, NumberSequenceKeypoint.new(math.min(1, held / LONG - STEP), 1))
	end
	for _, key in fading.Keypoints do
		table.insert(list, NumberSequenceKeypoint.new(math.min(1, (held + key.Time * life) / LONG), key.Value, key.Envelope))
	end
	table.insert(list, NumberSequenceKeypoint.new(math.min(1, (held + life) / LONG + STEP), 1))
	table.insert(list, NumberSequenceKeypoint.new(1, 1))
	return NumberSequence.new(list)
end

-- roots: under these are all effects. From now on until release() it must be told of every frame.
function Still.new(roots: { Instance }): Still
	return setmetatable({ roots = roots, trails = {}, emitters = {}, since = nil } :: Fields, Still)
end

-- Once per frame, before it is drawn.
function Still.frame(self: Still, now: number)
	local since = self.since
	local held = if since then now - since else 0
	for _, root in self.roots do
		for _, d in root:GetDescendants() do
			if d:IsA("Trail") then
				local kept: Kept? = self.trails[d]
				if not kept and not since then
					local new: Kept = { life = d.Lifetime, color = d.Color, fading = d.Transparency, given = nil }
					kept, self.trails[d] = new, new
					d.Lifetime = LONG
				elseif kept and kept.given and d.Color ~= kept.given and not since then
					kept.color = d.Color -- it has been painted anew
				end
				if kept and held + kept.life < LONG then
					local given = Still.color(kept.color, kept.life, held)
					d.Color, d.Transparency, kept.given = given, Still.fading(kept.fading, kept.life, held), given
				end
			elseif since and d:IsA("ParticleEmitter") and not self.emitters[d] then
				self.emitters[d] = d.TimeScale
				d.TimeScale = 0
			end
		end
	end
end

function Still.hold(self: Still, now: number)
	self:frame(now)
	self.since = now
	self:frame(now)
end

-- Everything is as if nothing had been.
function Still.release(self: Still)
	for trail, kept in self.trails do
		trail.Lifetime, trail.Color, trail.Transparency = kept.life, kept.color, kept.fading
		trail:Clear()
	end
	for emitter, pace in self.emitters do
		emitter.TimeScale = pace
	end
	table.clear(self.trails)
	table.clear(self.emitters)
	self.since = nil
end

return Still
