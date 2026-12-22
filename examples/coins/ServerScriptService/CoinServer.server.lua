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
	player:SetAttribute("Paused", false)
	for name, setting in pairs(Config.Settings) do
		player:SetAttribute(name, setting.Default)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastPickup[player] = nil
end)

collect.OnServerEvent:Connect(function(player)
	-- A paused player can't collect coins
	if player:GetAttribute("Paused") then
		return
	end
	-- One pickup per second, so a cheating client can't spam it
	local now = os.clock()
	if lastPickup[player] and now - lastPickup[player] < 1 then
		return
	end
	lastPickup[player] = now
	local coins = player:GetAttribute("Coins") or 0
	player:SetAttribute("Coins", math.min(Config.MaxCoins, coins + Config.CoinsPerPickup))
end)

-- Pause screen: the client says when it opens or closes
local setPaused = Instance.new("RemoteEvent")
setPaused.Name = "SetPaused"
setPaused.Parent = ReplicatedStorage

setPaused.OnServerEvent:Connect(function(player, paused)
	if typeof(paused) ~= "boolean" then return end
	player:SetAttribute("Paused", paused)
end)

-- Settings screen: check every change before saving it on the player
local updateSetting = Instance.new("RemoteEvent")
updateSetting.Name = "UpdateSetting"
updateSetting.Parent = ReplicatedStorage

updateSetting.OnServerEvent:Connect(function(player, name, value)
	local setting = typeof(name) == "string" and Config.Settings[name]
	if not setting or typeof(value) ~= typeof(setting.Default) then return end
	if typeof(value) == "number" then
		if value ~= value then return end -- NaN
		value = math.clamp(math.floor(value + 0.5), setting.Min, setting.Max)
	end
	player:SetAttribute(name, value)
end)

print("Coin server ready")
