--!strict
-- What the shop page says and offers, worked out from the own account (CounterModel) and the Catalogue: no instances here,
-- CombatShop draws it. Shop and inventory are one page: every card says whether the thing is worn, owned, or what it costs.
-- One thing at a time is asked of the server, and nothing on the page changes before it has answered.

local Catalogue = require(script.Parent.Catalogue)
local CounterModel = require(script.Parent.CounterModel)

type Item = Catalogue.Item
type Ask = CounterModel.Ask

-- How something stands to the player. Closed: it is not for sale.
export type State = "Worn" | "Yours" | "Within" | "Beyond" | "Closed"
export type Tab = { id: string, title: string, on: boolean }
export type Card = { id: string, title: string, note: string, state: State, epic: boolean, on: boolean }
export type Purse = { title: string, amount: string, earned: boolean }
export type Task = { title: string, note: string, share: number, done: boolean }
-- loud: the one thing to do next. press: what CombatShop hands back to `press`.
export type Action = { text: string, press: Press, can: boolean, loud: boolean, on: boolean }
export type Press = { kind: "ask" | "sure" | "leave" | "pay", ask: Ask?, pack: Catalogue.Pack? }
export type View = {
	tabs: { Tab }, weapons: { Tab }, -- weapons: whose looks are shown
	purses: { Purse }?, -- nil: what the player has is not known
	notice: string, brief: string, -- for as long as the account is in a state that is not all well; and in one line, under the stage
	cards: { Card }, empty: string, -- empty: under the cards, where there are none or hardly any
	banner: string, instead: string, -- over the cards: that none of this can be had yet, and what there is instead
	title: string, tier: string, epic: boolean, about: string, source: string, -- of the one that is chosen; source: how one gets it
	actions: { Action },
	sure: { title: string, below: string }?, -- a purchase that wants to be confirmed; the actions are its answers then
	said: string, grave: boolean, -- what became of the last thing that was asked
	waits: boolean, tasks: { Task },
}
-- What stands on the stage: a body in a skin with a weapon in a look, or the weapon alone, from near.
export type Shown = { skin: string?, weapon: string, look: string?, near: boolean, epic: boolean }
type Fields = {
	account: CounterModel.View?,
	tab: string, chosen: { [string]: string }, weapon: string, -- chosen: by tab, looks by weapon; weapon: whose looks are shown
	sure: Ask?, asking: Ask?, since: number,
	said: string, grave: boolean, saidAt: number,
	prices: { [string]: number }, -- of packs, in Robux, as Roblox has told them for this player; by nothing else
}

local ShopModel = {}
ShopModel.__index = ShopModel
export type ShopModel = typeof(setmetatable({} :: Fields, ShopModel))

ShopModel.TABS = table.freeze({
	table.freeze({ id = "Body", title = "Characters" }), table.freeze({ id = "Look", title = "Weapon skins" }), table.freeze({ id = "Weapon", title = "Weapons" }),
	table.freeze({ id = "Emote", title = "Emotes" }), table.freeze({ id = "Coins", title = "Coins" }),
}) :: { { id: string, title: string } }
ShopModel.CARDS = 12 -- most of them on one page
ShopModel.PATIENCE = 12 -- seconds after which a button is let go although nothing has come back
local SAYS = 5 -- seconds that an answer stays to be read
local PLAIN = "" -- the id of what everybody is without a skin

function ShopModel.new(): ShopModel
	return setmetatable({
		account = nil, tab = "Body", chosen = {}, weapon = "Longsword", sure = nil, asking = nil, since = 0, said = "", grave = false, saidAt = -math.huge, prices = {},
	} :: Fields, ShopModel)
end

-- 12500 -> "12,500".
function ShopModel.number(n: number): string
	local text = tostring(math.floor(n))
	repeat
		local cut
		text, cut = string.gsub(text, "^(%d+)(%d%d%d)", "%1,%2")
	until cut == 0
	return text
end

local function coinsOf(currency: string): string
	local known = Catalogue.CURRENCIES[currency]
	return if known then known.title else currency
end

local function say(self: ShopModel, text: string, grave: boolean, now: number)
	self.said, self.grave, self.saidAt = text, grave, now
end

local function done(self: ShopModel, ask: Ask): string
	local item = Catalogue.item(ask.item)
	if ask.kind == "buy" then
		return if item then `{item.title} is yours.` else "It is yours."
	elseif ask.kind == "carry" then
		return "That is what you carry now."
	elseif ask.kind == "wheel" then
		return "The wheel has changed."
	end
	return if not item then "Taken off." elseif item.kind == "Look" then `Your weapon is {item.title} now.` else `You wear {item.title}.`
end

-- What the server has sent. One message holds one thing.
function ShopModel.receive(self: ShopModel, message: CounterModel.Message, now: number)
	local answer, till = message.answer, message.till
	if message.account then
		self.account = message.account
	elseif till then
		say(self, `{CounterModel.TILL[till.word] or ""} {ShopModel.number(till.coins)} {coinsOf(till.currency)}.`, till.word ~= "granted", now)
	elseif answer then
		local ask = self.asking
		local slow = answer.kind == ""
		if not ask or not (slow or (answer.kind == ask.kind and answer.item == ask.item and answer.slot == ask.slot)) then
			return -- to something that is not waited for any more; what it changed has come as the account
		end
		self.asking = nil
		say(self, if answer.why then CounterModel.REASONS[answer.why] or "It could not be done." else done(self, ask), answer.why ~= nil, now)
	end
end

-- Choosing asks nobody.
function ShopModel.open(self: ShopModel, tab: string)
	self.tab, self.sure = tab, nil
end
function ShopModel.of(self: ShopModel, weapon: string)
	self.weapon, self.sure = weapon, nil
end
local function key(self: ShopModel): string
	return if self.tab == "Look" then self.weapon else self.tab
end
function ShopModel.choose(self: ShopModel, id: string)
	self.chosen[key(self)], self.sure = id, nil
end

-- Packs that are for sale and whose price is not known yet.
function ShopModel.unpriced(self: ShopModel): { Catalogue.Pack }
	local list: { Catalogue.Pack } = {}
	for _, pack in if self.account and self.tab == "Coins" then Catalogue.PACKS else {} do
		if not self.prices[pack.id] and CounterModel.sells(self.account :: CounterModel.View, pack) == nil then
			table.insert(list, pack)
		end
	end
	return list
end

-- What is pressed. Returns what has to be sent to the server now, if anything.
function ShopModel.press(self: ShopModel, press: Press, now: number): Ask?
	local ask = press.ask
	if press.kind == "leave" then
		self.sure = nil
	elseif press.kind == "sure" then
		self.sure = ask
	elseif press.kind == "ask" and ask and not self.asking then
		self.sure, self.asking, self.since, self.saidAt = nil, ask, now, -math.huge
		return ask
	end
	return nil
end

-- One frame on: a button does not wait for ever. Returns what to ask then: what became of it is in the account.
function ShopModel.step(self: ShopModel, now: number): Ask?
	if self.asking and now - self.since >= ShopModel.PATIENCE then
		self.asking = nil
		say(self, "No answer. Look again in a moment.", true, now)
		return { kind = "account" }
	end
	return nil
end

-- The items of a kind that are ready, as the shop shows them.
local function ready(kind: string, weapon: string?): { Item }
	local list: { Item } = {}
	for _, item in Catalogue.ORDER do
		local one = Catalogue.item(item.id) -- the one that counts for the server
		if one and one.kind == kind and (weapon == nil or one.weapon == weapon) and #list < ShopModel.CARDS then
			table.insert(list, one)
		end
	end
	return list
end

local function stateOf(account: CounterModel.View?, item: Item): State
	if not account or not account.coins then
		return "Closed"
	elseif CounterModel.wears(account, item) then
		return "Worn"
	elseif CounterModel.owns(account, item) then
		return "Yours"
	end
	return if (account.coins[item.currency :: string] or 0) >= (item.price :: number) then "Within" else "Beyond"
end

local WORN: { [string]: string } = { Body = "Worn", Look = "Worn", Weapon = "Carried", Emote = "On the wheel" }
local SHORT: { [string]: string } = { Arena = "Arena", Premium = "Premium" } -- on a card there is no room for more
local function noteOf(item: Item, state: State): string
	if state == "Worn" then
		return WORN[item.kind]
	elseif state == "Yours" then
		return "Yours"
	end
	local price = item.price
	return if price then `{ShopModel.number(price)} {SHORT[item.currency :: string] or item.currency}` else "Free"
end

-- How many coins are missing for it, if they are of the kind one earns: then it is a matter of playing on.
local function toGo(account: CounterModel.View?, item: Item): number?
	local currency = Catalogue.CURRENCIES[item.currency or ""]
	if not account or not account.coins or not item.price or not (currency and currency.earned) then
		return nil
	end
	local short = item.price - (account.coins[item.currency :: string] or 0)
	return if short > 0 then short else nil
end

-- What everybody has without buying anything, first in the lists of skins.
local function plainCard(account: CounterModel.View?, tab: string, weapon: string, on: boolean): Card
	local worn = account ~= nil and (if tab == "Body" then account.body else account.looks[weapon] or PLAIN) == PLAIN
	local state: State = if worn then "Worn" else "Yours"
	return { id = PLAIN, title = if tab == "Body" then "Recruit" else "As forged", note = state, state = state, epic = false, on = on }
end

local ROBUX = utf8.char(0xE002) -- Roblox's own sign for it, in every one of its fonts
local function packCards(account: CounterModel.View?, prices: { [string]: number }): { Card }
	local cards: { Card } = {}
	for _, pack in Catalogue.PACKS do
		local open = account ~= nil and CounterModel.sells(account, pack) == nil
		local premium = not (Catalogue.CURRENCIES[pack.currency] and Catalogue.CURRENCIES[pack.currency].earned)
		local state: State = if open then "Within" else "Closed"
		table.insert(cards, { id = pack.id, title = `{ShopModel.number(pack.coins)} {SHORT[pack.currency] or pack.currency}`, note = if not open then "Not for sale yet" elseif prices[pack.id] then `{ROBUX}{ShopModel.number(prices[pack.id])}` else "", state = state, epic = premium, on = false })
	end
	return cards
end

-- The three that are carried, with this one at a place; whatever stood there takes the place it had.
function ShopModel.carry(loadout: { string }, id: string, place: number): { string }
	local list = table.clone(loadout)
	local had = table.find(list, id)
	if had then
		list[had] = list[place]
	end
	list[place] = id
	return list
end

local function wheel(emotes: { string }, id: string): { string }
	local list = table.clone(emotes)
	local at = table.find(list, id)
	if at then
		table.remove(list, at)
	else
		table.insert(list, id)
	end
	return list
end

-- Which card is chosen: the last one here, else what is worn, else the first.
local function chosenOf(self: ShopModel, cards: { Card }): Card?
	local last, worn = self.chosen[key(self)], nil :: Card?
	for _, card in cards do
		if card.id == last then
			return card
		end
		worn = if not worn and card.state == "Worn" then card else worn
	end
	return worn or cards[1]
end

local function cardsOf(self: ShopModel): { Card }
	local account, tab = self.account, self.tab
	if tab == "Coins" then
		return packCards(account, self.prices)
	end
	local cards: { Card } = {}
	local next_: Card?, least: number? = nil, nil
	if tab == "Body" or tab == "Look" then
		table.insert(cards, plainCard(account, tab, self.weapon, false))
	end
	for _, item in ready(tab, if tab == "Look" then self.weapon else nil) do
		if #cards < ShopModel.CARDS then
			local state = stateOf(account, item)
			local card: Card = { id = item.id, title = item.title, note = noteOf(item, state), state = state, epic = item.tier == "Epic", on = false }
			table.insert(cards, card)
			local short = if state == "Beyond" then toGo(account, item) else nil
			if short and (not least or short < least) then
				next_, least = card, short
			end
		end
	end
	-- What comes next says how far it is; its price is on the panel. All the others say what they cost.
	if next_ and least then
		next_.note = `{ShopModel.number(least)} more to go`
	end
	return cards
end

-- For tabs on which there is nothing to buy yet.
local EMPTY: { [string]: string } = { Emote = "No gestures yet. They are being practised.", Body = "Others are still being dressed.", Look = "Others are still being forged." }
-- What is wrong, short enough for the line under the stage; the whole sentence (CounterModel.NOTICES) stands on the panel.
local BRIEF: { [string]: string } = { loading = "Fetching your things ...", silent = "The shop cannot write right now.", closed = "This server is out of date.", unsaved = "Nothing can be saved here." }
local EARNED = "Earned by playing: waves, matches, the tasks of the day."

local function sourceOf(item: Item): string
	local currency = Catalogue.CURRENCIES[item.currency or ""]
	return if not currency then "" elseif currency.earned then `{currency.title}. {EARNED}` else `{currency.title}.`
end

-- resting: the player is in no match that has begun.
local function actionsOf(self: ShopModel, card: Card, resting: boolean): ({ Action }, string)
	local account = self.account
	local out: { Action } = {}
	local why = ""
	local function add(text: string, press: Press, can: boolean, loud: boolean, on: boolean)
		table.insert(out, { text = text, press = press, can = can, loud = loud, on = on })
	end
	if not account then
		return out, why
	end
	-- on: it is so already
	local function offer(text: string, ask: Ask, loud: boolean, on: boolean?): string?
		local no = CounterModel.can(account, ask, resting)
		local press: Press = if ask.kind == "buy" then { kind = "sure", ask = ask, pack = nil } else { kind = "ask", ask = ask, pack = nil }
		add(text, press, no == nil and not on and self.asking == nil, loud and not on, on == true)
		return no
	end
	local tab, item = self.tab, Catalogue.item(card.id)
	local slot = if tab == "Body" then "Body" else self.weapon
	if tab == "Coins" then
		local pack: Catalogue.Pack? = nil
		for _, one in Catalogue.PACKS do
			pack = if one.id == card.id then one else pack
		end
		local open = pack ~= nil and CounterModel.sells(account, pack) == nil
		if open then
			add("Buy", { kind = "pay", ask = nil, pack = pack }, true, true, false)
		end
		return out, why
	elseif item and not CounterModel.owns(account, item) then
		local price, currency = item.price :: number, item.currency :: string
		local no = offer(`Buy for {ShopModel.number(price)}`, { kind = "buy", item = item.id, seen = price }, true)
		if no == "coins" then
			local short = toGo(account, item)
			why = if short then `{ShopModel.number(short)} more {coinsOf(currency)} to go.`
				else `{ShopModel.number(price - (if account.coins then account.coins[currency] or 0 else 0))} {coinsOf(currency)} short.`
		elseif no then
			why = CounterModel.REASONS[no] or ""
		end
	elseif tab == "Body" or tab == "Look" then
		if card.state == "Worn" and card.id ~= PLAIN then
			offer("Take off", { kind = "wear", slot = slot, item = PLAIN }, false)
		else
			offer(if card.state == "Worn" then "Worn" else "Wear", { kind = "wear", slot = slot, item = card.id }, true, card.state == "Worn")
		end
	elseif tab == "Emote" then
		offer(if card.state == "Worn" then "Off the wheel" else "On the wheel", { kind = "wheel", items = wheel(account.emotes, card.id) }, card.state ~= "Worn")
	end
	if tab == "Weapon" and item then
		-- also one that is not owned: where all are open it is used
		for place = 1, CounterModel.CARRIED do
			local on = account.loadout[place] == item.id
			local no = offer(if place == 1 then "In hand" else `Place {place}`, { kind = "carry", items = ShopModel.carry(account.loadout, item.id, place) }, false, on)
			why = if no and why == "" then CounterModel.REASONS[no] or "" else why
		end
	end
	return out, why
end

local function tasksOf(account: CounterModel.View?): { Task }
	local out: { Task } = {}
	for _, t in if account then account.tasks else {} do
		local over = t.count >= t.goal
		table.insert(out, { title = t.title, note = if over then "Done" else `{t.count} of {t.goal}`, share = math.clamp(t.count / math.max(1, t.goal), 0, 1), done = over })
	end
	return out
end

function ShopModel.view(self: ShopModel, resting: boolean, now: number): View
	local account = self.account
	local tabs: { Tab }, weapons: { Tab } = {}, {}
	for _, tab in ShopModel.TABS do
		table.insert(tabs, { id = tab.id, title = tab.title, on = tab.id == self.tab })
	end
	if self.tab == "Look" then
		for _, weapon in ready("Weapon") do
			table.insert(weapons, { id = weapon.id, title = weapon.title, on = weapon.id == self.weapon })
		end
	end
	local purses: { Purse }? = nil
	local coins = if account then account.coins else nil
	if coins then
		local list: { Purse } = {}
		for _, id in { "Arena", "Premium" } do
			local currency = Catalogue.CURRENCIES[id]
			table.insert(list, { title = SHORT[id], amount = ShopModel.number(coins[id] or 0), earned = currency.earned })
		end
		purses = list
	end
	local cards = cardsOf(self)
	local card = chosenOf(self, cards)
	local notice = if account then CounterModel.NOTICES[account.state] or "" else CounterModel.NOTICES.loading
	local brief = if notice ~= "" then BRIEF[if account then account.state else "loading"] or "" else ""
	local view: View = {
		tabs = tabs, weapons = weapons, purses = purses, notice = notice, brief = brief, cards = cards, empty = "", banner = "", instead = "",
		title = "", tier = "", epic = false, about = "", source = "", actions = {}, sure = nil, said = "", grave = false,
		waits = self.asking ~= nil, tasks = if self.tab == "Coins" then tasksOf(account) else {},
	}
	if now - self.saidAt < SAYS then
		view.said, view.grave = self.said, self.grave
	end
	if #cards == 0 or (#cards == 1 and card and card.id == PLAIN) then
		view.empty = EMPTY[self.tab] or ""
	end
	if not card then
		return view
	end
	card.on = true
	local item = Catalogue.item(card.id)
	view.title, view.epic = card.title, card.epic
	if self.tab == "Coins" then
		view.about = if card.epic then "Premium Coins are for Epic characters and weapon skins." else "Arena Coins are for Basic skins, weapons and gestures. They can all be earned by playing."
		local sold = false
		for _, one in cards do
			sold = sold or one.state ~= "Closed"
		end
		if not sold then
			view.banner, view.instead = "Coins cannot be bought yet", "Arena Coins are earned: waves, matches, the tasks of the day."
		end
	elseif item then
		view.tier, view.about = item.tier, item.about
		if not account or not CounterModel.owns(account, item) then
			-- Counter.step: against other players everybody has all weapons, so that no coins can win there
			view.source = if item.kind == "Weapon" then "Lent to everybody in fights against players. For Endless runs it has to be yours." else sourceOf(item)
		end
	else
		view.about = if self.tab == "Body" then "Nobody's champion yet." else "Nothing on it that does not have to be there."
	end
	local why
	view.actions, why = actionsOf(self, card, resting)
	if view.said == "" then
		view.said, view.grave = if why ~= "" then why else notice, false
	end
	if self.asking then
		view.said, view.grave = "One moment ...", false
	end
	local sure = self.sure
	if sure and sure.kind == "buy" and item and item.id == sure.item and account and coins then
		local price, currency = item.price :: number, item.currency :: string
		local have = coins[currency] or 0
		view.sure = { title = `Buy {item.title}?`, below = `{ShopModel.number(price)} {coinsOf(currency)}. You keep {ShopModel.number(have - price)}.` }
		view.said = ""
		view.actions = {
			-- not where the button was that asked: a finger that comes down twice buys nothing
			{ text = "Not now", press = { kind = "leave", ask = nil, pack = nil }, can = true, loud = false, on = false },
			{ text = "Buy it", press = { kind = "ask", ask = sure, pack = nil }, can = self.asking == nil and CounterModel.can(account, sure, resting) == nil, loud = true, on = false },
		}
	end
	return view
end

-- What stands on the stage now: what is chosen, on what the player wears. held: whether a weapon skin is to be seen in the hand.
function ShopModel.shown(self: ShopModel, held: boolean): Shown
	local account, tab = self.account, self.tab
	local card = chosenOf(self, cardsOf(self))
	local function worn(id: string?): string?
		return if id and id ~= PLAIN then id else nil
	end
	local weapon = if tab == "Look" then self.weapon elseif tab == "Weapon" and card then card.id elseif account then account.loadout[1] or "Longsword" else "Longsword"
	return {
		skin = if tab == "Body" and card then worn(card.id) elseif account then worn(account.body) else nil,
		weapon = weapon, look = if tab == "Look" and card then worn(card.id) elseif account then worn(account.looks[weapon]) else nil,
		near = tab == "Look" and not held, epic = card ~= nil and card.epic and tab ~= "Coins",
	}
end

return ShopModel
