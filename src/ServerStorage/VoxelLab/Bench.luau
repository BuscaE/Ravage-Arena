-- Disposable benchmarks. Run on the server during Play. Every number returned is measured.
-- While a scenario runs, workspace attribute BenchPhase holds its name so a client-side sampler can bucket frames.
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local AssetService = game:GetService("AssetService")
local Lab = script.Parent
local Core = game:GetService("ReplicatedStorage").VoxelCore
local Mannequin = require(Core.Mannequin)
local VoxelView = require(Core.VoxelView)
local Attack = require(Core.Attack)
local World = require(Lab.World)
local Humanoid = require(Core.Humanoid)
local Character = require(Lab.Character)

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
		table.insert(phys, Stats.PhysicsStepTimeMs); table.insert(hb, Stats.HeartbeatTimeMs)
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

-- 3. Several characters cut on the same frame, through the real pipeline.
function Bench.crowd(resolution, count)
	local worlds = {}
	for i = 1, count do
		local f = newFolder()
		local at = ORIGIN * CFrame.new(((i - 1) % 4 - 1.5) * 9, 0, -((i - 1) // 4) * 9)
		local w = World.new(f)
		w:spawn(Mannequin.build(resolution, 0.3, 1), corner(at), true)
		worlds[i] = { w, at, f }
	end
	task.wait(1)
	workspace:SetAttribute("BenchPhase", `crowd r{resolution}x{count}`)
	RunService.Heartbeat:Wait()
	local t0 = os.clock()
	for _, e in worlds do swing(e[1], "Diagonal", e[2]) end
	local ms = (os.clock() - t0) * 1000
	local line = string.format("crowd res %d x%d: all sweeps+cuts in one frame %.1f ms | ", resolution, count, ms) .. sample("after", 3)
	workspace:SetAttribute("BenchPhase", "")
	for _, e in worlds do e[3]:Destroy() end
	task.wait(1)
	return line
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
					c = Character.new(w, if kind == "rest" then REST else Humanoid, at, res, false)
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

-- 7. Whole frames with `pairs_` attackers and targets. fight = false: everyone walks. fight = true: every attacker
-- also attacks without pause while its target walks through its reach; targets are replaced every 1.5 s so that every
-- swing has something to hit. Attackers start staggered; stagger = false makes them all cut on the same frame.
function Bench.moving(resolution, pairs_, seconds, fight, stagger)
	local f = newFolder()
	local w = World.new(f)
	local list = {}
	local function target(at) local c = Character.new(w, Humanoid, at * CFrame.new(-3, 0, -3) * CFrame.Angles(0, -math.pi / 2, 0), resolution, false); c.speed, c.turn = 5, 1.8; return c end
	for i = 1, pairs_ do
		local at = ORIGIN * CFrame.new(((i - 1) % 4 - 1.5) * 14, 0, -((i - 1) // 4) * 14)
		local a = Character.new(w, Humanoid, at, resolution, true)
		if not fight then a.speed, a.turn = 4, 1.2 end
		list[i] = { at = at, a = a, t = target(at) }
	end
	task.wait(1)
	local label = `r{resolution}x{pairs_ * 2}{if fight then " fight" else " walk"}`
	workspace:SetAttribute("BenchPhase", label)
	local script_, cuts, bodies, parts, running = {}, 0, 0, 0, true
	local clock, memory, instances = 0, gcinfo(), Stats.InstanceCount
	task.spawn(function()
		while running do
			local dt = RunService.Heartbeat:Wait()
			local t0 = os.clock()
			debug.profilebegin("VoxelCharacters")
			local all = {}
			clock += dt
			for i, e in list do
				local offset = if stagger == false then 0 else (i - 1) / pairs_ * 0.75
				if fight and clock > (e.due or 0) + offset then
					e.due = (e.due or 0) + 1.5
					w:remove(e.t.structure); e.t = target(e.at)
				end
				if fight and clock > offset then e.a:startAttack(if cuts % 2 == 0 then "Slash" else "Chop") end
				table.insert(all, e.a); table.insert(all, e.t)
			end
			cuts += #Character.updateAll(w, all, dt)
			w:endStep()
			debug.profileend()
			table.insert(script_, (os.clock() - t0) * 1000)
			local b, p = #w.looseCubes:GetChildren(), 0
			for _, s in w.structures do b += if s.view.root.Anchored then 0 else 1; p += s.view.boxCount end
			bodies, parts = math.max(bodies, b), math.max(parts, p)
		end
	end)
	local line = sample(label, seconds)
	running = false
	workspace:SetAttribute("BenchPhase", "")
	f:Destroy()
	task.wait(1)
	return line .. string.format(" | character script ms p50 %.2f p95 %.2f max %.2f | cuts %d, peak bodies %d, peak parts %d, heap %.1f->%.1f MB, instances %d->%d", pct(script_, 0.5), pct(script_, 0.95), pct(script_, 1), cuts, bodies, parts, memory / 1024, gcinfo() / 1024, instances, Stats.InstanceCount)
end

return Bench
