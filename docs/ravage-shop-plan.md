# Ravage Arena: shop, skins, emotes. Audit and plan

The user's mission of 2026-12-26 (word for word: `backups/mission-shop-and-cosmetics.md` in the main checkout), planned on `ra/shop` from `71ef976`. Nothing of it is built.
`ravage-modes-plan.md` 8.2 says "no currency"; the mission is the later word and counts. Facts about Roblox were looked up on 2026-12-27; [1] to [9] name the sources at the end.

**In short.** The body that can be hit stays the same, cell for cell. A skin repaints it and hangs ornaments on it that only the screens draw; an ornament goes as soon as a cell under it is
wounded. Weapons already keep model and hit boxes apart. No large change to body or network code is needed: `Kit.get` gets a second argument, the network two short fields. A purchase exists
only once the data store has it, so there is nothing to roll back.

## 1. What is there
| part | where | for the shop |
|---|---|---|
| body: cells painted from a palette | `VoxelCore/Kit`, `Kits/Player` (1493 cells, 134 boxes) | can be repainted. Toughness and plates sit in the palette: a skin's paints may have neither |
| drawing: merged boxes on one carrier for each bone, named `V_x_y_z` after their cells | `VoxelView`, `ClientWorld` | ornaments hang on the same carriers; the names say which cells a severed piece holds |
| severed pieces, corpses, dropped weapons | server parts, replicated by the engine; `Replicator.mark`, `Pieces` | coloured from the server's grid, so the server needs the skin's paint too |
| spawning | `Arena.spawn` takes a finished `kit`; `PlayerBinding` has one `loadout` for all | loadout and skin become functions of the player |
| weapon | look: `WeaponModels/*`, 12 to 30 parts. Hits: `Weapons.boxes` | **checked: apart.** `I_Weapons_Test` keeps the boxes inside the visible blade. `VoxelNet/Giant` tells the parts of the growing hammer apart by where they lie: every hammer skin keeps head, collar, hand and one haft |
| trail, sparks, ring, wave, dash | constants in `CombatFeel.trailFor`, `CombatEffects`, `CombatWaves`; pooled, client only | read from a table by look |
| menu; what somebody did; saving | `MenuModel` (pure) + `CombatMenu`, `Look`; `Tally`, `Session.finish`; `Modes/Records` (`UpdateAsync` on top of what is there, retries, stand-in for tests) | same split for the shop; coins are worked out there; pattern for the account. Saving was never tried on a real server |
| Blender to data modules | `charkit/voxparts`, `export_kit.py`, `weaponkit.py`, `export_weapon.py`; nothing uploaded | ornaments have the form of weapon parts |

Not there: currency, account, inventory, shop, skins, emotes, products, `ProcessReceipt`. Roblox's own emotes are switched off (`CombatClient`), its own shop is not: it lists passes and
listed products in the game's menu by default [6].

**"Every existing weapon"** is the seven with a model that a hand holds. Longsword, Katana, Hammer first (9 skins). Gladius, TwinBlades, Spear, Cleaver (12 more) are opponents' weapons:
guard numbers borrowed, no ultimate, the Cleaver does 200 damage. Each comes into the shop together with its skins once it is fit for a player (part 5).

## 2. How skins work
### Decision
1. **Cells stay.** Same cells, bones, regions, toughness as `Kits/Player`; every cell may get another paint. Cut flesh has one colour for all.
2. **Ornaments are parts, not cells.** Block, Wedge or Cylinder in the space of the kit (I-pose), one bone each, with the list `on` of the body cells they lie on (an ornament on an ornament
   takes over its cells). Only clients build them, without collision, touch or query.
3. **An ornament goes as soon as one cell under it is gone, wounded or cracked**: the list of changed cells that `ClientWorld.body` hands to the view anyway. It flies off as a small client
   piece (at most 12 at once, 8 s, the last half second fading; anchored when at rest) or bursts into chips. No wound is ever covered, and a skin comes apart like armour in a fight. None covers more than about 4 x 4 cells, or one blow would
   strip a whole chest.
4. `kit.name` stays `"Player"`: movement, HUD and watching ask for it.

**Why not** real extra cells: more to hit, blows land earlier, blades stick, more server pieces; a worse body for money. A kit of its own for each skin: ten different bodies to hit, and to
balance. Ornament cells drawn by the client: merging costs more than parts, no slopes or rounds, a finer second grid is about 1 MB a body. MeshParts on the bones: uploads to the user's
account, cannot come apart, breaks "the data module is the import".
### Rules for ornaments (checked by the exporter and a test)
- A blade can pass through a crest and hit nothing: that is the price. So they stay near the body. Beyond its cells: arms, legs, trunk 1 cell (0.2 studs); hands and forearms half a cell,
  because wind-ups are read there; shoulders 2, never above the chin; above the head 4; cloth behind 2 deep, not below the knee, not wider than the shoulders. An Epic may have **one** sign
  that stands out 4, up or back, behind the line of the shoulders, so that it covers neither arms nor face.
- Colour: at least 20 from the wound (CIEDE2000, `Arena/measure_wounds.py`, worst light of all four arenas); Neon by its colour on the screen, at least 40 from the wound and 10 from the trap signs (CIE 1976, `Framework/README.md`). Today's player is no model: skin 14, scarf 13. Copper, tan
  leather and glowing red fail (7 to 15); dark leather, steel, violet, cyan, sulphur pass.
- Neon only on Epics, at most 12 small parts, weakest channel near 0 and strongest 170 to 200, else Roblox shows it white (seen in Studio; Daybreak is meant to be so). Nothing that looks like an opponent's plate and is not one, and nobody's sign: no crimson hood, beaked mask, black bell helm, green tower helm,
  ivory and gold with half a cape.
- **It must be recognised from behind.** The camera stands there; a skin that is only good from the front is not worth owning.
### Format (generated, never edited by hand)
```lua
-- VoxelCore/Looks/IronVanguard.luau; for weapons VoxelCore/WeaponLooks/<Id>.luau = { id, weapon = "Hammer", parts = as in WeaponModels }
return { id = "IronVanguard", kit = "Player",
	palette = { { 136, 142, 150, "Metal" }, ... }, -- four fields only
	paint = { 12, 1, 5, 3, ... }, -- count, paint: over the filled cells of the kit in its order
	dress = { { name = "Crest1", bone = "Head", shape = "Wedge", size = { ... }, cf = { ... }, color = { ... }, material = "Fabric", on = { 5021, 3, ... } }, ... } } -- on: first cell, count
```
A cell is named by its number in the kit: `x + 19 * (y + 30 * z)`, from 0, air counted too. `size` and `cf` are studs, measured from the lowest corner of the kit; it faces -Z, its left arm is at low x.
`VoxelCore/Dress` (pure) turns it into `Kit.get("Player", skin)`: the same kit with other paint, kept once made. An unknown id gives the plain body, never an error.
`VoxelNet/Adorn` builds, removes and re-hangs ornaments, inside the view's model, so that `CombatVeil` fades them along with the own body.
### How the screens learn of it
`Protocol` goes from 7 to 8: `Spawn` gets `skin` and `look` (of the weapon in hand), `Equipped` gets `look`; one byte each when empty. Ids travel spelled out until the collection stands; then they are added to `WORDS` (117 of 254 used). A look belongs to a
**place** of the loadout: whoever picks up a foreign Longsword carries it as it looks.
| case | what happens |
|---|---|
| lost arm, corpse | the server's piece has the right colours by itself, and one more attribute, `Skin`. Once it is complete (`Pieces` waits for that) the client reads its `V_` names and hangs those ornaments on it whose cells are all in it. They sit in a folder of their own, never inside the piece (its parts are counted), and go with it. Until it arrives they hang on the drawing of `Remains` |
| dropped weapon, death, spectating | nothing special: built by the server with its look; the same fighters, the same pieces |
| coming back, new round, `mend` between waves; joining late | a new body takes what is worn now, whole again; `Spawn` has the cells that are left, so what should be gone is not built |
| change of skin | in hall and lobby at once (a new body, at most every 2 s); in a match with the next body, and the shop says so |

**Not proven:** client parts welded to pieces that the server simulates. If they jitter, they follow by CFrame for the nearest six pieces; if that fails too, ornaments fly off at the cut.
The first skin decides it.
### Budgets
Repainted whole body at most 160 boxes. Ornaments: Basic 30, Epic 60. So 190 and 220 parts (the Brute has 228 today). Emitters: Basic none, Epic two with 12 particles a second, off beyond 60
studs, as are ornaments if it is needed. Eight Epics in Free For All are 1760 parts instead of 1070. Frame times of clients have never been measured on a quiet machine: that is done with the
first skin eight times, **before** the others are made.
### Epic effects
One table `VoxelNet/Styles`, by look, read by `CombatFeel`, `CombatEffects` and `CombatWaves` instead of their constants. **Built with Daybreak, the pattern for the others:** `trail`, `sparks`, `wave`
and `rays`, each only colours. An entry cannot say how large, how long, how many or where: that is the same for every look, so who is attacked sees the same trail and the same wave.
Since PhantomEdge and Worldbreaker an entry may also share out differently what there is, but never have more of it:

| field | what it is | bound |
|---|---|---|
| `lines` | one for each stripe of `trail`: its share of the width, and how clear it is by age | together as wide as the usual trail, never covering more, gone when that is gone; the tip, which shows how far the weapon cuts, as easy to see |
| `flash` | colour of the flash where two weapons clash and where an ultimate begins | as large and as short as ever; its light reaches 7 studs instead of 14, or the whole ground turns violet. A parry keeps the usual one: both must know it at once |
| `ghost` | colours of the images of FlashDash. They wear a pointed hood and go out from the feet upwards | no part is ever less clear than in a usual image, and all are gone after the same 0.32 s |
| `ground` | light in the cracks of the ground, where the weapon comes down | 0.38 s, as long as the flat ring of Titan; 3.8 studs of the 8 that the quake reaches, 1.2 at an ordinary blow, 4.2 at one of the giant hammer; under 10 % of that circle; none in the air, beyond 60 studs, on low graphics or a slow computer |
| `giant` | which parts of the head move outwards while the weapon is a giant's | 0.06 studs in its own size, sideways only; worked out when the size changes, not per frame; the boxes that hit know nothing of it |

- **PhantomEdge** is quiet: a violet line at either edge of the trail, next to nothing between them. The lines stay as they are for 60 % of their life and then go out. No warm light where it meets iron.
- **Worldbreaker** is heavy: its trail covers less than two thirds of the usual one, and only the rim shines. Where Smash comes down the ground cracks in green for a moment, with Titan farther.
  Swing goes over the ground and leaves nothing. While a hammer grows it draws no trail, whatever its look: it is only held up then, and what strikes is the ground. Titan's ring keeps its usual colour: it shows how far the quake reaches, which has to look the same with every hammer.
- **Left out:** small stones that circle the head of a giant Worldbreaker. They would have to be moved in every frame, and they would look as if they hit.
- **From 15 studs one knows at once which look it is.** The first Daybreak was pale gold and could not be told from bluish white. What tells a look is a full colour, not a bright one.
- `trail` is one to three stripes side by side, from the hand to the tip. Together they are exactly as wide as the usual trail. Daybreak: nearly white, gold, deep amber.
- Usual sparks are added to what is behind them, six times over, so they are white whatever their colour is. Sparks and rays of a style are laid on (`CombatEffects.SHINE`), as many and as large.
- What glows as a part (Neon) burns out to white in pale colours, so `ghost` and `ground` follow the rule for Neon in part 2. A trail with `lines` is laid on, not half light: violet on sand would be pink.
- `V_Styles_Test` paints every entry beside the usual colours on sand, stone, the floor of the Nexus and sky, with the engine's blending as documented. In CIE 1976 distances:

| rule | limit |
|---|---|
| some stripe differs from the usual trail, on each ground | 25 in the first third of its life, 15 up to half |
| each stripe (with `lines`: the tip) stands out from each ground, sparks and rays too | at least 0.8 times as well as the usual ones |
| brightness beside the usual trail | whole trail 0.85 to 1.2, one stripe 0.7 to 1.35; with `lines` only the upper limits, deep colours are darker |
| sparks and rays differ from usual ones, on each ground | 40 |
| distance from the colour of a wound | 30 |

- **To look at one:** in the server's window `CombatProbe:Invoke("wear", nil, "Daybreak")`, then `Invoke("still", nil, "Slash")`: every player strikes, and the picture stands at the end of the
  blow, the trail with the colours of its age. `Invoke("still", nil, "Clash")` shows only the effect of such a blow, 0.05 s old (or as old as the first number says); also "Sever", "ArmorBreak"
  and all other kinds in `Protocol.IMPACTS`. `Invoke("still")` lets it go on. A trail can be held for 15 s, the engine allows no more. It works for every look (`VoxelNet/Still`), in Studio only,
  and as well at eight pictures a second: until the moment comes the world runs in steps of 1/120 s, whatever a frame takes; then the trail is laid down in fixed pieces, each in the colour of its age.
- `rays`: eight short lines at a clash, a severed limb or broken armour, gone after 0.14 s, at most 1.5 studs long. Two emitters for the whole screen, however many fight. None beyond 60 studs,
  on graphics level 1 to 3, or below 35 frames a second. The colours stay on then: they cost nothing.
- An effect is shown beside the head and above the right shoulder, so that nobody's own body covers it; "Quake" on the ground beside the feet. An ultimate needs a full meter: `Invoke("charge")` first.
  The open plates of a giant Worldbreaker: Titan, then within 3 s `Invoke("still", 0.72, "Smash")`. `Invoke("still", 0.3, "FlashDash")` shows images, `Invoke("still", nil, "Smash")` the cracks of an ordinary blow.
- `V_Epics_Test` holds each of these fields to its bound, beside the same weapon as it always is.
- An Epic weapon look without an entry cannot become `ready` (`V_Catalogue_Test`).

 A weapon look keeps the outline of blade or head to 0.1 studs; it is free at guard, grip, pommel and haft.

## 3. The data
**Catalogue** `VoxelNet/Catalogue.luau`, shared, the only place with items and prices: `IronVanguard = { kind = "Body", tier = "Basic", currency = "Arena", price = 900, title = ..., about =
..., ready = true }`. Kinds: Body, Look (with `weapon`), Weapon, Emote. No price: everybody has it. `ready = false`: shown to nobody. Currencies and packs are tables beside it:
a third currency is one more line, and accounts keep coins by name. A pack without a `product` is "not available yet"; while `DECIDED` is false a test allows none to have one.

**Account** in the store `Accounts` (`AccountsStudio` in Studio; where nothing can be saved it lasts as long as the server, and the shop says so), key `User_<UserId>`, apart from `Records`:
```lua
{ version = 1, coins = { Arena = 640, Premium = 0 }, owned = { IronVanguard = <when> },
  worn = { body = "IronVanguard", looks = { Longsword = "Daybreak" }, loadout = { "Longsword", "Katana", "Hammer" }, emotes = { "Salute" } },
  receipts = { [PurchaseId] = { pack = "Premium600", currency = "Premium", coins = 600, at = <when> } }, done = { <ids of the last 60 changes> },
  day = { date = 20814, paid = { versus = 120 } }, marks = { ["Normal:5"] = true } }
```
What must change together is under one key [4]. It never holds the id of another user, so Roblox's deletion by `User_{UserId}` finds everything [8]. Unknown fields are kept, an older version
is raised when read, a newer one is not written to.

**Changes, not copies.** The server never writes back its picture of an account. It sends a change (`earn`, `buy`, `receipt`, `wear`) that is applied inside `UpdateAsync` to whatever stands
there, by the pure function `Shop/Account.apply` that also keeps the copy for the screen. So **no session lock is needed**: the lock in Roblox's sample [3] protects a whole picture that is
written back late, and we have none. Changes from two servers both count, and nobody waits at the door because a server crashed. For that each change has an id and is applied once, because a
call that failed may have been written all the same [4]. (`Records` lacks this, so a deed can count twice there; the same `done` list repairs it.)

One queue for each player, in order; retries after 2, 4, 8, 16, 30 s with chance in them [4]; coins are gathered for 6 s; at closing up to 25 of the 30 s. Two reads at joining and two writes
a match, with `Records`; a server may do 60 + 40 a player each minute, the game 300 + 20 a player for writes [2].
| something fails | what happens |
|---|---|
| the store does not answer at joining | they play with the free things; the shop shows no balance and sells nothing. Defaults are never written |
| at "buy" | tried for 8 s, then: "The shop cannot write right now." Item and coins change in the same write or not at all. If it had come through after all, the shop sells nothing until the account has been read again, and then shows both |
| coins of a match | kept and tried again while the server runs; at its end they can be lost, and that is logged |

**Receipts** in `Shop/Till`, the only place with `ProcessReceipt`. (`BindReceiptHandler` is the newer way [1] and one line away; the documented promises, and Roblox's check for sales outside
the game, speak of `ProcessReceipt`.) Product unknown: `NotProcessedYet` and a warning. Else one `UpdateAsync`: if `PurchaseId` is in `receipts` it is done; if not, coins and receipt are
entered in the same write. Only after it `PurchaseGranted`, and only then are the coins shown. So a receipt that comes again, or on two servers, adds nothing, and whoever leaves in the
middle still gets it. After "not yet" the receipt stays in the queue: the coins come as soon as the store answers, and Roblox's next call finds the receipt there.
- **The write fails right after paying:** tried again for two minutes (the callback may take its time [1]), then `NotProcessedYet`. Nothing was given, so nothing is taken back. Roblox asks
  again at the next purchase or the next joining, and what is not settled is not lost [1]. The player reads: "Paid. Your coins come as soon as the store answers."
- **Without a `ProcessReceipt` a purchase counts as settled and the coins are lost [1].** So products are made only after the version with the till has been published, and unlisted at first
  [6].
- Robux buys coins only: nothing random, no gifts, no trade. That keeps us clear of the rules on odds [7] and on price differences between regions [5]. Refunds: for products Roblox takes
  nothing back; since September 2026 it can tell a web address of our own [9]. Not built now; `receipts` keeps what is needed.

### Somebody who wants coins for nothing
Everything below runs against stand-ins; no real store has been written to. Tests without a file are in `V_Thief_Test`.

| what they do | what happens | test |
|---|---|---|
| two servers at once, coins for one item | the first write gets it, the second reads what is left: "coins" or "owned" | on two servers at once |
| the first gift on both servers | once | on two servers at once |
| leaves in the middle of a purchase and comes back elsewhere | price and item together, or neither | gone in the middle |
| the same receipt twice, at once, on two servers | coins once; every call hears "granted" | `V_Accounts`, "till" |
| the server dies after writing and before telling Roblox | Roblox asks the next server, which finds the receipt and pays nothing more | a server that dies |
| the store reports a failure but has written | known by its id, not paid again. **Was a hole:** sixty changes of clothes pushed the id out and 100 coins became 200. Clothes no longer take a place in `done` | a write that came through |
| the store answers late | tried for 8 s, then "silent"; both or neither show later | `V_Accounts`, `V_Thief` |
| the store never answers | after 60 s "silent", nothing more is sold, Roblox hears "not yet" after two minutes. **Was a fault:** the buyer waited for ever | a store that never answers |
| a full account | 116 kB with everything and 1000 receipts, room for some 37,000. If the store refuses it: nothing granted | an account with everything |
| words, debts, half coins or no numbers where coins are counted | the account is closed and left as it is, nothing is granted. **Was a fault:** a word there stopped the shop of the whole server | a broken account |
| a test player (id below zero) and the player of the same number | separate keys; nobody's id is written beside the data of a test player; Studio has a store of its own | a player of a test |
| all of it at random, 120 times, three servers | every coin was earned or paid for, every item paid | whatever two servers |

What remains: if the store fails one server for ten minutes while the same player is paid sixty times on another, an id can still fall out of the list. That is Arena Coins only; receipts are kept for ever. Accepted by the lead, and in `docs/combat-known-issues.md`.

## 4. What a client may ask, and what the page gets
The contract is **`VoxelNet/CounterModel.luau`** (as `SessionModel` is for the session): types, sentences, and `can`, the one rule for server and page. Items, prices, packs: `VoxelNet/Catalogue`.
A `RemoteEvent` `Shop` in `CombatNet`, both ways, with its own bucket (2 a second, 5 at once), charged before anything is read. Everything goes to the asker alone; others see of somebody
only what is in `Spawn`. **The first ask must be `{ kind = "account" }`**: before it the server sends this client nothing.

| ask (`FireServer`) | fields | the server checks (`can`) |
|---|---|---|
| `account` | | always allowed |
| `buy` | `item`, `seen` = the price shown | in the catalogue, ready, not yours, `seen` is today's price, no other purchase under way, enough coins (once more inside the write) |
| `wear` | `slot` = `"Body"` or a weapon, `item`; `""` takes it off | the slot exists, the item is yours or free and belongs there |
| `carry` | `items` = three weapons, the first in hand | three different ones; not in a match that has begun. A weapon that is not yours may be chosen: it is used where all are open, and a free one stands in for it in Endless |
| `wheel` | `items` = up to eight emotes | different ones, yours or free |

| message (`OnClientEvent`), one of | fields |
|---|---|
| `account` | `state` (`open`, or a key of `NOTICES`: `loading`, `silent`, `closed`, `unsaved`), `coins` by currency (**nil: not known, show none**), `owned` (id = true; what has no price is not in it, use `owns`), `body` (`""` = plain), `looks` (weapon = look), `loadout` (always three), `emotes`, `tasks` = list of `title, count, goal, coins`. Comes whole whenever something has changed, and before the answer that it belongs to |
| `answer` | `kind`, `item`, `slot` as asked, `why` = key of `REASONS`, nil: done. One to every `buy`, `wear`, `carry`, `wheel`. An ask of the wrong shape gets none; too many get one with `kind = ""`, `why = "slow"`, and then silence |
| `till` | coins for Robux: `word` = key of `TILL` (`granted`, `late`, `refused`), `pack`, `currency`, `coins` |
| `reward` | for the results and the HUD: `kind` (`Wave`, `Match`, `Gift`), `coins`, `lines` = list of `what` (key of `FOR`), `coins`; `why` = key of `NOTHING` or nil |

For the page: `Catalogue.ORDER` (show only `ready`), `CounterModel.owns`, `wears`, `can(view, ask, resting)`, `sells(view, pack)`. Confirm every purchase before asking. An answer can take 10 s
when the store is slow; `silent` then says so.
For a pack the client itself calls `PromptProductPurchase`; the till believes only the receipt. We never write a Robux price: `GetProductInfoAsync` on the client says what this player pays
(30 to 100 % of the base price, by region [5]). While the prices are not decided `sells` says `not ready` for all of them. Trying on is local and asks nobody. Playing an emote (`emote place`)
comes with step 6: nobody can hurt anybody then; stands, has both arms, does nothing else; every 2 s.

## 5. Arena Coins, and weapons that are for sale
**Aim: about 10 coins a minute for an average hand,** whatever is played, and more for whoever gets far. The numbers were set with an early measurement; what they give now stands below.

| source | coins |
|---|---|
| Endless, each wave cleared, for everybody in the run | 8 + wave (9, 10, 11 ... at most 28), 10 more for a great opponent; Easy x 0.8, Hard x 1.5 |
| Duel, played to its end | 12 each, the winner 8 more |
| Free For All | 4 a kill, 2 for help, 3 a minute for whoever has wounded somebody (a weaker hand has something as well), the winner 10 more |
| three tasks a day, the same for all ("take ten limbs", "parry eight blows", "clear wave six"); every one can be done alone; what is done is saved | 50 each, 50 for all three |
| marks, once: wave 5, 10, 15, 20 for each difficulty, to who had a part in the wave that reached it | 50, 100, 200, 300 |
| first time in the game | 150 |

**Against farming** (`Shop/Rewards`, all numbers at its top; it is given `Modes/Report` for each wave and each match, counted by the server):
- A wave pays only whoever felled or helped to fell somebody in it. Standing still pays nothing.
- **An opponent who never reaches anybody** is taken out after 60 s. Such a wave pays the part that has fallen (one of three lost: two thirds), but no mark, no great opponent and no "cleared
  wave". So standing where nobody comes earns nothing, and a bad corner does not cost a player the whole wave. It does happen: modes saw it in Twin Decks (27 December; repair is under way).
- A report pays once: each payment has an id made of server, match and wave.
- A match against players pays at most 10 a minute of fighting, 15 to who wins it, whatever was done in it: two friends who fell each other are no faster than those who play. Leaving it pays
  nothing; whoever stays is paid.
- In a duel each must have wounded the other, or nobody is paid. In Free For All the same victim counts three times. From the fourth match in a row against the same single player on: a third
  (remembered by the server, not saved). At most 600 a day from matches against players.

**What counts for the tasks and marks, and when** (`V_Deeds_Test`: the real session, courses, rewards and accounts, two servers, a bad store; a book beside it is kept by whoever does the deeds):

| question | answer | test |
|---|---|---|
| parry fifteen, fell twelve, clear twelve waves | each deed counts once; the coins come with the last one, never again | parry fifteen |
| one parry, also with two blades on the guard | the arena tells of it once | parry |
| which modes | parries, limbs and felled in all three; waves, monsters and great opponents are in Endless only. Nothing in the hall or between fights | in every mode |
| whoever leaves before the end | what they did counts when the wave or match is over, wherever they are by then | in every mode; half on one server |
| midnight (UTC, the same for all servers) | a wave or match counts for the day on which it ends. The new tasks begin at zero | at midnight |
| it ends before midnight and is written after it | counts for the day on which it ended. **Was a fault:** a match paid with a limit for the day turned the account to the new day, and the tasks behind it fell away: 50 to 200 coins that the screen had shown were gone | just before midnight |
| the page at midnight | gets the new tasks by itself. **Was a fault:** it showed yesterday's until something else changed | at midnight |
| half on one server, half on the next | a whole, paid once, also if a write is late, runs twice or says it failed | half on one server |
| marks | once for each difficulty, whatever server | a mark is paid once |
| all of it at random, 16 lives with 8 midnights, the store bad 112 times | store and book agree, to the coin | whatever modes |

What remains: if one server cannot write over midnight while the player has already earned something of the new day on another, the late deeds count for no day (coins of waves and matches are paid all the same). Lost, never double.
A screen can show "tasks 50" on two servers for one task; the next answer of the store puts the number right.

**What an average player gets** (`tools/coins.luau`; with the gift of 150, without tasks and marks; for each: as measured, and if a run ends where ai wants it to end):

| | Easy | Normal | Hard |
|---|---|---|---|
| half of the runs end by wave | 8 (aim 9) | 5 (aim 6) | 3 (aim 4) |
| Endless, coins an hour | 660, 670 | 710, 740 | 780, 860 |
| the first character, Arena Veteran (500) | 32, 31 min | 29, 28 min | 27, 24 min |
| Iron Vanguard (900) | 68, 67 min | 63, 61 min | 57, 52 min |
| all 11 Basic skins (6200) | 9.2, 9.0 h | 8.5, 8.1 h | 7.7, 7.1 h |
| one Epic skin | never | never | never |

- **An Epic skin cannot be earned, however long somebody plays.** Epics cost Premium Coins, and those come only for Robux: by the proposal 299 for a weapon skin, 549 for a character.
- The three tasks of a day bring up to 200 more. With all of them the Veteran is there after 11 to 14 minutes of play, so it lies well within a first evening.
- **How rough this is:** ai's stand-in "Average", alone, Longsword, 9 fights a wave, each fought by itself with a whole body on a ring without walls or traps, 27 December, `ra/ai` at 83b5a85.
  With 9 fights a wave the middle of a run lies anywhere between wave 3 and 9 on Easy, 2 and 5 on Normal, 2 and 4 on Hard; and a stand-in is no player. 60 s from the end of a run to the
  next first fight are a guess. New numbers go into the table at the top of the script.
- That is 11 to 14 coins a minute; about 10 were aimed at. Nothing has been changed for it. If it turns out too much, `Rewards.FIRST` 4 instead of 8 gives 480 to 520 an hour.

**The most in an hour** (no cap on Endless yet), for whoever never falls:

| a wave takes | Easy | Normal | Hard |
|---|---|---|---|
| 60 s | 1270 | 1610 | 2420 |
| 40 s | 1980 | 2510 | 3770 |
| 30 s | 2690 | 3410 | 5120 |
| 25 s | 3250 | 4120 | 6190 |

At least 6 s lie between two fights, and the fights of an average hand take 5 to 66 s, mostly 20 to 35, so 30 s a wave is a guess for a good hand, not a limit: a strong group could be faster, and nothing
but the 6 s stops it. From wave 20 on a wave on Hard pays 45 on average. No run of 120 waves has ever been seen; the first 15 waves on Hard give 409. Matches against players: at most 600 a
day, not faster than 15 a minute. On top 200 a day (tasks), and once for ever 150 and 650 for each difficulty. All 11 Basic skins cost 6200, so somebody who
never falls would have them in about two hours on Normal. There is no cap on Endless for now. **If one is wanted later,** it goes where that of matches is (`daily` in `Rewards.take`).

**Weapons.** Longsword, Katana and Hammer stay free for everybody. So that a bought weapon is another one and not a better one:
1. Everybody carries exactly three. A bought one takes a place, it never adds one.
2. For sale only when bouts of equal hands (`tools/ai/bouts`) give it 45 to 55 % against each free one, for all styles of play, and it beats the best free one in nothing (reach, damage,
   speed, stamina) without a cost elsewhere. Its guard is fitted like the first three. Damage 200 goes. Whether it gets an ultimate is decided with each. It can be tried in the hall before
   it is paid for.
3. Recommended: in Duel and Free For All **every** weapon on sale is open to everybody. Owning one counts in Endless only. Then money cannot win.

## 6. The collection
Names in brackets are the brief's. Their accent colours were measured against the wound: 21 and more, those that glow 30 and more. Effects read only what clients know anyway: kills in the
session, actions, the own meter.
### Basic characters (Arena Coins)
| id | home | what it is |
|---|---|---|
| IronVanguard | Colosseum | weathered steel, dark leather, off-white cloth. A crest from ear to ear in black and white that is seen from far behind; straps over the thighs. The soldier who came first |
| ArenaVeteran | Underground | nothing fits: one bandaged eye, grey hair tied up, half a round shield on the left shoulder blade, an olive sash, tips of broken blades along the belt, one for every fight. The cheapest, and proud of it |
| DuneStrider (Desert Raider) | Wasteland | a wide straw hat over an indigo cowl with goggles, a sand coat, blanket and gourd on the back, wrapped forearms. Tells of a long way |
| NexusWarden (Royal Guard) | Nexus | grey-white ceramic over a dark suit, a visor in one piece with a thin dark line, the back of a throne as a tall slab behind the head, shoulders like walls, one straight pale-blue line from its top down the back. Cold and orderly, the guard of a place without a king |
| Gaoler (Executioner) | Underground | an iron cage around a head in sackcloth, a plum-coloured coat, and on the back a brass key as long as the back, held by crossed chains. Renamed: the Executioner already is an opponent |
### Epic characters (Premium Coins)
| id | home | what it is | effect |
|---|---|---|---|
| BrimstoneTyrant (Infernal Warlord) | Wasteland | a crater that walks: basalt columns like a broken crown around the shoulders, ash-grey skin, sulphur-yellow cracks. No orange anywhere | thin yellow smoke from the crown; the cracks of a part go dark when it breaks off |
| EclipseRegent (Celestial Knight) | Nexus | midnight enamel with silver edges, a thin ring behind the head with three small moons. Not ivory: that is the Champion | the moons go round, and stand in line when the ultimate is ready (seen by its owner only) |
| HollowReaper (Void Reaper) | Nexus | a bone mask broken into shards that float before a dark head, strips of cloth down the back, violet light from inside | the shards close up while guarding; the strips leave short violet wisps in a roll |
| BloodSovereign | Colosseum | a fan of sword blades behind the neck like a peacock's tail, dark garnet and gunmetal, seven empty settings across the back | with every kill of the match a stone lights up in pale rose: everybody sees who is dangerous |
| Stormforged | Underground | white ceramic insulators rising from the shoulders, dark coils, green copper on the edges | every few seconds a cyan arc jumps between them; at a parry at once |
### The pattern of an Epic character: BrimstoneTyrant
**Shape.** A crater that walks. **In front**, which is what others see and what somebody pays for, one big thing: the rim gives way at the collar, and the breast is broken open from there
to the belly, between eight stones turned up towards the gap. It is widest at the top and more on its right side, because on guard and in the shop the left forearm lies before the
rest. The face is cracked stone: one slit, a leaning shard that parts it, a crack over the cheek. The head is the vent: seven basalt stones round it, open towards the front. **Behind** the
neck stands the rim, four stones, low in the middle, where the head goes back when a blow comes from the front, and on over the shoulders; the outer ones are cracked across, so a
blow takes half of one. Out of the tops stands white ash, because the owner sees it from above and because dark stone is lost in a dark arena.
Second matt colour: crusts of pale sulphur where the heat comes out. Ash-grey skin, burnt to stone at forearms and shins; the cloth behind torn into three strips.

**What glows**, twelve parts, `glow` rgb(200,130,0), on the screen 60 from a wound and 16 from the signs of the traps: four for the fissure, the vent (what its owner has before the eyes
all match), the slit of the eyes and the crack below it, two seams between the stones of the back, one crack on each forearm and one on the right shin. Never on skin, only between or on
stone.

**What it has besides its shape. Built** (`Adorn`, `CombatGlow`, `Styles.bodies`, `V_Glow_Test`), not yet seen in Studio. All five Epics use the same.

| | what | bound |
|---|---|---|
| 1 | **Going dark.** What shines on a skin and leaves the living body cools to `cold` and is Slate then, not Neon: struck off, on the drawing of a severed limb, on a body that dies. A body without its head goes dark as it begins to fold up. The engine's piece takes the place of the drawing in the middle of that, so its ornaments are dark from the first frame. This holds for every skin, with an entry or without | within 0.6 s, never brighter again: an arm that goes on shining looks alive, and somebody would strike at it |
| 2 | **Breathing.** What shines sinks to `low` and comes back, colour only. It says nothing about anybody: all bodies on a screen breathe together, by a clock that nothing else goes by | one breath in 4 s (never under 3), at most a fifth less light, no step over a fiftieth |
| 3 | **Smoke.** One emitter on the ornament that `smoke.on` names. Gone when that is gone, on no piece, not out of a head that this lens does not see | 8 thin flakes a second, 1.1 studs high (never over 1.5), at least 0.78 transparent |
| 4 | **Data.** `Styles.bodies.BrimstoneTyrant = { cold, low, smoke = { on = "Pool", color } }`: colours and names. A test refuses anything else, colours too near to a wound, and an `on` that the skin has not got. An Epic body without an entry cannot become `ready` (`V_Catalogue_Test`) | |
| 5 | `CombatVeil` clears what has gone dark like the rest of the body. **Built** by systems (1c1c414) | |

Beyond 60 studs, on graphics level 1 to 3 and below 35 frames a second nothing breathes and nothing smokes; what shines keeps its full light. The stage of the shop shows both, it uses the same code.

- **Why `low` is a colour and not a share.** Neon does not show the number in the file: the strongest channel burns out and stays full while the others sink. Four fifths of the gold (200, 130, 0) are
  orange on the screen, (255, 153, 0), 18 from a wound. `low` (133, 123, 0) is nine tenths of the gold *on the screen*, and on the whole way there no nearer than 51 to a wound, 16 to a trap sign (16 at full light, 22 in the middle and at the lowest).
  If the colour of a glow changes, its `low` has to change too; the test says so (at least 40 and 10, the numbers of `Arena/measure_wounds.py`).
- **Cost of six such bodies at once**, all near: no part more than without effects, 72 that shine; 612 colours set a second, in ten bursts of at most 72; six emitters with at most 48 particles
  together. Script: 0.11 ms a frame on average in the local runner, where setting a property costs far more than in the engine; a phone's frame has 16.7 ms at 60 frames a second. **Not measured:** a real
  phone, and what the particles cost its graphics chip. That needs a device.
- **To look at it:** `CombatProbe:Invoke("wear", "BrimstoneTyrant")`, or `Invoke("model", 6, "BrimstoneTyrant")` for one that stands there; then `Invoke("cut", id, "LeftUpperArm")` and watch the arm.

Destruction, combat and animation have nothing to do: cells, bones and hit boxes are those of every player. The other four need the same door: moons and shards that move (`place` of a
named ornament besides its colour), a stone that lights up with a kill, an arc between two of them. `Adorn` gets a `place(name, offset)` with the next one, instead of something for each skin.

### Weapon skins, first the player's three
| weapon | Basic | Basic | Epic and its effect |
|---|---|---|---|
| Longsword | ForgedSteel: dark hammered steel, straight black guard | WornWarrior: rag-bound grip, one quillon broken off, dull edge | **Daybreak** (Solar Executioner): a blade split along its middle by pale gold light, a guard of eight rays. Trail from white to pale gold, a short crown of rays at a heavy hit; AirSlash is a rising sun's edge |
| Katana | Traditional: a guard like a clover leaf in black lacquer, a bent grip of white ray skin, one pale waving line along the edge | CrimsonEdge: dark red lacquer, pale edge; no round guard, but a bow of black iron before the knuckles | **PhantomEdge**: a pane as pale as ice, dark smoke between two violet lines in it; the guard is an open hood with light and no face inside, the pommel goes out in smoke. The trail hangs in two thin violet lines; the images of FlashDash wear hoods and fade from the feet up |
| Hammer | Ironbreaker: an anvil with horn, waist and foot, a chain round the haft | Stonecrusher: a hewn pale block in iron bands, tied to a crooked branch, a stone at its other end | **Worldbreaker**: a dark globe in four claws, its crust broken into plates with green light beneath; two talons hold the haft, and the claw at its other end is still empty. With Titan the plates move apart; its blow leaves shining cracks in the ground for a moment (0.38 s). No stones circle it, see Epic effects |

Later, each with its weapon: Gladius (LegionIssue, BoneGrip, **Laurels**: gold leaves fly where it hits), TwinBlades (RopeBound, Jade, **TwoMoons**: one dark, one pale, two crescents as
trails), Spear (Pennant, Harpoon, **LightningRod**: an arc runs along it at a thrust), Cleaver (Butcher, ShipIron, **LastWord**: a falling blade in its frame, one white line downwards).

## 7. Prices: a proposal, the user decides
| | price | thinking |
|---|---|---|
| Basic weapon skin; emote | 300 to 400; 200 to 300 Arena | half an hour of play or less |
| Basic character | Veteran 500, the others 800 to 1000 Arena | an hour to an hour and a half |
| standard weapon | 1000 Arena | later than the first skins, and never needed |
| Epic weapon skin, Epic character | 300, 600 Premium | exactly the first and the second pack: nobody has to buy more than they need |
| Premium packs | 300 = 299 Robux, 600 = 549, 1300 = 1099, 2800 = 2199 | about one Robux a coin, up to a fifth less in the large ones |
| Arena packs | 600 = 99 Robux, 1500 = 229, 4000 = 549 | a Basic skin for about 145 Robux: saves time, buys nothing that cannot be earned |

One price and one currency for each item, no countdowns, no rotating offers. Single cosmetics straight for Robux: not at the start (each would be a product of its own, or a pass, which
Roblox's shop always lists [6]).

## 8. Emotes
First five, on a small wheel for keys, pad and touch: **Salute** (blade before the brow; free), **Bow**, **PlantBlade** (weapon in the ground, hands on it),
**ComeOn** (beckons), **Triumph** (weapon up, turns to the stands).
- Our own clips like all movement (`Assets/Blender/Animation/clips/emote.py`, a set `Emote`), nothing uploaded. 1.5 to 3 s, one version for Longsword and Katana, one for the Hammer, one for
  empty hands. Refused with a lost arm or leg.
- **Only when nobody can be hurt**: hall, lobby, rest between waves (away from traps), before "Fight", after the end. The server poses the body that is hit; a gesture that only the screens
  know would leave it standing elsewhere. `Pose.rested` already works this way. Any step, blow or guard ends it at once. Wire: one small message `emote` (who, which, when). In a fight only
  later, as an action of `CombatState`.

## 9. Order of work
| step | what | who |
|---|---|---|
| 1a | format, `Dress`, `Kit.get(name, skin)`, `Adorn`, the fields in `Protocol`, a sample skin of five blocks written by hand; tests. **Built**: `Looks/Sample`, `WeaponLooks/SampleSword`, `V_Dress`, `V_Adorn`, `V_Wear`. To look at it in Studio: `CombatProbe:Invoke("wear", "Sample", "SampleSword")` and `Invoke("model", 6, "Sample")`, then `Invoke("cut", id, bone)`. The sample goes with 1b | shop |
| 1b | `Framework/dresskit.py` (repaint, ornaments, check of all rules, report, picture from behind) and **IronVanguard** | modeller |
| 1c | **Daybreak** for the Longsword; `Styles` with trail, sparks, rays and AirSlash. **Built**, the second time with full colours: `V_Styles`. Not `ready` before it has been seen in Studio | modeller; shop |
| **gate** | in Studio: whole, struck, arm off, arm on the ground, dead, watched, back; two clients; eight of them, frame time | lead looks, shop measures |
| 2 | `Catalogue`, `Account`, `Accounts`, `Till`, all against stand-ins. **Built**: `V_Catalogue`, `V_Account`, `V_Accounts` | shop |
| 2 | `Rewards` (from the report that `Session` gives for each wave and match), `Counter` (the asks), `CounterModel` (what the page needs), `Shop` (joins them to `CombatServer`; `Shop.open` is the first thing the server does). **Built**: `V_Rewards`, `V_Counter`, `V_Shop`; with real clients: `MatchSession`, parts `run`, `shop`, `duel` | shop, modes |
| 3 | shop page: five categories, cards with tier, state and price, a stage to try on, every purchase confirmed, inventory, coins in the results | systems (`ShopModel`, `CombatShop`) |
| 4 | the other 4 Basic characters and 6 Basic weapon skins. **On sale since 27 December** (`READY` in `Catalogue`): all five Basic characters; for the Longsword Forged Steel and Worn Warrior | modeller |
| 5 | Epics one by one, each seen in all four arenas: PhantomEdge, Worldbreaker, then the characters | modeller; shop (effects) |
| 6 | five emotes | animation; shop |
| 7 | products, one real purchase, saving across servers | user, lead |
| 8 | the other weapons, each with guard, balance and three skins | combat, animation, modeller |

**The stage to try on** stands in the world before the camera, drawn by a second `ClientWorld` with its own folder: the same code as in a fight, so the preview cannot lie. It turns, strikes
and shows the ultimate. Not a `ViewportFrame`: no post-processing, and Neon at its lowest quality [6]; small ones only for pictures on the cards. Steps 4 to 6 begin only when the core of the
game is solid (the lead says so); the gate does not wait for that. Every step ends with a commit, an entry in `ravage-progress.md`, and a place saved by the lead.

**What the modeller needs to begin (1b):** `Kits/Player.luau` as a base that must not change, and from part 2 the rules, budgets and format. IronVanguard has everything that has to be
proven: a crest of 5 to 7 parts on different cells of the head, both shoulders, forearm guards (on the arm that is lost), straps over the thighs (they move), a short cloth behind. At most 30
ornaments and 160 boxes. Delivered: `Characters/Player/Skins/IronVanguard/build.py`, the `.blend`, the module, a report (boxes, ornaments, cells under each, smallest colour distance),
pictures from the front, from behind, from 40 studs, and beside all opponents.

## 10. Tests, and what only the user can do
**Tests** (local, with stand-ins for `MarketplaceService` and the data store; `V_*_Test`)
- Skins: cells, bones, regions, toughness as in the kit; the same twenty blows leave the same cells, status and pieces; no ornament without cells, beyond its limit or too near to the wound
  colour; it is gone after a wound in any one of its cells; outline of weapons, structure of hammers; an unknown id gives the plain body; the wire both ways.
- Account: the same change twice; two servers at once; a write that arrived although it failed; too few coins; the same item twice; odd data; a newer version.
- Till: the same receipt twice, on two servers, while the store fails, while the player leaves, with an unknown product. Nothing paid may stay away, nothing may come twice. Asks: wrong
  types, NaN, endless strings, foreign items, forbidden moments, a flood. Rewards: standing still gives 0; two friends farming get no more than play gives.
- Studio, two clients: the other's skin, the lost arm, the weapon on the ground, joining late, leaving and coming back; roll, block, parry, clash, ultimates and the loss of each limb with an
  Epic.

**Questions for the user**
1. In Duel and Free For All every weapon is open to everybody, and owning one counts only in Endless. Agreed?
2. Are the prices of part 7 right, above all what a pack costs in Robux? They can be changed any day.
3. Robux buys coins only, no single skins directly, at the start. Agreed?
4. May names of the brief change where they clash (Executioner to Gaoler, Solar Executioner to Daybreak)?

**What only the user can do, in this order.** Nothing of it before the shop page stands. Menus as the documentation named them on 27 December 2026; none of it has been tried by us.

| | what you do | how you see that it worked |
|---|---|---|
| 1 | **Decide the prices** in part 7: what an item costs in coins, and above all what a pack costs in Robux. Change any number you like | you have said yes to the table |
| 2 | **Publish the game.** Studio: File > Publish, name, icon, Save. It stays private: only you and those with edit rights can join until you release it | the game is listed at create.roblox.com under Creations |
| 3 | **Make a test copy** and let Studio save there. Studio: File > Publish As, as a new game with "Test" in its name. In that copy: File > Experience Settings > Security > Enable Studio Access to API Services, Save. Not in the real game: Roblox advises against it | press Play in the copy: the Output no longer says "[Accounts] nothing is saved here". Stop, press Play again: your coins are still the same |
| 4 | **Make the seven products** in the real game. Creations > the game > Monetization > Developer Products > Create developer product: icon (512 x 512 at most), name, description, category, price, Save Changes. Names and prices are in the table below. Leave them unlisted, and leave Managed Pricing off for now | seven products in that list, with the prices you decided |
| 5 | **Send us the seven numbers.** For each product: the "..." on its picture > Copy Asset ID. We enter them; you publish once more (File > Publish) | the shop shows a price at each pack and no longer "Not available yet" |
| 6 | **Buy a pack in Studio**, in the real game (products belong to one game, the test copy has none), with Play, not Team Test: there the till is said to hear nothing. The window should say that it is a test and costs nothing. **If it does not say so, cancel** | the shop says "Paid, but nothing can be saved here. Your coins come on the next server." and gives **no** coins. That is right: Studio may not save in the real game. It shows that the purchase reaches our till |
| 7 | **Buy one pack for real,** the smallest (600 Arena, 99 Robux by the proposal), in the published game in the Roblox app. This costs real Robux | the coins are there; leave, join again: still there, and only once. In Creations > the game > Configurations > Data stores manager > `Accounts` your key `User_<your number>` has one entry under `receipts`. If no coins come: do not buy again, tell us. Roblox asks the game again when you join |
| 8 | **Set up deletion,** so that Roblox carries out requests to delete a player's data by itself. Same place, tab RTBF Deletion > Create Template: Standard Key, Data Store `Accounts`, Key Pattern `User_{UserId}`, Scope `global`. The same again for `Records` | the sample in that window reads `Accounts` and `User_` with a number |

| product | coins | Robux (proposal) |
|---|---|---|
| Premium300, Premium600, Premium1300, Premium2800 | 300, 600, 1300, 2800 Premium | 299, 549, 1099, 2199 |
| Arena600, Arena1500, Arena4000 | 600, 1500, 4000 Arena | 99, 229, 549 |

Not certain: that Studio's purchase is free and reaches our till is what developers report in the forum; Roblox's own pages only call it "mocked". That is why step 7 exists. To release the
game to everybody is another matter, with its own questions (age rating, verified account), and not part of this list.

## Sources (create.roblox.com/docs unless named otherwise)
[1] reference/engine/classes/MarketplaceService (ProcessReceipt, BindReceiptHandler), production/monetization/developer-products. [2] cloud-services/data-stores, and there
error-codes-and-limits. [3] data-stores/player-data-purchasing. [4] data-stores/best-practices. [5] production/monetization/regional-pricing, managed-pricing. [6]
production/monetization/shop, reference/engine/classes/ViewportFrame. [7] production/monetization/paid-random-items. [8] data-stores/right-to-be-forgotten. [9]
cloud/webhooks/webhook-notifications (Transaction Refunded); Developer Forum, 23 September 2026.
