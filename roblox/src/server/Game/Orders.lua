--!strict
-- Order offers (data/orders.json rules), printed slips, distractor bags and pay.
-- Port of js/game/orders.js. Orders hold ids only (DataStore-safe); segs are built for display.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local Seg = require(Shared.Seg)
local Route = require(Shared.Route)
local Config = require(Shared.Config)
local Util = require(script.Parent.Util)

local S, P = Seg.S, Seg.P
local pick, rnd, shuffle, wpick, chance = Util.pick, Util.rnd, Util.shuffle, Util.wpick, Util.chance

local O = {
	rules = Data.load("orders").rules,
	pay = Data.load("orders").pay,
	orderNumber = Data.load("orders").orderNumber,
	quantityWords = Data.load("orders").quantityWords,
	quantityStyle = Data.load("orders").quantityStyle,
	slip = Data.load("orders").slip,
	surnames = Data.load("orders").surnames,
	distractors = Data.load("orders").distractors,
	restaurantWeights = Data.load("orders").restaurantWeights,
	offersPerRefresh = Data.load("orders").offersPerRefresh,
	noteChance = Data.load("orders").noteChance,
}

local restaurants = Data.load("restaurants").restaurants :: { any }
local addresses = Data.load("addresses").addresses :: { any }
local notes = Data.load("notes").notes :: { any }

local Orders = {}

-- ---------- lookups ----------
local byRestaurant: { [string]: any } = {}
for _, r in restaurants do
	byRestaurant[r.id] = r
end
local byAddress: { [string]: any } = {}
for _, a in addresses do
	byAddress[a.id] = a
end
local byNote: { [string]: any } = {}
for _, n in notes do
	byNote[n.id] = n
end
function Orders.restaurant(id: string): any
	return byRestaurant[id]
end
function Orders.address(id: string): any
	return byAddress[id]
end
function Orders.note(id: string?): any
	return id and byNote[id] or nil
end
Orders.restaurants = restaurants
Orders.addresses = addresses

local function rules(r: any): any
	return (O.rules and O.rules[r.id]) or {}
end

-- ---------- options ----------
local function optList(r: any, kind: string): { any }
	local src = (r.options and r.options[kind]) or {}
	local out = {}
	for i, o in src do
		local label = Seg.asSegs(o.label)
		if #label > 0 then
			table.insert(out, { id = o.id or ("o" .. i), label = label, en = o.en or "" })
		end
	end
	return out
end
local function optIds(r: any, kind: string): { string }
	local out = {}
	for _, o in optList(r, kind) do
		table.insert(out, o.id)
	end
	return out
end
local function optBy(r: any, kind: string, id: string?): any
	for _, o in optList(r, kind) do
		if o.id == id then
			return o
		end
	end
	return nil
end
local function itemOf(r: any, id: string): any
	for _, it in r.items do
		if it.id == id then
			return it
		end
	end
	return nil
end
local function sizesOf(item: any): { string }?
	if typeof(item.sizes) == "table" and #item.sizes > 0 then
		return item.sizes
	end
	return nil
end
-- Per-line option kinds (milkshack: size, sugar, ice).
local function lineKinds(r: any): { string }
	local rl = rules(r)
	local src = if typeof(rl.perLine) == "table" then rl.perLine else { "size", "sugar", "ice" }
	local out = {}
	for _, k in src do
		if #optList(r, k) > 0 then
			table.insert(out, k)
		end
	end
	return out
end
local function iceAllowed(r: any, item: any): { string }
	local l = optIds(r, "ice")
	if not item.coldOnly then
		return l
	end
	local out = {}
	for _, id in l do
		if id ~= "hot" then
			table.insert(out, id)
		end
	end
	return out
end

local function makeLine(r: any, item: any): any
	local rl = rules(r)
	local opts: { [string]: string } = {}
	for _, k in lineKinds(r) do
		if k == "size" then
			local s = sizesOf(item)
			local ok = {}
			for _, x in optIds(r, "size") do
				if not s or table.find(s, x) then
					table.insert(ok, x)
				end
			end
			if #ok > 0 then
				opts.size = pick(ok)
			end
		elseif k == "sugar" then
			opts.sugar = wpick(rl.sugarWeights, optIds(r, "sugar"))
		elseif k == "ice" then
			opts.ice = wpick(rl.iceWeights, iceAllowed(r, item))
		else
			local l = optIds(r, k)
			if #l > 0 then
				opts[k] = pick(l)
			end
		end
	end
	local qty = 1
	if rl.lineQty then
		qty = tonumber(wpick(rl.lineQty)) or 1
	elseif chance(0.25) then
		qty = 2
	end
	return { itemId = item.id, qty = qty, opts = opts }
end

-- ---------- generation ----------
local seq = 0
local function orderNumber(): string
	local cfg = O.orderNumber or {}
	local letters = if typeof(cfg.letters) == "table" and #cfg.letters > 0 then cfg.letters else { "A", "B", "C" }
	local mn, mx = tonumber(cfg.min) or 10, tonumber(cfg.max) or 99
	return "#" .. pick(letters) .. tostring(mn + rnd(mx - mn + 1))
end

function Orders.eligibleRestaurants(license: number): { any }
	local out = {}
	for _, r in restaurants do
		if (tonumber(r.licenseRequired) or 0) <= license and #r.items > 0 then
			table.insert(out, r)
		end
	end
	return out
end

function Orders.customerSegs(a: any): { any }
	local c = a.customer or {}
	if typeof(c.name) == "table" and #c.name > 0 then
		return Seg.asSegs(c.name)
	end
	local sur = Seg.asSegs(c.surname)
	if #sur == 0 then
		sur = { S("陳") }
	end
	local title = Seg.asSegs(c.titleSegs)
	if #title == 0 then
		title = { S(c.title or "先生") }
	end
	return Seg.concat(sur, title)
end

local function notesFor(r: any, a: any): { any }
	local out = {}
	for _, n in notes do
		local okR = typeof(n.restaurants) ~= "table" or table.find(n.restaurants, r.id) ~= nil
		local okF = n.floor == nil or tonumber(n.floor) == tonumber(a.floor)
		if okR and okF then
			table.insert(out, n)
		end
	end
	return out
end

function Orders.payFor(r: any, nLines: number, dist: number): number
	local p = O.pay or {}
	local per = p.perMapUnits or { units = 100, ntd = 5 }
	local base = (tonumber(r.payBase) or 70)
		+ (tonumber(p.perExtraLine) or 10) * math.max(0, nLines - 1)
		+ math.floor(dist / (tonumber(per.units) or 100)) * (tonumber(per.ntd) or 5)
	return math.max(tonumber(p.min) or 60, math.min(tonumber(p.max) or 120, math.round(base)))
end

function Orders.generate(r: any, usedAddr: { [string]: boolean }?): any
	local used = usedAddr or {}
	local rl = rules(r)
	local mn = tonumber(rl.itemsMin) or 1
	local mx = math.min(tonumber(rl.itemsMax) or 2, #r.items)
	local allowed = {}
	for _, k in { "1", "2", "3" } do
		if tonumber(k) :: number <= mx then
			table.insert(allowed, k)
		end
	end
	local nLines = math.max(mn, math.min(mx, tonumber(wpick({ ["1"] = 5, ["2"] = 3.5, ["3"] = 1.5 }, allowed)) or 1))
	local chosen = {}
	if typeof(rl.mustInclude) == "table" and #rl.mustInclude > 0 then
		local must = {}
		for _, it in r.items do
			if table.find(rl.mustInclude, it.id) then
				table.insert(must, it)
			end
		end
		if #must > 0 then
			table.insert(chosen, pick(must))
		end
	end
	for _, it in shuffle(table.clone(r.items)) do
		if #chosen >= nLines then
			break
		end
		if not table.find(chosen, it) then
			table.insert(chosen, it)
		end
	end
	local lines = {}
	for _, it in chosen do
		table.insert(lines, makeLine(r, it))
	end
	if rl.maxCups then
		local tot = 0
		for _, l in lines do
			tot += l.qty
		end
		for _, l in lines do
			while tot > rl.maxCups and l.qty > 1 do
				l.qty -= 1
				tot -= 1
			end
		end
	end
	local orderOpts: any = { addons = {} }
	if typeof(rl.perOrder) == "table" then
		for _, k in rl.perOrder do
			if k == "spice" then
				local l = optIds(r, "spice")
				if #l > 0 then
					orderOpts.spice = wpick(rl.spiceWeights, l)
				end
			elseif k == "addons" then
				for _, o in optList(r, "addons") do
					local c = (rl.addonChance and rl.addonChance[o.id]) or 0.3
					if chance(c) then
						table.insert(orderOpts.addons, o.id)
					end
				end
			end
		end
	end
	local free = {}
	for _, a in addresses do
		if not used[a.id] then
			table.insert(free, a)
		end
	end
	local a = pick(if #free > 0 then free else addresses)
	local ns = notesFor(r, a)
	local noteChance = if O.noteChance ~= nil then tonumber(O.noteChance) or 0.6 else 0.6
	local n = if #ns > 0 and chance(noteChance) then pick(ns) else nil
	local slipCfg = O.slip or {}
	local custChance = if slipCfg.customerChance ~= nil then tonumber(slipCfg.customerChance) or 0.6 else 0.6
	local qs = O.quantityStyle or { zh = 0.6, x = 0.4 }
	local zh, x = tonumber(qs.zh) or 0.6, tonumber(qs.x) or 0.4
	local dist = Route.route("shop:" .. r.id, "alley:" .. a.id).length
	seq += 1
	return {
		id = string.format("o%x%x", os.time(), seq),
		number = orderNumber(),
		restaurantId = r.id,
		addressId = a.id,
		noteId = n and n.id or nil,
		lines = lines,
		orderOpts = orderOpts,
		qtyStyle = if chance(zh / (zh + x)) then "zh" else "x",
		showCustomer = chance(custChance),
		base = Orders.payFor(r, #lines, dist),
		dist = dist,
		phase = "offer",
		errors = 0,
		errorKinds = {},
	}
end

function Orders.makeOffers(license: number, count: number?): { any }
	local n = count or tonumber(O.offersPerRefresh) or 3
	local rs = Orders.eligibleRestaurants(license)
	if #rs == 0 or #addresses == 0 then
		return {}
	end
	local ids = {}
	for _, r in rs do
		table.insert(ids, r.id)
	end
	local used = {}
	local out = {}
	for _ = 1, n do
		local id = wpick(O.restaurantWeights, ids)
		local r = (id and byRestaurant[id]) or pick(rs)
		local o = Orders.generate(r, used)
		used[o.addressId] = true
		table.insert(out, o)
	end
	return out
end

-- ---------- segs ----------
local function qtySegs(item: any, qty: number, style: string): { any }
	if style == "x" then
		return if qty > 1 then { P("×" .. qty) } else {}
	end
	local mw = item.mw or item.measure or "份"
	local qw = O.quantityWords and O.quantityWords[mw] and O.quantityWords[mw][tostring(qty)]
	if qw then
		return Seg.asSegs(qw)
	end
	return { Seg.ZN(qty, mw) }
end

-- One printed line for an order line. style: "zh" (兩杯) or "x" (×2)
function Orders.lineSegs(line: any, r: any, style: string?): { any }
	local item = itemOf(r, line.itemId)
	if not item then
		return { P("?") }
	end
	local fmt = (O.slip and O.slip.itemLine and O.slip.itemLine[r.id])
	if not fmt then
		fmt = { "name" }
		for _, k in lineKinds(r) do
			table.insert(fmt, k)
		end
		table.insert(fmt, "qty")
	end
	local parts = {}
	for _, f in fmt do
		if f == "name" then
			table.insert(parts, Seg.asSegs(item.name))
		elseif f == "slipName" then
			local s = Seg.asSegs(item.slip)
			table.insert(parts, if #s > 0 then s else Seg.asSegs(item.name))
		elseif f == "qty" then
			table.insert(parts, qtySegs(item, line.qty, style or "zh"))
		elseif line.opts and line.opts[f] ~= nil then
			local o = optBy(r, f, line.opts[f])
			if o then
				table.insert(parts, o.label)
			end
		end
	end
	return Seg.join(parts)
end

-- The whole-order options line (e.g. 鹽酥雞: 小辣 加九層塔) or nil
function Orders.orderOptSegs(slip: any, r: any): { any }?
	local fmt = O.slip and O.slip.orderOptionsLine and O.slip.orderOptionsLine[r.id]
	if not fmt or not slip.orderOpts then
		return nil
	end
	local parts = {}
	for _, f in fmt do
		if f == "addons" then
			for _, id in slip.orderOpts.addons or {} do
				local o = optBy(r, "addons", id)
				if o then
					table.insert(parts, o.label)
				end
			end
		elseif slip.orderOpts[f] ~= nil then
			local o = optBy(r, f, slip.orderOpts[f])
			if o then
				table.insert(parts, o.label)
			end
		end
	end
	return if #parts > 0 then Seg.join(parts) else nil
end

function Orders.lineEn(line: any, r: any): string
	local item = itemOf(r, line.itemId)
	if not item then
		return ""
	end
	local o = {}
	for _, k in lineKinds(r) do
		local id = line.opts and line.opts[k]
		local opt = id and optBy(r, k, id)
		if opt and opt.en ~= "" then
			table.insert(o, opt.en)
		end
	end
	local name = item.slipEn or item.nameEn or Seg.text(item.name)
	return string.format("%d × %s%s", line.qty, name, if #o > 0 then " (" .. table.concat(o, ", ") .. ")" else "")
end

-- ---------- distractor bags ----------
local function cloneSlip(s: any): any
	local lines = {}
	for _, l in s.lines do
		table.insert(lines, { itemId = l.itemId, qty = l.qty, opts = table.clone(l.opts or {}) })
	end
	local oo = table.clone(s.orderOpts or {})
	oo.addons = table.clone((s.orderOpts and s.orderOpts.addons) or {})
	return { number = s.number, lines = lines, orderOpts = oo, customer = s.customer, qtyStyle = s.qtyStyle }
end

local function slipOf(order: any): any
	local s = cloneSlip(order)
	s.customer = if order.showCustomer then Orders.customerSegs(byAddress[order.addressId]) else nil
	s.qtyStyle = order.qtyStyle
	return s
end

local function sig(s: any): string
	local parts = { s.number }
	for _, l in s.lines do
		local kv = {}
		for k, v in l.opts do
			table.insert(kv, k .. "=" .. tostring(v))
		end
		table.sort(kv)
		table.insert(parts, l.itemId .. "x" .. l.qty .. "[" .. table.concat(kv, ",") .. "]")
	end
	table.insert(parts, tostring(s.orderOpts.spice or ""))
	local ad = table.clone(s.orderOpts.addons or {})
	table.sort(ad)
	table.insert(parts, table.concat(ad, ","))
	table.insert(parts, if s.customer then Seg.text(s.customer) else "")
	return table.concat(parts, "|")
end

local function stepIn(list: { string }, cur: string): string?
	local i = table.find(list, cur)
	if not i then
		return if #list > 0 then pick(list) else nil
	end
	local opts = {}
	if list[i - 1] then
		table.insert(opts, list[i - 1])
	end
	if list[i + 1] then
		table.insert(opts, list[i + 1])
	end
	return if #opts > 0 then pick(opts) else nil
end

local function mutate(src: any, kind: string, r: any): any?
	local d = cloneSlip(src)
	local li = rnd(#d.lines) + 1
	local line = d.lines[li]
	local item = itemOf(r, line.itemId)
	if kind == "item" then
		local inOrder = {}
		for _, l in d.lines do
			inOrder[l.itemId] = true
		end
		local conf = {}
		for _, id in (item and item.confusable) or {} do
			local it = itemOf(r, id)
			if it and not inOrder[it.id] then
				table.insert(conf, it)
			end
		end
		local pool = conf
		if #pool == 0 then
			for _, it in r.items do
				if not inOrder[it.id] then
					table.insert(pool, it)
				end
			end
		end
		for _, it in shuffle(pool) do
			local s = sizesOf(it)
			local sizeOk = not (line.opts.size and s and not table.find(s, line.opts.size))
			local iceOk = not (line.opts.ice == "hot" and it.coldOnly)
			if sizeOk and iceOk then
				line.itemId = it.id
				return d
			end
		end
		return nil
	elseif kind == "size" then
		local function flip(l: any): boolean
			local it = itemOf(r, l.itemId)
			local s = it and sizesOf(it)
			if l.opts.size and s and #s > 1 then
				for _, x in s do
					if x ~= l.opts.size then
						l.opts.size = x
						return true
					end
				end
			end
			return false
		end
		if flip(line) then
			return d
		end
		for _, l in d.lines do
			if flip(l) then
				return d
			end
		end
		return nil
	elseif kind == "sugar" then
		if line.opts.sugar == nil then
			return nil
		end
		local v = stepIn(optIds(r, "sugar"), line.opts.sugar)
		if not v then
			return nil
		end
		line.opts.sugar = v
		return d
	elseif kind == "ice" then
		if line.opts.ice == nil then
			return nil
		end
		if line.opts.ice == "hot" then
			line.opts.ice = "none"
			return d
		end
		local cold = {}
		for _, id in optIds(r, "ice") do
			if id ~= "hot" then
				table.insert(cold, id)
			end
		end
		local v = stepIn(cold, line.opts.ice)
		if not v then
			return nil
		end
		line.opts.ice = v
		return d
	elseif kind == "qty" then
		local up = line.qty < 3 and (line.qty == 1 or chance(0.5))
		line.qty = if up then line.qty + 1 else line.qty - 1
		return if line.qty >= 1 then d else nil
	elseif kind == "spice" then
		if d.orderOpts.spice == nil then
			return nil
		end
		local v = stepIn(optIds(r, "spice"), d.orderOpts.spice)
		if not v then
			return nil
		end
		d.orderOpts.spice = v
		return d
	elseif kind == "addon" then
		local l = optIds(r, "addons")
		if #l == 0 then
			return nil
		end
		local id = pick(l)
		local i = table.find(d.orderOpts.addons, id)
		if i then
			table.remove(d.orderOpts.addons, i)
		else
			table.insert(d.orderOpts.addons, id)
		end
		return d
	elseif kind == "dropLine" then
		if #d.lines < 2 then
			return nil
		end
		table.remove(d.lines, li)
		return d
	elseif kind == "orderNumber" then
		local letter, num = string.match(src.number, "^#([A-Z]+)(%d+)$")
		if not letter or not num then
			d.number = orderNumber()
			return d
		end
		local letters = (O.orderNumber and O.orderNumber.letters) or { "A", "B", "C" }
		if chance(0.35) then
			local other = {}
			for _, x in letters do
				if x ~= letter then
					table.insert(other, x)
				end
			end
			if #other > 0 then
				d.number = "#" .. pick(other) .. num
				return d
			end
		end
		local a, b = string.sub(num, 1, 1), string.sub(num, 2, 2)
		if #num == 2 and a ~= b and b ~= "0" then
			d.number = "#" .. letter .. b .. a -- swapped digits: the classic misread
		else
			local i = rnd(#num) + 1
			local digit = (tonumber(string.sub(num, i, i)) :: number + 1 + rnd(8)) % 10
			local nn = string.sub(num, 1, i - 1) .. tostring(digit) .. string.sub(num, i + 1)
			if string.sub(nn, 1, 1) == "0" then
				return nil
			end
			d.number = "#" .. letter .. nn
		end
		return d
	elseif kind == "customer" then
		if not src.customer then
			return nil
		end
		local cur = Seg.text({ src.customer[1] })
		local sur = {}
		for k, segs in O.surnames or {} do
			if k ~= cur then
				table.insert(sur, segs)
			end
		end
		if #sur == 0 then
			return nil
		end
		local rest = {}
		for i = 2, #src.customer do
			table.insert(rest, src.customer[i])
		end
		d.customer = Seg.concat(Seg.asSegs(pick(sur)), rest)
		return d
	end
	return nil
end

local DEFAULT_MUT = { item = 3, size = 2, sugar = 3, ice = 3, qty = 2, spice = 3, addon = 2, dropLine = 1, orderNumber = 1, customer = 1 }

-- The real slip plus 3-5 wrong ones. Each wrong bag differs from the order by 1-3 things (no duplicates),
-- so some are obviously wrong and some are close calls. Returned shuffled, with ids that don't reveal
-- which is right: { id, correct, diff, slip }.
function Orders.makeBags(order: any): { any }
	local r = byRestaurant[order.restaurantId]
	local correct = slipOf(order)
	local cfg = O.distractors or {}
	local cnt = if typeof(cfg.count) == "table" then cfg.count else { 3, 5 }
	local n = cnt[1] + rnd(cnt[2] - cnt[1] + 1)
	local weights = table.clone((cfg.mutations and cfg.mutations[r.id]) or DEFAULT_MUT)
	if not correct.customer then
		weights.customer = nil
	end
	if #correct.lines < 2 then
		weights.dropLine = nil
	end
	local seen = { [sig(correct)] = true }
	local bags = { { slip = correct, correct = true, diff = nil } }
	local used: { [string]: number } = {}
	local DIFFS = shuffle({ 1, 2, 2, 3, 3, 2, 3 })
	local guard = 0
	while #bags < n + 1 and guard < 400 do
		guard += 1
		local want = DIFFS[((#bags - 1) % #DIFFS) + 1]
		local d = correct
		local kinds: { string } = {}
		for _ = 1, want do
			local w = table.clone(weights)
			for _, key in { "orderNumber", "customer" } do
				if (used[key] or 0) >= 3 or table.find(kinds, key) then
					w[key] = nil
				elseif w[key] ~= nil or (key == "customer" and correct.customer) or key == "orderNumber" then
					w[key] = math.max(w[key] or 0, 5)
				end
			end
			for _, key in kinds do
				w[key] = nil
			end
			if #d.lines < 2 then
				w.dropLine = nil
			end
			local kind = wpick(w)
			if not kind then
				break
			end
			local m = mutate(d, kind, r)
			if m then
				d = m
				table.insert(kinds, kind)
			end
		end
		if #kinds > 0 then
			local key = sig(d)
			if not seen[key] then
				seen[key] = true
				for _, kd in kinds do
					used[kd] = (used[kd] or 0) + 1
				end
				table.insert(bags, { slip = d, correct = false, diff = table.concat(kinds, "+") })
			end
		end
	end
	shuffle(bags)
	for i, b in bags do
		b.id = "bag" .. i -- ids follow the shuffled position, never the correct one first
	end
	return bags
end

-- What the counter prints on a slip (segs only, no answer).
function Orders.slipView(bag: any, r: any): any
	local s = bag.slip
	local lines = {}
	for _, l in s.lines do
		table.insert(lines, Orders.lineSegs(l, r, s.qtyStyle))
	end
	return {
		id = bag.id,
		number = s.number,
		brand = Seg.asSegs(r.name),
		lines = lines,
		opts = Orders.orderOptSegs(s, r),
		customer = s.customer,
	}
end

-- ---------- pay ----------
function Orders.licenseInfo(level: number): any
	return Config.Licenses[math.clamp(level, 0, #Config.Licenses - 1) + 1]
end

function Orders.isNight(clock: number): boolean
	local m = clock % (24 * 60)
	return m >= 21 * 60 or m < 5 * 60
end

-- ctx: { noteOk, deliveredAt, license }
function Orders.computePay(order: any, ctx: any): any
	local lic = Orders.licenseInfo(ctx.license)
	local base = order.base
	local basePay = math.round(base * lic.mult)
	local expected = order.expectedMin or 20
	local took = math.max(0, ctx.deliveredAt - (order.acceptedAt or ctx.deliveredAt))
	local speedTip = if took <= expected then 20 elseif took <= expected * 1.5 then 10 else 0
	local errPenalty = 5 * order.errors
	local n = Orders.note(order.noteId)
	local special = n and n.correctChoice ~= "ring_bell" and n.correctChoice ~= "hand"
	local noteTip = if ctx.noteOk then (if special then 15 else 5) else 0
	local tip = math.max(0, speedTip + noteTip - errPenalty)
	local night = if ctx.license >= 2 and Orders.isNight(ctx.deliveredAt) then 20 else 0
	local stars = 5 - math.min(3, order.errors) - (if ctx.noteOk then 0 else 1) - (if took > expected * 1.5 then 1 else 0)
	stars = math.clamp(stars, 1, 5)
	return {
		base = base,
		mult = lic.mult,
		basePay = basePay,
		speedTip = speedTip,
		noteTip = noteTip,
		errPenalty = errPenalty,
		tip = tip,
		night = night,
		total = basePay + tip + night,
		stars = stars,
		took = math.round(took),
		expected = math.round(expected),
	}
end

-- ---------- phone card view ----------
function Orders.view(order: any, license: number): any
	local r = byRestaurant[order.restaurantId]
	local a = byAddress[order.addressId]
	local n = Orders.note(order.noteId)
	local lic = Orders.licenseInfo(license)
	local lines = {}
	for _, l in order.lines do
		table.insert(lines, Orders.lineSegs(l, r))
	end
	return {
		id = order.id,
		number = order.number,
		phase = order.phase,
		restaurantId = r.id,
		restaurant = Seg.asSegs(r.name),
		restaurantEn = r.nameEn,
		lines = lines,
		opts = Orders.orderOptSegs(order, r),
		address = Seg.asSegs(a.segs),
		customer = Orders.customerSegs(a),
		note = n and Seg.asSegs(n.segs) or nil,
		pay = math.round(order.base * lic.mult),
		base = order.base,
		mult = lic.mult,
		km = string.format("%.1f", order.dist / 1000 * 1.6),
	}
end

return Orders
