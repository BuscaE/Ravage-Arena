--!nocheck
-- A stand-in for the data store under Accounts, with a clock of its own, for tests: slow, failing, or worse. Threads that wait do
-- so in its time and go on in `run`.

local Accounts = require(game:GetService("ServerStorage").VoxelLab.Shop.Accounts)

local SlowStore = {}

local function copy(v) if type(v) ~= "table" then return v end; local o = {}; for k, x in v do o[k] = copy(x) end; return o end
SlowStore.copy = copy

-- slow: seconds a call takes. fails: so many calls fail before they have done anything. lies: so many fail although they have
-- written. twice: a change is run once more, on what `between` leaves there. step: what a server does in every frame.
function SlowStore.world()
	local W = { clock = 0, data = {}, slow = 0.2, fails = 0, lies = 0, twice = false, calls = 0, writes = 0, threads = {}, servers = 0, warnings = {} }
	local function wait(seconds) table.insert(W.threads, { at = W.clock + seconds, co = coroutine.running() }); coroutine.yield() end
	local function call() W.calls += 1; wait(W.slow); if W.fails > 0 then W.fails -= 1; error("the store is not there", 0) end end
	local store = {
		read = function(key) call(); return copy(W.data[key]) end,
		update = function(key, change)
			call()
			local new = change(copy(W.data[key]))
			if W.twice then if W.between then W.between() end; new = change(copy(W.data[key])) end
			if new ~= nil then W.data[key] = copy(new); W.writes += 1 end
			if W.lies > 0 then W.lies -= 1; error("no answer in time", 0) end
		end,
	}
	function W.go(fn) local co = coroutine.create(fn); assert(coroutine.resume(co)) end
	function W.server(more)
		W.servers += 1
		local io = {
			store = store, server = `s{W.servers}`, now = function() return W.clock end, time = function() return 1728000000 + W.clock end,
			wait = wait, spawn = W.go, random = function() return 0.5 end, warn = function(text) table.insert(W.warnings, text) end,
		}
		for k, v in more or {} do io[k] = v end
		if io.store == "none" then io.store = nil end
		return Accounts.new(io)
	end
	function W.run(seconds)
		local ends = W.clock + seconds
		while W.clock < ends - 1e-6 do
			W.clock += 0.1
			local due = W.threads
			W.threads = {}
			for _, x in due do if x.at <= W.clock + 1e-6 then assert(coroutine.resume(x.co)) else table.insert(W.threads, x) end end
			if W.step then W.step() end
		end
	end
	-- Asks, runs until there is an answer, and gives it and how long it took.
	function W.ask(seconds, fn, ...)
		local args, out, from = { ... }, nil, W.clock
		W.go(function() out = { fn(table.unpack(args)) } end)
		while not out and W.clock < from + seconds do W.run(0.1) end
		assert(out, `no answer in {seconds} s`)
		return out[1], out[2], W.clock - from
	end
	return W
end

return SlowStore
