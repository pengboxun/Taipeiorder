--!strict
-- Full-screen fade used by World.goto (server fires Remotes.Fade true/false around a teleport).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local gui = Instance.new("ScreenGui")
gui.Name = "Fade"
gui.IgnoreGuiInset = true
gui.DisplayOrder = 1000
gui.ResetOnSpawn = false
local black = Instance.new("Frame")
black.Size = UDim2.fromScale(1, 1)
black.BackgroundColor3 = Color3.new(0, 0, 0)
black.BackgroundTransparency = 1
black.Active = false
black.Parent = gui
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

Remotes.Fade.OnClientEvent:Connect(function(out: boolean)
	TweenService:Create(black, TweenInfo.new(if out then 0.25 else 0.35), {
		BackgroundTransparency = if out then 0 else 1,
	}):Play()
end)
