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
local Daze = require(script.Parent.Daze)
local Gait = require(script.Parent.Gait)
local Aloft = require(script.Parent.Aloft)
local Pose = require(script.Parent.Parent.Pose)
local Weapons = require(script.Parent.Parent.Weapons)
local SwingPose = require(script.Parent.Parent.SwingPose)
local Locomotion = require(script.Parent.Parent.Locomotion)

type Action = Pose.Action
export type Scene = {
	k: Skeleton.Skeleton, state: Pose.State, base: Posture.Posture, strain: { number },
	vel: Vector3, pace: Gait.Pace, -- what the legs have to walk
	legs: number, -- share of the legs that walking or hopping needs
	carried: Vector3, -- velocity that the action gives the body if nothing holds it, see Moves.carried
}

local GLIDE = 0.07 -- seconds over which an interrupted movement runs out while the next one takes over
local STRETCHED = 0.965 -- arm lengths the hand of a blow is from its shoulder at most
local AIM_ROOM = 2 -- studs beyond the hand at which the weapon crosses the line of aim exactly
local STEEPEST = 1.2 -- radians below level a blow from above ends at: past straight down the weapon would whirl around
local NEAR = 0.7 -- arm lengths the weapon hand is ahead of the body at most while the blade crosses the front
local FOLDED = 0.4 -- of an arm's length: how close to its shoulder the hand comes
local QUARTER, TAU = math.pi / 2, 2 * math.pi
local SMOOTHING = 12 -- 1/s, of Pose.State.vel

local Moves = {}

local function wrapped(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Where the line of aim starts: the shoulder of an upright body. A blow from above comes down in front of the body's middle,
-- not of the shoulder.
local function aimed(k: Skeleton.Skeleton, arm: Skeleton.Arm, upright: number): Vector3
	return k.pelvis + k.torso + arm.shoulder * Vector3.new(1 - 0.45 * upright, 1, 1)
end

-- Points the weapon along the arc at angle th and brings the hand to where the arc, aimed up or down, needs it.
-- path: where the grip has to be instead (rest space), as far as `held` says; from: the hand that is to be aimed from then.
local function follow(scene: Scene, p: Posture.Posture, action: Action, move: Weapons.Move, th: number, weight: number, path: Vector3?, held: number?, from: Vector3?)
	weight = math.max(weight, held or 0)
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
	-- However deep the body is in its step, the hand comes most of the way to the plane of the arc; for the rest the weapon is
	-- tilted so that in front it meets the point aimed at.
	local trunk = Skeleton.trunk(k, p)
	local origin = aimed(k, arm, upright)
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
	local reach = hand - trunk.torsoAt - trunk.torso * arm.shoulder
	local along, room = reach:Dot(dir), FOLDED * arm.length
	local short = room * (1 - smooth((reach - dir * along).Magnitude / room)) - along
	hand += dir * ((short + math.sqrt(short * short + 0.02 * room * room)) / 2 * weight)
	if Weapons.get(action.weapon).hands == 0 then
		Skeleton.place(arm, p, trunk, hand)
		return -- a bare fist goes on where the forearm points; behind the back the arc's own direction would turn it over
	end
	if path then
		hand = hand:Lerp(path, held :: number)
		-- where the arm is too short for that, the body goes along
		local to = hand - trunk.torsoAt - trunk.torso * arm.shoulder
		local missing = to.Magnitude - STRETCHED * arm.length
		local nearer = to.Unit * ((missing + math.sqrt(missing * missing + 0.0004)) / 2 * (held :: number) / k.leg)
		p[1] += nearer.X
		p[2] += nearer.Y
		p[3] += nearer.Z
		trunk = Skeleton.trunk(k, p)
	end
	local function aim(at: Vector3): CFrame
		if from then
			at = at:Lerp(from, held :: number)
		end
		return SwingPose.frame(dir * AIM_ROOM + normal * (normal:Dot(origin - at) * ahead), edge)
	end
	local c = arm.first + 4
	local twist, x, y = p[c], p[c + 1], p[c + 2]
	Skeleton.place(arm, p, trunk, hand)
	Skeleton.point(arm, p, trunk, weight, aim)
	if path then
		for _ = 1, 2 do
			local beside = Skeleton.beside(arm, p, trunk) * (held :: number)
			p[c], p[c + 1], p[c + 2] = twist, x, y
			Skeleton.place(arm, p, trunk, hand - beside)
			Skeleton.point(arm, p, trunk, weight, aim)
		end
	end
end

-- A stab: the weapon lies on the line of aim and the hand travels along it.
local function stab(scene: Scene, p: Posture.Posture, action: Action, move: Weapons.Move, t: number, weight: number)
	local k = scene.k
	local arm = k.arms[if action.limb == "LeftArm" then 2 else 1]
	local dir, edge, along = SwingPose.thrust(move, action.pitch, action.startup, t, arm.side)
	local trunk = Skeleton.trunk(k, p)
	local origin = k.pelvis + k.torso + arm.shoulder
	if Weapons.get(action.weapon).strapped then
		-- a shield lies across the line: the body pushes it, and the arm goes where its clip has it, up and down with the aim
		local shoulder = trunk.torsoAt + trunk.torso * arm.shoulder
		local tilt = CFrame.Angles(math.asin(dir.Y), 0, 0)
		Skeleton.place(arm, p, trunk, shoulder + CFrame.identity:Lerp(tilt, weight) * (Skeleton.hand(arm, p, trunk) - shoulder))
		Skeleton.face(arm, p, trunk, dir, weight)
		return
	end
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
-- around: so does the weapon, level all the way, instead of whirling through straight below the hand. Neither a nor b may have
-- it upright or right behind the body, where the sides meet.
local function pass(scene: Scene, a: Posture.Posture, b: Posture.Posture, k: number, out: Posture.Posture, limbs: number?, around: boolean?)
	k = math.min(k, 1)
	local late = math.min(limbs or k, 1)
	local w, v = smooth(k), smooth(late)
	local held = if around then scene.k.arms[if scene.state.hand == "LeftArm" then 2 else 1] else nil
	local way: CFrame? = nil
	if held then
		local ax, ay, az = Skeleton.holding(held, a, Skeleton.trunk(scene.k, a)):ToEulerAnglesYXZ()
		local bx, by, bz = Skeleton.holding(held, b, Skeleton.trunk(scene.k, b)):ToEulerAnglesYXZ()
		way = CFrame.fromEulerAnglesYXZ(ax + (bx - ax) * v, ay + (by - ay) * v, az + wrapped(bz - az) * v)
	end
	for _, arm in scene.k.arms do
		local c = arm.first
		local ax, ay, az, bx, by, bz = a[c], a[c + 1], a[c + 2], b[c], b[c + 1], b[c + 2]
		local x, y, z = (ax + bx) / 2, (ay + by) / 2, (az + bz) / 2
		local short = 0.4 * (math.sqrt(ax * ax + ay * ay + az * az) + math.sqrt(bx * bx + by * by + bz * bz)) - math.sqrt(x * x + y * y + z * z)
		Posture.blend(a, b, v, out, c, c + 6)
		if short > 0 then
			out[c + 2] -= (short + math.max(0, z) * math.min(1, short / 0.1)) * 4 * v * (1 - v)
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
	Posture.blend(a, b, w, out, 39, 41)
	if held and way then
		Skeleton.point(held, out, Skeleton.trunk(scene.k, out), 1, function(): CFrame
			return way :: CFrame
		end)
	end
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
	return { k = scene.k, state = state, base = former, strain = whole, vel = scene.vel, pace = scene.pace, legs = legs, carried = scene.carried }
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

-- Bodies of a kind of their own: what a hand does that does not strike. It stays on the ground where it stands or walks, as far
-- as share says, however the trunk moves over it.
local carrying = Posture.new()
local function support(scene: Scene, p: Posture.Posture, name: string, share: number)
	if share <= 0 or scene.state.missing[name] then
		return
	end
	local k = scene.k
	local arm = k.arms[if name == "LeftArm" then 2 else 1]
	local under = Skeleton.trunk(k, scene.base)
	Posture.copy(p, carrying)
	Skeleton.plant(arm, carrying, Skeleton.trunk(k, p), Skeleton.hand(arm, scene.base, under), Skeleton.holding(arm, scene.base, under) * arm.unhold)
	Posture.blend(p, carrying, math.min(1, share), p, arm.first, arm.first + 6)
end

-- What a blow hits is decided by the way of the weapon through its active window, not by how the body looks meanwhile: that
-- way is kept apart from the clips. The postures of Clips/Strike are the body the fights were tuned with; it is posed here
-- once more as it always was, and the hand of the body one sees is brought to where its hand is.
local ENTER, LEAVE = 0.9, 0.5 -- shares of the active window before and after it in which the hand gets there and leaves again
local struck, stood = Posture.new(), Posture.new()
local suffered: { number } = table.create(12, 0)
-- Where the hand is at `s` stretches of the blow, and how far it has to be there.
local function strike(scene: Scene, action: Action, move: Weapons.Move, s: number, th: number): (Vector3?, number, Vector3?)
	local u = if s < 1 then (s - 1) * move.startup / move.active elseif s <= 2 then s - 1 else 1 + (s - 2) * move.recovery / move.active
	local held = smooth(1 + u / ENTER) * (1 - smooth((u - 1) / LEAVE))
	local clip = if held > 0 then Library.tuned(`{action.weapon}_{action.move}`, action.limb == "LeftArm") else nil
	if not clip then
		return nil, 0, nil
	end
	Clip.sample(clip, (u + ENTER) / (ENTER + 1 + LEAVE), struck)
	local k, state = scene.k, scene.state
	-- this one takes its step in any case: held back by a wall or an opponent it stands a little higher
	local vel = state.vel - scene.carried
	local pace = Gait.pace(k, vel, state.turn)
	Strain.of(state, pace, suffered)
	local legs = Gait.base(k, state, vel, pace, stood, true)
	Strain.add(suffered, stood)
	local own: Scene = { k = k, state = state, base = stood, strain = suffered, vel = vel, pace = pace, legs = legs, carried = scene.carried }
	ground(own, struck, if hopping(scene) then 1 else legs)
	follow(own, struck, action, move, th, 1)
	local arm, trunk = k.arms[if action.limb == "LeftArm" then 2 else 1], Skeleton.trunk(k, struck)
	local hand = Skeleton.hand(arm, struck, trunk)
	local path, line = hand + Skeleton.beside(arm, struck, trunk), clip.info.Line
	if line then
		-- straight down in one plane, this many studs beside the middle of the body: nothing is left to tilt
		path = Vector3.new(k.pelvis.X + line * arm.side, path.Y, path.Z)
		hand = Vector3.new(aimed(k, arm, math.sin(move.arc.roll) ^ 2).X, hand.Y, hand.Z)
	end
	return path, held, hand
end

-- A great weapon in the one hand that is left, in the middle of a blow (CombatState.clings): its weight pulls that shoulder down
-- and round and the knees give, more and more to the end of the blow. The way of the head stays what it is, see strike. It
-- begins with the wound that took the other arm, wherever in the blow that was.
local ALONE = 0.12 -- seconds until it has him
local function dragged(scene: Scene, action: Action, move: Weapons.Move, t: number, out: Posture.Posture)
	local f = scene.state.flinch
	local w = if f then smooth((scene.state.time - f.at) / ALONE) else 1
	w *= 0.6 + 0.4 * smooth((t - action.startup) / move.active)
	local arm = scene.k.arms[if action.limb == "LeftArm" then 2 else 1]
	out[2] -= 0.13 * w
	out[4] += 0.12 * arm.side * w
	out[5] -= 0.12 * w
	out[7] += 0.16 * arm.side * w
	out[8] -= 0.24 * w
	out[9] -= 0.26 * arm.side * w
	out[11] += 0.18 * w -- the eyes stay on the opponent
	out[arm.first + 1] -= 0.10 * w
end

local function attack(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	local w = Weapons.get(action.weapon)
	local move = w.moves[action.move :: string]
	local kicking = action.limb == "LeftLeg" or action.limb == "RightLeg"
	local leap = kicking and hopping(scene)
	local jump = `{action.weapon}_{action.move}Leap` -- on one leg a kick is a jump, and each may have its own
	local clip = Library.get(if not leap then `{action.weapon}_{action.move}` elseif Library.own(jump) then jump else "Kick_Leap", (action.limb == "LeftArm" and not w.strapped) or action.limb == "LeftLeg")
	local at = math.min(t, action.stopAt or math.huge)
	local s = if at < action.startup then at / action.startup
		elseif at < action.startup + move.active then 1 + (at - action.startup) / move.active
		else 2 + (at - action.startup - move.active) / move.recovery
	local stopped = if action.stopAt then t - action.stopAt else -1
	local now = s
	if stopped > 0 and s > 1 and s <= 2 and not kicking then
		-- the weapon bounces off, and arms, chest and hips go back the way they came; the feet stand
		local thrown = rebound(w, move, s - 1, stopped)
		Clip.sample(clip, s, out)
		Clip.sample(clip, s - thrown, out, 1, 26)
		now -= thrown
		if w.hands > 0 then
			out[37] = 1 -- a fist follows the arc only as far as its clip says
		end
		at -= thrown * move.active
	else
		Clip.sample(clip, s, out)
	end
	if move.rush then
		Posture.blend(out, scene.base, 0.75 * scene.legs, out, 1, 9) -- its back works as in any other run
	end
	if kicking then
		Strain.add(scene.strain, out)
		-- the arms keep what they hold
		if scene.state.weapon then
			keep(scene, out, 0.75)
		end
	else
		if w.hands == 2 and scene.state.missing[if action.limb == "LeftArm" then "RightArm" else "LeftArm"] then
			dragged(scene, action, move, t, out)
		end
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
	-- of a body that stands on its hands this is the other hand's hold on the ground, not on the weapon
	local down = if scene.k.kind then out[38] else 0
	out[38] -= down
	local weight = out[37]
	local near = not kicking and not move.thrust and now > 1 - ENTER * move.active / move.startup and now < 2 + LEAVE * move.active / move.recovery
	if weight > 0 or near then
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
			local path, held, from = nil :: Vector3?, 0, nil :: Vector3?
			if near then
				path, held, from = strike(scene, action, move, now, th)
				held *= 1 - smooth(stopped / 0.1)
			end
			follow(scene, out, action, move, th, weight, path, held, from)
		end
	end
	local into = (if action.from then 0.75 else 0.55) * action.startup
	if t < into then
		pass(scene, origin(scene, action, t, depth), out, t / into, out)
	end
	if action.stopAt or kicking then
		local from = action.stopAt or action.startup + move.active
		local back = from + 0.35 * (action.duration - from)
		if t > back then
			pass(scene, out, scene.base, (t - back) / (action.duration - back), out)
		end
	elseif s > 2 then
		-- the clip ends in the stance itself: only what the body does otherwise by then is added, so that hips, shoulders and
		-- hand come back in the order and at the pace of the clip
		local rest = scratch(depth + 8)
		Clip.sample(clip, 3, rest)
		ground(scene, rest, if hopping(scene) then 1 else scene.legs)
		local share = smooth(s - 2)
		for c = 1, 38 do
			out[c] += (scene.base[c] - rest[c]) * share
		end
	end
	local dazed, since = Daze.of(action, move, t)
	if since > 0 then
		Daze.biped(out, dazed, since)
	end
	if scene.k.kind and not kicking then
		support(scene, out, if action.limb == "LeftArm" then "RightArm" else "LeftArm", down)
		if move.rush then -- it runs on both fists, and stands on them when a wall has stopped it
			support(scene, out, action.limb, down)
		end
		out[38] = down
	end
end

local function direction(yaw: number, pitch: number): Vector3
	return Vector3.new(math.cos(pitch) * math.sin(yaw), math.sin(pitch), -math.cos(pitch) * math.cos(yaw))
end

-- How a body stands behind a guard, read off where its hand is: the trunk turns towards it, the knees give under a high
-- one and follow a low one down. In radians to the hand's own side and leg lengths.
local function braced(handYaw: number, handPitch: number): (number, number)
	local ahead = handYaw + 0.25
	local turn = if ahead < 0 then 1.2 * math.tanh(1.3 * ahead) else 0.7 * math.tanh(2.23 * ahead)
	local low, high = math.max(0, -handPitch - 0.2), math.max(0, handPitch - 0.3)
	return turn, 0.05 + 0.20 * math.min(low, 0.7) + 0.07 * math.min(high, 1)
end

-- A blow turned away (a flinch below 0) throws the weapon at whoever struck it: how far now, against the way of the blow.
local function flick(scene: Scene): Vector3
	local f = scene.state.flinch
	if not f or f.power >= 0 then
		return Vector3.zero
	end
	return Vector3.new(math.sin(f.yaw), 0, -math.cos(f.yaw)) * -f.power * Strain.pulse(scene.state.time - f.at, 0.06)
end

local function guard(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	local k = scene.k
	local thrown = flick(scene)
	local shoved = thrown * 0.2 * k.leg
	local w = Weapons.get(action.weapon)
	local g = w.guard :: Weapons.Guard
	local strapped = w.strapped ~= nil -- a shield: it goes with the forearm, and the other hand has a weapon of its own
	local clip = Library.get(`{action.weapon}_Guard`, action.limb == "LeftArm" and not strapped)
	Clip.sample(clip, scene.state.time / clip.length, out)
	local arm, other = k.arms[if action.limb == "LeftArm" then 2 else 1], k.arms[if action.limb == "LeftArm" then 1 else 2]
	local side = arm.side
	local handYaw, handPitch, bladeYaw, bladePitch, bend = Weapons.guardPose(w, action.move or g.default, action.pitch, side)
	local far = math.sqrt(arm.a * arm.a + arm.b * arm.b + 2 * arm.a * arm.b * math.cos(bend))
	local legs = if hopping(scene) then 1 else scene.legs
	if strapped then
		ground(scene, out, legs)
		-- held out from the shoulder as the body has it
		local trunk = Skeleton.trunk(k, out)
		Skeleton.place(arm, out, trunk, trunk.torsoAt + trunk.torso * arm.shoulder + direction(handYaw, handPitch) * far + shoved)
		Skeleton.face(arm, out, trunk, direction(bladeYaw, bladePitch), 1)
	elseif w.hands == 2 then
		ground(scene, out, legs)
		local trunk = Skeleton.trunk(k, out)
		Skeleton.place(arm, out, trunk, k.pelvis + k.torso + arm.shoulder + direction(handYaw, handPitch) * far + shoved)
		Skeleton.point(arm, out, trunk, 1, function(): CFrame
			return SwingPose.frame(direction(bladeYaw, bladePitch), -Vector3.zAxis)
		end)
	else
		local turn, sink = braced(handYaw * side, handPitch)
		-- whatever way the clip is turned: it is written for a guard held straight ahead
		local more = -turn * side - (out[4] + out[7])
		out[2] -= sink
		out[4] += 0.4 * more
		out[7] += 0.6 * more
		out[5] += 0.10 * math.max(0, handPitch - 0.3) - 0.10 * math.max(0, -handPitch - 0.2)
		out[8] += 0.12 * math.max(0, handPitch - 0.3) - 0.18 * math.max(0, -handPitch - 0.2)
		out[9] -= 0.10 * turn * side
		local aside, ahead = out[1], out[3]
		ground(scene, out, legs)
		-- a step throws the hips about; behind a blade that stays where it is they do not go with it
		out[1], out[3] = aside + 0.3 * (out[1] - aside), ahead + 0.3 * (out[3] - ahead)
		-- The weapon is where the guard line puts it, seen from the shoulder of a body that stands like that, whatever else
		-- moves this one.
		local shoulder = k.pelvis - Vector3.new(0, sink * k.leg, 0) + CFrame.Angles(0, -turn * side, 0) * (k.torso + arm.shoulder)
		local trunk = Skeleton.trunk(k, out)
		local hand, dir = shoulder + direction(handYaw, handPitch) * far + shoved, (direction(bladeYaw, bladePitch) + 0.8 * thrown).Unit
		Skeleton.place(arm, out, trunk, hand)
		Skeleton.point(arm, out, trunk, 1, function(): CFrame
			return SwingPose.frame(dir, -Vector3.zAxis)
		end)
		local own = trunk.torsoAt + trunk.torso * other.shoulder
		if w.offhand and out[38] > 0 then
			-- it lets go of a handle that the turned shoulder would have to strain for
			local need = (hand - dir * w.offhand - own).Magnitude / other.length
			out[38] *= 1 - smooth((need - 0.88) / 0.12)
		elseif not w.offhand and not w.dual then
			-- the shoulder that is turned away takes its arm out of the blade's reach, bent in front of the ribs
			local c, away = other.first, smooth(-turn / 0.8)
			out[c] += (-0.30 - out[c]) * away
			out[c + 1] += (-0.42 - out[c + 1]) * away
			out[c + 2] += (-0.34 - out[c + 2]) * away
		end
	end
	local trailing = not strapped and Library.get(`{action.weapon}_Idle`).info.Trails ~= nil -- its stance has it low behind the body
	local released = action.releasedAt
	local up = math.min(t, released or math.huge) / g.raise
	if up < 1 then
		pass(scene, origin(scene, action, t, depth), out, up, out, nil, trailing and not action.from)
	end
	if released and t > released then
		pass(scene, out, scene.base, (t - released) / g.lower, out, nil, trailing)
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
	Dragged = "React_Dragged", Draw = "React_Draw", Refused = "React_Refused", ShieldOpen = "React_ShieldOpen", Landing = "React_Land",
}

-- Knocked off its feet: turned over in the direction it is pushed until it lies on whatever is lowest, and up again. A push
-- from the side turns the body on the way down, so that it lands on its back or its face, and it turns back while it gets
-- up. The seconds are those of the React_Down clips; who stays down longer lies there between LIE and RISE.
local DOWN, FALL, SETTLED, LIE, RISE, UP = 1.3, 0.28, 0.5, 0.62, 0.78, 1.04
-- A body in the air tips over the way it was going or was pushed, slower and slower: how far in the end, radians, and how fast.
local TIPS: { [string]: { most: number, rate: number } } = { Falling = { most = 1.45, rate = 1.7 }, Thrown = { most = 1.3, rate = 4 } }
local function tipped(action: Action, t: number): number
	local tips = TIPS[action.move or ""]
	return if tips then tips.most * (1 - math.exp(-tips.rate * t)) else 0
end
local tucked = Posture.new()
-- Where v goes when the direction a is turned to b the shortest way.
local function between(a: Vector3, b: Vector3, v: Vector3): Vector3
	local axis = a:Cross(b)
	local sin = axis.Magnitude
	return if sin < 1e-6 then v else CFrame.fromAxisAngle(axis / sin, math.atan2(sin, a:Dot(b))) * v
end
local function knockdown(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	local way = wrapped(action.yaw or 0)
	local fallen = if math.abs(way) < 1.75 then 0 else math.sign(way) * math.pi -- the way it falls as the turned body sees it
	local clip = Library.get(if fallen == 0 then "React_DownBack" else "React_DownFront", scene.state.hand == "LeftArm")
	local u = if action.duration < DOWN then t * DOWN / action.duration else math.max(math.min(t, LIE), DOWN - (action.duration - t))
	Clip.sample(clip, u / DOWN, out)
	out[38] = 0
	local over = if u < FALL then (math.max(0, u - 0.02) / (FALL - 0.02)) ^ 1.5 else 1 - smooth((u - RISE) / (UP - RISE))
	if u < FALL and action.from then -- it came down out of the air like that already
		local already = tipped(action.from, action.fromT or 0) / QUARTER
		over = already + (1 - already) * over
	end
	over *= QUARTER
	out[39], out[40] = math.cos(way) * over, math.sin(way) * over
	out[41] = (fallen - way) * smooth(u / 0.24) * (1 - smooth((u - RISE) / 0.4))
	local arm = scene.k.arms[if scene.state.hand == "LeftArm" then 2 else 1]
	-- The weapon lies flat on the ground beside it, away from the head, and swings round to where it is held then while the
	-- body gets up. Blended by the angles of the wrist it would pass straight below the hand, where there is no room for it.
	local flat, lies = CFrame.identity, CFrame.identity
	if scene.state.weapon then
		local up = Vector3.new(math.sin(fallen), 0, -math.cos(fallen))
		local want = Vector3.new(0.7 * arm.side, 0.5, -0.4)
		local dir = (want - up * (want:Dot(up) - 0.06)).Unit
		flat = SwingPose.frame(dir, dir:Cross(up))
		-- on that side of the blade which is up when it is carried, so that it need not turn over on the way
		local stance = Library.get(`{scene.state.weapon}_Idle`, scene.state.hand == "LeftArm")
		Clip.sample(stance, 0, tucked)
		local carried = Skeleton.holding(arm, tucked, Skeleton.trunk(scene.k, tucked))
		tucked[39], tucked[40], tucked[41] = math.cos(way) * QUARTER, math.sin(way) * QUARTER, fallen - way
		lies = Skeleton.turned(tucked) * flat
		if between(lies.LookVector, carried.LookVector, lies.RightVector):Dot(carried.RightVector) < 0 then
			flat *= CFrame.Angles(0, 0, math.pi)
			lies *= CFrame.Angles(0, 0, math.pi)
		end
		if u < SETTLED then
			local lying = scratch(depth + 8)
			Clip.sample(clip, LIE / DOWN, lying)
			Skeleton.point(arm, lying, Skeleton.trunk(scene.k, lying), 1, function(): CFrame
				return flat
			end)
			local c = arm.first + 4
			lying[c] = tucked[c] + wrapped(lying[c] - tucked[c]) -- the shorter way round
			Posture.blend(scene.base, lying, smooth(u / 0.2), out, c, c + 2)
		end
	end
	if t < 0.16 then
		pass(scene, origin(scene, action, t, depth), out, t / 0.09, out, t / 0.16)
	end
	if u > UP - 0.08 then
		pass(scene, out, scene.base, (u - UP + 0.08) / (DOWN - UP + 0.08), out)
	end
	if scene.state.weapon and u > FALL then
		local held = flat
		if u > RISE then
			local ready = Skeleton.holding(arm, scene.base, Skeleton.trunk(scene.k, scene.base))
			held = Skeleton.turned(out):Inverse() * lies:Lerp(ready, smooth((u - RISE) / 0.32))
		end
		Skeleton.point(arm, out, Skeleton.trunk(scene.k, out), smooth((u - FALL) / (SETTLED - FALL)), function(): CFrame
			return held
		end)
	end
end

-- What a body does that was lifted by somebody comes before what it does in the air once it is let go of.
local function let(scene: Scene, action: Action, t: number, depth: number): Posture.Posture
	local before = scratch(depth + 8)
	Posture.copy(origin(scene, action, t, depth), before)
	Aloft.dangle(scene.k, scene.state, before, 1)
	return before
end

-- No ground under it any more ("Falling": the abyss or the ground ends it, its duration says nothing), or thrown: it tips over
-- and never gets quite round.
local function falling(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	local k, state = scene.k, scene.state
	local clip = Library.get("React_Fall", state.hand == "LeftArm")
	Clip.sample(clip, t / clip.length, out)
	if k.kind then
		for c = 1, 12 do out[c] += scene.base[c] end -- its trunk has another shape
		Posture.blend(out, scene.base, 0.5, out, 27, 36) -- and its legs are short
	end
	if state.weapon then
		-- the hand that has something does not let go of it, and swings it less; the other lets go
		local arm = k.arms[if state.hand == "LeftArm" then 2 else 1]
		Posture.blend(out, scene.base, 0.25, out, arm.first, arm.first + 3)
		Posture.blend(out, scene.base, 1, out, arm.first + 4, arm.first + 6)
	end
	local way = action.yaw or math.pi
	local over = tipped(action, t)
	out[39], out[40], out[41] = math.cos(way) * over, math.sin(way) * over, 0
	local into = if k.kind then 0.4 else 0.2
	if t < into then
		pass(scene, if action.move == "Thrown" then let(scene, action, t, depth) else origin(scene, action, t, depth), out, t / into, out)
	end
end

-- Let go of in the air, and falls on its feet: the arms fly up and come down for balance, the legs stretch for the ground.
local function dropped(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	local state = scene.state
	local clip = Library.get("React_Fall", state.hand == "LeftArm")
	Clip.sample(clip, state.time / clip.length, out)
	local share = 0.7 * (1 - smooth((t / action.duration - 0.45) / 0.55))
	Posture.blend(scene.base, out, 0.3 * share, out, 1, 12)
	for _, arm in scene.k.arms do
		local own = if arm.name == state.hand or scene.base[38] > 0.5 then 0.25 * share else share
		Posture.blend(scene.base, out, own, out, arm.first, arm.first + 6)
	end
	Posture.blend(scene.base, out, 0.5 * share, out, 27, 36)
	out[37], out[38] = scene.base[37], scene.base[38]
	if t < 0.15 then
		pass(scene, let(scene, action, t, depth), out, t / 0.15, out)
	end
end

local function stagger(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	local missing, state = scene.state.missing, scene.state
	local why = action.move
	if why == "Falling" or why == "Thrown" then
		falling(scene, action, t, out, depth)
		return
	elseif why == "Dropped" then
		dropped(scene, action, t, out, depth)
		return
	end
	if why == "Feint" then
		pass(scene, origin(scene, action, t, depth), scene.base, math.min(1, t / action.duration), out)
		return
	end
	if why == "Knockdown" then
		knockdown(scene, action, t, out, depth)
		return
	end
	if not why and not action.yaw and action.from and action.from.stopAt then
		why = "Parried" -- a blow that the defender stopped, not one that arrived
	end
	if not why and action.from and action.from.kind == "Guard" and Weapons.get(action.from.weapon).strapped and not missing[action.from.limb] then
		why = "ShieldOpen" -- nothing but a blow that no shield holds goes through it
	end
	if (why == "LimbLost" or why == "WeaponLost") and missing[action.limb] then
		why = if action.limb == "LeftLeg" or action.limb == "RightLeg" then "LegLost" else "ArmLost"
	elseif why == "LimbLost" then
		why = if hopping(scene) then "LegLost" else "ArmLost"
	end
	local from = action.from
	if why == "WeaponLost" and not missing[action.limb] and from and from.kind == "Attack" and Weapons.get(from.weapon).hands == 2 then
		why = "Dragged" -- one hand could not hold it any longer, and it takes him along as it falls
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
		-- Written for a kick, 0.4 to 0.6 s: a cut that only shakes it goes through it less, and a hammer more.
		local still = scratch(depth + 8)
		directed("React_", action.yaw or 0, 0, still)
		Posture.blend(still, out, math.clamp(0.55 + 0.8 * action.duration, 0.7, 1.25), out, 1, 26)
	end
	if scene.k.kind then
		-- it takes a blow on all fours: the trunk goes with it as a man's does, only less, feet and fists stand
		local first = scratch(depth + 8)
		Posture.copy(out, first)
		if name then
			Clip.sample(Library.get(name, state.hand == "LeftArm"), 0, first)
		else
			directed("React_", action.yaw or 0, 0, first)
		end
		for c = 1, Posture.COUNT do
			out[c] = scene.base[c] + (if c <= 12 then 0.7 * (out[c] - first[c]) else 0)
		end
		for _, arm in scene.k.arms do
			support(scene, out, arm.name, 1)
		end
	else
		ground(scene, out, if hopping(scene) and why ~= "LegLost" then 1 else scene.legs)
	end
	-- a hand that still holds something keeps holding it
	if state.weapon and why ~= "Parried" and why ~= "Draw" and not (why == "ShieldOpen" and state.weapon == "Spear") then
		keep(scene, out, if why == "Landing" then 0.15 else 0.6) -- deep down there is no room for it under the hand
	end
	-- the blow moves the trunk at once, arms and feet are pulled along
	local slow = why == "Draw" and (Weapons.get(state.weapon or action.weapon).heft or 0) > 0.9 -- nobody whips out a great weapon
	local into = math.min(if why == "LegLost" or slow then 0.13 elseif name then 0.09 else 0.065, 0.3 * action.duration)
	if not name and from and from.kind == "Attack" then
		-- after its own blow the body is turned far away: thrown back as fast as a standing one, the weapon would whip around
		local w = Weapons.get(from.weapon)
		local heavy = (w.heft or 0) > 0.9 -- and a great weapon that already falls does not turn round at once
		if (action.fromT or 0) > from.startup + (if heavy then 0 else w.moves[from.move :: string].active) then
			into *= 1.5
		end
	elseif not name and from and from.move == "Knockdown" then
		into *= 2 -- half on the ground still: no blow brings it upright at once
	elseif not name then
		into *= 1 + 0.4 * scene.base[38] -- both hands on it: it goes with the shoulders, and its point is far away
	end
	if t < 3 * into then
		pass(scene, origin(scene, action, t, depth), out, t / into, out, t / (3 * into))
	end
	local back = if why == "ShieldOpen" then 0.82 else 0.6
	if s > back then
		pass(scene, out, scene.base, (s - back) / (1 - back), out)
	end
end

local LANDED = 0.78 -- share of a roll after which the body is on its feet again
-- Once over the shoulder, whichever way it goes: half turned towards it, or half away from it when that is behind, so that
-- the eyes come back to the opponent. The frame is carried by Locomotion; the feet stay where they come down.
local function roll(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	local s = t / action.duration
	local clip = Library.get("Move_Roll", scene.state.hand == "LeftArm")
	Clip.sample(clip, s, out)
	local way = action.yaw or 0
	local ahead = wrapped(math.pi - way) -- 0 forwards, + to the left
	local behind = math.abs(ahead) > 1.9
	-- Tucking in bends the trunk forwards by itself: that is the first part of the way over forwards, and backwards the
	-- turn has to make up for it.
	local front = (1 + math.cos(ahead)) / 2
	local from = 0.12 * front
	local u = math.clamp((s - from) / (LANDED - from), 0, 1)
	u += (smooth(u) - u) * (0.35 + 0.38 * front)
	-- more than half over is the same as less than half before
	local over = wrapped(TAU * u)
	out[39], out[40] = math.cos(way) * over, math.sin(way) * over
	local shoulder = 0.7 * (if behind then wrapped(ahead - math.pi) else ahead)
	out[41] = shoulder * smooth(s / 0.2) * (1 - smooth((s - 0.6) / 0.35))
	out[38] = scene.base[38] * smooth((s - 0.5) / 0.5) -- one hand is enough while it is a ball; the other arm tucks in
	if scene.state.weapon then
		-- along the line about which the body turns over: there the ground never comes near it. Of its two ends the one
		-- towards the opponent, or for a heavy one that trails behind the one away from them, or else to the side of the hand.
		local k = scene.k
		local arm = k.arms[if scene.state.hand == "LeftArm" then 2 else 1]
		local axis = Vector3.new(math.cos(way), 0, math.sin(way))
		local heavy = (Weapons.get(scene.state.weapon).heft or 0) > 0.9
		if axis:Dot(Vector3.new(0.6 * arm.side, 0, if heavy then 1 else -1)) < 0 then
			axis = -axis
		end
		axis = CFrame.Angles(0, -shoulder, 0) * axis
		-- the wrist is the one of the tucked body all the way: solved again for every moment it could turn the other way round
		local ball = scratch(depth + 8)
		Clip.sample(clip, 0.4, ball)
		Skeleton.point(arm, ball, Skeleton.trunk(k, ball), 1, function(): CFrame
			return SwingPose.frame(axis, Vector3.new(0, -1, 0))
		end)
		Posture.blend(ball, scene.base, smooth((s - 0.6) / 0.35), out, arm.first + 4, arm.first + 6)
	end
	local covered = Locomotion.roll(t)
	local left = (Locomotion.ROLL.distance - covered) / scene.k.leg * smooth((s - 0.6) / 0.18)
	for _, leg in scene.k.legs do
		out[leg.first] -= math.sin(way) * left * leg.side
		out[leg.first + 2] += math.cos(way) * left
	end
	if s < 0.34 then
		local before = origin(scene, action, t, depth)
		local legs = scratch(depth + 8)
		Posture.blend(before, out, smooth(s / 0.24), legs, 27, 36) -- it dives off them: no step
		pass(scene, before, out, s / 0.24, out, s / 0.34)
		table.move(legs, 27, 36, 27, out)
		-- chin on the chest before anything else, or the body would come down on the head
		local chin = scratch(depth + 8)
		Clip.sample(clip, 0.4, chin, 10, 12)
		Clip.sample(clip, s, tucked, 10, 12)
		Posture.blend(tucked, chin, 1 - smooth((s - 0.2) / 0.14), chin, 10, 12)
		Posture.blend(before, chin, smooth(s / 0.13), out, 10, 12)
	elseif s > LANDED then
		pass(scene, out, scene.base, (s - LANDED) / (1 - LANDED), out)
	end
	-- to the side it falls on, the head is held up
	local up = 0.8 * math.sin(way) * smooth(s / 0.15) * (1 - smooth((s - 0.3) / 0.25))
	out[9] -= 0.25 * up
	out[12] -= up
end

local function death(scene: Scene, action: Action, t: number, out: Posture.Posture, depth: number)
	local s = if action.duration > 0 then math.min(1, t / action.duration) else 1
	local own = scene.k.kind and Library.own(`{scene.k.kind}_Death`)
	if own then
		Clip.sample(Library.get(`{scene.k.kind}_Death`, math.abs(action.yaw or 0) ~= action.yaw), s, out)
	else
		directed("Death_", action.yaw or 0, s, out)
	end
	if hopping(scene) then
		Posture.blend(out, scene.base, 0.5 * (1 - s), out, 27, 36)
	end
	Strain.add(scene.strain, out)
	if own then
		for _, arm in scene.k.arms do
			support(scene, out, arm.name, out[38])
		end
	end
	local into = 0.1
	if t < 2 * into then
		pass(scene, origin(scene, action, t, depth), out, t / into, out, t / (2 * into))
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
	local rise = math.min(math.abs(studs) / (full - from) / accel, stop - from) -- seconds until it is up to speed
	return math.sign(studs) * (ramp(accel, t - from) - ramp(accel, t - from - rise) - ramp(accel, t - stop) + ramp(accel, t - stop - rise))
		* (1 - smooth((t - stop - rise) / 0.22))
end

-- The same for a roll, by 1/120 s: its speed as `vel` shows it.
local TICK = 1 / 120
local rolling: { number } = {}
do
	local shown = 0
	for i = 0, math.ceil(Locomotion.ROLL.time / TICK) do
		rolling[i + 1] = shown
		local _, speed = Locomotion.roll((i + 0.5) * TICK)
		shown += (speed - shown) * (1 - math.exp(-SMOOTHING * TICK))
	end
end

-- A blow that carries the body with it all through its active window, as `vel` shows it.
local function dash(action: Action, t: number, ended: number): number
	local move = Weapons.get(action.weapon).moves[action.move :: string]
	local _, speed = Locomotion.carried(action, action.startup + 0.5 * move.active)
	if speed == 0 or t <= action.startup then
		return 0
	end
	local over = math.min(action.startup + move.active, action.stopAt or math.huge, ended)
	return speed * (1 - math.exp(-SMOOTHING * math.max(0, math.min(t, over) - action.startup))) * math.exp(-SMOOTHING * math.max(0, t - over))
end

local function carried(action: Action, t: number, ended: number): Vector3
	if action.kind == "Attack" then
		return Vector3.new(0, 0, -dash(action, t, ended))
	elseif action.kind ~= "Roll" then
		return Vector3.zero
	end
	local total = Locomotion.ROLL.time
	local x = math.clamp(math.min(t, ended), 0, total) / TICK
	local i = math.min(math.floor(x), #rolling - 2)
	local speed = rolling[i + 1] + (rolling[i + 2] - rolling[i + 1]) * (x - i)
	-- what is left of it when the feet are down is walked off
	speed *= 1 - smooth((math.min(t, ended) - 0.6 * total) / (0.4 * total))
	if t > ended then
		speed *= math.exp(-SMOOTHING * (t - ended)) * (1 - smooth((t - ended) / 0.22))
	end
	local way = action.yaw or 0
	return Vector3.new(-math.sin(way), 0, math.cos(way)) * speed
end

-- The part of Pose.State.vel that is not walked but part of the action itself or of the one before it.
function Moves.carried(action: Action, accel: number, t: number): Vector3
	local before = action.from
	local fromT = action.fromT or 0
	local forward = lunge(action, accel, t, math.huge)
	local v = carried(action, t, math.huge)
	if before then
		forward += lunge(before, accel, fromT + t, fromT)
		v += carried(before, fromT + t, fromT)
	end
	return v - Vector3.new(0, 0, forward)
end

-- The posture of an action at its time t.
function Moves.pose(scene: Scene, action: Action, t: number, out: Posture.Posture)
	posture(scene, action, t, out, 1)
end

return Moves
