--!strict
-- Mirrors the server view (Game.view) on the client and answers "should this character show a reading?".
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local Remotes = require(Shared.Remotes)

local chars = Data.load("chars").chars :: { [string]: any }

local State = {
	profile = { money = 0, license = 0, seen = {}, passedTiers = {}, peeked = {}, consented = false, offers = {}, tx = {}, tiers = {} } :: any,
	mode = "pinyin" :: string, -- "pinyin" | "zhuyin" | "off"
	tones = true, -- tone colors on/off
}
local listeners: { [number]: () -> () } = {}
local nextId = 0

-- Returns a disconnect function.
function State.onChanged(fn: () -> ()): () -> ()
	nextId += 1
	local id = nextId
	listeners[id] = fn
	return function()
		listeners[id] = nil
	end
end

local function fire()
	for _, fn in listeners do
		task.spawn(fn)
	end
end

function State.setMode(m: string)
	State.mode = m
	fire()
end

function State.setTones(on: boolean)
	State.tones = on
	fire()
end

-- Passed characters hide their reading, unless peeked this session.
function State.isLocked(c: string): boolean
	local info = chars[c]
	if not info then
		return false
	end
	if State.profile.peeked[c] then
		return false
	end
	return State.profile.passedTiers[tostring(info.tier)] == true
end

function State.refresh()
	local ok, prof = pcall(function()
		return Remotes.GetProfile:InvokeServer()
	end)
	if ok and prof then
		State.profile = prof
		fire()
	end
end

Remotes.ProfileChanged.OnClientEvent:Connect(function(prof)
	State.profile = prof
	fire()
end)

return State
