--!strict
-- Takes what Roblox says has been paid for with Robux: the only place that knows ProcessReceipt. Roblox holds the money until
-- it hears PurchaseGranted, and that is said only when the coins and the receipt stand together in the player's account.
-- Otherwise Roblox asks again when the player comes back or buys something else, here or on another server, perhaps on two at
-- once; the receipt in the account makes sure that it counts once.

local Catalogue = require(game:GetService("ReplicatedStorage").VoxelNet.Catalogue)
local Accounts = require(script.Parent.Accounts)

-- What Roblox hands to ProcessReceipt, as far as it matters here.
export type Receipt = { PurchaseId: string, PlayerId: number, ProductId: number }
-- What the player is told. granted: the coins are there. late: paid; the coins come as soon as the store answers.
-- refused: paid, but nothing can be saved on this server; the coins come on one where it can.
export type Word = "granted" | "late" | "refused"
export type Io = {
	accounts: Accounts.Accounts,
	pack: (product: number) -> Catalogue.Pack?,
	tell: (id: number, word: Word, pack: Catalogue.Pack) -> (),
	warn: (text: string) -> (),
}

local Till = {}

Till.SOON = 5 -- seconds of silence before the player is told that it takes longer
Till.PATIENCE = 120 -- and before Roblox hears "not yet"

-- True: granted, and Roblox may keep the money. Waits for the store.
function Till.receive(io: Io, receipt: Receipt): boolean
	local pack = io.pack(receipt.ProductId)
	if not pack then
		io.warn(`somebody has paid for product {receipt.ProductId}, which is not in the Catalogue: nothing is granted`)
		return false
	end
	local function ask(seconds: number): (boolean, string?)
		return io.accounts:receipt(receipt.PlayerId, receipt.PurchaseId, pack, seconds)
	end
	local ok, why = ask(Till.SOON)
	if why == "late" then
		io.tell(receipt.PlayerId, "late", pack)
		ok, why = ask(Till.PATIENCE - Till.SOON) -- the same receipt once more, which counts once
	end
	if ok then
		io.tell(receipt.PlayerId, "granted", pack)
	elseif why ~= "late" then
		io.tell(receipt.PlayerId, "refused", pack)
	end
	return ok
end

-- Must be called when the server starts, before anybody can buy: without a callback Roblox takes every purchase as granted.
function Till.open(accounts: Accounts.Accounts, tell: (id: number, word: Word, pack: Catalogue.Pack) -> ())
	local io: Io = {
		accounts = accounts, pack = Catalogue.pack, tell = tell,
		warn = function(text: string)
			warn("[Till]", text)
		end,
	}
	game:GetService("MarketplaceService").ProcessReceipt = function(receipt: any): Enum.ProductPurchaseDecision
		return if Till.receive(io, receipt) then Enum.ProductPurchaseDecision.PurchaseGranted else Enum.ProductPurchaseDecision.NotProcessedYet
	end
end

return Till
