--!native
-- Combat modules: weapon data, aim, poses, swing timeline, state machine, clashes. No physics.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Config = require(Core.Config)
	local VoxelGrid = require(Core.VoxelGrid)
	local BladeSweep = require(Core.BladeSweep)
	local Rig = require(Core.Rig)
	local Pose = require(Core.Pose)
	local Weapons = require(Core.Weapons)
	local SwingPose = require(Core.SwingPose)
	local Humanoid = require(Core.Humanoid)
	local Attack = require(Core.Attack)
	local CombatState = require(Core.CombatState)
	local ClashSweep = require(Core.ClashSweep)
	local Obstacles = require(game:GetService("ServerStorage").VoxelLab.Obstacles)
	local expect = t.expect

	local SIZE = Config.BaseVoxelSize
	local grid, rig = Humanoid.build(1, SIZE, 1)
	local center = Pose.center(grid.sx, grid.sz, SIZE)
	local rad = math.rad
	local SWORD = Weapons.get("Sword")
	local BLADE = SWORD.boxes[1]

	local function armed(extra)
		local s = Pose.rest(CFrame.identity, rig.supports)
		s.weapon, s.hand = "Sword", "RightArm"
		for k, v in extra or {} do s[k] = v end
		return s
	end
	local function attack(move, pitch, weapon, limb)
		local w = Weapons.get(weapon or "Sword")
		local m = w.moves[move]
		return {
			id = 1, kind = "Attack", weapon = w.id, move = move, limb = limb or "RightArm", pitch = pitch,
			startup = m.startup, duration = Weapons.duration(m),
		}
	end
	-- Grip in the world for a state, exactly as Character samples it.
	local function gripAt(state, limb)
		limb = limb or state.hand or "RightArm"
		local corner, poses = Pose.solve(Humanoid, rig, center, state)
		return corner * poses[Humanoid.limbs[limb].lower] * Humanoid.grip(state, limb, SIZE)
	end
	local SHOULDER_Y = 12 * SIZE

	-- DATA -------------------------------------------------------------------
	t.test("weapons: every weapon validates; bad data is refused", function()
		for id, w in Weapons.all do
			expect.equal(w.id, id); Weapons.validate(w)
		end
		local bad = table.clone(SWORD)
		bad.openers = { "Nothing" }
		expect.truthy(not pcall(Weapons.validate, bad), "unknown opener")
		local quick = table.clone(SWORD)
		local m = table.clone(SWORD.moves.Slash); m.startup = 0.05; m.cancelUntil = 0
		quick.moves = { Slash = m }; quick.openers = { "Slash" }
		expect.truthy(not pcall(Weapons.validate, quick), "windup shorter than latency allowance")
	end)
	t.test("weapons: hands, reach and timing are data", function()
		local great, kick = Weapons.get("Greatsword"), Weapons.get("Kick")
		expect.equal(SWORD.hands, 1); expect.equal(great.hands, 2); expect.equal(kick.hands, 0)
		local near, far = Weapons.reach(SWORD, 1.706)
		expect.near(near, 2.006, 1e-3); expect.near(far, 5.206, 1e-3)
		local _, greatFar = Weapons.reach(great, 1.706)
		expect.near(greatFar, 6.406, 1e-3)
		expect.truthy(great.moves.Slash.startup > SWORD.moves.Slash.startup)
	end)

	-- AIM --------------------------------------------------------------------
	t.test("aim: a level swing keeps a constant elevation; mirrored for the left arm", function()
		local arc = SWORD.moves.Slash.arc
		for _, pitch in { rad(-45), 0, rad(20) } do
			for u = 0, 1, 0.1 do
				local d, tangent = SwingPose.direction(arc, pitch, u, 1)
				expect.near(d.Y, math.sin(pitch), 1e-6, "elevation")
				expect.near(d:Dot(tangent), 0, 1e-6, "edge is across the blade")
				local m = SwingPose.direction(arc, pitch, u, -1)
				expect.near((m - Vector3.new(-d.X, d.Y, d.Z)).Magnitude, 0, 1e-6, "mirror")
			end
		end
		expect.truthy(SwingPose.direction(arc, 0, 0, 1).X > 0.9, "forehand starts on the right")
		local d = SwingPose.direction(arc, rad(-80), 0.5, 1)
		expect.near(d.Y, math.sin(arc.pitchMin), 1e-6, "pitch is clamped")
	end)
	t.test("aim: the held blade crosses a plane at distance D at shoulder + D tan(pitch)", function()
		-- neck, chest, waist, thigh and shin of an equal opponent
		local out = {}
		for _, case in { { 8.5, 3 }, { 0, 3 }, { -23.4, 3 }, { -36.9, 3 }, { -45, 3 } } do
			local pitch, D = rad(case[1]), case[2]
			local a = attack("Slash", pitch)
			local m = SWORD.moves.Slash
			for _, u in { 0.25, 0.5, 0.75 } do
				local s = armed({ action = a, actionT = m.startup + m.active * u })
				local grip = gripAt(s)
				local corner, poses = Pose.solve(Humanoid, rig, center, s)
				local shoulder = corner * poses[Humanoid.limbs.RightArm.upper] * (Humanoid.limbs.RightArm.root * SIZE)
				expect.near(shoulder.Y, SHOULDER_Y, 1e-4, "shoulder height")
				local dir = grip.LookVector
				expect.near((grip.Position - shoulder):Cross(dir).Magnitude, 0, 1e-4, "blade lies on the ray from the shoulder")
				local flat = math.sqrt(dir.X ^ 2 + dir.Z ^ 2)
				local y = shoulder.Y + D * dir.Y / flat
				expect.near(y, SHOULDER_Y + D * math.tan(pitch), 1e-3, "height")
				if u == 0.5 then table.insert(out, string.format("%.0f deg -> %.2f", case[1], y)) end
			end
		end
		return table.concat(out, "  ")
	end)
	t.test("aim: the edge leads and the arm really travels the arc, for every move, limb and pitch", function()
		local worst = 1
		for _, id in { "Sword", "Greatsword", "Kick" } do
			local w = Weapons.get(id)
			for name, m in w.moves do
				for _, limb in w.limbs do
					for _, pitch in { -0.6, 0, 0.5 } do
						local s = armed({ action = attack(name, pitch, id, limb), hand = if w.hands > 0 then limb else nil, weapon = if w.hands > 0 then id else nil })
						local function tip(u)
							s.actionT = m.startup + m.active * u
							local g = gripAt(s, limb)
							return g * Vector3.new(0, 0, w.boxes[1].offset.Position.Z - w.boxes[1].size.Z / 2), g
						end
						for _, u in { 0.2, 0.5, 0.8 } do
							local velocity = tip(u + 0.01) - tip(u - 0.01)
							local _, g = tip(u)
							worst = math.min(worst, velocity.Unit:Dot(g.XVector))
						end
					end
				end
			end
		end
		expect.truthy(worst > 0.95, `edge alignment {worst}`)
		return string.format("worst cos(edge, velocity) %.3f", worst)
	end)
	t.test("aim: the two-handed off hand reaches toward the hilt", function()
		local m = Weapons.get("Greatsword").moves.Slash
		local s = armed({ weapon = "Greatsword", action = attack("Slash", 0, "Greatsword"), actionT = m.startup + m.active / 2 })
		local corner, poses = Pose.solve(Humanoid, rig, center, s)
		local function at(limb, field) local l = Humanoid.limbs[limb]; return corner * poses[if field == "root" then l.upper else l.lower] * (l[field] * SIZE) end
		local shoulder, hand, hilt = at("LeftArm", "root"), at("LeftArm", "tip"), gripAt(s).Position
		expect.truthy((hand - shoulder).Unit:Dot((hilt - shoulder).Unit) > 0.99, "points at the hilt")
	end)

	-- POSE CONTINUITY ----------------------------------------------------------
	-- Runs a state machine at 240 Hz and returns the largest movement of any blade tip or limb end between samples.
	local function run(script, seconds, state, caps)
		local m = CombatState.new()
		caps = caps or { alive = true, limbs = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = true }, weapon = "Sword", hand = "RightArm" }
		local worst, where, last = 0, "", nil
		local seen = {}
		for i = 0, seconds * 240 do
			local now = i / 240
			CombatState.update(m, now, caps)
			if script[i] then script[i](m, now, caps, seen) end
			local s = state(now)
			s.action = m.action
			s.actionT = if m.action then now - m.since else 0
			local corner, poses = Pose.solve(Humanoid, rig, center, s)
			local points = { gripAt(s, "RightArm") * Vector3.new(0, 0, -3.5) }
			for _, l in Humanoid.limbs do
				table.insert(points, corner * poses[l.lower] * (l.tip * SIZE))
			end
			if m.action then seen[`{m.action.kind} {m.action.move}`] = true end
			if last then
				for k, p in points do
					local d = (p - last[k]).Magnitude
					if d > worst then worst, where = d, `point {k} at {now}s {m.action and m.action.kind} {m.action and m.action.move}` end
				end
			end
			last = points
		end
		return worst, where, seen
	end
	local function req(kind, move, pitch)
		return function(m, now, caps) assert(CombatState.request(m, { kind = kind, move = move, pitch = pitch }, now, caps)) end
	end
	-- A tip at 5.2 studs and 22 rad/s covers 0.48 studs in 1/240 s; windups and recoveries must stay near that.
	local LIMIT = 0.7
	local function walking(now)
		local s = armed()
		s.time, s.walk, s.phase = now, 1, now * 12
		return s
	end
	for name, script in {
		["slash, chained backslash, chained chop"] = { [1] = req("Attack", "Slash", 0.3), [80] = req("Attack", "Backslash", -0.6), [160] = req("Attack", "Chop", 0.5) },
		["chop at the pitch limits then kick"] = { [1] = req("Attack", "Chop", -0.9), [230] = req("Attack", "Kick", 0.3) },
		["feint, guard, lower, guard into attack"] = { [1] = req("Attack", "Slash"), [30] = req("Feint"), [90] = req("GuardUp", nil, 0.4), [150] = req("GuardDown"), [200] = req("GuardUp"), [260] = req("Attack", "Chop") },
		["chained windup feinted"] = { [1] = req("Attack", "Slash"), [80] = req("Attack", "Backslash"), [140] = req("Feint") },
		["clash, parry and flinch"] = {
			[1] = req("Attack", "Slash"),
			[75] = function(m, now) CombatState.interrupt(m, { kind = "Clash", at = now - m.since }, now) end,
			[250] = req("Attack", "Chop"),
			[325] = function(m, now) CombatState.interrupt(m, { kind = "Parried", at = now - m.since, duration = 0.7 }, now) end,
			[520] = req("Attack", "Kick"),
			[560] = function(m, now) CombatState.interrupt(m, { kind = "Hit", duration = 0.4 }, now) end,
		},
	} do
		t.test(`pose is continuous: {name}`, function()
			local worst, where, seen = run(script, 3, walking)
			expect.truthy(worst < LIMIT, `jump of {worst} studs: {where}`)
			local list = {}
			for k in seen do table.insert(list, k) end
			table.sort(list)
			return string.format("largest step %.2f studs; %s", worst, table.concat(list, ", "))
		end)
	end
	t.test("humanoid: one leg hops with the lift it reports; the body keeps its height during a one-leg kick", function()
		local supports = {}
		for _, p in rig.supports do
			if p.bone == Humanoid.Bone.RightShin then table.insert(supports, p) end
		end
		local s = armed({ missing = { LeftLeg = true }, supports = supports, walk = 1, phase = math.pi / 2 })
		local _, lift = Humanoid.animate(s)
		expect.near(lift, 0.35, 1e-6, "top of the hop")
		s.phase = 0
		_, lift = Humanoid.animate(s)
		expect.near(lift, 0, 1e-6, "on the ground")
		s.walk = 0
		local function hip(state)
			local corner, poses = Pose.solve(Humanoid, rig, center, state)
			return (corner * poses[Humanoid.Bone.Pelvis] * (Vector3.new(5.5, 6, 1.5) * SIZE)).Y
		end
		local standing = hip(s)
		local m = Weapons.get("Kick").moves.Kick
		s.action = attack("Kick", 0.3, "Kick", "RightLeg")
		local low = math.huge
		for i = 0, 40 do
			s.actionT = m.startup + m.active * i / 40
			low = math.min(low, hip(s))
		end
		expect.near(low, standing, 0.02, "body did not sink")
	end)

	-- SWING TIMELINE -----------------------------------------------------------
	local function held(state, move, extra)
		local spec = { id = 1, move = SWORD.moves[move or "Slash"], boxes = SWORD.boxes, owner = nil, gripAt = state }
		for k, v in extra or {} do spec[k] = v end
		return Attack.held(spec)
	end
	t.test("attack: per-move timing, latency advance and chain windup place the same active window", function()
		for _, case in { { "Slash", {} }, { "Chop", {} }, { "Slash", { elapsed = 0.06 } }, { "Backslash", { startup = 0.16 } } } do
			local a = held(function() return CFrame.identity end, case[1], case[2])
			local ticks, first, finished = 0, nil, 0
			for _ = 1, 100 do
				local segments, done = a:advance(1 / 60)
				for _, s in segments do first = first or s.time; ticks += 1 end
				if done then finished += 1 end
			end
			expect.equal(ticks, 36, "ticks"); expect.equal(finished, 1)
			expect.near(first, case[2].startup or SWORD.moves[case[1]].startup, 1e-9, "window start")
			expect.equal(a:phase(), "Idle")
		end
	end)
	-- A wall of voxels and a level blade turning through it at a steady rate.
	local function wall()
		local g = VoxelGrid.new(40, 1, 1, 0.25)
		for x = 0, 39 do g:fill(x, 0, 0, 2, 1) end
		return g
	end
	local function columns(g, hits)
		local list = {}
		for _, idx in hits.order do local x = g:coords(idx); table.insert(list, x) end
		table.sort(list)
		return table.concat(list, ",")
	end
	local function cut(stopAlphaStep, fps)
		local g = wall()
		-- the blade is a 0.2 stud bar pointing forward, sliding along +X at 60 studs/s over the wall
		local a
		a = held(function(alpha)
			local at = a.stepStart + alpha * a.stepDt
			return CFrame.new((at - 0.25) * 60, 0.125, 0.125)
		end)
		local box = { size = Vector3.new(0.2, 0.1, 0.2), offset = CFrame.identity }
		local hits, stats = BladeSweep.newHits(), BladeSweep.newStats()
		local function sweep(segments)
			for _, s in segments do BladeSweep.sweep(g, box, s.from, s.to, s.dt, hits, stats, false, nil, 12, s.time) end
		end
		for i = 1, 60 do
			local segments = a:advance(1 / fps)
			if stopAlphaStep and i == stopAlphaStep[1] then
				sweep(a:stop(stopAlphaStep[2], segments))
				expect.equal(#a:advance(1 / fps), 0, "nothing after a stop")
				break
			end
			sweep(segments)
		end
		return columns(g, hits), a, hits
	end
	t.test("attack: a stopped swing has cut exactly what lies before the stop", function()
		-- step 18 of 1/60 s runs from 0.2833 to 0.3; half way through is 0.29167 s, blade centre at x = 2.5, edge 2.6
		local cols, a = cut({ 18, 0.5 }, 60)
		expect.near(a.stoppedAt, 0.291667, 1e-5, "stop time")
		expect.equal(cols, "0,1,2,3,4,5,6,7,8,9,10", "cells up to x = 2.6 studs")
		expect.equal(a:phase(), "Recovery")
		local whole = cut(nil, 60)
		expect.equal(select(2, whole:gsub(",", "")) + 1, 37, "the unstopped swing goes on to 9.1 studs")
	end)
	t.test("sweep: contact times order the cells; slow contact does not cut", function()
		local _, _, hits = cut(nil, 60)
		local last = 0
		for _, idx in hits.order do expect.truthy(hits.at[idx] >= last, "in order"); last = hits.at[idx] end
		expect.near(hits.at[hits.order[#hits.order]], 0.25 + (9.0 - 0.1) / 60, 1e-3, "time of the last contact")
		local g = wall()
		local box = { size = Vector3.new(1, 0.1, 0.2), offset = CFrame.identity }
		local function move(speed)
			local h = BladeSweep.newHits()
			BladeSweep.sweep(g, box, CFrame.new(1, 0.125, 0.125), CFrame.new(1 + speed / 60, 0.125, 0.125), 1 / 60, h, BladeSweep.newStats(), false, nil, 12)
			return #h.order
		end
		expect.equal(move(0), 0, "resting blade"); expect.equal(move(11), 0, "below"); expect.truthy(move(13) > 0, "above")
	end)

	-- STATE MACHINE ------------------------------------------------------------
	local function caps(extra)
		local c = { alive = true, limbs = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = true }, weapon = "Sword", hand = "RightArm" }
		for k, v in extra or {} do c[k] = v end
		return c
	end
	local function ask(m, now, c, kind, move, extra)
		local intent = { kind = kind, move = move }
		for k, v in extra or {} do intent[k] = v end
		return CombatState.request(m, intent, now, c)
	end
	t.test("state: windup, active, recovery, idle; a second attack is refused in the windup", function()
		local m, c = CombatState.new(), caps()
		expect.truthy(ask(m, 0, c, "Attack", "Slash"))
		expect.equal(CombatState.phase(m, 0.2), "Windup")
		local ok, why = ask(m, 0.2, c, "Attack", "Chop")
		expect.equal(ok, false); expect.equal(why, "busy")
		expect.equal(CombatState.phase(m, 0.3), "Active")
		expect.equal(CombatState.phase(m, 0.5), "Recovery")
		CombatState.update(m, 0.75, c)
		expect.equal(CombatState.phase(m, 0.75), "Idle")
	end)
	t.test("state: a buffered follow-up chains with the short windup; a stale request is dropped", function()
		local m, c = CombatState.new(), caps()
		ask(m, 0, c, "Attack", "Slash")
		local first = m.action.id
		expect.truthy(ask(m, 0.35, c, "Attack", "Backslash"))
		CombatState.update(m, 0.49, c)
		expect.equal(m.action.id, first, "not before chainAt")
		CombatState.update(m, 0.5, c)
		expect.equal(m.action.move, "Backslash"); expect.equal(m.action.startup, 0.16)
		expect.equal(m.action.from.id, first); expect.near(m.action.fromT, 0.5, 1e-9)
		-- expired buffer
		local n = CombatState.new()
		ask(n, 0, c, "Attack", "Chop")
		ask(n, 0.31, c, "Attack", "Slash")
		CombatState.update(n, 0.9, c)
		expect.equal(n.action, nil, "expired")
	end)
	t.test("state: feint only early in the windup, allowing for latency, never once active", function()
		local c = caps()
		local m = CombatState.new(); ask(m, 0, c, "Attack", "Slash")
		expect.equal(ask(m, 0.16, c, "Feint"), false, "too late without latency")
		local n = CombatState.new(); ask(n, 0, c, "Attack", "Slash", { advance = 0.06 })
		expect.near(n.since, -0.06, 1e-9)
		expect.truthy(ask(n, 0.14, c, "Feint"), "0.2 s into the action, 0.14 for the player")
		expect.equal(n.action.kind, "Stagger"); expect.equal(n.action.move, "Feint")
		local o = CombatState.new(); ask(o, 0, c, "Attack", "Slash", { advance = 0.06 })
		expect.equal(ask(o, 0.19, c, "Feint"), false, "active already")
	end)
	t.test("state: arms and legs decide what can be done", function()
		local noRight = caps({ limbs = { LeftArm = true, RightLeg = true, LeftLeg = true } })
		local ok, why = ask(CombatState.new(), 0, noRight, "Attack", "Slash")
		expect.equal(ok, false); expect.equal(why, "not enough arms")
		local left = caps({ limbs = { LeftArm = true, RightLeg = true, LeftLeg = true }, hand = "LeftArm" })
		local m = CombatState.new(); expect.truthy(ask(m, 0, left, "Attack", "Slash")); expect.equal(m.action.limb, "LeftArm")
		local great = caps({ weapon = "Greatsword", limbs = { RightArm = true, RightLeg = true, LeftLeg = true } })
		expect.equal(ask(CombatState.new(), 0, great, "Attack", "Slash"), false, "two-handed with one arm")
		expect.equal(ask(CombatState.new(), 0, great, "GuardUp"), false, "nor guard with it")
		local armless = caps({ limbs = { RightLeg = false, LeftLeg = true } }); armless.weapon, armless.hand = nil, nil
		local k = CombatState.new(); expect.truthy(ask(k, 0, armless, "Attack", "Kick")); expect.equal(k.action.limb, "LeftLeg")
		local dead = caps({ alive = false })
		expect.equal(ask(CombatState.new(), 0, dead, "Attack", "Kick"), false)
	end)
	t.test("state: stops, parry, flinch, lost weapon and death", function()
		local c = caps()
		local m = CombatState.new(); ask(m, 0, c, "Attack", "Slash")
		local before = m.action
		CombatState.interrupt(m, { kind = "Clash", at = 0.3 }, 0.31)
		expect.equal(before.stopAt, nil, "actions are never mutated")
		expect.equal(m.action.id, before.id); expect.near(m.action.duration, 0.75, 1e-9)
		expect.equal(CombatState.phase(m, 0.31), "Recoil")
		ask(m, 0.32, c, "Attack", "Backslash")
		CombatState.update(m, 0.55, c); expect.equal(m.action.id, before.id, "no chain out of a clash")
		local p = CombatState.new(); ask(p, 0, c, "Attack", "Slash")
		CombatState.interrupt(p, { kind = "Parried", at = 0.3, duration = 0.7 }, 0.31)
		expect.equal(p.action.kind, "Stagger"); expect.near(p.action.from.stopAt, 0.3, 1e-9)
		expect.equal(ask(p, 0.5, c, "Attack", "Slash"), false, "staggered")
		local q = CombatState.new(); ask(q, 0, c, "Attack", "Slash")
		CombatState.update(q, 0.3, caps({ hand = false, weapon = false }))
		expect.equal(q.action.kind, "Stagger", "weapon gone")
		CombatState.update(q, 0.4, caps({ alive = false }))
		expect.equal(q.action, nil); expect.equal(CombatState.phase(q, 0.4), "Dead")
		expect.equal(ask(q, 5, c, "Attack", "Slash"), false, "dead stays dead")
	end)
	t.test("state: an intent of unknown kind is refused and changes nothing", function()
		local m, c = CombatState.new(), caps()
		for _, kind in { "Guard", "attack", "", "Pickup", 3, false } do
			local ok, why = CombatState.request(m, { kind = kind, move = "Slash" }, 0, c)
			expect.equal(ok, false, tostring(kind)); expect.equal(why, "unknown intent")
		end
		expect.equal(m.action, nil); expect.equal(m.nextId, 1)
		for _, value in { "up", true, {} } do
			local ok, why = CombatState.request(m, { kind = "Attack", move = "Slash", pitch = value :: any }, 0, caps())
			expect.equal(ok, false); expect.equal(why, "bad pitch")
			ok, why = CombatState.request(m, { kind = "Attack", move = "Slash", advance = value :: any }, 0, caps())
			expect.equal(ok, false); expect.equal(why, "bad advance")
		end
		expect.equal(m.action, nil)
	end)
	t.test("state: guard raises, holds, lowers", function()
		local m, c = CombatState.new(), caps()
		expect.truthy(ask(m, 1, c, "GuardUp"))
		CombatState.update(m, 30, c); expect.equal(CombatState.phase(m, 30), "Guard")
		expect.truthy(ask(m, 31, c, "GuardDown"))
		expect.near(m.action.releasedAt, 30, 1e-9)
		CombatState.update(m, 31.2, c); expect.equal(m.action, nil)
	end)

	-- WEAPON AGAINST WEAPON ----------------------------------------------------
	local function overlap(a, ha, b, hb)
		local d = b.Position - a.Position
		local A, C = { a.XVector, a.YVector, a.ZVector }, { b.XVector, b.YVector, b.ZVector }
		local axes = { A[1], A[2], A[3], C[1], C[2], C[3] }
		for i = 1, 3 do for j = 1, 3 do table.insert(axes, A[i]:Cross(C[j])) end end
		for _, n in axes do
			if n.Magnitude > 1e-4 then
				n = n.Unit
				local r = ha.X * math.abs(A[1]:Dot(n)) + ha.Y * math.abs(A[2]:Dot(n)) + ha.Z * math.abs(A[3]:Dot(n))
					+ hb.X * math.abs(C[1]:Dot(n)) + hb.Y * math.abs(C[2]:Dot(n)) + hb.Z * math.abs(C[3]:Dot(n))
				if math.abs(d:Dot(n)) >= r then return false end
			end
		end
		return true
	end
	t.test("clash: agrees with a densely sampled reference for fast random blade pairs", function()
		local rng = Random.new(31)
		local function pose()
			return CFrame.new(rng:NextNumber(-0.7, 0.7), rng:NextNumber(-0.7, 0.7), rng:NextNumber(-0.7, 0.7))
				* CFrame.Angles(rng:NextNumber(-3, 3), rng:NextNumber(-3, 3), rng:NextNumber(-3, 3))
		end
		local function moved(p)
			return CFrame.new(rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.4, 0.4)) * p
				* CFrame.Angles(rng:NextNumber(-0.1, 0.1), rng:NextNumber(-0.1, 0.1), rng:NextNumber(-0.1, 0.1))
		end
		local SAMPLES, half = 300, BLADE.size / 2
		local hits, misses = 0, 0
		for case = 1, 200 do
			local a0, b0 = pose(), pose()
			local a1, b1 = moved(a0), moved(b0)
			if case % 2 == 0 then
				-- blades anywhere rarely meet: bring some point of one blade, halfway, to about some point of the other
				local function halfway(p, q)
					return p:Lerp(q, 0.5) * BLADE.offset * Vector3.new(0, 0, rng:NextNumber(-half.Z, half.Z))
				end
				local near = Vector3.new(rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.4, 0.4))
				local shift = CFrame.new(halfway(a0, a1) - halfway(b0, b1) + near)
				b0, b1 = shift * b0, shift * b1
			end
			local got = ClashSweep.time(BLADE, a0, a1, BLADE, b0, b1)
			local strict, loose
			for i = 0, SAMPLES do
				local k = i / SAMPLES
				local a, b = a0:Lerp(a1, k) * BLADE.offset, b0:Lerp(b1, k) * BLADE.offset
				if not loose and overlap(a, half + Vector3.one * 0.04, b, half + Vector3.one * 0.02) then loose = k end
				if not strict and overlap(a, half - Vector3.one * 0.01, b, half - Vector3.one * 0.01) then strict = k end
				if strict and loose then break end
			end
			if strict then
				expect.truthy(got and got <= strict + 2 / SAMPLES, `case {case}: reference hit at {strict}, got {got}`)
				hits += 1
			end
			if got then
				expect.truthy(loose and loose <= got + 2 / SAMPLES, `case {case}: invented a hit at {got}`)
			else
				misses += 1
			end
			if case % 20 == 0 then task.wait() end
		end
		expect.truthy(hits > 20 and misses > 20, `both outcomes exercised: {hits} hits, {misses} misses`)
		return `{hits} reference hits found, {misses} misses, 200 pairs`
	end)
	-- A blade standing upright, sliding along X from x0 to x1 over alpha 0..1; it crosses a level blade along X.
	local function bar(id, kind, x0, x1, z, extra)
		local p = {
			id = id, kind = kind, owner = id, boxes = { BLADE }, from = 0, to = 1,
			pose = function(alpha) return CFrame.new(x0 + (x1 - x0) * alpha, 0, z + 1.9) end,
		}
		for k, v in extra or {} do p[k] = v end
		return p
	end
	t.test("clash: thin blades crossing inside one step are caught at the right moment", function()
		-- relative travel 4 studs in one step; blades are 0.4 wide, so they first touch after 1.6 studs
		local events, stops = ClashSweep.resolve({ bar(1, "Swing", -1, 1, 0), bar(2, "Swing", 1, -1, 0) })
		expect.equal(#events, 1); expect.equal(events[1].kind, "Clash")
		expect.near(stops[1].alpha, 0.4, 0.01); expect.equal(stops[2].alpha, stops[1].alpha); expect.equal(stops[2].other, 1)
	end)
	t.test("clash: three fighters - a stopped blade takes no further part, whatever the list order", function()
		-- 1 and 2 meet at 0.2; 3 would reach 2's path later, so it goes on unhindered
		local function make()
			return bar(1, "Swing", 0.8, -0.2, 0), bar(2, "Swing", -0.2, 0.8, 0), bar(3, "Swing", 2.4, 0.4, 0)
		end
		local a, b, c = make()
		local reference
		for _, order in { { a, b, c }, { c, b, a }, { b, c, a }, { c, a, b } } do
			local events, stops = ClashSweep.resolve(order)
			local text = {}
			for _, e in events do table.insert(text, string.format("%s %d-%d %.3f", e.kind, e.a, e.b, e.alpha)) end
			reference = reference or table.concat(text, ";")
			expect.equal(table.concat(text, ";"), reference, "same in any order")
			expect.equal(#events, 1, "one clash"); expect.equal(stops[3], nil, "third blade unstopped")
		end
		local alone = ClashSweep.resolve({ b, c })
		expect.equal(#alone, 1, "3 would have hit 2 had 2 not been stopped")
		return reference
	end)
	t.test("clash: block, parry, the attacker's view of a guard, and a wall that comes first", function()
		local swing = bar(1, "Swing", -1.2, 0.8, 0)
		local _, stops = ClashSweep.resolve({ swing, bar(2, "Guard", 0, 0, 0) })
		expect.equal(stops[1].reason, "Blocked"); expect.near(stops[1].alpha, 0.4, 0.01); expect.equal(stops[2], nil, "guard holds")
		_, stops = ClashSweep.resolve({ swing, bar(2, "Guard", 0, 0, 0, { parry = function() return true end }) })
		expect.equal(stops[1].reason, "Parried")
		local elsewhere = bar(2, "Guard", 9, 9, 0, { seen = function() return CFrame.new(0, 0, 1.9) end })
		_, stops = ClashSweep.resolve({ swing, elsewhere })
		expect.equal(stops[1].reason, "Blocked", "blocked in the attacker's view")
		local events
		events, stops = ClashSweep.resolve({ swing, bar(2, "Swing", 1.2, -0.8, 0) }, { { id = 2, alpha = 0.1 } })
		expect.equal(#events, 1); expect.equal(stops[2].reason, "Wall"); expect.equal(stops[1], nil, "nothing left to hit")
		local own = bar(2, "Guard", 0, 0, 0); own.owner = 1
		events = ClashSweep.resolve({ swing, own })
		expect.equal(#events, 0, "own weapon")
	end)
	t.test("clash: a guard stops only a swing it can be braced against", function()
		local swing = bar(1, "Swing", -1.2, 0.8, 0)
		local asked
		local function guard(braced)
			return bar(2, "Guard", 0, 0, 0, { against = function(attacker) asked = attacker; return braced end })
		end
		local events, stops = ClashSweep.resolve({ swing, guard(false) })
		expect.equal(#events, 0, "the swing goes through"); expect.equal(stops[1], nil); expect.equal(asked, 1, "asked about the attacker")
		events, stops = ClashSweep.resolve({ swing, guard(true) })
		expect.equal(#events, 1); expect.equal(stops[1].reason, "Blocked")
	end)
	t.test("clash: a guard that finishes rising mid-step does not sweep in from where it was not", function()
		-- a blade resting high above the guard, on the way from the "not there" pose far overhead
		local far = CFrame.new(0, 1e6, 0)
		local swing = bar(1, "Swing", 0, 0, 0)
		swing.pose = function() return CFrame.new(0, 500, 1.9) end
		local guard = bar(2, "Guard", 0, 0, 0, { knots = { 0.5 }, from = -1 })
		guard.pose = function(alpha) return if alpha < 0.5 then far else CFrame.new(0, 0, 1.9) end
		local events = ClashSweep.resolve({ swing, guard })
		expect.equal(#events, 0, "nothing there to hit")
		swing.pose = function() return CFrame.new(0, 0, 1.9) end
		local _, stops = ClashSweep.resolve({ swing, guard })
		expect.truthy(stops[1] and stops[1].alpha >= 0.5 - 1e-6, "blocks once it is there")
	end)
	t.test("clash: two fighters slashing each other stop both swings before either is cut", function()
		local function fighter(id, frame)
			local state = armed({ frame = frame, action = attack("Slash", 0) })
			local f = { id = id }
			local a
			a = Attack.held({ id = id, move = SWORD.moves.Slash, boxes = SWORD.boxes, owner = id, gripAt = function(alpha)
				local s = table.clone(state); s.actionT = a.stepStart + alpha * a.stepDt
				return gripAt(s)
			end })
			f.attack = a
			return f
		end
		local one = fighter(1, CFrame.new(0, 0, 3))
		local two = fighter(2, CFrame.new(0, 0, -3) * CFrame.Angles(0, math.pi, 0))
		local stops, at
		for step = 1, 60 do
			local list, segments = {}, {}
			for _, f in { one, two } do
				local segs = f.attack:advance(1 / 60)
				segments[f.id] = segs
				if #segs > 0 then
					local knots = {}
					for _, s in segs do table.insert(knots, s.alpha1) end
					table.insert(list, { id = f.id, kind = "Swing", owner = f.id, boxes = f.attack.boxes, pose = f.attack.gripAt, from = segs[1].alpha0, to = segs[#segs].alpha1, knots = knots })
				end
			end
			local _, found = ClashSweep.resolve(list)
			if next(found) then
				stops, at = found, step
				for _, f in { one, two } do f.attack:stop(found[f.id].alpha, segments[f.id]) end
				break
			end
		end
		expect.truthy(stops, "they clash")
		expect.near(one.attack.stoppedAt, two.attack.stoppedAt, 1e-9, "same moment")
		return `clash at {one.attack.stoppedAt} s, step {at}`
	end)

	-- The guard test a player cares about: how much of the body is cut before the blades meet.
	t.test("guard: the matching line meets every move before the body, over distance, aim and facing error", function()
		local bounds = grid:boneBounds()
		local out = {}
		for _, move in { "Slash", "Backslash", "Chop" } do
			local open, through = 0, 0
			local m = SWORD.moves[move]
			for _, pitch in { -0.6, -0.3, 0, 0.25 } do
				for _, distance in { 2.4, 3.6, 5 } do
					for _, degrees in { -30, 0, 30 } do
						local line = Weapons.guardAgainst(SWORD, move, 1)
						local guard = { id = 2, kind = "Guard", weapon = "Sword", move = line, limb = "RightArm", pitch = pitch, startup = 0.12, duration = math.huge }
						local defender = armed({ frame = CFrame.new(0, 0, -distance) * CFrame.Angles(0, math.pi + rad(degrees), 0), action = guard, actionT = 1 })
						local held = gripAt(defender)
						local corner, poses = Pose.solve(Humanoid, rig, center, defender)
						local state = armed({ action = attack(move, pitch) })
						local hits, stats = BladeSweep.newHits(), BladeSweep.newStats()
						local met = math.huge
						local previous
						for i = 0, 36 do
							state.actionT = m.startup + m.active * i / 36
							local now = gripAt(state)
							if previous then
								for _, part in bounds do
									local bone = (corner * poses[part.bone]):Inverse()
									BladeSweep.sweep(grid, BLADE, bone * previous, bone * now, m.active / 36, hits, stats, false, part, 12, i - 1)
								end
								local f = met == math.huge and ClashSweep.time(BLADE, previous, now, BLADE, held, held)
								if f then met = i - 1 + f end
							end
							previous = now
						end
						for _, idx in hits.order do
							if buffer.readu8(grid.region, idx) ~= VoxelGrid.Region.RightArm then
								open += 1
								-- hits.at is recorded as base + fraction * dt
								if (hits.at[idx] - math.floor(hits.at[idx])) / (m.active / 36) + math.floor(hits.at[idx]) < met then through += 1 end
							end
						end
					end
				end
				task.wait()
			end
			expect.truthy(open > 500, `{move}: the attack does cut an unguarded body ({open})`)
			expect.truthy(through <= 0.15 * open, `{move}: {through} of {open} contacts got through`)
			table.insert(out, `{move} {math.floor(100 * (1 - through / open) + 0.5)}%`)
		end
		return "contacts prevented: " .. table.concat(out, ", ")
	end)
	t.test("guard: a move name or a line name picks the line; a raised guard moves once it has arrived", function()
		local m, c = CombatState.new(), caps()
		expect.truthy(ask(m, 0, c, "GuardUp"))
		expect.equal(m.action.move, "Left", "default"); expect.equal(m.action.startup, 0.12)
		expect.equal(ask(m, 0.5, c, "GuardUp", "Slash"), false, "already on that line")
		expect.truthy(ask(m, 0.5, c, "GuardUp", "Backslash"))
		expect.equal(m.action.move, "Right"); expect.equal(m.action.from.move, "Left"); expect.equal(m.action.from.kind, "Guard")
		expect.equal(ask(m, 0.55, c, "GuardUp", "Chop"), false, "still travelling")
		expect.truthy(ask(m, 1, c, "GuardUp", "High"))
		expect.equal(m.action.move, "High")
		expect.truthy(ask(m, 1.5, c, "GuardUp", nil, { pitch = -0.4 }), "re-aim")
		expect.equal(m.action.move, "High", "keeps its line"); expect.near(m.action.pitch, -0.4, 1e-9)
		local ok, why = ask(m, 2, c, "GuardUp", "Kick")
		expect.equal(ok, false); expect.equal(why, "unknown guard line")
		expect.equal(Weapons.guardAgainst(SWORD, "Slash", -1), "Right", "a left-handed attacker comes from the other side")
		expect.equal(Weapons.guardAgainst(SWORD, "Kick", 1), nil)
		-- a left-handed guard is the mirror image of a right-handed one on the opposite line
		local a, b = { Weapons.guardPose(SWORD, "Left", 0.1, -1) }, { Weapons.guardPose(SWORD, "Right", 0.1, 1) }
		expect.near(a[1], -b[1], 1e-9); expect.near(a[2], b[2], 1e-9); expect.near(a[3], -b[3], 1e-9)
	end)

	t.test("guard line: chosen from the swing coming from the nearest attacker in front", function()
		local defender = CFrame.identity
		local function threat(move: string, x: number, z: number, over: any?): CombatState.Threat
			local o: any = over or {}
			local frame = CFrame.lookAt(Vector3.new(x, 0, z), if o.away then Vector3.new(x, 0, 2 * z) else Vector3.zero)
			local a = attack(move, 0, if move == "Kick" then "Kick" else "Sword")
			a.stopAt = o.stopAt
			return { frame = frame, action = a, t = o.t or 0.1, side = o.side or 1 }
		end
		local function choose(...): string?
			return (CombatState.guardLine("Sword", defender, { ... }))
		end
		local aimed = threat("Slash", 0, -4)
		aimed.action = attack("Slash", -0.3)
		local line, pitch = CombatState.guardLine("Sword", defender, { aimed })
		expect.equal(line, "Left"); expect.equal(pitch, -0.3, "the attack's height")
		expect.equal(choose(), nil)
		expect.equal(choose(threat("Slash", 0, -4)), "Left")
		expect.equal(choose(threat("Backslash", 0, -4)), "Right")
		expect.equal(choose(threat("Chop", 1, -4)), "High")
		expect.equal(choose(threat("Slash", 0, -4, { side = -1 })), "Right", "left-handed attacker")
		expect.equal(choose(threat("Slash", 0, -5), threat("Backslash", 1, -3)), "Right", "nearest")
		expect.equal(choose(threat("Slash", 0, -5), threat("Backslash", 0, 3)), "Left", "not the one behind")
		expect.equal(choose(threat("Slash", 0, 4)), nil, "from behind")
		expect.equal(choose(threat("Slash", 0, -30)), nil, "out of reach")
		expect.equal(choose(threat("Slash", 0, -4, { away = true })), nil, "swinging the other way")
		expect.equal(choose(threat("Slash", 0, -4, { t = 0.45 })), nil, "already recovering")
		expect.equal(choose(threat("Slash", 0, -4, { stopAt = 0.3, t = 0.35 })), nil, "already stopped")
		expect.equal(choose(threat("Kick", 0, -2)), nil, "a blade guard has no line for a kick")
		expect.equal((CombatState.guardLine("Kick", defender, { threat("Slash", 0, -4) })), nil, "no guard at all")
	end)

	t.test("vertical arcs: a chop and a kick hit what stands straight ahead", function()
		local Arena = require(game:GetService("ServerStorage").VoxelLab.Arena)
		local function cut(move, distance, offset): { [number]: number }
			local folder = Instance.new("Folder")
			folder.Parent = workspace
			local arena = Arena.new(folder, { looseCubes = false, resolution = 1 })
			local a = arena:spawn({ frame = CFrame.new(), weapon = "Sword" })
			local v = arena:spawn({ frame = CFrame.new(offset, 0, -distance) * CFrame.Angles(0, math.pi, 0) })
			local regions = v.character.structure.grid.region
			local lost: { [number]: number } = {}
			arena.listener = {
				damaged = function(_, cells)
					for _, idx in cells do
						local region = buffer.readu8(regions, idx)
						lost[region] = (lost[region] or 0) + 1
					end
				end,
			}
			assert(arena:request(a, { kind = "Attack", move = move, pitch = 0 }))
			for _ = 1, 45 do
				arena:step(1 / 60)
			end
			arena:clear()
			folder:Destroy()
			return lost
		end
		for _, distance in { 2.5, 3.5, 4.5 } do
			for _, offset in { -0.3, 0, 0.3 } do
				local lost = cut("Chop", distance, offset)
				local core = (lost[VoxelGrid.Region.Head] or 0) + (lost[VoxelGrid.Region.Torso] or 0)
				expect.truthy(core >= 10, `chop at {distance}, offset {offset}: {core} head and torso voxels`)
			end
			task.wait()
		end
		for _, distance in { 1.5, 2, 2.4 } do
			for _, offset in { -0.45, 0, 0.45 } do
				expect.truthy(next(cut("Kick", distance, offset)) ~= nil, `kick at {distance}, offset {offset} connects`)
			end
			task.wait()
		end
	end)

	t.test("guard: a kick goes past every raised line and ends the guard, which still stops a sword", function()
		local Arena = require(game:GetService("ServerStorage").VoxelLab.Arena)
		local function against(move, distance, line: string?, guardPitch: number?, kickPitch: number?, offset: number?): (number, string)
			local folder = Instance.new("Folder")
			folder.Parent = workspace
			local arena = Arena.new(folder, { looseCubes = false, resolution = 1 })
			local a = arena:spawn({ frame = CFrame.new(), weapon = "Sword" })
			local v = arena:spawn({ frame = CFrame.new(offset or 0, 0, -distance) * CFrame.Angles(0, math.pi, 0), weapon = "Sword" })
			local lost, after = 0, "none"
			arena.listener = {
				damaged = function(f, cells)
					if f == v then
						lost += #cells
					end
				end,
			}
			if line then
				assert(arena:request(v, { kind = "GuardUp", pitch = guardPitch or 0, move = line }))
				for _ = 1, 20 do
					arena:step(1 / 60)
				end
			end
			assert(arena:request(a, { kind = "Attack", move = move, pitch = kickPitch or 0 }))
			for _ = 1, 45 do
				arena:step(1 / 60)
				local action = v.character.now.action
				if action and action.kind == "Stagger" then
					after = "Stagger"
				end
			end
			arena:clear()
			folder:Destroy()
			return lost, after
		end
		for _, distance in { 1.5, 2, 2.4 } do
			local open = against("Kick", distance, nil)
			expect.truthy(open > 0, `the kick connects at {distance}`)
			for _, line in { "Left", "Right", "High" } do
				local lost, after = against("Kick", distance, line)
				expect.equal(lost, open, `kick into {line} at {distance}`)
				expect.equal(after, "Stagger", `the {line} guard ends at {distance}`)
			end
			task.wait()
		end
		-- where the boot does run into the held blade: a low guard, a little to its side
		for _, c in { { 1.5, "Left", -0.6, -0.6, -0.3 }, { 2, "Right", -0.6, 0.6, 0.3 }, { 2.4, "Right", -0.6, 0, 0.3 } } do
			local distance, line, guardPitch, kickPitch, offset = c[1] :: number, c[2] :: string, c[3] :: number, c[4] :: number, c[5] :: number
			local open = against("Kick", distance, nil, nil, kickPitch, offset)
			local lost, after = against("Kick", distance, line, guardPitch, kickPitch, offset)
			expect.truthy(open > 0, `the kick connects at {distance}, offset {offset}`)
			expect.equal(lost, open, `kick into a low {line} guard at {distance}`)
			expect.equal(after, "Stagger", `the low {line} guard ends at {distance}`)
		end
		for move, line in { Slash = "Left", Backslash = "Right", Chop = "High" } do
			local open = against(move, 3.5, nil)
			local lost = against(move, 3.5, line)
			expect.truthy(open > 0 and lost <= 0.2 * open, `{line} still stops {move}: {lost} of {open}`)
		end
	end)

	-- OBSTACLES (need the engine) -----------------------------------------------
	t.test("studio: obstacles - walls block, floors do not, both directions", function()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local function part(size, at, solid)
			local p = Instance.new("Part")
			p.Anchored, p.Size, p.CFrame, p.CanCollide = true, size, CFrame.new(at), solid ~= false
			p.Parent = folder
			return p
		end
		local base = Vector3.new(500, 500, 500)
		part(Vector3.new(40, 1, 40), base - Vector3.new(0, 0.5, 0))
		local wall = part(Vector3.new(6, 6, 0.4), base + Vector3.new(0, 3, -2))
		local ok, err = pcall(function()
			local from, to = base + Vector3.new(0, 3, 0), base + Vector3.new(0, 3, -4)
			expect.equal(Obstacles.visible(from, to, {}), false, "wall between")
			expect.equal(Obstacles.visible(base + Vector3.new(0, 3, -2), to, {}), false, "starting inside the wall")
			expect.equal(Obstacles.visible(from, to, { wall }), true, "excluded")
			expect.truthy(Obstacles.wallAt(CFrame.new(from), BLADE, {}), "blade into the wall")
			local down = CFrame.lookAt(base + Vector3.new(0, 1, 6), base + Vector3.new(0, -1, 4))
			expect.equal(Obstacles.wallAt(down, BLADE, {}), nil, "into the floor")
			wall.CanCollide = false
			expect.equal(Obstacles.visible(from, to, {}), true, "not solid")
		end)
		folder:Destroy()
		assert(ok, err)
	end)
end
