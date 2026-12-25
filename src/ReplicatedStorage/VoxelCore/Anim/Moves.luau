--!strict
--!native
--!optimize 2
-- What an action does to the body at a moment of it. The clip moves hips, torso, legs and the hand; the weapon follows the
-- arc of the move, so that it passes exactly where the player aims, however the body gets there.

local Posture = require(script.Parent.Posture)
local Clip = require(script.Parent.Clip)
local Library = require(script.Parent.Library)
local Skeleton = require(script.Parent.Skeleton)
local Strain = require(script.Parent.Strain)
local Pose = require(script.Parent.Parent.Pose)
local Weapons = require(script.Parent.Parent.Weapons)
local SwingPose = require(script.Parent.Parent.SwingPose)

type Action = Pose.Action
export type Scene = {
	k: Skeleton.Skeleton, state: Pose.State, base: Posture.Posture, strain: { number },
	legs: number, -- share of the legs an action must leave to standing on them and walking
}

local GLIDE = 0.07 -- seconds over which an interrupted movement runs out while the next one takes over
local FLOOR = 0.12 -- studs above the ground a weapon's tip stays
local AIM_ROOM = 1.6 -- studs beyond a straight arm at which the weapon crosses the line of aim exactly
local QUARTER = math.pi / 2

local Moves = {}

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function pulse(t: number, peak: number): number
	return if t <= 0 then 0 else t / peak * math.exp(1 - t / peak)
end

local tips: { [string]: number } = {}
-- Studs from the grip to the weapon's far end.
local function tipOf(id: string): number
	local far = tips[id]
	if not far then
		far = 0
		for _, box in Weapons.get(id).boxes do
			far = math.max(far, box.size.Z / 2 - box.offset.Position.Z)
		end
		tips[id] = far
	end
	return far
end

-- Points the weapon along the arc at angle th.
local function follow(scene: Scene, p: Posture.Posture, action: Action, move: Weapons.Move, th: number, weight: number)
	local k = scene.k
	local arm = k.arms[if action.limb == "LeftArm" then 2 else 1]
	local dir, edge = SwingPose.at(move.arc, action.pitch, th, arm.side)
	-- The line of aim starts at the shoulder of an upright body. The hand may be anywhere: in front the weapon crosses the
	-- point the player aims at, out to the sides it only keeps the direction.
	local origin = k.pelvis + k.torso + arm.shoulder
	local ahead = math.max(0, math.cos(th)) ^ 2
	local far = tipOf(action.weapon)
	Skeleton.point(k, p, arm.name, weight, function(hand: Vector3): CFrame
		local line = (dir * (k.arm + AIM_ROOM) + (origin - hand) * ahead).Unit
		local low = (FLOOR - hand.Y) / far
		if line.Y < low then
			local flat = Vector3.new(line.X, 0, line.Z)
			low = math.max(low, -0.98)
			line = (if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)) * math.sqrt(1 - low * low) + Vector3.new(0, low, 0)
		end
		return SwingPose.frame(line, edge)
	end)
end

-- Moves the hand to where the arc, aimed up or down, needs it.
local function aim(p: Posture.Posture, action: Action, move: Weapons.Move, th: number, weight: number)
	if action.pitch == 0 or weight == 0 then
		return
	end
	local side = if action.limb == "LeftArm" then -1 else 1
	local level, aimed = SwingPose.at(move.arc, 0, th, side), SwingPose.at(move.arc, action.pitch, th, side)
	local axis = level:Cross(aimed)
	local sin = axis.Magnitude
	if sin > 1e-4 then
		local c = if side > 0 then Posture.RightArm else Posture.LeftArm
		local turn = CFrame.fromAxisAngle(axis / sin, math.atan2(sin, level:Dot(aimed)) * weight * 0.8)
		local hand = turn * Vector3.new(p[c] * side, p[c + 1], p[c + 2])
		p[c], p[c + 1], p[c + 2] = hand.X * side, hand.Y, hand.Z
	end
	-- low blows come out of the knees and a bent back
	local down = math.max(0, -action.pitch) * weight
	p[2] -= 0.13 * down
	p[5] -= 0.12 * down
	p[8] += 0.22 * action.pitch * weight
end

-- The foot of a kick travels along the arc; the clip says how far the leg is stretched.
local function thrust(scene: Scene, p: Posture.Posture, action: Action, move: Weapons.Move, th: number, weight: number)
	local k = scene.k
	local leg = k.legs[if action.limb == "LeftLeg" then 2 else 1]
	local dir = SwingPose.at(move.arc, action.pitch, th, leg.side)
	local hip = k.pelvis + leg.hip
	local ankle = Skeleton.ankle(k, leg, p)
	Skeleton.step(k, p, leg, ankle:Lerp(hip + dir * (ankle - hip).Magnitude, weight))
end

local posture

local pool: { Posture.Posture } = {}
local function scratch(index: number): Posture.Posture
	local p = pool[index]
	if not p then
		p = Posture.new()
		pool[index] = p
	end
	return p
end

-- The posture an action starts out of: the interrupted one, running out over a moment, or the body's own.
local function origin(scene: Scene, action: Action, t: number, depth: number): Posture.Posture
	local from = action.from
	if not from or depth > 4 then
		return scene.base
	end
	local out = scratch(depth)
	posture(scene, from, (action.fromT or 0) + GLIDE * (1 - math.exp(-t / GLIDE)), out, depth + 1)
	return out
end

-- Leaves to the legs what standing and walking need, and adds what the body suffers.
local function ground(scene: Scene, p: Posture.Posture)
	if scene.legs > 0 then
		Posture.blend(p, scene.base, scene.legs, p, 27, 36)
		Posture.blend(p, scene.base, scene.legs * 0.7, p, 1, 3)
	end
	Strain.add(scene.strain, p)
end

local function attack(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	local w = Weapons.get(action.weapon)
	local move = w.moves[action.move :: string]
	local kicking = action.limb == "LeftLeg" or action.limb == "RightLeg"
	local missing = scene.state.missing
	local leap = kicking and (missing.LeftLeg or missing.RightLeg)
	local clip = Library.get(if leap then "Kick_Leap" else `{action.weapon}_{action.move}`, action.limb == "LeftArm" or action.limb == "LeftLeg")
	local at = math.min(t, action.stopAt or math.huge)
	local s = if at < action.startup then at / action.startup
		elseif at < action.startup + move.active then 1 + (at - action.startup) / move.active
		else 2 + (at - action.startup - move.active) / move.recovery
	Clip.sample(clip, s, out)
	local stopped = if action.stopAt then t - action.stopAt else -1
	if kicking then
		Strain.add(scene.strain, out)
		-- the arms keep what they hold
		if scene.state.weapon then
			local c = if scene.state.hand == "LeftArm" then Posture.LeftArm else Posture.RightArm
			Posture.blend(out, scene.base, 0.75, out, c, c + 6)
			out[38] = scene.base[38]
		end
	else
		ground(scene, out)
	end
	if stopped > 0 then
		-- thrown back by what stopped it: arms and chest first, then the weight goes onto the back foot
		local way = math.sign(move.arc.to - move.arc.from) * (if action.limb == "LeftArm" then -1 else 1) * (1 - move.arc.roll / QUARTER)
		local heavy = 1 - 0.5 * (w.heft or 0.5)
		local jolt, sway = pulse(stopped, 0.05) * heavy, pulse(stopped, 0.12) * heavy
		out[3] += 0.06 * sway
		out[5] += 0.10 * sway
		out[7] -= 0.45 * way * jolt
		out[8] += 0.30 * jolt
		out[11] += 0.20 * sway
	end
	local weight = out[37]
	if weight > 0 then
		local th = SwingPose.angle(move, action.startup, at)
		if stopped > 0 then
			local bounce = if move.profile.stops then 0.15 else 0.75
			th -= math.sign(move.arc.to - move.arc.from) * bounce * (1 - math.exp(-stopped / 0.05))
		end
		if kicking then
			thrust(scene, out, action, move, th, weight)
		else
			aim(out, action, move, th, weight)
			follow(scene, out, action, move, th, weight)
		end
	end
	local into = (if action.from then 0.75 else 0.55) * action.startup
	if t < into then
		Posture.blend(origin(scene, action, t, depth), out, smooth(t / into), out)
	end
	local rest = action.stopAt or action.startup + move.active
	local back = rest + 0.35 * (action.duration - rest)
	if t > back then
		Posture.blend(out, scene.base, smooth((t - back) / (action.duration - back)), out)
	end
end

local function direction(yaw: number, pitch: number): Vector3
	return Vector3.new(math.cos(pitch) * math.sin(yaw), math.sin(pitch), -math.cos(pitch) * math.cos(yaw))
end

local function guard(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	local k = scene.k
	local w = Weapons.get(action.weapon)
	local g = w.guard :: Weapons.Guard
	local clip = Library.get(`{action.weapon}_Guard`, action.limb == "LeftArm")
	Clip.sample(clip, scene.state.time / clip.length, out)
	ground(scene, out)
	-- The weapon is where the guard line puts it, whatever the body does behind it.
	local arm = k.arms[if action.limb == "LeftArm" then 2 else 1]
	local handYaw, handPitch, bladeYaw, bladePitch, bend = Weapons.guardPose(w, action.move or g.default, action.pitch, arm.side)
	local far = math.sqrt(arm.a * arm.a + arm.b * arm.b + 2 * arm.a * arm.b * math.cos(bend))
	Skeleton.place(k, out, arm.name, Skeleton.trunk(k, out), k.pelvis + k.torso + arm.shoulder + direction(handYaw, handPitch) * far)
	Skeleton.point(k, out, arm.name, 1, function(): CFrame
		return SwingPose.frame(direction(bladeYaw, bladePitch), -Vector3.zAxis)
	end)
	local released = action.releasedAt
	local up = math.min(t, released or math.huge) / g.raise
	if up < 1 then
		Posture.blend(origin(scene, action, t, depth), out, smooth(up), out)
	end
	if released and t > released then
		Posture.blend(out, scene.base, smooth((t - released) / g.lower), out)
	end
end

-- A clip written for four directions, mixed by where the blow pushes: 0 = backwards, positive = to the left.
local pushed = Posture.new()
local function directed(name: string, yaw: number, s: number, out: Posture.Posture)
	yaw = (yaw + math.pi) % (2 * math.pi) - math.pi
	local first = if math.abs(yaw) <= QUARTER then "Back" else "Front"
	local share = math.abs(yaw) / QUARTER
	if share > 1 then
		share = 2 - share
	end
	Clip.sample(Library.get(name .. first), s, out)
	if share > 0 then
		Clip.sample(Library.get(name .. "Side", yaw < 0), s, pushed)
		Posture.blend(out, pushed, share, out)
	end
end

local REACTIONS: { [string]: string } = {
	Parried = "React_Parried", ArmLost = "React_ArmLost", LegLost = "React_LegLost", WeaponLost = "React_WeaponLost",
	Draw = "React_Draw", Refused = "React_Refused",
}

local function stagger(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	local why = action.move
	if why == "Feint" then
		Posture.blend(origin(scene, action, t, depth), scene.base, smooth(t / action.duration), out)
		return
	end
	local missing, state = scene.state.missing, scene.state
	if why == "LimbLost" then
		why = if missing.LeftLeg or missing.RightLeg then "LegLost" else "ArmLost"
	end
	local s = t / action.duration
	local name = why and REACTIONS[why]
	if name then
		-- written for the right side: the arm that lost something, the leg one stands on
		local left = state.hand == "LeftArm"
		if why == "ArmLost" then
			left = missing.LeftArm == true and not missing.RightArm
		elseif why == "LegLost" then
			left = missing.RightLeg == true
		end
		Clip.sample(Library.get(name, left), s, out)
	else
		directed("React_", action.yaw or 0, s, out)
	end
	ground(scene, out)
	-- a hand that still holds something keeps holding it
	if state.weapon and why ~= "Parried" and why ~= "Draw" then
		local c = if state.hand == "LeftArm" then Posture.LeftArm else Posture.RightArm
		Posture.blend(out, scene.base, 0.6, out, c, c + 3)
		Posture.blend(out, scene.base, 1, out, c + 4, c + 6)
		out[38] = scene.base[38]
	end
	local into = math.min(0.09, 0.3 * action.duration)
	if t < into then
		Posture.blend(origin(scene, action, t, depth), out, smooth(t / into), out)
	end
	if s > 0.55 then
		Posture.blend(out, scene.base, smooth((s - 0.55) / 0.45), out)
	end
end

local function death(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	directed("Death_", action.yaw or 0, t / action.duration, out)
	if scene.state.missing.LeftLeg or scene.state.missing.RightLeg then
		Posture.blend(out, scene.base, 0.5 * (1 - math.min(1, t / action.duration)), out, 27, 36)
	end
	Strain.add(scene.strain, out)
	local into = 0.12
	if t < into then
		Posture.blend(origin(scene, action, t, depth), out, smooth(t / into), out)
	end
end

function posture(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	if action.kind == "Attack" then
		attack(scene, action, t, out, depth)
	elseif action.kind == "Guard" then
		guard(scene, action, t, out, depth)
	elseif action.kind == "Stagger" then
		stagger(scene, action, t, out, depth)
	else
		death(scene, action, t, out, depth)
	end
end

-- The posture of an action at its time t.
function Moves.pose(scene: Scene, action: Action, t: number, out: Posture.Posture)
	posture(scene, action, t, out, 1)
end

return Moves
