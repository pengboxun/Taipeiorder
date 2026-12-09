--!strict
-- Mirrors the server profile on the client and answers "should this character show a reading?".
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local Remotes = require(Shared.Remotes)

local chars = Data.load("chars").chars :: { [string]: any }

local State = {
	profile = { money = 0, license = 0, seen = {}, passedTiers = {}, peeked = {}, consented = false } :: any,
	mode = "pinyin" :: string, -- "pinyin" | "zhuyin" | "off"
}
local listeners: { () -> () } = {}

function State.onChanged(fn: () -> ())
	table.insert(listeners, fn)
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
