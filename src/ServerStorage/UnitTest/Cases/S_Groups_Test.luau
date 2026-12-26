--!native
-- Several opponents on one target: one goes in, the others wait where they can be seen, and nobody has to answer two at once.
return function(t)
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Arena = require(Lab.Arena)
	local Director = require(Lab.AI.Director)
	local Bouts = require(script.Parent.Parent.Bouts)
	local expect = t.expect

	local ROLL = 0.55 -- seconds a roll lasts: whoever has rolled out of one blow is on their feet when the next one is live

	for i, kinds in { { "Raider", "Raider", "Brute" }, { "Gladiator", "Assassin", "Sentinel" }, { "Assassin", "Executioner", "Raider", "Gladiator" } } do
		t.test(`group: {table.concat(kinds, ", ")} take turns that can be read`, function()
			local r = Bouts.group({ kinds = kinds, style = "Allround", seed = i, seconds = 10 * (#kinds + 1), sparring = true })
			local least, rate = Bouts.rhythm(r)
			local had, behind = {}, 0
			for _, b in r.blows do
				had[b.by] = (had[b.by] or 0) + 1
				behind += if b.behind then 1 else 0
			end
			local shares = {}
			for k in kinds do table.insert(shares, `{had[k] or 0}`) end
			local report = string.format("%.0f blows a minute (%s), at most %d at once, %.2f s between two, %.0f degrees apart, waiting at %.1f studs, %d allies hurt",
				rate, table.concat(shares, "/"), r.most, least, r.apart, r.waiting, r.crossfire)
			expect.truthy(r.most <= 2, report)
			expect.truthy(least >= ROLL, report)
			expect.equal(behind, 0, "blows begun behind its back")
			expect.truthy(rate >= 14, report)
			for k in kinds do expect.truthy((had[k] or 0) >= 1, `{kinds[k]} never had a turn: {report}`) end
			expect.truthy(r.apart >= 30 and r.waiting >= 6, report)
			return report
		end)
	end

	-- Opponents who only ask for the turn, against a target that stands still: who gets it?
	t.test("group: the turn goes to whoever has waited longest, and is lost by whoever makes nothing of it", function()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena: any = Arena.new(folder, {})
		local director: any = Director.new(arena, { seed = 1, visible = function() return true end })
		local target = arena:spawn({ kitName = "Player", frame = CFrame.identity, weapon = "Longsword" })
		local foes = {}
		for _, x in { -3, 0, 3 } do
			local foe = director:add({ kind = "Raider", frame = CFrame.lookAt(Vector3.new(x, 0, -8), Vector3.zero) })
			foe.brain.target = target
			table.insert(foes, foe)
		end
		local held = { 0, 0, 0 }
		local clock, order, last = 0, {}, 0
		while clock < 16 do
			clock += 0.05
			director.clock = clock
			for i, foe in foes do
				if foe.brain.io.claim(target) then
					held[i] += 0.05
					if last ~= i then
						last = i
						table.insert(order, i)
					end
				end
			end
		end
		local report = string.format("order %s, held %.1f, %.1f and %.1f s", table.concat(order, " "), held[1], held[2], held[3])
		expect.truthy(#order >= 4, report)
		expect.equal(#{ order[1], order[2], order[3] }, 3)
		expect.truthy(order[1] ~= order[2] and order[2] ~= order[3] and order[1] ~= order[3], report)
		for i = 1, 3 do expect.truthy(held[i] > 2, report) end
		director:clear(); arena:clear(); folder:Destroy()
		return report
	end)

	t.test("safe: nobody strikes at whom his blows would go past, and everybody does again afterwards", function()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena: any = Arena.new(folder, {})
		local blows = { 0, 0 }
		local player = arena:spawn({ kit = Bouts.hardened("Player"), frame = CFrame.identity, weapon = "Longsword", safe = true })
		local director: any = Director.new(arena, { seed = 1, rouse = true, visible = function() return true end, onRequest = function(_, intent, ok)
			if ok and intent.kind == "Attack" then blows[if player.safe then 1 else 2] += 1 end
		end })
		director:add({ kind = "Raider", frame = CFrame.lookAt(Vector3.new(0, 0, 8), Vector3.zero) })
		for step = 1, 16 * 60 do
			if step == 6 * 60 then player.safe = false end
			director:step(1 / 60)
			arena:step(1 / 60)
		end
		director:clear(); arena:clear(); folder:Destroy()
		local report = string.format("%d blows in 6 s while safe, %d in the 10 s after", blows[1], blows[2])
		expect.truthy(blows[1] == 0 and blows[2] >= 2, report)
		return report
	end)

	-- Somebody waits right inside the gate: who comes in must not turn the gateway into the arena.
	for kind, deep in { Ravager = 13, Raider = 8 } do
		t.test(`gate: a {kind} comes well out of it before it stays anywhere`, function()
			local folder = Instance.new("Folder")
			folder.Parent = workspace
			local arena: any = Arena.new(folder, {})
			local director: any = Director.new(arena, { seed = 2, visible = function() return true end })
			local foe = director:add({ kind = kind, frame = CFrame.new(0, 0, 8), entrance = {
				to = Vector3.new(0, 0, -4), bars = function() return nil end, passes = function() return true end,
				inside = function(at: Vector3) return at.Z < 0 end,
			} })
			-- beside a monster's way, near enough to be struck; a man meets somebody who gives ground
			local target = arena:spawn({ kitName = "Player", frame = CFrame.new(if kind == "Ravager" then 4.5 else 0, 0, -9), weapon = "Longsword" })
			target.character.drive = function(dt)
				local here, them = target.character.now.frame.Position, foe.fighter.character.now.frame.Position
				local to = (them - here) * Vector3.new(1, 0, 1)
				local at = if kind == "Raider" and to.Magnitude < 9 then here - to.Unit * 8 * dt else here
				return CFrame.lookAt(at, at + to.Unit)
			end
			local clock, out = 0, nil :: number?
			while clock < 8 and not out do
				clock += 1 / 60
				director:step(1 / 60)
				arena:step(1 / 60)
				if -foe.fighter.character.now.frame.Position.Z >= deep then out = clock end
			end
			local at = -foe.fighter.character.now.frame.Position.Z
			director:clear(); arena:clear(); folder:Destroy()
			expect.truthy(out, string.format("after %.0f s only %.1f studs from the threshold", clock, at))
			return string.format("%.0f studs out after %.1f s", deep, out :: number)
		end)
	end

	-- Somebody stands five studs before the door and does not move.
	t.test("gate: nobody strikes out of a doorway, not even at somebody who stands before it", function()
		local rows = {}
		for _, kind in { "Gladiator", "Raider", "Ravager" } do
			local folder = Instance.new("Folder")
			folder.Parent = workspace
			local arena: any = Arena.new(folder, {})
			local foe, first = nil :: any, nil :: number?
			local director: any = Director.new(arena, { seed = 3, visible = function() return true end, onRequest = function(_, intent, ok)
				if ok and intent.kind == "Attack" then first = first or -foe.fighter.character.now.frame.Position.Z end
			end })
			foe = director:add({ kind = kind, frame = CFrame.new(0, 0, 8), entrance = {
				to = Vector3.new(0, 0, -4), bars = function() return nil end, passes = function() return true end,
				inside = function(at: Vector3) return at.Z < 0 end,
			} })
			local target = arena:spawn({ kit = Bouts.hardened("Player"), frame = CFrame.lookAt(Vector3.new(0, 0, -5), Vector3.zero), weapon = "Longsword" })
			local at = target.character.now.frame
			target.character.drive = function() return at end
			local clock = 0
			while clock < 12 and not first do
				clock += 1 / 60
				director:step(1 / 60)
				arena:step(1 / 60)
			end
			director:clear(); arena:clear(); folder:Destroy()
			table.insert(rows, string.format("%s %.1f studs out after %.1f s", kind, first or -99, clock))
			expect.truthy(first and (first >= 2 or kind == "Ravager" and clock > 2 and clock < 7), rows[#rows]) -- he does not get past, and clears the way
		end
		return table.concat(rows, "; ")
	end)
end
