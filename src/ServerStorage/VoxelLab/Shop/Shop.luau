--!strict
-- The shop in the real world: joins its parts to players, remotes, bodies and the session. Nothing is decided here.
--
-- `open` must be the first thing that the server does: the till has to stand before anybody can be here who has paid, because
-- Roblox takes every purchase as granted that nobody answers. `serve` follows when the rest of the game is there.

local Players = game:GetService("Players")

local CounterModel = require(game:GetService("ReplicatedStorage").VoxelNet.CounterModel)
local Report = require(script.Parent.Parent.Modes.Report)
local PlayerBinding = require(script.Parent.Parent.Net.PlayerBinding)
local Account = require(script.Parent.Account)
local Accounts = require(script.Parent.Accounts)
local Counter = require(script.Parent.Counter)
local Rewards = require(script.Parent.Rewards)
local Till = require(script.Parent.Till)

type Fields = { accounts: Accounts.Accounts, counter: Counter.Counter? }

local Shop = {}
Shop.__index = Shop
export type Shop = typeof(setmetatable({} :: Fields, Shop))

local DAY = 86400
local CLOSE = 24 -- seconds the engine gives a server that closes, less a few

function Shop.open(): Shop
	local self: Shop = setmetatable({ accounts = Accounts.open(), counter = nil } :: Fields, Shop)
	Till.open(self.accounts, function(id, word, pack)
		local counter = self.counter
		if counter then
			counter:paid(id, word, pack)
		end
	end)
	return self
end

-- plays: the mode of the match that this player is in and that has begun.
function Shop.serve(self: Shop, remote: RemoteEvent, binding: PlayerBinding.PlayerBinding, plays: (player: Player) -> string?)
	local accounts = self.accounts
	local byId: { [number]: Player } = {}
	local function date(): number
		return os.time() // DAY
	end
	local counter = Counter.new({
		accounts = accounts, now = os.clock, spawn = task.spawn :: any, date = date,
		send = function(id: number, message: CounterModel.Message)
			local player = byId[id]
			if player then
				remote:FireClient(player, message)
			end
		end,
		plays = function(id: number): string?
			local player = byId[id]
			return if player then plays(player) else nil
		end,
		dress = function(id: number, outfit: Account.Outfit, now: boolean)
			local player = byId[id]
			if player then
				binding:dress(player, { skin = outfit.skin, looks = outfit.looks, loadout = outfit.loadout }, now)
			end
		end,
	}, Rewards.new({
		put = function(id: number, change: Account.Change): (string?, number?)
			return accounts:put(id, change)
		end,
		of = function(id: number): Account.Account?
			return accounts:of(id)
		end,
		date = date, server = accounts.io.server,
	}))
	self.counter = counter
	local function join(player: Player)
		byId[player.UserId] = player
		counter:join(player.UserId)
	end
	Players.PlayerAdded:Connect(join)
	Players.PlayerRemoving:Connect(function(player)
		if byId[player.UserId] == player then
			byId[player.UserId] = nil
			counter:leave(player.UserId)
		end
	end)
	for _, player in Players:GetPlayers() do
		join(player)
	end
	remote.OnServerEvent:Connect(function(player: Player, payload: unknown)
		counter:asked(player.UserId, payload)
	end)
end

-- Every frame, after the session has decided who plays and before the bodies are made.
function Shop.step(self: Shop)
	local counter = self.counter
	if counter then
		counter:step()
	end
end

-- A wave or a match is over (Host's report).
function Shop.over(self: Shop, report: Report.Report)
	local counter = self.counter
	if counter then
		counter:over(report)
	end
end

-- The server closes. Yields until what has been earned is written.
function Shop.close(self: Shop)
	task.wait() -- the session closes in the same moment, and may still have something to report
	self.accounts:finish(CLOSE)
end

return Shop
