-- Records against a store that is slow, fails, loses its mind or is not there at all; and what the session hands them.
return function(t)
	local expect = t.expect
	local Records = require(game:GetService("ServerStorage").VoxelLab.Modes.Records)

	-- fails: how many calls in a row fail. lies: so many say that they have failed after they have written. slow: seconds a call takes.
	local function world(without, doubtful)
		local W = { clock = 0, data = {}, fails = 0, lies = 0, slow = 0.2, writes = {}, reads = 0, warnings = {}, threads = {} }
		local function wait(seconds) table.insert(W.threads, { at = W.clock + seconds, co = coroutine.running() }); coroutine.yield() end
		local function call() wait(W.slow); if W.fails > 0 then W.fails -= 1; error("the store is not there", 0) end end
		W.records = Records.new({
			doubtful = doubtful, server = "s1",
			store = if without then nil else {
				read = function(key) W.calls = (W.calls or 0) + 1; call(); W.reads += 1; return W.data[key] end,
				update = function(key, change) W.calls = (W.calls or 0) + 1; call(); W.data[key] = change(W.data[key]); table.insert(W.writes, W.clock); if W.lies > 0 then W.lies -= 1; error("no answer in time", 0) end end,
			},
			now = function() return W.clock end, wait = wait, warn = function(text) table.insert(W.warnings, text) end,
			spawn = function(fn) local co = coroutine.create(fn); assert(coroutine.resume(co)) end,
		})
		function W.run(seconds)
			local ends = W.clock + seconds
			while W.clock < ends do
				W.clock += 0.1
				local due = W.threads
				W.threads = {}
				for _, x in due do if x.at <= W.clock then assert(coroutine.resume(x.co)) else table.insert(W.threads, x) end end
			end
		end
		return W
	end
	local function run(wave, difficulty) return { mode = "Endless", difficulty = difficulty or "Normal", wave = wave, kills = wave * 2, monsters = 1, won = false } end

	t.test("records: the best wave of every difficulty, and what adds up; read again on the next server", function()
		local W = world(); W.records:load(7); W.run(1)
		local best, record = W.records:note(7, run(4)); expect.equal(best, 4); expect.equal(record, true)
		best, record = W.records:note(7, run(3)); expect.equal(best, 4); expect.equal(record, false)
		best, record = W.records:note(7, run(4)); expect.equal(record, false, "as far as before is no new best")
		best, record = W.records:note(7, run(2, "Hard")); expect.equal(best, 2); expect.equal(record, true)
		W.records:note(7, { mode = "Duel", difficulty = "", wave = 0, kills = 2, monsters = 0, won = true }); W.records:note(7, { mode = "Duel", difficulty = "", wave = 0, kills = 0, monsters = 0, won = false })
		W.run(20)
		local kept = W.data.User_7
		expect.equal(kept.best.Normal, 4); expect.equal(kept.best.Hard, 2); expect.equal(kept.kills, 26); expect.equal(kept.monsters, 4); expect.equal(kept.runs, 4); expect.equal(kept.matches.Duel, 2); expect.equal(kept.wins.Duel, 1)
		expect.truthy(#W.writes <= 2, `{#W.writes} writes for six deeds`)
		local other = world(); other.data = W.data; other.records:load(7); other.run(1); best, record = other.records:note(7, run(3)); expect.equal(best, 4); expect.equal(record, false)
	end)

	t.test("records: nobody waits for a slow store, and what is done before it has answered is not lost", function()
		local W = world(); W.slow = 10; W.data.User_7 = { version = 1, best = { Normal = 9 }, kills = 100, monsters = 0, runs = 3, matches = {}, wins = {} }
		W.records:load(7); local best = W.records:note(7, run(4)); expect.equal(best, 4, "as far as is known by now"); W.run(40)
		expect.equal(W.records:of(7).best.Normal, 9); expect.equal(W.data.User_7.best.Normal, 9); expect.equal(W.data.User_7.kills, 108); expect.equal(W.data.User_7.runs, 4)
	end)

	t.test("records: another server has written meanwhile: both count", function()
		local W = world(); W.records:load(7); W.run(1); W.data.User_7 = { version = 1, best = { Normal = 12 }, kills = 50, monsters = 5, runs = 6, matches = {}, wins = {} }
		W.records:note(7, run(4)); W.run(5); expect.equal(W.data.User_7.best.Normal, 12); expect.equal(W.data.User_7.kills, 58); expect.equal(W.records:of(7).best.Normal, 12)
	end)

	t.test("records: a store that fails for a while, for good, or is not there: the game knows them all the same", function()
		local W = world(); W.fails = 3; W.records:note(7, run(4)); W.run(60); expect.equal(W.data.User_7.best.Normal, 4); expect.equal(#W.warnings, 0)
		W = world(); W.fails = math.huge; W.records:load(7); W.records:note(7, run(4)); W.run(300); expect.equal(#W.warnings, 1, "said once")
		expect.equal(W.records:of(7).best.Normal, 4); W.fails = 0; W.records:note(7, run(6)); W.run(60); expect.equal(W.data.User_7.best.Normal, 6); expect.equal(W.data.User_7.runs, 2, "the one before went along")
		W = world(true); W.records:load(7); expect.equal(W.records:note(7, run(4)), 4); expect.equal(select(2, W.records:note(7, run(5))), true); expect.equal(W.records:finish(5), true)
	end)

	t.test("records: in Studio one call finds out whether anything is saved here; if not, no other is made", function()
		local W = world(false, true); W.fails = math.huge; for id = 1, 3 do W.records:load(id) end; W.records:note(1, run(4)); W.run(30)
		expect.equal(W.calls, 1); expect.equal(#W.warnings, 1); expect.equal(W.records:of(1).best.Normal, 4)
		W.records:note(2, run(6)); W.records:load(4); W.run(30); expect.equal(W.calls, 1); expect.equal(#W.warnings, 1); expect.equal(W.records:finish(5), true)
		W = world(false, true); for id = 1, 3 do W.records:load(id) end; W.records:note(1, run(4)); W.run(30); expect.equal(W.calls, 4); expect.equal(W.data.User_1.best.Normal, 4)
		W.fails = 2; W.records:note(2, run(5)); W.run(60); expect.equal(W.data.User_2.best.Normal, 5, "once it has worked, a failure is only a failure")
	end)

	t.test("records: a write that came through although it failed counts once: tried again, read in between, and when the server closes", function()
		local W = world(); W.records:load(7); W.run(1); W.lies = 2; W.records:note(7, run(4)); W.records:note(7, run(5)); W.run(3)
		expect.equal(W.data.User_7.kills, 18, "it stands there, and the server does not know"); W.records:load(7); W.run(1); expect.equal(W.records:of(7).kills, 18, "read again: as many as there were")
		W.run(40); expect.equal(W.data.User_7.kills, 18); expect.equal(W.data.User_7.runs, 2); expect.equal(W.records:of(7).kills, 18)
		-- More than one write can take, all the tries used up, and then the next deed.
		W = world(); W.lies = Records.TRIES; for _ = 1, 100 do W.records:note(7, run(1)) end; W.run(120); expect.equal(W.data.User_7.runs, 30)
		W.records:note(7, run(1)); W.run(60); expect.equal(W.data.User_7.runs, 101); expect.equal(W.data.User_7.kills, 202); expect.equal(#W.data.User_7.done, Records.DONE)
		W = world(); W.lies = 3; W.records:note(7, run(4)); local done; local co = coroutine.create(function() done = W.records:finish(25) end); coroutine.resume(co); W.run(20)
		expect.equal(done, true); expect.equal(W.data.User_7.runs, 1)
	end)

	t.test("records: whatever stands in the store, it is read as something", function()
		local many = { 5, {}, false }; for i = 1, 200 do table.insert(many, `x{i}`) end
		local ids = Records.read({ done = many }).done; expect.equal(#ids, Records.DONE); expect.equal(ids[#ids], "x200"); expect.equal(#Records.read({ done = "x" }).done, 0)
		for _, odd in { 5, "x", {}, { best = 3 }, { best = { Normal = "a", Hard = -2, Easy = 0 / 0, [3] = 4 }, kills = {}, runs = 2.7 }, false } do
			local kept = Records.read(odd); expect.equal(next(kept.best), nil); expect.equal(kept.kills, 0)
			expect.equal(Records.add(kept, run(3)).best.Normal, 3)
		end
	end)

	t.test("records: the server closes: all is written before it is gone, or the time is up", function()
		local W = world()
		for id = 1, 8 do W.records:note(id, run(id)); W.records:note(id, run(id + 1)) end
		local done; local co = coroutine.create(function() done = W.records:finish(25) end); coroutine.resume(co); W.run(5); expect.equal(done, true)
		for id = 1, 8 do expect.equal(W.data[`User_{id}`].best.Normal, id + 1); expect.equal(W.data[`User_{id}`].runs, 2) end
		W = world(); W.fails = math.huge; W.records:note(1, run(1)); co = coroutine.create(function() done = W.records:finish(10) end); coroutine.resume(co); W.run(9); done = nil; W.run(3); expect.equal(done, false)
	end)

	t.test("records: the real store is told whose data it is, and that of a player of a test is nobody's", function()
		if not t.here then return "only with a stand-in: the real store is not touched" end
		local service, kept = game:GetService("DataStoreService"), {}
		local get = service.GetDataStore
		service.GetDataStore = function()
			return { UpdateAsync = function(_, key, change) local new, users = change(nil); kept[key] = { new, table.concat(users or {}, " ") } end }
		end
		local ok, store = pcall(function() return Records.open().io.store end)
		service.GetDataStore = get
		expect.truthy(ok and store)
		for _, id in { 1, -1, 12, -12 } do
			store.update(`User_{id}`, function() return id end)
			expect.equal(kept[`User_{id}`][1], id); expect.equal(kept[`User_{id}`][2], if id > 0 then `{id}` else "", `whose User_{id} is`)
		end
	end)
end
