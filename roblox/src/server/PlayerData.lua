--!strict
-- Server-authoritative profile: money, license, seen counts, mastery, stage, reading prefs.
-- Saved to a DataStore (needs "Enable Studio Access to API Services" while testing in Studio).

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

export type Profile = {
	money: number,
	license: number, -- 0..4
	seen: { [string]: number }, -- character -> times seen
	-- mastery by use (Game/Mastery.lua, docs/PROGRESSION.md)
	mastery: { [string]: any }, -- key -> { s = strength 0..5, d = { real days correct }, at = order index }
	orderSeq: number, -- orders completed (review spacing)
	waves: number, -- stage waves unlocked (1 = the first)
	examsPassed: { [string]: boolean }, -- stage id -> licence exam passed
	placement: any?, -- first-run answers { reads, script, heritage }
	prefs: any, -- { script = "pinyin"|"zhuyin", ruby, tones, toneOffered, heritage }
	glossTaps: number,
	consented: boolean, -- research-logging consent
	-- game loop (see Game/init.lua)
	day: number,
	clock: number, -- in-game minutes since midnight of `day`
	rating: number,
	ratingCount: number,
	deliveriesToday: number,
	totalDeliveries: number,
	earnedToday: number,
	vehicle: string,
	ownedVehicles: { string },
	furniture: { string },
	tx: { any },
	order: any?,
	offers: { any },
}

-- Saved as-is (plain tables/numbers/strings only).
local GAME_KEYS = {
	"day", "clock", "rating", "ratingCount", "deliveriesToday", "totalDeliveries", "earnedToday",
	"vehicle", "ownedVehicles", "furniture", "tx", "order", "offers",
	"mastery", "orderSeq", "waves", "examsPassed", "placement", "prefs", "glossTaps",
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
-- Players whose saved data could not be read. Their session runs on defaults and is never saved,
-- so a DataStore outage can't overwrite real progress with a fresh profile.
local readOnly: { [Player]: boolean } = {}

local function defaults(): Profile
	return {
		money = Config.StartingMoney,
		license = 0,
		seen = {},
		mastery = {},
		orderSeq = 0,
		waves = 1,
		examsPassed = {},
		placement = nil,
		prefs = { script = "pinyin", ruby = false, tones = false, toneOffered = false, heritage = false },
		glossTaps = 0,
		consented = false,
		day = 1,
		clock = Config.DayStart,
		rating = 5,
		ratingCount = 0,
		deliveriesToday = 0,
		totalDeliveries = 0,
		earnedToday = 0,
		vehicle = "bike",
		ownedVehicles = { "bike" },
		furniture = {},
		tx = {},
		order = nil,
		offers = {},
	}
end

local loading: { [Player]: boolean } = {}

function PlayerData.load(player: Player): Profile
	-- PlayerAdded and an early GetProfile can both call load while GetAsync is yielding. Without this guard
	-- the slower load replaces the profile and loses anything changed in between (money, passed tiers).
	if profiles[player] then
		return profiles[player]
	end
	if loading[player] then
		while loading[player] and not profiles[player] do
			task.wait()
		end
		return profiles[player] or defaults()
	end
	loading[player] = true
	local profile = defaults()
	if store then
		local ok, saved = pcall(function()
			return (store :: DataStore):GetAsync("p_" .. player.UserId)
		end)
		if ok and typeof(saved) == "table" then
			profile.money = tonumber(saved.money) or profile.money
			profile.license = math.clamp(tonumber(saved.license) or 0, 0, 4)
			profile.seen = typeof(saved.seen) == "table" and saved.seen or {}
			profile.consented = saved.consented == true
			local p = profile :: any
			for _, k in GAME_KEYS do
				if saved[k] ~= nil and typeof(saved[k]) == typeof(p[k] or saved[k]) then
					p[k] = saved[k]
				end
			end
			if #profile.ownedVehicles == 0 then
				profile.ownedVehicles = { "bike" }
			end
		elseif not ok then
			readOnly[player] = true
			warn("[PlayerData] load failed, progress will not be saved this session (is API access enabled?): " .. tostring(saved))
		end
	end
	if player.Parent then -- don't resurrect a profile for someone who left mid-load
		profiles[player] = profile
	end
	loading[player] = nil
	return profile
end

function PlayerData.get(player: Player): Profile?
	return profiles[player]
end

function PlayerData.save(player: Player)
	local p = profiles[player]
	if not p or not store or readOnly[player] then
		return
	end
	local payload: { [string]: any } = {
		money = p.money,
		license = p.license,
		seen = p.seen,
		consented = p.consented,
	}
	for _, k in GAME_KEYS do
		payload[k] = (p :: any)[k]
	end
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
	readOnly[player] = nil
end

-- Public view sent to the client (never includes anything the client could abuse).
function PlayerData.publicView(p: Profile)
	return {
		money = p.money,
		license = p.license,
		seen = p.seen,
		consented = p.consented,
	}
end

return PlayerData
