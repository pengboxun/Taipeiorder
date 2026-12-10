--!strict
-- 城南華語中心 tier tests: eligibility (75% of a tier's characters seen 2+ times), item generation,
-- grading (80% to pass). Port of js/game/test.js. Answers never leave the server before the player
-- answers: the client gets prompts and options only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local Seg = require(Shared.Seg)
local Config = require(Shared.Config)
local Util = require(script.Parent.Util)
local Orders = require(script.Parent.Orders)
local Deliver = require(script.Parent.Deliver)

local S, P = Seg.S, Seg.P
local pick, rnd, shuffle = Util.pick, Util.rnd, Util.shuffle

local charsData = Data.load("chars")
local dict = charsData.chars :: { [string]: any }
local words = (charsData.words or {}) :: { [string]: any }
local notes = Data.load("notes").notes :: { any }
local CityMap = require(Shared.CityMap)
local Progression = require(Shared.Progression)

local Test = {}

-- Tiers with their character lists de-duplicated and split into single characters.
Test.tiers = {} :: { any }
for i, t in charsData.tiers do
	local list, seen = {}, {}
	for _, s in t.chars or {} do
		for _, c in Seg.chars(tostring(s)) do
			if not seen[c] then
				seen[c] = true
				table.insert(list, c)
			end
		end
	end
	table.insert(Test.tiers, {
		id = t.id or i,
		name = Seg.asSegs(t.name),
		nameEn = t.nameEn or t.en or ("Tier " .. tostring(t.id or i)),
		chars = list,
	})
end
table.sort(Test.tiers, function(a, b)
	return a.id < b.id
end)

function Test.tier(id: number): any
	for _, t in Test.tiers do
		if t.id == id then
			return t
		end
	end
	return nil
end

function Test.progress(profile: any, t: any): any
	local ready, seen = 0, 0
	for _, c in t.chars do
		local n = profile.seen[c] or 0
		if n >= Config.TierEligibleSeen then
			ready += 1
		end
		if n > 0 then
			seen += 1
		end
	end
	local total = #t.chars
	local pct = if total > 0 then ready / total else 0
	return {
		total = total,
		ready = ready,
		seen = seen,
		pct = pct,
		eligible = total > 0 and pct >= Config.TierEligibleRatio,
		passed = profile.passedTiers[tostring(t.id)] == true,
	}
end

-- ---------- item generation ----------
local function shortEn(en: any): string
	local s = tostring(en or "")
	local first = string.match(s, "^([^;%(]*)") or s
	first = string.gsub(first, "^%s+", "")
	first = string.gsub(first, "%s+$", "")
	return if first ~= "" then first else s
end

local function charSeg(c: string): any
	local d = dict[c] or {}
	return { w = c, py = d.py, zy = d.zy, en = d.en, chars = { { c = c, py = d.py, zy = d.zy, tone = d.tone, en = d.en } } }
end

local function wordsForTier(t: any): { any }
	local set = {}
	for _, c in t.chars do
		set[c] = true
	end
	local out, order = {}, {}
	local function add(s: any)
		if typeof(s) ~= "table" or not s.en or not s.w then
			return
		end
		if Progression.isName(s.w) or not Progression.breakdownAllowed(s.w) and #Progression.hanChars(s.w) > 1 and Progression.opaque[s.w] == nil then
			return -- names and long-tail words are recognition only: never in tests
		end
		local han = {}
		for _, c in Seg.chars(s.w) do
			if Seg.isHan(c) then
				table.insert(han, c)
			end
		end
		if #han < 2 or #han > 5 then
			return
		end
		local hit = false
		for _, c in han do
			if set[c] then
				hit = true
			end
		end
		if hit and not out[s.w] then
			out[s.w] = s
			table.insert(order, s)
		end
	end
	local function addAll(list: any)
		for _, s in Seg.asSegs(list) do
			add(s)
		end
	end
	for _, w in words do
		add(w)
	end
	for _, r in Orders.restaurants do
		addAll(r.name)
		for _, it in r.items do
			addAll(it.name)
		end
	end
	for _, a in Orders.addresses do
		for _, x in CityMap.addressSegs(a, true) do
			add(x)
		end
	end
	for _, n in notes do
		addAll(n.segs)
	end
	for _, e in CityMap.data.entities do
		if e.kind == "road" or e.kind == "street" then
			add(CityMap.words[e.name] or S(e.name))
		end
	end
	table.sort(order, function(a, b)
		return a.w < b.w
	end)
	return order
end

local function readingLabel(c: string): string
	local d = dict[c] or {}
	return (d.py or "") .. " · " .. shortEn(d.en)
end

local function readingItems(t: any, n: number, license: number): { any }
	local out = {}
	local addrs = shuffle(table.clone(Orders.addresses))
	for i = 0, n - 1 do
		if #addrs == 0 then
			break
		end
		local a = addrs[(i % #addrs) + 1]
		if i % 2 == 0 or t.id ~= 1 then
			if t.id ~= 1 and i > 0 then
				break
			end
			local f = Deliver.floorOf(a.floor)
			local opts, have = { f.id }, { [f.id] = true }
			while #opts < 4 do
				-- 1-6 only: floorLabels stops at 六樓, and a lone "7樓" would be an obvious give-away
				local x = tostring(1 + rnd(6))
				if not have[x] then
					have[x] = true
					table.insert(opts, x)
				end
			end
			local options = {}
			for _, x in shuffle(opts) do
				table.insert(options, { id = x, zh = Seg.text(Deliver.floorOf(x).segs) })
			end
			table.insert(out, {
				id = "t" .. t.id .. "-addr-floor-" .. a.id,
				type = "address",
				char = "樓",
				prompt = CityMap.addressSegs(a, true),
				q = "Which floor do you deliver to?",
				qZh = { S("幾樓"), P("？") },
				options = options,
				answer = f.id,
			})
		else
			local num = tostring(a.no)
			local opts, have = { num }, { [num] = true }
			local neighbours = {}
			for _, b in Orders.addresses do
				if b.ent == a.ent and b.id ~= a.id then
					table.insert(neighbours, b.no)
				end
			end
			for _, d in shuffle(neighbours) do
				if #opts >= 4 then
					break
				end
				local x = tostring(d)
				if not have[x] then
					have[x] = true
					table.insert(opts, x)
				end
			end
			while #opts < 4 do
				local x = tostring(1 + rnd(60))
				if not have[x] then
					have[x] = true
					table.insert(opts, x)
				end
			end
			local options = {}
			for _, x in shuffle(opts) do
				table.insert(options, { id = x, zh = x .. "號" })
			end
			table.insert(out, {
				id = "t" .. t.id .. "-addr-no-" .. a.id,
				type = "address",
				char = "號",
				prompt = CityMap.addressSegs(a, true),
				q = "Which door number?",
				qZh = { S("幾號"), P("？") },
				options = options,
				answer = num,
			})
		end
	end
	-- slip item: which English line matches the printed slip line
	local rs = Orders.eligibleRestaurants(Orders.policy(5))
	if #rs == 0 then
		rs = Orders.restaurants
	end
	local tierSet = {}
	for _, c in t.chars do
		tierSet[c] = true
	end
	for _ = 1, 12 do
		if #out >= n then
			break
		end
		local r = pick(rs)
		local branchesOf = {}
		for _, b in CityMap.data.restaurants do
			if b.brand == r.id then
				table.insert(branchesOf, b)
			end
		end
		local o = Orders.generate(r, pick(branchesOf))
		local line = o.lines[1]
		local segs = Orders.lineSegs(line, r)
		local tc: string? = nil
		for _, c in Seg.chars(Seg.text(segs)) do
			if tierSet[c] then
				tc = c
				break
			end
		end
		if tc then
			o.lines = { line }
			o.showCustomer = false
			o.orderOpts = { addons = {} }
			local ens, order = {}, {}
			for _, b in Orders.makeBags(o) do
				local e = Orders.lineEn(b.slip.lines[1], r)
				if not ens[e] then
					ens[e] = true
					table.insert(order, e)
				end
			end
			if #order >= 3 then
				local correctEn = Orders.lineEn(line, r)
				local others = {}
				for _, e in order do
					if e ~= correctEn then
						table.insert(others, e)
					end
				end
				shuffle(others)
				local opts = { correctEn, others[1], others[2], others[3] }
				local options = {}
				for _, e in shuffle(opts) do
					table.insert(options, { id = e, text = e })
				end
				table.insert(out, {
					id = "t" .. t.id .. "-slip-" .. o.id,
					type = "slip",
					char = tc,
					prompt = segs,
					q = "What does this slip line say?",
					qZh = { S("訂單") },
					options = options,
					answer = correctEn,
				})
			end
		end
	end
	return out
end

function Test.buildItems(t: any, license: number, count: number?): { any }
	local cnt = count or 18
	local pool = {}
	for _, c in t.chars do
		if dict[c] then
			table.insert(pool, c)
		end
	end
	local chars = shuffle(table.clone(pool))
	local items = {}
	local wordList = shuffle(wordsForTier(t))
	local special = if t.id == 1 then 3 else 2
	local nWord = math.min(#wordList, math.round((cnt - special) * 0.25))
	local nChar = cnt - special - nWord
	for i = 0, nChar - 1 do
		if #chars == 0 then
			break
		end
		local c = chars[(i % #chars) + 1]
		local d = dict[c]
		if i % 2 == 0 then
			local others = {}
			for _, x in shuffle(table.clone(pool)) do
				if #others >= 3 then
					break
				end
				if x ~= c and dict[x].py ~= d.py and shortEn(dict[x].en) ~= shortEn(d.en) then
					table.insert(others, x)
				end
			end
			local options = {}
			for _, x in shuffle({ c, table.unpack(others) }) do
				table.insert(options, { id = x, text = readingLabel(x) })
			end
			table.insert(items, {
				id = "t" .. t.id .. "-r-" .. c,
				type = "char_reading",
				char = c,
				prompt = { charSeg(c) },
				q = "Reading and meaning?",
				qZh = { S("讀音"), P(" + "), S("意思") },
				options = options,
				answer = c,
			})
		else
			local others = {}
			for _, x in shuffle(table.clone(pool)) do
				if #others >= 3 then
					break
				end
				if x ~= c and shortEn(dict[x].en) ~= shortEn(d.en) then
					table.insert(others, x)
				end
			end
			local options = {}
			for _, x in shuffle({ c, table.unpack(others) }) do
				table.insert(options, { id = x, zh = x })
			end
			table.insert(items, {
				id = "t" .. t.id .. "-m-" .. c,
				type = "meaning_char",
				char = c,
				promptEn = shortEn(d.en),
				q = "Which character means this?",
				options = options,
				answer = c,
			})
		end
	end
	for i = 1, nWord do
		local w = wordList[i]
		local others = {}
		for _, x in shuffle(table.clone(wordList)) do
			if #others >= 3 then
				break
			end
			if x ~= w and shortEn(x.en) ~= shortEn(w.en) then
				table.insert(others, x)
			end
		end
		if #others >= 3 then
			local mainChar
			for _, c in Seg.chars(w.w) do
				if table.find(t.chars, c) then
					mainChar = c
					break
				end
			end
			local options = {}
			for _, x in shuffle({ w, table.unpack(others) }) do
				table.insert(options, { id = x.w, text = shortEn(x.en) })
			end
			table.insert(items, {
				id = "t" .. t.id .. "-w-" .. w.w,
				type = "word_meaning",
				char = mainChar,
				prompt = { w },
				q = "What does this word mean?",
				qZh = { S("意思") },
				options = options,
				answer = w.w,
			})
		end
	end
	for _, it in readingItems(t, special, license) do
		table.insert(items, it)
	end
	-- top up with more char items if the data was thin
	local k = 0
	while #items < math.min(cnt, 15) and #pool >= 4 and k < 40 do
		local c = pool[(k % #pool) + 1]
		k += 1
		local others = {}
		for _, x in shuffle(table.clone(pool)) do
			if #others >= 3 then
				break
			end
			if x ~= c then
				table.insert(others, x)
			end
		end
		local options = {}
		for _, x in shuffle({ c, table.unpack(others) }) do
			table.insert(options, { id = x, text = readingLabel(x) })
		end
		table.insert(items, {
			id = "t" .. t.id .. "-r2-" .. c .. k,
			type = "char_reading",
			char = c,
			prompt = { charSeg(c) },
			q = "Reading and meaning?",
			qZh = { S("讀音"), P(" + "), S("意思") },
			options = options,
			answer = c,
		})
	end
	-- spread the address / slip items through the test
	local fixed, rest = {}, {}
	for _, it in items do
		if it.type == "address" or it.type == "slip" then
			table.insert(fixed, it)
		else
			table.insert(rest, it)
		end
	end
	shuffle(rest)
	local out = {}
	for i = 1, math.max(0, math.min(20, cnt) - #fixed) do
		if rest[i] then
			table.insert(out, rest[i])
		end
	end
	for i, f in fixed do
		local at = math.min(#out, math.round(i * #out / (#fixed + 1)))
		table.insert(out, at + 1, f)
	end
	return out
end

-- What the client sees of an item (no answer).
function Test.itemView(it: any, i: number, total: number): any
	return {
		index = i,
		total = total,
		type = it.type,
		q = it.q,
		qZh = it.qZh,
		prompt = it.prompt,
		promptEn = it.promptEn,
		options = it.options,
	}
end

return Test
