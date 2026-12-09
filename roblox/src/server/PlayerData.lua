--!strict
-- Server-authoritative profile: money, license, seen counts, passed tiers.
-- Saved to a DataStore (needs "Enable Studio Access to API Services" while testing in Studio).

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

export type Profile = {
	money: number,
	license: number, -- 0..4
	seen: { [string]: number }, -- character -> times seen
	passedTiers: { [string]: boolean }, -- "1", "2", ... (string keys: DataStore-safe)
	peeked: { [string]: boolean }, -- characters peeked this session (not saved)
	consented: boolean, -- research-logging consent
}

local STORE_NAME = "TaipeiOrderProfile_v1"
local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	end
end

local PlayerData = {}
local profiles: { [Player]: Profile } = {}

local function defaults(): Profile
	return {
		money = Config.StartingMoney,
		license = 0,
		seen = {},
		passedTiers = {},
		peeked = {},
		consented = false,
	}
end

function PlayerData.load(player: Player): Profile
	local profile = defaults()
	if store then
		local ok, saved = pcall(function()
			return (store :: DataStore):GetAsync("p_" .. player.UserId)
		end)
		if ok and typeof(saved) == "table" then
			profile.money = tonumber(saved.money) or profile.money
			profile.license = math.clamp(tonumber(saved.license) or 0, 0, 4)
			profile.seen = typeof(saved.seen) == "table" and saved.seen or {}
			profile.passedTiers = typeof(saved.passedTiers) == "table" and saved.passedTiers or {}
			profile.consented = saved.consented == true
		elseif not ok then
			warn("[PlayerData] load failed (is API access enabled?): " .. tostring(saved))
		end
	end
	profiles[player] = profile
	return profile
end

function PlayerData.get(player: Player): Profile?
	return profiles[player]
end

function PlayerData.save(player: Player)
	local p = profiles[player]
	if not p or not store then
		return
	end
	local payload = {
		money = p.money,
		license = p.license,
		seen = p.seen,
		passedTiers = p.passedTiers,
		consented = p.consented,
	}
	local ok, err = pcall(function()
		(store :: DataStore):SetAsync("p_" .. player.UserId, payload)
	end)
	if not ok then
		warn("[PlayerData] save failed: " .. tostring(err))
	end
end

function PlayerData.release(player: Player)
	PlayerData.save(player)
	profiles[player] = nil
end

-- Public view sent to the client (never includes anything the client could abuse).
function PlayerData.publicView(p: Profile)
	return {
		money = p.money,
		license = p.license,
		seen = p.seen,
		passedTiers = p.passedTiers,
		peeked = p.peeked,
		consented = p.consented,
	}
end

return PlayerData
