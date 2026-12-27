--!native
-- The Sentinel behind his shield: what it holds, where he is open, what a heavy blow does to it, and what he does without it.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Weapons = require(Core.Weapons)
	local CombatState = require(Core.CombatState)
	local Arena = require(Lab.Arena)
	local World = require(Lab.World)
	local expect = t.expect

	local DT = 1 / 60
	local SHIELD = Weapons.get("Shield")

	-- A Sentinel at the origin who looks along -Z, and somebody `distance` studs from him; yaw: how far round to his left.
	local function stage(weapon, distance, yaw, kit)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local at = Vector3.new(-math.sin(yaw or 0), 0, -math.cos(yaw or 0)) * distance
		local s = { arena = arena, told = {}, lost = {}, shield = 0 }
		s.him = arena:spawn({ kitName = kit or "Sentinel", frame = CFrame.new(), weapon = "Spear" })
		s.me = arena:spawn({ kitName = "Player", frame = CFrame.lookAt(at, Vector3.zero), weapon = weapon })
		arena.listener = {
			impact = function(e) if e.by == s.me.id then table.insert(s.told, e.kind) end end,
			damaged = function(f, cells) s.lost[f] = (s.lost[f] or 0) + #cells end,
		}
		function s.run(seconds, each)
			for _ = 1, math.round(seconds / DT) do
				arena:step(DT)
				if each then each() end
			end
		end
		function s.met(kind) return table.find(s.told, kind) ~= nil end
		function s.plates()
			local grid, n = s.him.character.structure.grid, 0
			for _, idx in grid:occupied() do if grid:plateAt(idx) == "Shield" then n += 1 end end
			return n
		end
		-- One blow at his guard; whether he is thrown off balance by it.
		function s.strike(move, pitch)
			s.told = {}
			assert(arena:request(s.me, { kind = "Attack", move = move, pitch = pitch or 0 }))
			local open = false
			repeat
				arena:step(DT)
				local a = s.him.machine.action
				open = open or (a ~= nil and a.kind == "Stagger")
			until not s.me.machine.action
			return open
		end
		function s.done() arena:clear(); folder:Destroy() end
		s.run(0.1)
		return s
	end
	local function guarded(...)
		local s = stage(...)
		assert(s.arena:request(s.him, { kind = "GuardUp" }))
		s.run(0.4)
		return s
	end

	t.test("shield: what stops a blade is where the shield is seen, at every aim, and not in his own body", function()
		local s = stage("Longsword", 3.4)
		local worst, own = 0, 0
		for _, line in { "Front", "High" } do
			for _, pitch in { -0.6, -0.3, 0, 0.25, 0.5 } do
				assert(s.arena:request(s.him, { kind = "GuardUp", move = line, pitch = pitch }))
				s.run(0.45)
				local c = s.him.character
				expect.equal(c.now.action.weapon, "Shield"); expect.equal(c.now.action.limb, "LeftArm"); expect.equal(c.now.action.move, line)
				local at, half = c:gripAt(1) * SHIELD.boxes[1].offset, SHIELD.boxes[1].size / 2
				local grid = c.structure.grid
				for _, idx in grid:occupied() do
					local p = at:PointToObjectSpace(World.cellPosition(c.structure, idx))
					local out = math.max(math.abs(p.X) - half.X, math.abs(p.Y) - half.Y, math.abs(p.Z) - half.Z)
					if grid:plateAt(idx) == "Shield" then
						worst = math.max(worst, out)
					elseif out < -0.25 and not ({ [5] = true, [6] = true, [7] = true })[buffer.readu8(grid.bone, idx)] then
						own += 1
					end
				end
				assert(s.arena:request(s.him, { kind = "GuardDown" }))
				s.run(0.3)
			end
		end
		expect.truthy(worst <= 0, `the shield stands {worst} studs out of its box`)
		expect.truthy(own <= 12, `{own} cells of his body are inside the shield`)
		s.done()
		return `{own} cells of him in ten poses`
	end)

	t.test("shield: light blows from the front end on it, are told as such, and cost him nothing", function()
		local n = 0
		for _, blow in { { "Longsword", "Slash", 3.4 }, { "Katana", "Crosscut", 3.4 }, { "Gladius", "Cut", 2.9 }, { "Gladius", "Stab", 2.9 }, { "Katana", "Kesa", 3.4 }, { "TwinBlades", "RightCut", 2.8 } } do
			for _, pitch in { -0.4, 0, 0.3 } do
				local s = guarded(blow[1], blow[3])
				local open = s.strike(blow[2], pitch)
				local what = `{blow[1]} {blow[2]} at {pitch}: {table.concat(s.told, "+")}`
				expect.truthy(s.met("Shield") and not s.met("Blocked"), what)
				expect.equal(s.lost[s.him], nil, what); expect.truthy(not open, what)
				n += 1
				s.done()
			end
		end
		return `{n} blows held`
	end)

	t.test("shield: what comes from the side of his spear gets in, also from in front of him; from behind everything does", function()
		for _, blow in {
			{ "Longsword", "Backslash", 3.4, 0 }, { "TwinBlades", "LeftCut", 2.8, 0 }, { "Longsword", "Backslash", 3.4, -0.9 },
			{ "Longsword", "Slash", 3.4, math.pi }, { "Longsword", "Backslash", 3.4, math.pi }, { "Gladius", "Stab", 2.9, math.pi },
		} do
			local side = Weapons.open(SHIELD, blow[2], if blow[2] == "LeftCut" then -1 else 1)
			expect.truthy(side or blow[4] == math.pi, `{blow[2]}: opponents know that it is open there`)
			for _, pitch in { -0.3, 0 } do
				local s = guarded(blow[1], blow[3], blow[4])
				s.strike(blow[2], pitch)
				local first = s.told[1]
				expect.truthy(first == "Flesh" or first == "Heavy" or first == "Armor", `{blow[1]} {blow[2]} at {pitch} from {blow[4]}: {table.concat(s.told, "+")}`)
				s.done()
			end
		end
		expect.truthy(not Weapons.open(SHIELD, "Slash", 1) and Weapons.open(SHIELD, "Slash", -1), "a left hand strikes from the other side")
		expect.truthy(not Weapons.open(Weapons.get("Longsword"), "Backslash", 1), "a blade goes over to it")
	end)

	t.test("shield: a heavy blow goes into it, cracks it and pushes it aside, and the next light one lands", function()
		local s = guarded("Longsword", 3.4)
		expect.truthy(CombatState.heavy(Weapons.get("Longsword"), Weapons.get("Longsword").moves.Chop))
		expect.truthy(s.strike("Chop"), "he is open")
		expect.truthy(s.met("Shield") and not s.met("Blocked"), table.concat(s.told, "+"))
		assert(s.arena:request(s.me, { kind = "Attack", move = "Slash", pitch = 0 }))
		s.run(0.05)
		s.arena:request(s.him, { kind = "GuardUp" }) -- as soon as he can
		s.told = {}
		s.run(0.6, function() s.arena:request(s.him, { kind = "GuardUp" }) end)
		expect.truthy(#s.told > 0 and not s.met("Shield"), `the next one: {table.concat(s.told, "+")}`)
		s.done()
		-- the hammer breaks it away
		s = guarded("Hammer", 3.4)
		local whole = s.plates()
		s.strike("Smash")
		expect.truthy(s.plates() < whole, "iron gives way")
		s.done()
	end)

	t.test("shield: raised at the last moment it turns the blow away", function()
		local s = stage("Longsword", 3.4)
		assert(s.arena:request(s.me, { kind = "Attack", move = "Slash", pitch = 0 }))
		local startup = s.me.machine.action.startup
		s.run(startup - SHIELD.guard.raise + 0.06)
		assert(s.arena:request(s.him, { kind = "GuardUp" }))
		s.run(0.4)
		expect.truthy(s.met("Parried") or s.met("Shield"), table.concat(s.told, "+"))
		s.done()
	end)

	t.test("shield: raised in time it turns a heavy blow away as well, too early it does not, and never a kick or an ultimate", function()
		-- raised so many seconds before the blade is live
		local function raised(weapon, move, before)
			local s = stage(weapon, 3.4)
			assert(s.arena:request(s.me, { kind = "Attack", move = move, pitch = 0 }))
			s.run(s.me.machine.action.startup - before)
			assert(s.arena:request(s.him, { kind = "GuardUp", move = "High" }))
			local open = false
			s.run(0.5, function() local a = s.him.machine.action; open = open or (a ~= nil and a.kind == "Stagger") end)
			local parried, into = s.met("Parried"), s.met("Shield")
			s.done()
			return parried, into, open
		end
		local notes = {}
		for _, case in { { "Longsword", "Chop" }, { "Hammer", "Smash" } } do
			local first, last, clean = nil, nil, 0
			for before = 0.02, 0.26, 0.02 do
				local parried, into, open = raised(case[1], case[2], before)
				-- a moment too late it is in the iron already when it is stopped, and he does not stand
				if parried and not into then
					first, last, clean = first or before, before, clean + 1
					expect.truthy(not open, `{case[2]} {before}: he stands`)
				end
			end
			expect.truthy(clean >= 3, `{case[2]} is turned away at {clean} of 13 moments`)
			local parried, into = raised(case[1], case[2], 0.3)
			expect.truthy(not parried and into, `{case[2]}: it goes into a shield that is up already`)
			table.insert(notes, string.format("%s: raised %.2f to %.2f s before it is live", case[2], first, last))
		end
		local shield, longsword = SHIELD, Weapons.get("Longsword")
		expect.truthy(CombatState.holds(shield, longsword, longsword.moves.Chop, true) and not CombatState.holds(shield, longsword, longsword.moves.Chop))
		expect.truthy(not CombatState.holds(shield, longsword, longsword.moves[longsword.ultimate], true), "no ultimate")
		expect.truthy(not CombatState.holds(shield, Weapons.get("Kick"), Weapons.get("Kick").moves.Kick, true), "no kick")
		return table.concat(notes, "; ")
	end)

	t.test("shield: without it, or without the arm, he guards with the spear; the lines of a blade mean the shield", function()
		local LIMBS = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = true }
		local function caps(on, limbs, hand)
			return { alive = true, limbs = limbs or LIMBS, weapon = "Spear", hand = hand or "RightArm", natural = Weapons.natural({ "Kick" }, { Shield = on }) }
		end
		local function guard(c, line)
			local m = CombatState.new()
			local ok = CombatState.request(m, { kind = "GuardUp", move = line }, 0, c)
			return if ok then `{m.action.weapon} {m.action.limb} {m.action.move}` else "none", m
		end
		expect.equal((guard(caps(true))), "Shield LeftArm Front")
		for _, line in { "Left", "Right", "Diagonal", "DiagonalOff", "Backslash", "Slash" } do
			expect.equal((guard(caps(true), line)), "Shield LeftArm Front", line)
		end
		expect.equal((guard(caps(true), "High")), "Shield LeftArm High"); expect.equal((guard(caps(true), "Chop")), "Shield LeftArm High")
		expect.equal((guard(caps(true), "Nonsense")), "none")
		expect.equal((guard(caps(false))), "Spear RightArm Left")
		expect.equal((guard(caps(true, { RightArm = true, RightLeg = true, LeftLeg = true }))), "Spear RightArm Left")
		expect.equal((guard(caps(true, { LeftArm = true, RightLeg = true, LeftLeg = true }, "LeftArm"))), "Spear LeftArm Left", "the arm has to hold the spear")
		local none = caps(true)
		none.weapon, none.hand = nil, nil
		expect.equal((guard(none)), "Shield LeftArm Front", "disarmed he still has it")
		-- it breaks while it is up
		local _, m = guard(caps(true))
		CombatState.update(m, 0.3, caps(true)); expect.equal(m.action.kind, "Guard")
		CombatState.update(m, 0.4, caps(false)); expect.truthy(not m.action or m.action.kind ~= "Guard", "nothing is held up")
		expect.equal((guard({ alive = true, limbs = LIMBS, weapon = "Longsword", hand = "RightArm" })), "Longsword RightArm Left", "others as ever")
	end)

	t.test("shield: over a late line the striker sees at once what the server says a moment later", function()
		if not t.here then
			return "needs the local runner"
		end
		local Net = game:GetService("ReplicatedStorage").VoxelNet
		local Game = require(game:GetService("ServerStorage").UnitTest.Game)
		local Seen = getmetatable(require(Net.Feedback).seen()).__index
		local guess, fact = Seen.guess, Seen.fact
		local shown, said = nil, {}
		Seen.guess = function(self, on, kind)
			local new = guess(self, on, kind)
			shown = shown or (if new then kind else nil)
			return new
		end
		Seen.fact = function(self, swing, on, kind)
			if on then said[kind] = true end
			return fact(self, swing, on, kind)
		end
		local ok, why = pcall(function()
			local P = Game.new(t.here, { up = 0.06, down = 0.06, jitter = 0.01, loss = 0 })
			for _, case in { { "Attack1", true }, { "Attack2", false } } do
				for _, beside in { -0.4, 0.4 } do
					P.place(Vector3.new(0, 0, 6)); P.run(0.3)
					local foe = P.arena:spawn({ kitName = "Sentinel", weapon = "Spear", frame = CFrame.new(Game.CENTRE + Vector3.new(beside, 0, 2.6)) * CFrame.Angles(0, math.pi, 0) })
					P.run(0.4)
					assert(P.arena:request(foe, { kind = "GuardUp" })); P.run(0.4)
					shown = nil; table.clear(said)
					P.client.press(case[1]); P.run(0.9)
					local what = `{case[1]} {beside} beside him: {shown} on the screen`
					if case[2] then
						expect.equal(shown, "Shield", what); expect.truthy(said.Shield and not (said.Armor or said.Flesh), what)
					else
						expect.truthy(shown and shown ~= "Shield" and shown ~= "Blocked", what); expect.truthy(said.Armor or said.Flesh or said.Heavy, what)
					end
					P.arena:remove(foe); P.run(0.4)
				end
			end
			P.stop()
		end)
		Seen.guess, Seen.fact = guess, fact
		assert(ok, why)
	end)
end
