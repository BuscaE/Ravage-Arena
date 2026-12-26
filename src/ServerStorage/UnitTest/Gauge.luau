-- Moves a body of any kit through the game's own state machine and locomotion, without a world, and measures what the eye
-- would see: steps that stand out, what sinks into the ground, feet that slide while they stand. Not a case itself.
local Core = game:GetService("ReplicatedStorage").VoxelCore
local Pose = require(Core.Pose)
local CombatState = require(Core.CombatState)
local Locomotion = require(Core.Locomotion)

local Gauge = {}
Gauge.__index = Gauge

local ASIDE, AHEAD = Vector3.new(0.5, 0, 0), Vector3.new(0, 0, -0.5)
-- A foot stands while it is this low, studs, and neither rises nor falls faster than this, studs/s: one that pushes off is
-- still low when it already goes.
local DOWN, STILL = 0.04, 1

local bodies = {}
local function bodyOf(kit)
	local b = bodies[kit]
	if not b then
		local grid, rig = kit.build(1, 0.3, 1)
		b = { kit = kit, grid = grid, rig = rig, center = Pose.center(grid.sx, grid.sz, grid.voxelSize), corners = {}, cells = {} }
		local v = grid.voxelSize
		for _, box in grid:boneBounds() do
			local list = {}
			for _, x in { box.x0, box.x1 + 1 } do for _, y in { box.y0, box.y1 + 1 } do for _, z in { box.z0, box.z1 + 1 } do
				table.insert(list, Vector3.new(x, y, z) * v)
			end end end
			b.corners[box.bone] = list
		end
		bodies[kit] = b
	end
	return b
end

-- missing: limbs it has lost. gait: how it gets along then (Locomotion's mode), Normal unless given.
function Gauge.new(kit, missing, gait)
	local b = bodyOf(kit)
	local limbs, gone = {}, {}
	for name in kit.limbs do limbs[name] = true end
	for _, name in missing or {} do
		limbs[name] = false
		local l = kit.limbs[name]
		gone[l.upper], gone[l.lower], gone[l.tail or l.lower] = true, true, true
	end
	local state = Pose.rest(CFrame.identity, Pose.supports(b.rig, b.grid:boneBounds(), b.grid.voxelSize, function(bone) return not gone[bone] end))
	for _, name in missing or {} do state.missing[name] = true end
	return setmetatable({
		body = b, gone = gone, state = state, machine = CombatState.new(), legs = Locomotion.new(0), params = Locomotion.params(kit.name),
		caps = { alive = true, limbs = limbs, natural = kit.natural }, gait = gait or "Normal",
		wish = Vector3.zero, spin = 0, now = 0, dt = 1 / 120, refused = 0,
	}, Gauge)
end

function Gauge:ask(kind, move, pitch)
	-- yaw: for a blow that goes up a wall there is one behind it
	local ok, why = CombatState.request(self.machine, { kind = kind, move = move, pitch = pitch or 0, yaw = if kind == "Attack" then math.pi else nil }, self.now, self.caps)
	if not ok then self.refused += 1; self.why = why end
	return ok
end

function Gauge:suffer(event)
	CombatState.interrupt(self.machine, event, self.now)
end

function Gauge:die(yaw)
	local s = self.state
	self.dead = true
	self.machine.action = { id = -1, kind = "Death", weapon = "", move = nil, limb = "", pitch = 0, startup = 0, duration = self.body.kit.fall or 0.6, yaw = yaw,
		from = s.action, fromT = if s.action then s.actionT else nil }
	self.machine.since = self.now
end

local function sync(self)
	self.state.action = self.machine.action
	self.state.actionT = if self.machine.action then self.now - self.machine.since else 0
end

local function step(self)
	self.now += self.dt
	local s = self.state
	local moved = Locomotion.step(self.legs, self.params, {
		wish = CFrame.Angles(0, self.legs.yaw, 0) * self.wish, face = self.legs.yaw + self.spin * self.dt,
		mode = self.gait, action = s.action, actionT = s.actionT + self.dt,
	}, self.dt)
	self.state = Pose.advance(s, self.body.kit, CFrame.new(s.frame.Position + moved) * CFrame.Angles(0, self.legs.yaw, 0), self.dt, self.legs.air)
	if not self.dead then CombatState.update(self.machine, self.now, self.caps) end
	sync(self)
end

-- The lowest point of the cells of a bone.
local function lowest(b, bone, at)
	if not b.cells[bone] then
		local list = {}
		for _, idx in b.grid:occupied() do
			if buffer.readu8(b.grid.bone, idx) == bone then table.insert(list, b.grid:center(idx)) end
		end
		b.cells[bone] = list
	end
	local low = math.huge
	for _, p in b.cells[bone] do low = math.min(low, (at * p).Y) end
	return low - b.grid.voxelSize / 2 * (math.abs(at.RightVector.Y) + math.abs(at.UpVector.Y) + math.abs(at.LookVector.Y))
end

-- script: { { at, function(gauge) } }. watch(gauge, corner, poses, grips) sees every frame.
-- jump: the worst step of a bone that stands out from the steps before and after it, studs. low: how deep each bone went
-- below the ground, by name. slide: the fastest a foot went over the ground while it stood on it, studs/s; skid: all of it.
function Gauge:run(length, script, watch)
	local b = self.body
	local bones = b.rig.bones
	local out = { jump = 0, jumpAt = "", low = {}, slide = 0, slideAt = "", skid = 0 }
	local last, before, older, stood = nil, nil, nil, {}
	local nextEvent = 1
	sync(self)
	for i = 0, math.ceil(length / self.dt) do
		if i > 0 then step(self) end
		while script[nextEvent] and script[nextEvent][1] <= self.now + 1e-6 do
			script[nextEvent][2](self)
			nextEvent += 1
			if not self.dead then CombatState.update(self.machine, self.now, self.caps) end
			sync(self)
		end
		local a = self.state.action
		local what = if a then `{a.kind} {a.move or ""}` else "no action"
		local corner, poses, grips = Pose.solve(b.kit, b.rig, b.center, self.state)
		local base = self.state.frame:Inverse() * corner
		local now, steps = {}, {}
		for bone, list in b.corners do
			if self.gone[bone] then continue end
			local at = base * poses[bone]
			local pivot = bones[bone].pivot
			now[bone * 2 - 1], now[bone * 2] = at * (pivot + ASIDE), at * (pivot + AHEAD)
			local low = math.huge
			for _, p in list do low = math.min(low, (at * p).Y) end
			local name = bones[bone].name
			if low < math.min(0, out.low[name] or 0) then low = lowest(b, bone, at) end -- the box is deeper than what is in it
			if low < (out.low[name] or math.huge) then out.low[name] = low end
		end
		if last then
			for k, p in now do steps[k] = (p - last[k]).Magnitude end
		end
		if before and older then
			for k, d in before do
				local jump = d - math.max(older[k] or d, steps[k] or d)
				if jump > out.jump then
					out.jump, out.jumpAt = jump, string.format("%s at %.3f s in %s", bones[(k + 1) // 2].name, self.now - self.dt, what)
				end
			end
		end
		older, before, last = before, if last then steps else nil, now
		-- the point of a foot that carried it a moment ago is where it was
		local stands = {}
		for _, p in self.state.supports do
			local at = corner * (poses[p.bone] * p.point)
			local was = stood[p.bone]
			if not stands[p.bone] or at.Y < stands[p.bone].at.Y then stands[p.bone] = { at = at, point = p.point } end
			if was and was.point == p.point and was.at.Y < DOWN and at.Y < DOWN and math.abs(at.Y - was.at.Y) < STILL * self.dt then
				local way = ((at - was.at) * Vector3.new(1, 0, 1)).Magnitude
				out.skid += way
				if way / self.dt > out.slide then
					out.slide, out.slideAt = way / self.dt, string.format("%s at %.3f s in %s", bones[p.bone].name, self.now, what)
				end
			end
		end
		stood = stands
		if watch then watch(self, corner, poses, grips) end
	end
	return out
end

return Gauge
