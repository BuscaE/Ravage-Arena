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
local Gait = require(script.Parent.Gait)
local Pose = require(script.Parent.Parent.Pose)
local Weapons = require(script.Parent.Parent.Weapons)
local SwingPose = require(script.Parent.Parent.SwingPose)

type Action = Pose.Action
export type Scene = {
	k: Skeleton.Skeleton, state: Pose.State, base: Posture.Posture, strain: { number },
	vel: Vector3, pace: Gait.Pace, -- what the legs have to walk
	legs: number, -- share of the legs that walking or hopping needs
}

local GLIDE = 0.07 -- seconds over which an interrupted movement runs out while the next one takes over
local AIM_ROOM = 2 -- studs beyond the hand at which the weapon crosses the line of aim exactly
local STEEPEST = 1.2 -- radians below level a blow from above ends at: past straight down the weapon would whirl around
local NEAR = 0.7 -- arm lengths the weapon hand is ahead of the body at most while the blade crosses the front
local FOLDED = 0.4 -- of an arm's length: how close to its shoulder the hand comes
local QUARTER = math.pi / 2
local SMOOTHING = 12 -- 1/s, of Pose.State.vel

local Moves = {}

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Points the weapon along the arc at angle th and brings the hand to where the arc, aimed up or down, needs it.
local function follow(scene: Scene, p: Posture.Posture, action: Action, move: Weapons.Move, th: number, weight: number)
	local k = scene.k
	local arm = k.arms[if action.limb == "LeftArm" then 2 else 1]
	local upright = math.sin(move.arc.roll) ^ 2
	if upright > 0.8 then
		local over = th + STEEPEST + math.clamp(action.pitch, move.arc.pitchMin, move.arc.pitchMax)
		th += (math.sqrt(over * over + 0.04) - over) / 2
	end
	local dir, edge = SwingPose.at(move.arc, action.pitch, th, arm.side)
	if action.pitch ~= 0 then
		local level = SwingPose.at(move.arc, 0, th, arm.side)
		local axis = level:Cross(dir)
		local sin = axis.Magnitude
		if sin > 1e-4 then
			local c = arm.first
			local turn = CFrame.fromAxisAngle(axis / sin, math.atan2(sin, level:Dot(dir)) * weight * 0.8)
			local hand = turn * Vector3.new(p[c] * arm.side, p[c + 1], p[c + 2])
			p[c], p[c + 1], p[c + 2] = hand.X * arm.side, hand.Y, hand.Z
		end
		-- low blows come out of the knees and a bent back
		local down = math.max(0, -action.pitch) * weight
		p[2] -= 0.13 * down
		p[5] -= 0.12 * down
		p[8] += 0.22 * action.pitch * weight
	end
	-- The line of aim starts at the shoulder of an upright body. However deep the body is in its step, the hand comes most of
	-- the way to the plane of the arc; for the rest the weapon is tilted so that in front it meets the point aimed at.
	-- A blow from above comes down in front of the body's middle, not of the shoulder.
	local trunk = Skeleton.trunk(k, p)
	local origin = k.pelvis + k.torso + arm.shoulder * Vector3.new(1 - 0.45 * upright, 1, 1)
	local ahead = math.max(0, math.cos(th)) ^ 2
	local normal = dir:Cross(edge)
	local hand = Skeleton.hand(arm, p, trunk)
	local share = (0.55 + 0.2 * (1 - p[38])) * (0.3 + 0.7 * ahead) * weight
	hand += normal * (normal:Dot(origin - hand) * share)
	-- An opponent may stand right in front: while the blade crosses there the elbow stays bent and hips and chest carry the
	-- blow, else they would stand between the shoulder and the hand. The arm stretches as the blade leaves the front.
	local out = k.pelvis.Z - hand.Z
	if out > 0 then
		-- on the way in it closes gently: a long arm would have to come back at once
		local entering = th * (move.arc.to - move.arc.from) < 0
		local most = k.arm * (NEAR + 0.6 * smooth((math.abs(th) - 0.95) / (if entering then 0.7 else 0.6)))
		hand += Vector3.new(0, 0, (out - out / (1 + (out / most) ^ 6) ^ (1 / 6)) * weight)
	end
	-- nor may the turning chest bring the shoulder up to the hand: the elbow would flip over
	local from = hand - trunk.torsoAt - trunk.torso * arm.shoulder
	local along, room = from:Dot(dir), FOLDED * arm.length
	local short = room * (1 - smooth((from - dir * along).Magnitude / room)) - along
	hand += dir * ((short + math.sqrt(short * short + 0.02 * room * room)) / 2 * weight)
	Skeleton.place(arm, p, trunk, hand)
	Skeleton.point(arm, p, trunk, weight, function(at: Vector3): CFrame
		return SwingPose.frame(dir * AIM_ROOM + normal * (normal:Dot(origin - at) * ahead), edge)
	end)
end

-- A stab: the weapon lies on the line of aim and the hand travels along it.
local function stab(scene: Scene, p: Posture.Posture, action: Action, move: Weapons.Move, t: number, weight: number)
	local k = scene.k
	local arm = k.arms[if action.limb == "LeftArm" then 2 else 1]
	local dir, edge, along = SwingPose.thrust(move, action.pitch, action.startup, t, arm.side)
	local trunk = Skeleton.trunk(k, p)
	local origin = k.pelvis + k.torso + arm.shoulder
	Skeleton.place(arm, p, trunk, Skeleton.hand(arm, p, trunk):Lerp(origin + dir * math.min(along, k.arm), weight))
	Skeleton.point(arm, p, trunk, weight, function(): CFrame
		return SwingPose.frame(dir, edge)
	end)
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

-- out = a -> b as k runs from 0 to 1 (limbs: the same for them, if they take longer). A foot that has to go somewhere else
-- is lifted there, one after the other; a hand that has to go to the other side goes around in front of the body.
local function pass(scene: Scene, a: Posture.Posture, b: Posture.Posture, k: number, out: Posture.Posture, limbs: number?)
	k = math.min(k, 1)
	local late = math.min(limbs or k, 1)
	local w, v = smooth(k), smooth(late)
	for _, arm in scene.k.arms do
		local c = arm.first
		local ax, ay, az, bx, by, bz = a[c], a[c + 1], a[c + 2], b[c], b[c + 1], b[c + 2]
		local x, y, z = (ax + bx) / 2, (ay + by) / 2, (az + bz) / 2
		local short = 0.4 * (math.sqrt(ax * ax + ay * ay + az * az) + math.sqrt(bx * bx + by * by + bz * bz)) - math.sqrt(x * x + y * y + z * z)
		Posture.blend(a, b, v, out, c, c + 6)
		if short > 0 then
			out[c + 2] -= (short + math.max(0, z)) * 4 * v * (1 - v)
		end
	end
	for _, leg in scene.k.legs do
		local c = leg.first
		local own = math.clamp((late - (if leg.side > 0 then 0.35 else 0)) / 0.65, 0, 1)
		local x, z = b[c] - a[c], b[c + 2] - a[c + 2]
		local lift = math.min(0.07, 0.3 * math.sqrt(x * x + z * z)) * (4 * own * (1 - own)) ^ 2
		Posture.blend(a, b, smooth(own), out, c, c + 4)
		out[c + 1] += lift
	end
	Posture.blend(a, b, w, out, 1, 12)
	Posture.blend(a, b, v, out, 37, 38)
end

local posture

-- How far a stopped blow is thrown back, as a share of its active window, at `stopped` seconds after the stop.
local function rebound(w: Weapons.Weapon, move: Weapons.Move, u: number, stopped: number): number
	local most = if move.profile.stops then 0.2 else 0.75 - 0.3 * (w.heft or 0.5)
	return math.min(most, u + 0.15) * (1 - math.exp(-stopped / 0.08))
end

local pool: { Posture.Posture } = {}
local function scratch(index: number): Posture.Posture
	local p = pool[index]
	if not p then
		p = Posture.new()
		pool[index] = p
	end
	return p
end

-- The same body as it was when it still had a weapon in a hand and a limb that is gone now.
local former = Posture.new()
local whole: { number } = table.create(12, 0) -- what acted on that body
local function earlier(scene: Scene, weapon: string, limb: string): Scene
	local state = table.clone(scene.state)
	local arm = limb == "RightArm" or limb == "LeftArm"
	local w = Weapons.all[weapon]
	if weapon == "" then
		state.weapon, state.hand = nil, nil
	elseif w and w.hands > 0 then
		-- the limb names the hand only if that hand is what was lost
		state.weapon = weapon
		state.hand = state.hand or (if arm and w.hands == 1 then limb else "RightArm")
	end
	if state.missing[limb] then
		state.missing = table.clone(state.missing)
		state.missing[limb] = nil
	end
	local legs = Gait.base(scene.k, state, scene.vel, scene.pace, former)
	Strain.of(state, scene.pace, whole)
	Strain.add(whole, former)
	return { k = scene.k, state = state, base = former, strain = whole, vel = scene.vel, pace = scene.pace, legs = legs }
end

-- The posture an action starts out of: the interrupted one, running out over a moment, or the body's own.
local function origin(scene: Scene, action: Action, t: number, depth: number): Posture.Posture
	local from = action.from
	local dropped: string?, behind = nil :: string?, nil :: number?
	if action.kind == "Stagger" and (action.move == "LimbLost" or action.move == "WeaponLost") then
		local kept = scene.state.weapon
		scene = earlier(scene, action.weapon, action.limb)
		if scene.state.weapon and (not kept or action.limb == "LeftArm" or action.limb == "RightArm") then
			dropped, behind = scene.state.hand, Weapons.get(scene.state.weapon).offhand
		end
	elseif from and from.move == "Held" then
		return earlier(scene, from.weapon, from.limb).base
	end
	local out = scene.base
	if from and depth <= 4 then
		out = scratch(depth)
		posture(scene, from, (action.fromT or 0) + GLIDE * (1 - math.exp(-t / GLIDE)), out, depth + 1)
	end
	if dropped and behind then
		Skeleton.letGo(scene.k, out, dropped, behind)
	end
	return out
end

local function hopping(scene: Scene): boolean
	return scene.state.missing.LeftLeg == true or scene.state.missing.RightLeg == true
end

-- Leaves to the legs what standing and walking need, and adds what the body suffers.
local function ground(scene: Scene, p: Posture.Posture, share: number)
	if share > 0 then
		Posture.blend(p, scene.base, share, p, 27, 36)
		Posture.blend(p, scene.base, share * 0.7, p, 1, 3)
	end
	Strain.add(scene.strain, p)
end

-- The arms go on holding the weapon as they do in the stance; share: how much of that the hand's place keeps.
local function keep(scene: Scene, p: Posture.Posture, share: number)
	local left = scene.state.hand == "LeftArm"
	local c, o = if left then Posture.LeftArm else Posture.RightArm, if left then Posture.RightArm else Posture.LeftArm
	local both = scene.base[38]
	-- with both hands on it there is no room to swing it about in front of the body
	Posture.blend(p, scene.base, share + (0.95 - share) * both, p, c, c + 3)
	Posture.blend(p, scene.base, 1, p, c + 4, c + 6)
	Posture.blend(p, scene.base, both, p, o, o + 3)
	p[38] = both
end

local function attack(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	local w = Weapons.get(action.weapon)
	local move = w.moves[action.move :: string]
	local kicking = action.limb == "LeftLeg" or action.limb == "RightLeg"
	local leap = kicking and hopping(scene)
	local clip = Library.get(if leap then "Kick_Leap" else `{action.weapon}_{action.move}`, action.limb == "LeftArm" or action.limb == "LeftLeg")
	local at = math.min(t, action.stopAt or math.huge)
	local s = if at < action.startup then at / action.startup
		elseif at < action.startup + move.active then 1 + (at - action.startup) / move.active
		else 2 + (at - action.startup - move.active) / move.recovery
	local stopped = if action.stopAt then t - action.stopAt else -1
	if stopped > 0 and s > 1 and s <= 2 and not kicking then
		-- the weapon bounces off, and arms, chest and hips go back the way they came; the feet stand
		local thrown = rebound(w, move, s - 1, stopped)
		Clip.sample(clip, s, out)
		Clip.sample(clip, s - thrown, out, 1, 26)
		out[37] = 1
		at -= thrown * move.active
	else
		Clip.sample(clip, s, out)
	end
	if kicking then
		Strain.add(scene.strain, out)
		-- the arms keep what they hold
		if scene.state.weapon then
			keep(scene, out, 0.75)
		end
	else
		ground(scene, out, if hopping(scene) then 1 else scene.legs)
	end
	if stopped > 0 then
		-- thrown back by what stopped it: arms and chest first, then the weight goes onto the back foot
		local way = math.sign(move.arc.to - move.arc.from) * (if action.limb == "LeftArm" then -1 else 1) * (1 - move.arc.roll / QUARTER)
		local heavy = 1 - 0.5 * (w.heft or 0.5)
		local jolt, sway = Strain.pulse(stopped, 0.05) * heavy, Strain.pulse(stopped, 0.12) * heavy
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
			local bounce = if move.profile.stops then 0.1 else 0.35
			th -= math.sign(move.arc.to - move.arc.from) * bounce * (1 - math.exp(-stopped / 0.08))
		end
		if kicking then
			thrust(scene, out, action, move, th, weight)
		elseif move.thrust then
			stab(scene, out, action, move, at, weight)
		else
			follow(scene, out, action, move, th, weight)
		end
	end
	local into = (if action.from then 0.75 else 0.55) * action.startup
	if t < into then
		pass(scene, origin(scene, action, t, depth), out, t / into, out)
	end
	local rest = action.stopAt or action.startup + move.active
	local back = rest + 0.35 * (action.duration - rest)
	if t > back then
		pass(scene, out, scene.base, (t - back) / (action.duration - back), out)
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
	ground(scene, out, if hopping(scene) then 1 else scene.legs)
	-- The weapon is where the guard line puts it, whatever the body does behind it.
	local arm = k.arms[if action.limb == "LeftArm" then 2 else 1]
	local handYaw, handPitch, bladeYaw, bladePitch, bend = Weapons.guardPose(w, action.move or g.default, action.pitch, arm.side)
	local far = math.sqrt(arm.a * arm.a + arm.b * arm.b + 2 * arm.a * arm.b * math.cos(bend))
	local trunk = Skeleton.trunk(k, out)
	Skeleton.place(arm, out, trunk, k.pelvis + k.torso + arm.shoulder + direction(handYaw, handPitch) * far)
	Skeleton.point(arm, out, trunk, 1, function(): CFrame
		return SwingPose.frame(direction(bladeYaw, bladePitch), -Vector3.zAxis)
	end)
	local released = action.releasedAt
	local up = math.min(t, released or math.huge) / g.raise
	if up < 1 then
		pass(scene, origin(scene, action, t, depth), out, up, out)
	end
	if released and t > released then
		pass(scene, out, scene.base, (t - released) / g.lower, out)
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
		pass(scene, origin(scene, action, t, depth), scene.base, math.min(1, t / action.duration), out)
		return
	end
	local missing, state = scene.state.missing, scene.state
	if not why and not action.yaw and action.from and action.from.stopAt then
		why = "Parried" -- a blow that the defender stopped, not one that arrived
	end
	if (why == "LimbLost" or why == "WeaponLost") and missing[action.limb] then
		why = if action.limb == "LeftLeg" or action.limb == "RightLeg" then "LegLost" else "ArmLost"
	elseif why == "LimbLost" then
		why = if hopping(scene) then "LegLost" else "ArmLost"
	end
	local s = t / action.duration
	local name = why and REACTIONS[why]
	if name then
		-- written for the right side: the arm that lost something, the leg one stands on
		local left = state.hand == "LeftArm"
		if why == "ArmLost" then
			left = action.limb == "LeftArm"
		elseif why == "LegLost" then
			left = missing.RightLeg == true
		end
		Clip.sample(Library.get(name, left), s, out)
	else
		directed("React_", action.yaw or 0, s, out)
	end
	ground(scene, out, if hopping(scene) and why ~= "LegLost" then 1 else scene.legs)
	-- a hand that still holds something keeps holding it
	if state.weapon and why ~= "Parried" and why ~= "Draw" then
		keep(scene, out, 0.6)
	end
	-- the blow moves the trunk at once, arms and feet are pulled along
	local into = math.min(if why == "LegLost" then 0.13 elseif name then 0.09 else 0.065, 0.3 * action.duration)
	local from = action.from
	if not name and from and from.kind == "Attack" then
		-- after its own blow the body is turned far away: thrown back as fast as a standing one, the weapon would whip around
		local move = Weapons.get(from.weapon).moves[from.move :: string]
		if (action.fromT or 0) > from.startup + move.active then
			into *= 1.5
		end
	end
	if t < 3 * into then
		pass(scene, origin(scene, action, t, depth), out, t / into, out, t / (3 * into))
	end
	if s > 0.6 then
		pass(scene, out, scene.base, (s - 0.6) / 0.4, out)
	end
end

local function death(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	local s = if action.duration > 0 then math.min(1, t / action.duration) else 1
	directed("Death_", action.yaw or 0, s, out)
	if hopping(scene) then
		Posture.blend(out, scene.base, 0.5 * (1 - s), out, 27, 36)
	end
	Strain.add(scene.strain, out)
	local into = 0.1
	if t < 2 * into then
		pass(scene, origin(scene, action, t, depth), out, t / into, out, t / (2 * into))
	end
end

-- Stands in for a real roll: the body only ducks.
local function roll(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	Posture.blend(scene.base, scene.base, 0, out)
	local low = smooth(t / 0.1) * (1 - smooth((t - 0.35) / (action.duration - 0.35)))
	out[2] -= 0.4 * low
	out[8] -= 0.8 * low
	Strain.add(scene.strain, out)
	if t < 0.1 then
		pass(scene, origin(scene, action, t, depth), out, t / 0.1, out)
	end
end

function posture(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	if action.kind == "Attack" then
		attack(scene, action, t, out, depth)
	elseif action.kind == "Guard" then
		guard(scene, action, t, out, depth)
	elseif action.kind == "Stagger" then
		stagger(scene, action, t, out, depth)
	elseif action.kind == "Roll" then
		roll(scene, action, t, out, depth)
	else
		death(scene, action, t, out, depth)
	end
end

-- What Pose.State.vel shows tau seconds after a body has begun to gain speed by `accel`.
local function ramp(accel: number, tau: number): number
	return if tau <= 0 then 0 else accel * (tau - (1 - math.exp(-SMOOTHING * tau)) / SMOOTHING)
end

-- Studs/s the game carries the body forward for the blow itself at time t (Locomotion.combat), as `vel` shows it. The
-- clip makes the steps for that. ended: when the action was given up.
local function lunge(action: Action, accel: number, t: number, ended: number): number
	local move = action.kind == "Attack" and Weapons.get(action.weapon).moves[action.move :: string]
	local studs = move and move.lunge
	if not move or not studs or studs == 0 then
		return 0
	end
	local from = 0.6 * action.startup
	local full = action.startup + move.active
	local stop = math.min(full, action.stopAt or math.huge, ended)
	if t <= from or stop <= from then
		return 0
	end
	local rise = math.min(studs / (full - from) / accel, stop - from) -- seconds until it is up to speed
	return (ramp(accel, t - from) - ramp(accel, t - from - rise) - ramp(accel, t - stop) + ramp(accel, t - stop - rise))
		* (1 - smooth((t - stop - rise) / 0.22))
end

function Moves.lunge(action: Action, accel: number, t: number): number
	local before = action.from
	local fromT = action.fromT or 0
	return lunge(action, accel, t, math.huge) + (if before then lunge(before, accel, fromT + t, fromT) else 0)
end

-- The posture of an action at its time t.
function Moves.pose(scene: Scene, action: Action, t: number, out: Posture.Posture)
	posture(scene, action, t, out, 1)
end

return Moves
