--!strict
-- Stage data (data/stages.json) and word flags (data/wordflags.json), shared by server and client.
-- docs/PROGRESSION.md: characters are unlocked in waves of <= 10, grouped into stages by task.
--
-- Mastery keys: a word is recorded per character, except
--   * names (wordflags.name, or any character in the `names` bin) and long-tail menu characters
--     (`longTail` bin) are whole-word recognition only: the whole word is one key, never its characters.
-- The server owns the strengths (server/Game/Mastery.lua); the client only reads `layers`.

local Data = require(script.Parent.Data)

local stagesData = Data.load("stages")
local flags = Data.load("wordflags")

local Progression = {}

Progression.stages = stagesData.stages :: { any }
Progression.charInfo = stagesData.chars :: { [string]: any } -- c -> { stage, wave } | { bin }
Progression.spoken = (flags.spoken or {}) :: { [string]: any } -- word -> { py, zy, changes }

local function set(list: any): { [string]: boolean }
	local out = {}
	for _, w in list or {} do
		out[w] = true
	end
	return out
end
Progression.nameWords = set(flags.name)
Progression.transparent = set(flags.transparent)
Progression.opaque = set(flags.opaque)

-- Every wave in unlock order: { stage = id, index = n within stage, chars = { ... } }
Progression.waves = {} :: { any }
for _, st in Progression.stages do
	for i, w in st.waves do
		table.insert(Progression.waves, { stage = st.id, index = i, chars = w })
	end
end

function Progression.stage(id: number): any
	for _, st in Progression.stages do
		if st.id == id then
			return st
		end
	end
	return nil
end

-- All characters of a stage (every wave).
function Progression.stageChars(id: number): { string }
	local out = {}
	local st = Progression.stage(id)
	for _, w in (st and st.waves) or {} do
		for _, c in w do
			table.insert(out, c)
		end
	end
	return out
end

-- The stage reached once `waves` waves are unlocked (1 = only the first wave).
function Progression.stageOf(waves: number): number
	local w = Progression.waves[math.clamp(waves, 1, #Progression.waves)]
	return w.stage
end

-- Set of characters in unlocked waves.
function Progression.unlocked(waves: number): { [string]: boolean }
	local out = {}
	for i = 1, math.min(waves, #Progression.waves) do
		for _, c in Progression.waves[i].chars do
			out[c] = true
		end
	end
	return out
end

local function isHan(c: string): boolean
	local cp = utf8.codepoint(c, 1)
	return (cp >= 0x3400 and cp <= 0x9FFF) or (cp >= 0xF900 and cp <= 0xFAFF)
end

local function hanChars(w: string): { string }
	local out = {}
	for _, cp in utf8.codes(w) do
		local c = utf8.char(cp)
		if isHan(c) then
			table.insert(out, c)
		end
	end
	return out
end
Progression.hanChars = hanChars

-- Recognition-only character (a name or a rare menu character)?
function Progression.wholeWordChar(c: string): boolean
	local info = Progression.charInfo[c]
	return info ~= nil and (info.bin == "names" or info.bin == "longTail")
end

-- Is this word a name (whole word only, no per-character card)?
function Progression.isName(w: string): boolean
	if Progression.nameWords[w] then
		return true
	end
	for _, c in hanChars(w) do
		local info = Progression.charInfo[c]
		if info and info.bin == "names" then
			return true
		end
	end
	return false
end

-- May the gloss card show a per-character breakdown of this word?
function Progression.breakdownAllowed(w: string): boolean
	local cs = hanChars(w)
	if #cs < 2 or Progression.opaque[w] or Progression.isName(w) then
		return false
	end
	for _, c in cs do
		if Progression.wholeWordChar(c) then
			return false
		end
	end
	return true
end

-- The mastery keys a word is recorded under.
function Progression.keysFor(w: string): { string }
	local cs = hanChars(w)
	if #cs == 0 then
		return {}
	end
	if Progression.nameWords[w] then
		return { w }
	end
	local out, whole = {}, false
	for _, c in cs do
		if Progression.wholeWordChar(c) then
			whole = true
		else
			table.insert(out, c)
		end
	end
	if whole then
		table.insert(out, w)
	end
	return out
end

-- The key whose layer decides how character `c` of word `w` is shown.
function Progression.layerKey(w: string, c: string): string
	if Progression.nameWords[w] or Progression.wholeWordChar(c) then
		return w
	end
	return c
end

return Progression
