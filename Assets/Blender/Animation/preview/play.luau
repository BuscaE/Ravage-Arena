-- Plays a scene with the real modules (state machine, Pose.advance, Pose.solve) and prints poses for draw_strip.py.
-- Run through preview.py, which puts the request in front of this file as REQUEST.
local Core = game:GetService("ReplicatedStorage").VoxelCore
local Pose = require(Core.Pose)
local Kit = require(Core.Kit)
local Weapons = require(Core.Weapons)
local CombatState = require(Core.CombatState)
local Locomotion = require(Core.Locomotion)

local kit = Kit.get(REQUEST.kit)
local grid, rig = kit.build(1, 0.3, 1)
local center = Pose.center(grid.sx, grid.sz, grid.voxelSize)
local RATE = 240
local out = {}
local function numbers(...)
	local text = {}
	for _, v in { ... } do table.insert(text, string.format("%.4f", v)) end
	return table.concat(text, " ")
end

local state = Pose.rest(CFrame.identity, rig.supports)
state.weapon, state.hand = REQUEST.weapon, REQUEST.weapon and "RightArm" or nil
local caps = { alive = true, limbs = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = true }, weapon = state.weapon, hand = state.hand,
	natural = Weapons.natural(kit.natural, { Shield = REQUEST.kit == "Sentinel" }), charged = true }
local machine = CombatState.new()
local velocity, turn = Vector3.zero, 0
local lost = {}
local death
local rolling
local giant, since -- the move that makes the weapon grow, and when it did
local alone = false -- nobody to fight in sight
local pushed: Vector3?

local function lose(limb)
	caps.limbs[limb] = false
	lost[limb] = true
	state = table.clone(state)
	state.missing = table.clone(lost)
	local gone = {}
	for name in lost do
		local l = kit.limbs[name]
		gone[l.upper], gone[l.lower], gone[l.tail] = true, true, true
	end
	state.supports = Pose.supports(rig, grid:boneBounds(), grid.voxelSize, function(bone) return not gone[bone] end)
	if state.hand == limb or (state.weapon and Weapons.get(state.weapon).hands == 2 and limb:find("Arm")) then
		state.weapon, state.hand, caps.weapon, caps.hand = nil, nil, nil, nil
	end
end

local events = REQUEST.events
local aloft = nil
local function apply(e, now)
	local kind = e.kind
	if kind == "Attack" or kind == "Feint" or kind == "GuardUp" or kind == "GuardDown" then
		local ok, why = CombatState.request(machine, { kind = kind, move = e.move, pitch = e.pitch or 0 }, now, caps)
		if not ok then table.insert(out, `# {now}: {kind} {e.move} refused: {why}`) end
	elseif kind == "Clash" or kind == "Blocked" or kind == "Wall" or kind == "Parried" or kind == "Hit" or kind == "WeaponLost" then
		CombatState.interrupt(machine, { kind = kind, at = now - machine.since, duration = e.duration, reason = e.move }, now)
	elseif kind == "Lose" then
		lose(e.move)
	elseif kind == "Move" then
		velocity, turn = Vector3.new(e.x or 0, 0, -(e.z or 0)), e.turn or 0
	elseif kind == "Flinch" then
		state = table.clone(state)
		state.flinch = { at = state.time, yaw = e.yaw or 0, power = e.power or 0.5 }
	elseif kind == "Cling" then -- an arm is cut off, and the other one goes on with the blow
		local weapon, hand = state.weapon, state.hand
		lose(e.move)
		state.weapon, state.hand, caps.weapon, caps.hand = weapon, hand, weapon, hand
		caps.limbs[e.move] = true
		state.flinch = { at = state.time, yaw = 1, power = 0.8 }
	elseif kind == "LetGo" then
		CombatState.interrupt(machine, { kind = "WeaponLost", duration = e.duration }, now)
		state = table.clone(state)
		state.weapon, state.hand, caps.weapon, caps.hand = nil, nil, nil, nil
	elseif kind == "Held" then -- lifted by somebody, z studs high; "Release" opens the hand: move "Thrown" or "Dropped"
		aloft = { at = now, high = e.z or 5 }
	elseif kind == "Release" then
		CombatState.interrupt(machine, { kind = e.move, yaw = e.yaw or 0, duration = if e.move == "Dropped" then Locomotion.fall(state.air) else nil }, now)
		aloft = nil
	elseif kind == "Alone" then
		alone = true
	elseif kind == "Turn" then
		machine.action = table.clone(machine.action)
		machine.action.yaw = e.yaw
	elseif kind == "Shove" then
		pushed = Vector3.new(e.x or 0, 0, -(e.z or 0))
	elseif kind == "Disarm" then
		state = table.clone(state)
		state.weapon, state.hand, caps.weapon, caps.hand = nil, nil, nil, nil
	elseif kind == "Stagger" then
		CombatState.interrupt(machine, { kind = "Hit", duration = e.duration }, now)
		machine.action = table.clone(machine.action)
		machine.action.move, machine.action.yaw = e.move, e.yaw
	elseif kind == "Action" then
		death = { id = -1, kind = e.action, weapon = "", move = e.move, limb = "", pitch = 0, startup = 0, duration = e.duration or kit.fall or 0.7, yaw = e.yaw or 0,
			from = state.action, fromT = if state.action then state.actionT else nil }
		machine.action = death; machine.since = now
	elseif kind == "Roll" then
		machine.action = { id = -2, kind = "Roll", weapon = state.weapon or "", limb = state.hand or "", pitch = 0, startup = 0, duration = Locomotion.ROLL.time,
			yaw = e.yaw or math.pi, from = state.action, fromT = if state.action then state.actionT else nil }
		machine.since = now
		rolling = machine.action
	end
end

local params = Locomotion.params(REQUEST.kit)
local legs = Locomotion.new(0)
local nextEvent, nextShot = 1, 1
local dt = 1 / RATE
for i = 0, math.ceil(REQUEST.times[#REQUEST.times] * RATE) do
	local now = i / RATE
	while events[nextEvent] and events[nextEvent].at <= now + 1e-6 do
		apply(events[nextEvent], now)
		nextEvent += 1
	end
	if rolling and machine.action == rolling then
		if now - machine.since >= rolling.duration then machine.action = nil end
	elseif machine.action ~= death or not death then CombatState.update(machine, now, caps) end
	if i > 0 then
		if pushed then
			Locomotion.shove(legs, CFrame.Angles(0, legs.yaw, 0) * pushed)
			pushed = nil
		end
		local wish = velocity / params.walk
		local moved = Locomotion.step(legs, params, {
			wish = CFrame.Angles(0, legs.yaw, 0) * wish, face = legs.yaw + turn * dt,
			mode = if lost.LeftLeg or lost.RightLeg then "Hop" else "Normal", action = state.action, actionT = state.actionT + dt,
		}, dt)
		state = Pose.advance(state, kit, CFrame.new(state.frame.Position + moved) * CFrame.Angles(0, legs.yaw, 0), dt, legs.air)
		if aloft then
			local u = math.min(1, (now - aloft.at) / 0.18)
			state.air = aloft.high * u * u * (3 - 2 * u)
			state.held = { by = 0, limb = "RightArm", at = aloft.at }
		else
			state.held = nil
		end
		if alone then
			state.rested = Pose.rested(state, dt, not machine.action and state.walk <= 0.02 and state.air == 0)
		end
	end
	local a0 = machine.action
	local special = if a0 and a0.kind == "Attack" then Weapons.get(a0.weapon).moves[a0.move].ultimate else nil
	if special and special.kind == "Grow" and now - machine.since >= a0.startup and giant ~= special then giant, since = special, now end
	state.grown = if giant and Weapons.grown(giant, now - since) > 0 then Weapons.grown(giant, now - since) else nil
	state.action = machine.action
	state.actionT = if machine.action then now - machine.since else 0
	local corner, poses, grips = Pose.solve(kit, rig, center, state)
	local hand = state.hand or "RightArm"
	local function held(name: string): CFrame
		local l = kit.limbs[name]
		return corner * poses[l.tail] * CFrame.new(l.tip * kit.unit) * grips[name]
	end
	local grip = held(hand)
	-- one in each hand: the other blade, and the trail behind the one that strikes
	local off: CFrame? = nil
	if state.weapon and Weapons.get(state.weapon).dual then
		local other = if hand == "RightArm" then "LeftArm" else "RightArm"
		off = if state.missing and state.missing[other] then nil else held(other)
	end
	local reach = 1.5
	if state.weapon then
		for _, box in Weapons.get(state.weapon).boxes do reach = math.max(reach, box.size.Z / 2 - box.offset.Position.Z) end
	end
	local live = false
	local a = machine.action
	if a and a.kind == "Attack" then
		local t = now - machine.since
		live = t >= a.startup and t <= a.startup + Weapons.get(a.weapon).moves[a.move].active and not (a.stopAt and t > a.stopAt)
	end
	local tip = (if off and a and a.kind == "Attack" and a.limb ~= hand then off else grip) * Vector3.new(0, 0, -reach)
	table.insert(out, `T {numbers(now, tip.X, tip.Y, tip.Z)} {if live then 1 else 0} {if state.weapon then 1 else 0}`)
	if REQUEST.times[nextShot] and now + 1e-6 >= REQUEST.times[nextShot] then
		nextShot += 1
		local label = if a then `{a.move or a.kind}` else "-"
		table.insert(out, `S {numbers(now)} {label} {if live then 1 else 0} {state.weapon or "-"} {Weapons.scale(giant, state.grown)} {Weapons.shaft(giant, state.grown)}`)
		table.insert(out, `G {numbers(state.frame:GetComponents())}`)
		table.insert(out, `W {numbers(grip:GetComponents())}`)
		if off then table.insert(out, `O {numbers(off:GetComponents())}`) end
		for bone = 1, #rig.bones do
			local gone = false
			for name in lost do
				local m = kit.limbs[name]
				-- the cut goes through the elbow or the knee
				if bone == m.lower or bone == m.tail then gone = true end
			end
			if not gone then table.insert(out, `B {bone} {numbers((corner * poses[bone]):GetComponents())}`) end
		end
	end
end
return table.concat(out, "\n")
