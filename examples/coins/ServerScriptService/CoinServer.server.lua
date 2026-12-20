-- Example server Script for LuauCodes. Author: Sar
-- Gives every player a coin counter; clients ask to collect coins with a RemoteEvent.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.CoinConfig)

local collect = Instance.new("RemoteEvent")
collect.Name = "CollectCoin"
collect.Parent = ReplicatedStorage

local lastPickup = {}

Players.PlayerAdded:Connect(function(player)
	player:SetAttribute("Coins", Config.StartingCoins)
end)

Players.PlayerRemoving:Connect(function(player)
	lastPickup[player] = nil
end)

collect.OnServerEvent:Connect(function(player)
	-- One pickup per second, so a cheating client can't spam it
	local now = os.clock()
	if lastPickup[player] and now - lastPickup[player] < 1 then
		return
	end
	lastPickup[player] = now
	local coins = player:GetAttribute("Coins") or 0
	player:SetAttribute("Coins", math.min(Config.MaxCoins, coins + Config.CoinsPerPickup))
end)

print("Coin server ready")
