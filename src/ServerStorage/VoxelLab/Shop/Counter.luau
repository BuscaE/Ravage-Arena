--!strict
-- Where the shop talks to its customers: takes what clients ask for, looks at every ask as if it came from somebody who wants to
-- cheat, and tells each client what is its own. The contract is VoxelNet/CounterModel; the rule, too, is there (`can`), so
-- that the page and the counter never disagree. What has been decided here is decided again by the store, within the write.
-- Knows players by their UserId only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalogue = require(ReplicatedStorage.VoxelNet.Catalogue)
local CounterModel = require(ReplicatedStorage.VoxelNet.CounterModel)
local Account = require(script.Parent.Account)
local Accounts = require(script.Parent.Accounts)
local Rewards = require(script.Parent.Rewards)
local Report = require(script.Parent.Parent.Modes.Report)

type Item = Catalogue.Item
type Message = CounterModel.Message
export type Io = {
	accounts: Accounts.Accounts,
	send: (id: number, message: Message) -> (),
	now: () -> number, spawn: (() -> ()) -> (),
	date: () -> number, -- days since 1970
	plays: (id: number) -> string?, -- the mode of the match that this one is in and that has begun; nil: none
	dress: (id: number, outfit: Account.Outfit, now: boolean) -> (), -- now: also the body that stands there, else only the next one
}
type Client = {
	tokens: number, at: number,
	slow: boolean, -- has been told that it asks too much, and is not told again until it has waited
	listens: boolean, -- its page is there
	changed: boolean, mail: { Message }, -- what goes out with the next step: the account first
	buying: boolean,
	open: boolean, -- where it is, every weapon may be used
	restyle: boolean, worn: string, dressedAt: number, -- the outfit has to be looked at again; the last one handed on, and when
}
type Fields = { io: Io, clients: { [number]: Client }, rewards: Rewards.Rewards, date: number }

local Counter = {}
Counter.__index = Counter
export type Counter = typeof(setmetatable({} :: Fields, Counter))

Counter.FREE = { "Longsword", "Katana", "Hammer" } -- what everybody carries who has chosen nothing else
Counter.PAUSE = 1 -- seconds between two changes of a body that stands there: each is a new one, on every screen
local MAIL = 10 -- messages kept for a client whose page is not there yet; of more the oldest go

function Counter.new(io: Io, rewards: Rewards.Rewards): Counter
	local self: Counter = setmetatable({ io = io, clients = {}, rewards = rewards, date = io.date() } :: Fields, Counter)
	io.accounts.changed = function(id: number)
		local c = self.clients[id]
		if c then
			c.changed, c.restyle = true, true
		end
	end
	return self
end

local function post(self: Counter, id: number, message: Message)
	local c = self.clients[id]
	if c then
		table.insert(c.mail, message)
		if #c.mail > MAIL then
			table.remove(c.mail, 1)
		end
	end
end

-- What a body wears and carries, in one word.
local function wordFor(outfit: Account.Outfit): string
	local word = outfit.skin or ""
	for _, weapon in outfit.loadout do
		word ..= `|{weapon} {outfit.looks[weapon] or ""}`
	end
	return word
end
local PLAIN = wordFor({ skin = nil, looks = {}, loadout = Counter.FREE }) -- as bodies come by themselves

-- A player has come, or gone.
function Counter.join(self: Counter, id: number)
	if not self.clients[id] then
		self.clients[id] = {
			tokens = CounterModel.BURST, at = self.io.now(), slow = false, listens = false, changed = true, mail = {}, buying = false,
			open = true, restyle = true, worn = PLAIN, dressedAt = -math.huge,
		}
		self.io.accounts:load(id)
	end
end
function Counter.leave(self: Counter, id: number)
	self.clients[id] = nil
	self.io.accounts:leave(id)
end

function Counter.view(self: Counter, id: number): CounterModel.View
	local accounts = self.io.accounts
	local account = accounts:of(id)
	local shown = account or Account.new()
	local outfit = Account.outfit(shown, Catalogue.item, Counter.FREE, true)
	local owned: { [string]: boolean }, emotes: { string } = {}, {}
	for item in shown.owned do
		owned[item] = true
	end
	for _, id_ in shown.worn.emotes do
		local item = Catalogue.item(id_)
		if item and item.kind == "Emote" and Account.has(shown, item) then
			table.insert(emotes, item.id)
		end
	end
	return {
		state = accounts:state(id), coins = if account then table.clone(account.coins) else nil, owned = owned,
		body = outfit.skin or "", looks = outfit.looks, loadout = outfit.loadout, emotes = emotes,
		tasks = Rewards.progress(account, self.io.date()),
	}
end

-- Something is worn or carried from now on: shows at once. `can` has let it pass, so the items exist.
local function put(self: Counter, id: number, ask: CounterModel.Ask): string?
	local accounts = self.io.accounts
	local name = accounts:name()
	if ask.kind == "wear" then
		local item = Catalogue.item(ask.item)
		return (accounts:put(id, if item then { kind = "wear", id = name, item = item } else { kind = "bare", id = name, what = ask.slot :: string }))
	end
	local items: { Item } = {}
	for i, item in ask.items :: { string } do
		items[i] = Catalogue.item(item) :: Item
	end
	return (accounts:put(id, if ask.kind == "carry" then { kind = "carry", id = name, items = items } else { kind = "wheel", id = name, items = items }))
end

-- What a client asks for. Whatever it sends costs it the same.
function Counter.asked(self: Counter, id: number, payload: unknown)
	local c, now = self.clients[id], self.io.now()
	if not c then
		return
	end
	c.tokens, c.at = math.min(CounterModel.BURST, c.tokens + math.max(0, now - c.at) * CounterModel.RATE), now
	if c.tokens < 1 then
		if not c.slow then
			c.slow = true
			post(self, id, { answer = { kind = "", why = "slow" } })
		end
		return
	end
	c.tokens -= 1
	c.slow = false
	local ask = CounterModel.ask(payload)
	if not ask then
		return
	elseif ask.kind == "account" then
		c.listens, c.changed = true, true
		return
	end
	local function answer(why: string?)
		post(self, id, { answer = { kind = ask.kind, item = ask.item, slot = ask.slot, why = why } })
	end
	local why = CounterModel.can(self:view(id), ask, self.io.plays(id) == nil)
	if why then
		answer(why)
	elseif ask.kind ~= "buy" then
		answer(put(self, id, ask))
	elseif c.buying then
		answer("busy")
	else
		c.buying = true
		self.io.spawn(function()
			local refused = self.io.accounts:buy(id, Catalogue.item(ask.item) :: Item)
			c.buying = false
			if self.clients[id] == c then -- and not somebody who has left and come back
				answer(refused)
			end
		end)
	end
end

-- Coins that were paid for with Robux (Till).
function Counter.paid(self: Counter, id: number, word: string, pack: Catalogue.Pack)
	post(self, id, { till = { word = word, pack = pack.id, currency = pack.currency, coins = pack.coins } })
end

-- A wave or a match is over (the session's report).
function Counter.over(self: Counter, report: Report.Report)
	for id, reward in self.rewards:take(report) do
		post(self, id, { reward = reward })
	end
end

-- What this one has to wear by now; hands it on if that is something else than before.
local function restyle(self: Counter, id: number, c: Client, resting: boolean)
	local account = self.io.accounts:of(id)
	if not account or (resting and self.io.now() < c.dressedAt + Counter.PAUSE) then
		return
	end
	c.restyle = false
	local outfit = Account.outfit(account, Catalogue.item, Counter.FREE, c.open)
	local worn = wordFor(outfit)
	if worn ~= c.worn then
		c.worn, c.dressedAt = worn, self.io.now()
		self.io.dress(id, outfit, resting)
	end
end

-- Every frame, after the session has decided who plays and before the bodies are made.
function Counter.step(self: Counter)
	local date = self.io.date()
	local turned = date ~= self.date -- midnight: every page gets the tasks of the new day
	self.date = date
	for id, c in self.clients do
		local mode = self.io.plays(id)
		local open = mode ~= "Endless" -- money cannot win against others, and in the hall everything can be tried
		if open ~= c.open then
			c.open, c.restyle = open, true
		end
		c.changed = c.changed or turned
		if c.changed then
			local gift = self.rewards:welcome(id)
			if gift then
				post(self, id, { reward = gift })
			end
		end
		if c.restyle then
			restyle(self, id, c, mode == nil)
		end
		if c.listens and (c.changed or #c.mail > 0) then
			local mail = c.mail
			c.mail = {}
			if c.changed then
				c.changed = false
				self.io.send(id, { account = self:view(id) })
			end
			for _, message in mail do
				self.io.send(id, message)
			end
		end
	end
end

return Counter
