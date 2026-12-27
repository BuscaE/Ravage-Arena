--!strict
-- Commands in the chat that give coins to whoever makes this game:
--   /givecoins 500   /givepremium 500   /setcoins 0   /setpremium 100000   /checkcurrency
-- The chat hands them to the server together with who has written them, which the engine says and no client. Only those in
-- ALLOWED may, in Studio as in the live game; for everybody else nothing happens. They change the own account only, by the
-- same queue and the same store as whatever is earned (Accounts.put), and have nothing to do with receipts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalogue = require(ReplicatedStorage.VoxelNet.Catalogue)
local CounterModel = require(ReplicatedStorage.VoxelNet.CounterModel)
local Account = require(script.Parent.Account)
local Accounts = require(script.Parent.Accounts)

type Command = { word: string, does: "grant" | "set" | "check", currency: string? }

local Developer = {}

Developer.REMOTE = "Developer" -- to one client: a line for its own chat window
Developer.ALLOWED = table.freeze({ [1839731820] = true }) :: { [number]: boolean } -- by UserId: the owner of the game, nobody else
Developer.COMMANDS = table.freeze({
	{ word = "/givecoins", does = "grant", currency = "Arena" },
	{ word = "/givepremium", does = "grant", currency = "Premium" },
	{ word = "/setcoins", does = "set", currency = "Arena" },
	{ word = "/setpremium", does = "set", currency = "Premium" },
	{ word = "/checkcurrency", does = "check", currency = nil },
} :: { Command })
local ORDER = { "Arena", "Premium" }

function Developer.may(id: number): boolean
	return Developer.ALLOWED[id] == true
end

-- 1234567 -> "1,234,567"
local function written(n: number): string
	local text = string.reverse(string.format("%d", n))
	return (string.gsub(string.reverse((string.gsub(text, "(%d%d%d)", "%1,"))), "^,", ""))
end

-- The one number behind the command, also with commas; nil for anything else.
local function amount(text: string, least: number): number?
	local word = string.match(text, "^%s*%S+%s+(%S+)%s*$")
	local digits = if word then string.gsub(word, ",", "") else ""
	local n = if #digits <= 12 and string.find(digits, "^%d+$") then tonumber(digits) else nil
	return if n and n >= least and n <= Account.MOST then n else nil
end

-- Does it, and says what has come of it; nil, and nothing is done, for whoever may not. id: who has written it. Returns at once.
function Developer.run(accounts: Accounts.Accounts, id: number, command: Command, text: string): string?
	if not Developer.may(id) then
		return nil
	end
	local currency = command.currency
	if currency then
		local least = if command.does == "grant" then 1 else 0
		local coins = amount(text, least)
		if not coins then
			return `{command.word} wants one whole number from {least} to {written(Account.MOST)}, as in: {command.word} 500`
		end
		local why = accounts:put(id, { kind = command.does :: any, id = accounts:name(), currency = currency, coins = coins })
		if why then
			return CounterModel.REASONS[why] or why
		end
	end
	local account, state = accounts:of(id), accounts:state(id)
	if not account then
		return CounterModel.REASONS[state] or state
	end
	local out = {}
	for i, name in ORDER do
		out[i] = `{Catalogue.CURRENCIES[name].title}: {written(Account.coins(account, name))}`
	end
	return table.concat(out, "   ") .. (if state == "open" then "" else `   ({CounterModel.NOTICES[state] or state})`)
end

function Developer.serve(accounts: Accounts.Accounts, remote: RemoteEvent)
	local Players = game:GetService("Players")
	for _, one in Developer.COMMANDS do
		local command = Instance.new("TextChatCommand")
		command.Name = `Developer_{string.sub(one.word, 2)}`
		command.PrimaryAlias = one.word
		command.AutocompleteVisible = false -- nobody else needs to know of them
		command.Triggered:Connect(function(source: TextSource, text: string)
			local player = Players:GetPlayerByUserId(source.UserId)
			local answer = if player then Developer.run(accounts, player.UserId, one, text) else nil
			if player and answer then
				print(`[Developer] {player.UserId} {text}: {answer}`)
				remote:FireClient(player, answer)
			end
		end)
		command.Parent = game:GetService("TextChatService")
	end
end

return Developer
