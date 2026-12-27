--!strict
-- What a player has, and every way in which that can change. Pure: a change is applied to an account and gives another one.
-- Accounts applies it to whatever stands in the data store, in the very call that writes it, so two servers cannot undo each
-- other. Each change has an id and counts once, however often it comes: a write that is reported as failed may have been
-- written all the same.

local Catalogue = require(game:GetService("ReplicatedStorage").VoxelNet.Catalogue)

type Item = Catalogue.Item
export type Account = {
	version: number,
	coins: { [string]: number }, -- by currency
	owned: { [string]: number }, -- item -> when it was bought
	worn: { body: string?, looks: { [string]: string }, loadout: { string }, emotes: { string } }, -- looks: weapon -> look
	receipts: { [string]: { pack: string, currency: string, coins: number, at: number } }, -- by Roblox's id of the purchase; all of them, for ever
	done: { string }, -- ids of the last changes that paid or cost something, oldest first
	marks: { [string]: boolean }, -- what is paid only once, and has been
	-- Of today (date: days since 1970): coins by source, for those with a limit; and what was done, for the tasks.
	day: { date: number, paid: { [string]: number }, did: { [string]: number } },
}
export type Task = { what: string, goal: number, coins: number } -- so much of something in one day
-- date: the day on which it was earned (days since 1970), however late it is written.
export type Daily = { source: string, most: number, date: number }
-- earn: once: a mark that this pays for; daily: of which source this is, and the most that it pays in a day.
-- did: something done on that date. add: so much more; most: as far as this. Pays the tasks that are fulfilled by it, and `all`
-- with the last one. receipt: its id is Roblox's. wear: a Body, or a Look on its weapon. bare: that is taken off; what: "Body" or the weapon.
-- carry: the three weapons; whether each may be used is asked when a fight begins. wheel: the emotes.
-- grant, set: a developer's command (Developer): so many coins more, or exactly so many, of any currency.
export type Change =
	{ kind: "earn", id: string, currency: string, coins: number, once: string?, daily: Daily? }
	| { kind: "did", id: string, currency: string, date: number, add: { [string]: number }, most: { [string]: number }, tasks: { Task }, all: number }
	| { kind: "buy", id: string, item: Item }
	| { kind: "receipt", id: string, pack: string, currency: string, coins: number }
	| { kind: "grant", id: string, currency: string, coins: number }
	| { kind: "set", id: string, currency: string, coins: number }
	| { kind: "wear", id: string, item: Item }
	| { kind: "bare", id: string, what: string }
	| { kind: "carry", id: string, items: { Item } }
	| { kind: "wheel", id: string, items: { Item } }

local Account = {}

Account.VERSION = 1
Account.DONE = 60 -- so many ids are remembered; one server's changes come in order, so a repeated one is among the last
Account.CARRIED, Account.EMOTES = 3, 8
Account.MOST = 1e9 -- coins of one currency

-- One step for each version: what makes an account of version n one of n + 1.
local RAISE: { [number]: (any) -> () } = {}

function Account.new(): Account
	return {
		version = Account.VERSION, coins = {}, owned = {}, worn = { body = nil, looks = {}, loadout = {}, emotes = {} },
		receipts = {}, done = {}, marks = {}, day = { date = 0, paid = {}, did = {} },
	}
end

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value do
		out[k] = copy(v)
	end
	return out
end

-- Whether all that is counted is a number: a word there would stop the server's step for everybody, and coins without end would buy
-- anything. The rest can be as odd as it likes: an item that is none is neither worn nor owned.
local function counts(values: { [any]: any }, whole: boolean): boolean
	for _, n in values do
		if type(n) ~= "number" or not (n >= 0 and n < math.huge) or (whole and n % 1 ~= 0) then
			return false
		end
	end
	return true
end

-- What stands in the store as an account of today; nil for nothing there is a new one. Fields that nobody knows stay as they
-- are. No account, and why, if it is of a later version of the game or no account at all: such a one is never written over.
function Account.read(value: any): (Account?, string?)
	local new: any = Account.new()
	if value == nil then
		return new, nil
	elseif type(value) ~= "table" or type(value.version) ~= "number" or value.version % 1 ~= 0 or value.version < 1 then
		return nil, "unreadable"
	elseif value.version > Account.VERSION then
		return nil, "newer"
	end
	local account = copy(value)
	for version = account.version, Account.VERSION - 1 do
		RAISE[version](account)
	end
	account.version = Account.VERSION
	local function complete(into: any, from: any): boolean
		for name, empty in from do
			if into[name] == nil then
				into[name] = empty
			elseif type(into[name]) ~= type(empty) then
				return false
			end
		end
		return true
	end
	if not complete(account, new) or not complete(account.worn, new.worn) or not complete(account.day, new.day) then
		return nil, "unreadable"
	elseif not counts(account.coins, true) or not counts(account.day.paid, false) or not counts(account.day.did, false) then
		return nil, "unreadable"
	end
	return account, nil
end

function Account.has(account: Account, item: Item): boolean
	return item.price == nil or account.owned[item.id] ~= nil
end

function Account.coins(account: Account, currency: string): number
	return account.coins[currency] or 0
end

-- Another list, another table: whoever holds the account from before still sees that.
local function with(list: any, key: any, value: any): any
	local out = table.clone(list)
	out[key] = value
	return out
end

-- The account's day is at least this one. A server whose clock is behind does not bring an old one back.
local function turn(out: Account, date: number)
	if date > out.day.date then
		out.day = { date = date, paid = {}, did = {} }
	end
end

-- How many of the tasks are fulfilled.
function Account.fulfilled(did: { [string]: number }, tasks: { Task }): number
	local n = 0
	for _, task in tasks do
		n += if (did[task.what] or 0) >= task.goal then 1 else 0
	end
	return n
end

local function pay(out: Account, currency: string, coins: number)
	out.coins = with(out.coins, currency, math.min(Account.coins(out, currency) + coins, Account.MOST))
end

-- Each changes `out`, a copy. Gives nil and the coins that were really paid, if it pays any; or why it cannot be.
local apply: { [string]: (out: Account, c: any, time: number) -> ...any } = {}

function apply.earn(out, c)
	assert(Catalogue.CURRENCIES[c.currency].earned, "nobody earns these")
	assert(c.coins >= 0 and c.coins % 1 == 0, "coins are whole")
	local coins = c.coins
	if c.once then
		if out.marks[c.once] then
			return nil, 0
		end
		out.marks = with(out.marks, c.once, true)
	end
	if c.daily then
		turn(out, c.daily.date) -- is that day over already, it counts for the one that it is by now
		local before = out.day.paid[c.daily.source] or 0
		coins = math.clamp(c.daily.most - before, 0, coins)
		out.day = with(out.day, "paid", with(out.day.paid, c.daily.source, before + coins))
	end
	pay(out, c.currency, coins)
	return nil, coins
end

function apply.did(out, c)
	assert(Catalogue.CURRENCIES[c.currency].earned, "nobody earns these")
	turn(out, c.date)
	if c.date < out.day.date then
		return nil, 0 -- that day is over, and its tasks with it
	end
	local before = out.day.did
	local did = table.clone(before)
	for what, n in c.add do
		did[what] = (did[what] or 0) + n
	end
	for what, n in c.most do
		did[what] = math.max(did[what] or 0, n)
	end
	out.day = with(out.day, "did", did)
	local coins = 0
	for _, task in c.tasks do
		coins += if (before[task.what] or 0) < task.goal and (did[task.what] or 0) >= task.goal then task.coins else 0
	end
	if Account.fulfilled(before, c.tasks) < #c.tasks and Account.fulfilled(did, c.tasks) == #c.tasks then
		coins += c.all
	end
	pay(out, c.currency, coins)
	return nil, coins
end

function apply.buy(out, c, time)
	local item: Item = c.item
	if Account.has(out, item) then
		return "owned"
	end
	local currency, price = item.currency :: string, item.price :: number
	local left = Account.coins(out, currency) - price
	if left < 0 then
		return "coins"
	end
	out.coins = with(out.coins, currency, left)
	out.owned = with(out.owned, item.id, time)
	return nil
end

function apply.receipt(out, c, time)
	out.receipts = with(out.receipts, c.id, { pack = c.pack, currency = c.currency, coins = c.coins, at = time })
	pay(out, c.currency, c.coins)
	return nil, c.coins
end

function apply.grant(out, c)
	assert(Catalogue.CURRENCIES[c.currency], "no such coins")
	assert(c.coins >= 0 and c.coins % 1 == 0, "coins are whole")
	pay(out, c.currency, c.coins)
	return nil, c.coins
end

function apply.set(out, c)
	assert(Catalogue.CURRENCIES[c.currency], "no such coins")
	assert(c.coins >= 0 and c.coins <= Account.MOST and c.coins % 1 == 0, "coins are whole")
	out.coins = with(out.coins, c.currency, c.coins)
	return nil, 0
end

function apply.wear(out, c)
	local item: Item = c.item
	if not Account.has(out, item) then
		return "not owned"
	elseif item.kind == "Body" then
		out.worn = with(out.worn, "body", item.id)
	elseif item.kind == "Look" then
		out.worn = with(out.worn, "looks", with(out.worn.looks, item.weapon, item.id))
	else
		return "not worn"
	end
	return nil
end

function apply.bare(out, c)
	if c.what == "Body" then
		out.worn = with(out.worn, "body", nil)
	else
		out.worn = with(out.worn, "looks", with(out.worn.looks, c.what, nil))
	end
	return nil
end

-- The ids of different items of one kind; nil if they are not that.
local function idsOf(items: { Item }, kind: string): { string }?
	local ids: { string } = {}
	for _, item in items do
		if item.kind ~= kind or table.find(ids, item.id) then
			return nil
		end
		table.insert(ids, item.id)
	end
	return ids
end

function apply.carry(out, c)
	local ids = idsOf(c.items, "Weapon")
	if not ids or #ids ~= Account.CARRIED then
		return "not three"
	end
	out.worn = with(out.worn, "loadout", ids)
	return nil
end

function apply.wheel(out, c)
	local ids = idsOf(c.items, "Emote")
	if not ids or #ids > Account.EMOTES then
		return "no emotes"
	end
	for _, item in c.items do
		if not Account.has(out, item) then
			return "not owned"
		end
	end
	out.worn = with(out.worn, "emotes", ids)
	return nil
end

-- Whether this change has been made already. A receipt is known by itself, for ever.
function Account.knows(account: Account, change: Change): boolean
	return if change.kind == "receipt" then account.receipts[change.id] ~= nil else table.find(account.done, change.id) ~= nil
end

-- The account after the change, whether it could be, and the coins it paid. Applied before, or refused: the same account.
-- time: seconds since 1970.
function Account.apply(account: Account, change: Change, time: number): (Account, string?, number?)
	local c = change :: any
	if Account.knows(account, change) then
		return account, nil, 0
	end
	local out = table.clone(account)
	local why: string?, paid: number? = apply[c.kind](out, c, time)
	if why then
		return account, why, 0
	end
	-- Clothes need no id: put on twice they are on. And a client changes them as often as it likes, which would push out the ids of coins.
	if c.kind == "earn" or c.kind == "did" or c.kind == "buy" or c.kind == "grant" or c.kind == "set" then
		local done = table.clone(out.done)
		table.insert(done, c.id)
		if #done > Account.DONE then
			table.remove(done, 1)
		end
		out.done = done
	end
	return out, nil, paid
end

export type Outfit = { skin: string?, looks: { [string]: string }, loadout: { string } }
-- What a body gets of what is worn: only what there is (item: Catalogue.item) and what is the player's own. FREE: the weapons that
-- stand in for others. open: every weapon may be used, whoever has bought it.
function Account.outfit(account: Account, item: (id: string) -> Item?, free: { string }, open: boolean): Outfit
	local function own(id: string?, kind: string): Item?
		local found = if id then item(id) else nil
		return if found and found.kind == kind and (Account.has(account, found) or (open and kind == "Weapon")) then found else nil
	end
	local worn = account.worn
	local body = own(worn.body, "Body")
	local looks: { [string]: string } = {}
	for weapon, id in worn.looks do
		local look = own(id, "Look")
		if look and look.weapon == weapon then
			looks[weapon] = look.id
		end
	end
	local loadout: { string } = {}
	for _, list in { worn.loadout, free } do
		for _, id in list do
			if #loadout < Account.CARRIED and own(id, "Weapon") and not table.find(loadout, id) then
				table.insert(loadout, id)
			end
		end
	end
	return { skin = if body then body.id else nil, looks = looks, loadout = loadout }
end

return Account
