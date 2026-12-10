--!strict
-- Mirrors the server view (Game.view) on the client and answers "how should this character be shown?".
-- Reading layers come from the server's mastery table (profile.learn.layers: key -> "faint" | "hidden").
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Progression = require(Shared.Progression)

local State = {
	profile = { money = 0, license = 0, seen = {}, consented = false, offers = {}, tx = {}, learn = { stage = 0, layers = {}, strength = {}, stages = {} }, prefs = {} } :: any,
	mode = "pinyin" :: string, -- "pinyin" | "zhuyin" (from prefs.script)
	ruby = false, -- readings above characters (a setting from Stage 2; off at the start)
	loaded = false,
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

local function absorb(prof: any)
	State.profile = prof
	local prefs = prof.prefs or {}
	State.mode = if prefs.script == "zhuyin" then "zhuyin" else "pinyin"
	State.ruby = prefs.ruby == true
	State.loaded = true
end

function State.stage(): number
	local l = State.profile.learn
	return (l and l.stage) or 0
end

function State.prefs(): any
	return State.profile.prefs or {}
end

-- "full" | "faint" | "hidden" for character c of word w.
function State.layer(w: string, c: string): string
	local l = State.profile.learn
	local layers = (l and l.layers) or {}
	return layers[Progression.layerKey(w, c)] or "full"
end

-- Is every character of this word in an unlocked stage wave?
function State.knowsChars(w: string): boolean
	local unlocked = Progression.unlocked((State.profile.learn and State.profile.learn.waves) or 1)
	for _, c in Progression.hanChars(w) do
		if not unlocked[c] then
			return false
		end
	end
	return true
end

-- Change reading aids on the server (it logs the toggle) and redraw now.
function State.setPrefs(change: { [string]: any })
	local prefs = table.clone(State.profile.prefs or {})
	for k, v in change do
		prefs[k] = v
	end
	State.profile.prefs = prefs
	absorb(State.profile)
	fire()
	task.spawn(function()
		pcall(function()
			Remotes.Act:InvokeServer("prefs", change)
		end)
	end)
end

-- Tell the server a word was looked up ("en" = card opened, "py" = reading shown). Free; logged.
function State.lookup(w: string, kind: string)
	Remotes.Lookup:FireServer(w, kind)
end

function State.refresh()
	local ok, prof = pcall(function()
		return Remotes.GetProfile:InvokeServer()
	end)
	if ok and prof then
		absorb(prof)
		fire()
	end
end

Remotes.ProfileChanged.OnClientEvent:Connect(function(prof)
	absorb(prof)
	fire()
end)

return State
