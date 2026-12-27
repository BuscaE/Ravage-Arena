--!native
-- A blow or a guard is on the screen the moment the player presses. When the server then says no, it is drawn back: neither the body on
-- the screen nor the capsule under it may jump, and nothing the player does next has to wait for it.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Core = ReplicatedStorage.VoxelCore
	local Wire = require(game:GetService("ServerStorage").UnitTest.Wire)
	local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
	local CombatState = require(Core.CombatState)
	local Kit = require(Core.Kit)
	local expect = t.expect

	local FRAME = 1 / 60

	local function player(latency)
		local P = Wire.player(latency, {
			place = function() return CFrame.identity end, kit = Kit.get,
			spawn = function(_, frame) return { kitName = "Player", frame = frame, weapon = "Longsword" } end,
		})
		P.run(0.5)
		function P.own() return P.world.fighters[P.fighter.id] end
		function P.guard()
			return P.world:raise(0, P.S.clock, P.press({ kind = "GuardUp", move = 0, pitch = 0 }))
		end
		function P.letGo()
			P.press({ kind = "GuardDown", move = 0, pitch = 0 })
			P.world:lower(P.S.clock)
		end
		function P.strike(move)
			local seq = P.press({ kind = "Attack", move = table.find(Protocol.MOVES, move), pitch = 0 })
			return P.world:predict(move, 0, P.S.clock, seq)
		end
		-- Where the end of a limb is drawn.
		function P.tip(name)
			local f = P.own()
			local limb = f.kit.limbs[name]
			return (f.corner * f.poses[limb.tail or limb.lower] * CFrame.new(limb.tip * f.kit.unit)).Position
		end
		return P
	end

	-- One blow, or the guard; hit: seconds after the press at which something staggers the body on the server; letGo: when the
	-- guard is let go. Returns how far the limb and the capsule went in one frame at most, and what was shown.
	local function watch(move, name, latency, hit, letGo)
		local P = player(latency)
		expect.truthy(if move == "Guard" then P.guard() else P.strike(move), `{move} is shown at once`)
		local last, limb, capsule, shown, since = P.tip(name), 0, 0, {}, 0
		while since < 1.3 do
			if hit and since >= hit then
				CombatState.interrupt(P.fighter.machine, { kind = "Hit", duration = 0.4, yaw = 0 }, P.S.arena.clock)
				hit = nil
			end
			if letGo and since >= letGo then
				P.letGo()
				letGo = nil
			end
			local before = P.position
			P.step()
			since += FRAME
			local at, a = P.tip(name), P.own().state.action
			limb, capsule = math.max(limb, (at - last).Magnitude), math.max(capsule, (P.position - before).Magnitude)
			last = at
			local what = if a then `{a.kind} {a.move or "Hit"}` else "nothing"
			if shown[#shown] ~= what then table.insert(shown, what) end
		end
		local apart = (P.fighter.character.now.frame.Position - P.position).Magnitude
		P.S.destroy()
		return { limb = limb, capsule = capsule, shown = table.concat(shown, ", "), apart = apart, refusals = P.refusals }
	end

	t.test("refused: a blow the server did not let begin is drawn back without a jump, at every latency", function()
		local notes = {}
		for _, case in { { "Kick", "RightLeg" }, { "Slash", "RightArm" } } do
			local move, name = case[1], case[2]
			local usual = watch(move, name, 0.06)
			expect.equal(#usual.refusals, 0); expect.equal(usual.shown, `Attack {move}, nothing`)
			for _, latency in { 0.03, 0.06, 0.12 } do
				local r = watch(move, name, latency, latency / 2) -- hit just before the request is there
				local what = `{move}, {latency * 1000} ms`
				expect.equal(r.refusals[1], "staggered", what); expect.equal(#r.refusals, 1, what)
				expect.equal(r.shown, `Attack {move}, Stagger Feint, Stagger Hit, nothing`, what)
				expect.truthy(r.limb <= usual.limb + 0.01, `{what}: the limb went {r.limb} studs in a frame, in the blow itself {usual.limb}`)
				expect.truthy(r.capsule <= usual.capsule + 0.01, `{what}: the capsule went {r.capsule} studs in a frame, in the blow itself {usual.capsule}`)
				expect.near(r.apart, 0, 0.05, `{what}: client and server have it in the same place`)
				table.insert(notes, string.format("%s %.2f of %.2f", what, r.limb, usual.limb))
			end
		end
		return table.concat(notes, "; ")
	end)

	t.test("refused: a guard the server did not let begin is drawn back the same way, held or already let go", function()
		local notes = {}
		for _, letGo in { false, 0.05 } do
			local usual = watch("Guard", "RightArm", 0.06, nil, letGo or 0.6)
			expect.equal(#usual.refusals, 0)
			for _, latency in { 0.03, 0.06, 0.12 } do
				local r = watch("Guard", "RightArm", latency, latency / 2, letGo)
				local what = `{if letGo then "let go" else "held"}, {latency * 1000} ms`
				expect.truthy(#r.refusals >= 1, what) -- letting go of it is refused as well
				-- a short tap is down again before a slow answer is there: then there is nothing to draw back
				expect.truthy(string.find(r.shown, "^Guard %a+, Stagger Feint, Stagger Hit, nothing$")
					or (letGo and latency == 0.12 and string.find(r.shown, "^Guard %a+, nothing, Stagger Hit, nothing$")), `{what}: {r.shown}`)
				expect.truthy(r.limb <= math.max(usual.limb, 1) + 0.01, `{what}: the hand went {r.limb} studs in a frame, in the guard itself {usual.limb}`)
				expect.near(r.apart, 0, 0.05, what)
				table.insert(notes, string.format("%s %.2f of %.2f", what, r.limb, usual.limb))
			end
		end
		return table.concat(notes, "; ")
	end)

	t.test("refused: a guard out of a blow's recovery is drawn back, and the next blow waits as long as the server does", function()
		local P = player(0.06)
		expect.truthy(P.strike("Slash"))
		local blow = P.own().state.action
		repeat P.step() until P.S.clock - P.own().startTime > blow.startup and CombatState.rollable(P.own().state.action, P.S.clock - P.own().startTime)
		local ends = P.own().startTime + P.own().state.action.duration
		expect.truthy(not P.world:raise(0, P.S.clock, 89), "the server would refuse it")
		P.world.trip = 1 -- it takes its line for far slower than it is, so that the blow would be over by then
		expect.truthy(P.world:raise(0, P.S.clock, 90)); P.run(0.05)
		local last = P.tip("RightArm")
		P.world:receive({ type = "refused", seq = 90, reason = "busy" })
		expect.equal(P.own().state.action.move, "Feint")
		local most = 0
		while P.S.clock < ends - FRAME do
			expect.truthy(not P.world:predict("Slash", 0, P.S.clock, 91), "the server is not ready")
			P.step()
			most, last = math.max(most, (P.tip("RightArm") - last).Magnitude), P.tip("RightArm")
		end
		P.run(0.05)
		expect.equal(P.own().state.action.move, "Slash", "and then it begins, as the server would have it")
		expect.near(P.own().startTime, ends, 0.02)
		expect.truthy(most < 1.2, `{most} studs in a frame after {blow.move}`)
		P.S.destroy()
		return string.format("%.2f studs in a frame at most", most)
	end)

	t.test("refused: a guard out of a windup: the blow the server never gave up is on the screen again", function()
		local P = player(0.06)
		expect.truthy(P.strike("Slash"))
		repeat P.step() until not P.own().predicted -- the server has said yes
		local blow, since = P.own().state.action, P.own().startTime
		expect.truthy(P.S.clock - since < blow.startup)
		if P.world:raise(0, P.S.clock, 90) then
			P.S.clock += FRAME; P.world:render(P.S.clock)
			expect.equal(P.own().state.action.kind, "Guard")
			P.world:receive({ type = "refused", seq = 90, reason = "busy" })
			expect.equal(P.own().state.action, blow); expect.near(P.own().startTime, since, 1e-6)
		else
			error("too late to give it up: the case is not tested")
		end
		P.S.destroy()
	end)

	t.test("refused: while it is drawn back the next blow, a roll and a guard begin at once; an old end cuts nothing", function()
		local function backing()
			local P = player(0.06)
			expect.truthy(P.strike("Kick")); P.run(0.1)
			P.world:receive({ type = "refused", seq = P.seq, reason = "staggered" })
			local a = P.own().state.action
			expect.equal(a.kind, "Stagger"); expect.equal(a.move, "Feint"); expect.equal(a.from.move, "Kick")
			P.world:receive({ type = "action", id = P.fighter.id, time = P.S.clock, startTime = P.S.clock })
			expect.equal(P.own().state.action, a, "the end of something earlier")
			return P
		end
		for what, start in {
			Slash = function(P) return P.world:predict("Slash", 0, P.S.clock, 90) end,
			Roll = function(P) return P.world:roll(0, P.S.clock, 90) end,
			Guard = function(P) return P.world:raise(0, P.S.clock, 90) end,
		} do
			local P = backing()
			expect.truthy(start(P), what)
			local a = P.own().state.action
			expect.equal(if what == "Slash" then a.move else a.kind, what)
			expect.equal(a.from.move, "Feint", `{what} comes out of the pose that is on the screen`)
			P.S.destroy()
		end
		local P = backing()
		for _ = 1, 12 do P.S.clock += FRAME; P.world:render(P.S.clock) end
		expect.equal(P.own().state.action, nil, "and it ends by itself")
		P.S.destroy()
	end)

	t.test("refused: what the server does to the body meanwhile starts from the pose shown, but a throw, a fall and a death keep their time", function()
		for _, case in {
			{ kind = "Stagger", duration = 0.4 }, { kind = "Stagger", move = "Knockdown", duration = 1.3 },
			{ kind = "Stagger", move = "Thrown", duration = 0.9 }, { kind = "Stagger", move = "Dropped", duration = 0.3 },
			{ kind = "Stagger", move = "Falling", duration = 5 }, { kind = "Death", duration = 2 },
		} :: { any } do
			local P = player(0.06)
			expect.truthy(P.strike("Kick")); P.run(0.1)
			P.world:receive({ type = "refused", seq = P.seq, reason = "staggered" })
			local what, since = case.move or case.kind, P.S.clock - 0.2
			local served = table.clone(case)
			served.id, served.weapon, served.limb, served.pitch, served.startup, served.yaw = 77, "Longsword", "RightArm", 0, 0, 0
			local f = P.own()
			f.actions = { { type = "action", id = P.fighter.id, time = since, startTime = since, action = served } }
			P.S.clock += FRAME; P.world:render(P.S.clock)
			local a = f.state.action
			expect.equal(a.id, 77, what)
			local grounded = case.kind == "Stagger" and (not case.move or case.move == "Knockdown")
			expect.equal(a.from ~= nil, grounded, `{what}: out of the kick`)
			expect.truthy(a == served or grounded, `{what}: as the server has it`)
			if grounded then
				expect.near(f.state.actionT, 0, 1e-6, what)
				expect.truthy(f.startTime + a.duration <= since + 0.2 + case.duration, `{what}: not longer than the server's`)
			end
			P.S.destroy()
		end
	end)

	t.test("refused: a blow nobody answers is drawn back too", function()
		local P = player(0.06)
		expect.truthy(P.world:predict("Kick", 0, P.S.clock, 90)) -- never sent
		local last, limb, seen = P.tip("RightLeg"), 0, false
		for _ = 1, 90 do
			P.step()
			local at, a = P.tip("RightLeg"), P.own().state.action
			limb, last = math.max(limb, (at - last).Magnitude), at
			seen = seen or (a ~= nil and a.move == "Feint")
		end
		expect.truthy(seen); expect.equal(P.own().state.action, nil)
		expect.truthy(limb < 0.8, `{limb} studs in a frame`)
		P.S.destroy()
	end)
end
