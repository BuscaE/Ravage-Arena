--!nocheck
-- A player in the Ravager's hand, with the real client over a line: the body hangs where the hand is, on the server and on the
-- screen, the capsule goes along and arrives with the throw, and whatever ends it leaves nobody stuck. Outside Studio only.
return function(t)
	local expect, here = t.expect, t.here
	if not here then
		return
	end
	local Game = require(game:GetService("ServerStorage").UnitTest.Game)
	local Locomotion = require(game:GetService("ReplicatedStorage").VoxelCore.Locomotion)
	local Harm = require(game:GetService("ServerStorage").VoxelLab.Harm)
	local FLAT = Vector3.new(1, 0, 1)
	local LINES = { { name = "near", up = 0.02, down = 0.02 }, { name = "slow", up = 0.127, down = 0.121, jitter = 0.03, loss = 0.02 } }

	-- The player at `at`, and a Ravager that has just closed its hand around them, as it looks on both sides.
	local function caught(line, at, yaw)
		local P = Game.new(here, line)
		P.place(at, yaw)
		local own = P.fighter()
		local feet = own.character.now.frame
		P.beast = P.arena:spawn({ kitName = "Ravager", frame = CFrame.lookAt(feet.Position + feet.LookVector * 5.5, feet.Position) })
		P.run(0.5)
		P.arena:request(P.beast, { kind = "Attack", move = "Seize", pitch = 0 })
		expect.truthy(P.run(1.5, function() return own.heldBy ~= nil end), "it has got them")
		P.puts = 0
		return P, own
	end
	local function capsule(P) return P.client.character.HumanoidRootPart.CFrame.Position end
	-- Studs between the feet and the palm that holds them, as drawn.
	local function fromHand(P)
		local world, me = P.client.world, P.own()
		local beast = world.fighters[P.beast.id]
		local held = me.state.held
		return (me.state.frame.Position + Vector3.yAxis * me.state.air - world:gripOf(beast, held.limb).Position).Magnitude
	end

	for _, line in LINES do
		t.test(`grab: over a {line.name} line the body hangs in the hand on the screen as well, flies with the throw, and nobody is put back`, function()
			local P, own = caught(line)
			-- the screen hears of it, and from then on the capsule goes with the hand
			expect.truthy(P.run(1, function() return P.own().state.held ~= nil end), "the screen shows it")
			local worst, highest, jump, last, when = 0, 0, 0, capsule(P), 0
			local since = P.now()
			P.wish = Vector3.new(1, 0, 0) -- legs that kick in the air
			P.run(4, function()
				local me = P.own()
				if not me.state.held then return true end
				if P.now() - since > 0.2 then
					worst = math.max(worst, fromHand(P))
				end
				highest = math.max(highest, me.state.air)
				local at = capsule(P)
				if (at - last).Magnitude > jump then jump, when = (at - last).Magnitude, P.now() - since end
				last = at
				expect.near((at - me.state.frame.Position).Y, 3 + me.state.air, 0.02, "the capsule is where the body is")
				return false
			end)
			P.wish = Vector3.zero
			expect.truthy(highest > 1.5, `{highest} studs off the ground`)
			expect.truthy(worst < 4.2, `{worst} studs from the hand to the feet`)
			local from = P.own().state.frame.Position
			-- thrown: both fly the same way, and lie in the same place
			expect.truthy(P.run(1, function() local a = P.own().state.action; return a ~= nil and a.move == "Thrown" end), "thrown on the screen")
			local screen, server = 0, 0
			P.run(1.6, function()
				screen = math.max(screen, ((P.own().state.frame.Position - from) * FLAT).Magnitude)
				server = math.max(server, ((own.character.now.frame.Position - from) * FLAT).Magnitude)
				return false
			end)
			expect.near(server, Locomotion.THROW.distance, 1.2, "on the server"); expect.near(screen, Locomotion.THROW.distance, 1.2, "on the screen")
			P.run(3)
			expect.equal(P.puts, 0, `put back: {P.bound().guard.why}`)
			local apart = ((capsule(P) - own.character.now.frame.Position) * FLAT).Magnitude
			expect.truthy(apart < 0.3, `{apart} studs between capsule and body afterwards`)
			-- and on their own feet again
			local before = own.character.now.frame.Position
			P.wish = Vector3.new(0, 0, if before.Z > Game.CENTRE.Z then -1 else 1); P.run(1.5)
			expect.truthy((own.character.now.frame.Position - before).Magnitude > 8, "walks again")
			expect.equal(P.puts, 0)
			local note = string.format("%.1f studs up, at most %.1f from palm to feet, %.1f studs in a frame after %.2f s; thrown %.1f, on the screen %.1f", highest, worst, jump, when, server, screen)
			P.stop()
			return note
		end)
	end

	-- In the hand a body turns half round in a tenth of a second, and the way of a throw is told from how it stands: a screen that
	-- was one long frame behind threw the capsule 32 studs away from the body (seen in Studio on a busy machine).
	t.test("grab: however slow the machine, however much gets lost and wherever the camera looks, the capsule flies the way of the body", function()
		local notes = {}
		for i, case in {
			{ frame = 1 / 60, loss = 0, way = 0.02, look = 90 }, { frame = 1 / 15, loss = 0, way = 0.02, look = 180 },
			{ frame = 1 / 8, loss = 0, way = 0.02, look = 90 }, { frame = 1 / 10, loss = 0.3, way = 0.1, look = 180 },
			{ frame = 1 / 30, loss = 0.5, way = 0.1, look = -90 }, { frame = 1 / 20, loss = 0.1, way = 0.1, look = 0 },
		} do
			local P, own = caught({ up = case.way, down = case.way, jitter = 0.02, loss = case.loss, seed = 20 + i })
			P.yaw = math.rad(case.look)
			local random, beside, path, from, to = Random.new(i), 0, {}, nil, nil
			for _ = 1, math.round(6 / case.frame) do
				P.step(case.frame * random:NextNumber(0.7, 1.3))
				local a = own.machine.action
				if a and a.move == "Thrown" and not from then
					from = own.character.now.frame.Position
				end
				to = own.character.now.frame.Position
				local shown = P.own().state.action
				if from and shown and shown.move == "Thrown" and not P.own().state.held then table.insert(path, capsule(P)) end -- the two words may come one after the other
			end
			local name = `frames of {math.round(case.frame * 1000)} ms, {case.loss * 100} % lost, camera {case.look}`
			expect.truthy(from ~= nil and #path > 0, `{name}: thrown on both sides`)
			local line = ((to - from) * FLAT).Unit
			for _, at in path do
				local off = (at - from) * FLAT
				beside = math.max(beside, (off - line * off:Dot(line)).Magnitude)
			end
			local last = ((path[#path] - to) * FLAT).Magnitude
			table.insert(notes, string.format("%d ms, %d %%: %.1f beside, ends %.1f off", case.frame * 1000, case.loss * 100, beside, last))
			expect.truthy(beside < 1, `{name}: {beside} studs beside its way`)
			expect.truthy(last < 3, `{name}: lands {last} studs away`)
			expect.equal(P.puts, 0, `{name}: {P.bound().guard.why}`)
			P.stop()
		end
		return table.concat(notes, "; ")
	end)

	t.test("grab: a wall ends the flight on both sides in the same place", function()
		local P, own = caught(LINES[2], Vector3.new(0, 0, 0), 0)
		-- it looks at them along +Z and throws them that way: a wall 9 studs behind them
		local z = own.character.now.frame.Position.Z + 9
		local wall = { CFrame = CFrame.new(Game.CENTRE.X, Game.CENTRE.Y + 10, z + 1), Size = Vector3.new(60, 20, 2) }
		table.insert(here.walls, wall)
		P.run(6, function() return own.heldBy == nil end)
		P.run(3.5)
		local body, shown = own.character.now.frame.Position, P.own().state.frame.Position
		expect.truthy(body.Z < z - 0.8 and body.Z > z - 4, `stops {z - body.Z} studs before the wall`)
		expect.truthy(((body - shown) * FLAT).Magnitude < 0.5, `{((body - shown) * FLAT).Magnitude} studs apart`)
		expect.equal(P.puts, 0, P.bound().guard.why)
		P.stop()
	end)

	-- Afterwards: free on both sides, on the ground, and able to walk without being put back.
	local function free(P, how)
		local own = P.fighter()
		expect.truthy(own and own == P.bound().fighter, `{how}: has a body`)
		expect.equal(own.heldBy, nil, how); expect.equal(own.character.held, nil, how); expect.equal(own.character.carried, nil, how)
		expect.equal(P.own().state.held, nil, `{how}: free on the screen`)
		expect.near(own.character.now.air, 0, 0.01, how); expect.near(P.own().state.air, 0, 0.05, how)
		P.puts = 0
		local before = own.character.now.frame.Position
		P.wish = Vector3.new(0, 0, if before.Z > Game.CENTRE.Z then -1 else 1); P.run(1.2); P.wish = Vector3.zero
		expect.truthy((own.character.now.frame.Position - before).Magnitude > 6, `{how}: walks`)
		expect.equal(P.puts, 0, `{how}: {P.bound().guard.why}`)
	end
	local function lifted(line)
		local P, own = caught(line)
		expect.truthy(P.run(1.5, function() return own.character.now.air > 2.5 end), "off the ground")
		return P, own
	end

	t.test("grab: whoever dies in the hand leaves it empty, and the next body stands on its own feet", function()
		for _, line in LINES do
			local P, own = lifted(line)
			local neck = own.character.now.frame.Position + Vector3.yAxis * (own.character.now.air + 4.4)
			P.arena:harm(own, { what = "Test", profile = { id = "Bite", kind = "Cut", damage = 900, minSpeed = 0, mass = 1, impulse = 0, stagger = 0, shove = 0 },
				inside = Harm.box(CFrame.new(neck), Vector3.new(4, 0.8, 4)) })
			P.run(0.1)
			expect.equal(own.status.alive, false, "dead"); expect.equal(P.beast.grip, nil, "the hand is empty")
			P.arena:remove(P.beast)
			expect.truthy(P.run(12, function() return P.fighter() ~= nil and P.fighter() ~= own and P.own() ~= nil and P.own().view ~= nil end), "a new body")
			P.run(1)
			free(P, line.name)
			P.stop()
		end
	end)

	t.test("grab: whoever loses the connection in the hand is gone, and the hand is empty", function()
		local P = lifted(LINES[2])
		P.game.leave(P.player)
		P.arena:step(1 / 60)
		expect.equal(P.beast.grip, nil); expect.equal(#P.arena.fighters, 1)
		for _ = 1, 120 do P.arena:step(1 / 60) end
		expect.equal(P.beast.character.held, nil)
		P.stop()
	end)

	t.test("grab: if the one that holds is gone, the body falls to the ground and is free", function()
		for _, line in LINES do
			local P = lifted(line)
			P.arena:remove(P.beast)
			P.run(2)
			free(P, line.name)
			P.stop()
		end
	end)

	t.test("grab: a body that loses its capsule in the hand is dropped where the hand was, not where it was taken", function()
		local P, own = lifted(LINES[1])
		P.player.Character.HumanoidRootPart.Parent = nil -- a client can do that
		P.run(0.1)
		local from = own.character.now.frame.Position
		P.arena:remove(P.beast)
		local far = 0
		P.run(1.2, function() far = math.max(far, ((own.character.now.frame.Position - from) * FLAT).Magnitude); return false end)
		expect.truthy(far < 0.1, `{far} studs aside`); expect.near(own.character.now.air, 0, 0.01, "on the ground")
		expect.truthy(P.run(12, function() return P.player.Character ~= nil and P.player.Character:FindFirstChild("HumanoidRootPart") ~= nil end), "a new capsule")
		P.run(1)
		expect.equal(P.fighter(), own, "round the same body")
		free(P, "recased")
		P.stop()
	end)
end
