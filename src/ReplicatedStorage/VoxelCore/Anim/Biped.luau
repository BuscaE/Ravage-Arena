--!strict
-- PLACEHOLDER until the animation runtime replaces it: stands still, arms hanging, weapon along the forearm.
local Rig = require(script.Parent.Parent.Rig)
local Pose = require(script.Parent.Parent.Pose)

export type Spec = { rig: Rig.Rig, limbs: { [string]: Pose.Limb }, unit: number }
export type Animator = {
	animate: (Pose.State) -> (Rig.Poses, number?, { [string]: CFrame }?),
	gait: ((Pose.State, Vector3, number, number) -> number)?,
	STRIDE: number, shift: number?, -- studs by which bones are moved besides being turned, in all
}
local Biped = {}
function Biped.new(spec: Spec): Animator
	local grips: { [string]: CFrame } = {}
	for name in spec.limbs do
		grips[name] = CFrame.Angles(-math.pi / 2, 0, 0)
	end
	return {
		animate = function(_state: Pose.State)
			return {}, 0, grips
		end,
		STRIDE = 4,
	}
end
return Biped
