--!strict
-- Wires players, profiles and remotes. The client only ever *requests*; the server decides.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Data = require(Shared.Data)
local Remotes = require(Shared.Remotes)
local PlayerData = require(script.Parent.PlayerData)
local Log = require(script.Parent.Game.Log)

local World = require(script.Parent.World)

local chars = Data.load("chars").chars :: { [string]: any }

World.build()

local Game = require(script.Parent.Game)
Game.start()

-- ---------- lifecycle ----------
Players.PlayerAdded:Connect(function(player)
	PlayerData.load(player)
end)
for _, p in Players:GetPlayers() do
	task.spawn(PlayerData.load, p)
end
Players.PlayerRemoving:Connect(function(player)
	local prof = PlayerData.get(player)
	if prof then -- orders-to-dropout
		Log.event(player, "session_end", { orders = prof.totalDeliveries, orderSeq = prof.orderSeq, waves = prof.waves })
	end
	PlayerData.release(player)
end)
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
	Game.push(player)
end

-- ---------- remotes ----------
Remotes.GetProfile.OnServerInvoke = function(player)
	PlayerData.load(player)
	return Game.view(player)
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
			if not prof.seen[c] then
				Log.event(player, "first_exposure", { char = c })
			end
			prof.seen[c] = (prof.seen[c] or 0) + 1
		end
	end
end)

print("[Main] Taipei Order server ready")
