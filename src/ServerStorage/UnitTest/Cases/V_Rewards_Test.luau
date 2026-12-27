--!nocheck
-- What playing pays: only for what was done, once for each report, and not faster for two friends than for those who play.
return function(t)
	local expect = t.expect
	local Shop = game:GetService("ServerStorage").VoxelLab.Shop
	local Account, Rewards = require(Shop.Account), require(Shop.Rewards)
	local CounterModel = require(game:GetService("ReplicatedStorage").VoxelNet.CounterModel)

	-- Accounts that are known at once.
	local function world()
		local W = { accounts = {}, date = 20000, puts = 0 }
		function W.server(name)
			return Rewards.new({
				server = name, date = function() return W.date end, of = function(id) return W.accounts[id] end,
				put = function(id, change)
					W.puts += 1
					local a, why, paid = Account.apply(W.accounts[id] or Account.new(), change, W.date * 86400); W.accounts[id] = a
					return why, paid
				end,
			})
		end
		W.rewards = W.server("s1")
		function W.coins(id) return if W.accounts[id] then Account.coins(W.accounts[id], "Arena") else 0 end
		return W
	end
	local function share(id, more)
		local s = { id = id, felled = 0, monsters = 0, helped = 0, falls = 0, limbs = 0, parries = 0, rounds = 0, blows = 0, hits = 0, victims = {}, wounded = {}, present = 60, stood = 60, alive = true, left = false }
		for k, v in more or {} do s[k] = v end
		return s
	end
	local function wave(match, n, shares, more)
		local r = { match = match, kind = "Wave", mode = "Endless", difficulty = "Normal", format = "", wave = n, boss = false, counted = n, won = true, earned = true, seconds = 25, shares = shares }
		for k, v in more or {} do r[k] = v end
		return r
	end
	local function versus(match, mode, winner, shares, more)
		local r = { match = match, kind = "Match", mode = mode, difficulty = "", format = "", won = true, earned = true, why = "Goal", winner = winner, seconds = 60, shares = shares }
		for k, v in more or {} do r[k] = v end
		return r
	end
	local function lines(reward) local out = {}; for _, l in if reward then reward.lines else {} do table.insert(out, `{l.what} {l.coins}`) end; return table.concat(out, ", ") end

	t.test("rewards: a wave pays whoever felled or helped, and nothing to whoever stood still, watched or only fell", function()
		local W = world()
		local got = W.rewards:take(wave(1, 3, { share(1, { felled = 2 }), share(2, { helped = 1 }), share(3), share(4, { falls = 1, blows = 9 }), share(5, { parries = 3 }) }))
		expect.equal(lines(got[1]), "wave 11"); expect.equal(got[1].coins, 11); expect.equal(lines(got[2]), "wave 11")
		for id = 3, 5 do expect.equal(got[id], nil); expect.equal(W.coins(id), 0, `{id}`) end
		-- A hundred waves of standing still.
		for n = 4, 103 do W.rewards:take(wave(1, n, { share(1, { felled = 1 }), share(3) })) end
		expect.equal(W.coins(3), 0); expect.truthy(W.coins(1) > 2000)
	end)

	t.test("rewards: a wave out of which somebody was taken pays for those who fell, and is no wave cleared, no mark and no great opponent", function()
		local W = world(); W.date = 20002
		local function took(n, lost, total, shares, more) local r = wave(n, 10, shares, { earned = false, lost = lost, total = total, boss = true, counted = 10 }); for k, v in more or {} do r[k] = v end; return W.rewards:take(r) end
		local got = took(1, 1, 3, { share(1, { felled = 2 }) }); expect.equal(lines(got[1]), "wave 12", "18, two of three"); expect.equal(got[1].why, "lost")
		got = took(2, 1, 4, { share(1, { felled = 2 }), share(2, { helped = 1, felled = 1 }), share(3) }); expect.equal(lines(got[1]), "wave 13", "three of four"); expect.equal(lines(got[2]), "wave 13"); expect.equal(got[3], nil, "who did nothing")
		got = took(3, 5, 5, { share(1, { helped = 1 }) }); expect.equal(got[1].coins, 0, "nobody fell"); expect.equal(got[1].why, "lost")
		got = took(4, 5, 9, { share(4) }); expect.equal(got[4], nil, "who stands where nobody comes"); expect.equal(W.coins(4), 0)
		got = took(5, 1, 3, { share(5, { felled = 2 }) }, { won = false }); expect.equal(got[5], nil)
		expect.equal(next(W.accounts[1].marks), nil); expect.equal(W.accounts[1].day.did.waves, nil); expect.equal(W.accounts[1].day.did.great, nil); expect.equal(W.accounts[1].day.did.wave, nil); expect.equal(W.accounts[1].day.did.felled, 4)
		expect.equal(lines(W.rewards:take(wave(6, 10, { share(6, { felled = 1 }) }, { lost = 0, total = 4, boss = true }))[6]):find("wave 18, great 10, mark"), 1, "nobody lost: all of it")
	end)

	t.test("rewards: a wave that was lost, or that counts for nothing without saying why, pays nothing", function()
		local W = world()
		local got = W.rewards:take(wave(1, 5, { share(1, { felled = 2 }) }, { won = false })); expect.equal(got[1], nil)
		got = W.rewards:take(wave(2, 5, { share(1, { felled = 2 }) }, { earned = false, counted = 4 })); expect.equal(got[1].coins, 0); expect.equal(W.coins(1), 0)
		expect.equal(W.accounts[1].day.did.felled, 4, "but who was felled counts for the tasks"); expect.equal(W.accounts[1].day.did.waves, nil)
	end)

	t.test("rewards: the same report pays once: on this server, and by the ids also on one that has forgotten it", function()
		local W = world(); local r = wave(1, 5, { share(1, { felled = 2, limbs = 12, parries = 20 }) })
		local got = W.rewards:take(r); local coins = W.coins(1); expect.truthy(coins >= 63 and got[1].coins == coins)
		expect.equal(next(W.rewards:take(r)), nil); expect.equal(W.coins(1), coins)
		W.server("s1"):take(r); expect.equal(W.coins(1), coins, "the ids are the same")
		local m = versus(2, "Duel", 1, { share(1, { wounded = { [2] = true } }), share(2, { wounded = { [1] = true } }) })
		W.rewards:take(m); coins = W.coins(1); expect.equal(next(W.rewards:take(m)), nil, "and nobody is told anything again"); W.server("s1"):take(m); expect.equal(W.coins(1), coins)
		W.server("s2"):take(m); expect.truthy(W.coins(1) > coins, "a match of another server is another one")
	end)

	t.test("rewards: the numbers of a wave", function()
		local function both(...) return table.concat({ Rewards.wave(...) }, " ") end
		expect.equal(both(1, false, "Normal"), "9 0"); expect.equal(both(5, true, "Normal"), "13 10"); expect.equal(both(20, false, "Normal"), "28 0"); expect.equal(both(90, false, "Normal"), "28 0")
		expect.equal(both(1, false, "Easy"), "7 0"); expect.equal(both(10, true, "Hard"), "27 15"); expect.equal(both(30, true, "Hard"), "42 15")
	end)

	t.test("rewards: a mark is paid once for each difficulty, to who took part in the wave that reached it", function()
		local W = world(); W.date = 20002 -- a day on which none of this fulfils a task
		local function run(match, from, to, shares) for n = from, to do W.rewards:take(wave(match, n, shares)) end end
		run(1, 1, 5, { share(1, { helped = 1 }) }); expect.equal(W.coins(1), 9 + 10 + 11 + 12 + 13 + 50)
		-- somebody joins at wave 7: the mark for 5 is not theirs, that for 10 is
		run(1, 6, 10, { share(1, { helped = 1 }), share(2, { helped = 1 }), share(3) })
		expect.equal(W.accounts[2].marks["Normal:5"], nil); expect.equal(W.accounts[2].marks["Normal:10"], true); expect.equal(W.accounts[3], nil)
		run(2, 5, 5, { share(1, { helped = 1 }) }); expect.equal(lines(W.rewards:take(wave(3, 5, { share(1, { helped = 1 }) }))[1]):find("mark"), nil, "not again")
		expect.truthy(lines(W.rewards:take(wave(4, 5, { share(1, { helped = 1 }) }, { difficulty = "Hard" }))[1]):find("mark 50"), "another difficulty")
		-- a wave that was not earned does not raise `counted`; the next one that is brings it to 5
		W.rewards:take(wave(5, 5, { share(9, { helped = 1 }) }, { earned = false, counted = 4 })); W.rewards:take(wave(5, 6, { share(9, { helped = 1 }) }, { counted = 5 })); expect.equal(W.accounts[9].marks["Normal:5"], true)
		-- lost in wave 5: it counts as the best one, and is no mark
		W.rewards:take(wave(6, 5, { share(8, { felled = 1 }) }, { won = false })); expect.equal(next(W.accounts[8].marks), nil)
	end)

	t.test("rewards: a duel pays both, the winner more, if both have drawn blood; leaving pays nothing", function()
		local function duel(a, b, more) local W = world(); return W.rewards:take(versus(1, "Duel", 1, { share(1, a), share(2, b) }, more)), W end
		local hit = function(who, more) local s = { wounded = { [who] = true }, present = 120 }; for k, v in more or {} do s[k] = v end; return s end
		local got, W = duel(hit(2), hit(1)); expect.equal(lines(got[1]), "match 12, won 8"); expect.equal(lines(got[2]), "match 12")
		got, W = duel(hit(2), { present = 120 }); expect.equal(got[1].coins, 0); expect.equal(got[1].why, "blood"); expect.equal(got[2].why, "idle"); expect.equal(W.coins(1), 0)
		got = duel(hit(2), hit(1, { left = true }), { why = "Left" }); expect.equal(got[2].why, "left"); expect.equal(got[2].coins, 0); expect.equal(got[1].coins, 20, "whoever stays is not robbed by it")
		got, W = duel(hit(2, { limbs = 3 }), hit(1), { won = false, why = "Closed", winner = 0 }); expect.equal(next(got), nil, "the server went down"); expect.equal(W.accounts[1].day.did.limbs, 3)
		got = duel(hit(2, { present = 20 }), hit(1, { present = 20 })); expect.equal(got[1].coins, 5, "20 seconds"); expect.equal(got[2].coins, 3)
	end)

	t.test("rewards: free for all: kills, help and time with blood on the blade; the same victim counts three times", function()
		local W = world()
		local got = W.rewards:take(versus(1, "FreeForAll", 1, {
			share(1, { victims = { [2] = 2, [3] = 7 }, wounded = { [2] = true }, present = 300 }), share(2, { helped = 2, wounded = { [1] = true }, present = 300 }), share(3, { present = 300 }),
		}))
		expect.equal(lines(got[1]), "match 35, won 10"); expect.equal(lines(got[2]), "match 19"); expect.equal(got[3].why, "idle"); expect.equal(got[3].coins, 0)
		got = W.rewards:take(versus(2, "FreeForAll", 3, { share(1, { wounded = { [3] = true } }), share(2, { wounded = { [3] = true } }), share(3) })); expect.equal(got[3].coins, 0, "won by hiding")
	end)

	t.test("rewards: two friends who fell each other get no more a minute than others, a third from the fourth match on, and 600 a day", function()
		local W, first = world(), 0
		for match = 1, 400 do
			W.rewards:take(versus(match, "FreeForAll", match % 2 + 1, { share(1, { victims = { [2] = 10 }, wounded = { [2] = true } }), share(2, { victims = { [1] = 10 }, wounded = { [1] = true } }) }))
			if match == 3 then first = W.coins(1) end
		end
		expect.truthy(first <= 3 * 15, `{first} in three minutes`); expect.equal(W.coins(1), 600); expect.equal(W.coins(2), 600)
		local got = W.rewards:take(versus(401, "FreeForAll", 1, { share(1, { victims = { [2] = 1 }, wounded = { [2] = true } }), share(2) })); expect.equal(got[1].why, "day"); expect.equal(got[1].coins, 0)
		-- the next day, against others
		W.date += 1; got = W.rewards:take(versus(402, "FreeForAll", 1, { share(1, { victims = { [2] = 3 }, wounded = { [2] = true } }), share(2), share(3) })); expect.equal(got[1].coins, 15); expect.equal(got[1].why, nil)
		-- three in a row in full, the fourth a third, and in full again after another one
		W = world(); local function duel(match, other) return W.rewards:take(versus(match, "Duel", 1, { share(1, { wounded = { [other] = true }, present = 180 }), share(other, { wounded = { [1] = true }, present = 180 }) }))[1] end
		for i = 1, 3 do expect.equal(duel(i, 2).coins, 20) end
		expect.equal(duel(4, 2).coins, 6); expect.equal(duel(5, 2).why, "again"); expect.equal(duel(6, 3).coins, 20); expect.equal(duel(7, 2).coins, 20)
	end)

	t.test("rewards: three tasks a day, each paid once, 50 more for all of them, and the next day others", function()
		local W = world(); W.date = 0 -- parry 8, fell 12, clear wave 4
		local function did(n, more) return W.rewards:take(wave(1, n, { share(1, more) }, { counted = 0 })) end
		expect.equal(lines(did(1, { felled = 1, parries = 7 })[1]), "wave 9"); expect.equal(lines(did(2, { felled = 1, parries = 1 })[1]), "wave 10, tasks 50"); expect.equal(lines(did(3, { felled = 1, parries = 30 })[1]), "wave 11")
		expect.equal(lines(did(4, { felled = 9 })[1]), "wave 12, tasks 150", "the last two, and what all three pay"); expect.equal(lines(did(5, { felled = 40 })[1]), "wave 13")
		local shown = Rewards.progress(W.accounts[1], 0); expect.equal(#shown, 3); for _, one in shown do expect.equal(one.count, one.goal) end
		W.date = 1; shown = Rewards.progress(W.accounts[1], 1); for _, one in shown do expect.equal(one.count, 0) end
		-- a report from before midnight that is written after it
		local a = Account.apply(W.accounts[1], { kind = "earn", id = "x", currency = "Arena", coins = 1, daily = { source = "versus", most = 5, date = 1 } }, 86400)
		local b, why, paid = Account.apply(a, { kind = "did", id = "y", currency = "Arena", date = 0, add = { limbs = 99 }, most = {}, tasks = Rewards.tasks(0), all = 50 }, 86400); expect.equal(why, nil); expect.equal(paid, 0); expect.equal(b.day.date, 1); expect.equal(b.day.did.limbs, nil)
		local seen, n = {}, 0
		for date = 20000, 20059 do local titles = {}; for _, one in Rewards.tasks(date) do table.insert(titles, one.title) end; seen[table.concat(titles, ", ")] = true end
		for _ in seen do n += 1 end
		return `{n} different days`
	end)

	t.test("rewards: a gift the first time, and never again", function()
		local W = world(); expect.equal(W.rewards:welcome(1), nil, "not before the account is known"); W.accounts[1] = Account.new()
		expect.equal(W.rewards:welcome(1).coins, 150); expect.equal(W.rewards:welcome(1), nil); expect.equal(W.server("s2"):welcome(1), nil); expect.equal(W.coins(1), 150)
	end)

	t.test("rewards: every word that is sent has its sentence, and a minute pays what the plan says", function()
		for _, list in Rewards.TASKS do for _, one in list do expect.truthy(#one.title > 0 and one.goal > 0) end end
		for _, what in { "wave", "great", "mark", "match", "won", "tasks", "first" } do expect.truthy(CounterModel.FOR[what], what) end
		for _, why in { "day", "again", "blood", "left", "idle" } do expect.truthy(CounterModel.NOTHING[why], why) end
		-- An average hand (plan, part 5): the waves of a run, and its minutes with all that is around it.
		local function run(waves, difficulty) local sum = 0; for n = 1, waves do local a, b = Rewards.wave(n, n % 5 == 0, difficulty); sum += a + b end; return sum end
		local rates = { run(5, "Easy") / 5, run(3, "Normal") / 3, run(2, "Hard") / 2.5 }
		for _, rate in rates do expect.truthy(rate > 7 and rate < 14, `{rate} a minute`) end
		-- The most there can be: somebody who never falls, on Hard, for an hour.
		return string.format("a minute: Easy %.1f, Normal %.1f, Hard %.1f; an hour on Hard without a fall: %d at 60 s a wave, %d at 40 s, %d at 25 s", rates[1], rates[2], rates[3], run(60, "Hard"), run(90, "Hard"), run(144, "Hard"))
	end)
end
