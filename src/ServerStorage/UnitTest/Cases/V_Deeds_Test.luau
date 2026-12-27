--!nocheck
-- What is counted for the tasks of a day and for the marks, from the deed to the data store: the real session with the real course
-- of every mode, the real rewards, counter and accounts; only bodies and the store are of paper. A book beside it is kept by
-- whoever does the deeds, so nothing here believes the server's own count. docs/ravage-shop-plan.md, part 5, has the list.
return function(t)
	local expect = t.expect
	local ReplicatedStorage, ServerStorage = game:GetService("ReplicatedStorage"), game:GetService("ServerStorage")
	local Lab = ServerStorage.VoxelLab
	local SessionModel = require(ReplicatedStorage.VoxelNet.SessionModel)
	local Duel, Endless, FreeForAll, Session = require(Lab.Modes.Duel), require(Lab.Modes.Endless), require(Lab.Modes.FreeForAll), require(Lab.Modes.Session)
	local Account, Counter, Rewards = require(Lab.Shop.Account), require(Lab.Shop.Counter), require(Lab.Shop.Rewards)
	local SlowStore = require(ServerStorage.UnitTest.SlowStore)
	local DAY, EPOCH, DT = 86400, 1728000000, 0.1 -- SlowStore's clock begins at EPOCH, the first moment of a day
	local FIRST = EPOCH // DAY
	local WHAT = { "parries", "limbs", "felled", "monsters", "waves", "great", "wave" }

	-- One store, and servers around it. early: so many seconds before midnight it begins, on that day.
	local function world(date, early)
		local W = SlowStore.world(); W.book, W.lines, W.servers_ = {}, {}, {}
		local offset = (date - FIRST + 1) * DAY - (early or DAY)
		function W.time() return EPOCH + offset + W.clock end
		function W.date() return W.time() // DAY end
		-- What this player has done, on the day on which the wave or match with it was over.
		function W.note(day, id, what, n) local b = W.book[id] or {}; W.book[id] = b; b[day] = b[day] or {}; b[day][what] = (b[day][what] or 0) + n end
		function W.did(id, what) local a = W.data[`User_{id}`]; return if a and a.day.date == W.date() then a.day.did[what] or 0 else 0 end
		function W.coins(id) local a = W.data[`User_{id}`]; return if a then Account.coins(a, "Arena") else 0 end
		-- By the book: the coins of all tasks of all days.
		function W.owed(id)
			local sum = 0
			for day, b in W.book[id] or {} do
				local all = 0
				for _, one in Rewards.tasks(day) do if (b[one.what] or 0) >= one.goal then sum += 50; all += 1 end end
				sum += if all == 3 then 50 else 0
			end
			return sum
		end

		function W.open()
			local S = { people = {}, there = {}, pending = {}, reports = {}, seen = {}, bodies = 0, lost = false }
			local accounts = W.server({ time = W.time }); S.accounts = accounts
			local rewards = Rewards.new({ put = function(id, change) return accounts:put(id, change) end, of = function(id) return accounts:of(id) end, date = W.date, server = accounts.io.server })
			S.rewards = rewards
			S.counter = Counter.new({
				accounts = accounts, now = function() return W.clock end, spawn = W.go, date = W.date, plays = function() return nil end, dress = function() end,
				send = function(id, m) S.seen[id] = S.seen[id] or {}; if m.account then S.seen[id].account = SlowStore.copy(m.account) end; if m.reward then S.seen[id].reward = m.reward end end,
			}, rewards)
			local ground = {
				next = function(wave, players)
					local comers, boss = {}, wave % 5 == 0
					for i = 1, 2 * players do comers[i] = { kind = if boss and i <= 2 then "Ravager" else "Raider" } end
					return { wave = wave, title = "", comers = comers, boss = boss, last = false, entrances = 1, together = 9 }
				end,
				enter = function(comer) local o = { kind = comer.kind, stands = true }; table.insert(S.there, o); return o end, stands = function(o) return o.stands end,
				leave = function(o) o.stands = false; local i = table.find(S.there, o); if i then table.remove(S.there, i) end end,
				mend = function() end, clean = function() table.clear(S.there) end, mood = function() return if S.lost then "Lost" else "Busy" end,
			}
			local paper = { begin = function() end, ended = function() end, fresh = function() for _, p in S.people do p.fighter = 0 end end }
			local session = Session.new({
				now = function() return W.clock end, people = function() return S.people end, tell = function() end, choices = function() return {} end,
				build = function() table.clear(S.there) end, built = function() return true end, arena = function() return "", "" end, clean = function() table.clear(S.there) end,
				course = function(match, io)
					return if match.mode == "Endless" then Endless.new(io, ground, 3) elseif match.mode == "Duel" then Duel.new(io, SessionModel.format(match), paper) else FreeForAll.new(io, SessionModel.format(match), paper)
				end,
				report = function(r)
					-- Now it counts, for this day: what everybody has done since the last time.
					local day = W.date(); table.insert(S.reports, r)
					for id, deeds in S.pending do for what, n in deeds do W.note(day, id, what, n) end end; S.pending = {}
					for _, share in r.shares do
						if r.kind == "Wave" and r.won and not S.lost and share.felled + share.helped > 0 then W.note(day, share.id, "waves", 1); local b = W.book[share.id][day]; b.wave = math.max(b.wave or 0, r.wave); if r.boss then W.note(day, share.id, "great", 1) end end
					end
					S.counter:over(r)
				end,
			})
			S.session = session
			function S.join(id)
				local p = { id = id, name = `P{id}`, loaded = true, fighter = 0, alive = false, whole = 1, fellAt = nil }
				table.insert(S.people, p); S.counter:join(id); S.counter:asked(id, { kind = "account" }); return p
			end
			function S.leave(id) for i, p in S.people do if p.id == id then table.remove(S.people, i); S.counter:leave(id); return end end end
			function S.ask(id, ask) return session:ask(id, ask) end
			function S.phase() return if session.stage == "Match" then session.course.state.phase else session.stage end
			function S.step()
				session:step(DT)
				for _, p in S.people do -- as PlayerBinding does it
					if not session:body(p.id) then p.fighter, p.alive, p.fellAt = 0, false, nil
					elseif p.fighter == 0 or (not p.alive and session:returns(p.id, W.clock - p.fellAt)) then S.bodies += 1; p.fighter, p.alive, p.fellAt = S.bodies, true, nil end
				end
				S.counter:step()
			end
			-- Deeds, as Host tells of them; the book keeps them until the report.
			local function deed(id, what, n) local d = S.pending[id] or {}; S.pending[id] = d; d[what] = (d[what] or 0) + n end
			function S.parry(id, n) for _ = 1, n or 1 do session:parried(id); deed(id, "parries", 1) end end
			function S.maim(id, n) session:wounded(S.there[1] or {}, id); session:maimed(id, n); deed(id, "limbs", n) end
			function S.fell(id, o) -- an opponent, or a player
				if o.id then o.alive, o.fellAt = false, W.clock else o.stands = false end
				session:wounded(o, id, o.id); session:fell(o, { player = o.id, kind = o.kind, by = id }); deed(id, "felled", 1); if o.kind == "Ravager" then deed(id, "monsters", 1) end
			end
			function S.of(id) for _, p in S.people do if p.id == id then return p end end; return nil end
			-- Everybody who stands; one after the other by those named.
			function S.win(...) local by, i = { ... }, 0; for _, o in table.clone(S.there) do if o.stands then i += 1; S.fell(by[(i - 1) % #by + 1], o) end end end
			table.insert(W.servers_, S)
			return S
		end
		W.step = function() for _, S in W.servers_ do S.step() end end
		function W.till(what, seconds) for _ = 1, (seconds or 400) * 10 do if what() then return true end; W.run(DT) end; error(`it does not come to it: {W.servers_[1].phase()}`, 0) end
		return W
	end
	local function fight(W, S) W.till(function() return S.phase() == "Fight" or S.phase() == "Overtime" end); W.run(1.5) end -- and all of them are there
	-- The wave is won, however long it takes until all have come.
	local function beat(W, S, ...) fight(W, S); local n = #S.reports; while #S.reports == n do S.win(...); W.run(0.5) end end
	local function start(W, S, ids, match) -- a match of these; whoever is there already goes on
		for _, id in ids do if not S.of(id) then S.join(id) end end; W.run(1)
		match.kind, match.open = "open", #ids > 1; assert(S.ask(ids[1], match)); W.run(0.2)
		for i = 2, #ids do assert(S.ask(ids[i], { kind = "join" })) end; W.run(0.2); if #ids > 1 then S.ask(ids[1], { kind = "start" }) end
	end
	local function lines(reward) local out = {}; for _, l in if reward then reward.lines else {} do table.insert(out, `{l.what} {l.coins}`) end; return table.concat(out, ", ") end
	-- A day of each task, so that nothing here depends on which day it is.
	local function dayWith(...)
		for date = FIRST, FIRST + 400 do
			local titles = {}; for _, one in Rewards.tasks(date) do titles[one.title] = true end
			local all = true; for _, title in { ... } do all = all and titles[title] == true end
			if all then return date end
		end
		error("no such day")
	end

	t.test("deeds: parry fifteen, fell twelve, clear twelve waves: each blow counts once, the coins come with the last one, and never again", function()
		local W = world(dayWith("Parry fifteen blows", "Fell twelve opponents", "Clear twelve waves")); local S = W.open(); local got = {}
		start(W, S, { 1 }, { mode = "Endless", difficulty = "Easy" })
		for n = 1, 14 do
			fight(W, S); S.parry(1, 2); W.run(1); S.win(1); W.till(function() return #S.reports == n end); W.run(0.2)
			local shown = S.seen[1].account.tasks; expect.equal(shown[1].count, math.min(15, 2 * n)); expect.equal(shown[2].count, math.min(12, 2 * n)); expect.equal(shown[3].count, math.min(12, n))
			for _, l in S.seen[1].reward.lines do if l.what == "tasks" then got[n] = l.coins end end
		end
		expect.equal(got[6], 50, "twelve felled"); expect.equal(got[8], 50, "the fifteenth parry"); expect.equal(got[12], 100, "the last one, and what all three pay")
		local n = 0; for _ in got do n += 1 end; expect.equal(n, 3); W.run(10)
		for what, sum in { parries = 28, felled = 28, waves = 14, great = 2, monsters = 4 } do expect.equal(W.did(1, what), sum, what) end
		expect.equal(W.owed(1), 200); local a = W.data.User_1; expect.truthy(a.marks["Easy:5"] and a.marks["Easy:10"] and not a.marks["Easy:15"])
		local waves = 0; for wave = 1, 14 do local all, great = Rewards.wave(wave, wave % 5 == 0, "Easy"); waves += all + great end
		expect.equal(W.coins(1), 150 + 200 + 150 + waves, "the gift, the tasks, two marks and the waves")
	end)

	t.test("deeds: in every mode what one has done counts for the tasks, once, also of whoever goes before the end; nothing of the hall does", function()
		local out = {}
		for _, match in { { mode = "Endless", difficulty = "Normal" }, { mode = "Duel", format = "Three" }, { mode = "FreeForAll", format = "Ten" }, { mode = "FreeForAll", format = "Last" } } do
			local W = world(FIRST); local S = W.open(); local ids = if match.mode == "Duel" then { 1, 2 } else { 1, 2, 3 }
			if match.format then local known = false; for _, f in SessionModel.mode(match.mode).formats do known = known or f.id == match.format end; if not known then match.format = SessionModel.mode(match.mode).formats[1].id end end
			S.join(1); W.run(1); S.session:parried(1); S.session:maimed(1, 1); S.session:wounded({}, 1)
			start(W, S, ids, match); fight(W, S)
			S.parry(1, 3); S.maim(1, 2); S.parry(2); W.run(2)
			if #ids == 3 then S.parry(3, 4); S.leave(3); W.run(1) end
			for _ = 1, 40 do
				if S.session.stage ~= "Match" then break end
				if S.phase() == "Fight" then
					if match.mode == "Endless" then S.win(1, 2); if #S.reports >= 2 then S.ask(1, { kind = "leave" }); S.ask(2, { kind = "leave" }) end
					else local o = S.of(2); if o.alive then S.maim(1, 1); S.fell(1, o) end end
				end
				W.run(2)
			end
			W.till(function() return S.session.stage ~= "Match" end); W.run(10)
			expect.truthy(#S.reports >= 1); if match.mode ~= "Endless" then expect.equal(#S.reports, 1) end
			for _, id in ids do
				local b = (W.book[id] or {})[FIRST] or {}
				for _, what in WHAT do expect.equal(W.did(id, what), b[what] or 0, `{match.mode} {match.format or ""}: {what} of {id}`) end
			end
			expect.truthy(W.did(1, "felled") > 0); expect.truthy(W.did(1, "parries") == 3 and W.did(2, "parries") == 1); if #ids == 3 then expect.equal(W.did(3, "parries"), 4, "who went before the end") end
			table.insert(out, `{match.mode} {match.format or ""}: {W.did(1, "felled")} felled, {W.did(1, "limbs")} limbs`)
		end
		return table.concat(out, "; ")
	end)

	t.test("deeds: a match that is over just before midnight and is written after it: what the screen has said is in the store", function()
		local date = dayWith("Take ten limbs", "Fell twelve opponents")
		local W = world(date, 130); local S = W.open(); start(W, S, { 1, 2 }, { mode = "Duel", format = "Three" }); fight(W, S)
		S.maim(1, 10); S.session:wounded({}, 2, 1); S.fell(1, S.of(2)); W.run(5); fight(W, S); W.till(function() return W.date() == date and W.time() % DAY > DAY - 6.5 end); S.fell(1, S.of(2))
		W.till(function() return #S.reports == 1 end); W.run(0.2); expect.equal(W.date(), date, "it is still today")
		expect.truthy(string.find(lines(S.seen[1].reward), "match %d+, won %d+, tasks 50"), lines(S.seen[1].reward)); local shown = S.seen[1].account.coins.Arena; expect.truthy(shown > 200)
		expect.equal(W.data.User_1 and W.data.User_1.day.did.limbs, nil, "and not written yet"); W.run(15); expect.equal(W.date(), date + 1)
		expect.equal(W.coins(1), shown); expect.equal(S.seen[1].account.coins.Arena, shown); expect.equal(W.data.User_1.day.date, date, "it was that day's")
		-- the most of a day: what was earned today does not count for tomorrow
		expect.truthy(W.data.User_1.day.paid.versus > 0); expect.equal(Account.apply(W.data.User_1, { kind = "earn", id = "n", currency = "Arena", coins = 600, daily = { source = "versus", most = 600, date = date + 1 } }, W.time()).day.paid.versus, 600)
	end)

	t.test("deeds: at midnight every page has the tasks of the new day at zero, by itself; a wave counts for the day on which it ends", function()
		local date = dayWith("Parry eight blows"); local W = world(date, 24); local S = W.open(); start(W, S, { 1 }, { mode = "Endless", difficulty = "Normal" }); S.join(2)
		fight(W, S); S.parry(1, 5); S.win(1); W.till(function() return #S.reports == 1 end); fight(W, S); S.parry(1, 4); W.run(0.2)
		expect.equal(S.seen[1].account.tasks[1].count, 5); expect.equal(W.date(), date); W.till(function() return W.date() == date + 1 end); W.run(0.3); expect.equal(#S.reports, 1, "in the middle of the wave")
		for id = 1, 2 do for i, one in Rewards.tasks(date + 1) do local seen = S.seen[id].account.tasks[i]; expect.equal(seen.title, one.title); expect.equal(seen.count, 0) end end
		S.seen[2].account = nil; W.run(5); expect.equal(S.seen[2].account, nil, "once is enough")
		S.win(1); W.till(function() return #S.reports == 2 end); W.run(10); expect.equal(W.did(1, "parries"), 4); expect.equal(W.data.User_1.day.date, date + 1); expect.equal(W.owed(1), 0)
	end)

	t.test("deeds: half on one server and half on the next is a whole, and pays once, also if the first writes late, twice, or says it has not", function()
		for _, how in { "", "late", "twice", "lies" } do
			local W = world(dayWith("Parry fifteen blows", "Clear twelve waves")); local A, B = W.open(), W.open()
			start(W, A, { 1, 2 }, { mode = "Endless", difficulty = "Normal" }); fight(W, A); A.parry(1, 8); W.run(1); A.leave(1); W.run(0.5) -- in the middle of the wave
			start(W, B, { 1 }, { mode = "Endless", difficulty = "Normal" }); W.twice = how == "twice"
			A.win(2); if how == "late" then W.fails = 3 elseif how == "lies" then W.lies = 2 end; W.till(function() return #A.reports == 1 end)
			fight(W, B); B.parry(1, 7); B.win(1); W.till(function() return #B.reports == 1 end); W.run(60)
			expect.equal(W.did(1, "parries"), 15, how); expect.equal(W.owed(1), 50)
			fight(W, B); B.parry(1, 20); B.win(1); W.till(function() return #B.reports == 2 end); W.run(30)
			expect.equal(W.coins(1), 150 + 50 + 9 + 10, `{how}: the gift, the task, and two waves; the one it left was won without it`)
		end
	end)

	t.test("deeds: a mark is paid once, whatever server the run is on, and also to whoever leaves before its wave is won", function()
		local W = world(dayWith("Fell two monsters")); local A, B = W.open(), W.open()
		start(W, A, { 1, 2 }, { mode = "Endless", difficulty = "Normal" }); start(W, B, { 3 }, { mode = "Endless", difficulty = "Normal" })
		for _ = 1, 4 do for _, S in { A, B } do if S == A then beat(W, S, 1, 2) else beat(W, S, 3) end end end
		fight(W, A); A.fell(1, A.there[1]); A.leave(1); W.run(0.3); beat(W, A, 2); fight(W, B); B.leave(3); W.till(function() return #A.reports == 5 and #B.reports == 5 end)
		expect.equal(B.reports[5].won, false, "nobody is left there"); W.run(10); for id = 1, 3 do expect.equal(W.data[`User_{id}`].marks["Normal:5"], if id < 3 then true else nil, `{id}`) end
		-- the same once more on the other server
		local before = W.coins(1) - W.owed(1); start(W, B, { 1 }, { mode = "Endless", difficulty = "Normal" }); local from, sum = #B.reports, 0
		for n = 1, 5 do fight(W, B); B.maim(1, 1); beat(W, B, 1); expect.equal(#B.reports, from + n); local all, great = Rewards.wave(n, n == 5, "Normal"); sum += all + great end
		W.run(10); local tasks = W.owed(1); expect.equal(W.coins(1), before + sum + tasks, `no second mark; {tasks} for tasks`)
	end)

	t.test("deeds: who has gone over a slow line is still listed here while they play elsewhere: the same mark and task on both at once are paid once", function()
		local date = dayWith("Fell two monsters", "Clear wave four"); local W = world(date); local A, B = W.open(), W.open()
		for _, S in { A, B } do start(W, S, { 1 }, { mode = "Endless", difficulty = "Normal" }) end
		for _ = 1, 3 do beat(W, A, 1); beat(W, B, 1) end; W.run(10); W.fails = 2 -- neither hears of the other for a while
		for _, S in { A, B } do fight(W, S); S.win(1) end; W.till(function() return #A.reports == 4 and #B.reports == 4 end)
		for _, S in { A, B } do fight(W, S); S.win(1) end; W.till(function() return #A.reports == 5 and #B.reports == 5 end)
		expect.truthy(string.find(lines(A.seen[1].reward), "mark 50") and string.find(lines(B.seen[1].reward), "mark 50"), "both believe it"); W.run(40)
		local sum = 0; for n = 1, 5 do local all, great = Rewards.wave(n, n == 5, "Normal"); sum += 2 * (all + great) end
		expect.equal(W.did(1, "waves"), 10); expect.equal(W.coins(1), 150 + sum + 50 + W.owed(1)); expect.truthy(W.owed(1) >= 100)
	end)

	-- The one deed that a machine tells of and not a body. Host counts what the arena tells, so that has to be one for each blow.
	t.test("parry: the arena tells of it once, also when two blades meet the guard", function()
		local Core = ReplicatedStorage.VoxelCore; local Kit, Weapons, Arena = require(Core.Kit), require(Core.Weapons), require(Lab.Arena)
		local function meet(id, move, at) -- guard raised `at` seconds after the blow began; how often it was parried, or blocked, and when they met
			local folder = Instance.new("Folder"); folder.Parent = workspace; local arena = Arena.new(folder, { looseCubes = false })
			local a = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.new(), weapon = id }); local v = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.lookAt(Vector3.new(0, 0, -3.2), Vector3.zero), weapon = "Longsword" })
			local met, when, begun = { Parried = 0, Blocked = 0 }, nil, 0
			arena.listener = { impact = function(e) if met[e.kind] and e.on == v.id then met[e.kind] += 1; when = when or arena.clock - begun end end }
			arena:step(1 / 60); begun = arena.clock + math.max(-at, 0); local struck = false
			while arena.clock - begun < (if when then when + 0.35 else 0.9) do
				local now = arena.clock - begun
				if v.machine.action == nil and now >= at - 1e-6 then arena:request(v, { kind = "GuardUp" }) end
				if not struck and now >= -1e-6 then struck = true; if not arena:request(a, { kind = "Attack", move = move, pitch = 0 }) then break end end
				arena:step(1 / 120)
			end
			arena:clear(); folder:Destroy(); return met, when
		end
		local guard, ids, parried, twice = Weapons.get("Longsword").guard, { "Longsword", "Spear", "TwinBlades" }, 0, {} -- one blade, a stab, and two at once
		for _, id in ids do
			for i, move in Weapons.get(id).openers do
				if i > 1 and id ~= "TwinBlades" then break end -- two blades: all of them
				local early, touch = meet(id, move, -0.3); expect.truthy(early.Blocked <= 1, `{id} {move}: blocked {early.Blocked} times`)
				if touch then
					local met = meet(id, move, touch - guard.raise - Weapons.PARRY / 2); parried += math.min(met.Parried, 1); if met.Parried > 1 then table.insert(twice, `{id} {move}: {met.Parried}`) end
				end
			end
		end
		expect.equal(table.concat(twice, ", "), ""); expect.truthy(parried >= #ids, `{parried}`); return `{parried} blows of {#ids} weapons`
	end)

	-- Everything at random. Where a day ends the store is well: what is late by a whole day AND from another server is lost (known issues).
	t.test("deeds: whatever modes, servers, days and a bad store one player goes through, the store has what was done, and has paid it once", function()
		local MATCHES = { { mode = "Endless", difficulty = "Easy" }, { mode = "Endless", difficulty = "Normal" }, { mode = "Duel", format = "Three" }, { mode = "FreeForAll" } }
		local days, tasks, bad = 0, 0, 0
		for seed = 1, 16 do
			local rng = Random.new(seed); local ends = seed % 2 == 0
			local W = world(FIRST + rng:NextInteger(0, 60), if ends then rng:NextInteger(60, 260) else nil); local S = { W.open(), W.open() }; local first, other = W.date(), {}
			-- What was paid besides the tasks, as each reward says.
			for _, s in S do local take = s.rewards.take; rawset(s.rewards, "take", function(self, r) local out = take(self, r); for id, reward in out do for _, l in reward.lines do if l.what ~= "tasks" and l.what ~= "mark" then other[id] = (other[id] or 0) + l.coins end end end; return out end) end
			for turn = 1, 6 do
				local s, match = S[rng:NextInteger(1, 2)], table.clone(MATCHES[rng:NextInteger(1, 4)]); local mate = 10 * turn + 1
				if match.mode == "FreeForAll" then match.format = SessionModel.mode("FreeForAll").formats[1].id end
				W.till(function() return s.session.stage == "Hall" end)
				W.slow, W.twice = rng:NextNumber(0.1, 2), rng:NextNumber() < 0.3
				start(W, s, if match.mode == "FreeForAll" then { 1, mate, mate + 1 } elseif match.mode == "Duel" or rng:NextNumber() < 0.5 then { 1, mate } else { 1 }, match)
				local goes = if rng:NextNumber() < 0.4 then rng:NextInteger(2, 12) else 99
				for step = 1, 40 do
					if s.session.stage ~= "Match" and s.session.stage ~= "Loading" then break end
					if not ends and rng:NextNumber() < 0.05 then W.fails = rng:NextInteger(1, 4); bad += 1 end
					if not ends and rng:NextNumber() < 0.05 then W.lies = rng:NextInteger(1, 3); bad += 1 end
					if s.phase() == "Fight" or s.phase() == "Overtime" then
						local by = if s.of(1) and s.session.seats[1].role == "In" and rng:NextNumber() < 0.8 then 1 elseif s.of(mate) then mate else nil
						if by and rng:NextNumber() < 0.5 then s.parry(by, rng:NextInteger(1, 3)) end
						if by and rng:NextNumber() < 0.4 then s.maim(by, rng:NextInteger(1, 2)) end
						if by and match.mode == "Endless" then for _, o in table.clone(s.there) do if o.stands and rng:NextNumber() < 0.7 then s.fell(by, o) end end
						elseif by and rng:NextNumber() < 0.5 then for _, p in s.people do if p.id ~= by and p.alive then s.fell(by, p); break end end end
					end
					if step == goes then s.leave(1); if rng:NextNumber() < 0.5 then W.run(0.5); s.join(1) end end
					if step >= 25 and match.mode == "Endless" then for _, p in table.clone(s.people) do s.ask(p.id, { kind = "leave" }) end end
					W.run(rng:NextNumber(0.5, 4))
				end
				for _, p in table.clone(s.people) do s.leave(p.id) end; W.run(if ends then 8 else rng:NextNumber(1, 8))
			end
			for _, s in S do s.session:close() end; W.fails, W.lies, W.twice, W.slow = 0, 0, false, 0.1; W.run(150)
			for key, a in W.data do
				local id = tonumber(string.match(key, "%d+$")); local b = (W.book[id] or {})[a.day.date] or {}
				for _, what in WHAT do expect.equal(a.day.did[what] or 0, b[what] or 0, `seed {seed}: {what} of {id}`) end
				local marks = if a.marks.First then Rewards.WELCOME else 0; for _, m in Rewards.MARKS do for d in Rewards.TIMES do if a.marks[`{d}:{m.wave}`] then marks += m.coins end end end
				expect.equal(Account.coins(a, "Arena"), W.owed(id) + (other[id] or 0) + marks, `seed {seed}: the coins of {id}, {W.owed(id)} of them for tasks`)
				if id == 1 then tasks += W.owed(1) end
			end
			days += W.date() - first
			for _, s in S do expect.equal(next(s.accounts.people), nil, `seed {seed}: something is left`) end
		end
		expect.truthy(days >= 6 and tasks >= 1000 and bad > 30, `{days} midnights, {tasks} coins for tasks, the store was bad {bad} times`)
		return `{days} midnights, {tasks} coins for tasks, the store was bad {bad} times`
	end)

	t.test("deeds: what is late by a day and from another server is lost, and never paid twice; the day of a server whose clock is behind does not come back", function()
		local date = dayWith("Parry eight blows"); local a = Account.new()
		local function did(from, id, day, n) return Account.apply(from, { kind = "did", id = id, currency = "Arena", date = day, add = { parries = n }, most = {}, tasks = Rewards.tasks(day), all = 50 }, 0) end
		local b = did(a, "b", date + 1, 1); local c, why, paid = did(b, "a", date, 8); expect.equal(why, nil); expect.equal(paid, 0); expect.equal(c.day.date, date + 1); expect.equal(c.day.did.parries, 1); expect.equal(Account.coins(c, "Arena"), 0)
		-- coins of a match are paid all the same, and count for the day that it is by now
		local d, _, coins = Account.apply(c, { kind = "earn", id = "m", currency = "Arena", coins = 20, daily = { source = "versus", most = 600, date = date } }, 0); expect.equal(coins, 20); expect.equal(d.day.date, date + 1); expect.equal(d.day.did.parries, 1); expect.equal(d.day.paid.versus, 20)
	end)
end
