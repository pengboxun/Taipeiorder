--!strict
-- Seg builders (port of js/game/gloss.js S/P/ZN/NU/MONEY). A seg is { w, py?, zy?, en?, chars? }.
-- Words come from chars.json "words" first, then the UI glossary (UiWords.json, built by
-- tools/build_ui_words.mjs), else they are assembled character by character from chars.json.

local Data = require(script.Parent.Data)
local UiWords = require(script.Parent.UiWords) :: { [string]: any }

local charsData = Data.load("chars")
local dict = charsData.chars :: { [string]: any }
local words = (charsData.words or {}) :: { [string]: any }

local Seg = {}

local function isHan(c: string): boolean
	local cp = utf8.codepoint(c, 1)
	return (cp >= 0x3400 and cp <= 0x9FFF) or (cp >= 0xF900 and cp <= 0xFAFF)
end
Seg.isHan = isHan

local function utf8chars(s: string): { string }
	local out = {}
	for _, cp in utf8.codes(s) do
		table.insert(out, utf8.char(cp))
	end
	return out
end
Seg.chars = utf8chars

local cache: { [string]: any } = {}

local function copy(s: any, en: string?): any
	return { w = s.w, py = s.py, zy = s.zy, en = en or s.en, chars = s.chars }
end

-- Seg for a word.
function Seg.S(w: string, en: string?): any
	local key = w .. "|" .. (en or "")
	if cache[key] then
		return cache[key]
	end
	local s
	local wd = words[w]
	if wd and wd.w == w and (wd.py or wd.zy) then
		s = copy(wd, en)
	elseif UiWords[w] then
		s = copy(UiWords[w], en)
		local cs = {}
		for _, c in s.chars or {} do
			local d = dict[c.c]
			table.insert(cs, { c = c.c, py = c.py, zy = c.zy, tone = c.tone, en = c.en or (d and d.en) })
		end
		s.chars = cs
	else
		local cs, pys, zys = {}, {}, {}
		for _, c in utf8chars(w) do
			if isHan(c) then
				local d = dict[c]
				table.insert(cs, { c = c, py = d and d.py, zy = d and d.zy, tone = d and d.tone or 5, en = d and d.en })
				table.insert(pys, d and d.py or "")
				table.insert(zys, d and d.zy or "")
			end
		end
		if #cs == 0 then
			s = { w = w, en = en }
		else
			s = {
				w = w,
				py = table.concat(pys, if #cs > 2 then " " else ""),
				zy = table.concat(zys, " "),
				en = en or (if #cs == 1 then cs[1].en else nil),
				chars = cs,
			}
		end
	end
	cache[key] = s
	return s
end

-- Plain (non-Chinese) seg.
function Seg.P(w: any, en: string?): any
	return { w = tostring(w), en = en }
end

-- Arabic number + Chinese unit, e.g. NU(7, "號")
function Seg.NU(n: number, unit: string, en: string?): any
	local u = Seg.S(unit)
	return {
		w = tostring(n) .. unit,
		py = tostring(n) .. " " .. (u.py or ""),
		zy = tostring(n) .. " " .. (u.zy or ""),
		en = en or (tostring(n) .. " " .. (u.en or "")),
		chars = u.chars,
	}
end

local NUM_ZH = { [0] = "零", "一", "兩", "三", "四", "五", "六", "七", "八", "九", "十" }
local function er(s: string): string
	return (string.gsub(s, "兩", "二"))
end

-- Chinese numeral (<= 99) + measure word, e.g. ZN(2, "杯") -> 兩杯
function Seg.ZN(n: number, measure: string?, en: string?): any
	local w
	if n <= 10 then
		w = NUM_ZH[n]
	elseif n < 20 then
		w = "十" .. (if n % 10 > 0 then er(NUM_ZH[n % 10]) else "")
	else
		w = er(NUM_ZH[n // 10]) .. "十" .. (if n % 10 > 0 then er(NUM_ZH[n % 10]) else "")
	end
	local s = copy(Seg.S(w .. (measure or "")))
	s.en = en or (tostring(n) .. (if measure then " (" .. (Seg.S(measure).en or measure) .. ")" else ""))
	return s
end

-- Chinese numeral for 0..9999 (85 -> 八十五, 105 -> 一百零五, 120 -> 一百二十)
function Seg.zhNumber(n: number): string
	n = math.max(0, math.floor(n))
	if n == 0 then
		return "零"
	end
	local D = { [0] = "零", "一", "二", "三", "四", "五", "六", "七", "八", "九" }
	local th, hu, te, on = n // 1000 % 10, n // 100 % 10, n // 10 % 10, n % 10
	local out = ""
	if th > 0 then
		out ..= (if th == 2 then "兩" else D[th]) .. "千"
	end
	if hu > 0 then
		out ..= (if hu == 2 then "兩" else D[hu]) .. "百"
	elseif th > 0 and (te > 0 or on > 0) then
		out ..= "零"
	end
	if te > 0 then
		out ..= (if te == 1 and th == 0 and hu == 0 then "" else D[te]) .. "十"
	elseif hu > 0 and on > 0 then
		out ..= "零"
	end
	if on > 0 then
		out ..= D[on]
	end
	return out
end

-- Money written in Chinese, e.g. MONEY(85) -> 八十五元 ("NT$85")
function Seg.MONEY(n: number): any
	local s = copy(Seg.S(Seg.zhNumber(n) .. "元"))
	s.en = "NT$" .. tostring(math.round(n))
	return s
end

function Seg.text(segs: { any }?): string
	local t = {}
	for _, s in segs or {} do
		table.insert(t, s.w or "")
	end
	return table.concat(t)
end

function Seg.asSegs(x: any): { any }
	if x == nil then
		return {}
	end
	if typeof(x) == "string" then
		return { Seg.S(x) }
	end
	if typeof(x) == "table" then
		if typeof(x.w) == "string" then
			return { x }
		end
		local out = {}
		for _, s in x do
			if typeof(s) == "table" and typeof(s.w) == "string" then
				table.insert(out, s)
			end
		end
		return out
	end
	return {}
end

-- Concatenate seg lists, putting a plain space between non-empty parts.
function Seg.join(parts: { { any } }): { any }
	local out = {}
	for _, p in parts do
		if #p > 0 then
			if #out > 0 then
				table.insert(out, Seg.P(" "))
			end
			for _, s in p do
				table.insert(out, s)
			end
		end
	end
	return out
end

function Seg.concat(...: { any }): { any }
	local out = {}
	for _, p in { ... } do
		for _, s in p do
			table.insert(out, s)
		end
	end
	return out
end

return Seg
