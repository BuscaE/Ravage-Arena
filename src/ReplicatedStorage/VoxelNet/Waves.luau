--!strict
-- Where the waves of AirSlash are on this screen. The server sends none of their flight: it follows from where and when a
-- wave began and from the numbers in Weapons. Your own begins with your swing; the server's word about it then only says
-- which wave its blows belong to. Pure: no services, no Instances.

export type Shape = { speed: number, range: number, size: Vector3, targets: number } -- Weapons.Wave
export type Wave = {
	by: number, swing: number?, -- nil: your own, not confirmed yet
	from: Vector3, direction: Vector3, start: number, shape: Shape,
	stop: number, -- studs of its way after which it is gone
	cut: { [number]: boolean }, count: number,
}
type Fields = { list: { Wave } }

local Waves = {}
Waves.__index = Waves
export type Waves = typeof(setmetatable({} :: Fields, Waves))

local LEAVES = 1.5 -- studs behind the middle of the last body it cuts at which it is out of it
local CUTS = { Flesh = true, Heavy = true, Crush = true }
local FORGOTTEN = 1 -- seconds after which a wave of yours that the server has never spoken of is not taken for another

function Waves.new(): Waves
	return setmetatable({ list = {} } :: Fields, Waves)
end

function Waves.launch(self: Waves, by: number, swing: number?, from: Vector3, direction: Vector3, start: number, shape: Shape)
	local wave: Wave = {
		by = by, swing = swing, from = from, direction = direction.Unit, start = start, shape = shape, stop = shape.range, cut = {}, count = 0,
	}
	table.insert(self.list, wave)
end

-- An impact that is due now. shape: of the ultimate of its weapon, if that sends a wave. own: the blow is yours.
function Waves.told(self: Waves, e: { kind: string, by: number?, on: number?, swing: number, point: Vector3, direction: Vector3 }, shape: Shape?, own: boolean, now: number)
	local by = e.by
	if not by then
		return
	end
	if e.kind == "Ultimate" then
		if own then
			for _, w in self.list do
				if w.by == by and not w.swing and now - w.start < FORGOTTEN then
					w.swing = e.swing
					return
				end
			end
		end
		if shape then
			self:launch(by, e.swing, e.point, e.direction, now, shape)
		end
		return
	end
	for _, w in self.list do
		if w.by == by and w.swing == e.swing then
			local along = (e.point - w.from):Dot(w.direction)
			if e.kind == "Wall" then
				w.stop = math.min(w.stop, math.max(0, along))
			elseif e.on and CUTS[e.kind] and not w.cut[e.on] then
				w.cut[e.on] = true
				w.count += 1
				if w.count >= w.shape.targets then
					w.stop = math.min(w.stop, along + LEAVES)
				end
			end
		end
	end
end

-- The frame of each wave now, and how far on its way it is (0..1). Those that are over are gone from the list.
function Waves.frame(self: Waves, now: number, draw: (frame: CFrame, share: number, wave: Wave) -> ())
	for i = #self.list, 1, -1 do
		local w = self.list[i]
		local way = math.max(0, now - w.start) * w.shape.speed
		if way >= w.stop then
			table.remove(self.list, i)
		else
			draw(CFrame.lookAlong(w.from + w.direction * way, w.direction), way / w.shape.range, w)
		end
	end
end

return Waves
