--!nocheck
-- What the HUD says about bodies, weapons and opponents.
return function(t)
	local expect = t.expect
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local HudModel = require(ReplicatedStorage.VoxelNet.HudModel)
	local Kit = require(ReplicatedStorage.VoxelCore.Kit)
	local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)

	local function fighter(id, kitName, at)
		local kit = Kit.get(kitName)
		return { id = id, rev = 0, alive = true, kit = kit, grid = kit.build(1, 0.3, 1), state = { missing = {}, frame = CFrame.new(at or Vector3.zero) } }
	end
	local function part(parts, name)
		for _, p in parts do if p.name == name then return p end end
		return nil
	end

	t.test("hud: a body is told part by part: whole, wounded, gone", function()
		local model = HudModel.new()
		local f = fighter(1, "Player")
		local parts = model:parts(f)
		for _, p in parts do expect.equal(p.left, 1, p.name); expect.equal(p.lost, false); expect.equal(HudModel.hurt(p), 0) end
		for _, name in { "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" } do expect.truthy(part(parts, name), name) end
		expect.truthy(model:parts(f) == parts, "not counted again while nothing changed")
		-- a quarter of the left arm goes
		local arm, gone = {}, 0
		for _, idx in f.grid:occupied() do if buffer.readu8(f.grid.region, idx) == 3 then table.insert(arm, idx) end end
		for i = 1, #arm // 4 do f.grid:damage(arm[i], 255); gone += 1 end
		f.rev = 1
		parts = model:parts(f)
		local left = part(parts, "LeftArm")
		expect.near(left.left, 1 - gone / #arm, 1e-6); expect.equal(left.lost, false)
		expect.truthy(HudModel.hurt(left) > 0.3 and HudModel.hurt(left) < 0.8); expect.equal(part(parts, "RightArm").left, 1)
		f.state.missing = { LeftArm = true }
		left = part(model:parts(f), "LeftArm")
		expect.equal(left.lost, true, "useless is gone"); expect.equal(HudModel.hurt(left), 1)
		f.alive = false
		expect.equal(part(model:parts(f), "Head").lost, true)
		model:prune({}); expect.equal(next(model.known), nil)
	end)

	t.test("hud: plates of an armoured body are parts of their own", function()
		for _, name in { "Brute", "Player" } do
			local f = fighter(1, name)
			local plates = {}
			for _, p in HudModel.new():parts(f) do if p.kind == "Plate" then table.insert(plates, p) end end
			local expected = 0
			for _, p in f.kit.body.parts do if p.kind == "Plate" then expected += 1 end end
			expect.equal(#plates, expected, name)
			for _, p in plates do expect.equal(p.left, 1); expect.equal(p.lost, false) end
		end
	end)

	t.test("hud: the line at the top belongs to the great opponent the fight is about", function()
		local model = HudModel.new()
		local champion, colossus, raider = fighter(2, "Brute", Vector3.new(20, 0, 0)), fighter(3, "Brute", Vector3.new(26, 0, 0)), fighter(4, "Raider", Vector3.new(3, 0, 0))
		local function named(f, name) f.kit = setmetatable({ name = name }, { __index = f.kit }) end
		named(champion, "Champion"); named(colossus, "Colossus")
		local all = { [2] = champion, [3] = colossus, [4] = raider }
		expect.equal(model:foeOf(all, Vector3.zero).title, "The Champion")
		colossus.state.frame = CFrame.new(12, 0, 0)
		expect.equal(model:foeOf(all, Vector3.zero).id, 2, "not from one step to the next")
		colossus.state.frame = CFrame.new(5, 0, 0)
		expect.equal(model:foeOf(all, Vector3.zero).id, 3)
		colossus.alive = false
		expect.equal(model:foeOf(all, Vector3.zero).id, 2)
		champion.state.frame = CFrame.new(200, 0, 0)
		expect.equal(model:foeOf(all, Vector3.zero), nil); expect.equal(model:foeOf(all, nil), nil)
	end)

	t.test("hud: slots show what is carried, held and charged; swapping skips empty places", function()
		local charged = { Katana = 1, Longsword = 0.4 }
		local weapons = { Katana = { ultimate = "FlashDash" }, Longsword = { ultimate = "AirSlash" }, Gladius = {} }
		local slots = HudModel.slots({ "Longsword", nil, "Katana" }, "Longsword", weapons, function(id) return charged[id] or 0 end)
		expect.equal(#slots, 3)
		expect.equal(slots[1].held, true); expect.equal(slots[1].ready, false); expect.equal(slots[1].meter, 0.4)
		expect.equal(slots[2].weapon, nil); expect.equal(slots[2].held, false)
		expect.equal(slots[3].ready, true); expect.equal(slots[3].held, false)
		expect.equal(HudModel.slots({ "Gladius" }, nil, weapons, function() return 1 end)[1].ready, false, "without an ultimate")
		expect.equal(HudModel.after({ "Longsword", nil, "Katana" }, "Longsword"), 3); expect.equal(HudModel.after({ "Longsword", nil, "Katana" }, "Katana"), 1)
		expect.equal(HudModel.after({ "Longsword" }, "Longsword"), nil); expect.equal(HudModel.after({ nil, "Katana" }, nil), 2); expect.equal(HudModel.after({}, nil), nil)
	end)

	t.test("hud: the course of the game in words: who comes, the fight, its end, and what a fallen player waits for", function()
		local model = HudModel.new()
		local function course(phase, extra)
			local a = { Phase = phase, Title = "The Pit", Wave = 1, Waves = 6, Left = 2, Kinds = "Gladiator,Raider,Raider", Until = 0, Return = 20, Boss = false }
			for k, v in extra or {} do a[k] = v end
			return HudModel.course(a)
		end
		expect.equal(HudModel.course({}), nil, "a server without encounters"); expect.equal(course("Empty"), nil)
		local word, count = model:word(course("Breath", { Until = 108 }), true, 100)
		expect.equal(word.strength, 0, "it comes up"); expect.equal(count, nil)
		word = model:word(course("Breath", { Until = 108 }), true, 101.5)
		expect.equal(word.title, "THE PIT"); expect.equal(word.below, "Gladiator, Raider x2 in 7"); expect.equal(word.strength, 1)
		expect.equal(model:word(course("Breath", { Wave = 3 }), true, 102).title, "WAVE 3 OF 6")
		expect.equal(model:word(course("Breath", { Boss = true, Kinds = "Ravager,Gladiator" }), true, 102).title, "THE RAVAGER")
		word, count = model:word(course("Fight"), true, 108); expect.equal(count, "WAVE 1 / 6   2 LEFT")
		word = model:word(course("Fight"), true, 109); expect.equal(word.title, "FIGHT")
		expect.equal(model:word(course("Fight"), true, 111), nil, "it goes again")
		-- fallen: first the own end, then how long it lasts
		expect.equal(model:word(course("Fight"), false, 120), nil); expect.equal(model:word(course("Fight"), false, 122), nil)
		word, count = model:word(course("Fight"), false, 125)
		expect.equal(word.title, "FALLEN"); expect.equal(word.below, "Back in 15, or with the next wave"); expect.truthy(count)
		expect.equal(model:word(course("Fight"), true, 141), nil, "back")
		expect.equal(model:word(course("Won"), true, 150).title, "WAVE CLEARED")
		expect.equal(model:word(course("Won", { Boss = true, Kinds = "Brute" }), true, 151).title, "BRUTE HAS FALLEN")
		word = model:word(course("Lost"), false, 160); expect.equal(word.title, "DEFEATED"); expect.equal(word.grave, true)
	end)

	t.test("hud: a fallen player watches the others, players first, and can go through them", function()
		local Spectate = require(ReplicatedStorage.VoxelNet.Spectate)
		local function f(name, alive) return { alive = alive ~= false, kit = { name = name } } end
		local all = { [2] = f("Raider"), [3] = f("Player"), [5] = f("Player"), [7] = f("Player", false), [9] = f("Player") }
		expect.equal(Spectate.choose(all, 9, nil, 0), 3)
		expect.equal(Spectate.choose(all, 9, 5, 0), 5, "stays"); expect.equal(Spectate.choose(all, 9, 3, 1), 5); expect.equal(Spectate.choose(all, 9, 5, 1), 2); expect.equal(Spectate.choose(all, 9, 2, 1), 3)
		expect.equal(Spectate.choose(all, 9, 3, -1), 2)
		all[5].alive = false; expect.equal(Spectate.choose(all, 9, 5, 0), 3, "that one fell too")
		expect.equal(Spectate.choose({ [9] = f("Player") }, 9, nil, 0), nil)
	end)

	t.test("hud: a mark stands over a gate in view, and at the edge on the shorter way round to any other", function()
		local screen, margin = Vector2.new(1280, 720), 56
		for degrees = -175, 175, 5 do
			local a = math.rad(degrees) -- to the right of where the camera looks
			local at, angle, over = HudModel.pointer(CFrame.new(5, 8, 5) * CFrame.Angles(0, 0.7, 0) * CFrame.Angles(math.rad(-20), 0, 0), 70, screen,
				Vector3.new(5, 21, 5) + (CFrame.Angles(0, 0.7, 0) * Vector3.new(math.sin(a), 0, -math.cos(a))) * 40, margin)
			expect.truthy(at.X >= margin - 1e-3 and at.X <= screen.X - margin + 1e-3 and at.Y >= margin - 1e-3 and at.Y <= screen.Y - margin + 1e-3, `{degrees}: on the screen`)
			if math.abs(degrees) <= 40 then
				expect.truthy(over, `{degrees} in view`); expect.equal(angle, 90)
				expect.truthy(degrees == 0 or (at.X > 640) == (degrees > 0))
			elseif math.abs(degrees) >= 60 then
				expect.truthy(not over, `{degrees} out of view`); expect.equal(angle, if degrees > 0 then 0 else 180)
			end
		end
		expect.equal(#HudModel.gates({ Gate1 = Vector3.zero, Gate2 = Vector3.xAxis, Phase = "Fight" }), 2); expect.equal(#HudModel.gates({}), 0)
	end)

	t.test("camera: over the left shoulder; a level blow stays level, and the view is moved but not turned", function()
		local Shoulder = require(game:GetService("ReplicatedStorage").VoxelNet.Shoulder)
		local open = function() return 1 end
		for turn = 0, 330, 30 do
			local stands = CFrame.new(3, 23, 7) * CFrame.Angles(0, math.rad(turn), 0)
			local camera = Shoulder.behind(stands)
			expect.equal(Shoulder.aim(camera.LookVector), 0, "who begins there strikes level")
			expect.truthy((camera.LookVector * Vector3.new(1, 0, 1)).Unit:Dot(stands.LookVector) > 0.99999, "and faces the way the body stood")
			for _, off in { 0, 50, 180 } do -- the body looks elsewhere: the side is still the camera's
				local capsule = stands * CFrame.Angles(0, math.rad(off), 0)
				local world = capsule:VectorToWorldSpace(Shoulder.step(Shoulder.new(), capsule, camera.LookVector, open, 1 / 60))
				local seen = camera:VectorToObjectSpace(world * Vector3.new(1, 0, 1))
				expect.near(seen.X, Shoulder.OFFSET.X, 1e-3); expect.near(world.Y, Shoulder.OFFSET.Y, 1e-3); expect.near(seen.Z, 0, 1e-3)
			end
		end
		local function looks(degrees) return Vector3.new(0, math.sin(math.rad(degrees)), -math.cos(math.rad(degrees))) end
		expect.equal(Shoulder.aim(looks(0)), 20); expect.equal(Shoulder.aim(looks(-75)), -55); expect.equal(Shoulder.aim(looks(-80)), -55); expect.equal(Shoulder.aim(looks(15)), 35); expect.equal(Shoulder.aim(looks(60)), 35)
		-- a wall comes near on the left, and goes again: no step larger than a tenth of a stud in a frame
		local shoulder, last, gap = Shoulder.new(), Shoulder.OFFSET.X, 4
		local function room(_, way) return math.min(1, gap / way.Magnitude) end
		for i = 1, 240 do
			gap = if i < 90 then math.max(0.3, 4 - i * 0.2) elseif i > 150 then 4 else 0.3 -- walks up to it at 12 studs/s
			local x = Shoulder.step(shoulder, CFrame.new(), Vector3.new(0, -0.3, -1), room, 1 / 60).X
			expect.truthy(math.abs(x - last) < 0.21, `a step of {math.abs(x - last)}`)
			expect.truthy(-x < gap + 0.25, `{-x} studs aside with the wall at {gap}`)
			if i == 149 then expect.near(x, 0, 0.02) elseif i == 240 then expect.near(x, Shoulder.OFFSET.X, 0.02) end
			last = x
		end
	end)

	t.test("hud: names, scale, and touch buttons that a thumb can tell apart", function()
		expect.equal(HudModel.label("LeftArm"), "L ARM"); expect.equal(HudModel.label("FrontRightLeg"), "FRONT R LEG"); expect.equal(HudModel.label("Core"), "CORE")
		expect.equal(HudModel.scale(Vector2.new(1280, 720)), 1); expect.equal(HudModel.scale(Vector2.new(667, 375)), 0.8); expect.equal(HudModel.scale(Vector2.new(3840, 2160)), 1.6)
		local list = {}
		for name, b in HudModel.TOUCH do table.insert(list, { name = name, b = b }) end
		for i, one in list do
			local a = one.b
			expect.truthy(a.size >= 48, `{one.name} is large enough`)
			expect.truthy(a.x - a.size / 2 >= 8 and a.y - a.size / 2 >= 4, `{one.name} is on the screen`)
			expect.truthy(a.x + a.size / 2 <= 245 and a.y + a.size / 2 <= 245, `{one.name} leaves room for the rest of a phone`)
			for j = i + 1, #list do
				local c = list[j].b
				local gap = math.sqrt((a.x - c.x) ^ 2 + (a.y - c.y) ^ 2) - (a.size + c.size) / 2
				expect.truthy(gap >= 4, `{one.name} and {list[j].name}: {gap}`)
			end
		end
	end)
end
