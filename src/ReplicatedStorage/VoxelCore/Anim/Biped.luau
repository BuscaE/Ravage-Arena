--!strict
--!native
--!optimize 2
-- Animates any two-legged kit: what the body does by itself, what its action adds, what it suffers. A pure function of
-- the State, evaluated by the server for hit tests and by clients for drawing.

local Posture = require(script.Parent.Posture)
local Skeleton = require(script.Parent.Skeleton)
local Gait = require(script.Parent.Gait)
local Library = require(script.Parent.Library)
local Strain = require(script.Parent.Strain)
local Moves = require(script.Parent.Moves)
local Rig = require(script.Parent.Parent.Rig)
local Locomotion = require(script.Parent.Parent.Locomotion)
local Pose = require(script.Parent.Parent.Pose)
local Weapons = require(script.Parent.Parent.Weapons)

type State = Pose.State
export type Spec = Skeleton.Spec
export type Animator = {
	animate: (State) -> (Rig.Poses, number?, { [string]: CFrame }?),
	gait: ((State, Vector3, number, number) -> number)?,
	STRIDE: number, shift: number?, -- studs by which bones are moved besides being turned, in all
	fall: number?, -- seconds a dying body is posed before physics takes over
}

local MOVED = 0.55 -- leg lengths the pelvis is moved at most, in all
local FALL = 0.6

local base, now = Posture.new(), Posture.new()
local strain: { number } = table.create(12, 0)

local held: { [string]: Skeleton.Held } = {}
local function heldOf(id: string): Skeleton.Held
	local h = held[id]
	if not h then
		local w = Weapons.get(id)
		h = { reach = 0, edge = 0, back = 0, across = 0, behind = w.offhand, heavy = (w.heft or 0) > 0.9 } :: Skeleton.Held
		for _, box in w.boxes do
			local far = box.size.Z / 2 - box.offset.Position.Z
			if far > h.reach then
				h.reach, h.across = far, box.size.Y / 2
				h.edge, h.back = box.size.X / 2 + box.offset.X, box.size.X / 2 - box.offset.X
			end
		end
		held[id] = h
	end
	return h
end

local Biped = {}

function Biped.new(spec: Spec): Animator
	local k = Skeleton.new(spec)
	if spec.name and Library.own(spec.name .. "_Idle") then
		k.kind = spec.name
	end
	local accel = Locomotion.params(spec.name or "").brake

	local function animate(s: State): (Rig.Poses, number?, { [string]: CFrame }?)
		local action = s.action
		local vel, carried = s.vel, Vector3.zero
		if action then
			-- of that only what really moves the body: a wall or an opponent may hold it
			carried = Moves.carried(action, accel, s.actionT)
			local speed = carried.Magnitude
			if speed > 1e-6 then
				vel -= carried * (math.clamp(vel:Dot(carried) / speed, 0, speed) / speed)
			end
		end
		local pace = Gait.pace(k, vel, s.turn)
		Strain.of(s, pace, strain)
		local legs = Gait.base(k, s, vel, pace, base)
		Strain.add(strain, base)
		Gait.knuckles(k, s, vel, pace, base)
		local p = base
		if action then
			p = now
			Moves.pose({ k = k, state = s, base = base, strain = strain, vel = vel, pace = pace, legs = legs, carried = carried }, action, s.actionT, p)
		end
		local locals, grips, low = Skeleton.pose(k, p, s.hand, s.weapon and heldOf(s.weapon), s.missing)
		-- Pose.solve lowers the body onto its lowest foot. Feet are placed over the ground here already.
		return locals, if #s.supports > 0 then low else 0, grips
	end

	return {
		animate = animate,
		gait = function(state: State, _move: Vector3, _turn: number, dt: number): number
			return Gait.advance(k, state.vel, state.turn, dt)
		end,
		STRIDE = 1.8 * k.leg,
		shift = MOVED * k.leg,
		fall = if k.kind and Library.own(`{k.kind}_Death`) then Library.get(`{k.kind}_Death`).length else FALL,
	}
end

return Biped
