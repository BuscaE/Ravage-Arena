--!strict
--!optimize 2
-- What a body looks like at one instant, as a pure function of a small State. The server's hit tests, the rewinding of
-- targets for lag compensation and the client's rendering all go through solve(), so they cannot disagree.

local VoxelGrid = require(script.Parent.VoxelGrid)
local Rig = require(script.Parent.Rig)

-- One thing a fighter is doing. Never mutated: a change (stopped, released) is a clone with the same id.
export type Action = {
	id: number,
	-- Roll: over the shoulder along `yaw`.
	kind: "Attack" | "Guard" | "Stagger" | "Roll" | "Death",
	weapon: string, move: string?, limb: string, -- Stagger: move names the cause (LimbLost, Knockdown, Parried, ...)
	pitch: number, -- aim, radians, positive = up
	startup: number, -- effective windup; shorter when chained
	duration: number, -- seconds until the action is over; math.huge for a guard that is still up
	stopAt: number?, -- action time at which a clash, wall or parry stopped it
	releasedAt: number?, -- Guard: action time at which it was lowered
	from: Action?, fromT: number?, -- the action whose pose this one blends out of, and its frozen time
	-- Stagger, Death: where the blow pushes, seen from the body (0 = backwards, positive = to the left). Roll: where it goes.
	yaw: number?,
}
-- The last blow that cut or struck the body. It moves the pose for a moment and changes nothing else.
export type Flinch = {
	at: number, -- State.time when it landed
	yaw: number, -- as in Action
	power: number, -- 0..1, a light cut to a heavy blow
}
-- Somebody has taken hold of the body and carries it; what it does with its arms is still its own affair. by: id of that
-- fighter, limb: the one of theirs that holds; at: State.time when it closed.
export type Held = { by: number, limb: string, at: number }
-- Every numeric field interpolates linearly, so a pose exists for every instant of a step.
export type State = {
	frame: CFrame, -- ground under the body, and its facing (-Z)
	time: number, phase: number, -- idle clock, gait phase (radians)
	walk: number, -- 0 idle .. 1 full stride
	vel: Vector3, turn: number, -- smoothed: studs/s as the body sees it (X right, -Z forward), rad/s (positive = to the left)
	-- Height of the feet above the ground, studs, and its rate. Below 0 the feet are on the ground and the body has sunk
	-- by that much to jump or to land.
	air: number, rise: number,
	landed: number, -- seconds since the feet last came down; large when they never left the ground
	-- Seconds it has stood still with nobody to fight in sight, see Pose.rested; nil = 0. Only what draws bodies counts them:
	-- on the server everybody is ready to fight.
	rested: number?,
	flinch: Flinch?,
	action: Action?, actionT: number, -- seconds since the action started
	held: Held?, -- its feet are off the ground then, `air` studs above it, and do not walk
	weapon: string?, hand: string?, -- held weapon and the limb that holds it
	grown: number?, -- 0 or nil: the weapon has its own size .. 1: that of its Grow ultimate (Weapons.scale)
	missing: { [string]: boolean }, -- limbs that no longer work; replaced, never mutated
	supports: { Rig.Support }, -- what may touch the ground; replaced, never mutated
}
-- A two-bone limb. Points are rest space, in cells at resolution 1.
export type Limb = {
	kind: "Arm" | "Leg" | "Jaw",
	upper: number, lower: number, -- bones
	tail: number?, -- hand or foot, when it is a bone of its own; it then carries what the limb holds
	root: Vector3, mid: Vector3, tip: Vector3, -- shoulder or hip, elbow or knee, grip point
	side: number, -- +1 right, -1 left, 0 in the middle: arcs are mirrored
}
export type Kit = {
	name: string,
	-- A kit made from a Blender asset has its own voxel size and ignores baseVoxelSize.
	build: (resolution: number, baseVoxelSize: number, durability: number) -> (VoxelGrid.VoxelGrid, Rig.Rig),
	unit: number?, -- studs per unit of the points in `limbs`; nil = baseVoxelSize
	-- Also: height of the body above the ground, studs (a hop), and how each limb holds something, as a rotation in the
	-- rest space of its lower bone.
	animate: (State) -> (Rig.Poses, number?, { [string]: CFrame }?),
	grip: ((State, limb: string, baseVoxelSize: number) -> CFrame)?, -- in the rest space of limb.lower
	limbs: { [string]: Limb }?,
	body: any?, -- Integrity.Plan
	STRIDE: number, -- studs per gait cycle
	fall: number?, -- seconds of the pose of action "Death"; nil: the dead are left to physics at once
	-- For eye and ear only: where in the gait cycle (0..1) each limb comes down on the ground, and the second of an action in
	-- which the body's whole weight does.
	beats: ((State) -> { [string]: number })?, crash: ((Action) -> number?)?,
	-- Optional, replaces STRIDE: radians the gait advances while the body moves by `move` (body frame, studs) and turns.
	gait: ((state: State, move: Vector3, turn: number, dt: number) -> number)?,
	CORE_REGION: number,
	shift: number?, -- studs by which `animate` moves bones besides turning them, in all
	-- Of a kit made from an anatomy: its name, the studs around its middle that belong to it, the height of its eyes at rest
	-- (studs), how hard it is to push (1 = a human), and the weapons that are part of the body.
	anatomy: string?, radius: number?, weight: number?, eye: number?, natural: { string }?,
	holds: boolean?, -- what it cannot live without holds the first light cut (Kit)
	clings: number?, -- how firmly its flesh holds a blade (BodyPlan.Anatomy); nil: a blade passes through
	firm: { [number]: number }?, -- by bone, how many times as firmly (BodyPlan.Anatomy); nil: 1
	dense: { [number]: number }?, -- by bone, how much harder than a man it is to crush (BodyPlan.Anatomy); nil: 1
	steady: number?, -- cubic studs of wound that break a blow it is winding up or swinging; nil: CombatState.STEADY
	skin: string?, dress: any?, -- in a skin: its name, and what clients hang on it (Dress.Dress)
}

local Pose = {}
Pose.SETTLED = 10 -- `landed` stops counting here
Pose.EASE, Pose.EASED = 1.5, 2.4 -- seconds of `rested`: from here on a body puts its weapon down; by then it has
local ROUSED = 0.15 -- seconds in which it is ready again
local SMOOTHING = 12 -- 1/s, of vel and turn

function Pose.rest(frame: CFrame, supports: { Rig.Support }): State
	return {
		frame = frame, time = 0, phase = 0, walk = 0, vel = Vector3.zero, turn = 0, air = 0, rise = 0, landed = Pose.SETTLED, flinch = nil,
		action = nil, actionT = 0, weapon = nil, hand = nil, missing = {}, supports = supports,
	}
end

-- From the ground point between the feet to the grid's minimum corner.
function Pose.center(sx: number, sz: number, voxelSize: number): CFrame
	return CFrame.new(-sx * voxelSize / 2, 0, -sz * voxelSize / 2)
end

-- State at fraction t between two consecutive states. Actions change only between steps, so when the two differ the
-- earlier one is still running: it is continued, never blended with an unrelated clock.
function Pose.mix(a: State, b: State, t: number): State
	if t >= 1 or a == b then
		return b
	end
	local function n(x: number, y: number) return x + (y - x) * t end
	local same = a.action == b.action or (a.action ~= nil and b.action ~= nil and a.action.id == b.action.id)
	local from = if same then b else a
	return {
		frame = a.frame:Lerp(b.frame, t), time = n(a.time, b.time), phase = n(a.phase, b.phase), walk = n(a.walk, b.walk),
		action = from.action, actionT = if same then n(a.actionT, b.actionT) else a.actionT + (b.time - a.time) * t,
		held = a.held, weapon = from.weapon, hand = from.hand, missing = from.missing, supports = from.supports,
		vel = a.vel:Lerp(b.vel, t), turn = n(a.turn, b.turn), air = n(a.air, b.air), rise = n(a.rise, b.rise),
		landed = if b.landed >= a.landed then n(a.landed, b.landed) else b.landed, flinch = if same then b.flinch else a.flinch,
		grown = if a.grown or b.grown then n(a.grown or 0, b.grown or 0) else nil,
	}
end

-- State after dt seconds of moving to a new ground frame. The gait follows the distance really covered, so feet do not
-- skate whoever moves the body. air: see State.
function Pose.advance(state: State, kit: Kit, frame: CFrame, dt: number, air: number?): State
	if dt <= 0 then
		return state -- no time, no speed: the engine sometimes delivers such a frame, and a NaN would stay for good
	end
	local move = state.frame:PointToObjectSpace(frame.Position) * Vector3.new(1, 0, 1)
	local look = state.frame:VectorToObjectSpace(frame.LookVector)
	local turned = math.atan2(-look.X, -look.Z)
	local turn = math.abs(turned)
	local distance = move.Magnitude
	local travel = if move.Z > 0.5 * distance then -distance else distance -- backwards when mostly backwards
	local goal = if state.held then 0 else math.clamp(math.max(distance / dt / 6, turn / dt / 5), 0, 1)
	local new = table.clone(state)
	new.frame = frame
	new.time += dt
	new.phase += if state.held then 0 elseif kit.gait then kit.gait(state, move, turned, dt) else 2 * math.pi * (travel + 0.6 * turn) / kit.STRIDE
	new.walk += math.clamp(goal - state.walk, -6 * dt, 6 * dt)
	new.actionT += dt
	local k = 1 - math.exp(-SMOOTHING * dt)
	new.vel = state.vel:Lerp(move / dt, k)
	new.turn += (turned / dt - state.turn) * k
	new.air = air or 0
	new.rise = (new.air - state.air) / dt
	new.landed = if new.air > 0 then 0 else math.min(state.landed + dt, Pose.SETTLED)
	return new
end

-- What `rested` is dt seconds later. calm: it stands still, does nothing, and nobody it has to fear is in sight. Otherwise it
-- does not begin anew at once: the body has to take the weapon up again, well before any blow it begins is dangerous.
function Pose.rested(state: State, dt: number, calm: boolean): number
	local rested = state.rested or 0
	if calm then
		return math.min(rested + dt, Pose.SETTLED)
	end
	return math.max(0, math.min(rested, Pose.EASED) - dt * (Pose.EASED - Pose.EASE) / ROUSED)
end

-- Ground contacts of a damaged body: each supporting bone stands on its lowest remaining voxels.
function Pose.supports(rig: Rig.Rig, bones: { VoxelGrid.BoneBounds }, voxelSize: number, usable: (bone: number) -> boolean): { Rig.Support }
	local bottom: { [number]: number } = {}
	for _, b in bones do
		bottom[b.bone] = b.y0 * voxelSize
	end
	local list = {}
	for _, p in rig.supports do
		local y = bottom[p.bone]
		if y and usable(p.bone) then
			table.insert(list, { bone = p.bone, point = Vector3.new(p.point.X, math.max(p.point.Y, y), p.point.Z) })
		end
	end
	return list
end

-- Structure corner and bone poses. The body is raised or lowered until its lowest support is on the ground.
-- Third result: the kit's grips, see Kit.animate.
function Pose.solve(kit: Kit, rig: Rig.Rig, center: CFrame, state: State): (CFrame, Rig.Poses, { [string]: CFrame }?)
	local locals, lift, grips = kit.animate(state)
	local poses = Rig.solve(rig, locals)
	local low = math.huge
	for _, p in state.supports do
		low = math.min(low, (poses[p.bone] * p.point).Y)
	end
	if low == math.huge then
		low = 0
	end
	return state.frame * center * CFrame.new(0, math.max(0, state.air) + (lift or 0) - low, 0), poses, grips
end

return Pose
