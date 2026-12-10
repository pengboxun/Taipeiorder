--!strict
-- Order offers (data/orders.json rules), the customer's slip, the cart you enter at the kiosk, the
-- server-side cart-vs-slip verdict, and pay. Orders hold ids only (DataStore-safe); segs are built
-- for display. City version: a brand's branch (data/city.json restaurants) and a city address.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local Seg = require(Shared.Seg)
local CityMap = require(Shared.CityMap)
local Navigation = require(Shared.Navigation)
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
local addresses = CityMap.data.addresses :: { any }
local branches = CityMap.data.restaurants :: { any }
local notes = Data.load("notes").notes :: { any }

local Orders = {}

-- ---------- lookups ----------
local byRestaurant: { [string]: any } = {}
for _, r in restaurants do
	byRestaurant[r.id] = r
end
local byAddress = CityMap.addresses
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
function Orders.branch(id: string): any
	return CityMap.restaurants[id]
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

local function makeLine(r: any, item: any, pol: any?): any
	local rl = rules(r)
	local opts: { [string]: string } = {}
	local allowedKinds = pol and pol.kinds
	for _, k in lineKinds(r) do
		if allowedKinds and not allowedKinds[k] then
			continue
		end
		if k == "size" then
			local s = sizesOf(item)
			local ok = {}
			for _, x in optIds(r, "size") do
				if not s or table.find(s, x) then
					table.insert(ok, x)
				end
			end
			if #ok > 0 then
				opts.size = if pol and pol.size and table.find(ok, pol.size) then pol.size else pick(ok)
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
	if pol and pol.qtyFixed then
		qty = pol.qtyFixed
	elseif pol and pol.qty then
		qty = tonumber(wpick(pol.qty)) or 1
	elseif rl.lineQty then
		qty = tonumber(wpick(rl.lineQty)) or 1
	elseif chance(0.25) then
		qty = 2
	end
	return { itemId = item.id, qty = qty, opts = opts }
end

-- ---------- stage policy (docs/PROGRESSION.md "Difficulty curve" and "The city grows with the stages") ----------
-- brands: which shops send jobs; maxLines: slip lines; kinds: per-line options on the slip;
-- dMin/dMax: customer leg in metres by route; depth: 0 = street only, 1 = + lanes (巷), 2 = + alleys (弄);
-- street: restaurant branches only on this street (龍泉街 = "lq").
local POLICY: { [number]: any } = {
	[0] = { brands = { milkshack = true }, maxLines = 1, kinds = { size = true }, qty = { ["1"] = 5, ["3"] = 2, ["4"] = 1 },
		dMin = 60, dMax = 300, depth = 0, street = "lq", qtyStyle = "zh", customer = false, perOrder = false },
	[1] = { brands = { milkshack = true }, maxLines = 2, kinds = { size = true }, qty = { ["1"] = 4, ["2"] = 3, ["3"] = 2 },
		dMin = 60, dMax = 300, depth = 0, street = "lq", qtyStyle = "zh", customer = false, perOrder = false },
	[2] = { brands = { milkshack = true }, maxLines = 2, kinds = { size = true, sugar = true, ice = true },
		dMin = 60, dMax = 300, depth = 0, street = "lq", qtyStyle = "zh", customer = false, perOrder = false },
	[3] = { maxLines = 2, dMin = 100, dMax = 500, depth = 0, street = "lq", customer = true },
	[4] = { maxLines = 3, dMin = 200, dMax = 800, depth = 1, customer = true },
	[5] = { depth = 2, customer = true },
}
function Orders.policy(stage: number): any
	return table.clone(POLICY[math.clamp(stage, 0, 5)])
end

-- First three jobs (docs/PROGRESSION.md): scripted single-item orders, the nearest shop, a short ride.
Orders.SCRIPT = {
	{ brand = "milkshack", itemId = "pearl-milk", qtyFixed = 1, tapHint = "珍珠" },
	{ brand = "milkshack", itemId = "winter-melon-qingcha", qtyFixed = 3 },
	{ brand = "milkshack", itemId = "pearl-black-latte", qtyFixed = 1, size = "L" },
}

-- How deep in the lane system an address is: "lq" street 0, "xh.119" lane 1, "ts.40.12" alley 2.
local function depthOf(ent: string?): number
	local _, n = string.gsub(ent or "", "%.", "")
	return n
end
Orders.depthOf = depthOf

-- ---------- generation ----------
local seq = 0
local function orderNumber(): string
	local cfg = O.orderNumber or {}
	local letters = if typeof(cfg.letters) == "table" and #cfg.letters > 0 then cfg.letters else { "A", "B", "C" }
	local mn, mx = tonumber(cfg.min) or 10, tonumber(cfg.max) or 99
	return "#" .. pick(letters) .. tostring(mn + rnd(mx - mn + 1))
end

function Orders.eligibleRestaurants(pol: any): { any }
	local out = {}
	for _, r in restaurants do
		if (not pol.brands or pol.brands[r.id]) and #r.items > 0 then
			table.insert(out, r)
		end
	end
	return out
end

local surnameIds: { string } = {}
for k in O.surnames or {} do
	table.insert(surnameIds, k)
end
table.sort(surnameIds)
local titleIds: { string } = {}
for k in Data.load("orders").titles or {} do
	table.insert(titleIds, k)
end
table.sort(titleIds)

function Orders.customerSegs(o: any): { any }
	local sur = Seg.asSegs((O.surnames or {})[o.surname or ""])
	if #sur == 0 then
		sur = { S(o.surname or "陳") }
	end
	local title = Seg.asSegs((Data.load("orders").titles or {})[o.title or ""])
	if #title == 0 then
		title = { S(o.title or "先生") }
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
	local per = p.perMetres or { units = 100, ntd = 5 } -- NT$5 per 100 m of the customer leg
	local base = (tonumber(r.payBase) or 70)
		+ (tonumber(p.perExtraLine) or 10) * math.max(0, nLines - 1)
		+ math.floor(dist / (tonumber(per.units) or 100)) * (tonumber(per.ntd) or 5)
	return math.max(tonumber(p.min) or 60, math.min(tonumber(p.max) or 120, math.round(base)))
end

local distCache: { [string]: { [string]: number } } = {} -- branch -> address -> route metres

-- pol: the stage policy (Orders.policy), optionally with a scripted job's fields (itemId, qtyFixed,
-- size, tapHint, nearest = pick the closest qualifying address).
function Orders.generate(r: any, branch: any, usedAddr: { [string]: boolean }?, pol: any?): any
	local used = usedAddr or {}
	local P_ = pol or Orders.policy(5)
	local rl = rules(r)
	local mn = tonumber(rl.itemsMin) or 1
	local mx = math.min(tonumber(rl.itemsMax) or 2, #r.items, P_.maxLines or 99)
	mn = math.min(mn, mx)
	local allowed = {}
	for _, k in { "1", "2", "3" } do
		if tonumber(k) :: number <= mx then
			table.insert(allowed, k)
		end
	end
	local nLines = math.max(mn, math.min(mx, tonumber(wpick({ ["1"] = 5, ["2"] = 3.5, ["3"] = 1.5 }, allowed)) or 1))
	local chosen = {}
	if P_.itemId then
		local it = itemOf(r, P_.itemId)
		if it then
			table.insert(chosen, it)
			nLines = 1
		end
	end
	if #chosen == 0 and typeof(rl.mustInclude) == "table" and #rl.mustInclude > 0 then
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
		table.insert(lines, makeLine(r, it, P_))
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
	if typeof(rl.perOrder) == "table" and P_.perOrder ~= false then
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
	-- customer: a city address at a stage-appropriate route distance and lane depth from the branch
	local br = branch
	local dMin = P_.dMin or Config.CustomerMinM
	local dMax = P_.dMax or Config.CustomerMaxM
	local maxDepth = P_.depth or 2
	local near, any = {}, {}
	local cache = distCache[br.id]
	if not cache then
		cache = {}
		distCache[br.id] = cache
	end
	for _, a in addresses do
		if not used[a.id] and depthOf(a.ent) <= maxDepth then
			local d = cache[a.id] or Navigation.distance(br, a)
			cache[a.id] = d
			if d >= 40 then
				table.insert(any, { a = a, d = d })
			end
			if d >= dMin and d <= dMax then
				table.insert(near, { a = a, d = d })
			end
		end
	end
	if #any == 0 then -- every address used: ignore the depth rule rather than fail
		for _, a in addresses do
			local d = cache[a.id] or Navigation.distance(br, a)
			cache[a.id] = d
			table.insert(any, { a = a, d = d })
		end
	end
	local choice
	if P_.nearest then
		table.sort(any, function(x, y)
			return x.d < y.d
		end)
		for _, c in any do
			if c.d >= dMin then
				choice = c
				break
			end
		end
		choice = choice or any[1]
	elseif #near > 0 then
		choice = pick(near)
	else
		local mid = (dMin + dMax) / 2
		choice = any[1]
		for _, c in any do
			if math.abs(c.d - mid) < math.abs(choice.d - mid) then
				choice = c
			end
		end
	end
	local a = choice.a
	local dist = choice.d
	local slipCfg = O.slip or {}
	local custChance = if slipCfg.customerChance ~= nil then tonumber(slipCfg.customerChance) or 0.6 else 0.6
	local qs = O.quantityStyle or { zh = 0.6, x = 0.4 }
	local zh, x = tonumber(qs.zh) or 0.6, tonumber(qs.x) or 0.4
	local kinds = {}
	for _, k in lineKinds(r) do
		if not P_.kinds or P_.kinds[k] then
			table.insert(kinds, k)
		end
	end
	seq += 1
	return {
		id = string.format("o%x%x", os.time(), seq),
		number = orderNumber(),
		restaurantId = r.id, -- brand (menu)
		branchId = branch.id, -- where to order it
		addressId = a.id,
		floor = a.floor,
		surname = pick(surnameIds),
		title = pick(titleIds),
		noteId = nil, -- door notes are off in the city version for now (n is unused)
		lines = lines,
		orderOpts = orderOpts,
		kinds = kinds, -- per-line options this slip uses (the kiosk shows only these)
		perOrder = P_.perOrder ~= false,
		qtyStyle = P_.qtyStyle or (if chance(zh / (zh + x)) then "zh" else "x"),
		showCustomer = P_.customer ~= false and chance(custChance),
		tapHint = P_.tapHint,
		base = Orders.payFor(r, #lines, dist),
		dist = dist,
		phase = "offer",
		errors = 0,
		errorKinds = {},
		uses = {},
		lookups = {},
	}
end

-- Offers for a stage. `from`: where the player is (a Navigation place). `score(order)` (lower is better)
-- lets the caller steer word load and review words: each offer keeps the best of a few candidates.
-- `script`: a scripted first job (one offer, the nearest branch, the nearest address).
function Orders.makeOffers(pol: any, from: any?, count: number?, score: ((any) -> number)?, script: any?): { any }
	local n = if script then 1 else (count or tonumber(O.offersPerRefresh) or 3)
	local rs = Orders.eligibleRestaurants(pol)
	if script then
		rs = { byRestaurant[script.brand] }
	end
	if #rs == 0 or #addresses == 0 then
		return {}
	end
	local ids = {}
	for _, r in rs do
		table.insert(ids, r.id)
	end
	local used, usedBranch = {}, {}
	local out = {}
	for _ = 1, n do
		local id = wpick(O.restaurantWeights, ids)
		local r = (id and byRestaurant[id]) or pick(rs)
		local opts, all = {}, {}
		for _, b in branches do
			if b.brand == r.id and not usedBranch[b.id] and (not pol.street or b.ent == pol.street) then
				local d = if from then Navigation.distance(from, b) else 0
				table.insert(all, { b = b, d = d })
				if d <= Config.RestaurantMaxM then
					table.insert(opts, b)
				end
			end
		end
		if #all == 0 then
			for _, b in branches do
				if b.brand == r.id then
					table.insert(all, { b = b, d = if from then Navigation.distance(from, b) else 0 })
				end
			end
		end
		local b
		if script or #opts == 0 then
			table.sort(all, function(x, y)
				return x.d < y.d
			end)
			b = all[1].b
		else
			b = pick(opts)
		end
		usedBranch[b.id] = true
		local p2 = table.clone(pol)
		if script then
			for k, v in script do
				p2[k] = v
			end
			p2.nearest = true
			p2.dMax = 250
		end
		local best, bestScore = nil, math.huge
		for _ = 1, if score and not script then 6 else 1 do
			local o = Orders.generate(r, b, used, p2)
			local sc = if score then score(o) else 0
			if sc < bestScore then
				best, bestScore = o, sc
			end
		end
		local o = best :: any
		o.toShop = if from then math.round(Navigation.distance(from, b)) else nil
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

-- ---------- the kiosk menu (what the cart UI may offer; carries no answer) ----------
function Orders.menuView(brandId: string): any
	local r = byRestaurant[brandId]
	if not r then
		return nil
	end
	local rl = rules(r)
	local items = {}
	for _, it in r.items do
		table.insert(items, {
			id = it.id,
			name = Seg.asSegs(it.name),
			en = it.nameEn or Seg.text(it.name),
			sizes = sizesOf(it),
			coldOnly = it.coldOnly == true,
			mw = it.mw or it.measure or "份",
		})
	end
	local options = {}
	local perOrder = if typeof(rl.perOrder) == "table" then rl.perOrder else {}
	for _, k in lineKinds(r) do
		options[k] = optList(r, k)
	end
	for _, k in perOrder do
		options[k] = optList(r, k)
	end
	return { brand = Seg.asSegs(r.name), brandId = r.id, items = items, perLine = lineKinds(r), perOrder = perOrder, options = options }
end

-- Client carts are untrusted: keep only known items/options, clamp quantities.
function Orders.sanitizeCart(brandId: string, cart: any): any?
	local r = byRestaurant[brandId]
	if not r or typeof(cart) ~= "table" or typeof(cart.lines) ~= "table" then
		return nil
	end
	local lines = {}
	for i, l in cart.lines do
		if i > 8 then
			break
		end
		if typeof(l) == "table" and typeof(l.itemId) == "string" then
			local item = itemOf(r, l.itemId)
			if item then
				local qty = math.clamp(math.floor(tonumber(l.qty) or 1), 1, 9)
				local opts = {}
				for _, k in lineKinds(r) do
					local v = typeof(l.opts) == "table" and l.opts[k]
					if typeof(v) == "string" and optBy(r, k, v) then
						opts[k] = v
					end
				end
				table.insert(lines, { itemId = item.id, qty = qty, opts = opts })
			end
		end
	end
	local oo: any = { addons = {} }
	local src = typeof(cart.orderOpts) == "table" and cart.orderOpts or {}
	local rl = rules(r)
	for _, k in (if typeof(rl.perOrder) == "table" then rl.perOrder else {}) do
		if k == "addons" then
			if typeof(src.addons) == "table" then
				for _, id in src.addons do
					if typeof(id) == "string" and optBy(r, "addons", id) and not table.find(oo.addons, id) then
						table.insert(oo.addons, id)
					end
				end
			end
		elseif typeof(src[k]) == "string" and optBy(r, k, src[k]) then
			oo[k] = src[k]
		end
	end
	return { lines = lines, orderOpts = oo }
end

-- ---------- the verdict at the door (server only) ----------
local SEV = { none = 0, minor = 1, medium = 2, major = 3 }
Orders.SEVERITY = SEV
local LINE_SEV = { size = "medium" } -- every other per-line option (sugar, ice, ...) is minor

export type Diff = { kind: string, sev: string, item: string?, got: string?, want: string?, gotQty: number?, wantQty: number? }

-- Compare the cart with the slip. Returns (worst severity name, diffs sorted worst first).
function Orders.compare(order: any, cart: any): (string, { Diff })
	local r = byRestaurant[order.restaurantId]
	local diffs: { Diff } = {}
	local cartLines = (cart and cart.lines) or {}
	local usedCart: { [number]: boolean } = {}
	local unmatchedSlip = {}
	local kinds = lineKinds(r)
	local function optDiffs(a: any, b: any): number
		local n = 0
		for _, k in kinds do
			if (a.opts or {})[k] ~= (b.opts or {})[k] then
				n += 1
			end
		end
		return n + (if a.qty ~= b.qty then 1 else 0)
	end
	for _, sl in order.lines do
		local best, bestScore = nil, math.huge
		for j, cl in cartLines do
			if not usedCart[j] and cl.itemId == sl.itemId then
				local sc = optDiffs(sl, cl)
				if sc < bestScore then
					best, bestScore = j, sc
				end
			end
		end
		if best then
			usedCart[best] = true
			local cl = cartLines[best]
			if cl.qty ~= sl.qty then
				table.insert(diffs, { kind = "qty", sev = "major", item = sl.itemId, gotQty = cl.qty, wantQty = sl.qty })
			end
			for _, k in kinds do
				local want, got = (sl.opts or {})[k], (cl.opts or {})[k]
				if want ~= nil and want ~= got then
					table.insert(diffs, { kind = k, sev = LINE_SEV[k] or "minor", item = sl.itemId, want = want, got = got })
				end
			end
		else
			table.insert(unmatchedSlip, sl)
		end
	end
	local extraCart = {}
	for j, cl in cartLines do
		if not usedCart[j] then
			table.insert(extraCart, cl)
		end
	end
	-- pair leftovers as "wrong item", then the rest are missing / extra
	while #unmatchedSlip > 0 and #extraCart > 0 do
		local sl, cl = table.remove(unmatchedSlip, 1), table.remove(extraCart, 1)
		table.insert(diffs, { kind = "item", sev = "major", want = sl.itemId, got = cl.itemId, item = sl.itemId })
	end
	for _, sl in unmatchedSlip do
		table.insert(diffs, { kind = "missing", sev = "major", item = sl.itemId, wantQty = sl.qty })
	end
	for _, cl in extraCart do
		table.insert(diffs, { kind = "extra", sev = "major", item = cl.itemId, gotQty = cl.qty })
	end
	-- whole-order options
	local so, co = order.orderOpts or {}, (cart and cart.orderOpts) or {}
	for k, want in so do
		if k ~= "addons" and co[k] ~= want then
			table.insert(diffs, { kind = k, sev = "minor", want = want, got = co[k] })
		end
	end
	for _, id in so.addons or {} do
		if not table.find(co.addons or {}, id) then
			table.insert(diffs, { kind = "addonMissing", sev = "minor", want = id })
		end
	end
	for _, id in co.addons or {} do
		if not table.find(so.addons or {}, id) then
			table.insert(diffs, { kind = "addonExtra", sev = "minor", got = id })
		end
	end
	table.sort(diffs, function(a, b)
		return SEV[a.sev] > SEV[b.sev]
	end)
	local worst = if #diffs > 0 then diffs[1].sev else "none"
	return worst, diffs
end

-- The customer's reaction (glossed Chinese) naming the worst mistake, plus an English line.
function Orders.reaction(order: any, worst: string, diffs: { Diff }): ({ any }, string)
	local r = byRestaurant[order.restaurantId]
	local function itemSegs(id: string?): { any }
		local it = id and itemOf(r, id)
		return if it then Seg.asSegs(it.name) else { S("這個") }
	end
	local function itemEn(id: string?): string
		local it = id and itemOf(r, id)
		return if it then (it.nameEn or Seg.text(it.name)) else "this"
	end
	local function optSegs(kind: string, id: string?): { any }
		local o = id and optBy(r, kind, id)
		return if o then o.label else { S("沒有") }
	end
	local function optEn(kind: string, id: string?): string
		local o = id and optBy(r, kind, id)
		return if o then (if o.en ~= "" then o.en else Seg.text(o.label)) else "nothing"
	end
	local function q(id: string?, n: number?): { any }
		local it = id and itemOf(r, id)
		return if it then qtySegs(it, n or 1, "zh") else { P(tostring(n or 1)) }
	end
	if worst == "none" then
		return Seg.concat({ S("謝謝"), P("！"), S("都"), S("對"), P("。") }), '"Thanks! It\'s all right."'
	end
	local d = diffs[1]
	if d.kind == "item" then
		return Seg.concat({ S("我"), S("點"), S("的"), S("是") }, itemSegs(d.want), { P("，"), S("不是") }, itemSegs(d.got), { P("。") }),
			('"I ordered %s, not %s."'):format(itemEn(d.want), itemEn(d.got))
	elseif d.kind == "qty" then
		return Seg.concat(itemSegs(d.item), { P("："), S("我"), S("點"), S("了") }, q(d.item, d.wantQty), { P("，"), S("你"), S("給"), S("我") }, q(d.item, d.gotQty), { P("。") }),
			('"%s: I ordered %d, you gave me %d."'):format(itemEn(d.item), d.wantQty or 0, d.gotQty or 0)
	elseif d.kind == "missing" then
		return Seg.concat({ S("少了") }, itemSegs(d.item), { P("！") }), ('"%s is missing!"'):format(itemEn(d.item))
	elseif d.kind == "extra" then
		return Seg.concat({ S("我"), S("沒有"), S("點") }, itemSegs(d.item), { P("。") }), ('"I didn\'t order %s."'):format(itemEn(d.item))
	elseif d.kind == "addonMissing" then
		return Seg.concat({ S("我"), S("要") }, optSegs("addons", d.want), { P("，"), S("怎麼"), S("沒有"), P("？") }), ('"I wanted %s, where is it?"'):format(optEn("addons", d.want))
	elseif d.kind == "addonExtra" then
		return Seg.concat({ S("我"), S("沒有"), S("要") }, optSegs("addons", d.got), { P("。") }), ('"I didn\'t want %s."'):format(optEn("addons", d.got))
	end
	-- an option on a line (size / sugar / ice) or on the order (spice)
	local head = if d.item then Seg.concat(itemSegs(d.item), { P("：") }) else {}
	return Seg.concat(head, { S("我"), S("要") }, optSegs(d.kind, d.want), { P("，"), S("不是") }, optSegs(d.kind, d.got), { P("。") }),
		('"%sI wanted %s, not %s."'):format(if d.item then itemEn(d.item) .. ": " else "", optEn(d.kind, d.want), optEn(d.kind, d.got))
end

-- ---------- near-miss variants (tier tests use them as wrong answers) ----------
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
	s.customer = if order.showCustomer then Orders.customerSegs(order) else nil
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

-- ---------- words on the slip (mastery) ----------
-- Every glossed word the slip shows, for the word-load check.
function Orders.slipWords(order: any): { string }
	local r = byRestaurant[order.restaurantId]
	local out = {}
	local function add(segs: { any }?)
		for _, sg in segs or {} do
			if typeof(sg) == "table" and sg.chars and #sg.chars > 0 then
				table.insert(out, sg.w)
			end
		end
	end
	for _, l in order.lines do
		add(Orders.lineSegs(l, r, order.qtyStyle))
	end
	add(Orders.orderOptSegs(order, r))
	return out
end

local function wordsOf(segs: { any }?): { string }
	local out = {}
	for _, sg in segs or {} do
		if typeof(sg) == "table" and sg.chars and #sg.chars > 0 then
			table.insert(out, sg.w)
		end
	end
	return out
end

-- What the cart shows about reading the slip, word by word: { { words = {...}, correct = bool }, ... }.
-- The item name counts as read when the right item is in the cart; quantity and options per line.
function Orders.readingUses(order: any, cart: any): { any }
	local r = byRestaurant[order.restaurantId]
	local out = {}
	local cartLines = (cart and cart.lines) or {}
	local usedCart: { [number]: boolean } = {}
	for _, sl in order.lines do
		local item = itemOf(r, sl.itemId)
		local best, bestScore = nil, math.huge
		for j, cl in cartLines do
			if not usedCart[j] and cl.itemId == sl.itemId then
				local sc = (if cl.qty ~= sl.qty then 1 else 0)
				for k, v in sl.opts or {} do
					if (cl.opts or {})[k] ~= v then
						sc += 1
					end
				end
				if sc < bestScore then
					best, bestScore = j, sc
				end
			end
		end
		local nameSegs = Seg.asSegs(if order.restaurantId == "ama" and item and item.slip then item.slip else item and item.name)
		if not best then
			table.insert(out, { words = wordsOf(nameSegs), correct = false })
		else
			usedCart[best] = true
			local cl = cartLines[best]
			table.insert(out, { words = wordsOf(nameSegs), correct = true })
			if order.qtyStyle == "zh" and item then
				table.insert(out, { words = wordsOf(qtySegs(item, sl.qty, "zh")), correct = cl.qty == sl.qty })
			end
			for k, v in sl.opts or {} do
				local o = optBy(r, k, v)
				if o then
					table.insert(out, { words = wordsOf(o.label), correct = (cl.opts or {})[k] == v })
				end
			end
		end
	end
	local so, co = order.orderOpts or {}, (cart and cart.orderOpts) or {}
	for k, want in so do
		if k ~= "addons" then
			local o = optBy(r, k, want)
			if o then
				table.insert(out, { words = wordsOf(o.label), correct = co[k] == want })
			end
		end
	end
	for _, id in so.addons or {} do
		local o = optBy(r, "addons", id)
		if o then
			table.insert(out, { words = wordsOf(o.label), correct = table.find(co.addons or {}, id) ~= nil })
		end
	end
	return out
end

-- "What did I miss?": one row per mistake, the slip's words next to what was in the bag.
function Orders.missedView(order: any, diffs: { Diff }): { any }
	local r = byRestaurant[order.restaurantId]
	local function itemSegs(id: string?): { any }
		local it = id and itemOf(r, id)
		return if it then Seg.asSegs(it.name) else {}
	end
	local function optSegs(kind: string, id: string?): { any }
		local o = id and optBy(r, kind, id)
		return if o then o.label else { S("沒有") }
	end
	local function q(id: string?, n: number?): { any }
		local it = id and itemOf(r, id)
		return if it then qtySegs(it, n or 1, "zh") else { P(tostring(n or 1)) }
	end
	local KIND_EN = { size = "Size", sugar = "Sugar", ice = "Ice", spice = "Spice", qty = "Quantity", item = "Item",
		missing = "Missing item", extra = "Not ordered", addonMissing = "Add-on missing", addonExtra = "Add-on not ordered" }
	local out = {}
	for _, d in diffs do
		local slip, got
		if d.kind == "item" then
			slip, got = itemSegs(d.want), itemSegs(d.got)
		elseif d.kind == "qty" then
			slip, got = Seg.concat(itemSegs(d.item), { P(" ") }, q(d.item, d.wantQty)), Seg.concat(itemSegs(d.item), { P(" ") }, q(d.item, d.gotQty))
		elseif d.kind == "missing" then
			slip, got = Seg.concat(itemSegs(d.item), { P(" ") }, q(d.item, d.wantQty)), { S("沒有") }
		elseif d.kind == "extra" then
			slip, got = { S("沒有") }, Seg.concat(itemSegs(d.item), { P(" ") }, q(d.item, d.gotQty))
		elseif d.kind == "addonMissing" then
			slip, got = optSegs("addons", d.want), { S("沒有") }
		elseif d.kind == "addonExtra" then
			slip, got = { S("沒有") }, optSegs("addons", d.got)
		else
			local head = if d.item then Seg.concat(itemSegs(d.item), { P(" ") }) else {}
			slip, got = Seg.concat(head, optSegs(d.kind, d.want)), Seg.concat(head, optSegs(d.kind, d.got))
		end
		table.insert(out, { kind = d.kind, en = KIND_EN[d.kind] or d.kind, sev = d.sev, slip = slip, got = got })
	end
	return out
end

-- The shop assistant reads the order back (stages 0-4): the cart as glossed lines.
function Orders.readBack(brandId: string, cart: any): { any }
	local r = byRestaurant[brandId]
	local out = {}
	if not r or not cart then
		return out
	end
	for _, l in cart.lines or {} do
		table.insert(out, Orders.lineSegs(l, r, "zh"))
	end
	local opt = Orders.orderOptSegs(cart, r)
	if opt then
		table.insert(out, opt)
	end
	return out
end

-- ---------- pay ----------
function Orders.licenseInfo(level: number): any
	return Config.Licenses[math.clamp(level, 0, #Config.Licenses - 1) + 1]
end

function Orders.isNight(clock: number): boolean
	local m = clock % (24 * 60)
	return m >= 21 * 60 or m < 5 * 60
end

-- ctx: { verdict = "none"|"minor"|"medium"|"major", took = seconds, license, clock }
-- Pay = base x license x verdict multiplier (Config.VerdictPay) + tips. Perfect orders may tip.
function Orders.computePay(order: any, ctx: any): any
	local lic = Orders.licenseInfo(ctx.license)
	local base = order.base
	local vmult = Config.VerdictPay[ctx.verdict] or 1
	local basePay = math.round(base * lic.mult * vmult)
	local expected = order.expectedS or 240
	local took = ctx.took or expected
	local perfect = ctx.verdict == "none"
	local speedTip = if not perfect then 0 elseif took <= expected then 20 elseif took <= expected * 1.5 then 10 else 0
	local custTip = if perfect and chance(Config.TipChance) then 10 * (1 + rnd(3)) else 0
	local errPenalty = 5 * order.errors
	local tip = math.max(0, speedTip + custTip - errPenalty)
	local night = if ctx.license >= 2 and Orders.isNight(ctx.clock or 0) then 20 else 0
	-- clean-read bonus (docs/PROGRESSION.md): read the job without looking anything up
	local clean = ctx.clean or {}
	local cleanPct = if perfect then (if clean.noPinyin then 0.10 else 0) + (if clean.noEnglish then 0.05 else 0) else 0
	local cleanBonus = math.round(basePay * cleanPct)
	local stars = 5 - (Orders.SEVERITY[ctx.verdict] or 0) - math.min(1, order.errors) - (if took > expected * 1.5 then 1 else 0)
	stars = math.clamp(stars, 1, 5)
	return {
		base = base,
		mult = lic.mult,
		verdict = ctx.verdict,
		verdictMult = vmult,
		basePay = basePay,
		speedTip = speedTip,
		custTip = custTip,
		errPenalty = errPenalty,
		tip = tip,
		night = night,
		cleanBonus = cleanBonus,
		cleanPinyin = perfect and clean.noPinyin == true,
		cleanEnglish = perfect and clean.noEnglish == true,
		total = basePay + tip + night + cleanBonus,
		stars = stars,
		took = math.round(took),
		expected = math.round(expected),
	}
end

-- ---------- phone card view ----------
function Orders.view(order: any, license: number): any
	local r = byRestaurant[order.restaurantId]
	local b = CityMap.restaurants[order.branchId]
	local a = byAddress[order.addressId]
	local lic = Orders.licenseInfo(license)
	local lines = {}
	for _, l in order.lines do
		table.insert(lines, Orders.lineSegs(l, r, order.qtyStyle))
	end
	return {
		id = order.id,
		number = order.number,
		phase = order.phase,
		restaurantId = r.id,
		branchId = b.id,
		addressId = a.id,
		restaurant = CityMap.branchSegs(b),
		restaurantEn = b.nameEn,
		branchAddress = CityMap.addressSegs(b, false, false),
		lines = lines,
		opts = Orders.orderOptSegs(order, r),
		kinds = order.kinds,
		perOrder = order.perOrder ~= false,
		tapHint = order.tapHint,
		address = CityMap.addressSegs(a, true),
		customer = Orders.customerSegs(order),
		pay = math.round(order.base * lic.mult),
		base = order.base,
		mult = lic.mult,
		toShop = order.toShop,
		toCustomer = math.round(order.dist),
		km = string.format("%.1f", ((order.toShop or 0) + order.dist) / 1000),
	}
end

return Orders
