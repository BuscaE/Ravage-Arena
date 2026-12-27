--!strict
-- The accounts of those who are here, and the only way to the data store that keeps them ("User_<UserId>", so that Roblox finds
-- and deletes one when a user asks for that).
--
-- Every player has a queue of changes. They are written in their order, several at once, and applied to what stands in the
-- store within the call that writes it (Account.apply in UpdateAsync). Nobody holds an account for themselves: two servers may
-- write the same one, and both count. A write that failed is tried again with the same ids, so it does not matter whether
-- it had been written after all.
--
-- What is earned or worn shows at once and is written when it suits (`put`). What is bought or paid for shows when it is
-- written and not before; whoever asks waits for the answer (`buy`, `receipt`).
--
-- Where nothing can be saved (Studio without access, an unpublished place) an account lasts as long as the server, and no
-- receipt is taken. That is found out with one call, because the engine writes a warning for every one that fails.

local Catalogue = require(game:GetService("ReplicatedStorage").VoxelNet.Catalogue)
local Account = require(script.Parent.Account)

type Item = Catalogue.Item
type Change = Account.Change
-- What a data store does (DataStore); update as UpdateAsync: where `change` gives nil nothing is written. Both may fail with an
-- error, take their time, and fail although they have written.
export type Store = { read: (key: string) -> any, update: (key: string, change: (any) -> any) -> () }
export type Io = {
	store: Store?, -- nil: nothing can be saved
	now: () -> number, wait: (seconds: number) -> (), spawn: (() -> ()) -> (),
	time: () -> number, -- seconds since 1970
	random: () -> number, -- 0 to 1
	warn: (text: string) -> (),
	server: string, -- no other server has this name
	doubtful: boolean?, -- perhaps nothing can be saved here at all: if the first call fails, no other is made
}
-- open: all is well. loading: not read yet. silent: the store does not answer; coins are kept and nothing is sold. closed: the
-- account is of a later version of the game, or is none; it is left alone. unsaved: lasts as long as the server.
export type State = "open" | "loading" | "silent" | "closed" | "unsaved"
type Entry = {
	change: Change, at: number,
	hidden: boolean, -- shows only when it is written, and somebody waits for it
	flying: boolean, tried: boolean, -- in a call right now; has been in one
	answered: boolean, why: string?, paid: number?,
}
type Person = {
	base: Account.Account?, -- as it stood in the store
	known: Account.Account?, -- with what is on its way there; what the screen shows
	queue: { Entry },
	stale: boolean, -- must be read: never was, or nobody knows whether a write has come through
	closed: string?,
	failures: number, -- calls in a row
	working: boolean, here: boolean,
}
type Fields = {
	io: Io, people: { [number]: Person }, count: number, told: boolean, closing: boolean,
	asking: boolean, sure: boolean, shut: boolean, -- where it is doubtful: somebody finds out; it works; it does not
	changed: ((id: number) -> ())?, -- the account or its state has changed
}

local Accounts = {}
Accounts.__index = Accounts
export type Accounts = typeof(setmetatable({} :: Fields, Accounts))

Accounts.STORE, Accounts.TRIAL = "Accounts", "AccountsStudio" -- what is bought in Studio does not count
Accounts.GATHER = 6 -- seconds that a change may wait for others
Accounts.PAUSES = { 2, 4, 8, 16, 30 } -- seconds after so many failures in a row, a quarter more or less
Accounts.PATIENCE = 8 -- seconds after which a purchase is not tried again
Accounts.LONGEST = 60 -- seconds after which nobody waits any longer for a call that has not come back
local HURRY = 2 -- the longest pause while the server closes
-- So many changes in one write. All their ids must still be known when it is repeated.
local BATCH = Account.DONE // 2
local TICK = 0.1

function Accounts.new(io: Io): Accounts
	return setmetatable({
		io = io, people = {}, count = 0, told = false, closing = false, asking = false, sure = not io.doubtful, shut = false, changed = nil,
	} :: Fields, Accounts)
end

function Accounts.key(id: number): string
	return `User_{id}`
end

function Accounts.saves(self: Accounts): boolean
	return self.io.store ~= nil and not self.shut
end

local function person(self: Accounts, id: number): Person
	local p = self.people[id]
	if p then
		return p
	end
	local new: Person = { base = nil, known = nil, queue = {}, stale = false, closed = nil, failures = 0, working = false, here = false }
	self.people[id] = new
	return new
end

local function tell(self: Accounts, id: number)
	local changed = self.changed
	if changed then
		changed(id)
	end
end

local function answer(entry: Entry, why: string?, paid: number?)
	entry.answered, entry.why, entry.paid = true, why, paid
end

-- What the screen shows: what stands in the store, and what is on its way there.
local function show(self: Accounts, p: Person)
	local known = p.base
	for _, entry in p.queue do
		if known and not entry.hidden then
			known = (Account.apply(known, entry.change, self.io.time()))
		end
	end
	p.known = known
end

-- Nothing can be saved: what is asked for happens here and now. A receipt does not, because Roblox must hear that it has not.
local function settle(self: Accounts, p: Person)
	local queue = p.queue
	p.queue, p.stale = {}, false
	local account = p.base or Account.new()
	for _, entry in queue do
		local why, paid = "unsaved" :: string?, 0 :: number?
		if entry.change.kind ~= "receipt" then
			account, why, paid = Account.apply(account, entry.change, self.io.time())
		end
		answer(entry, why, paid)
	end
	p.base = account
	show(self, p)
end

-- Calls the store once. False: it failed, and perhaps it has been written all the same.
local function call(self: Accounts, what: () -> ()): boolean
	while self.asking do
		self.io.wait(TICK)
	end
	if self.shut then
		return false
	end
	local asks = not self.sure
	self.asking = asks
	local ok, reason = pcall(what)
	if asks then
		self.asking, self.sure, self.shut = false, ok, not ok
	end
	if self.shut then
		self.io.warn(`nothing is saved here: {reason}`)
	elseif not ok and not self.told then -- once is enough
		self.told = true
		self.io.warn(`the store does not answer: {reason}`)
	end
	return ok
end

local function read(self: Accounts, id: number, p: Person): boolean
	local store = self.io.store :: Store
	local value: any
	if not call(self, function()
		value = store.read(Accounts.key(id))
	end) then
		return false
	end
	p.base, p.closed = Account.read(value)
	p.stale = false
	return true
end

local function write(self: Accounts, id: number, p: Person): boolean
	local store = self.io.store :: Store
	local batch = table.move(p.queue, 1, math.min(#p.queue, BATCH), 1, {})
	for _, entry in batch do
		entry.flying, entry.tried = true, true
	end
	local base: Account.Account?, closed: string? = nil, nil
	local why: { [Entry]: string? } = {}
	local ok = call(self, function()
		-- The engine may run this again, on what stands there by then, when another server has come between.
		store.update(Accounts.key(id), function(old: any): any
			local account, unread = Account.read(old)
			base, closed = account, unread
			if not account then
				return nil
			end
			local changed = false
			for _, entry in batch do
				if Account.knows(account, entry.change) then
					why[entry] = nil -- and entry.paid is what the call before this one has paid
				else
					local after, refused, paid = Account.apply(account, entry.change, self.io.time())
					changed = changed or refused == nil
					account, why[entry], entry.paid = after, refused, paid
				end
			end
			base = account
			return if changed then account else nil
		end)
	end)
	for _, entry in batch do
		entry.flying = false
	end
	if not ok then
		return false
	end
	table.move(p.queue, #batch + 1, #p.queue + #batch, 1)
	p.base, p.closed, p.stale = base, closed, false
	for _, entry in batch do
		answer(entry, if closed then "closed" else why[entry], if closed then 0 else entry.paid)
	end
	return true
end

-- When the queue must be written: at once if somebody waits or it is the last chance.
local function due(self: Accounts, p: Person): number
	local first = p.queue[1]
	if not first then
		return math.huge
	elseif self.closing or not p.here then
		return -math.huge
	end
	for _, entry in p.queue do
		if entry.hidden then
			return -math.huge
		end
	end
	return first.at + Accounts.GATHER
end

-- Reads and writes for this player until there is nothing left to do. Only one runs at a time.
local function work(self: Accounts, id: number, p: Person)
	if p.working then
		return
	end
	p.working = true
	self.io.spawn(function()
		while self:saves() and (#p.queue > 0 or (p.stale and p.here)) do
			local ready = due(self, p) <= self.io.now()
			if not ready and not p.stale then
				self.io.wait(TICK)
				continue
			end
			local ok = if ready then write(self, id, p) else read(self, id, p)
			if ok then
				p.failures = 0
				show(self, p)
				if p.closed then
					self.io.warn(`an account is left alone: {p.closed}`)
				end
				tell(self, id)
			elseif self:saves() then
				p.failures += 1
				if p.failures == 1 then
					tell(self, id)
				end
				local failed = self.io.now()
				local pause = Accounts.PAUSES[math.min(p.failures, #Accounts.PAUSES)] * (0.75 + 0.5 * self.io.random())
				while self.io.now() < failed + (if self.closing then math.min(pause, HURRY) else pause) do
					self.io.wait(TICK)
				end
			end
		end
		p.working = false
		if not self:saves() then
			settle(self, p)
			tell(self, id)
		elseif not p.here and self.people[id] == p then
			self.people[id] = nil
		end
	end)
end

-- A player has come. Returns at once.
function Accounts.load(self: Accounts, id: number)
	local p = person(self, id)
	p.here, p.stale = true, true -- another server may have written since we have last seen it
	work(self, id, p)
end

-- A player has gone: what is still to be written is written now.
function Accounts.leave(self: Accounts, id: number)
	local p = self.people[id]
	if p then
		p.here = false
		work(self, id, p)
	end
end

function Accounts.state(self: Accounts, id: number): State
	local p = self.people[id]
	if not self:saves() then
		return "unsaved"
	elseif not p then
		return "loading"
	elseif p.closed then
		return "closed"
	elseif p.failures > 0 then
		return "silent"
	end
	return if p.base and not p.stale then "open" else "loading"
end

-- What the player has, as far as is known; nil before the store has answered. Not to be changed.
function Accounts.of(self: Accounts, id: number): Account.Account?
	local p = self.people[id]
	return if p then p.known else nil
end

-- An id for a change: no other has it, on no server.
function Accounts.name(self: Accounts): string
	self.count += 1
	return `{self.io.server}:{self.count}`
end

local function enter(self: Accounts, id: number, change: Change, hidden: boolean): (Entry, Person)
	-- A change that is a mistake fails for whoever makes it, and not over and over in the queue.
	Account.apply(Account.new(), change, self.io.time())
	local p = person(self, id)
	local entry: Entry = { change = change, at = self.io.now(), hidden = hidden, flying = false, tried = false, answered = false, why = nil, paid = nil }
	table.insert(p.queue, entry)
	work(self, id, p)
	return entry, p
end

-- What this change puts something on; nil: nothing. The next one for the same place makes it pointless.
local function place(change: Change): string?
	if change.kind == "wear" then
		return change.item.weapon or change.item.kind
	elseif change.kind == "bare" then
		return change.what
	end
	return if change.kind == "carry" or change.kind == "wheel" then change.kind else nil
end

-- Something earned or worn. Why it cannot be, if what is known here says so, and the coins that it pays; nil: not known yet.
-- Returns at once.
function Accounts.put(self: Accounts, id: number, change: Change): (string?, number?)
	assert(change.kind ~= "buy" and change.kind ~= "receipt", "somebody must wait for these")
	local state, known = self:state(id), self:of(id)
	-- What was done counts also for who has just left, or whose account has not been read yet.
	if state == "closed" or (not known and change.kind ~= "earn" and change.kind ~= "did") then
		return state, nil
	end
	local paid: number? = nil
	if known then
		if change.kind == "earn" and change.once and known.marks[change.once] then
			return nil, 0 -- paid long ago, and that is for ever: nothing to write
		end
		local after, why, coins = Account.apply(known, change, self.io.time())
		if why then
			return why, nil
		end
		paid = coins
		person(self, id).known = after
	end
	local on = place(change)
	local queue = person(self, id).queue
	for i = if on then #queue else 0, 1, -1 do
		if not queue[i].flying and place(queue[i].change) == on then
			table.remove(queue, i) -- or somebody who cannot decide fills the queue of a store that is silent
		end
	end
	enter(self, id, change, false)
	tell(self, id)
	return nil, paid
end

-- The player buys this. Waits for the store. nil: it is theirs, and paid for. Else why not: one of Account.apply, or the state.
-- Of "silent" nothing has been taken as far as is known. Should it have come through after all, both the price and the item
-- have, and it shows with the next answer of the store.
function Accounts.buy(self: Accounts, id: number, item: Item): string?
	local state = self:state(id)
	if state ~= "open" and state ~= "unsaved" then
		return state
	end
	local entry, p = enter(self, id, { kind = "buy", id = self:name(), item = item }, true)
	while not entry.answered do
		if not entry.flying and self.io.now() >= entry.at + Accounts.PATIENCE then
			table.remove(p.queue, table.find(p.queue, entry) :: number)
			p.stale = p.stale or entry.tried
			work(self, id, p)
			return "silent"
		elseif self.io.now() >= entry.at + Accounts.LONGEST then
			p.failures = math.max(p.failures, 1) -- "silent" until the call comes back, if it ever does
			tell(self, id)
			return "silent"
		end
		self.io.wait(TICK)
	end
	return entry.why
end

-- Coins that were paid for with Robux. purchase: Roblox's id of it. Waits at most so many seconds. True: the coins and the
-- receipt stand in the store, written together, now or by an earlier call. False, and why: "late": not yet; it stays in the
-- queue as long as the server runs. "closed", "unsaved": they will not, on this server.
function Accounts.receipt(self: Accounts, id: number, purchase: string, pack: Catalogue.Pack, seconds: number): (boolean, string?)
	local entry = enter(self, id, { kind = "receipt", id = purchase, pack = pack.id, currency = pack.currency, coins = pack.coins }, true)
	local ends = self.io.now() + seconds
	while not entry.answered do
		if self.io.now() >= ends then
			return false, "late"
		end
		self.io.wait(TICK)
	end
	return entry.why == nil, entry.why
end

-- The server closes: waits until all is written, but not longer than so many seconds. True: it is.
function Accounts.finish(self: Accounts, seconds: number): boolean
	local ends = self.io.now() + seconds
	self.closing = true
	while self:saves() do
		local left = 0
		for _, p in self.people do
			left += #p.queue
		end
		if left == 0 then
			break
		elseif self.io.now() >= ends then
			self.io.warn(`{left} changes to accounts are lost`)
			return false
		end
		self.io.wait(TICK)
	end
	return true
end

-- The real one. Asking for the store is an error already in a place that has never been published.
function Accounts.open(): Accounts
	local studio = game:GetService("RunService"):IsStudio()
	local store: Store? = nil
	local ok, found = pcall(function(): any
		return game:GetService("DataStoreService"):GetDataStore(if studio then Accounts.TRIAL else Accounts.STORE)
	end)
	if ok and found then
		-- What this server has seen a moment ago is not good enough after a write of which nobody knows whether it came through.
		local fresh = Instance.new("DataStoreGetOptions")
		fresh.UseCache = false
		store = {
			read = function(key: string): any
				return (found:GetAsync(key, fresh))
			end,
			update = function(key: string, change: (any) -> any)
				-- Studio's players in a test with several have numbers below zero, and those are nobody's.
				local id = tonumber(string.match(key, "%-?%d+$")) :: number
				found:UpdateAsync(key, function(old: any): (any, { number }?)
					local new = change(old)
					if new == nil then
						return nil
					end
					return new, if id > 0 then { id } else nil
				end)
			end,
		}
	else
		warn("[Accounts] nothing is saved here:", found)
	end
	local random = Random.new()
	return Accounts.new({
		store = store, now = os.clock, time = os.time :: any, spawn = task.spawn :: any, doubtful = studio,
		server = string.sub(game:GetService("HttpService"):GenerateGUID(false), 1, 8),
		random = function(): number
			return random:NextNumber()
		end,
		wait = function(seconds: number)
			task.wait(seconds)
		end,
		warn = function(text: string)
			warn("[Accounts]", text)
		end,
	})
end

return Accounts
