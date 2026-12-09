--!strict
-- The game loop, server-authoritative: offers -> accept -> ride -> pickup counter -> ride -> door ->
-- intercom floor -> handoff choice -> payout; sleep / rent; shop; tier tests. Port of js/game/main.js.
--
-- The client only *asks* (Remotes.Act) and shows what it is told (Remotes.Ui, Remotes.ProfileChanged).
-- Money, the clock, ratings, licenses and every right/wrong judgement are decided here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Data = require(Shared.Data)
local Remotes = require(Shared.Remotes)
local Route = require(Shared.Route)
local Seg = require(Shared.Seg)

local PlayerData = require(script.Parent.PlayerData)
local World = require(script.Parent.World)
local Orders = require(script.Orders)
local Deliver = require(script.Deliver)
local Test = require(script.Test)
local Log = require(script.Log)

local S, P = Seg.S, Seg.P
local shop = Data.load("shop")
local RENT = tonumber(shop.dailyRent) or Config.DailyRent

local Game = {}

-- ---------- per-player session (not saved) ----------
type Session = {
	busy: boolean, -- a ride / transition is running: ignore new requests
	ride: { skip: boolean, started: number }?,
	pickup: { bags: { any }, tried: { [string]: boolean }, t0: number }?,
	intercom: { stage: string, right: string, tried: { [string]: boolean }, floorErrors: number }?,
	test: { tier: any, practice: boolean, items: { any }, i: number, answers: { any } }?,
	location: string,
}
local sessions: { [Player]: Session } = {}
local function session(player: Player): Session
	local s = sessions[player]
	if not s then
		s = { busy = false, location = "apartment" }
		sessions[player] = s
	end
	return s :: Session
end

-- ---------- helpers ----------
local function vehicleOf(id: string): any
	for _, v in shop.vehicles do
		if v.id == id then
			return v
		end
	end
	return shop.vehicles[1]
end

local function addMoney(prof: any, amount: number, label: string, en: string)
	prof.money = math.round(prof.money + amount)
	table.insert(prof.tx, 1, { day = prof.day, clock = math.round(prof.clock), amount = math.round(amount), label = label, en = en })
	while #prof.tx > 60 do
		table.remove(prof.tx)
	end
end

local function advance(prof: any, minutes: number)
	prof.clock += math.max(0, minutes)
end

local function nudgeRating(prof: any, delta: number)
	prof.rating = math.clamp(math.round((prof.rating + delta) * 100) / 100, 1, 5)
end

local function addRating(prof: any, stars: number)
	local n = prof.ratingCount
	prof.rating = math.round(((prof.rating * math.max(n, 1) + stars) / (math.max(n, 1) + 1)) * 100) / 100
	prof.ratingCount = n + 1
end

local function dayOver(prof: any): boolean
	return prof.deliveriesToday >= Config.OrdersPerDay
end

local function toast(player: Player, segs: { any }?, en: string, kind: string?)
	Remotes.Ui:FireClient(player, "toast", { segs = segs, en = en, kind = kind or "" })
end

local function locLabel(loc: string): { any }
	if loc == "apartment" then
		return { S("回家") }
	elseif loc == "learning-center" then
		return { S("城南華語中心") }
	elseif string.sub(loc, 1, 5) == "shop:" then
		local r = Orders.restaurant(string.sub(loc, 6))
		return if r then Seg.asSegs(r.name) else { S("目的地") }
	end
	return { S("客人") }
end

-- Where the current order sends you next (for the map app).
local function destination(prof: any): (string?, { any }?)
	local o = prof.order
	if not o then
		return nil, nil
	end
	if o.phase == "accepted" or o.phase == "toRestaurant" or o.phase == "atRestaurant" then
		local r = Orders.restaurant(o.restaurantId)
		return "shop:" .. o.restaurantId, Seg.asSegs(r.name)
	end
	return "alley:" .. o.addressId, { S("客人") }
end

-- Everything the phone needs, as plain data.
function Game.view(player: Player): any
	local prof: any = PlayerData.get(player) or PlayerData.load(player)
	local s = session(player)
	local base = PlayerData.publicView(prof)
	local lic = Orders.licenseInfo(prof.license)
	local offers = {}
	for _, o in prof.offers do
		table.insert(offers, Orders.view(o, prof.license))
	end
	local locked = {}
	for _, r in Orders.restaurants do
		if (tonumber(r.licenseRequired) or 0) > prof.license then
			table.insert(locked, { name = Seg.asSegs(r.name), need = Orders.licenseInfo(r.licenseRequired).en, tier = r.licenseRequired })
		end
	end
	local tiers = {}
	for _, t in Test.tiers do
		local p = Test.progress(prof, t)
		table.insert(tiers, {
			id = t.id,
			name = t.name,
			nameEn = t.nameEn,
			chars = t.chars,
			total = p.total,
			ready = p.ready,
			pct = p.pct,
			eligible = p.eligible,
			passed = p.passed,
		})
	end
	local dest, destLabel = destination(prof)
	local route = dest and Route.route(s.location, dest)
	local v = vehicleOf(prof.vehicle)
	base.day = prof.day
	base.clock = prof.clock
	base.rating = prof.rating
	base.deliveriesToday = prof.deliveriesToday
	base.ordersPerDay = Config.OrdersPerDay
	base.earnedToday = prof.earnedToday
	base.licenseInfo = lic
	base.vehicle = prof.vehicle
	base.ownedVehicles = prof.ownedVehicles
	base.furniture = prof.furniture
	base.tx = prof.tx
	base.order = prof.order and Orders.view(prof.order, prof.license) or nil
	base.offers = offers
	base.locked = locked
	base.tiers = tiers
	base.location = s.location
	base.dest = dest
	base.destLabel = destLabel
	base.destMinutes = route and Route.travelMinutes(route.length, v.speed) or nil
	base.routeIds = route and route.ids or nil
	base.testFee = Config.TestFee
	base.rent = RENT
	return base
end

function Game.push(player: Player)
	if PlayerData.get(player) then
		Remotes.ProfileChanged:FireClient(player, Game.view(player))
	end
end

local function goto(player: Player, loc: string)
	local s = session(player)
	s.location = loc
	World.goto(player, loc)
end

-- ---------- offers / orders ----------
local function refreshOffers(player: Player, prof: any, manual: boolean)
	if dayOver(prof) then
		prof.offers = {}
		return
	end
	if manual then
		advance(prof, 5)
	end
	prof.offers = Orders.makeOffers(prof.license)
	for _, o in prof.offers do
		Log.event(player, "order_offer", { orderId = o.id, restaurantId = o.restaurantId, addressId = o.addressId, noteId = o.noteId, base = o.base, manual = manual })
	end
end

local function expectedMinutes(prof: any, s: Session, o: any): number
	local sp = vehicleOf(prof.vehicle).speed or 1
	return Route.travelMinutes(Route.route(s.location, "shop:" .. o.restaurantId).length, sp)
		+ Route.travelMinutes(Route.route("shop:" .. o.restaurantId, "alley:" .. o.addressId).length, sp)
		+ 8
end

local function accept(player: Player, prof: any, offerId: any)
	if prof.order or typeof(offerId) ~= "string" then
		return { ok = false }
	end
	local o
	for _, x in prof.offers do
		if x.id == offerId then
			o = x
		end
	end
	if not o then
		return { ok = false }
	end
	local s = session(player)
	o.phase = "accepted"
	o.acceptedAt = prof.clock
	o.expectedMin = expectedMinutes(prof, s, o)
	prof.order = o
	prof.offers = {}
	Log.event(player, "order_accept", { orderId = o.id, number = o.number, expectedMin = o.expectedMin })
	local r = Orders.restaurant(o.restaurantId)
	toast(player, { S("接單"), P("！") }, o.number .. " accepted. Tap Go to ride to " .. r.nameEn .. ".", "ok")
	return { ok = true }
end

-- The ride: a route-map cutscene on the client stands in for driving. The server owns the clock.
local function ride(player: Player, prof: any, from: string, to: string, title: { any })
	local s = session(player)
	local v = vehicleOf(prof.vehicle)
	local speed = v.speed or 1
	local r = Route.route(from, to)
	local minutes = Route.travelMinutes(r.length, speed)
	local seconds = math.max(0.9, tonumber(v.rideSeconds) or (4 / math.max(0.5, speed)))
	local pts = {}
	for _, p in r.points do
		table.insert(pts, { p.X, p.Y })
	end
	s.ride = { skip = false, started = os.clock() }
	Remotes.Ui:FireClient(player, "ride", {
		points = pts,
		from = from,
		to = to,
		title = title,
		minutes = minutes,
		seconds = seconds,
		startClock = prof.clock,
		vehicle = prof.vehicle,
	})
	local t0 = os.clock()
	while os.clock() - t0 < seconds + 0.25 and player.Parent do
		local rd = s.ride
		if rd and rd.skip then
			break
		end
		task.wait(0.05)
	end
	s.ride = nil
	advance(prof, minutes)
	local cost = tonumber(v.costPerRide) or 0
	if cost > 0 then
		if v.id == "e-scooter" then
			addMoney(prof, -cost, "換電", "Battery swap")
		else
			addMoney(prof, -cost, "油錢", "Gas")
		end
	end
	Remotes.Ui:FireClient(player, "rideEnd", {})
end

local function depart(player: Player, prof: any)
	local o = prof.order
	local s = session(player)
	if not o or s.busy then
		return { ok = false }
	end
	s.busy = true
	local ok, err = pcall(function()
		if o.phase == "accepted" or o.phase == "toRestaurant" then
			local r = Orders.restaurant(o.restaurantId)
			o.phase = "toRestaurant"
			Game.push(player)
			if s.location ~= "shop:" .. r.id then
				ride(player, prof, s.location, "shop:" .. r.id, Seg.asSegs(r.name))
			end
			o.phase = "atRestaurant"
			goto(player, "shop:" .. r.id)
			toast(player, { S("櫃台") }, "Walk to the counter and press E to pick up.")
		elseif o.phase == "pickedUp" or o.phase == "toCustomer" then
			local a = Orders.address(o.addressId)
			o.phase = "toCustomer"
			Game.push(player)
			local title = Seg.asSegs(a.laneSign)
			ride(player, prof, s.location, "alley:" .. a.id, if #title > 0 then title else { S("客人") })
			o.phase = "atAddress"
			goto(player, "alley:" .. a.id)
			toast(player, { S("地址") }, "Read the address on your phone and find the right door.")
		end
	end)
	s.busy = false
	if not ok then
		warn("[Game] depart failed: " .. tostring(err))
	end
	return { ok = ok }
end

local TRAVEL_OK = { apartment = true, ["learning-center"] = true }
local function travel(player: Player, prof: any, loc: any)
	local s = session(player)
	if typeof(loc) ~= "string" or not TRAVEL_OK[loc] or s.busy then
		return { ok = false }
	end
	local o = prof.order
	if o and (o.phase == "atAddress" or o.phase == "toCustomer" or o.phase == "toRestaurant") then
		toast(player, nil, "Finish this delivery first.", "bad")
		return { ok = false }
	end
	if s.location == loc or (loc == "learning-center" and s.location == "learning-center-front") then
		return { ok = false }
	end
	s.busy = true
	local ok = pcall(function()
		ride(player, prof, s.location, loc, locLabel(loc))
		goto(player, if loc == "learning-center" then "learning-center-front" else "apartment")
	end)
	s.busy = false
	return { ok = ok }
end

-- ---------- pickup counter ----------
local function openPickup(player: Player, prof: any, rid: string)
	local o = prof.order
	if not o then
		toast(player, { S("沒有"), S("訂單") }, "No order to pick up — check Orders on your phone.", "bad")
		return
	end
	if o.restaurantId ~= rid then
		local r = Orders.restaurant(o.restaurantId)
		toast(player, { S("不是這家") }, "Wrong shop — your order is from " .. r.nameEn .. ".", "bad")
		return
	end
	if o.phase ~= "accepted" and o.phase ~= "toRestaurant" and o.phase ~= "atRestaurant" then
		toast(player, nil, "You already picked up this order.")
		return
	end
	o.phase = "atRestaurant"
	local s = session(player)
	local r = Orders.restaurant(rid)
	local bags = Orders.makeBags(o)
	s.pickup = { bags = bags, tried = {}, t0 = os.clock() }
	local slips = {}
	for _, b in bags do
		table.insert(slips, Orders.slipView(b, r))
	end
	Remotes.Ui:FireClient(player, "pickup", { order = Orders.view(o, prof.license), slips = slips })
end

local function pickBag(player: Player, prof: any, bagId: any)
	local s = session(player)
	local pk = s.pickup
	local o = prof.order
	if not pk or not o or typeof(bagId) ~= "string" or pk.tried[bagId] then
		return { ok = false }
	end
	local bag
	for _, b in pk.bags do
		if b.id == bagId then
			bag = b
		end
	end
	if not bag then
		return { ok = false }
	end
	pk.tried[bagId] = true
	Log.event(player, "pickup_attempt", { orderId = o.id, correct = bag.correct, diff = bag.diff })
	if bag.correct then
		s.pickup = nil
		o.phase = "pickedUp"
		o.pickedAt = prof.clock
		toast(player, { S("取餐"), P("！") }, "Got it. Phone → Go to deliver.", "ok")
		return { ok = true, correct = true }
	end
	o.errors += 1
	table.insert(o.errorKinds, "pickup")
	advance(prof, 2)
	nudgeRating(prof, -0.1)
	return { ok = true, correct = false }
end

-- ---------- door / intercom / handoff ----------
local function ringDoor(player: Player, prof: any, n: number)
	local o = prof.order
	local s = session(player)
	if not o or o.phase ~= "atAddress" or s.location ~= "alley:" .. o.addressId or s.intercom then
		return
	end
	local a = Orders.address(o.addressId)
	local ok = n == tonumber(a.number)
	Log.event(player, "door_attempt", { orderId = o.id, correct = ok, number = n })
	if not ok then
		o.errors += 1
		table.insert(o.errorKinds, "door")
		advance(prof, 1)
		toast(player, { S("不是這裡") }, "Not here — that's No. " .. n .. ". (+1 min)", "bad")
		Game.push(player)
		return
	end
	local plate, right, floors = Deliver.intercom(o)
	s.intercom = { stage = "floor", right = right, tried = {}, floorErrors = 0 }
	Remotes.Ui:FireClient(player, "intercom", { plate = plate, floors = floors })
end

local function pressFloor(player: Player, prof: any, id: any)
	local s = session(player)
	local ic = s.intercom
	local o = prof.order
	if not ic or ic.stage ~= "floor" or not o or typeof(id) ~= "string" or ic.tried[id] then
		return { ok = false }
	end
	ic.tried[id] = true
	local correct = id == ic.right
	Log.event(player, "floor_attempt", { orderId = o.id, correct = correct, floor = id })
	if not correct then
		ic.floorErrors += 1
		o.errors += 1
		table.insert(o.errorKinds, "floor")
		advance(prof, 1)
		return { ok = true, correct = false, say = { S("喂"), P("？"), S("不是我喔"), P("。") }, en = '"Hello? Not me." (+1 min)' }
	end
	ic.stage = "handoff"
	return {
		ok = true,
		correct = true,
		say = { S("喂"), P("？"), S("來了"), P("！") },
		en = '"Hello? Coming!"',
		note = (function()
			local n = Orders.note(o.noteId)
			return n and Seg.asSegs(n.segs) or nil
		end)(),
		choices = Deliver.choices(),
	}
end

local function handoff(player: Player, prof: any, choice: any)
	local s = session(player)
	local ic = s.intercom
	local o = prof.order
	if not ic or ic.stage ~= "handoff" or not o or typeof(choice) ~= "string" then
		return { ok = false }
	end
	s.intercom = nil
	local correct = Deliver.correctChoice(o)
	local noteOk = choice == correct
	Log.event(player, "note_action", { orderId = o.id, noteId = o.noteId, choice = choice, expected = correct, correct = noteOk })
	-- payout
	o.phase = "delivered"
	local r = Orders.restaurant(o.restaurantId)
	local pay = Orders.computePay(o, { noteOk = noteOk, deliveredAt = prof.clock, license = prof.license })
	addMoney(prof, pay.total, Seg.text(r.name), "Delivery " .. o.number)
	addRating(prof, pay.stars)
	prof.deliveriesToday += 1
	prof.totalDeliveries += 1
	prof.earnedToday += pay.total
	Log.event(player, "delivery_complete", { orderId = o.id, pay = pay.total, stars = pay.stars, errors = o.errors, noteOk = noteOk })
	local lic = Orders.licenseInfo(prof.license)
	local result = {
		ok = true,
		correct = noteOk,
		answer = correct,
		payout = {
			restaurant = Seg.asSegs(r.name),
			number = o.number,
			pay = pay,
			errors = o.errors,
			noteOk = noteOk,
			licZh = lic.zh,
			licEn = lic.en,
			money = Seg.MONEY(pay.total),
		},
	}
	prof.order = nil
	refreshOffers(player, prof, false)
	PlayerData.save(player)
	if dayOver(prof) then
		toast(player, { S("今天"), S("辛苦了") }, "That's " .. Config.OrdersPerDay .. " deliveries — head home and sleep.", "ok")
	else
		toast(player, { S("新訂單") }, "New orders in the app.")
	end
	return result
end

-- ---------- home ----------
local function sleep(player: Player, prof: any)
	local s = session(player)
	if prof.order then
		toast(player, nil, "Finish your order before sleeping.", "bad")
		return { ok = false }
	end
	if s.location ~= "apartment" then
		return { ok = false }
	end
	Log.event(player, "day_end", { day = prof.day, deliveries = prof.deliveriesToday, earned = prof.earnedToday, money = prof.money })
	local summary = { day = prof.day, deliveries = prof.deliveriesToday, earned = prof.earnedToday, rent = RENT }
	prof.day += 1
	prof.clock = Config.DayStart
	prof.deliveriesToday = 0
	prof.earnedToday = 0
	addMoney(prof, -RENT, "房租", "Rent")
	refreshOffers(player, prof, false)
	PlayerData.save(player)
	summary.money = prof.money
	return { ok = true, summary = summary }
end

-- ---------- shop ----------
local function findItem(kind: string, id: string): any
	local list = if kind == "vehicle" then shop.vehicles else shop.furniture
	for _, it in list do
		if it.id == id then
			return it
		end
	end
	return nil
end

local function applyWorld(player: Player, prof: any)
	World.setFurniture(player, prof.furniture)
	World.setVehicle(player, prof.vehicle)
end

local function buy(player: Player, prof: any, kind: any, id: any)
	if (kind ~= "vehicle" and kind ~= "furniture") or typeof(id) ~= "string" then
		return { ok = false }
	end
	local it = findItem(kind, id)
	if not it then
		return { ok = false }
	end
	local owned = if kind == "vehicle" then table.find(prof.ownedVehicles, id) else table.find(prof.furniture, id)
	if owned then
		return { ok = false }
	end
	local price = tonumber(it.price) or 0
	if prof.money < price then
		toast(player, { S("錢"), P(" "), S("不夠") }, "Not enough money — NT$" .. price .. " needed.", "bad")
		return { ok = false }
	end
	addMoney(prof, -price, Seg.text(Seg.asSegs(it.name)), it.nameEn or id)
	if kind == "vehicle" then
		table.insert(prof.ownedVehicles, id)
		prof.vehicle = id
	else
		table.insert(prof.furniture, id)
	end
	Log.event(player, "purchase", { kind = kind, itemId = id, price = price, moneyAfter = prof.money })
	applyWorld(player, prof)
	toast(player, Seg.concat({ S("買"), P(" ") }, Seg.asSegs(it.name)), "Bought: " .. (it.nameEn or id), "ok")
	return { ok = true }
end

local function useVehicle(player: Player, prof: any, id: any)
	if typeof(id) ~= "string" or not table.find(prof.ownedVehicles, id) then
		return { ok = false }
	end
	prof.vehicle = id
	applyWorld(player, prof)
	return { ok = true }
end

-- ---------- learning center ----------
local function centerView(prof: any): any
	local out = {}
	for _, t in Test.tiers do
		local p = Test.progress(prof, t)
		table.insert(out, { id = t.id, name = t.name, nameEn = t.nameEn, total = p.total, ready = p.ready, pct = p.pct, eligible = p.eligible, passed = p.passed })
	end
	local lic = Orders.licenseInfo(prof.license)
	return { tiers = out, fee = Config.TestFee, money = prof.money, licZh = lic.zh, licEn = lic.en, mult = lic.mult }
end

local function testStart(player: Player, prof: any, tierId: any, practice: any)
	local s = session(player)
	local t = typeof(tierId) == "number" and Test.tier(tierId)
	if not t or s.test then
		return { ok = false }
	end
	local isPractice = practice == true
	if not isPractice then
		local p = Test.progress(prof, t)
		if not p.eligible or p.passed or prof.money < Config.TestFee then
			return { ok = false }
		end
		addMoney(prof, -Config.TestFee, "報名費", "Test fee T" .. t.id)
	end
	local items = Test.buildItems(t, prof.license, 18)
	s.test = { tier = t, practice = isPractice, items = items, i = 1, answers = {} }
	Log.event(player, "test_start", { tier = t.id, practice = isPractice, items = #items })
	return { ok = true, practice = isPractice, tier = t.id, item = Test.itemView(items[1], 1, #items) }
end

local function testFinish(player: Player, prof: any, s: Session): any
	local st = s.test :: any
	s.test = nil
	local correct = 0
	for _, a in st.answers do
		if a.ok then
			correct += 1
		end
	end
	local score = if #st.answers > 0 then correct / #st.answers else 0
	local passed = score >= Config.TestPassScore
	local t = st.tier
	Log.event(player, "test_result", { tier = t.id, practice = st.practice, score = score, correct = correct, total = #st.answers, passed = passed and not st.practice })
	local newLevel = nil
	if passed and not st.practice and not prof.passedTiers[tostring(t.id)] then
		prof.passedTiers[tostring(t.id)] = true
		local n = 0
		for _ in prof.passedTiers do
			n += 1
		end
		prof.license = math.min(#Config.Licenses - 1, n)
		newLevel = Orders.licenseInfo(prof.license)
		PlayerData.save(player)
	end
	local wrong = {}
	for _, a in st.answers do
		if not a.ok and #wrong < 8 then
			local ans
			for _, o in a.it.options do
				if o.id == a.it.answer then
					ans = o.zh or o.text
				end
			end
			table.insert(wrong, {
				q = if a.it.type == "meaning_char" then "“" .. a.it.promptEn .. "”" else Seg.text(a.it.prompt),
				a = ans or a.it.answer,
			})
		end
	end
	return {
		score = score,
		correct = correct,
		total = #st.answers,
		passed = passed,
		practice = st.practice,
		newLevel = newLevel,
		lockedChars = if newLevel then t.chars else nil,
		wrong = wrong,
	}
end

local function testAnswer(player: Player, prof: any, optId: any)
	local s = session(player)
	local st = s.test
	if not st or typeof(optId) ~= "string" then
		return { ok = false }
	end
	local it = st.items[st.i]
	local ok = optId == it.answer
	table.insert(st.answers, { it = it, ok = ok })
	Log.event(player, "test_item", { tier = st.tier.id, practice = st.practice, itemId = it.id, itemType = it.type, char = it.char, correct = ok })
	local res: any = { ok = true, correct = ok, answer = it.answer }
	st.i += 1
	if st.i > #st.items then
		res.result = testFinish(player, prof, s)
	else
		res.item = Test.itemView(st.items[st.i], st.i, #st.items)
	end
	return res
end

-- ---------- remotes ----------
local ACTIONS: { [string]: (Player, any, ...any) -> any } = {
	accept = function(p, prof, id)
		return accept(p, prof, id)
	end,
	refresh = function(p, prof)
		if prof.order then
			return { ok = false }
		end
		refreshOffers(p, prof, true)
		return { ok = true }
	end,
	depart = depart,
	travel = travel,
	skipRide = function(p)
		local rd = session(p).ride
		if rd and os.clock() - rd.started >= 1 then
			rd.skip = true
		end
		return { ok = true }
	end,
	pickBag = pickBag,
	floor = pressFloor,
	handoff = handoff,
	sleep = sleep,
	buy = buy,
	useVehicle = useVehicle,
	center = function(_p, prof)
		return { ok = true, center = centerView(prof) }
	end,
	testStart = testStart,
	testAnswer = testAnswer,
	testQuit = function(p)
		session(p).test = nil -- the fee is not refunded (same as closing the tab on the web)
		return { ok = true }
	end,
}

local lastAct: { [Player]: number } = {}
Remotes.Act.OnServerInvoke = function(player: Player, action: any, ...: any)
	if typeof(action) ~= "string" or not ACTIONS[action] then
		return { ok = false }
	end
	local now = os.clock()
	if action ~= "skipRide" and now - (lastAct[player] or 0) < 0.15 then
		return { ok = false, throttled = true }
	end
	lastAct[player] = now
	local prof = PlayerData.get(player)
	if not prof then
		return { ok = false }
	end
	local ok, res = pcall(ACTIONS[action], player, prof, ...)
	if not ok then
		warn("[Game] action " .. action .. " failed: " .. tostring(res))
		res = { ok = false }
	end
	Game.push(player)
	return res
end

-- ---------- world prompts ----------
World.Interacted:Connect(function(player, id, _loc)
	local prof = PlayerData.get(player)
	local s = session(player)
	if not prof or s.busy then
		return
	end
	if id == "bed" then
		if prof.order then
			toast(player, nil, "Finish your order before sleeping.", "bad")
		else
			Remotes.Ui:FireClient(player, "confirmSleep", { day = prof.day, rent = RENT })
		end
	elseif id == "door" then -- apartment door
		local o = prof.order
		if o and (o.phase == "accepted" or o.phase == "pickedUp") then
			task.spawn(depart, player, prof)
		else
			goto(player, "apartment-front")
			Remotes.Ui:FireClient(player, "phone", { app = if o then "orders" else "orders" })
		end
	elseif id == "home" then
		goto(player, "apartment")
	elseif id == "learning-center" then
		goto(player, "learning-center")
	elseif id == "exit" then
		goto(player, "learning-center-front")
	elseif id == "test-desk" then
		Remotes.Ui:FireClient(player, "center", centerView(prof))
	elseif string.sub(id, 1, 8) == "counter:" then
		openPickup(player, prof, string.sub(id, 9))
	elseif string.sub(id, 1, 5) == "door:" then
		local n = tonumber(string.sub(id, 6))
		if n then
			ringDoor(player, prof, n)
		end
	end
	Game.push(player)
end)

-- ---------- lifecycle ----------
local function onCharacter(player: Player, char: Model)
	char:WaitForChild("HumanoidRootPart")
	local prof: any = PlayerData.get(player) or PlayerData.load(player)
	-- resume mid-flow phases safely (a ride or a screen was interrupted)
	local o = prof.order
	if o then
		if o.phase == "toRestaurant" or o.phase == "atRestaurant" then
			o.phase = "accepted"
		elseif o.phase == "toCustomer" or o.phase == "atAddress" then
			o.phase = "pickedUp"
		elseif o.phase == "delivered" then
			prof.order = nil
		end
	end
	local s = session(player)
	s.busy, s.pickup, s.intercom, s.test, s.ride = false, nil, nil, nil, nil
	if #prof.offers == 0 and not prof.order then
		refreshOffers(player, prof, false)
	end
	applyWorld(player, prof)
	task.wait()
	goto(player, "apartment")
	Game.push(player)
end

function Game.start()
	local function hook(p: Player)
		p.CharacterAdded:Connect(function(c)
			onCharacter(p, c)
		end)
		if p.Character then
			task.spawn(onCharacter, p, p.Character)
		end
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in Players:GetPlayers() do
		hook(p)
	end
	Players.PlayerRemoving:Connect(function(p)
		sessions[p] = nil
		lastAct[p] = nil
	end)
end

return Game
