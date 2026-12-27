--!native
-- The dangers of an arena on real bodies: whom they meet, once in every round, what is left of men and monsters, how a pillar is
-- brought down and which way it goes, what can be asked about danger, and what all of it costs.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
	local Kit = require(Core.Kit)
	local Arena = require(Lab.Arena)
	local Hazards = require(Lab.Hazards.Hazards)
	local Trap = require(Lab.Hazards.Trap)
	local World = require(Lab.World)
	local Support = require(script.Parent.Parent.Support)
	local expect = t.expect
	local DT = 1 / 60
	local PITCH = -0.1 -- the camera looks slightly down
	local FIELD, PILLAR = Vector3.new(8, 2.6, 8), Vector3.new(5.4, 16.2, 5.4)

	local function spikes(at, more)
		local s = { id = "s", kind = "Spikes", at = at or CFrame.identity, size = FIELD }
		for key, value in more or {} do s[key] = value end
		return s
	end
	local function pillar(at, more)
		local s = { id = "p", kind = "FallingPillar", at = at or CFrame.identity, size = PILLAR }
		for key, value in more or {} do s[key] = value end
		return s
	end

	-- traps, and bodies as { kit, frame }.
	local function stage(traps, bodies, center)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local s = { now = 0, bodies = {}, lost = {}, died = {}, impacts = {}, folder = folder }
		s.arena = Arena.new(folder, { looseCubes = false })
		s.hazards = Hazards.new(s.arena, { now = function() return s.now end })
		s.hazards:start({ configuration = { traps = traps }, center = center or CFrame.identity })
		for i, b in bodies or {} do
			local f = s.arena:spawn({ kit = Kit.get(b[1]), frame = b[2] })
			s.bodies[i], s.lost[f] = f, 0
		end
		s.arena.listener = {
			damaged = function(f, cells) s.lost[f] += #cells end,
			died = function(f, cause, by, what) s.died[f] = { cause = cause, by = by, what = what } end,
			impact = function(e) table.insert(s.impacts, e); s.hazards:struck(e) end,
		}
		s.arena:step(DT)
		-- idle: nothing but the clock of the traps goes on
		function s.run(seconds, each, idle)
			for _ = 1, math.round(seconds / DT) do
				s.now += DT
				if each then each() end
				s.hazards:step()
				if not idle then s.arena:step(DT) end
			end
		end
		function s.untilState(trap, state) while trap.state ~= state do s.run(DT, nil, true) end end
		function s.done() s.hazards:clear(); s.arena:clear(); folder:Destroy() end
		return s
	end
	local function whole(s, f, before)
		Support.check(s.arena.world, before)
		expect.equal(f.character.structure.grid.count + s.lost[f], before[f] or f.character.structure.grid.count + s.lost[f])
	end
	local function heavy(at, way) return { kind = "Wall", point = at, direction = way, power = 0.8, by = nil } end

	t.test("spikes: whoever stands on them is met once in a round, and again in the next; nobody beside them", function()
		local s = stage({ spikes() }, { { "Colossus", CFrame.identity }, { "Player", CFrame.new(6.2, 0, 0) } })
		local trap, giant, man = s.hazards.traps[1], s.bodies[1], s.bodies[2]
		s.untilState(trap, "Activation")
		expect.equal(s.lost[giant], 0, "the warning costs nothing")
		s.untilState(trap, "Active")
		s.run(0.1)
		local first = s.lost[giant]
		expect.truthy(first > 0)
		s.run(1.4)
		expect.equal(s.lost[giant], first, "once")
		s.untilState(trap, "Warning")
		s.untilState(trap, "Active")
		s.run(0.2)
		expect.truthy(s.lost[giant] > first, "the next round")
		expect.equal(s.lost[man], 0, "beside them"); expect.equal(trap.round, 2)
		s.done()
		return `{first}, then {s.lost[giant] - first} voxels`
	end)

	t.test("spikes: whoever walks into them while they stand is met too, and a player who is already out of there is not", function()
		local s = stage({ spikes() }, { { "Player", CFrame.new(0, 0, 6.5) }, { "Player", CFrame.new(0, 0, 0) } })
		local walker, late = s.bodies[1], s.bodies[2]
		late.rtt = 0.12
		s.untilState(s.hazards.traps[1], "Active")
		s.run(0.05)
		expect.equal(s.lost[late], 0, "its player may have left long ago")
		late.character.drive = function() return CFrame.new(20, 0, 0), 0 end
		s.run(0.3)
		expect.equal(s.lost[late], 0); expect.equal(s.lost[walker], 0)
		walker.character.drive = function() return CFrame.new(0, 0, 2), 0 end
		s.run(0.2)
		expect.truthy(s.lost[walker] > 0, "it ran into them")
		s.done()
	end)

	t.test("spikes: what they leave of a man and of monsters", function()
		local out = {}
		for _, kit in { "Player", "Brute", "Stalker", "Ravager", "Colossus" } do
			local s = stage({ spikes() }, { { kit, CFrame.new(0.3, 0, 0.2) * CFrame.Angles(0, 0.4, 0) } })
			local f = s.bodies[1]
			local before = f.character.structure.grid.count
			s.untilState(s.hazards.traps[1], "Active")
			s.run(0.3)
			local lost = before - f.character.structure.grid.count
			expect.truthy(lost > 5, `{kit} {lost}`)
			expect.truthy(lost < before / 2, `{kit} {lost}`)
			if kit == "Colossus" or kit == "Ravager" then expect.equal(f.status.alive, true, kit) end
			table.insert(out, `{kit} {lost} of {before} {if f.status.alive then f.status.legs .. " legs" else f.status.cause}`)
			s.done()
		end
		return table.concat(out, ", ")
	end)

	t.test("pillar: light blows hardly count, two heavy ones bring it down, away from them", function()
		for i, way in { Vector3.new(0, 0, -1), Vector3.new(1, 0, 0.3), Vector3.new(-0.2, 0, 1), Vector3.new(-1, 0, 0) } do
			local center = CFrame.new(100, 5, 0) * CFrame.Angles(0, 0.7, 0)
			local s = stage({ pillar() }, {}, center)
			local trap = s.hazards.traps[1]
			local world = center:VectorToWorldSpace(way)
			local at = center * (Vector3.new(0, 3, 0) - way.Unit * 2.7)
			for _ = 1, 4 do s.hazards:struck({ kind = "Wall", point = at, direction = world, power = 0.4 }) end
			expect.truthy(trap.strength > 0.8, `{trap.strength}`)
			s.hazards:struck({ kind = "Clash", point = at, direction = world, power = 1 })
			s.hazards:struck(heavy(at + Vector3.new(0, 0, 12), world))
			expect.truthy(trap.strength > 0.8, "another kind, another place")
			s.hazards:struck(heavy(at, world))
			expect.equal(trap.began, nil)
			s.hazards:struck(heavy(at, world))
			expect.truthy(trap.began, "it breaks")
			local area = trap:areas()[1]
			local fell = (area.at.Position - center.Position).Unit
			expect.truthy(fell:Dot(world.Unit) > 0.7, `{i}: {fell} for {world}`)
			s.done()
		end
	end)

	t.test("pillar: it lands on no other danger if there is another way, and what is under it stays quiet until it is cleared away", function()
		local s = stage({ pillar(), spikes(CFrame.new(0, 0, -10)) })
		local trap = s.hazards.traps[1]
		for _ = 1, 2 do s.hazards:struck(heavy(Vector3.new(0.5, 3, 2.7), Vector3.new(0.3, 0, -1))) end
		expect.equal(trap.heading, 270, "to the side the blow leans to")
		s.done()

		s = stage({ pillar(), spikes(CFrame.new(0, 0, -10)), spikes(CFrame.new(-10, 0, 0)), spikes(CFrame.new(10, 0, 0)), spikes(CFrame.new(0, 0, 10)) })
		trap = s.hazards.traps[1]
		for _ = 1, 2 do s.hazards:struck(heavy(Vector3.new(0, 3, 2.7), Vector3.new(0, 0, -1))) end
		expect.equal(trap.heading, 0)
		s.run(12, nil, true)
		expect.equal(s.hazards.traps[2].round, 0, "under the rubble"); expect.truthy(s.hazards.traps[3].round > 0, "beside it")
		s.hazards:mend()
		s.run(12, nil, true)
		expect.truthy(s.hazards.traps[2].round > 0); expect.equal(trap.gone, true)
		s.hazards:struck(heavy(Vector3.new(0, 3, 2.7), Vector3.new(0, 0, -1)))
		expect.equal(trap.began, nil, "there is none any more")
		s.done()
	end)

	t.test("pillar: it crushes who is under it, not who stands beside it or behind, and whoever broke it has the credit", function()
		local s = stage({ pillar() }, { { "Player", CFrame.new(0, 0, -10) }, { "Player", CFrame.new(6, 0, -10) }, { "Brute", CFrame.new(0, 0, 5) } })
		local under, beside, by = s.bodies[1], s.bodies[2], s.bodies[3]
		for _ = 1, 2 do s.hazards:struck({ kind = "Wall", point = Vector3.new(0, 3, 2.7), direction = Vector3.new(0, 0, -1), power = 0.8, by = by.id }) end
		s.run(1)
		expect.equal(s.lost[under], 0, "it still leans")
		s.run(2)
		expect.equal(under.status.alive, false); expect.equal(s.lost[beside] + s.lost[by], 0)
		expect.equal(s.died[under].what, "FallingPillar"); expect.equal(s.died[under].by, by)
		s.done()
		return `{s.lost[under]} voxels`
	end)

	t.test("pillar: what it leaves of monsters", function()
		local out = {}
		for _, kit in { "Brute", "Stalker", "Ravager", "Colossus" } do
			local s = stage({ pillar() }, { { kit, CFrame.new(0.5, 0, -11) } })
			local f = s.bodies[1]
			local before = f.character.structure.grid.count
			for _ = 1, 2 do s.hazards:struck(heavy(Vector3.new(0, 3, 2.7), Vector3.new(0, 0, -1))) end
			s.run(1.1, nil, true); s.run(1.5)
			local lost = before - f.character.structure.grid.count
			expect.truthy(lost > 40, `{kit} {lost}`)
			if kit == "Colossus" then expect.equal(f.status.alive, true) end
			table.insert(out, `{kit} {lost} of {before} {if f.status.alive then "lives" else f.status.cause}`)
			s.done()
		end
		return table.concat(out, ", ")
	end)

	t.test("stone: it crushes who stands under it and nobody at the rim", function()
		local out = {}
		for _, kit in { "Player", "Brute", "Stalker", "Ravager", "Colossus" } do
			local s = stage({ { id = "f", kind = "FallingStone", at = CFrame.identity, size = Vector3.new(7, 7, 7) } }, { { kit, CFrame.new(0.4, 0, 0.3) }, { "Player", CFrame.new(5, 0, 0) } })
			local f, near = s.bodies[1], s.bodies[2]
			local before = f.character.structure.grid.count
			s.untilState(s.hazards.traps[1], "Activation")
			s.run(1.3)
			local lost = before - f.character.structure.grid.count
			expect.truthy(lost > 40, `{kit} {lost}`); expect.equal(s.lost[near], 0)
			if kit == "Player" then expect.equal(f.status.alive, false) elseif kit == "Colossus" then expect.equal(f.status.alive, true) end
			table.insert(out, `{kit} {lost} of {before} {if f.status.alive then "lives" else f.status.cause}`)
			s.done()
		end
		return table.concat(out, ", ")
	end)

	local HURLED = Vector3.new(7, 7, 7)
	-- It comes over the head of whoever stands before the sign, on the side of the engine.
	t.test("cast: a stone comes once, at a place known only now, meets whoever is in the sign and nobody around it, and is gone", function()
		local out = {}
		for _, kit in { "Player", "Ravager", "Colossus" } do
			local around = {}
			for i = 1, 4 do around[i] = { "Player", CFrame.Angles(0, (i - 1) * math.pi / 2, 0) * CFrame.new(0, 0, -5) } end
			local at = CFrame.new(20, 0, 8) * CFrame.Angles(0, 0.7, 0)
			for _, b in around do b[2] = at * b[2] end
			local s = stage({ spikes() }, { { kit, at * CFrame.new(0.4, 0, 0.3) }, table.unpack(around) })
			local h, f = s.hazards, s.bodies[1]
			local marks, before = {}, f.character.structure.grid.count
			h.place.danger = function(_, id, areas) table.insert(marks, if areas then `{id} {#areas}` else `{id} over`) end
			s.run(1)
			local trap = h:cast({ id = "Shot1", kind = "HurledStone", at = at, size = HURLED })
			expect.truthy(trap and trap.began == s.now, "at once")
			expect.near(h:danger(at.Position, 1, 3).due, trap.times.Warning + 0.85 * trap.times.Activation, 1e-6)
			expect.equal(pcall(h.cast, h, { id = "Shot1", kind = "HurledStone", at = at, size = HURLED }), false, "one of a name")
			s.run(trap.times.Warning - 2 * DT)
			expect.equal(s.lost[f], 0, "the warning costs nothing")
			s.run(1.2)
			local lost = before - f.character.structure.grid.count
			expect.truthy(lost > 40, `{kit} {lost}`)
			if kit == "Player" then
				expect.equal(f.status.alive, false)
				for i = 2, 5 do expect.equal(s.lost[s.bodies[i]], 0, `{i} stood beside it`) end
			end
			s.run(4)
			expect.equal(#h.traps, 1); expect.equal(h:danger(at.Position, 1, 3), nil)
			expect.equal(marks[1], "Shot1 1"); expect.truthy(table.find(marks, "Shot1 over"))
			table.insert(out, `{kit} {lost} of {before} {if f.status.alive then "lives" else f.status.cause}`)
			s.done()
		end
		return table.concat(out, ", ")
	end)

	t.test("cast: none while they sleep, but one on its way still lands; a new arena knows nothing of it", function()
		local s = stage({ spikes() }, {})
		local h, shot = s.hazards, 0
		local function cast() shot += 1; return h:cast({ id = `Shot{shot}`, kind = "HurledStone", at = CFrame.new(20, 0, 0), size = HURLED }) end
		local first = cast()
		s.run(0.5, nil, true)
		h:sleep()
		expect.equal(cast(), nil)
		s.untilState(first, "Active")
		s.run(5, nil, true)
		expect.equal(#h.traps, 1)
		h:wake()
		expect.truthy(cast()); expect.truthy(cast(), "two at a time, if somebody wants that")
		h:sleep()
		h:start({ configuration = { traps = {} }, center = CFrame.identity })
		expect.equal(#h.traps, 0); expect.truthy(cast(), "awake again")
		h:clear()
		expect.equal(cast(), nil, "there is no arena")
		s.done()
	end)

	t.test("cast: it is heard and seen from its first moment on, comes over from its front, and leaves nothing", function()
		local HazardView = require(game:GetService("StarterPlayer").StarterPlayerScripts.HazardView)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local model = Instance.new("Model"); model.Parent = folder
		local now = 100
		local arena = Arena.new(folder, { looseCubes = false })
		local h = Hazards.new(arena, { now = function() return now end })
		h:start({ configuration = { traps = {} }, center = CFrame.new(0, 10, 0), model = model })
		local heard = {}
		local view = HazardView.new({ burst = function() end, ring = function() end }, { play = function(_, name) table.insert(heard, name) end }, function() return model.Hazards:GetChildren() end)
		view:frame(now)
		now += 1.01 -- the next look
		local at = CFrame.new(6, 10, 0) * CFrame.Angles(0, 0.5, 0)
		local trap = h:cast({ id = "Shot1", kind = "HurledStone", at = CFrame.new(6, 0, 0) * CFrame.Angles(0, 0.5, 0), size = HURLED })
		local piece = model.Hazards:GetChildren()[1]
		view:frame(now)
		expect.truthy(#heard > 0, "the warning is heard at once")
		expect.truthy(piece.Sign.Fill:GetChildren()[1].Material == Enum.Material.Neon, "and its sign is lit")
		local block, shard = piece.Stone.Block, piece.Shards.Shard1
		expect.equal(block.Transparency, 1)
		local first, low
		while #h.traps > 0 do
			now += DT; h:step(); view:frame(now)
			if trap.state == "Activation" then
				expect.equal(block.Transparency, 0)
				first, low = first or at:PointToObjectSpace(block.CFrame.Position), at:PointToObjectSpace(block.CFrame.Position)
				if low.Y < 6 then expect.truthy(math.abs(low.Z) < 0.6, `from above: {low}`) end
			elseif trap.state == "Deactivation" and shard.Parent then
				expect.equal(block.Transparency, 1); expect.equal(shard.Transparency, 0)
			end
		end
		expect.truthy(first.Y > 40 and first.Z < -40, `out of its front: {first}`); expect.truthy(low.Y < 6, `{low}`)
		expect.equal(#model.Hazards:GetChildren(), 0)
		view:frame(now + DT)
		h:clear(); arena:clear(); folder:Destroy()
	end)

	t.test("gate: it tears whoever stands on it a little and throws them to their side; a giant as well, who does not hold it down", function()
		local grille = { id = "g", kind = "RingGate", at = CFrame.identity, size = Vector3.new(16, 8, 1.6) }
		local s = stage({ grille }, { { "Player", CFrame.new(1, 0, 0.3) }, { "Brute", CFrame.new(-4, 0, -0.4) }, { "Player", CFrame.new(4, 0, 4) } })
		local a, b, far = s.bodies[1], s.bodies[2], s.bodies[3]
		s.untilState(s.hazards.traps[1], "Activation")
		s.run(1)
		expect.truthy(s.lost[a] > 5 and s.lost[a] <= 90 and a.status.alive, `{s.lost[a]}`)
		expect.truthy(s.lost[b] > 5 and b.status.alive, `{s.lost[b]}`); expect.equal(s.lost[far], 0)
		local za, zb = a.character.now.frame.Position.Z, b.character.now.frame.Position.Z
		expect.truthy(za > 1.9 and zb < -1.9, `{za}, {zb}: clear of it`)
		local out = `{s.lost[a]} and {s.lost[b]} voxels, thrown to {za} and {zb}`
		s.done()
		for _, kit in { "Ravager", "Colossus" } do
			s = stage({ grille }, { { kit, CFrame.new(0.5, 0, 0.3) } })
			local f = s.bodies[1]
			s.untilState(s.hazards.traps[1], "Activation"); expect.equal(s.hazards.traps[1].round, 1)
			s.run(1)
			local z = f.character.now.frame.Position.Z
			expect.truthy(z > 2.5 and s.lost[f] > 5 and f.status.alive and f.status.legs == 2, `{kit} at {z}, lost {s.lost[f]}`)
			out ..= `, {kit} {s.lost[f]} to {z}`
			s.done()
		end
		return out
	end)

	-- What a danger of the Underground does to somebody in it, and to somebody beside it.
	local function under(kind, size, kit, at, beside, seconds)
		local s = stage({ { id = "u", kind = kind, at = CFrame.identity, size = size } }, { { kit, CFrame.new(at) }, { "Player", CFrame.new(beside) } })
		local f, near, trap = s.bodies[1], s.bodies[2], s.hazards.traps[1]
		local before = f.character.structure.grid.count
		s.untilState(trap, "Activation")
		s.run(seconds)
		local r = { lost = before - f.character.structure.grid.count, of = before, alive = f.status.alive, at = f.character.now.frame.Position, says = "", stats = f.status, grid = f.character.structure.grid, action = f.machine.action }
		expect.equal(s.lost[near], 0, `{kind}: beside it`)
		r.says = `{kit} {r.lost} of {before}{if r.alive then "" else " " .. tostring(f.status.cause)}`
		s.done()
		return r
	end
	t.test("press: nothing is left of who stands on its plate, and it does not try to bend a giant", function()
		local size = Vector3.new(9, 9, 9)
		local man = under("Press", size, "Player", Vector3.new(0.5, 0, 0.4), Vector3.new(6.7, 0, 0), 0.9)
		expect.equal(man.alive, false); expect.truthy(man.lost > 0.9 * man.of, man.says)
		local brute = under("Press", size, "Brute", Vector3.new(0.5, 0, 0.4), Vector3.new(6.7, 0, 0), 0.9)
		expect.equal(brute.alive, false, "plates do not help")
		local s = stage({ { id = "u", kind = "Press", at = CFrame.identity, size = size } }, { { "Colossus", CFrame.identity } })
		s.run(12, nil, true)
		expect.equal(s.hazards.traps[1].round, 0)
		s.done()
		return `{man.says}, {brute.says}`
	end)

	t.test("high press: a man dies of it at the same moment as in a low one, a Ravager too; on a Colossus it comes to rest, and he lives until the next", function()
		local HIGH = Vector3.new(9, 18.5, 9)
		-- seconds from the first sign until it has a man, by the way of the head: a man is 5.4 high
		local function until_(kind, high)
			local times = require(Lab.Hazards.Kinds[kind]).times
			return HazardMotion.comes(kind, times, 1 - 5.4 / high)
		end
		local low, new = until_("Press", 9), until_("HighPress", HIGH.Y)
		expect.near(new, low, 0.02, "as fair as before")
		local out = { string.format("%.2f and %.2f s", low, new) }
		for _, kit in { "Player", "Brute", "Stalker", "Ravager" } do
			local r = under("HighPress", HIGH, kit, Vector3.new(0.5, 0, 0.4), Vector3.new(6.7, 0, 0), 0.9)
			expect.equal(r.alive, false, r.says); expect.truthy(r.lost > 0.9 * r.of, r.says)
		end
		for _, x in { 0, 3, 5.5 } do -- from the middle until more than half of him is beside it
			local s = stage({ { id = "u", kind = "HighPress", at = CFrame.identity, size = HIGH } }, { { "Colossus", CFrame.new(x, 0, 0.4) }, { "Player", CFrame.new(-3.5, 0, 3.5) } })
			local f, small, trap = s.bodies[1], s.bodies[2], s.hazards.traps[1]
			small.character.drive = function() return CFrame.new(if trap.state == "Activation" then -3.5 else -30, 0, 3.5), 0 end
			local low_ = math.huge
			s.untilState(trap, "Activation"); expect.equal(trap.round, 1, "it comes down on him")
			s.run(0.33, function() low_ = math.min(low_, HIGH.Y * (1 - trap:share(s.now))) end)
			local stands = HIGH.Y * (1 - trap.held)
			expect.truthy(stands > 10.5 and stands < 13, `it stands at {stands}`); expect.near(low_, stands, 0.05, "and goes no deeper")
			expect.equal(#trap.kind.solid(trap), 0); expect.equal(s.lost[small], 0, "whoever stands beside him under it")
			expect.truthy(f.status.alive and f.status.legs == 2 and s.lost[f] > 100, `{x}: {s.lost[f]}, {f.status.cause}`)
			expect.equal(f.machine.action and f.machine.action.kind, "Stagger", "it staggers him")
			table.insert(out, string.format("Colossus at %d: %d of %d, it stands at %.1f", x, s.lost[f], f.character.structure.grid.count + s.lost[f], stands))
			s.untilState(trap, "Cooldown"); expect.equal(trap:share(s.now), 0, "up again")
			if x == 0 then
				s.untilState(trap, "Activation"); s.run(0.9)
				expect.equal(f.status.alive, false, "the second one")
			end
			s.done()
		end
		return table.concat(out, ", ")
	end)

	t.test("crusher: it hurts and throws, away from its wall", function()
		local out = {}
		for _, kit in { "Player", "Brute", "Ravager", "Colossus" } do
			local r = under("Crusher", Vector3.new(8, 6, 9), kit, Vector3.new(0.5, 0, 3), Vector3.new(6, 0, 2), 0.9)
			expect.truthy(r.alive and r.lost > 20, r.says)
			expect.truthy(r.at.Z < (if kit == "Player" or kit == "Brute" then -2 else 2.9), `{kit} at {r.at}`)
			table.insert(out, `{r.says} to {math.round(r.at.Z * 10) / 10}`)
		end
		return table.concat(out, ", ")
	end)

	t.test("bulkhead: it kills a man at the same moment as a low one; a giant holds it up, and it goes up again", function()
		local DOOR, FALLS = Vector3.new(14, 8, 1.6), 18
		local kind = require(Lab.Hazards.Kinds.Bulkhead)
		expect.near(HazardMotion.comes("Bulkhead", kind.times, 1 - 5.4 / FALLS), 1.52, 0.01, "as when it hung at 8 studs")
		local out = {}
		for _, kit in { "Player", "Brute", "Stalker" } do
			local r = under("Bulkhead", DOOR, kit, Vector3.new(0.5, 0, 0.2), Vector3.new(0, 0, 4), 0.9)
			expect.equal(r.alive, false, r.says)
			table.insert(out, r.says)
		end
		for _, c in { { "Ravager", 0.2 }, { "Ravager", 1.5 }, { "Colossus", 0.2 }, { "Colossus", 1.5 } } do
			local s = stage({ { id = "u", kind = "Bulkhead", at = CFrame.identity, size = DOOR } }, { { c[1], CFrame.new(0.5, 0, c[2]) }, { "Player", CFrame.new(-6, 0, 0) } })
			local f, small, trap = s.bodies[1], s.bodies[2], s.hazards.traps[1]
			small.character.drive = function() return CFrame.new(-6, 0, if trap.state == "Activation" then 0 else -30), 0 end
			s.untilState(trap, "Activation"); s.run(0.25)
			local stands = FALLS * (1 - trap.held)
			local top = -math.huge
			for _, idx in f.character.structure.grid:occupied() do
				local at = World.cellPosition(f.character.structure, idx)
				if math.abs(at.Z) < DOOR.Z / 2 then top = math.max(top, at.Y) end
			end
			expect.truthy(f.status.alive and s.lost[f] > 20, `{c[1]} {s.lost[f]} {f.status.cause}`)
			table.insert(out, string.format("%s at %.1f: %d, it stands at %.1f, he is %.1f high there", c[1], c[2], s.lost[f], stands, top))
			local began = s.now
			s.untilState(trap, "Active"); expect.equal(#trap.kind.solid(trap), 0, "the way stays open")
			s.untilState(trap, "Deactivation"); expect.truthy(s.now - began < 1.1, "it rests on him only for a moment")
			expect.near(FALLS * (1 - trap:share(s.now)), stands, 0.05, "without a jump")
			s.untilState(trap, "Cooldown"); expect.equal(trap:share(s.now), 0, "up again"); expect.equal(s.lost[small], 0, "whoever is under it beside him")
			s.done()
		end
		local s = stage({ { id = "u", kind = "Bulkhead", at = CFrame.identity, size = DOOR } }, {})
		local trap = s.hazards.traps[1]
		s.untilState(trap, "Active"); expect.equal(trap.held, nil); expect.equal(#trap.kind.solid(trap), 1)
		local shut = s.now
		s.untilState(trap, "Deactivation"); expect.near(s.now - shut, 6.1, 0.05, "shut for as long as it was")
		s.done()
		return table.concat(out, "; ")
	end)

	t.test("steam: it scalds a little and pushes everybody along, a giant hardly", function()
		local out = {}
		for _, kit in { "Player", "Brute", "Stalker", "Colossus" } do
			local r = under("Steam", Vector3.new(6, 6, 14), kit, Vector3.new(0.5, 0, 5), Vector3.new(5.5, 0, 0), 2.4)
			expect.truthy(r.alive and r.lost < 60, r.says)
			local way = 5 - r.at.Z
			if kit == "Colossus" then expect.truthy(way < 3, `{way}`) else expect.truthy(way > 8, `{kit} {way}`) end
			table.insert(out, `{r.says} pushed {math.round(way * 10) / 10}`)
		end
		return table.concat(out, ", ")
	end)

	t.test("floor: a jolt takes half a sole and the composure; who is in the air is spared", function()
		local size = Vector3.new(10, 1, 10)
		local r = under("ElectricFloor", size, "Player", Vector3.new(0.5, 0, 0.4), Vector3.new(7.2, 0, 0), 0.5)
		expect.truthy(r.alive and r.stats.legs == 2 and r.lost > 5 and r.lost < 30, r.says)
		local s = stage({ { id = "u", kind = "ElectricFloor", at = CFrame.identity, size = size } }, { { "Player", CFrame.identity } })
		local f, trap = s.bodies[1], s.hazards.traps[1]
		local y = 2
		f.character.drive = function() return CFrame.new(0, y, 0), 0 end
		s.arena:step(DT)
		s.untilState(trap, "Active")
		s.run(0.4)
		expect.equal(s.lost[f], 0, "in the air")
		y = 0
		s.run(0.3)
		expect.truthy(s.lost[f] > 0); expect.equal(f.machine.action and f.machine.action.kind, "Stagger")
		s.done()
		return r.says
	end)

	t.test("floor, fire and crust: monsters are met as well, each by its size", function()
		local out = {}
		for _, kit in { "Brute", "Stalker", "Ravager", "Colossus" } do
			local jolt = under("ElectricFloor", Vector3.new(10, 1, 10), kit, Vector3.new(0.5, 0, 0.4), Vector3.new(9.5, 0, 0), 0.5)
			local worn = 0
			for _, idx in jolt.grid:occupied() do worn += if buffer.readu8(jolt.grid.durability, idx) < buffer.readu8(jolt.grid.tough, idx) then 1 else 0 end
			expect.truthy(jolt.lost + worn > 5 and jolt.alive, `jolt: {jolt.says}, {worn} worn`)
			local fire = under("FireVent", Vector3.new(6, 7, 6), kit, Vector3.new(0.5, 0, 0.3), Vector3.new(9.5, 0, 0), 2.4)
			expect.truthy(fire.lost > 5, `fire: {fire.says}`)
			table.insert(out, `jolt {jolt.says} {worn} worn {jolt.action and jolt.action.kind}, fire {fire.says}`)
			local s = stage({ { id = "u", kind = "CrumblingGround", at = CFrame.new(0, 1.3, 0), size = Vector3.new(10, 2, 10) } }, { { kit, CFrame.new(14, 0, 0) } })
			local f, trap = s.bodies[1], s.hazards.traps[1]
			local x = 14
			f.character.drive = function() return CFrame.new(x, if x == 0 and #trap.kind.solid(trap) > 0 then 1.3 else 0, 0), 0 end
			s.run(8, nil, true); expect.equal(trap.round, 0)
			x = 0; s.run(1.9)
			expect.equal(trap.round, 1, `it gives way under a {kit}`); expect.truthy(s.lost[f] > (if kit == "Colossus" then 0 else 5), `crust: {kit} {s.lost[f]}`)
			table.insert(out, `crust {s.lost[f]}`)
			s.done()
		end
		return table.concat(out, ", ")
	end)

	t.test("barrier: it throws whoever touches it back to their side", function()
		local r = under("Barrier", Vector3.new(16, 8, 1), "Player", Vector3.new(0.5, 0, 0.3), Vector3.new(0, 0, 3.2), 1.2)
		expect.truthy(r.alive and r.at.Z > 2 and r.lost < 40, `{r.says} at {r.at}`)
		local q = under("Barrier", Vector3.new(16, 8, 1), "Brute", Vector3.new(0.5, 0, -0.6), Vector3.new(0, 0, 3.2), 1.2)
		expect.truthy(q.alive and q.at.Z < -2, `{q.says} at {q.at}`)
		return `{r.says} to {r.at.Z}, {q.says} to {q.at.Z}`
	end)

	t.test("sweep: it cuts deep into whoever stands, and whoever rolls under it loses nothing", function()
		local Locomotion = require(Core.Locomotion)
		local beam = { id = "u", kind = "Sweep", at = CFrame.identity, size = Vector3.new(20, 5, 24) }
		local out = {}
		for _, kit in { "Player", "Brute", "Ravager", "Colossus" } do
			local r = under("Sweep", beam.size, kit, Vector3.new(0.5, 0, 2), Vector3.new(12.4, 0, 0), 1.9)
			expect.truthy(r.alive and r.lost > (if kit == "Colossus" then 0 else 5), r.says) -- the plates of a giant turn it
			table.insert(out, r.says)
		end
		local s = stage({ beam }, { { "Player", CFrame.new(0, 0, 0) } })
		local f, trap = s.bodies[1], s.hazards.traps[1]
		s.untilState(trap, "Activation")
		local rolled = nil -- when; nobody has legs here, so the way of a roll is given
		f.character.drive = function()
			return CFrame.new(0, 0, if rolled then (Locomotion.roll(s.now - rolled)) else 0) * CFrame.Angles(0, math.pi, 0), 0
		end
		s.run(0.5)
		assert(s.arena:request(f, { kind = "Roll", yaw = math.pi }), "towards it")
		rolled = s.now
		s.run(1.4)
		expect.equal(s.lost[f], 0, "under it")
		s.done()
		return table.concat(out, ", ")
	end)

	t.test("fire: whoever leaves at once is only blackened, whoever stays loses a leg", function()
		local vent = { id = "u", kind = "FireVent", at = CFrame.identity, size = Vector3.new(6, 7, 6) }
		local s = stage({ vent }, { { "Player", CFrame.new(0.5, 0, 0.3) } })
		local f, trap = s.bodies[1], s.hazards.traps[1]
		local x = 0.5
		f.character.drive = function() return CFrame.new(x, 0, 0.3), 0 end
		s.untilState(trap, "Active")
		s.run(0.55, function() x += 9 * DT end)
		expect.equal(f.character.structure.grid.count, 1493, "a man at a walk"); expect.equal(s.lost[f], 0)
		local grid, black = f.character.structure.grid, 0
		for _, idx in grid:occupied() do
			black += if buffer.readu8(grid.durability, idx) < buffer.readu8(grid.tough, idx) then 1 else 0
		end
		expect.truthy(black > 0, "blackened")
		s.done()
		local r = under("FireVent", vent.size, "Player", Vector3.new(0.5, 0, 0.3), Vector3.new(5.4, 0, 0), 2.4)
		expect.truthy(r.alive and r.stats.legs == 1, `{r.says}, {r.stats.legs} legs`)
		return r.says
	end)

	t.test("crust: it holds until somebody steps on it, gives way under them, and stays broken", function()
		local s = stage({ { id = "u", kind = "CrumblingGround", at = CFrame.new(0, 1.3, 0), size = Vector3.new(10, 2, 10) } }, { { "Player", CFrame.new(8, 0, 0) } })
		local f, trap = s.bodies[1], s.hazards.traps[1]
		local x = 8
		f.character.drive = function()
			local on = math.abs(x) < 5 and #trap.kind.solid(trap) > 0
			return CFrame.new(x, if on then 1.3 else 0, 0), 0
		end
		s.run(8, nil, true)
		expect.equal(trap.round, 0); expect.equal(#trap.kind.solid(trap), 1)
		x = 1; s.arena:step(DT)
		s.run(0.9)
		expect.equal(trap.state, "Warning"); expect.equal(s.lost[f], 0); expect.equal(#trap.kind.solid(trap), 1)
		s.run(0.9)
		expect.truthy(s.lost[f] > 5 and f.status.alive and f.status.legs == 2, `{s.lost[f]}`); expect.equal(#trap.kind.solid(trap), 0)
		s.hazards:mend(); s.run(10, nil, true)
		expect.equal(trap.round, 1); expect.equal(trap.gone, false); expect.equal(#trap.kind.solid(trap), 0, "it does not grow again")
		local lost = s.lost[f]
		s.done()
		return `{lost} voxels`
	end)

	t.test("drum: any blow sets it off, beside it costs a leg, farther away a wound and a throw, and it sets off the next", function()
		local function drum(x) return { id = `d{x}`, kind = "Drum", at = CFrame.new(x, 0, 0), size = Vector3.new(14, 7, 14) } end
		local s = stage({ drum(0), drum(-7), drum(40) }, { { "Player", CFrame.new(2.2, 0, 0) }, { "Player", CFrame.new(0, 0, 5) }, { "Player", CFrame.new(9.5, 0, 0) }, { "Colossus", CFrame.new(4, 0, -5.5) }, { "Player", CFrame.new(0, 0, 60) } })
		local near, far, out, giant, by = table.unpack(s.bodies)
		s.hazards:struck({ kind = "Flesh", point = Vector3.new(1.3, 2, 0), direction = Vector3.xAxis, power = 1 })
		s.hazards:struck({ kind = "Wall", point = Vector3.new(4, 2, 0), direction = Vector3.xAxis, power = 1 })
		expect.equal(s.hazards.traps[1].began, nil)
		s.hazards:struck({ kind = "Wall", point = Vector3.new(1.4, 2, 0), direction = Vector3.xAxis, power = 0.4, by = by.id })
		s.run(1.5, nil, true); expect.equal(s.lost[near], 0, "it hisses")
		s.run(0.8)
		expect.truthy(near.status.alive and near.status.legs == 1, `{s.lost[near]}`); expect.equal(s.hazards.traps[1].by, by)
		expect.truthy(far.status.alive and s.lost[far] > 5, `{s.lost[far]}`); expect.truthy(far.character.now.frame.Position.Z > 6.5, "thrown")
		expect.equal(s.lost[out], 0); expect.truthy(giant.status.alive)
		expect.truthy(s.hazards.traps[2].began, "the next one hisses"); expect.equal(s.hazards.traps[2].by, by, "for whoever began it"); expect.equal(s.hazards.traps[3].began, nil)
		local says = `beside it {s.lost[near]}, 5 studs away {s.lost[far]}, Colossus {s.lost[giant]}`
		s.done()
		return says
	end)

	t.test("ruin: a heavy blow on the wall brings stones down in front of it, a few times", function()
		local s = stage({ { id = "u", kind = "Ruin", at = CFrame.identity, size = Vector3.new(10, 10, 10) } }, { { "Player", CFrame.new(-2.4, 0, 0.2) }, { "Player", CFrame.new(0, 0, -7) } })
		local under_, far, trap = s.bodies[1], s.bodies[2], s.hazards.traps[1]
		local face = Vector3.new(1, 3, 6.4)
		s.run(8, nil, true)
		s.hazards:struck({ kind = "Wall", point = face, direction = Vector3.zAxis, power = 0.5 }); expect.equal(trap.began, nil, "a light one")
		s.hazards:struck(heavy(face, Vector3.zAxis)); expect.truthy(trap.began)
		s.run(1.1, nil, true); s.run(1.2)
		expect.equal(under_.status.alive, false); expect.equal(s.lost[far], 0)
		for _ = 1, 4 do s.run(8, nil, true); s.hazards:struck(heavy(face, Vector3.zAxis)) end
		expect.equal(trap.round, 3, "it has no more")
		local lost = s.lost[under_]
		s.done()
		return `{lost} voxels`
	end)

	t.test("abyss: whoever falls out of the arena is lost, and it counts for whoever threw them", function()
		local s = stage({}, { { "Player", CFrame.new(0, 0, 0) }, { "Player", CFrame.new(5, 0, 0) } })
		local f = s.bodies[1]
		local y = 0
		f.character.drive = function(dt) y -= 100 * dt; return CFrame.new(0, y, 0), 0 end
		s.run(0.5); expect.equal(f.status.alive, true)
		s.run(0.2); expect.equal(f.status.alive, false); expect.equal(s.died[f].what, "Abyss"); expect.equal(s.bodies[2].status.alive, true)
		s.done()
	end)

	t.test("walls: what shuts the way is solid only when nobody stands inside of it, and the ways are told", function()
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local model = Instance.new("Model"); model.Parent = folder
		local now, marks, bars = 0, {}, {}
		local arena = Arena.new(folder, { looseCubes = false })
		local h = Hazards.new(arena, { now = function() return now end })
		h:start({ configuration = { traps = { { id = "gate", kind = "RingGate", at = CFrame.identity, size = Vector3.new(16, 8, 1.6) } } }, center = CFrame.identity, model = model,
			danger = function(_, id, areas) table.insert(marks, { id, areas ~= nil }) end, bar = function(_, _, boxes) table.insert(bars, boxes or false) end })
		local f = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.new(2, 0, 3) })
		local at = CFrame.new(2, 0, 3)
		f.character.drive = function() return at, 0 end
		arena:step(DT)
		local trap = h.traps[1]
		local function solid() return model.Hazards:FindFirstChild("Solid", true) end
		local function untilState(state) while trap.state ~= state do now += DT; h:step() end end
		untilState("Activation")
		expect.equal(#marks, 1); expect.equal(marks[1][2], true)
		at = CFrame.new(2, 0, 0.2); arena:step(DT)
		untilState("Active")
		expect.equal(solid(), nil, "somebody stands in it"); expect.equal(#bars, 0, "and it bars no way")
		at = CFrame.new(2, 0, 3); arena:step(DT); now += DT; h:step()
		expect.truthy(solid() and solid().CanCollide, "now it is a wall")
		expect.equal(#bars, 1); expect.near(bars[1][1].size.X, 16, 1e-6); expect.near(bars[1][1].at.Y, 0, 0.6)
		untilState("Deactivation")
		expect.equal(solid(), nil); expect.equal(#marks, 2); expect.equal(marks[2][2], false); expect.equal(#bars, 2); expect.equal(bars[2], false)
		h:clear(); arena:clear(); folder:Destroy()
	end)

	-- Each blow twice: with nothing between the two, where it has to hit, and through what stands between them.
	t.test("walls: a barrier that is shut stops a blow, from both sides, light and heavy, and a giant's", function()
		local walls = if t.here then t.here.walls else {} -- outside Studio a ray meets only what stands in this list
		local function blow(kit, weapon, move, side, gap, shut)
			local folder = Instance.new("Folder"); folder.Parent = workspace
			local model = Instance.new("Model"); model.Parent = folder
			local now, lost = 0, 0
			local arena = Arena.new(folder, { looseCubes = false })
			local h = Hazards.new(arena, { now = function() return now end })
			h:start({ configuration = { traps = if shut then { { id = "b", kind = "Barrier", at = CFrame.identity, size = Vector3.new(16, 8, 1) } } else {} }, center = CFrame.identity, model = model })
			while shut and h.traps[1].state ~= "Active" do now += DT; h:step() end
			local radius = Kit.get(kit).radius or 1
			local a = arena:spawn({ kit = Kit.get(kit), weapon = weapon, frame = CFrame.lookAt(Vector3.new(0, 0, side * gap[1]), Vector3.zero) })
			local v = arena:spawn({ kit = Kit.get("Raider"), weapon = "Longsword", frame = CFrame.lookAt(Vector3.new(0, 0, -side * gap[2]), Vector3.zero) })
			for _, f in { a, v } do local stand = f.character.now.frame; f.character.drive = function() return stand, 0 end end
			arena.listener = { damaged = function(f, cells, _, by) if f == v and by == a.id then lost += #cells end end }
			table.clear(walls)
			for _, trap in h.traps do
				expect.equal(#h.sites[trap].solids, 1, "it stands")
				for _, p in h.sites[trap].solids do table.insert(walls, if t.here then { CFrame = p.CFrame, Size = p.Size } else p) end
			end
			for _ = 1, 10 do arena:step(DT) end
			expect.truthy(arena:request(a, { kind = "Attack", move = move, pitch = PITCH }), move)
			local struck = 0
			for _ = 1, 110 do -- it stands 6 s; its own burning is not asked here
				arena:step(DT)
				struck += if a.machine.action then 1 else 0
			end
			table.clear(walls)
			arena:clear(); folder:Destroy()
			expect.truthy(struck > 10 and radius < gap[1], `{move} is not struck`)
			return lost
		end
		local out = {}
		for _, c in {
			{ "Player", "Longsword", "Slash", { 2, 1.8 } }, { "Player", "Longsword", "Chop", { 2, 1.8 } }, { "Player", "Hammer", "Smash", { 2, 1.8 } }, { "Player", "Hammer", "Swing", { 2, 1.8 } },
			{ "Player", "Spear", "Thrust", { 2.4, 2 } }, { "Ravager", nil, "Maul", { 4.5, 2 } }, { "Colossus", nil, "Crush", { 3.6, 2 } }, { "Colossus", nil, "Stomp", { 3.6, 2 } },
		} do
			for _, side in { 1, -1 } do
				local open = blow(c[1], c[2], c[3], side, c[4], false)
				local shut = blow(c[1], c[2], c[3], side, c[4], true)
				local says = `{c[1]} {c[3]} {if side > 0 then "+" else "-"}: {open} open, {shut} shut`
				expect.truthy(open >= 40, says); expect.equal(shut, 0, says)
				table.insert(out, says)
			end
		end
		return table.concat(out, ", ")
	end)

	-- Falls as a body will: with the ground gone from under its middle.
	local function falling(f, trap, x, z)
		local y, v = 0, 0
		f.character.drive = function(dt)
			local over = math.abs(x) < trap.size.X / 2 and math.abs(z) < trap.size.Z / 2
			local ground = if over and #trap.kind.solid(trap) == 0 then -trap.size.Y else 0
			v = if y > ground then v + 60 * dt else 0
			y = math.max(math.min(y, 0) - v * dt, ground)
			return CFrame.new(x, y, z), 0
		end
	end
	t.test("pit: it takes the ground away, impales who falls, and nobody comes up again on their legs; the rim is safe", function()
		local out = {}
		for _, kit in { "Player", "Brute", "Stalker", "Ravager" } do
			local s = stage({ { id = "p", kind = "SpikePit", at = CFrame.identity, size = Vector3.new(12, 7, 9) } }, { { kit, CFrame.new(0.6, 0, 0.8) }, { "Player", CFrame.new(7.4, 0, 0) } })
			local f, near, trap = s.bodies[1], s.bodies[2], s.hazards.traps[1]
			falling(f, trap, 0.6, 0.8)
			expect.equal(#trap.kind.solid(trap), 1, "shut it is ground")
			s.untilState(trap, "Activation")
			expect.equal(#trap.kind.solid(trap), 0)
			s.run(0.35)
			expect.equal(s.lost[f], 0, "it falls")
			local before = f.character.structure.grid.count
			s.run(0.5)
			local first = before - f.character.structure.grid.count
			s.run(1.3)
			expect.truthy(first > 20, `{kit} {first}`); expect.equal(f.status.alive, false, kit); expect.equal(s.died[f].what, "SpikePit")
			expect.equal(s.lost[near], 0)
			table.insert(out, `{kit} {first}, then {before - f.character.structure.grid.count} of {before} {f.status.cause}`)
			s.untilState(trap, "Cooldown")
			expect.equal(#trap.kind.solid(trap), 1)
			s.done()
		end
		return table.concat(out, ", ")
	end)

	t.test("place: pieces, signs and what is solid; the pillar is the one that stands there already", function()
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local model = Instance.new("Model"); model.Parent = folder
		local center = CFrame.new(50, 3, 0)
		local own = require(Lab.ArenaPiece).build("FallingPillar", center); own.Parent = model
		local counts = true
		local place = {
			configuration = { traps = { pillar(nil, { of = "north" }), spikes(CFrame.new(20, 0, 0)) } }, center = center, model = model,
			obstacle = function(_, id) return if id == "north" then { model = own } else nil end,
			count = function(_, id, stands) assert(id == "north"); counts = stands end,
		}
		local now = 0
		local arena = Arena.new(folder, { looseCubes = false })
		local h = Hazards.new(arena, { now = function() return now end })
		h:start(place)
		local function solid(root)
			local list = {}
			for _, d in root:GetDescendants() do if d:IsA("BasePart") and (d.CanCollide or d.CanQuery) then table.insert(list, d) end end
			return list
		end
		local made = model:FindFirstChild("Hazards")
		expect.equal(#made:GetChildren(), 1, "one new piece"); expect.equal(#solid(made), 0)
		local field = made:GetChildren()[1]
		expect.truthy(field:HasTag(HazardMotion.TAG)); expect.equal(field:GetAttribute("Warning"), h.traps[2].times.Warning)
		expect.truthy(field:FindFirstChild("Sign")); expect.equal(field:GetAttribute("Since"), nil)
		expect.equal(#solid(own), 1); expect.near(solid(own)[1].Size.Y, 16.7, 1e-3); expect.truthy(own:HasTag("ArenaCover"))
		expect.equal(own:FindFirstChild("Sign"), nil, "nobody knows yet where it will fall")
		local seen = own.Parent
		h:struck(heavy(center * Vector3.new(0, 3, 2.7), Vector3.new(0, 0, -1)))
		expect.near(own:GetAttribute("Strength"), 0.5, 1e-6)
		h:struck(heavy(center * Vector3.new(0, 3, 2.7), Vector3.new(0, 0, -1)))
		h:step()
		expect.equal(own:GetAttribute("Since"), 0); expect.equal(own:GetAttribute("Heading"), 0)
		local sign = own:FindFirstChild("Sign")
		expect.truthy(sign); expect.near(sign.PrimaryPart.CFrame.Position.Z, -10.8, 1e-3); expect.equal(counts, true)
		now = 1.5; h:step()
		expect.equal(#solid(own), 0, "while it falls nothing is there"); expect.equal(counts, false); expect.equal(own:HasTag("ArenaCover"), false)
		now = 3; h:step()
		local rubble = solid(own)[1]
		expect.truthy(rubble.Size.Y / 2 + rubble.CFrame.Position.Y - center.Y <= 1.3, "feet go over it")
		expect.near(rubble.CFrame.Position.Z, -8.1, 1e-3)
		h:mend()
		expect.equal(own:FindFirstChild("Sign"), nil); expect.near(solid(own)[1].Size.Z, 5.4, 1e-3); expect.truthy(own:GetAttribute("Gone"))
		h:clear()
		expect.equal(model:FindFirstChild("Hazards"), nil); expect.equal(own.Parent, seen, "it belongs to the arena")
		folder:Destroy()
	end)

	t.test("view: parts move, the sign fills and goes dark, what happens is heard once; whoever joins later hears nothing", function()
		local HazardView = require(game:GetService("StarterPlayer").StarterPlayerScripts.HazardView)
		local Feedback = require(game:GetService("ReplicatedStorage").VoxelNet.Feedback)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local model = Instance.new("Model"); model.Parent = folder
		local own = require(Lab.ArenaPiece).build("FallingPillar", CFrame.new(-30, 0, 0)); own.Parent = model
		local now = 1000
		local arena = Arena.new(folder, { looseCubes = false })
		local h = Hazards.new(arena, { now = function() return now end })
		h:start({ configuration = { traps = { spikes(), pillar(CFrame.new(-30, 0, 0), { of = "p" }) } }, center = CFrame.identity, model = model,
			obstacle = function() return { model = own } end, count = function() end })
		local function find(tag)
			local out = {}
			for _, d in folder:GetDescendants() do if d:HasTag(tag) then table.insert(out, d) end end
			return out
		end
		local heard, dust, rings = {}, 0, 0
		local view = HazardView.new({ burst = function(_, name, at, _, count) expect.equal(name, "dust"); expect.truthy(at.Y > 0); dust += count end, ring = function() rings += 1 end }, {
			play = function(_, name, _, volume, speed)
				expect.truthy(Feedback.SOUNDS[name], name); expect.truthy(volume > 0 and volume <= 1 and speed > 0.3 and speed < 2.5); table.insert(heard, name)
			end,
		}, find)
		local field = model.Hazards:GetChildren()[1]
		local spike, plate = field.Spikes:GetChildren()[1], field.Sign.Fill.Plate1
		local low = spike.CFrame.Position.Y
		local trap = h.traps[1]
		local function run(seconds) for _ = 1, math.round(seconds / DT) do now += DT; h:step(); view:frame(now) end end
		run(Trap.CALM - 0.5)
		expect.near(spike.CFrame.Position.Y, low, 1e-3); expect.equal(#heard + dust, 0, "at rest it is quiet"); expect.equal(plate.Transparency, 1)
		run(0.5 + trap.times.Warning - 0.1)
		expect.truthy(spike.CFrame.Position.Y > low + 0.05 and spike.CFrame.Position.Y < low + 0.5, "the tips look out")
		expect.truthy(plate.Transparency < 1 and plate.Size.Z > 2.5, `{plate.Size}`)
		expect.truthy(#heard >= 5, `{#heard} knocks and tugs`)
		table.clear(heard)
		run(0.4)
		expect.near(spike.CFrame.Position.Y, low + field.Spikes:GetAttribute("by").Y, 1e-3); expect.equal(#heard, 2, "once"); expect.truthy(dust > 0)
		run(3)
		expect.near(spike.CFrame.Position.Y, low, 1e-3); expect.equal(plate.Transparency, 1)

		-- the pillar, to the side
		local head, crack, lump = own.Falls.Capital, own.Cracks:GetChildren()[1], own.Rubble:GetChildren()[1]
		h:sleep(); run(8); h:wake()
		local rest = lump.CFrame
		h:struck(heavy(Vector3.new(-32.7, 3, 0), Vector3.new(1, 0, 0)))
		run(DT)
		expect.equal(crack.Transparency, 0, "it is seen that it has suffered"); expect.equal(lump.Transparency, 1)
		h:struck(heavy(Vector3.new(-32.7, 3, 0), Vector3.new(1, 0, 0)))
		table.clear(heard); dust = 0
		run(0.9)
		local at = head.CFrame.Position
		expect.truthy(at.X > -30 + 0.2 and at.X < -30 + 1.5 and math.abs(at.Z) < 1e-3, `it leans: {at}`)
		run(1.4)
		at = head.CFrame.Position
		expect.truthy(at.X > -30 + 12 and at.Y < 6, `it is nearly down: {at}`)
		run(0.2)
		expect.equal(head.Transparency, 1); expect.equal(lump.Transparency, 0); expect.equal(rings, 1)
		expect.truthy(lump.CFrame.Position.X > -30 + 2 and math.abs(lump.CFrame.Position.Z) < 3, `{lump.CFrame.Position} was {rest.Position}`)
		local late = HazardView.new(nil, { play = function() error("whoever joins later hears it") end }, find)
		late:frame(now); late:frame(now + DT)
		expect.equal(lump.Transparency, 0)
		h:mend()
		run(2)
		expect.truthy(lump.CFrame.Position.Y < rest.Position.Y - 1.5, "cleared away")
		HazardView.new(nil, nil, find):frame(now)
		folder:Destroy()
	end)

	t.test("danger: what a place threatens with, and which way is out", function()
		local s = stage({ spikes(CFrame.new(10, 0, 0)), pillar(CFrame.new(-30, 0, 0)) })
		local h, trap = s.hazards, s.hazards.traps[1]
		expect.equal(h:danger(Vector3.new(0, 0, 0), 1, 2), nil)
		local rests = h:danger(Vector3.new(12, 0, 0), 1, 2)
		expect.truthy(rests and rests.level > 0 and rests.level < 0.2, "somebody who can choose does not stand there")
		s.untilState(trap, "Warning")
		local d = h:danger(Vector3.new(12, 0, 0.5), 1.1, 2)
		expect.near(d.level, 0.8, 1e-6); expect.near(d.way.X, 1, 1e-6); expect.near(d.out, 2 + 1.1, 1e-4)
		expect.near(d.due, trap.times.Warning, 2 * DT)
		expect.truthy(h:danger(Vector3.new(12, 0, 0.5), 1.1, 0.3).level < 0.5, "there is still time")
		expect.truthy(h:danger(Vector3.new(14.8, 0, 0), 1.1, 2), "with an arm in it"); expect.equal(h:danger(Vector3.new(15.2, 0, 0), 1.1, 2), nil)
		expect.equal(h:danger(Vector3.new(-30, 0, -10), 1, 2), nil, "a pillar that stands")
		for _ = 1, 2 do h:struck(heavy(Vector3.new(-30, 3, 2.7), Vector3.new(0, 0, -1))) end
		d = h:danger(Vector3.new(-29, 0, -10), 1, 3)
		expect.equal(d.level, 1); expect.near(d.way.X, 1, 1e-6)
		s.run(5, nil, true)
		expect.equal(h:danger(Vector3.new(-29, 0, -10), 1, 3), nil, "it lies")
		s.done()
	end)

	t.test("danger: an open door is a way like any other until it warns", function()
		for kind, size in { Bulkhead = Vector3.new(14, 8, 1.6), Barrier = Vector3.new(14, 8, 1.6), RingGate = Vector3.new(16, 8, 1.6) } do
			local s = stage({ { id = "d", kind = kind, at = CFrame.identity, size = size } })
			local h, trap = s.hazards, s.hazards.traps[1]
			expect.equal(h:danger(Vector3.zero, 1, 2), nil, kind)
			s.untilState(trap, "Warning")
			expect.near(h:danger(Vector3.zero, 1, 2).level, trap.kind.deadly, 1e-6, kind)
			s.untilState(trap, "Cooldown")
			expect.equal(h:danger(Vector3.zero, 1, 2), nil, `{kind} is open again`)
			s.done()
		end
	end)

	t.test("rest: between two waves nothing begins", function()
		local s = stage({ spikes(), spikes(CFrame.new(20, 0, 0), { turn = 0.5 }), pillar(CFrame.new(-30, 0, 0)) })
		s.hazards:sleep()
		for _ = 1, 3 do s.hazards:struck(heavy(Vector3.new(-30, 3, 2.7), Vector3.new(0, 0, -1))) end
		s.run(20, nil, true)
		for _, trap in s.hazards.traps do expect.equal(trap.round, 0) end
		s.hazards:wake()
		s.run(Trap.CALM - 0.1, nil, true)
		for _, trap in s.hazards.traps do expect.equal(trap.round, 0) end
		s.run(10, nil, true)
		expect.truthy(s.hazards.traps[1].round > 0 and s.hazards.traps[2].round > 0)
		s.done()
	end)

	t.test("arenas: every layout of every arena with all of its traps, for a minute", function()
		local Configure = require(Lab.Arenas.Configure)
		local ArenaPlace = require(Lab.ArenaPlace)
		local HazardView = require(game:GetService("StarterPlayer").StarterPlayerScripts.HazardView)
		local out = {}
		for _, name in { "Colosseum", "Underground", "Nexus", "Wasteland" } do
			local definition = require(Lab.Arenas[name])
			for _, layout in definition.layouts do
				local folder = Instance.new("Folder"); folder.Parent = workspace
				local c = table.clone(Configure.of(definition, layout.name))
				local seen, traps = {}, {}
				for _, set in layout.traps do for _, trap in set.of do if not seen[trap.id] then seen[trap.id] = true; table.insert(traps, trap) end end end
				c.traps = traps
				local place = ArenaPlace.build(c, CFrame.new(0, 20, 0), folder, { light = false })
				local now, rounds = 0, 0
				local h = Hazards.new(Arena.new(folder, { looseCubes = false }), { now = function() return now end })
				h:start(place)
				local view = HazardView.new(nil, nil, function(tag) local list = {}; for _, d in place.model:GetDescendants() do if d:HasTag(tag) then table.insert(list, d) end end; return list end)
				for i = 1, 600 do
					now += 0.1; h:step(); if i % 10 == 0 then view:frame(now) end
					if i == 100 then
						for _, trap in h.traps do
							if trap.when == "Struck" then
								for _ = 1, 2 do h:struck({ kind = "Quake", point = trap.at.Position, direction = Vector3.yAxis, power = 1 }) end
							end
						end
					end
				end
				for _, trap in h.traps do
					rounds += trap.round
					expect.truthy(trap.round > 0 or trap.when == "Near" or trap.under, `{layout.name}: {trap.id} never begins`)
				end
				h:clear()
				expect.equal(place.model:FindFirstChild("Hazards"), nil)
				place:clear(); folder:Destroy()
				table.insert(out, `{layout.name} {#traps}`)
			end
		end
		expect.truthy(#out >= 6, `{#out} layouts`)
		return table.concat(out, ", ")
	end)

	t.test("view: what comes down stops on the giant it meets and is heard there, up in the air; with nobody under it, on the ground", function()
		local HazardView = require(game:GetService("StarterPlayer").StarterPlayerScripts.HazardView)
		local rows = {}
		for _, c in {
			{ "HighPress", "", Vector3.new(9, 18.5, 9), 18.5, "Head", "Plate" }, { "HighPress", "Colossus", Vector3.new(9, 18.5, 9), 18.5, "Head", "Plate" },
			{ "Bulkhead", "", Vector3.new(14, 8, 1.6), 18, "Lower", "PlateLower" }, { "Bulkhead", "Colossus", Vector3.new(14, 8, 1.6), 18, "Lower", "PlateLower" },
		} do
			local kind, kit, size, falls = c[1], c[2], c[3], c[4]
			local folder = Instance.new("Folder"); folder.Parent = workspace
			local model = Instance.new("Model"); model.Parent = folder
			local now = 500
			local arena = Arena.new(folder, { looseCubes = false })
			local h = Hazards.new(arena, { now = function() return now end })
			h:start({ configuration = { traps = { { id = "u", kind = kind, at = CFrame.identity, size = size } } }, center = CFrame.identity, model = model })
			if kit ~= "" then arena:spawn({ kit = Kit.get(kit), frame = CFrame.new(0, 0, 0.4) }); arena:step(DT) end
			local piece, trap = model.Hazards:GetChildren()[1], h.traps[1]
			local heard, rings, strikes = {}, 0, false
			local view = HazardView.new({ burst = function() end, ring = function() rings += 1 end }, { play = function(_, _, at) if strikes then table.insert(heard, { now - trap.began, at.Y }) end end }, function() return { piece } end)
			local plate = piece[c[5]][c[6]]
			local home, low = plate.CFrame.Position.Y, math.huge
			while trap.state ~= "Deactivation" do
				now += DT; h:step(); arena:step(DT)
				strikes = trap.state == "Activation" or trap.state == "Active"
				view:frame(now)
				low = math.min(low, plate.CFrame.Position.Y - home + falls)
			end
			expect.truthy(#heard > 0, "it is heard")
			local at, high = heard[#heard][1], heard[#heard][2] -- before that, or in the same frame: the last tick of the warning
			for _, one in if kit == "" then {} else heard do
				if one[2] > high then at, high = one[1], one[2] end
			end
			if kit == "" then
				expect.near(low, 0, 0.05, "on the ground"); expect.equal(rings, if kind == "HighPress" then 1 else 0); expect.truthy(high < 3, `{high}`)
			else
				expect.near(low, falls * (1 - trap.held), 0.05, "where the server says"); expect.equal(rings, 0, "nothing hits the ground")
				expect.near(high, low + 2, 0.5)
			end
			table.insert(rows, string.format("%s, %s: down to %.1f, heard after %.2f s at %.1f", kind, if kit == "" then "nobody" else kit, low, at, high))
			h:clear(); arena:clear(); folder:Destroy()
		end
		return table.concat(rows, "; ")
	end)

	t.test("pieces: every kind stands on its piece, moves by it, and is seen", function()
		local HazardView = require(game:GetService("StarterPlayer").StarterPlayerScripts.HazardView)
		local sizes = {}
		for _, file in Lab.Arenas.Layouts:GetChildren() do
			for _, set in require(file).traps do
				for _, trap in set.of do sizes[trap.kind] = trap.size end
			end
		end
		local names = {}
		for kind, size in sizes do
			if require(Lab.Hazards.Kinds[kind]).when ~= "Round" then continue end
			local folder = Instance.new("Folder"); folder.Parent = workspace
			local model = Instance.new("Model"); model.Parent = folder
			local now = 0
			local h = Hazards.new(Arena.new(folder, { looseCubes = false }), { now = function() return now end })
			h:start({ configuration = { traps = { { id = "x", kind = kind, at = CFrame.new(3, 0, 5) * CFrame.Angles(0, 1, 0), size = size } } }, center = CFrame.new(0, 10, 0), model = model })
			local piece = model.Hazards:GetChildren()[1]
			local told = 0
			local view = HazardView.new({ burst = function() told += 1 end, ring = function() told += 1 end, flash = function() told += 1 end }, { play = function() told += 1 end }, function() return { piece } end)
			local moves = {}
			for _, g in piece:GetChildren() do if g:IsA("Model") and (g:GetAttribute("by") or g:GetAttribute("turn")) then moves[g:GetChildren()[1]] = g:GetChildren()[1].CFrame end end
			view:frame(now)
			while h.traps[1].state ~= "Active" do now += DT; h:step(); view:frame(now) end
			for p, home in moves do expect.truthy((p.CFrame.Position - home.Position).Magnitude > 0.5, `{kind}: {p.Name} stands still`) end
			expect.truthy(told > 0, `{kind} is silent`)
			while h.traps[1].state ~= "Idle" do now += DT; h:step(); view:frame(now) end
			for p, home in moves do expect.truthy(p.Transparency == 1 or (p.CFrame.Position - home.Position).Magnitude < 1e-3, `{kind}: {p.Name} is not back`) end
			h:clear(); folder:Destroy()
			table.insert(names, kind)
		end
		return table.concat(names, ", ")
	end)

	t.test("price: the dear kinds, each with four men in it", function()
		local out = {}
		for kind, size in { Steam = Vector3.new(6, 6, 14), Sweep = Vector3.new(20, 5, 24), FireVent = Vector3.new(6, 7, 6), Press = Vector3.new(9, 9, 9), HighPress = Vector3.new(9, 18.5, 9) } do
			local bodies = {}
			for i = 1, 4 do bodies[i] = { "Player", CFrame.new(if i % 2 == 0 then 1.6 else -1.6, 0, if i > 2 then 1.6 else -1.6) } end
			local s = stage({ { id = "u", kind = kind, at = CFrame.identity, size = size } }, bodies)
			s.untilState(s.hazards.traps[1], "Activation")
			local worst, sum, steps = 0, 0, 90
			for _ = 1, steps do
				local t0 = os.clock()
				s.run(DT)
				local ms = (os.clock() - t0) * 1000
				worst, sum = math.max(worst, ms), sum + ms
			end
			local met = 0
			for _, f in s.bodies do met += if s.hazards.traps[1].met[f] then 1 else 0 end
			table.insert(out, string.format("%s %.2f ms a step, worst %.1f", kind, sum / steps, worst))
			expect.truthy(met > 0 or kind == "Sweep" or kind == "Press" or kind == "HighPress", `{kind} meets nobody`)
			s.done()
		end
		return table.concat(out, "; ")
	end)

	t.test("cost: ten fields of spikes at once under eight bodies", function()
		local traps, bodies = {}, {}
		for i = 1, 10 do table.insert(traps, spikes(CFrame.new(i * 10, 0, 0))) end
		for i = 1, 8 do table.insert(bodies, { "Player", CFrame.new(i * 10 + 4.4, 0, 0) }) end -- at the edge: asked in every step, met by none
		local s = stage(traps, bodies)
		s.untilState(s.hazards.traps[1], "Active")
		s.hazards.stats = { steps = 0, time = 0, worst = 0 }
		s.run(1.5, nil, true)
		local each = s.hazards.stats.time / s.hazards.stats.steps * 1000
		expect.truthy(each < 40, `{each} ms`) -- here without the compiler of the server
		local quiet = stage(traps, bodies)
		quiet.run(3, nil, true)
		local rest = quiet.hazards.stats.time / quiet.hazards.stats.steps * 1000
		s.done(); quiet.done()
		return string.format("%.3f ms a step while all are out, %.3f ms at rest", each, rest)
	end)
end
