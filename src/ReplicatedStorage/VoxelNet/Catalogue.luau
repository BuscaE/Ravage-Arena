--!strict
-- Everything the shop knows of: items, currencies, packs of coins. The only place with prices, for the server and for the
-- screens; what a client says about a price is only ever compared with this. Pure.
--
-- An item is something to look at (Body, Look, Emote) or a weapon. Nothing here can say how hard, far or fast anything
-- strikes or how much it endures: there is no field for it, and V_Catalogue_Test keeps it so. What an item looks like is in
-- VoxelCore/Looks and WeaponLooks, by the same id.
--
-- Kept accounts name items by their id: an id is never given to something else, and never goes. To take an item out of the
-- shop, make it not ready.

export type Kind = "Body" | "Look" | "Weapon" | "Emote"
export type Item = {
	id: string, kind: Kind, tier: string, title: string, about: string,
	currency: string?, price: number?, -- nil: it is free
	weapon: string?, -- of a Look: whose
	ready: boolean, -- else it is shown to nobody, and nobody can buy or wear it
}
export type Currency = { title: string, earned: boolean } -- earned: by playing
export type Pack = { id: string, currency: string, coins: number, product: number?, proposal: number }

local Catalogue = {}

-- Accounts keep coins by these names, so another currency is another line here.
Catalogue.CURRENCIES = table.freeze({
	Arena = table.freeze({ title = "Arena Coins", earned = true }),
	Premium = table.freeze({ title = "Premium Coins", earned = false }),
}) :: { [string]: Currency }

-- NOT DECIDED: what coins cost in Robux is a proposal, and the owner of the game has the word. Until then DECIDED is false and
-- no pack has a product, so the shop shows them as not available yet and nobody can pay.
-- product: the id of the developer product, once the owner has made it. proposal: Robux; the game never shows it, because what
-- a player really pays is Roblox's to say (GetProductInfoAsync; it differs by region).
Catalogue.DECIDED = false
Catalogue.PACKS = table.freeze({
	{ id = "Premium300", currency = "Premium", coins = 300, product = nil, proposal = 299 },
	{ id = "Premium600", currency = "Premium", coins = 600, product = nil, proposal = 549 },
	{ id = "Premium1300", currency = "Premium", coins = 1300, product = nil, proposal = 1099 },
	{ id = "Premium2800", currency = "Premium", coins = 2800, product = nil, proposal = 2199 },
	{ id = "Arena600", currency = "Arena", coins = 600, product = nil, proposal = 99 },
	{ id = "Arena1500", currency = "Arena", coins = 1500, product = nil, proposal = 229 },
	{ id = "Arena4000", currency = "Arena", coins = 4000, product = nil, proposal = 549 },
} :: { Pack })

-- Prices in coins are a proposal too. Basic things cost Arena Coins, Epic ones Premium Coins.
local EPIC_BODY, EPIC_LOOK, WEAPON = 600, 300, 1000

-- What has been made and seen in the game, besides the three weapons that everybody has.
local READY: { [string]: boolean } = {
	ArenaVeteran = true, DuneStrider = true, Gaoler = true, IronVanguard = true, NexusWarden = true,
	ForgedSteel = true, WornWarrior = true, Daybreak = true,
	Traditional = true, CrimsonEdge = true, Ironbreaker = true, Stonecrusher = true, PhantomEdge = true, Worldbreaker = true,
}

local items: { [string]: Item }, order: { Item } = {}, {}
local function add(item: Item)
	assert(not items[item.id], `two items are called {item.id}`)
	items[item.id] = item
	table.insert(order, item)
	table.freeze(item)
end
local function basic(kind: Kind, id: string, price: number?, title: string, about: string, weapon: string?)
	add({ id = id, kind = kind, tier = "Basic", title = title, about = about, currency = if price then "Arena" else nil, price = price, weapon = weapon, ready = READY[id] == true })
end
-- An Epic one needs an effect of its own as well (Styles, for a weapon look): V_Catalogue_Test asks for it.
local function epic(kind: Kind, id: string, price: number, title: string, about: string, weapon: string?)
	add({ id = id, kind = kind, tier = "Epic", title = title, about = about, currency = "Premium", price = price, weapon = weapon, ready = READY[id] == true })
end

basic("Body", "ArenaVeteran", 500, "Arena Veteran", "Nothing fits, everything has been paid for.")
basic("Body", "DuneStrider", 800, "Dune Strider", "Has walked further than any of them, with less water.")
basic("Body", "IronVanguard", 900, "Iron Vanguard", "The soldier who came first, crest and all.")
basic("Body", "Gaoler", 900, "The Gaoler", "Has the keys. Has never used them to open anything.")
basic("Body", "NexusWarden", 1000, "Nexus Warden", "Guards a throne that nobody sits on.")
epic("Body", "BrimstoneTyrant", EPIC_BODY, "Brimstone Tyrant", "A crater that got up and walked. What breaks off goes dark.")
epic("Body", "EclipseRegent", EPIC_BODY, "Eclipse Regent", "Three moons go round behind the head, and stand in line when it is time.")
epic("Body", "HollowReaper", EPIC_BODY, "Hollow Reaper", "A mask in shards, and nobody behind it. It closes up on guard.")
epic("Body", "BloodSovereign", EPIC_BODY, "Blood Sovereign", "Seven empty settings across the back. Every kill of the match lights one.")
epic("Body", "Stormforged", EPIC_BODY, "Stormforged", "The arcs between the shoulders never quite stop.")

basic("Look", "ForgedSteel", 300, "Forged Steel", "Dark, hammered, honest.", "Longsword")
basic("Look", "WornWarrior", 300, "Worn Warrior", "One quillon gone, the grip in rags. It still cuts.", "Longsword")
epic("Look", "Daybreak", EPIC_LOOK, "Daybreak", "Split along its middle by the first light. Air Slash is the edge of a rising sun.", "Longsword")
basic("Look", "Traditional", 350, "Traditional", "Black lacquer, white ray skin, one pale line.", "Katana")
basic("Look", "CrimsonEdge", 400, "Crimson Edge", "Dark red lacquer, a pale edge, and iron before the knuckles.", "Katana")
epic("Look", "PhantomEdge", EPIC_LOOK, "Phantom Edge", "Smoke in glass. What Flash Dash leaves behind wears a hood.", "Katana")
basic("Look", "Ironbreaker", 350, "Ironbreaker", "An anvil on a haft, with the chain it was held by.", "Hammer")
basic("Look", "Stonecrusher", 400, "Stonecrusher", "A hewn block in iron bands.", "Hammer")
epic("Look", "Worldbreaker", EPIC_LOOK, "Worldbreaker", "A dark globe in four claws. With Titan its cracks open.", "Hammer")

basic("Look", "LegionIssue", 300, "Legion Issue", "One of ten thousand, and proud of it.", "Gladius")
basic("Look", "BoneGrip", 350, "Bone Grip", "Better not to ask whose.", "Gladius")
epic("Look", "Laurels", EPIC_LOOK, "Laurels", "Gold leaves fly where it strikes.", "Gladius")
basic("Look", "RopeBound", 300, "Rope Bound", "Two blades and not one honest buckle.", "TwinBlades")
basic("Look", "Jade", 400, "Jade", "Green stone, thin as a leaf.", "TwinBlades")
epic("Look", "TwoMoons", EPIC_LOOK, "Two Moons", "One dark, one pale, and two crescents behind them.", "TwinBlades")
basic("Look", "Pennant", 300, "Pennant", "A strip of cloth that says who is coming.", "Spear")
basic("Look", "Harpoon", 350, "Harpoon", "Made for something larger.", "Spear")
epic("Look", "LightningRod", EPIC_LOOK, "Lightning Rod", "An arc runs along it with every thrust.", "Spear")
basic("Look", "Butcher", 300, "Butcher", "Straight from the block.", "Cleaver")
basic("Look", "ShipIron", 350, "Ship Iron", "A piece of a hull, with the rivets.", "Cleaver")
epic("Look", "LastWord", EPIC_LOOK, "Last Word", "A falling blade in its frame, and one white line down.", "Cleaver")

-- The three that everybody has. The others come one by one, when bouts of equal hands show that each is another weapon and
-- not a better one (docs/ravage-shop-plan.md, part 5).
for _, one in { { "Longsword", "Cuts wide and comes back." }, { "Katana", "The quickest." }, { "Hammer", "Slow. Then not." } } do
	add({ id = one[1], kind = "Weapon", tier = "Basic", title = one[1], about = one[2], currency = nil, price = nil, weapon = nil, ready = true })
end
basic("Weapon", "Gladius", WEAPON, "Gladius", "Short, and closer than they like.")
basic("Weapon", "TwinBlades", WEAPON, "Twin Blades", "Two of them. One is always free.")
basic("Weapon", "Spear", WEAPON, "Spear", "Keeps them where they are.")
basic("Weapon", "Cleaver", WEAPON, "Cleaver", "One idea, very large.")

basic("Emote", "Salute", nil, "Salute", "The blade before the brow.")
basic("Emote", "Bow", 200, "Bow", "Before the fight, or after it.")
basic("Emote", "ComeOn", 250, "Come On", "You know what it means.")
basic("Emote", "PlantBlade", 300, "Plant Blade", "The weapon in the ground, both hands on it.")
basic("Emote", "Triumph", 300, "Triumph", "Weapon up, and turn to the stands.")

Catalogue.ITEMS = table.freeze(items)
Catalogue.ORDER = table.freeze(order) -- as the shop shows them, Basic before Epic of the same kind

-- An item that players can have; nil for anything else a client may send.
function Catalogue.item(id: unknown): Item?
	local item = if type(id) == "string" then items[id] else nil
	return if item and item.ready then item else nil
end

-- The pack that this developer product stands for.
function Catalogue.pack(product: unknown): Pack?
	for _, pack in Catalogue.PACKS do
		if pack.product ~= nil and pack.product == product then
			return pack
		end
	end
	return nil
end

return Catalogue
