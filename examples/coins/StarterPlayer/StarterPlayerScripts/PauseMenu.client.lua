-- Example LocalScript for LuauCodes: a pause screen with a settings page. Author: Sar
-- Press P or the Pause button to open it. The server checks and stores every setting.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local setPaused = ReplicatedStorage:WaitForChild("SetPaused")
local updateSetting = ReplicatedStorage:WaitForChild("UpdateSetting")

local DARK = Color3.fromRGB(24, 26, 38)
local PANEL = Color3.fromRGB(38, 42, 60)
local ACCENT = Color3.fromRGB(255, 196, 64)
local LIGHT = Color3.fromRGB(240, 240, 248)
local BUTTON = Color3.fromRGB(62, 68, 96)

---------------------------------------------------------------- Building blocks
local function frame(name, parent, size, position)
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = size
	f.Position = position or UDim2.new(0, 0, 0, 0)
	f.BackgroundColor3 = PANEL
	f.Parent = parent
	return f
end

local function label(name, parent, text, size, position, textSize, color)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.Text = text
	l.Size = size
	l.Position = position
	l.BackgroundTransparency = 1
	l.TextColor3 = color or LIGHT
	l.TextSize = textSize or 20
	l.Parent = parent
	return l
end

local function button(name, parent, text, size, position, color)
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = text
	b.Size = size
	b.Position = position
	b.BackgroundColor3 = color or BUTTON
	b.TextColor3 = LIGHT
	b.TextSize = 20
	b.Parent = parent
	return b
end

---------------------------------------------------------------- Screen
local gui = Instance.new("ScreenGui")
gui.Name = "PauseMenu"
gui.ResetOnSpawn = false

local pauseButton = button("PauseButton", gui, "II  Pause", UDim2.new(0, 120, 0, 40), UDim2.new(1, -136, 0, 16))

local overlay = frame("Overlay", gui, UDim2.new(1, 0, 1, 0))
overlay.BackgroundColor3 = DARK
overlay.BackgroundTransparency = 0.35
overlay.Visible = false

local panel = frame("Panel", overlay, UDim2.new(0, 380, 0, 320), UDim2.new(0.5, 0, 0.5, 0))
panel.AnchorPoint = Vector2.new(0.5, 0.5)

-- Main page
local mainPage = frame("MainPage", panel, UDim2.new(1, 0, 1, 0))
mainPage.BackgroundTransparency = 1
label("Title", mainPage, "Paused", UDim2.new(1, 0, 0, 60), UDim2.new(0, 0, 0, 24), 36, ACCENT)
local resumeButton = button("ResumeButton", mainPage, "Resume", UDim2.new(0, 240, 0, 48), UDim2.new(0.5, -120, 0, 120), ACCENT)
resumeButton.TextColor3 = DARK
local settingsButton = button("SettingsButton", mainPage, "Settings", UDim2.new(0, 240, 0, 48), UDim2.new(0.5, -120, 0, 184))

-- Settings page
local settingsPage = frame("SettingsPage", panel, UDim2.new(1, 0, 1, 0))
settingsPage.BackgroundTransparency = 1
settingsPage.Visible = false
label("Title", settingsPage, "Settings", UDim2.new(1, 0, 0, 60), UDim2.new(0, 0, 0, 16), 32, ACCENT)

local musicLabel = label("MusicLabel", settingsPage, "Music volume", UDim2.new(0, 180, 0, 40), UDim2.new(0, 24, 0, 96))
local musicDown = button("MusicDown", settingsPage, "-", UDim2.new(0, 40, 0, 40), UDim2.new(0, 220, 0, 96))
local musicValue = label("MusicValue", settingsPage, "5", UDim2.new(0, 40, 0, 40), UDim2.new(0, 264, 0, 96), 22, ACCENT)
local musicUp = button("MusicUp", settingsPage, "+", UDim2.new(0, 40, 0, 40), UDim2.new(0, 308, 0, 96))

label("PopupsLabel", settingsPage, "Coin pop-ups", UDim2.new(0, 180, 0, 40), UDim2.new(0, 24, 0, 160))
local popupsToggle = button("PopupsToggle", settingsPage, "On", UDim2.new(0, 128, 0, 40), UDim2.new(0, 220, 0, 160))

local backButton = button("BackButton", settingsPage, "Back", UDim2.new(0, 240, 0, 44), UDim2.new(0.5, -120, 0, 248))

---------------------------------------------------------------- Show the server's values
local function refresh()
	musicValue.Text = tostring(player:GetAttribute("MusicVolume") or 0)
	local popups = player:GetAttribute("CoinPopups")
	popupsToggle.Text = popups and "On" or "Off"
	popupsToggle.BackgroundColor3 = popups and Color3.fromRGB(70, 160, 110) or BUTTON
end
player.AttributeChanged:Connect(refresh)
refresh()

---------------------------------------------------------------- Open, close, switch pages
local function setOpen(open)
	overlay.Visible = open
	pauseButton.Visible = not open
	mainPage.Visible = true
	settingsPage.Visible = false
	setPaused:FireServer(open)
end

pauseButton.Activated:Connect(function() setOpen(true) end)
resumeButton.Activated:Connect(function() setOpen(false) end)

settingsButton.Activated:Connect(function()
	mainPage.Visible = false
	settingsPage.Visible = true
end)
backButton.Activated:Connect(function()
	settingsPage.Visible = false
	mainPage.Visible = true
end)

musicDown.Activated:Connect(function()
	updateSetting:FireServer("MusicVolume", (player:GetAttribute("MusicVolume") or 0) - 1)
end)
musicUp.Activated:Connect(function()
	updateSetting:FireServer("MusicVolume", (player:GetAttribute("MusicVolume") or 0) + 1)
end)
popupsToggle.Activated:Connect(function()
	updateSetting:FireServer("CoinPopups", not player:GetAttribute("CoinPopups"))
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Enum.KeyCode.P then
		setOpen(not overlay.Visible)
	end
end)

gui.Parent = player:WaitForChild("PlayerGui")
