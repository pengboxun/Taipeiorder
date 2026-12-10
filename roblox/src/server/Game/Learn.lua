--!strict
-- Glue between real work and the mastery model (docs/PROGRESSION.md):
--   * an order collects "uses" (word read right / wrong) while it is played: o.uses[key] = true|false
--     (one verdict per key per order; any miss wins), applied when the customer checks the bag;
--   * stage waves unlock from the mastery table (never re-lock);
--   * the client view: stage, which keys are faint / hidden, stage progress for the exam.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared.Progression)
local Mastery = require(script.Parent.Mastery)

local Learn = {}

local function isWordList(x: any): boolean
	return typeof(x) == "table"
end

-- Words (strings) out of a seg list.
function Learn.words(segs: { any }?): { string }
	local out = {}
	for _, s in segs or {} do
		if typeof(s) == "table" and s.chars and #s.chars > 0 and typeof(s.w) == "string" then
			table.insert(out, s.w)
		end
	end
	return out
end

-- Mark every key of these words as read right (or wrong) in this order.
function Learn.mark(o: any, words: { string }, correct: boolean)
	if not isWordList(words) then
		return
	end
	o.uses = o.uses or {}
	for _, w in words do
		for _, k in Progression.keysFor(w) do
			if o.uses[k] == nil then
				o.uses[k] = correct
			elseif not correct then
				o.uses[k] = false
			end
		end
	end
end

function Learn.markSegs(o: any, segs: { any }?, correct: boolean)
	Learn.mark(o, Learn.words(segs), correct)
end

-- ---------- stages ----------
function Learn.ensure(prof: any)
	prof.mastery = prof.mastery or {}
	prof.orderSeq = prof.orderSeq or 0
	prof.waves = math.max(1, prof.waves or 1)
end

function Learn.stage(prof: any): number
	return Progression.stageOf(prof.waves or 1)
end

-- Unlock every wave whose previous wave is 70% at strength >= 2. Returns the list of newly unlocked waves.
function Learn.updateWaves(prof: any): { any }
	Learn.ensure(prof)
	local opened = {}
	while prof.waves < #Progression.waves do
		local prev = Progression.waves[prof.waves]
		if not Mastery.waveUnlocked(prof, prev.chars) then
			break
		end
		prof.waves += 1
		table.insert(opened, Progression.waves[prof.waves])
	end
	return opened
end

-- Apply an order's uses at delivery. Returns (newly unlocked waves, list of { key, correct }).
function Learn.apply(prof: any, o: any): ({ any }, { any })
	Learn.ensure(prof)
	local day = Mastery.today()
	local list = {}
	for k, ok in o.uses or {} do
		Mastery.use(prof, k, ok == true, day)
		table.insert(list, { key = k, correct = ok == true })
	end
	Mastery.nextOrder(prof)
	return Learn.updateWaves(prof), list
end

-- ---------- slip load (order generator) ----------
-- A word's strength is its weakest key. Returns (slip_ok, share of words below strength 3, review pull).
function Learn.slipScore(prof: any, words: { string }): (boolean, number, number)
	Learn.ensure(prof)
	local weakest = {}
	local pull = 0
	for _, w in words do
		local ks = Progression.keysFor(w)
		local best, bestS = w, math.huge
		for _, k in ks do
			local s = Mastery.strength(prof, k)
			if s < bestS then
				best, bestS = k, s
			end
			if prof.mastery[k] then
				pull = math.max(pull, math.min(3, Mastery.due(prof, k)))
			end
		end
		table.insert(weakest, best)
	end
	local unknown = 0
	for _, k in weakest do
		if Mastery.strength(prof, k) < Mastery.HIDE_AT then
			unknown += 1
		end
	end
	return Mastery.slipOk(prof, weakest), unknown / math.max(1, #weakest), pull
end

-- ---------- view ----------
function Learn.view(prof: any): any
	Learn.ensure(prof)
	local layers, strength = {}, {}
	for k, r in prof.mastery do
		local l = Mastery.layer(prof, k)
		if l ~= "full" then
			layers[k] = l
		end
		strength[k] = r.s
	end
	local stage = Learn.stage(prof)
	local stages = {}
	for _, st in Progression.stages do
		local chars = Progression.stageChars(st.id)
		local hidden, known = 0, 0
		for _, c in chars do
			if Mastery.layer(prof, c) == "hidden" then
				hidden += 1
			end
			if Mastery.strength(prof, c) >= Mastery.FAINT_AT then
				known += 1
			end
		end
		table.insert(stages, {
			id = st.id,
			en = st.en,
			skill = st.skill,
			real = st.real,
			total = #chars,
			hidden = hidden,
			known = known,
			unlocked = st.id <= stage,
			examReady = st.id <= stage and Mastery.examReady(prof, chars),
			passed = (prof.examsPassed or {})[tostring(st.id)] == true,
		})
	end
	return { stage = stage, waves = prof.waves, layers = layers, strength = strength, stages = stages }
end

return Learn
