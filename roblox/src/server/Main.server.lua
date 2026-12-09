--!strict
-- Wires players, profiles and remotes. The client only ever *requests*; the server decides.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Data = require(Shared.Data)
local Remotes = require(Shared.Remotes)
local PlayerData = require(script.Parent.PlayerData)

local chars = Data.load("chars").chars :: { [string]: any }

-- ---------- lifecycle ----------
Players.PlayerAdded:Connect(function(player)
	PlayerData.load(player)
end)
for _, p in Players:GetPlayers() do
	task.spawn(PlayerData.load, p)
end
Players.PlayerRemoving:Connect(PlayerData.release)
game:BindToClose(function()
	for _, p in Players:GetPlayers() do
		PlayerData.save(p)
	end
end)
task.spawn(function()
	while true do
		task.wait(120)
		for _, p in Players:GetPlayers() do
			PlayerData.save(p)
		end
	end
end)

local function pushProfile(player: Player)
	local prof = PlayerData.get(player)
	if prof then
		Remotes.ProfileChanged:FireClient(player, PlayerData.publicView(prof))
	end
end

-- ---------- remotes ----------
Remotes.GetProfile.OnServerInvoke = function(player)
	local prof = PlayerData.get(player) or PlayerData.load(player)
	return PlayerData.publicView(prof)
end

-- Client reports characters it displayed. Validate hard: unknown chars ignored, batch capped, rate-limited.
local lastSeen: { [Player]: number } = {}
Remotes.SeenChars.OnServerEvent:Connect(function(player, list)
	if typeof(list) ~= "table" then
		return
	end
	local now = os.clock()
	if now - (lastSeen[player] or 0) < 0.25 then
		return
	end
	lastSeen[player] = now
	local prof = PlayerData.get(player)
	if not prof then
		return
	end
	local n = 0
	for _, c in list do
		n += 1
		if n > 64 then
			break
		end
		if typeof(c) == "string" and chars[c] then
			prof.seen[c] = (prof.seen[c] or 0) + 1
		end
	end
end)

-- Peek: pay NT$5, get the reading of a *passed* character once.
Remotes.Peek.OnServerInvoke = function(player, c)
	if typeof(c) ~= "string" or not chars[c] then
		return false, nil
	end
	local prof = PlayerData.get(player)
	if not prof then
		return false, nil
	end
	if prof.peeked[c] then
		return true, chars[c]
	end
	if prof.money < Config.PeekCost then
		return false, nil
	end
	prof.money -= Config.PeekCost
	prof.peeked[c] = true
	pushProfile(player)
	return true, chars[c]
end

-- DEV ONLY: pretend a tier is passed so the pinyin-lock UI can be tested without the real test.
-- Remove before publishing. Studio-only guard below.
local RunService = game:GetService("RunService")
if RunService:IsStudio() then
	local dev = Instance.new("BindableFunction")
	dev.Name = "DevPassTier"
	dev.Parent = script
	dev.OnInvoke = function(player: Player, tier: number)
		local prof = PlayerData.get(player)
		if prof then
			prof.passedTiers[tostring(tier)] = true
			prof.license = math.min(4, prof.license + 1)
			pushProfile(player)
		end
	end
	print("[Main] Dev tools on (Studio only).")
end

print("[Main] Taipei Order server ready")
