--!strict
-- What a player may know of the own account, and what a client may ask of the shop: the contract between the server
-- (Shop/Counter) and whatever draws it (menu, results). Pure: no services, no Instances. Items and prices are in Catalogue.
--
-- One RemoteEvent, `Shop` in the folder CombatNet, both ways.
-- CLIENT -> SERVER: FireServer(ask) with one of the tables of `Ask`. The first one must be { kind = "account" }: before it the
-- server sends this client nothing.
-- SERVER -> THAT CLIENT: a `Message`, with exactly one of its fields. `account` comes whole whenever anything in it has
-- changed; what an ask has changed comes before its `answer`.
-- `can` is the rule the server goes by. The client uses the same function to know which buttons to show as possible.
-- Whether there are enough coins is decided once more by the store, within the write.
--
-- Coins for Robux are not asked for here: where `sells` says so, the client calls MarketplaceService:PromptProductPurchase with
-- pack.product and shows the price that GetProductInfoAsync gives it; never pack.proposal. The coins come as `till` and `account`.

local Catalogue = require(script.Parent.Catalogue)

type Item = Catalogue.Item

-- open: all is well. The others are told by NOTICES.
export type State = "open" | "loading" | "silent" | "closed" | "unsaved"
export type Task = { title: string, count: number, goal: number, coins: number } -- of today; done where count = goal
export type View = {
	state: State,
	coins: { [string]: number }?, -- by currency of the Catalogue; nil: not known, show none. A currency that is missing: 0
	owned: { [string]: boolean }, -- items that were bought; whatever has no price is not in it, see owns
	body: string, -- the character that is worn, "" for the plain one
	looks: { [string]: string }, -- weapon -> the look it wears; none: as it was forged
	loadout: { string }, -- the weapons that are carried, always three; the first is in hand
	emotes: { string }, -- on the wheel
	tasks: { Task },
}
export type Ask = {
	kind: "account" | "buy" | "wear" | "carry" | "wheel",
	item: string?, -- buy; wear, "" takes off what is there
	seen: number?, -- buy: the price that was shown
	slot: string?, -- wear: "Body", or the weapon that gets the look
	items: { string }?, -- carry: three weapons; wheel: up to eight emotes
}
-- What an ask came to: one for every ask of the right shape but `account`, with its kind, item and slot. why: a key of REASONS;
-- nil: done. Who asks too much gets one with kind "" and why "slow", and is then not heard until it has waited.
export type Answer = { kind: string, item: string?, slot: string?, why: string? }
-- Something bought with Robux: a key of TILL, and what it is about.
export type Till = { word: string, pack: string, currency: string, coins: number }
-- Coins for a wave or a match, for what is worth a line; a wave that paid nothing sends none.
-- lines: what for (a key of FOR) and how many. why: a key of NOTHING, where a match paid less than it could, or nothing.
export type Reward = { kind: "Wave" | "Match" | "Gift", coins: number, lines: { { what: string, coins: number } }, why: string? }
export type Message = { account: View?, answer: Answer?, till: Till?, reward: Reward? }

local CounterModel = {}

CounterModel.REMOTE = "Shop"
CounterModel.RATE, CounterModel.BURST = 2, 5 -- asks per second of one client, and at once
CounterModel.CARRIED, CounterModel.EMOTES = 3, 8

-- Why an ask was refused, as a sentence to show.
CounterModel.REASONS = table.freeze({
	coins = "Not enough coins.",
	owned = "Already yours.",
	price = "The price has changed.",
	busy = "One purchase at a time.",
	slow = "Too fast. Try again in a moment.",
	match = "Not during a match.",
	unknown = "There is no such thing.",
	["not ready"] = "Not available yet.",
	["not owned"] = "That is not yours yet.",
	["not three"] = "Three different weapons.",
	["no emotes"] = "Up to eight different emotes.",
	loading = "Your things are still being fetched.",
	silent = "The shop cannot write right now. Nothing was taken.",
	closed = "This server is older than your account. Join another one.",
	unsaved = "Nothing can be saved here.",
}) :: { [string]: string }
-- To show for as long as the account is in this state; nothing for "open".
CounterModel.NOTICES = table.freeze({
	loading = "Fetching your things ...",
	silent = "The shop cannot write right now. Coins you earn are kept.",
	closed = "This server is older than your account. Join another one to use it.",
	unsaved = "Nothing can be saved here. What you get lasts until this server closes.",
}) :: { [string]: string }
CounterModel.TILL = table.freeze({
	granted = "Paid. Your coins are here.",
	late = "Paid. Your coins come as soon as the store answers.",
	refused = "Paid, but nothing can be saved here. Your coins come on the next server.",
}) :: { [string]: string }
CounterModel.FOR = table.freeze({
	wave = "Wave cleared", great = "Great opponent", mark = "Further than ever", match = "The match", won = "Victory", tasks = "Task of the day",
	first = "Welcome to the arena",
}) :: { [string]: string }
CounterModel.NOTHING = table.freeze({
	day = "That is all a day pays for matches against players.",
	again = "The same opponent again: it pays a third.",
	blood = "Both must have drawn blood.",
	left = "Whoever leaves gets nothing.",
	idle = "Nothing done, nothing earned.",
	lost = "Some of them never came. It pays for those who fell.",
}) :: { [string]: string }

function CounterModel.owns(view: View, item: Item): boolean
	return item.price == nil or view.owned[item.id] == true
end

function CounterModel.wears(view: View, item: Item): boolean
	if item.kind == "Body" then
		return view.body == item.id
	elseif item.kind == "Look" then
		return view.looks[item.weapon :: string] == item.id
	end
	return table.find(if item.kind == "Weapon" then view.loadout else view.emotes, item.id) ~= nil
end

-- Why this pack cannot be bought with Robux now, a key of REASONS; nil: it can.
function CounterModel.sells(view: View, pack: Catalogue.Pack): string?
	if not Catalogue.DECIDED or not pack.product then
		return "not ready"
	end
	return if view.state == "open" then nil else view.state
end

local function named(id: unknown): (Item?, string)
	local item = Catalogue.item(id)
	return item, if item == nil and type(id) == "string" and Catalogue.ITEMS[id] then "not ready" else "unknown"
end

-- Why not, a key of REASONS; nil: it may be done. resting: this player is in no match that has begun.
function CounterModel.can(view: View, ask: Ask, resting: boolean): string?
	local coins = view.coins
	if ask.kind == "account" then
		return nil
	elseif not coins then -- the account is not known: nothing to sell, nothing to change
		return if view.state == "open" then "loading" else view.state
	elseif ask.kind == "buy" then
		local item, why = named(ask.item)
		if not item then
			return why
		elseif CounterModel.owns(view, item) then
			return "owned"
		elseif ask.seen ~= item.price then
			return "price"
		elseif view.state ~= "open" and view.state ~= "unsaved" then
			return view.state
		end
		return if (coins[item.currency :: string] or 0) < (item.price :: number) then "coins" else nil
	elseif ask.kind == "wear" then
		local weapon = if ask.slot == "Body" then nil else named(ask.slot)
		if ask.slot ~= "Body" and (not weapon or weapon.kind ~= "Weapon") then
			return "unknown"
		elseif ask.item == "" then
			return nil
		end
		local item, why = named(ask.item)
		if not item then
			return why
		elseif weapon == nil and item.kind ~= "Body" or weapon ~= nil and (item.kind ~= "Look" or item.weapon ~= weapon.id) then
			return "unknown"
		end
		return if CounterModel.owns(view, item) then nil else "not owned"
	end
	local carry = ask.kind == "carry"
	local kind, wrong = if carry then "Weapon" else "Emote", if carry then "not three" else "no emotes"
	local ids = ask.items or {}
	if carry and not resting then
		return "match"
	elseif if carry then #ids ~= CounterModel.CARRIED else #ids > CounterModel.EMOTES then
		return wrong
	end
	for i, id in ids do
		local item, why = named(id)
		if not item then
			return why
		elseif item.kind ~= kind or table.find(ids, id) ~= i then
			return wrong
		elseif not carry and not CounterModel.owns(view, item) then -- a weapon need not be: it may be used where all are open
			return "not owned"
		end
	end
	return nil
end

local FIELDS = { -- what an ask of each kind must have
	account = {}, buy = { item = "string", seen = "number" }, wear = { slot = "string", item = "string" }, carry = { items = "table" }, wheel = { items = "table" },
} :: { [string]: { [string]: string } }
local LONGEST = 32 -- letters of an id

-- What came over the remote as an ask, or nil. Only the shape is looked at here; `can` says whether it may be done.
function CounterModel.ask(value: unknown): Ask?
	if type(value) ~= "table" then
		return nil
	end
	local v = value :: any
	local fields = if type(v.kind) == "string" then FIELDS[v.kind] else nil
	if not fields then
		return nil
	end
	local out: any = { kind = v.kind }
	for name, kind in fields do
		local given = v[name]
		if type(given) ~= kind or (kind == "string" and #given > LONGEST) then
			return nil
		elseif kind == "table" then
			local list = {}
			for i = 1, CounterModel.EMOTES + 1 do -- one more than there may be is enough to refuse it
				local id = given[i]
				if id == nil then
					break
				elseif type(id) ~= "string" or #id > LONGEST then
					return nil
				end
				list[i] = id
			end
			given = list
		end
		out[name] = given
	end
	return out
end

return CounterModel
