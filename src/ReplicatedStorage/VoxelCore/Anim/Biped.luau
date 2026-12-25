--!strict
--!native
--!optimize 2
-- Animates any two-legged kit: what the body does by itself, what its action adds, what it suffers. A pure function of
-- the State, evaluated by the server for hit tests and by clients for drawing.

local Posture = require(script.Parent.Posture)
local Skeleton = require(script.Parent.Skeleton)
local Gait = require(script.Parent.Gait)
local Strain = require(script.Parent.Strain)
local Moves = require(script.Parent.Moves)
local Rig = require(script.Parent.Parent.Rig)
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

local Biped = {}

function Biped.new(spec: Spec): Animator
	local k = Skeleton.new(spec)

	local function animate(s: State): (Rig.Poses, number?, { [string]: CFrame }?)
		local pace = Gait.pace(k.leg, s.vel, s.turn)
		Strain.of(s, pace, strain)
		local legs = Gait.base(k, s, pace, base)
		Strain.add(strain, base)
		local p = base
		local action = s.action
		if action then
			p = now
			Moves.pose({ k = k, state = s, base = base, strain = strain, legs = legs }, action, s.actionT, p)
		end
		local handle = nil
		if s.weapon and s.hand and not s.missing.LeftArm and not s.missing.RightArm then
			handle = Weapons.get(s.weapon).offhand
		end
		local locals, grips, low = Skeleton.pose(k, p, s.hand, handle, s.missing)
		-- Pose.solve lowers the body onto its lowest foot. Feet are placed over the ground here already.
		return locals, if #s.supports > 0 then low else 0, grips
	end

	return {
		animate = animate,
		gait = function(state: State, _move: Vector3, _turn: number, dt: number): number
			return Gait.advance(k.leg, state.vel, state.turn, dt)
		end,
		STRIDE = 1.8 * k.leg,
		shift = MOVED * k.leg,
		fall = FALL,
	}
end

return Biped
