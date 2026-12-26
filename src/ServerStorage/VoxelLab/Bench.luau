-- Disposable benchmarks. Run on the server during Play. Every number returned is measured.
-- While a scenario runs, workspace attribute BenchPhase holds its name so a client-side sampler can bucket frames.
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local AssetService = game:GetService("AssetService")
local Core = game:GetService("ReplicatedStorage").VoxelCore
local Lab = script.Parent
local Mannequin = require(Core.Mannequin)
local VoxelView = require(Core.VoxelView)
local Attack = require(Core.Attack)
local Humanoid = require(Core.Humanoid)
local Weapons = require(Core.Weapons)
local World = require(Lab.World)
local Arena = require(Lab.Arena)
local Character = require(Lab.Character)
local PlayerBinding = require(Lab.Net.PlayerBinding)

local Bench = {}
local ORIGIN = CFrame.new(0, 0, -120)

local function pct(list, p)
	table.sort(list)
	return list[math.clamp(math.ceil(#list * p), 1, #list)] or 0
end
local function newFolder()
	local f = Instance.new("Folder"); f.Name = "Bench"; f.Parent = workspace
	return f
end
local function corner(at) return at * CFrame.new(-1.65, 0, -0.45) end

-- Whole swing in one call: sweep cost and cut cost, without waiting for real time.
local function swing(w, name, at)
	local a = Attack.new(1, Attack.SWINGS[name], at * CFrame.new(0, 0, 2.6))
	local t0 = os.clock()
	local reports
	while not reports do
		local segments, done = a:advance(1 / 60)
		w:sweep(a, segments)
		if done then t0 = (os.clock() - t0) * 1000; reports = w:commit(a) end
	end
	return t0, reports
end

-- 1. Script cost per operation. Median and worst of n fresh mannequins, diagonal cut.
function Bench.cost(n)
	local out = {}
	for _, c in { { 1, "Greedy" }, { 1, "Voxel" }, { 2, "Greedy" }, { 2, "Voxel" }, { 3, "Greedy" } } do
		local m = { grid = {}, spawn = {}, sweep = {}, mutate = {}, connect = {}, bridge = {}, view = {}, split = {}, total = {} }
		local voxels, parts, after, destroyed
		for _ = 1, n do
			local f = newFolder()
			local w = World.new(f, c[2])
			local t0 = os.clock()
			local g = Mannequin.build(c[1], 0.3, 1)
			local t1 = os.clock()
			local s = w:spawn(g, corner(ORIGIN), true)
			local t2 = os.clock()
			voxels, parts = g.count, s.view.boxCount
			RunService.Heartbeat:Wait()
			local sweep, reports = swing(w, "Diagonal", ORIGIN)
			local r = reports[1]
			table.insert(m.grid, (t1 - t0) * 1000); table.insert(m.spawn, (t2 - t1) * 1000); table.insert(m.sweep, sweep)
			for k, v in r.ms do table.insert(m[k], v) end
			destroyed, after = r.destroyed, 0
			for _, st in w.structures do after += st.view.boxCount end
			RunService.Heartbeat:Wait()
			f:Destroy()
			RunService.Heartbeat:Wait()
		end
		local line = { `res {c[1]} {c[2]}: {voxels} voxels, parts {parts}->{after}, destroyed {destroyed}` }
		for _, k in { "grid", "spawn", "sweep", "mutate", "connect", "bridge", "view", "split", "total" } do
			table.insert(line, string.format("%s %.2f/%.2f", k, pct(m[k], 0.5), pct(m[k], 1)))
		end
		table.insert(out, table.concat(line, " | "))
	end
	return table.concat(out, "\n")
end

-- Samples server frames for a while. Heartbeat interval is wall-clock, so it includes everything in the process.
local function sample(label, seconds)
	local dt, phys, hb = {}, {}, {}
	local moving, contacts = 0, 0
	local t = 0
	local prev = os.clock()
	while t < seconds do
		t += RunService.Heartbeat:Wait()
		local now = os.clock()
		table.insert(dt, (now - prev) * 1000); prev = now
		table.insert(phys, Stats.PhysicsStepTime * 1000); table.insert(hb, Stats.HeartbeatTime * 1000)
		moving = math.max(moving, Stats.MovingPrimitivesCount); contacts = math.max(contacts, Stats.ContactsCount)
	end
	return string.format("%s: frame ms p50 %.1f p95 %.1f max %.1f | physics ms p50 %.2f p95 %.2f max %.2f | heartbeat ms p50 %.2f max %.2f | peak moving %d contacts %d",
		label, pct(dt, 0.5), pct(dt, 0.95), pct(dt, 1), pct(phys, 0.5), pct(phys, 0.95), pct(phys, 1), pct(hb, 0.5), pct(hb, 1), moving, contacts)
end

-- 2. Physics representations. Identical content: `copies` severed upper bodies (cut from the same waist cut)
-- dropped from the same height. Voxel = every voxel free. Component = welded boxes. Hybrid = component + 12 cubes.
function Bench.physics(resolution, copies, seconds)
	local out = {}
	for _, kind in { "Baseline", "Component", "Hybrid", "Voxel" } do
		local f = newFolder()
		local bodies, parts = 0, 0
		workspace:SetAttribute("BenchPhase", `r{resolution}x{copies} {kind}`)
		if kind ~= "Baseline" then
			for i = 1, copies do
				local at = ORIGIN * CFrame.new(((i - 1) % 4 - 1.5) * 7, 1.5, -((i - 1) // 4) * 7)
				local g = Mannequin.build(resolution, 0.3, 1)
				for _, idx in g:occupied() do
					local _, y = g:coords(idx)
					if y < 9 * resolution then g:damage(idx, 255) end
				end
				if kind == "Voxel" then
					for _, idx in g:occupied() do
						local p = Instance.new("Part")
						p.Size = Vector3.one * g.voxelSize; p.CanTouch = false
						p.CFrame = corner(at) * CFrame.new(g:center(idx)); p.Parent = f
						bodies += 1; parts += 1
					end
				else
					local v = VoxelView.new("b", corner(at), "Greedy", false, f)
					v:cover(g, g:occupied())
					v.root:SetNetworkOwner(nil)
					bodies += 1; parts += v.boxCount
					if kind == "Hybrid" then
						for k = 1, 12 do
							local p = Instance.new("Part")
							p.Size = Vector3.one * g.voxelSize * 0.9; p.CanTouch = false
							p.CFrame = at * CFrame.new((k - 6.5) * 0.25, 2.5, 0.8); p.Parent = f
							p.AssemblyLinearVelocity = Vector3.new(k - 6, 8, 10)
							bodies += 1; parts += 1
						end
					end
				end
				if kind == "Voxel" then task.wait() end
			end
		end
		table.insert(out, `{kind}: {bodies} bodies, {parts} parts | ` .. sample("", seconds))
		f:Destroy()
		workspace:SetAttribute("BenchPhase", "")
		task.wait(1)
	end
	return table.concat(out, "\n")
end

-- 4. Repeated attacks and resets: growth of instances and memory.
function Bench.soak(rounds)
	local f = newFolder()
	local w = World.new(f)
	local names = { "Waist", "Diagonal", "Vertical", "Neck", "Arm", "Legs" }
	local out, worst, cuts = {}, 0, 0
	local function mark(label)
		table.insert(out, string.format("%s: Luau heap %.1f MB, total %.0f MB, instances %d", label, gcinfo() / 1024, Stats:GetTotalMemoryUsageMb(), Stats.InstanceCount))
	end
	task.wait(6); mark("start")
	for round = 1, rounds do
		w:clear()
		w:spawn(Mannequin.build(1, 0.3, 1), corner(ORIGIN), true)
		for _, name in names do
			local _, reports = swing(w, name, ORIGIN)
			for _, r in reports do worst = math.max(worst, r.ms.total); cuts += 1 end
			for _ = 1, 6 do RunService.Heartbeat:Wait(); w:endStep() end
		end
		if round == rounds // 2 then mark(`after {round} rounds`) end
	end
	w:clear(); task.wait(6); mark(`after {rounds} rounds, cleared`)
	f:Destroy()
	table.insert(out, string.format("%d attacks, %d cuts, worst single cut %.2f ms", rounds * #names, cuts, worst))
	return table.concat(out, "\n")
end

-- 5. EditableMesh as an alternative renderer: exposed faces of the diagonal-cut body, unmerged.
function Bench.mesh()
	local out = {}
	local DIR = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
	for res = 1, 3 do
		local ok, err = pcall(function()
			local g = Mannequin.build(res, 0.3, 1)
			local t0 = os.clock()
			local mesh = AssetService:CreateEditableMesh()
			local quads = 0
			for _, idx in g:occupied() do
				local c = g:center(idx)
				for d, off in g.offsets do
					if not g:isOccupied(idx + off) then
						local n = Vector3.new(DIR[d][1], DIR[d][2], DIR[d][3])
						local u = if d <= 2 then Vector3.yAxis else Vector3.xAxis
						local v = n:Cross(u)
						local h = g.voxelSize / 2
						local a = mesh:AddVertex(c + (n - u - v) * h); local b = mesh:AddVertex(c + (n + u - v) * h)
						local e = mesh:AddVertex(c + (n + u + v) * h); local k = mesh:AddVertex(c + (n - u + v) * h)
						mesh:AddTriangle(a, b, e); mesh:AddTriangle(a, e, k)
						quads += 1
					end
				end
			end
			local t1 = os.clock()
			local times = {}
			for _, fidelity in { Enum.CollisionFidelity.Box, Enum.CollisionFidelity.PreciseConvexDecomposition } do
				local t2 = os.clock()
				local part = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), { CollisionFidelity = fidelity })
				table.insert(times, string.format("%s %.1f ms", fidelity.Name, (os.clock() - t2) * 1000))
				part:Destroy()
			end
			mesh:Destroy()
			table.insert(out, string.format("EditableMesh res %d: %d tris, build %.1f ms, CreateMeshPartAsync %s", res, quads * 2, (t1 - t0) * 1000, table.concat(times, ", ")))
		end)
		if not ok then table.insert(out, `EditableMesh res {res}: FAILED {err}`) end
		task.wait(0.2)
	end
	return table.concat(out, "\n")
end

-- 6. Cost of articulation. Three targets get the same scripted diagonal swing:
--   static  = the Task 01 mannequin (one rigid frame)
--   rest    = articulated, 12 bones, held in the rest pose, so it loses exactly the same voxels as static
--   walking = articulated and walking through the swing
function Bench.articulation(n)
	local REST = setmetatable({ animate = function() return {} end }, { __index = Humanoid })
	local out = {}
	for res = 1, 3 do
		for _, kind in { "static", "rest", "walking" } do
			local keys = { "spawn", "solve", "apply", "step", "sweep", "connect", "bridge", "view", "split", "total" }
			local m = { mutate = {} }
			for _, k in keys do m[k] = {} end
			local voxels, parts, after, destroyed
			for _ = 1, n do
				local f = newFolder()
				local w = World.new(f)
				local c, s
				local t0 = os.clock()
				if kind == "static" then
					s = w:spawn(Mannequin.build(res, 0.3, 1), corner(ORIGIN), true)
				else
					local at = if kind == "walking" then ORIGIN * CFrame.new(0, 0, 2.2) else ORIGIN
					c = Character.new(w, if kind == "rest" then REST else Humanoid, at, res, nil)
					s = c.structure
					if kind == "walking" then c.speed = 8 end
				end
				table.insert(m.spawn, (os.clock() - t0) * 1000)
				voxels, parts = s.grid.count, s.view.boxCount
				RunService.Heartbeat:Wait()
				if c then
					-- one real step at a time, so engine work caused by the pose write is not hidden between reads
					t0 = os.clock(); for _ = 1, 20 do c:solve(c.now) end
					table.insert(m.solve, (os.clock() - t0) * 1000 / 20)
					local corner1, poses = c:solve(c.now)
					t0 = os.clock(); s.view:setPoses(corner1, poses)
					table.insert(m.apply, (os.clock() - t0) * 1000)
				end
				local a = Attack.new(1, Attack.SWINGS.Diagonal, ORIGIN * CFrame.new(0, 0, 2.6))
				local sweep, reports = 0, nil
				while not reports do
					if c then
						t0 = os.clock(); c:step(1 / 60)
						table.insert(m.step, (os.clock() - t0) * 1000)
					end
					local segments, done = a:advance(1 / 60)
					t0 = os.clock(); w:sweep(a, segments)
					sweep += (os.clock() - t0) * 1000
					if done then reports = w:commit(a) end
					w:endStep()
				end
				table.insert(m.sweep, sweep)
				local r = reports[1]
				if r then
					for k, v in r.ms do table.insert(m[k], v) end
					destroyed, after = r.destroyed, 0
					for _, st in w.structures do after += st.view.boxCount end
				end
				RunService.Heartbeat:Wait()
				f:Destroy()
				RunService.Heartbeat:Wait()
			end
			local line = { `res {res} {kind}: {voxels} voxels, parts {parts}->{after}, destroyed {destroyed}` }
			for _, k in keys do
				if #m[k] > 0 then table.insert(line, string.format("%s %.3f/%.2f", k, pct(m[k], 0.5), pct(m[k], 1))) end
			end
			table.insert(out, table.concat(line, " | "))
		end
	end
	return table.concat(out, "\n")
end

-- 7. A real fight: 2, 4, 8 or 16 fighters in ONE arena, so every swing is tested against every body.
-- One call is one row of the matrix and takes about 3 + seconds. layout "melee": a ring, everyone in reach of a
-- neighbour; "duel": separate pairs; "idle" and "walk": the ring with nobody attacking, standing or walking in circles.
-- A row is INVALID when the driver errored, or (melee and duel) nothing was attacked or nothing was cut.
-- Built like CombatServer: standing bodies in a server-made Camera (not replicated), no loose cubes, voxel collision group.
-- Server numbers only. In a solo Play session the client shares the process: use a server + client test for totals.
local function summary(list)
	if #list == 0 then return "-" end
	return string.format("%.2f/%.2f/%.2f", pct(list, 0.5), pct(list, 0.95), pct(list, 1))
end

-- cast: { { kitName, weapon } }, taken in turn; nil: block mannequins with swords, as all results before 2026-12-25.
Bench.CAST = { { "Player", "Longsword" }, { "Raider", "Katana" }, { "Brute", "Hammer" }, { "Raider", "Longsword" } }
function Bench.arena(fighters, seconds, layout, resolution, cast)
	seconds, layout, resolution = seconds or 20, layout or "melee", resolution or 1
	assert(layout == "melee" or layout == "duel" or layout == "idle" or layout == "walk", `unknown layout {layout}`)
	local peaceful = layout == "idle" or layout == "walk"
	local folder = newFolder()
	local hidden = Instance.new("Camera")
	hidden.Name = "BenchBodies"
	hidden.Parent = workspace
	local series = {}
	local function add(k, v)
		local list = series[k]
		if not list then list = {}; series[k] = list end
		table.insert(list, v)
	end
	local attacks, cuts, destroyed, detached, respawns, clashes = 0, 0, 0, 0, 0, 0
	local arena
	local ok, err = pcall(function()
		pcall(PlayerBinding.setupCollisions) -- already registered when the combat server runs
		arena = Arena.new(folder, { resolution = resolution, hidden = hidden, collisionGroup = PlayerBinding.VOXEL_GROUP, looseCubes = false })
		arena.listener = { clash = function() clashes += 1 end }
		local world = arena.world
		local sweepTime, commitTime = 0, 0
		local sweep, commit, commitAll = world.sweep, world.commit, world.commitAll
		local function timed(fn, into)
			return function(...)
				local t0 = os.clock()
				local result = fn(...)
				into(os.clock() - t0)
				return result
			end
		end
		world.sweep = timed(sweep, function(d) sweepTime += d end)
		-- commit may call commitAll: only the outermost call is counted
		local inCommit = false
		local function committing(fn)
			return function(...)
				if inCommit then return fn(...) end
				inCommit = true
				local t0 = os.clock()
				local result = fn(...)
				commitTime += os.clock() - t0
				inCommit = false
				return result
			end
		end
		world.commit, world.commitAll = committing(commit), committing(commitAll)

		local slots, list = {}, {}
		for i = 1, fighters do
			local at
			if layout ~= "duel" then
				local angle = (i - 1) / fighters * 2 * math.pi
				at = ORIGIN * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, math.max(1.7, fighters * 2.6 / (2 * math.pi)))
			else
				local pair, side = (i - 1) // 2, (i - 1) % 2
				local base = ORIGIN * CFrame.new((pair % 4 - 1.5) * 14, 0, -(pair // 4) * 14)
				at = if side == 0 then base else base * CFrame.new(0, 0, -3.4) * CFrame.Angles(0, math.pi, 0)
			end
			slots[i] = { at = at, next = (i - 1) / fighters * 0.75 }
		end
		local function place(i)
			local role = if cast then cast[(i - 1) % #cast + 1] else nil
			list[i] = if role then arena:spawn({ kitName = role[1], frame = slots[i].at, weapon = role[2] })
				else arena:spawn({ kit = Humanoid, frame = slots[i].at, weapon = "Sword" })
			if layout == "walk" then list[i].character.speed, list[i].character.turn = 4, 1.2 end
		end
		for i = 1, fighters do place(i) end

		local rng = Random.new(1)
		local clock, poll = 0, 0
		local function frame(dt, measure)
			clock += dt
			for i, f in list do
				local action = f.character.now.action
				if not f.status.alive or (f.status.arms == 0 and not action) then
					arena:remove(f); place(i)
					respawns += 1
				elseif not peaceful and clock >= slots[i].next then
					slots[i].next = clock + 0.9
					f.character.turn = rng:NextNumber(-1, 1)
					local held = f.character.now.weapon
					local openers = if held then Weapons.get(held).openers else { "Kick" }
					local move = openers[rng:NextInteger(1, #openers)]
					if arena:request(f, { kind = "Attack", move = move, pitch = rng:NextNumber(-0.8, 0.4) }) and measure then
						attacks += 1
					end
				end
			end
			sweepTime, commitTime = 0, 0
			local t0 = os.clock()
			local reports = arena:step(dt)
			local took = (os.clock() - t0) * 1000
			if not measure then return end
			add("step", took); add("sweep", sweepTime * 1000); add("commit", commitTime * 1000)
			for _, r in reports do
				if r.destroyed > 0 then cuts += 1 end
				destroyed += r.destroyed; detached += r.detached
				add("connectivity", r.ms.connect + r.ms.bridge); add("cut", r.ms.total)
			end
		end
		local function census()
			local parts = 0
			for _, s in world.structures do parts += s.view.boxCount end
			local seen, assemblies = {}, 0
			for _, container in { folder, hidden } do
				for _, p in container:GetDescendants() do
					if p:IsA("BasePart") then
						local root = p.AssemblyRootPart
						if root and not root.Anchored and not seen[root] then seen[root] = true; assemblies += 1 end
					end
				end
			end
			add("parts", parts); add("assemblies", assemblies); add("structures", #world.structures); add("drops", #world.drops)
			add("moving", Stats.MovingPrimitivesCount); add("contacts", Stats.ContactsCount)
			add("sendKbps", Stats.DataSendKbps); add("recvKbps", Stats.DataReceiveKbps); add("physicsSendKbps", Stats.PhysicsSendKbps)
			add("memoryMb", Stats:GetTotalMemoryUsageMb()); add("heapMb", gcinfo() / 1024); add("instances", Stats.InstanceCount)
		end
		local t = 0
		while t < 3 + seconds do
			local dt = RunService.Heartbeat:Wait()
			t += dt
			local measure = t > 3
			if measure then
				workspace:SetAttribute("BenchPhase", `{layout} n{fighters} r{resolution}`)
				add("frame", dt * 1000)
				add("heartbeat", Stats.HeartbeatTime * 1000); add("physics", Stats.PhysicsStepTime * 1000)
				poll += dt
				if poll >= 0.5 then poll = 0; census() end
			end
			frame(dt, measure)
		end
	end)
	workspace:SetAttribute("BenchPhase", "")
	if arena then pcall(arena.clear, arena) end
	folder:Destroy()
	hidden:Destroy()

	local head = `arena {if cast then "new cast " else ""}{layout} n{fighters} r{resolution} {seconds}s`
	if not ok then return `INVALID {head}: driver error: {err}` end
	if not peaceful and (attacks == 0 or cuts == 0) then return `INVALID {head}: {attacks} attacks, {cuts} cuts` end
	local lines = { `{head}: {attacks} attacks, {cuts} cuts, {destroyed} voxels destroyed, {detached} pieces, {clashes} clashes, {respawns} respawns` }
	for _, group in {
		{ "server ms p50/p95/max", { "frame", "heartbeat", "physics", "step", "sweep", "commit", "cut", "connectivity" } },
		{ "scene p50/p95/max", { "parts", "assemblies", "structures", "drops", "moving", "contacts" } },
		{ "memory and network p50/p95/max", { "memoryMb", "heapMb", "instances", "sendKbps", "recvKbps", "physicsSendKbps" } },
	} do
		local out = {}
		for _, k in group[2] do table.insert(out, `{k} {summary(series[k] or {})}`) end
		table.insert(lines, `{group[1]}: {table.concat(out, " | ")}`)
	end
	return table.concat(lines, "\n")
end

-- 8. What destruction costs the server, body by body, as in the arena: hidden standing bodies, no loose cubes. n bodies per
-- row, each struck in this order: a scratch of six voxels, a cut through a leg, and then either death (the body is left to
-- physics) or World:shatter. ms as median/worst; parts = what the engine gets. Monsters are the box stand-ins of UnitTest.
-- Last row: one box as VoxelView makes it, against a clone of a finished one.
function Bench.destruction(n)
	n = n or 10
	local Kit = require(Core.Kit)
	local Monsters = require(game:GetService("ServerStorage").UnitTest.Monsters)
	local out = {}
	local function layer(s, bone, at)
		local g, low, high, list = s.grid, math.huge, -math.huge, {}
		for _, idx in g:occupied() do
			if buffer.readu8(g.bone, idx) == bone then
				local _, y = g:coords(idx)
				low, high = math.min(low, y), math.max(high, y)
				table.insert(list, idx)
			end
		end
		local y = math.floor(low + at * (high + 1 - low))
		local hits = { map = {}, at = {}, order = {}, duplicates = 0 }
		for _, idx in list do
			if select(2, g:coords(idx)) == y then
				hits.map[idx] = Vector3.new(0, 0, 40)
				table.insert(hits.order, idx)
			end
		end
		return hits
	end
	for _, name in { "Player", "Raider", "Brute", "Ravager", "Stalker", "Colossus" } do
		local kit = if Monsters[name] then Kit.load(Monsters[name]()) else Kit.get(name)
		local trunk, leg = if name == "Stalker" then "Chest" else "Torso", if name == "Stalker" then "FrontLeftUpper" else "LeftThigh"
		local m = { spawn = {}, scratch = {}, leg = {}, split = {}, death = {}, shatter = {} }
		local parts = {}
		for i = 1, 2 * n do
			local f, store = newFolder(), newFolder()
			store.Parent = nil
			local w = World.new(f, "Greedy", { looseCubes = false, hidden = store, collisionGroup = "Default" })
			local t0 = os.clock()
			local c = Character.new(w, kit, ORIGIN, 1)
			table.insert(m.spawn, (os.clock() - t0) * 1000)
			local s = c.structure
			local scratch = layer(s, c.rig.index[trunk], 0.5)
			for k = #scratch.order, 7, -1 do
				scratch.map[scratch.order[k]] = nil
				scratch.order[k] = nil
			end
			table.insert(m.scratch, w:cut(s, scratch, 255).ms.total)
			local r = w:cut(s, layer(s, c.rig.index[leg], 0.5), 255)
			table.insert(m.leg, r.ms.total); table.insert(m.split, r.ms.split)
			local kind = if i % 2 == 0 then "death" else "shatter"
			t0 = os.clock()
			if kind == "death" then w:release(s) else w:shatter(s, ORIGIN.Position + Vector3.yAxis * 3, Vector3.new(0, 0, 60)) end
			table.insert(m[kind], (os.clock() - t0) * 1000)
			parts[kind] = 0
			for _, other in w.structures do parts[kind] += other.view.boxCount end
			RunService.Heartbeat:Wait()
			w:clear(); f:Destroy(); store:Destroy()
			RunService.Heartbeat:Wait()
		end
		local line = { name }
		for _, key in { "spawn", "scratch", "leg", "split", "death", "shatter" } do
			table.insert(line, string.format("%s %.2f/%.2f", key, pct(m[key], 0.5), pct(m[key], 1)))
		end
		table.insert(out, table.concat(line, " | ") .. ` | parts {parts.death} dead, {parts.shatter} shattered`)
	end
	local f = newFolder()
	local model = Instance.new("Model"); model.Parent = f
	local root = Instance.new("Part"); root.Anchored = true; root.Parent = model
	local function finish(part, weld, i)
		part.Name, part.Size, part.Color, part.Material = `V_{i}_0_0`, Vector3.new(1, 1, 1), Color3.new(1, 0, 0), Enum.Material.SmoothPlastic
		part.CFrame = CFrame.new(i, 50, 0); weld.Part0 = root; weld.C0 = CFrame.new(i, 0, 0)
	end
	local template = Instance.new("Part"); template.TopSurface, template.BottomSurface, template.CanTouch = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth, false
	local held = Instance.new("Weld"); held.Part1 = template; held.Parent = template
	local t0 = os.clock()
	for i = 1, 500 do
		local part, weld = Instance.new("Part"), Instance.new("Weld")
		part.TopSurface, part.BottomSurface, part.CanTouch = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth, false
		finish(part, weld, i); weld.Part1 = part; weld.Parent = part; part.Parent = model
	end
	local made = os.clock() - t0
	model:ClearAllChildren(); root = Instance.new("Part"); root.Anchored = true; root.Parent = model
	t0 = os.clock()
	for i = 1, 500 do
		local part = template:Clone()
		finish(part, part:FindFirstChildOfClass("Weld"), i); part.Parent = model
	end
	table.insert(out, string.format("one box: made %.1f us, cloned %.1f us", made * 2000, (os.clock() - t0) * 2000))
	f:Destroy()
	return table.concat(out, "\n")
end

return Bench
