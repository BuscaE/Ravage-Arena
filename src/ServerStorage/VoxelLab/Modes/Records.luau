--!strict
-- What stays of a match: the best wave at every difficulty, and how many a player has felled and won. There is no currency and
-- nothing that makes anybody stronger. Kept in one data store under "User_<UserId>", so that Roblox finds and deletes it when a
-- user asks for that.
--
-- The game never waits for it. What has been done is known here at once and written when the store lets it; it is added to
-- whatever stands there (UpdateAsync), so it does not matter whether that had been read before, or what another server wrote.
-- A write that fails may have come through all the same, so each deed has an id and counts once, however often it is written.
-- Where nothing can be saved (Studio without access, an unpublished place) it lasts as long as the server; that is found out
-- with one call, because the engine writes a warning for every one that fails.

export type Kept = {
	version: number,
	best: { [string]: number }, -- wave reached, by difficulty
	kills: number, monsters: number, runs: number, -- of endless runs
	matches: { [string]: number }, wins: { [string]: number }, -- by mode, of those against players
	done: { string }, -- ids of the last deeds, oldest first
}
-- What a data store does (DataStore); update as UpdateAsync. Both may fail with an error and take their time.
export type Store = { read: (key: string) -> any, update: (key: string, change: (any) -> any) -> () }
export type Io = {
	store: Store?, -- nil: nothing can be saved
	now: () -> number, wait: (seconds: number) -> (), spawn: (() -> ()) -> (),
	warn: (text: string) -> (),
	server: string?, -- no other server has this name
	doubtful: boolean?, -- perhaps nothing can be saved here at all: if the first call fails, no other is made
}
-- What one player has done.
export type Deed = { mode: string, difficulty: string, wave: number, kills: number, monsters: number, won: boolean }
type Entry = { id: string, deed: Deed }
type Person = {
	known: Kept, -- what was read, with everything since
	undone: { Entry }, -- not written yet
	writing: boolean, wrote: number, reading: boolean,
}
type Fields = { io: Io, people: { [number]: Person }, noted: number, told: boolean, closing: boolean,
	asking: boolean, sure: boolean, shut: boolean, -- where it is doubtful: somebody finds out; it works; it does not
}

local Records = {}
Records.__index = Records
export type Records = typeof(setmetatable({} :: Fields, Records))

Records.STORE, Records.VERSION = "Records", 1
Records.TRIAL = "RecordsStudio" -- what is played in Studio does not count
Records.TRIES = 5
Records.PAUSE = 6 -- seconds between two writes for the same player
Records.DONE = 60 -- so many ids are remembered
local BATCH = Records.DONE // 2 -- deeds in one write; when it is repeated all their ids must still be known
local AGAIN = 2 -- seconds until the next try, and twice as long each time

function Records.new(io: Io): Records
	return setmetatable({ io = io, people = {}, noted = 0, told = false, closing = false, asking = false, sure = not io.doubtful, shut = false } :: Fields, Records)
end

function Records.key(id: number): string
	return `User_{id}`
end

local function count(value: any): number
	return if type(value) == "number" and value == value and value > 0 then math.floor(value) else 0
end

local function counts(value: any): { [string]: number }
	local out: { [string]: number } = {}
	for name, n in if type(value) == "table" then value else {} do
		if type(name) == "string" and count(n) > 0 then
			out[name] = count(n)
		end
	end
	return out
end

local function ids(value: any): { string }
	local out: { string } = {}
	for _, id in if type(value) == "table" then value else {} do
		if type(id) == "string" then
			table.insert(out, id)
		end
	end
	return table.move(out, math.max(1, #out - Records.DONE + 1), #out, 1, {})
end

-- Whatever stands in the store, in the form of today.
function Records.read(value: any): Kept
	local v = if type(value) == "table" then value else {}
	return {
		version = Records.VERSION, best = counts(v.best), kills = count(v.kills), monsters = count(v.monsters), runs = count(v.runs),
		matches = counts(v.matches), wins = counts(v.wins), done = ids(v.done),
	}
end

function Records.add(kept: Kept, deed: Deed, id: string?): Kept
	local out = Records.read(kept)
	if id then
		if table.find(out.done, id) then
			return out
		end
		table.insert(out.done, id)
		if #out.done > Records.DONE then
			table.remove(out.done, 1)
		end
	end
	if deed.mode == "Endless" then
		out.best[deed.difficulty] = math.max(out.best[deed.difficulty] or 0, deed.wave)
		out.kills += deed.kills
		out.monsters += deed.monsters
		out.runs += 1
	else
		out.matches[deed.mode] = (out.matches[deed.mode] or 0) + 1
		if deed.won then
			out.wins[deed.mode] = (out.wins[deed.mode] or 0) + 1
		end
	end
	return out
end

local function person(self: Records, id: number): Person
	local p = self.people[id]
	if not p then
		p = { known = Records.read(nil), undone = {}, writing = false, wrote = -math.huge, reading = false }
		self.people[id] = p
	end
	return p
end

local function addAll(kept: Kept, entries: { Entry }): Kept
	for _, entry in entries do
		kept = Records.add(kept, entry.deed, entry.id)
	end
	return kept
end

-- Tries until it works. False: it did not, as far as is known.
local function try(self: Records, what: () -> ()): boolean
	while self.asking do
		self.io.wait(0.1)
	end
	if self.shut then
		return false
	end
	if not self.sure then
		self.asking = true
		local ok, reason = pcall(what)
		self.asking, self.sure, self.shut = false, ok, not ok
		if not ok then
			self.io.warn(`nothing is saved here: {reason}`)
		end
		return ok
	end
	local pause, why = AGAIN, nil :: any
	for _ = 1, Records.TRIES do
		local ok
		ok, why = pcall(what)
		if ok then
			return true
		end
		self.io.wait(pause)
		pause *= 2
	end
	if not self.told then -- once is enough
		self.told = true
		self.io.warn(`records are not saved: {why}`)
	end
	return false
end

-- A player has come: what is known of them. Returns at once.
function Records.load(self: Records, id: number)
	local store, p = self.io.store, person(self, id)
	if not store or self.shut or p.reading then
		return
	end
	p.reading = true
	self.io.spawn(function()
		local value: any
		if try(self, function()
			value = store.read(Records.key(id))
		end) then
			p.known = addAll(Records.read(value), p.undone) -- since it was asked for
		end
		p.reading = false
	end)
end

local function write(self: Records, id: number, p: Person)
	local store = self.io.store
	if not store or self.shut or p.writing or #p.undone == 0 then
		return
	end
	p.writing = true
	self.io.spawn(function()
		while #p.undone > 0 do
			self.io.wait(if self.closing then 0 else math.max(0, p.wrote + Records.PAUSE - self.io.now()))
			local entries, after = table.move(p.undone, 1, math.min(#p.undone, BATCH), 1, {}), nil :: Kept?
			local done = try(self, function()
				store.update(Records.key(id), function(old: any): any
					local new = addAll(Records.read(old), entries)
					after = new
					return new
				end)
			end)
			p.wrote = self.io.now()
			if not done then
				break -- they go along with the next one
			end
			p.undone = table.move(p.undone, #entries + 1, #p.undone, 1, {})
			p.known = addAll(after or p.known, p.undone)
		end
		p.writing = false
	end)
end

-- Somebody has done this. Returns their best wave at this difficulty, and whether this is it.
function Records.note(self: Records, id: number, deed: Deed): (number, boolean)
	local p = person(self, id)
	local before = p.known.best[deed.difficulty] or 0
	self.noted += 1
	local entry: Entry = { id = `{self.io.server or "?"}:{self.noted}`, deed = deed }
	p.known = Records.add(p.known, deed, entry.id)
	table.insert(p.undone, entry)
	write(self, id, p)
	local best = p.known.best[deed.difficulty] or 0
	return best, deed.mode == "Endless" and best > before
end

function Records.of(self: Records, id: number): Kept
	return person(self, id).known
end

-- The server closes: waits until all is written, but not longer than so many seconds. True: it is.
function Records.finish(self: Records, seconds: number): boolean
	local ends = self.io.now() + seconds
	self.closing = true
	while true do
		local open = false
		for id, p in self.people do
			write(self, id, p)
			open = open or p.writing
		end
		if not open or not self.io.store or self.shut then
			return true
		elseif self.io.now() >= ends then
			return false
		end
		self.io.wait(0.1)
	end
end

-- The real one. Asking for it is an error already in a place that has never been published.
function Records.open(): Records
	local store: Store? = nil
	local ok, found = pcall(function(): any
		return game:GetService("DataStoreService"):GetDataStore(if game:GetService("RunService"):IsStudio() then Records.TRIAL else Records.STORE)
	end)
	if ok and found then
		store = {
			read = function(key: string): any
				return (found:GetAsync(key))
			end,
			update = function(key: string, change: (any) -> any)
				local id = tonumber(string.match(key, "%-?%d+$")) :: number
				found:UpdateAsync(key, function(old: any): (any, { number }?)
					return change(old), if id > 0 then { id } else nil -- the players of a test have ids below zero and are nobody
				end)
			end,
		}
	else
		warn("[Records] nothing is saved here:", found)
	end
	return Records.new({
		server = string.sub(game:GetService("HttpService"):GenerateGUID(false), 1, 8),
		store = store, now = os.clock, spawn = task.spawn :: any, doubtful = game:GetService("RunService"):IsStudio(),
		wait = function(seconds: number)
			task.wait(seconds)
		end,
		warn = function(text: string)
			warn("[Records]", text)
		end,
	})
end

return Records
