--!strict
-- Mastery by use: a port of tools/mastery_ref.py (keep the rules identical; its tests are mirrored in
-- Mastery.selfTest). A "use" is a correct or wrong reading in real work, never a quiz:
--   correct: strength +1 (max 5) and today's day is remembered;  wrong: strength -1 (min 0)
--   reading layer: full (strength < 2) -> faint (>= 2) -> hidden (>= 3 and correct on >= 3 distinct days)
--   relock: a wrong answer while hidden drops it to faint and forgets all but the latest day
--   review interval (orders): strength <= 1 -> 3, 2-3 -> 10, >= 4 -> 30
--   a wave unlocks when >= 70% of the previous wave has strength >= 2
--   the licence exam is available when >= 75% of a stage's characters are hidden
--
-- Store (DataStore-safe, lives in the profile):
--   prof.mastery = { [key] = { s = 0..5, d = { day, ... } (distinct, ascending), at = order index } }
--   prof.orderSeq = orders completed (for review spacing)
-- Days are real UTC days (spaced practice), not in-game days.

local Mastery = {}

Mastery.FAINT_AT, Mastery.HIDE_AT, Mastery.HIDE_DAYS = 2, 3, 3
Mastery.CLEAN_BONUS = { noPinyin = 0.10, noEnglish = 0.05 }
Mastery.WAVE_UNLOCK, Mastery.EXAM_SHARE, Mastery.MAX_UNKNOWN_SHARE = 0.70, 0.75, 0.15

local FAINT_AT, HIDE_AT, HIDE_DAYS = Mastery.FAINT_AT, Mastery.HIDE_AT, Mastery.HIDE_DAYS

local function interval(s: number): number
	return if s <= 1 then 3 elseif s <= 3 then 10 else 30
end

function Mastery.today(): number
	return os.time() // 86400
end

type Store = { mastery: { [string]: any }, orderSeq: number }

local function rec(m: any, k: string): any
	local r = m.mastery[k]
	if not r then
		r = { s = 0, d = {}, at = -999 }
		m.mastery[k] = r
	end
	return r
end

function Mastery.layer(m: any, k: string): string
	local r = m.mastery[k]
	if not r or r.s < FAINT_AT then
		return "full"
	end
	return if r.s >= HIDE_AT and #r.d >= HIDE_DAYS then "hidden" else "faint"
end

function Mastery.strength(m: any, k: string): number
	local r = m.mastery[k]
	return if r then r.s else 0
end

function Mastery.use(m: any, k: string, correct: boolean, day: number?)
	local today = day or Mastery.today()
	local was = Mastery.layer(m, k)
	local r = rec(m, k)
	r.at = m.orderSeq or 0
	if correct then
		r.s = math.min(5, r.s + 1)
		if not table.find(r.d, today) then
			table.insert(r.d, today)
			table.sort(r.d)
		end
	else
		r.s = math.max(0, r.s - 1)
		if was == "hidden" then
			r.d = if #r.d > 0 then { r.d[#r.d] } else {}
			r.s = math.min(r.s, HIDE_AT - 1)
		end
	end
end

function Mastery.nextOrder(m: any)
	m.orderSeq = (m.orderSeq or 0) + 1
end

function Mastery.due(m: any, k: string): number
	local r = m.mastery[k]
	if not r then
		return 1e9
	end
	return ((m.orderSeq or 0) - r.at) / interval(r.s)
end

function Mastery.pickReview(m: any, pool: { string }, n: number): { string }
	local list = table.clone(pool)
	table.sort(list, function(a, b)
		return Mastery.due(m, a) > Mastery.due(m, b)
	end)
	local out = {}
	for i = 1, math.min(n, #list) do
		out[i] = list[i]
	end
	return out
end

function Mastery.waveUnlocked(m: any, prevWave: { string }?): boolean
	if not prevWave or #prevWave == 0 then
		return true
	end
	local n = 0
	for _, k in prevWave do
		if Mastery.strength(m, k) >= FAINT_AT then
			n += 1
		end
	end
	return n / #prevWave >= Mastery.WAVE_UNLOCK
end

function Mastery.examReady(m: any, stageChars: { string }): boolean
	if #stageChars == 0 then
		return false
	end
	local n = 0
	for _, k in stageChars do
		if Mastery.layer(m, k) == "hidden" then
			n += 1
		end
	end
	return n / #stageChars >= Mastery.EXAM_SHARE
end

-- slipWords: one strength per word on the slip (a word's strength = its weakest key).
function Mastery.slipOk(m: any, slipWords: { string }): boolean
	local unknown = 0
	for _, k in slipWords do
		if Mastery.strength(m, k) < HIDE_AT then
			unknown += 1
		end
	end
	return unknown / math.max(1, #slipWords) <= Mastery.MAX_UNKNOWN_SHARE or #slipWords <= 3
end

-- The tests from tools/mastery_ref.py, run against this port. Returns (ok, message).
function Mastery.selfTest(): (boolean, string)
	local function new(): any
		return { mastery = {}, orderSeq = 0 }
	end
	local ok, err = pcall(function()
		local m = new()
		assert(Mastery.layer(m, "杯") == "full")
		Mastery.use(m, "杯", true, 1)
		assert(Mastery.layer(m, "杯") == "full")
		Mastery.use(m, "杯", true, 1)
		assert(Mastery.layer(m, "杯") == "faint", "2 correct -> faint")
		Mastery.use(m, "杯", true, 1)
		assert(Mastery.layer(m, "杯") == "faint", "one day -> not hidden")
		Mastery.use(m, "杯", true, 2)
		Mastery.use(m, "杯", true, 3)
		assert(Mastery.layer(m, "杯") == "hidden", "3 distinct days")
		Mastery.use(m, "杯", false, 4)
		assert(Mastery.layer(m, "杯") == "faint" and Mastery.strength(m, "杯") <= 2, "relock")
		Mastery.use(m, "杯", true, 5)
		Mastery.use(m, "杯", true, 6)
		Mastery.use(m, "杯", true, 7)
		assert(Mastery.layer(m, "杯") == "hidden", "re-hidden")
		local m2 = new()
		Mastery.use(m2, "weak", false, 1)
		Mastery.use(m2, "strong", true, 1)
		for _ = 1, 4 do
			Mastery.use(m2, "strong", true, 1)
		end
		for _ = 1, 5 do
			Mastery.nextOrder(m2)
		end
		assert(Mastery.pickReview(m2, { "weak", "strong" }, 1)[1] == "weak", "weak first")
		local m3 = new()
		local wave = { "一", "二", "三", "四", "五" }
		assert(Mastery.waveUnlocked(m3, {}) and not Mastery.waveUnlocked(m3, wave))
		for i = 1, 4 do
			Mastery.use(m3, wave[i], true, 1)
			Mastery.use(m3, wave[i], true, 1)
		end
		assert(Mastery.waveUnlocked(m3, wave), "80% >= 70%")
		local m4 = new()
		for _, k in { "A", "B", "C", "D", "E", "F", "G", "H", "I" } do
			for d = 1, 3 do
				Mastery.use(m4, k, true, d)
			end
		end
		assert(Mastery.slipOk(m4, { "A", "B", "C", "D", "E", "F", "G", "H", "I", "X" }), "1/10 unknown ok")
		assert(not Mastery.slipOk(m4, { "A", "B", "C", "D", "E", "F", "G", "X", "Y", "Z" }), "3/10 unknown not ok")
	end)
	return ok, if ok then "mastery model: all checks passed" else tostring(err)
end

return Mastery
