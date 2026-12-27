-- Runs UnitTest cases outside Studio: lune run tools/localtest.luau [module filter] [test name filter] [shard k/n]
-- SEED=n: the game draws other numbers than usual (a failure says with which it was: run it again with those).
-- Loads src/ into a stand-in DataModel. Vector3, CFrame and Instance come from @lune/roblox.
-- There is NO physics: bodies never fall and velocities are only stored, so physics tests are skipped, and a pass here
-- does not replace a run in Studio.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local taskLib = require("@lune/task")

local ROOT = "src"
local SERVICES = { "ReplicatedStorage", "ServerStorage", "ServerScriptService", "StarterPlayer" }
local SKIP = { "^physics:", "fragments fall", "^studio:" } -- names that need the real engine

-- Script tree --------------------------------------------------------------------------------------------------
type Node = { Name: string, Parent: any, source: string?, path: string?, loaded: boolean?, value: any, list: { any } }
local nodeMeta = {}
nodeMeta.__index = function(self, key)
	local method = nodeMeta[key]
	if method ~= nil then return method end
	for _, c in rawget(self, "list") do
		if rawget(c, "Name") == key then return c end
	end
	error(`{key} is not a member of {rawget(self, "Name")}`, 2)
end
function nodeMeta.GetChildren(self) return table.clone(rawget(self, "list")) end
function nodeMeta.FindFirstChild(self, name)
	for _, c in rawget(self, "list") do if rawget(c, "Name") == name then return c end end
	return nil
end
function nodeMeta.WaitForChild(self, name) return self[name] end
local function node(name, parent)
	local n = setmetatable({ Name = name, Parent = parent, list = {}, source = false, path = false, loaded = false, value = false }, nodeMeta)
	if parent then table.insert(rawget(parent, "list"), n) end
	return n
end
local function scan(dir, parent)
	for _, entry in fs.readDir(dir) do
		local path = `{dir}/{entry}`
		if fs.isDir(path) then
			scan(path, node(entry, parent))
		elseif entry:match("%.luau$") and not entry:match("%.server%.luau$") and not entry:match("%.client%.luau$") then
			local n = node(entry:gsub("%.luau$", ""), parent)
			rawset(n, "source", fs.readFile(path)); rawset(n, "path", path)
		end
	end
end

-- Engine stand-ins ---------------------------------------------------------------------------------------------
local clock = 0
local counted = { rays = 0, boxes = 0, instances = 0 } -- what the engine has been asked for so far (t.here): counts do not depend on how busy the computer is
local heartbeat = { Wait = function() clock += 1 / 60; taskLib.wait(); return 1 / 60 end, Connect = function() return { Disconnect = function() end } end }
local function signal() return { Connect = function() return { Disconnect = function() end } end } end
local steps: { [string]: (number) -> () } = {} -- what client modules bound to a frame, by name (t.here)
local strangers: { [string]: boolean? } = {} -- pairs of collision groups that pass through each other
local function part(_, a, b, collide) strangers[`{a} {b}`], strangers[`{b} {a}`] = not collide, not collide end
local services: { [string]: any } = {
	UserInputService = {
		PreferredInput = roblox.Enum.PreferredInput and roblox.Enum.PreferredInput.KeyboardAndMouse, GetPropertyChangedSignal = signal,
		GetStringForKeyCode = function(_, key) return key.Name end,
	},
	StarterGui = { SetCoreGuiEnabled = function() end },
	GuiService = { ReducedMotionEnabled = false, SelectedObject = nil, TouchControlsEnabled = true },
	RunService = {
		BindToRenderStep = function(_, name, _, fn) steps[name] = fn end, PreSimulation = { Connect = function(_, fn) steps.PreSimulation = fn end },
		Heartbeat = heartbeat, PostSimulation = heartbeat, RenderStepped = heartbeat, IsServer = function() return true end, IsClient = function() return false end, IsStudio = function() return true end },
	Debris = { AddItem = function() end },
	Stats = {
		InstanceCount = 0, GetTotalMemoryUsageMb = function() return 0 end,
		HeartbeatTime = 0, PhysicsStepTime = 0, MovingPrimitivesCount = 0, ContactsCount = 0, DataSendKbps = 0, DataReceiveKbps = 0, PhysicsSendKbps = 0,
	},
	Players = { GetPlayers = function() return {} end },
	DataStoreService = { GetDataStore = function() error("there is no data store outside Studio", 0) end },
	LogService = { MessageOut = { Connect = function() return { Disconnect = function() end } end } },
	StudioTestService = { GetTestArgs = function() return nil end },
	HttpService = { GenerateGUID = function() return string.format("%08X-LOCAL", math.random(0, 2 ^ 31 - 1)) end }, AssetService = {}, MarketplaceService = {}, PhysicsService = { RegisterCollisionGroup = function() end, CollisionGroupSetCollidable = part }, CollectionService = { GetTagged = function() return {} end },
}
for _, name in SERVICES do
	services[name] = node(name, nil)
	if fs.isDir(`{ROOT}/{name}`) then scan(`{ROOT}/{name}`, services[name]) end
end

for _, method in { "SetNetworkOwner", "ApplyImpulseAtPosition", "ApplyImpulse", "ApplyAngularImpulse" } do
	roblox.implementMethod("BasePart", method, function() end)
end
-- A structure's model is one welded assembly by construction, so the model stands in for the assembly here. Whether the
-- welds really hold is checked in Studio.
local function solids(part)
	local list = {}
	local model = part.Parent
	for _, q in if model and model.ClassName == "Model" then model:GetChildren() else { part } do
		if q:IsA("BasePart") and not q.Massless then table.insert(list, q) end
	end
	return list
end
roblox.implementMethod("PVInstance", "GetPivot", function(m)
	local part = if m.ClassName == "Model" then m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true) else m
	return if part then part.CFrame else CFrame.identity
end)
roblox.implementMethod("PVInstance", "PivotTo", function(m, target)
	if m:IsA("BasePart") then m.CFrame = target; return end
	local back = m.PrimaryPart.CFrame:Inverse()
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then p.CFrame = target * (back * p.CFrame) end
	end
end)
roblox.implementMethod("BasePart", "ReadAssemblyRootPart", function(p) return p.Parent and p.Parent.ClassName == "Model" and p.Parent.PrimaryPart or p end)
roblox.implementMethod("BasePart", "ReadAssemblyMass", function(p)
	local m = 0
	for _, q in solids(p) do m += q.Size.X * q.Size.Y * q.Size.Z * 0.7 end
	return math.max(m, 1e-3)
end)
roblox.implementMethod("BasePart", "ReadAssemblyCenterOfMass", function(p)
	local sum, m = roblox.Vector3.zero, 0
	for _, q in solids(p) do local v = q.Size.X * q.Size.Y * q.Size.Z; sum += q.CFrame.Position * v; m += v end
	return if m > 0 then sum / m else p.CFrame.Position
end)
-- Lune knows these properties but has no default for them.
local instanceLib = setmetatable({
	new = function(class, parent)
		counted.instances += 1
		local i = roblox.Instance.new(class)
		if i:IsA("BasePart") then
			i.AssemblyLinearVelocity, i.AssemblyAngularVelocity = roblox.Vector3.zero, roblox.Vector3.zero
			i.Position = roblox.Vector3.zero -- here it does not follow CFrame: whoever reads it sees to that
			i.LocalTransparencyModifier = 0
		elseif class == "AudioPlayer" then
			i.IsPlaying = false
		elseif class == "Attachment" then
			i.Position = roblox.Vector3.zero
		end
		if parent then i.Parent = parent end
		return i
	end,
}, { __index = roblox.Instance })
-- Moves welded parts to where their welds hold them, which the engine does by itself.
local function followWelds(view)
	local root = view.root.CFrame
	for bone, weld in view.carrierWelds do view.carriers[bone].CFrame = root * weld.C0 end
	for _, box in rawget(view, "hiddenOwner") do box.part.CFrame = box.weld.Part0.CFrame * box.weld.C0 end
end
-- Done lazily: only reading view.owner (how everything reaches the parts) brings them up to date.
local PATCH = {
	VoxelView = function(View)
		local new = View.new
		View.new = function(...)
			local view = new(...)
			rawset(view, "hiddenOwner", view.owner); rawset(view, "owner", nil); rawset(view, "moved", true)
			return view
		end
		View.__index = function(self, key)
			if key ~= "owner" then return View[key] end
			if rawget(self, "moved") then rawset(self, "moved", false); followWelds(self) end
			return rawget(self, "hiddenOwner")
		end
		for _, name in { "setPoses", "cover", "refresh" } do
			local original = View[name]
			View[name] = function(self, ...) local r = original(self, ...); rawset(self, "moved", true); return r end
		end
		local transfer = View.transfer
		View.transfer = function(self, grid, list, to, ...) transfer(self, grid, list, to, ...); rawset(to, "moved", true) end
		return View
	end,
}

local place = roblox.Instance.new("DataModel")
local workspaceInstance = place:GetService("Workspace")
roblox.implementMethod("Workspace", "GetPartBoundsInBox", function(_, cf, size)
	counted.boxes += 1
	local found = {}
	for _, d in workspaceInstance:GetDescendants() do
		if d.ClassName == "Part" and d.Transparency < 1 then
			local p, h = d.CFrame:PointToObjectSpace(cf.Position), (d.Size + size) / 2
			if math.abs(p.X) < h.X and math.abs(p.Y) < h.Y and math.abs(p.Z) < h.Z then table.insert(found, d) end
		end
	end
	return found
end)
-- There is nothing solid here but the boxes a test puts up in t.here.walls: { CFrame, Size }, and, while the game runs in its
-- arena, the solid parts of that (serve). As in the engine, a ray that starts inside a box does not meet it, and what the
-- filter names is no wall, nor is what the group of the ray passes through.
local walls: { { CFrame: any, Size: any } } = {}
local scenery: { any } = {} -- { part, solid = whether it is one now, box = its numbers }
local screen: { lacks: ((part: any) -> boolean)? } = {} -- while a client's frame runs: what of the scenery is not there for it (UnitTest/Game)
-- A box in plain numbers: most rays miss most boxes, and that has to cost next to nothing.
local function numbers(cf, size)
	local x, y, z, xx, yx, zx, xy, yy, zy, xz, yz, zz = cf:GetComponents()
	return { x, y, z, xx, xy, xz, yx, yy, yz, zx, zy, zz, size.X / 2, size.Y / 2, size.Z / 2, r = size.Magnitude / 2 }
end
-- Where from + t * way, 0 <= t <= 1, enters the box, and through which side: axis 1, 2, 3 and sign.
local function meets(b, fx, fy, fz, wx, wy, wz, length)
	local dx, dy, dz = fx - b[1], fy - b[2], fz - b[3]
	local along = if length > 0 then -(dx * wx + dy * wy + dz * wz) / (length * length) else 0
	along = math.clamp(along, 0, 1)
	local nx, ny, nz = dx + wx * along, dy + wy * along, dz + wz * along
	if nx * nx + ny * ny + nz * nz > b.r * b.r then return nil end
	local enter, leave, axis, sign = -math.huge, math.huge, 0, 0
	for i = 1, 3 do
		local ax, ay, az, half = b[i * 3 + 1], b[i * 3 + 2], b[i * 3 + 3], b[12 + i]
		local p, d = dx * ax + dy * ay + dz * az, wx * ax + wy * ay + wz * az
		if math.abs(d) < 1e-9 then
			if math.abs(p) > half then return nil end
		else
			local near, far = (-half - p) / d, (half - p) / d
			if near > far then near, far = far, near end
			if near > enter then enter, axis, sign = near, i, if d > 0 then -1 else 1 end
			leave = math.min(leave, far)
		end
	end
	if enter >= 0 and enter <= 1 and enter <= leave then return enter, axis, sign end
	return nil
end
roblox.implementMethod("Workspace", "Raycast", function(_, from, way, params)
	counted.rays += 1
	local fx, fy, fz, wx, wy, wz, length = from.X, from.Y, from.Z, way.X, way.Y, way.Z, way.Magnitude
	local best, box, whose, side, sign = math.huge, nil, nil, 0, 0
	local function try(b, what)
		local at, axis, s = meets(b, fx, fy, fz, wx, wy, wz, length)
		if at and at < best then best, box, whose, side, sign = at, b, what, axis, s end
	end
	-- boxes a test puts up belong to nothing, so where only some things count they do not
	local only = params ~= nil and params.FilterType == roblox.Enum.RaycastFilterType.Include
	for _, wall in if only then {} else walls do try(numbers(wall.CFrame, wall.Size), wall) end
	local left, group = params and params.FilterDescendantsInstances or {}, params and params.CollisionGroup or "Default"
	for _, item in scenery do
		if not item.solid or strangers[`{group} {item.group}`] or (screen.lacks and screen.lacks(item.part)) then continue end
		local out = false
		for _, instance in left do out = out or item.part == instance or item.within[instance] == true end
		if out == only then try(item.box, item.part) end
	end
	if not box then return nil end
	return {
		Position = from + way * best, Distance = length * best, Instance = whose,
		Normal = roblox.Vector3.new(box[side * 3 + 1], box[side * 3 + 2], box[side * 3 + 3]) * sign,
	}
end)
-- The solid parts under a folder become scenery; every: which of them may change, looked at again on each call.
local function look(folder)
	local known = {}
	for _, item in scenery do known[item.part] = item end
	table.clear(scenery)
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") and (d.CanCollide or (known[d] ~= nil)) then
			local item = known[d]
			if not item then
				item = { part = d, box = numbers(d.CFrame, d.Size), within = {}, solid = true, group = d.CollisionGroup or "Default" }
				local up = d.Parent
				while up and up ~= folder do item.within[up] = true; up = up.Parent end
			end
			item.solid = d.CanCollide
			table.insert(scenery, item)
		end
	end
end
roblox.implementMethod("Workspace", "BulkMoveTo", function(_, parts, frames) for i, part in parts do part.CFrame = frames[i] end end)
-- As large as the real one (seconds since 1970): what says "long ago" with a 0 must be long ago here too.
-- Never a whole number: Lune keeps those with 32 bits in an attribute (1700000034 is read as 1700000000), the engine with 64.
roblox.implementMethod("Workspace", "GetServerTimeNow", function() return 1.7e9 + 1 / 7 + clock end)

-- What the client's own modules touch (tests with t.here).
-- What of the screen a ScreenGui has: Roblox's own bar takes 58 points at the top, and a phone with a notch takes some at both
-- sides and below. As in the engine all areas are told from the upper left corner of the smallest one.
local NOTCHED = { [844] = { side = 47, below = 21 }, [932] = { side = 59, below = 21 } }
local BAR = 58
services.GuiService.GetInsetArea = function(_, insets)
	local size = workspaceInstance.CurrentCamera.ViewportSize
	local notch = NOTCHED[size.X] or { side = 0, below = 0 }
	local none, core = insets == roblox.Enum.ScreenInsets.None, insets == roblox.Enum.ScreenInsets.CoreUISafeInsets
	return {
		Min = roblox.Vector2.new(if none then -notch.side else 0, if core then 0 else -BAR),
		Max = roblox.Vector2.new(size.X - notch.side * (if none then 1 else 2), size.Y - BAR - (if none then 0 else notch.below)),
	}
end
-- Lune lets nobody reckon a property that it knows itself: whoever wants to hear of its size gets a gui that has one.
local function measure(gui)
	local area = services.GuiService:GetInsetArea(gui.ScreenInsets)
	gui.AbsoluteSize = area.Max - area.Min
end
local sized: { [any]: { () -> () } } = setmetatable({}, { __mode = "k" }) :: any
roblox.implementMethod("Instance", "GetPropertyChangedSignal", function(gui, name)
	if name ~= "AbsoluteSize" then
		return signal()
	end
	measure(gui)
	return { Connect = function(_, fn)
		sized[gui] = sized[gui] or {}
		table.insert(sized[gui], fn)
		return { Disconnect = function() end }
	end }
end)
-- Another screen for everything that is on it now: t.here.resize(size).
local function resize(size)
	workspaceInstance.CurrentCamera.ViewportSize = size
	for gui, fns in sized do
		if gui.Parent then
			measure(gui)
			for _, fn in fns do fn() end
		end
	end
end
if workspaceInstance.CurrentCamera then workspaceInstance.CurrentCamera.ViewportSize = roblox.Vector2.new(1280, 720) end
-- What happens to a button, for a test to make happen: t.here.touch(button, "Activated"), or to every input:
-- t.here.touch(t.here.input, "InputChanged", input).
local happenings: { [any]: { [string]: { (...any) -> () } } } = setmetatable({}, { __mode = "k" }) :: any
local function happening(of: any, name: string)
	return { Connect = function(_, fn)
		local all = happenings[of] or {}
		happenings[of] = all
		all[name] = all[name] or {}
		table.insert(all[name], fn)
		return { Disconnect = function() end }
	end }
end
for _, name in { "Activated", "MouseEnter", "MouseLeave", "SelectionGained", "SelectionLost", "InputBegan" } do
	roblox.implementProperty("GuiObject", name, function(button) return happening(button, name) end, function() end)
end
for _, name in { "InputChanged", "InputEnded" } do services.UserInputService[name] = happening(services.UserInputService, name) end
local function touch(button, name, ...)
	for _, fn in (happenings[button] or {})[name] or {} do fn(...) end
end
local sticks: { [string]: any } = {} -- how far they are pushed, by the name of the InputAction (t.here)
roblox.implementMethod("InputAction", "GetState", function(a) return sticks[a.Name] end)
local emitted: { [string]: number } = {}
roblox.implementMethod("ParticleEmitter", "Emit", function(e, count) emitted[e.Parent.Name] = (emitted[e.Parent.Name] or 0) + count end)
-- What the player has set in the engine's own menu, for a test to set: t.here.quality(3); nil and 0: Automatic.
local quality = 0
local userSettings = { GetService = function() return { SavedQualityLevel = { Value = quality } } end }
local played: { any } = {}
roblox.implementMethod("Trail", "Clear", function() end)
roblox.implementMethod("ParticleEmitter", "Clear", function() end)
roblox.implementMethod("Model", "ScaleTo", function() end)
roblox.implementMethod("AudioPlayer", "Play", function(p) table.insert(played, p) end)
roblox.implementMethod("AudioEmitter", "SetDistanceAttenuation", function() end)

local game_ = setmetatable({ BindToClose = function() end, IsLoaded = function() return true end, GetService = function(_, name) return services[name] or error(`service {name} is not available outside Studio`) end }, { __index = function(_, k) return if k == "Workspace" then workspaceInstance else services[k] end })
services.Workspace = workspaceInstance
services.Lighting = roblox.Instance.new("Lighting") -- the shop's stage has a light of its own (ShopStage)
services.Lighting.Ambient = roblox.Color3.fromRGB(38, 36, 48)

-- In the engine a Random without a seed is another one every time. Here they come from one number, so that whatever fails
-- fails again, and so that whoever wants another run asks for one (SEED, t.here.seed).
local chance = { seed = tonumber(process.env.SEED) or 1, taken = 0 }
local function chances(seed: number?) chance.seed, chance.taken = seed or tonumber(process.env.SEED) or 1, 0 end
local Random_ = {}
Random_.__index = Random_
function Random_.new(seed)
	if not seed then
		seed = chance.seed + chance.taken * 7919
		chance.taken += 1
	end
	local r = setmetatable({ s = seed % 2147483647 + 1 }, Random_)
	for _ = 1, 5 do r:next() end -- up to there neighbouring seeds give nearly the same numbers; those of the engine do not
	return r
end
function Random_:next() self.s = (self.s * 48271) % 2147483647; return self.s / 2147483647 end
function Random_:NextNumber(a, b) local u = self:next(); return if a then a + (b - a) * u else u end
function Random_:NextInteger(a, b) return math.min(b, a + math.floor(self:next() * (b - a + 1))) end

local debug_ = setmetatable({ profilebegin = function() end, profileend = function() end }, { __index = debug })
local virtual = false -- while the server script runs (t.here.serve): os.clock is the simulation's too
local spawned = setmetatable({}, { __mode = "k" }) :: any -- threads of the server script -> seconds of work they have done
local WORK = 0.001 -- what a spawned thread has done between two looks at the clock, so that work with a budget is spread over frames as in the engine
local os_ = setmetatable({ clock = function()
	if not virtual then return os.clock() end
	local co = coroutine.running()
	if spawned[co] then spawned[co] += WORK end
	return clock + (spawned[co] or 0)
end }, { __index = os })
-- While the server script runs, a thread that waits does so in the simulation's time, and G.step wakes it.
local sleepers: { { at: number, thread: thread } } = {}
local function resume(co: thread, ...)
	local ok, why = coroutine.resume(co, ...)
	if not ok then error(debug.traceback(co, tostring(why)), 0) end
end
local task_ = {
	wait = function(t)
		local co = coroutine.running()
		if not virtual or not spawned[co] then clock += t or 1 / 60; return taskLib.wait() end
		table.insert(sleepers, { at = clock + (t or 0), thread = co })
		return coroutine.yield()
	end,
	spawn = function(fn, ...)
		if not virtual or type(fn) ~= "function" then return taskLib.spawn(fn, ...) end
		local co = coroutine.create(fn)
		spawned[co] = 0
		resume(co, ...)
		return co
	end,
	defer = taskLib.defer, delay = taskLib.delay, cancel = taskLib.cancel,
}
local function wake()
	local due = sleepers
	sleepers = {}
	for _, s in due do
		if s.at <= clock then resume(s.thread, 0) else table.insert(sleepers, s) end
	end
end

-- Newer than this Lune.
local starts = setmetatable({}, { __mode = "k" }) :: any
roblox.implementProperty("Atmosphere", "StartDistance", function(a) return starts[a] or 0 end, function(a, value) starts[a] = value end)
local Enum_ = setmetatable({ PlayerPresence = { Connected = "Connected", Disconnected = "Disconnected" } }, { __index = function(_, name) return roblox.Enum[name] end })

local load
local function requireNode(n)
	assert(rawget(n, "source"), `cannot require {tostring(rawget(n, "Name"))}`)
	if not rawget(n, "loaded") then
		local value = load(n)
		local patch = PATCH[rawget(n, "Name")]
		rawset(n, "value", if patch then patch(value) else value); rawset(n, "loaded", true)
	end
	return rawget(n, "value")
end
function load(n, change: ((string) -> string)?)
	local env = {
		game = game_, workspace = workspaceInstance, script = n, require = requireNode, task = task_, debug = debug_, os = os_, Random = Random_,
		warn = function(...) print("[warn]", ...) end, time = function() return clock end,
		UserSettings = function() return userSettings end,
	}
	for _, t in { "Vector3", "Vector2", "CFrame", "Color3", "Enum", "UDim", "UDim2", "Ray", "Region3", "NumberRange", "NumberSequence", "NumberSequenceKeypoint", "ColorSequence", "ColorSequenceKeypoint", "Font", "BrickColor", "PhysicalProperties" } do env[t] = roblox[t] end
	env.Enum = Enum_
	env.Instance = instanceLib
	env.RaycastParams = { new = function() return {} end }
	env.OverlapParams = { new = function() return {} end }
	-- Lune will not let its own read-only properties be replaced, so reads of them become method calls.
	local source = rawget(n, "source"):gsub("%.(Assembly%u%l+)(%u?%l*%u?%l*)%f[^%w]", function(a, b)
		local name = a .. b
		return if name == "AssemblyRootPart" or name == "AssemblyMass" or name == "AssemblyCenterOfMass" then `:Read{name}()` else nil
	end)
	if change then source = change(source) end
	local chunk = luau.load(source, { debugName = rawget(n, "path"), environment = env, injectGlobals = true, codegenEnabled = true })
	return chunk()
end

-- The runner takes each of these once; a second game replaces what the first one put behind them.
local behind: { [string]: any } = {}
local function method(class, name, fn)
	local key = `{class}.{name}`
	if not behind[key] then roblox.implementMethod(class, name, function(...) return behind[key](...) end) end
	behind[key] = fn
end
local function property(class, name, get, set: any?)
	local key = `{class}.{name}`
	if not behind[key] then
		roblox.implementProperty(class, name, function(...) return behind[key](...) end, function(...) behind[`{key}=`](...) end)
	end
	behind[key], behind[`{key}=`] = get, set or function() end
end

-- The server script itself, for a test that plays the whole game. Its remotes lead to `sent` and `game.fire` in place of
-- the engine. Returns { players, fire(remote, player, payload), join(player), leave(player), step(dt), probe(...), net, stop() }.
local function serve(sent: (remote: string, player: any, payload: any) -> ())
	local function wire()
		local list = {}
		return {
			Connect = function(_, fn) list[fn] = true; return { Disconnect = function() list[fn] = nil end } end,
			Wait = heartbeat.Wait, fire = function(...) for fn in table.clone(list) do fn(...) end end,
		}
	end
	local remotes, run, players = {}, services.RunService, {}
	-- the services are no instances here, so nothing can be put into them or waited for in them
	local function without(source, lines, instead: string?)
		for _, line in lines do
			local count
			source, count = source:gsub(line:gsub("%p", "%%%0"), instead or "")
			assert(count == 1, line)
		end
		return source
	end
	local function heard(remote) remotes[remote.Name] = remotes[remote.Name] or wire(); return remotes[remote.Name] end
	for _, class in { "RemoteEvent", "UnreliableRemoteEvent" } do
		method(class, "FireClient", function(remote, player, payload) sent(remote.Name, player, payload) end)
		property(class, "OnServerEvent", heard)
	end
	local G: any = { players = players }
	property("TextChatCommand", "Triggered", heard) -- fire(name of the command, { UserId = who writes }, text)
	services.TextChatService = roblox.Instance.new("Folder")
	property("BindableFunction", "OnInvoke", function() return G.probe end, function(_, fn) G.probe = fn end)
	method("Humanoid", "SetStateEnabled", function() end)
	local before = { GetPlayers = services.Players.GetPlayers, Heartbeat = run.Heartbeat }
	local added, removing, beat = wire(), wire(), wire()
	services.Players.PlayerAdded, services.Players.PlayerRemoving = added, removing
	services.Players.GetPlayers = function() return players end
	services.Players.GetPlayerByUserId = function(_, id)
		for _, player in players do if player.UserId == id then return player end end
		return nil
	end
	services.CollectionService.GetTagged = function(_, tag)
		local out = {}
		local folder = workspaceInstance:FindFirstChild("Combat")
		for _, d in if folder then folder:GetDescendants() else {} do
			if d:HasTag(tag) then table.insert(out, d) end
		end
		return out
	end
	run.Heartbeat, virtual = beat, true
	local n = node("CombatServer", nil)
	rawset(n, "source", fs.readFile(`{ROOT}/ServerScriptService/CombatServer.server.luau`)); rawset(n, "path", "CombatServer")
	load(n, function(source)
		source = without(source, { "net.Parent = ReplicatedStorage", "probe.Parent = ServerStorage" })
		source = without(source, { "net = net, group = PlayerBinding.VOXEL_GROUP," }, "net = net, group = PlayerBinding.VOXEL_GROUP, light = false,") -- P_Place_Test has the light
		source = without(source, { "binding:start()" }, "local shown: any = game:GetService('StudioTestService'); shown.binding, shown.arena, shown.scene, shown.host = binding, arena, scene, host; binding:start()")
		return source:gsub("net%.Name = Protocol%.FOLDER", "%0; game:GetService('StudioTestService').net = net")
	end)
	local shown = services.StudioTestService
	G.net, G.arena, G.binding, G.scene, G.host, G.director = shown.net, shown.arena, shown.binding, shown.scene, shown.host, shown.scene.director
	local seen, stood = 0, nil
	local function scene() -- what of the arena is solid now: gates, barricades and some dangers come and go, and so does the whole of it
		local place = G.scene.place
		if place ~= stood then stood, seen = place, -1 end
		G.place = place
		if not place then return end
		local stamp = 0
		for i, gate in place.gates do stamp += if gate.bar.CanCollide then 2 ^ i else 0 end
		for i, b in place.barricades do stamp += if b.model then 2 ^ (i + 8) else 0 end
		for i, trap in if G.scene.hazards then G.scene.hazards.traps else {} do -- some shut the way, some take the ground away
			stamp += if trap.kind.solid and #trap.kind.solid(trap) > 0 then 2 ^ (i + 30) else 0
		end
		if stamp ~= seen then seen = stamp; look(workspaceInstance.Combat) end
	end
	scene()
	function G.join(player) table.insert(players, player); added.fire(player) end
	function G.leave(player) table.remove(players, table.find(players, player)); removing.fire(player) end
	function G.fire(remote, player, payload) heard({ Name = remote }).fire(player, payload) end
	function G.step(dt, long) clock += dt; wake(); beat.fire(long or dt); scene() end -- long: how long its last frame was, after a hang
	function G.idle(dt) clock += dt end -- the server hangs, and time goes on
	function G.now() return clock end
	-- The client script of one player, who has joined. What it moves is the capsule the server reads, at once, and what it
	-- sends is heard at once, unless `C.character` and `line` say otherwise (UnitTest/Game). Returns
	-- { receive(remote, payload), frame(dt, wish), press(action), release(action), device(kind), changed(), gui, camera, world }.
	function G.client(player, line: ((remote: string, payload: any) -> ())?)
		local gui, presses, releases, received = roblox.Instance.new("Folder"), {}, {}, {}
		local C: any = { gui = gui, camera = workspaceInstance.CurrentCamera }
		services.Players.LocalPlayer = setmetatable({ WaitForChild = function() return gui end }, { __index = function(_, key)
			return if key == "Character" and line then C.character else player[key]
		end })
		for _, name in { "ChildAdded", "ChildRemoved", "DescendantAdded", "AncestryChanged" } do property("Instance", name, signal) end
		local changed = wire()
		property("Instance", "AttributeChanged", function() return changed end)
		method("Instance", "WaitForChild", function(i, name) return i:FindFirstChild(name) end)
		for name, list in { Pressed = presses, Released = releases } do
			property("InputAction", name, function(a) list[a.Name] = list[a.Name] or wire(); return list[a.Name] end)
		end
		for _, class in { "RemoteEvent", "UnreliableRemoteEvent" } do
			method(class, "FireServer", function(remote, payload)
				if line then line(remote.Name, payload) else G.fire(remote.Name, player, payload) end
			end)
			property(class, "OnClientEvent", function(remote) received[remote.Name] = received[remote.Name] or wire(); return received[remote.Name] end)
		end
		local device = wire()
		services.UserInputService.GetPropertyChangedSignal = function() return device end
		local walk, pace = roblox.Vector3.zero, 0
		method("Humanoid", "Move", function(_, way) walk = way end)
		run.UnbindFromRenderStep = function(_, name) steps[name] = nil end
		local scripts = services.StarterPlayer.StarterPlayerScripts
		local input = scripts.CombatInput
		if not rawget(input, "loaded") then rawset(input, "source", without(rawget(input, "source"), { "context.Parent = player" })) end
		local n = node("CombatClient", nil)
		rawset(n, "Parent", scripts); rawset(n, "source", fs.readFile(`{ROOT}/StarterPlayer/StarterPlayerScripts/CombatClient.client.luau`)); rawset(n, "path", "CombatClient")
		local hidden = workspaceInstance:FindFirstChild("ServerBodies")
		hidden.Parent = nil -- the engine sends a client nothing of it
		load(n, function(source)
			source = without(source, { "local function ownHumanoid()" }, "game:GetService('StudioTestService').world = world; local function ownHumanoid()")
			return without(source, { "ReplicatedStorage:WaitForChild(Protocol.FOLDER)" }, "game:GetService('StudioTestService').net")
		end)
		hidden.Parent = workspaceInstance
		C.changed, C.world = changed.fire, services.StudioTestService.world
		function C.receive(remote, payload) received[remote].fire(payload) end
		function C.press(name) presses[name].fire() end
		function C.release(name) releases[name].fire() end
		function C.device(kind) services.UserInputService.PreferredInput = kind; device.fire() end
		-- one frame as the engine runs it: input, camera, the own view, physics
		function C.frame(dt, wish)
			local model = if line then C.character else player.Character
			local root, humanoid = model and model:FindFirstChild("HumanoidRootPart"), model and model:FindFirstChildOfClass("Humanoid")
			if root then root.Position, humanoid.MoveDirection = root.CFrame.Position, wish or roblox.Vector3.zero end
			for _, name in { "Mover", "CombatViewLevel", "CombatView" } do steps[name](dt) end
			if root then root.Position = root.CFrame.Position end -- one and the same in the engine
			steps.PreSimulation(dt)
			if not root then return end
			if humanoid.EvaluateStateMachine then
				root.CFrame += walk * humanoid.WalkSpeed * dt
			else
				root.CFrame += (root.AssemblyLinearVelocity - roblox.Vector3.yAxis * workspaceInstance.Gravity * (dt + 1 / 240) / 2) * dt -- 240 steps a second
			end
			root.Position = root.CFrame.Position
		end
		return C
	end
	function G.stop()
		G.scene:clear()
		table.clear(sleepers)
		table.clear(scenery)
		services.Players.GetPlayers, services.Players.LocalPlayer, run.Heartbeat, virtual = before.GetPlayers, nil, before.Heartbeat, false
		for _, name in { "Combat", "ServerBodies", "CombatView" } do
			local left = workspaceInstance:FindFirstChild(name)
			if left then left:Destroy() end
		end
	end
	return G
end

-- Runner -------------------------------------------------------------------------------------------------------
local here = { counted = counted, clock = os.clock, emitted = emitted, played = played, input = services.UserInputService, walls = walls, screen = screen, steps = steps, serve = serve, look = look, touch = touch, resize = resize, sticks = sticks, only = process.env.ONLY, quality = function(level: number?) quality = level or 0 end, seed = chances, first = tonumber(process.env.SEED) or 1 }
if process.args[1] == "--script" then -- run one file against the loaded tree, for experiments; a function it returns gets t.here
	local n = node("script", services.ServerStorage)
	rawset(n, "source", fs.readFile(process.args[2])); rawset(n, "path", process.args[2])
	local result = requireNode(n)
	if type(result) == "function" then result = result(here) end
	print(result or "")
	process.exit(0)
end
local moduleFilter, nameFilter = process.args[1] or "", process.args[2] or ""
local shard, shards = (process.args[3] or "1/1"):match("(%d+)/(%d+)")
local seen = 0
local expect = {}
for k, v in require("./expect") :: any do expect[k] = v end
local run, passed, failed, skipped = 0, 0, 0, 0
local cases = services.ServerStorage.UnitTest.Cases:GetChildren()
table.sort(cases, function(a, b) return a.Name < b.Name end)
for _, case in cases do
	if case.Name:find(moduleFilter, 1, true) then
		local t = { expect = expect, here = here }
		function t.test(name, fn)
			if not name:find(nameFilter, 1, true) then return end
			seen += 1
			if seen % tonumber(shards) ~= tonumber(shard) - 1 then return end
			for _, pattern in SKIP do
				if name:find(pattern) then skipped += 1; return end
			end
			local t0 = os.clock()
			chances()
			-- What an expectation says is enough; anything else is a crash, and that wants to know where.
			local ok, result = xpcall(fn, function(e)
				local said = tostring(e):gsub("\nstack traceback.*", "") -- of the engine: names no function of ours
				return if said:find(": expected ", 1, true) or said:find(" @@ ", 1, true) then e else `{said} @@ {debug.traceback(nil, 2):gsub("%s*\n%s*", " < "):sub(1, 900)}`
			end)
			table.clear(walls)
			run += 1
			if ok then passed += 1 else failed += 1 end
			local drew = if not ok and chance.taken > 0 then ` (seed {chance.seed})` else ""
			print(string.format("[%s] %s > %s%s%s (%.0f ms)", if ok then "PASS" else "FAIL", case.Name, name, drew, if result ~= nil then " | " .. tostring(result):gsub("\nstack traceback.*", "") else "", (os.clock() - t0) * 1000))
		end
		local ok, err = pcall(function() requireNode(case)(t) end)
		if not ok then failed += 1; print(`[FAIL] {case.Name} could not run: {err}`) end
	end
end
print(`[LOCAL SUMMARY] {run} run, {passed} passed, {failed} failed, {skipped} skipped (need Studio)`)
process.exit(if failed > 0 or run == 0 then 1 else 0)
