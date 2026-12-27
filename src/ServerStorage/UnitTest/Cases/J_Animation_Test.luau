--!native
-- The animation runtime: every movement and every change of mind is continuous, standing feet stand, limbs stay out of the
-- trunk, blows are fast when they count, and a pose depends on nothing but its State. No physics.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Pose = require(Core.Pose)
	local Rig = require(Core.Rig)
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local CombatState = require(Core.CombatState)
	local Locomotion = require(Core.Locomotion)
	local Library = require(Core.Anim.Library)
	local Clip = require(Core.Anim.Clip)
	local expect = t.expect

	local ARSENAL = { Longsword = { "Slash", "Backslash", "Chop" }, Katana = { "Kesa", "Rise", "Crosscut" }, Hammer = { "Swing", "Smash" }, Cleaver = { "Execute", "Reap", "Cleave" },
		Gladius = { "Cut", "Cleave", "Stab" }, TwinBlades = { "RightCut", "LeftCut", "Cross", "Dart" } }
	local WEAPONS = { "Longsword", "Katana", "Hammer", "Cleaver", "Gladius", "TwinBlades" }
	local DT = 1 / 120

	local bodies = {}
	local function bodyOf(name)
		if not bodies[name] then
			local kit = Kit.get(name)
			local grid, rig = kit.build(1, 0.3, 1)
			local bones = {}
			for i, bone in rig.bones do bones[bone.name or i] = i end
			bodies[name] = { kit = kit, grid = grid, rig = rig, center = Pose.center(grid.sx, grid.sz, grid.voxelSize), bones = rig.index }
		end
		return bodies[name]
	end

	-- One fighter driven by the game's own state machine and locomotion. script: { { at, function(fighter) } }.
	local Fighter = {}
	Fighter.__index = Fighter
	local function fighter(kitName, weapon, hand)
		local b = bodyOf(kitName)
		local state = Pose.rest(CFrame.identity, b.rig.supports)
		state.weapon, state.hand = weapon, weapon and (hand or "RightArm")
		return setmetatable({
			body = b, state = state, machine = CombatState.new(), legs = Locomotion.new(0), params = Locomotion.params(kitName),
			caps = { alive = true, limbs = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = true }, weapon = weapon, hand = state.hand },
			wish = Vector3.zero, spin = 0, now = 0, dt = DT, refused = 0,
		}, Fighter)
	end
	function Fighter:ask(kind, move, pitch)
		local ok = CombatState.request(self.machine, { kind = kind, move = move, pitch = pitch or 0 }, self.now, self.caps)
		if not ok then self.refused += 1 end
		return ok
	end
	function Fighter:suffer(event)
		CombatState.interrupt(self.machine, event, self.now)
	end
	function Fighter:lose(limb)
		local b = self.body
		self.caps.limbs[limb] = false
		self.state = table.clone(self.state)
		self.state.missing = table.clone(self.state.missing)
		self.state.missing[limb] = true
		local gone = {}
		for name in self.state.missing do
			local l = b.kit.limbs[name]
			gone[l.upper], gone[l.lower], gone[l.tail] = true, true, true
		end
		self.state.supports = Pose.supports(b.rig, b.grid:boneBounds(), b.grid.voxelSize, function(bone) return not gone[bone] end)
		local w = self.state.weapon and Weapons.get(self.state.weapon)
		if w and (self.state.hand == limb or (w.hands == 2 and string.find(limb, "Arm"))) then
			self:disarm()
		end
	end
	function Fighter:disarm()
		self.state = table.clone(self.state)
		self.state.weapon, self.state.hand, self.caps.weapon, self.caps.hand = nil, nil, nil, nil
	end
	function Fighter:draw(weapon)
		if self:ask("Equip", weapon) then
			self.state = table.clone(self.state)
			self.state.weapon, self.state.hand = weapon, self.machine.action.limb
			self.caps.weapon, self.caps.hand = weapon, self.state.hand
		end
	end
	function Fighter:die(yaw)
		local s = self.state
		self.dead = true
		self.machine.action = { id = -1, kind = "Death", weapon = "", move = nil, limb = "", pitch = 0, startup = 0, duration = self.body.kit.fall or 0.6, yaw = yaw,
			from = s.action, fromT = if s.action then s.actionT else nil }
		self.machine.since = self.now
	end
	function Fighter:sync()
		self.state.action = self.machine.action
		self.state.actionT = if self.machine.action then self.now - self.machine.since else 0
	end
	function Fighter:step()
		self.now += self.dt
		local s = self.state
		local moved = Locomotion.step(self.legs, self.params, {
			wish = CFrame.Angles(0, self.legs.yaw, 0) * self.wish, face = self.legs.yaw + self.spin * self.dt,
			mode = if s.missing.LeftLeg or s.missing.RightLeg then "Hop" else "Normal", action = s.action, actionT = s.actionT + self.dt,
		}, self.dt)
		if self.blocked then moved = Vector3.zero end -- by a wall
		self.state = Pose.advance(s, self.body.kit, CFrame.new(s.frame.Position + moved) * CFrame.Angles(0, self.legs.yaw, 0), self.dt, self.legs.air)
		self.state.held = nil
		if self.hung then -- in somebody's hand
			local u = math.min(1, (self.now - self.hung) / 0.18)
			self.state.air, self.state.held = 5 * u * u * (3 - 2 * u), { by = 0, limb = "RightArm", at = self.hung }
		end
		if self.alone then -- as ClientWorld counts it
			local quiet = not s.action and s.walk <= 0.02 and s.air == 0
			self.state.rested = Pose.rested(s, self.dt, quiet)
		end
		if not self.dead then CombatState.update(self.machine, self.now, self.caps) end
		self:sync()
	end

	local FAR = {}
	for _, id in WEAPONS do
		FAR[id] = 0
		for _, box in Weapons.get(id).boxes do FAR[id] = math.max(FAR[id], box.size.Z / 2 - box.offset.Position.Z) end
	end

	-- Named points of the posed body, in the ground frame: two per bone, so that turning a bone counts, and the weapon.
	local ASIDE, AHEAD = Vector3.new(0.5, 0, 0), Vector3.new(0, 0, -0.5)
	local function points(self)
		local b, s = self.body, self.state
		local corner, poses, grips = Pose.solve(b.kit, b.rig, b.center, s)
		local base = s.frame:Inverse() * corner
		local out = {}
		local gone = {}
		for name in s.missing do
			local l = b.kit.limbs[name]
			gone[l.lower], gone[l.tail] = true, true
		end
		for i, bone in b.rig.bones do
			if not gone[i] then
				local at = base * poses[i]
				out[i * 2 - 1], out[i * 2] = at * (bone.pivot + ASIDE), at * (bone.pivot + AHEAD)
			end
		end
		local grip
		if s.weapon and s.hand then
			local l = b.kit.limbs[s.hand]
			grip = base * poses[l.tail] * CFrame.new(l.tip * b.kit.unit) * grips[s.hand]
			-- the blade in the other hand may no more jump than the one that strikes
			local other = if s.hand == "RightArm" then "LeftArm" else "RightArm"
			if Weapons.get(s.weapon).dual and not s.missing[other] then
				local o = b.kit.limbs[other]
				out.off = base * poses[o.tail] * CFrame.new(o.tip * b.kit.unit) * grips[other] * Vector3.new(0, 0, -FAR[s.weapon] / 2)
			end
		end
		return out, grip, poses, base
	end

	-- Runs a script and returns the worst step that stands out from the ones before and after it, in studs: what the eye
	-- sees as a jump, however fast the movement is by itself.
	local function run(self, length, script, watch)
		table.sort(script, function(a, b) return a[1] < b[1] end)
		local worst, where = 0, ""
		local last, before, older, label, older2, held
		local nextEvent = 1
		self:sync()
		for i = 0, math.ceil(length / self.dt) do
			while script[nextEvent] and script[nextEvent][1] <= self.now + 1e-6 do
				script[nextEvent][2](self)
				nextEvent += 1
				if not self.dead then CombatState.update(self.machine, self.now, self.caps) end
				self:sync()
			end
			local now, grip = points(self)
			if grip then now.tip = grip * Vector3.new(0, 0, -FAR[self.state.weapon] / 2) end
			local steps = {}
			if last then
				for k, p in now do
					-- another weapon has its middle somewhere else on the same grip
					if last[k] and ((k ~= "tip" and k ~= "off") or held == self.state.weapon) then steps[k] = (p - last[k]).Magnitude end
				end
			end
			held = self.state.weapon
			if before and older then
				for k, d in before do
					local jump = d - math.max(older[k] or d, steps[k] or d)
					if jump > worst then
						local name = if k == "tip" then "weapon" elseif k == "off" then "other weapon" else self.body.rig.bones[(k + 1) // 2].name
						worst, where = jump, string.format("%s at %.3f s in %s", tostring(name), self.now - self.dt, label or "-")
					end
				end
			end
			local a = self.state.action
			label = older2
			older2 = if a then `{a.kind} {a.move or ""}` else "standing"
			older, before, last = before, if last then steps else nil, now
			if watch then watch(self, now, grip) end
			if i < math.ceil(length / self.dt) then self:step() end
		end
		return worst, where
	end

	local TELL = false -- prints every scene over the limit
	local LIMIT = 0.2 -- studs: one voxel
	local worstAll = {}
	local function smoothly(name, make)
		t.test(`continuous: {name}`, function()
			local worst, where, count = 0, "", 0
			for _, case in make() do
				local f = fighter(case.kit or "Player", case.weapon, case.hand)
				for _, limb in case.missing or {} do f:lose(limb) end
				CombatState.update(f.machine, 0, f.caps)
				f.machine.action = nil
				local d, at = run(f, case.length, case.script)
				count += 1
				if TELL and d > LIMIT then print(string.format("  %.3f  %s: %s", d, case.name, at)) end
				if d > worst then worst, where = d, `{case.name}: {at}` end
			end
			worstAll[name] = worst
			expect.truthy(worst < LIMIT, `a step stands out by {worst} studs: {where}`)
			return string.format("%d scenes, worst %.3f studs (%s)", count, worst, where)
		end)
	end
	local function ask(...)
		local args = table.pack(...)
		return function(f) f:ask(table.unpack(args)) end
	end
	local function suffer(event) return function(f) f:suffer(table.clone(event)) end end
	local function go(x, z, spin) return function(f) f.wish, f.spin = Vector3.new(x, 0, -z), spin or 0 end end

	local function turnAway(yaw) return function(f) f.state.flinch = { at = f.state.time, yaw = yaw, power = -0.8 } end end

	t.test("whoever parries drives into the blow and throws it back, for a moment", function()
		local list = {}
		for _, w in WEAPONS do
			for _, line in { "Left", "Right", "High", "Diagonal" } do
				local f = fighter("Player", w)
				local before, most
				run(f, 1.1, { { 0.1, ask("GuardUp", line) }, { 0.5, turnAway(0) } }, function(self, now)
					if self.now < 0.5 then before = now.tip elseif not most or now.tip.Z < most.Z then most = now.tip end
				end)
				local _, grip = points(f)
				local after = grip * Vector3.new(0, 0, -FAR[w] / 2)
				expect.truthy(before.Z - most.Z > 0.25, `{w} {line}: the middle of the weapon goes only {before.Z - most.Z} studs at the opponent`)
				expect.truthy((after - before).Magnitude < 0.12, `{w} {line}: it does not come back into its line: {(after - before).Magnitude} studs`)
				table.insert(list, before.Z - most.Z)
			end
		end
		table.sort(list)
		return string.format("%.2f to %.2f studs", list[1], list[#list])
	end)

	for _, w in WEAPONS do
		smoothly(`{w}, every blow after every other`, function()
			local cases = {}
			for _, a in ARSENAL[w] do
				for _, b in ARSENAL[w] do
					local m = Weapons.get(w).moves[a]
					table.insert(cases, { name = `{a} {b}`, weapon = w, length = 0.1 + m.startup + m.active + 1.7, script = {
						{ 0.1, ask("Attack", a) }, { 0.1 + m.startup + m.active * 0.5, ask("Attack", b) } } })
				end
			end
			return cases
		end)
		smoothly(`{w}, stopped, hit, parried and feinted at any moment`, function()
			local cases = {}
			for _, a in ARSENAL[w] do
				local m = Weapons.get(w).moves[a]
				for i, share in { 0.3, 0.8, 1.2, 1.7, 2.3 } do
					local at = 0.1 + (if share < 1 then share * m.startup elseif share < 2 then m.startup + (share - 1) * m.active else m.startup + m.active + (share - 2) * m.recovery)
					local events = if share < 1 then { Hit = { kind = "Hit", duration = 0.45, yaw = i - 3 } }
						elseif share < 2 then { Clash = { kind = "Clash" }, Parried = { kind = "Parried" }, Hit = { kind = "Hit", duration = 0.5, yaw = 2 } }
						else { Hit = { kind = "Hit", duration = 0.4, yaw = -1.6 } }
					for name, event in events do
						table.insert(cases, { name = `{a} {name} {share}`, weapon = w, length = at + 0.75, script = { { 0.1, ask("Attack", a) }, { at, suffer(event) } } })
					end
				end
				table.insert(cases, { name = `{a} feint {ARSENAL[w][1]}`, weapon = w, length = 1, script = {
					{ 0.1, ask("Attack", a) }, { 0.1 + m.startup * 0.3, ask("Feint") }, { 0.15 + m.startup * 0.3, ask("Attack", ARSENAL[w][1]) } } })
			end
			return cases
		end)
		smoothly(`{w}, guard`, function()
			local cases = {}
			for _, pitch in { 0, 0.4 } do
				table.insert(cases, { name = `lines at {pitch}`, weapon = w, length = 2, script = {
					{ 0.1, ask("GuardUp", "Left", pitch) }, { 0.45, ask("GuardUp", "High", pitch) }, { 0.8, ask("GuardUp", "Right", pitch) },
					{ 1.15, ask("GuardUp", "Left", pitch) }, { 1.3, go(0, 1) }, { 1.6, ask("GuardDown") } } })
			end
			for _, line in { "Left", "Right", "High", "Diagonal" } do -- it has turned a blow away, and strikes back out of that
				table.insert(cases, { name = `parry {line}`, weapon = w, length = 1.6, script = {
					{ 0.1, ask("GuardUp", line) }, { 0.5, turnAway(0.6) }, { 0.6, ask("GuardDown") }, { 0.64, ask("Attack", ARSENAL[w][1]) } } })
			end
			table.insert(cases, { name = "guard to blow", weapon = w, length = 1.6, script = {
				{ 0.1, ask("GuardUp", "Left") }, { 0.3, ask("GuardDown") }, { 0.34, ask("Attack", ARSENAL[w][1]) } } })
			table.insert(cases, { name = "blow to guard", weapon = w, length = 1, script = {
				{ 0.1, ask("Attack", ARSENAL[w][1]) }, { 0.15, ask("GuardUp", "High") }, { 0.3, ask("GuardDown") } } })
			return cases
		end)
		smoothly(`{w}, on the move`, function()
			return {
				{ name = "start, stop", weapon = w, length = 1.6, script = { { 0.1, go(0, 1) }, { 0.9, go(0, 0) } } },
				{ name = "all ways", weapon = w, length = 2.6, script = {
					{ 0.1, go(1, 0) }, { 0.6, go(0.7, 0.7) }, { 1.1, go(-1, 0) }, { 1.6, go(0, -1) }, { 2.1, go(0, 0, 4) } } },
				{ name = "blow while running", weapon = w, length = 2, script = { { 0, go(0, 1) }, { 0.5, ask("Attack", ARSENAL[w][1]) } } },
				{ name = "kick", weapon = w, length = 1.1, script = { { 0.1, ask("Attack", "Kick") } } },
				{ name = "flinch", weapon = w, length = 1, script = { { 0.1, function(f)
					f.state.flinch = { at = f.now, yaw = 1, power = 1 }
				end } } },
			}
		end)
	end
	smoothly("losing a limb or the weapon, dying", function()
		local cases = {}
		for _, w in WEAPONS do
			local first = ARSENAL[w][1]
			local m = Weapons.get(w).moves[first]
			for _, limb in { "RightArm", "LeftArm", "LeftLeg", "RightLeg" } do
				table.insert(cases, { name = `{w} idle, {limb}`, weapon = w, length = 1.1, script = { { 0.1, function(f) f:lose(limb) end } } })
				table.insert(cases, { name = `{w} {first}, {limb}`, weapon = w, length = 1.4, script = {
					{ 0.1, ask("Attack", first) }, { 0.1 + m.startup + m.active * 0.5, function(f) f:lose(limb) end } } })
			end
			table.insert(cases, { name = `{w} knocked away`, weapon = w, length = 0.8, script = { { 0.1, function(f) f:disarm() f:suffer({ kind = "WeaponLost" }) end } } })
			table.insert(cases, { name = `{w} drawn`, weapon = "Longsword", length = 0.9, script = { { 0.1, function(f) f:draw(if w == "Longsword" then "Katana" else w) end } } })
			for yaw = -2, 3 do
				table.insert(cases, { name = `{w} dies {yaw}`, weapon = w, length = 0.68, script = { { 0.05, ask("Attack", first) }, { 0.1, function(f) f:die(yaw) end } } })
			end
		end
		return cases
	end)
	smoothly("on one leg", function()
		local cases = {}
		for _, w in WEAPONS do
			table.insert(cases, { name = `{w} hops`, weapon = w, length = 2.2, missing = { "LeftLeg" }, script = { { 0.1, go(0, 1) }, { 1.4, go(0, 0) } } })
			table.insert(cases, { name = `{w} hops aside and strikes`, weapon = w, length = 2.2, missing = { "RightLeg" }, script = {
				{ 0.1, go(1, 0) }, { 0.7, ask("Attack", ARSENAL[w][1]) } } })
		end
		table.insert(cases, { name = "hop kick", weapon = "Katana", length = 1.3, missing = { "LeftLeg" }, script = { { 0.1, ask("Attack", "Kick") } } })
		table.insert(cases, { name = "kick without arms", length = 1.2, missing = { "LeftArm", "RightArm" }, script = { { 0.1, ask("Attack", "Kick") } } })
		return cases
	end)
	-- As CombatState says it when the ground is gone and when there is some again.
	local function reel(move, duration, yaw)
		return function(f)
			local a = f.machine.action
			f.machine.action = { id = (if a then a.id else 0) + 1000, kind = "Stagger", move = move, weapon = f.state.weapon or "", limb = "", pitch = 0, startup = 0, duration = duration, yaw = yaw,
				from = a, fromT = if a then f.now - f.machine.since else nil }
			f.machine.since = f.now
		end
	end
	smoothly("over the edge, and down again", function()
		local cases = {}
		for _, w in { "Longsword", "Katana", "Hammer", false } do
			local weapon = w or nil
			local first = if w then ARSENAL[w][1] else "Kick"
			for i, before in { go(0, 1), ask("Attack", first), if w then ask("GuardUp", "Left") else go(1, 0), suffer({ kind = "Hit", duration = 0.5, yaw = 0 }) } do
				table.insert(cases, { name = `{w}, after {i}`, weapon = weapon, length = 2.2, script = {
					{ 0.1, before }, { 0.45, go(0, 0) }, { 0.45, reel("Falling", 8, if i == 4 then 0 else nil) }, { 1.2, reel("Landing", 0.6) } } })
			end
			table.insert(cases, { name = `{w}, on one leg`, weapon = weapon, missing = { "LeftLeg" }, length = 1.6, script = { { 0.1, reel("Falling", 8, 1.5) } } })
		end
		table.insert(cases, { name = "Ravager", kit = "Ravager", length = 1.6, script = { { 0.1, reel("Falling", 8, 0) } } })
		return cases
	end)
	smoothly("lifted off the ground, thrown and dropped", function()
		local cases = {}
		local function lift(f) f.hung = f.now end
		local function open(event) return function(f) f.hung = nil; f:suffer(table.clone(event)) end end
		for _, w in { "Longsword", "Hammer", "TwinBlades", "" } do
			local weapon = if w ~= "" then w else nil
			for _, yaw in { math.pi, 0, 1.6 } do
				table.insert(cases, { name = `{w} thrown {yaw}`, weapon = weapon, length = 3.2, script = { { 0.1, lift }, { 0.9, open({ kind = "Thrown", yaw = yaw }) } } })
			end
			table.insert(cases, { name = `{w} dropped`, weapon = weapon, length = 1.8, script = { { 0.1, lift }, { 0.8, open({ kind = "Dropped", duration = 0.41 }) } } })
			table.insert(cases, { name = `{w} strikes in the hand`, weapon = weapon, length = 2.4, script = {
				{ 0.1, lift }, { 0.4, ask("Attack", if weapon then ARSENAL[w][1] else "Kick") }, { 1.4, open({ kind = "Dropped", duration = 0.41 }) } } })
			table.insert(cases, { name = `{w} lets go at once`, weapon = weapon, length = 1.2, script = { { 0.1, lift }, { 0.16, function(f) f.hung = nil end } } })
		end
		return cases
	end)
	smoothly("without a weapon", function()
		local cases = {}
		for name, missing in { ["both arms"] = {}, ["left arm"] = { "RightArm" }, ["right arm"] = { "LeftArm" }, ["no arms"] = { "RightArm", "LeftArm" } } do
			local function add(what, length, script, kit)
				table.insert(cases, { name = `{name}, {what}`, missing = missing, length = length, script = script, kit = kit })
			end
			add("stands", 2.8, {})
			add("start, stop", 1.6, { { 0.1, go(0, 1) }, { 0.9, go(0, 0) } })
			add("walks", 1.6, { { 0.1, go(0, 0.4) }, { 0.9, go(0, 0) } })
			add("all ways", 2.6, { { 0.1, go(1, 0) }, { 0.6, go(0.7, 0.7) }, { 1.1, go(-1, 0) }, { 1.6, go(0, -1) }, { 2.1, go(0, 0, 4) } })
			add("kick", 1.2, { { 0.1, ask("Attack", "Kick") } })
			add("kick while running", 1.6, { { 0, go(0, 1) }, { 0.5, ask("Attack", "Kick") } })
			add("kick, hit", 1.2, { { 0.1, ask("Attack", "Kick") }, { 0.35, suffer({ kind = "Hit", duration = 0.45, yaw = 1 }) } })
			add("hit", 1, { { 0.1, suffer({ kind = "Hit", duration = 0.45, yaw = 0 }) } })
			add("Brute runs and kicks", 1.8, { { 0.1, go(0, 1) }, { 0.8, go(0, 0) }, { 0.9, ask("Attack", "Kick") } }, "Brute")
			if #missing < 2 then
				for _, limb in { "RightArm", "LeftArm" } do
					if missing[1] ~= limb then
						add(`loses the {limb}`, 1, { { 0.1, function(f) f:lose(limb) end } })
						add(`loses the {limb} running`, 1.4, { { 0, go(0, 1) }, { 0.6, function(f) f:lose(limb) end } })
					end
				end
				add("draws", 1, { { 0.1, function(f) f:draw("Katana") end } })
			end
			add("loses a leg", 1.1, { { 0.1, function(f) f:lose("LeftLeg") end } })
		end
		table.insert(cases, { name = "hops", missing = { "LeftLeg" }, length = 2.2, script = { { 0.1, go(0, 1) }, { 1.4, go(0, 0) } } })
		table.insert(cases, { name = "hop kick", missing = { "RightLeg" }, length = 1.3, script = { { 0.1, ask("Attack", "Kick") } } })
		for _, leg in { "RightLeg", "LeftLeg" } do
			table.insert(cases, { name = `no arms and no {leg}, kick`, missing = { "RightArm", "LeftArm", leg }, length = 1.4, script = { { 0.1, ask("Attack", "Kick") } } })
		end
		return cases
	end)
	t.test("the kick of somebody without arms announces itself: knee at the chest and leaning away, on two legs and on one", function()
		local kick, drive = {}, {}
		for _, pair in { { "Kick_Kick", "Kick_Drive" }, { "Kick_Leap", "Kick_DriveLeap" } } do
			expect.truthy(Library.own(pair[2]), pair[2])
			-- most of the way through the warning; the pelvis' and the torso's pitch, the height of the foot
			Clip.sample(Library.get(pair[1]), 0.88, kick)
			Clip.sample(Library.get(pair[2]), 0.88, drive)
			local back = math.deg(drive[5] + drive[8] - kick[5] - kick[8])
			expect.truthy(math.abs(back) > 12, `{pair[2]} leans {back} degrees otherwise than {pair[1]}`)
			expect.truthy(drive[28] > kick[28] + 0.05, `{pair[2]}: foot at {drive[28]}, in {pair[1]} at {kick[28]}`)
		end
	end)
	t.test("in its active window a weapon runs where the fights were tuned with it, whatever the body looks like", function()
		local worst, where, count = 0, "", 0
		for _, path in require(game:GetService("ServerStorage").VoxelLab.BladePaths) do
			local kick = path.weapon == "Kick"
			local f = fighter(path.kit, if kick then "Longsword" else path.weapon)
			f.blocked = not path.free
			local move = Weapons.get(path.weapon).moves[path.move]
			local far = 0
			for _, box in Weapons.get(path.weapon).boxes do far = math.max(far, box.size.Z / 2 - box.offset.Position.Z) end
			expect.truthy(f:ask("Attack", path.move, path.pitch))
			f:sync()
			for i = 0, 4 do
				local at = move.startup + move.active * i / 4
				while f.now < at - 1e-9 do
					f.dt = math.min(1 / 240, at - f.now)
					f:step()
				end
				local b = f.body
				local corner, poses, grips = Pose.solve(b.kit, b.rig, b.center, f.state)
				local limb = if kick then "RightLeg" else "RightArm"
				local l = b.kit.limbs[limb]
				local grip = f.state.frame:Inverse() * corner * poses[l.tail] * CFrame.new(l.tip * b.kit.unit) * grips[limb]
				for j, z in { far / 2, far } do
					local c = i * 6 + j * 3 - 2
					local off = (grip * Vector3.new(0, 0, -z) - Vector3.new(path.at[c], path.at[c + 1], path.at[c + 2])).Magnitude
					if off > worst then worst, where = off, `{path.kit} {path.move}, aim {path.pitch}, instant {i + 1}{if path.free then "" else ", held back"}` end
				end
			end
			count += 1
		end
		expect.truthy(worst < 0.1, `a weapon is {worst} studs from its path: {where}`)
		return string.format("%d paths, at most %.3f studs off (%s)", count, worst, where)
	end)
	smoothly("putting the hammer down and taking it up again", function()
		local cases = {}
		local function add(name, length, script, options)
			table.insert(script, { 0, function(f) f.alone = true end })
			local case = { name = name, weapon = "Hammer", length = length, script = script }
			for k, v in options or {} do case[k] = v end
			table.insert(cases, case)
		end
		for _, at in { 1.9, 3.2 } do -- on the way down, and long after
			for _, move in ARSENAL.Hammer do add(`{move} at {at}`, at + 1.5, { { at, ask("Attack", move) } }) end
			add(`guard at {at}`, at + 0.6, { { at, ask("GuardUp", "Left") } })
			add(`off at {at}`, at + 0.6, { { at, go(0, 1) } })
			add(`aside at {at}`, at + 0.6, { { at, go(1, 0) } })
			add(`hit at {at}`, at + 0.7, { { at, suffer({ kind = "Hit", duration = 0.45, yaw = 1 }) } })
			add(`roll at {at}`, at + 0.9, { { at, function(f) CombatState.request(f.machine, { kind = "Roll", yaw = 2, pitch = 0 }, f.now, f.caps) end } })
		end
		add("Brute", 4.6, { { 3.2, ask("Attack", "Smash") } }, { kit = "Brute" })
		add("left hand", 4.6, { { 3.2, ask("Attack", "Swing") } }, { hand = "LeftArm" })
		return cases
	end)
	t.test("whoever puts his weapon down strikes, guards and hits like one who is ready", function()
		local worst, where, count = 0, "", 0
		for _, w in WEAPONS do
			for _, name in ARSENAL[w] do
				local move = Weapons.get(w).moves[name]
				local ready, resting = fighter("Player", w), fighter("Player", w)
				resting.alone, resting.state.rested = true, Pose.SETTLED
				for _, f in { ready, resting } do
					expect.truthy(f:ask("Attack", name))
					f:sync()
				end
				while ready.now < move.startup + move.active do
					ready:step() resting:step()
					if ready.now >= move.startup then
						local _, a = points(ready)
						local _, b = points(resting)
						local tip = Vector3.new(0, 0, -FAR[w])
						local off = math.max((a * tip - b * tip).Magnitude, (a.Position - b.Position).Magnitude)
						if off > worst then worst, where = off, `{w} {name} at {ready.now} s` end
						count += 1
					end
				end
			end
		end
		expect.truthy(worst < 0.01, `a blow out of the rest runs {worst} studs beside: {where}`)
		return string.format("%d instants, at most %.4f studs apart", count, worst)
	end)
	local function roll(yaw)
		return function(f)
			if not CombatState.request(f.machine, { kind = "Roll", yaw = yaw, pitch = 0 }, f.now, f.caps) then f.refused += 1 end
		end
	end
	smoothly("rolls, into them and out of them", function()
		local cases = {}
		local function add(name, weapon, length, script, more)
			local case = { name = name, weapon = weapon, length = length, script = script }
			for k, v in more or {} do case[k] = v end
			table.insert(cases, case)
		end
		for i = -3, 4 do
			add(`way {i}`, "Longsword", 0.95, { { 0.1, roll(i * math.pi / 4) } })
		end
		for _, w in { "Longsword", "Katana", "Hammer", false } do
			local name, weapon = w or "nothing", w or nil
			local first = if w then ARSENAL[w][1] else "Kick"
			add(`{name}, running on`, weapon, 1.6, { { 0, go(0, 1) }, { 0.5, roll(math.pi) }, { 1.3, go(0, 0) } })
			add(`{name}, hit in it`, weapon, 1.1, { { 0.1, roll(-math.pi / 2) }, { 0.5, suffer({ kind = "Hit", duration = 0.45, yaw = 1 }) } })
			add(`{name}, blow after it`, weapon, 1.6, { { 0.1, roll(math.pi) }, { 0.5, ask("Attack", first) } })
			if w then
				local m = Weapons.get(w).moves[first]
				add(`{name}, out of a guard and into one`, weapon, 1.2, { { 0, ask("GuardUp", "Left") }, { 0.3, roll(0) }, { 0.7, ask("GuardUp", "Right") } })
				add(`{name}, after a blow`, weapon, m.startup + m.active + m.recovery + 0.9, { { 0.05, ask("Attack", first) },
					{ 0.05 + m.startup + m.active + 0.6 * m.recovery, roll(math.pi / 2) } })
			end
		end
		for _, kit in { "Raider", "Brute" } do
			add(`{kit}`, "Hammer", 0.95, { { 0.1, roll(math.pi) } }, { kit = kit })
			add(`{kit} backwards`, "Longsword", 0.95, { { 0.1, roll(0) } }, { kit = kit })
		end
		add("one arm", "Longsword", 0.95, { { 0.1, roll(math.pi) } }, { missing = { "LeftArm" } })
		add("no arm", nil, 0.95, { { 0.1, roll(math.pi) } }, { missing = { "LeftArm", "RightArm" } })
		return cases
	end)
	t.test("a step is heard when the limb comes down, whoever takes it and however fast", function()
		local worst, where = 0, ""
		for _, case in {
			{ "Player", "Longsword", { 6, 14 }, { RightLeg = true, LeftLeg = true } }, { "Brute", "Hammer", { 5, 11 }, { RightLeg = true, LeftLeg = true } },
			{ "Ravager", nil, { 5, 9, 18 }, { RightLeg = true, LeftLeg = true, RightArm = true, LeftArm = true } },
		} do
			local b = bodyOf(case[1])
			-- the flesh from the ankle or the wrist on, as corners of its box
			local corners = {}
			for limb in case[4] do
				local l = b.kit.limbs[limb]
				local bone, min, max = l.tail or l.lower, Vector3.one * math.huge, Vector3.one * -math.huge
				for _, idx in b.grid:occupied() do
					if buffer.readu8(b.grid.bone, idx) == bone then
						local c = b.grid:center(idx)
						min, max = min:Min(c), max:Max(c)
					end
				end
				local half = b.grid.voxelSize / 2
				corners[limb] = {}
				for i = 0, 7 do
					corners[limb][i + 1] = Vector3.new(if i % 2 == 0 then min.X - half else max.X + half, min.Y - half, if i // 2 % 2 == 0 then min.Z - half else max.Z + half)
				end
			end
			for _, speed in case[3] do
				for _, way in { Vector3.new(0, 0, -1), Vector3.new(1, 0, 0), Vector3.new(0, 0, 1) } do
					local s = Pose.rest(CFrame.identity, b.rig.supports)
					s.weapon, s.hand, s.walk, s.vel = case[2], if case[2] then "RightArm" else nil, 1, way * speed
					local function height(limb, share)
						s.phase = share * 2 * math.pi
						local corner, poses = Pose.solve(b.kit, b.rig, b.center, s)
						local l, low = b.kit.limbs[limb], math.huge
						for _, c in corners[limb] do low = math.min(low, (corner * poses[l.tail or l.lower] * c).Y) end
						return low
					end
					local beats = table.clone(b.kit.beats(s))
					local heard = 0.05 * b.kit.gait(s, way * speed, 0, 1) / (2 * math.pi) -- nobody hears that a foot is 0.05 s late
					for limb in case[4] do
						local at = beats[limb]
						expect.truthy(at, `{case[1]} {limb}`)
						local before, on, top = height(limb, at - 0.08), height(limb, at + heard), -math.huge
						for i = 0, 40 do top = math.max(top, height(limb, i / 40)) end
						local off = math.abs(on - height(limb, at + heard + 0.06))
						expect.truthy(off < 0.1 + 0.2 * (top - on) and before > on + 0.05, `{case[1]} {limb} at {speed} {way}: {before} just before, {on} as it comes down, {top} at most, {off} away from there later`)
						if off > worst then worst, where = off, `{case[1]} {limb} at {speed}` end
					end
				end
			end
		end
		return string.format("%.2f studs off the ground at worst (%s)", worst, where)
	end)

	t.test("a roll goes over the back, on the ground and not through it", function()
		local deepest, bladeLow, where = 0, math.huge, ""
		for _, kit in { "Player", "Raider", "Brute", "Champion", "Executioner", "Sentinel", "Gladiator" } do
			for _, w in if table.find({ "Player", "Raider", "Brute" }, kit) then WEAPONS else { "Longsword" } do
				for i = -3, 4, if w == "Longsword" then 1 else 2 do
					local f = fighter(kit, w)
					roll(i * math.pi / 4)(f)
					f:sync()
					local what = `{kit}, {w}, way {i}`
					local over, hipsAbove = 1, -math.huge
					for frame = 0, 11 do
						f.state.actionT = frame * 0.05
						local b = f.body
						local corner, poses, grips = Pose.solve(b.kit, b.rig, b.center, f.state)
						local at = {}
						for name, bone in b.bones do at[name] = corner * poses[bone] end
						over = math.min(over, at.Torso.UpVector.Y)
						hipsAbove = math.max(hipsAbove, (at.Pelvis * b.rig.bones[b.bones.Pelvis].pivot).Y - (at.Head * b.rig.bones[b.bones.Head].pivot).Y)
						for _, cell in b.grid:occupied() do
							local bone = buffer.readu8(b.grid.bone, cell)
							local y = (corner * (poses[bone] * b.grid:center(cell))).Y
							if y < -deepest then deepest = -y end
							if y < -0.4 then error(`{what}: {b.rig.bones[bone].name} is {-y} studs in the ground at {f.state.actionT} s`) end
						end
						local l = b.kit.limbs.RightArm
						local grip = corner * poses[l.tail] * CFrame.new(l.tip * b.kit.unit) * grips.RightArm
						for _, box in Weapons.get(w).boxes do
							local at, half = grip * box.offset, box.size / 2
							local low = at.Position.Y - math.abs(at.XVector.Y) * half.X - math.abs(at.YVector.Y) * half.Y - math.abs(at.ZVector.Y) * half.Z
							if low < bladeLow then bladeLow, where = low, `{what} at {f.state.actionT} s` end
						end
					end
					expect.truthy(over < -0.6, `{what}: the trunk only leans to {over}`)
					expect.truthy(hipsAbove > 0.4, `{what}: the hips do not pass over the head ({hipsAbove})`)
				end
			end
		end
		expect.truthy(bladeLow > -0.1, `a weapon is {-bladeLow} studs in the ground: {where}`)
		return string.format("deepest cell %.2f studs, weapons %.2f studs above it", deepest, bladeLow)
	end)
	smoothly("knocked down and up again", function()
		local cases = {}
		local function down(yaw, duration) return suffer({ kind = "Knockdown", yaw = yaw, duration = duration }) end
		local function add(name, weapon, length, script, more)
			local case = { name = name, weapon = weapon, length = length, script = script }
			for k, v in more or {} do case[k] = v end
			table.insert(cases, case)
		end
		for i = -3, 4 do
			add(`way {i}`, "Longsword", 1.6, { { 0.1, down(i * math.pi / 4) } })
		end
		for _, w in { "Longsword", "Katana", "Hammer", false } do
			local name, weapon = w or "nothing", w or nil
			add(`{name}, running`, weapon, 2, { { 0, go(0, 1) }, { 0.5, down(0) } })
			add(`{name}, hit while it gets up`, weapon, 2, { { 0.1, down(1) }, { 1.1, suffer({ kind = "Hit", duration = 0.4, yaw = 0 }) } })
			add(`{name}, for longer`, weapon, 2.4, { { 0.1, down(math.pi, 2) } })
			add(`{name}, not for long`, weapon, 1.4, { { 0.1, down(-1.5, 0.9) } })
			if w then
				local first = ARSENAL[w][1]
				local m = Weapons.get(w).moves[first]
				for _, share in { 0.8, 1.5, 2.3 } do
					local at = 0.1 + (if share < 1 then share * m.startup elseif share < 2 then m.startup + (share - 1) * m.active else m.startup + m.active + (share - 2) * m.recovery)
					add(`{name}, in a blow at {share}`, weapon, at + 1.5, { { 0.1, ask("Attack", first) }, { at, down(0.4) } })
				end
				add(`{name}, out of a guard`, weapon, 2.1, { { 0, ask("GuardUp", "High") }, { 0.5, down(0) } })
				add(`{name}, blow after it`, weapon, 2.6, { { 0.1, down(2) }, { 1.42, ask("Attack", first) } })
			end
		end
		for _, kit in { "Raider", "Brute" } do
			add(`{kit}`, "Hammer", 1.6, { { 0.1, down(0) } }, { kit = kit })
			add(`{kit} sideways`, "Longsword", 1.6, { { 0.1, down(1.6) } }, { kit = kit })
		end
		add("one arm", "Longsword", 1.6, { { 0.1, down(0) } }, { missing = { "LeftArm" } })
		add("no arm", nil, 1.6, { { 0.1, down(math.pi) } }, { missing = { "LeftArm", "RightArm" } })
		add("one leg", "Longsword", 1.8, { { 0.1, down(0.5) } }, { missing = { "LeftLeg" } })
		add("one leg, sideways", nil, 1.8, { { 0.1, down(-1.5) } }, { missing = { "RightLeg" } })
		return cases
	end)
	t.test("who is knocked down lies on the ground, neither in it nor over it", function()
		local deepest, highest, flattest, bladeLow, where = 0, 0, 0, math.huge, ""
		for _, kit in { "Player", "Raider", "Brute", "Champion", "Executioner", "Sentinel", "Gladiator" } do
			for _, w in if table.find({ "Player", "Raider", "Brute" }, kit) then WEAPONS else { "Longsword" } do
				for i = -3, 4, if w == "Longsword" then 1 else 2 do
					local f = fighter(kit, w)
					f:suffer({ kind = "Knockdown", yaw = i * math.pi / 4 })
					f:sync()
					for frame = 1, 26 do
						f.state.actionT = frame * 0.05
						local b = f.body
						local corner, poses, grips = Pose.solve(b.kit, b.rig, b.center, f.state)
						local what = `{kit}, {w}, way {i} at {f.state.actionT} s`
						local low = math.huge
						for _, cell in b.grid:occupied() do
							local bone = buffer.readu8(b.grid.bone, cell)
							local y = (corner * (poses[bone] * b.grid:center(cell))).Y
							if y < low then low = y end
							if y < -0.5 then error(`{what}: {b.rig.bones[bone].name} is {-y} studs in the ground`) end
						end
						deepest = math.max(deepest, -low)
						if frame >= 8 and frame <= 11 then -- after it has bounced, before it gets up
							local torso = b.bones.Torso
							local tall = (corner * (poses[torso] * b.rig.bones[torso].pivot)).Y / b.rig.bones[torso].pivot.Y
							local lean = math.abs((corner * poses[torso]).UpVector.Y)
							highest, flattest = math.max(highest, tall), math.max(flattest, lean)
							expect.truthy(low < 0.1 + 0.3, `{what}: the lowest cell is {low} studs above the ground`) -- its middle: half a cell, and a little air
							expect.truthy(tall < (if kit == "Brute" then 0.66 else 0.55), `{what}: the waist is still at {tall} of its height`) -- his chest is 1.6 studs deep from the middle
							expect.truthy(lean < 0.5, `{what}: the trunk leans at {lean}`)
						end
						local l = b.kit.limbs.RightArm
						local grip = corner * poses[l.tail] * CFrame.new(l.tip * b.kit.unit) * grips.RightArm
						for _, box in Weapons.get(w).boxes do
							local at, half = grip * box.offset, box.size / 2
							local under = at.Position.Y - math.abs(at.XVector.Y) * half.X - math.abs(at.YVector.Y) * half.Y - math.abs(at.ZVector.Y) * half.Z
							if under < bladeLow then bladeLow, where = under, what end
						end
					end
				end
			end
		end
		expect.truthy(bladeLow > -0.1, `a weapon is {-bladeLow} studs in the ground: {where}`)
		return string.format("deepest cell %.2f studs, waist at most at %.2f of its height, leaning %.2f, weapons %.2f studs above the ground", deepest, highest, flattest, bladeLow)
	end)
	smoothly("other kits and the left hand", function()
		local cases = {}
		for _, kit in { "Raider", "Brute" } do
			for _, w in WEAPONS do
				local moves = ARSENAL[w]
				table.insert(cases, { name = `{kit} {w}`, kit = kit, weapon = w, length = 3, script = {
					{ 0.1, ask("Attack", moves[1]) }, { 0.6, ask("Attack", moves[2]) }, { 1.6, go(0, 1) }, { 2.4, go(0, 0) } } })
			end
		end
		for _, w in { "Longsword", "Katana" } do
			table.insert(cases, { name = `left-handed {w}`, weapon = w, hand = "LeftArm", missing = { "RightArm" }, length = 2, script = {
				{ 0.1, ask("Attack", ARSENAL[w][1]) }, { 0.45, ask("Attack", ARSENAL[w][2]) }, { 1.2, ask("GuardUp", "Left") } } })
		end
		return cases
	end)
end
