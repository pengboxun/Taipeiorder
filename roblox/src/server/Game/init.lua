--!strict
-- The game loop, server-authoritative (city version, docs/DESIGN-CITY.md):
--   offers -> accept (route to the restaurant) -> kiosk: build the cart, 下單 (no feedback)
--   -> ride to the customer -> ring the right door -> pick the floor -> the customer checks the bag
--   against the slip here on the server -> pay x verdict, glossed reaction that names the mistake.
-- Plus sleep / rent, the shop, and tier tests. Riding is real (bicycle/scooter); no fast travel.
--
-- The client only *asks* (Remotes.Act) and shows what it is told (Remotes.Ui, Remotes.ProfileChanged).
-- Money, the clock, ratings, licenses and every right/wrong judgement are decided here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Data = require(Shared.Data)
local Remotes = require(Shared.Remotes)
local Seg = require(Shared.Seg)
local CityMap = require(Shared.CityMap)
local Navigation = require(Shared.Navigation)

local PlayerData = require(script.Parent.PlayerData)
local World = require(script.Parent.World)
local Orders = require(script.Orders)
local Deliver = require(script.Deliver)
local Test = require(script.Test)
local Log = require(script.Log)
local Learn = require(script.Learn)
local Mastery = require(script.Mastery)
local Progression = require(Shared.Progression)

local S, P = Seg.S, Seg.P
local shop = Data.load("shop")
local RENT = tonumber(shop.dailyRent) or Config.DailyRent

local Game = {}

-- ---------- per-player session (not saved) ----------
type Session = {
	busy: boolean,
	intercom: { right: string, tried: { [string]: boolean } }?,
	test: { tier: any, practice: boolean, items: { any }, i: number, answers: { any } }?,
	location: string, -- "street" | "apartment" | "learning-center"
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

-- Running average with a cushion of RATING_PRIOR five-star ratings, so one bad job early on costs
-- about a quarter star instead of dragging a new rider from 5.0 to 3.5. Over many jobs it settles at
-- the rider's true average.
local RATING_PRIOR = 10
local function addRating(prof: any, stars: number)
	local n = prof.ratingCount + RATING_PRIOR
	prof.rating = math.round(((prof.rating * n + stars) / (n + 1)) * 100) / 100
	prof.ratingCount = n + 1
end

local function dayOver(prof: any): boolean
	return prof.deliveriesToday >= Config.OrdersPerDay
end

local function toast(player: Player, segs: { any }?, en: string, kind: string?)
	Remotes.Ui:FireClient(player, "toast", { segs = segs, en = en, kind = kind or "" })
end

-- ---------- where is the player (for routes and offers) ----------
local function worldPos(player: Player): Vector3?
	local v = World.Vehicles.position(player)
	if v and World.Vehicles.isRiding(player) then
		return v
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	return hrp and hrp.Position
end

-- A Navigation place for the player: indoors counts as the building's door.
local function placeOf(player: Player): any
	local s = session(player)
	if s.location == "apartment" then
		return CityMap.home
	end
	local pos = worldPos(player)
	if not pos or s.location == "learning-center" then
		local lc = World.spawnFor("learning-center-front")
		pos = if s.location == "learning-center" and lc then lc.Position else pos
	end
	if not pos then
		return CityMap.home
	end
	local x, y = CityMap.fromWorld(pos)
	return (Navigation.snap(x, y))
end

-- ---------- view ----------
function Game.view(player: Player): any
	local prof: any = PlayerData.get(player) or PlayerData.load(player)
	local s = session(player)
	local base = PlayerData.publicView(prof)
	local lic = Orders.licenseInfo(prof.license)
	local offers = {}
	for _, o in prof.offers do
		table.insert(offers, Orders.view(o, prof.license))
	end
	base.day = prof.day
	base.clock = prof.clock
	base.rating = prof.rating
	base.deliveriesToday = prof.deliveriesToday
	base.totalDeliveries = prof.totalDeliveries
	base.ordersPerDay = Config.OrdersPerDay
	base.earnedToday = prof.earnedToday
	base.licenseInfo = lic
	base.vehicle = prof.vehicle
	base.ownedVehicles = prof.ownedVehicles
	base.furniture = prof.furniture
	base.tx = prof.tx
	base.order = prof.order and Orders.view(prof.order, prof.license) or nil
	base.offers = offers
	base.learn = Learn.view(prof)
	base.stage = base.learn.stage
	base.prefs = prof.prefs
	base.placement = prof.placement
	base.glossTaps = prof.glossTaps
	base.location = s.location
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
	s.location = if loc == "apartment" or loc == "learning-center" then loc else "street"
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
	Learn.ensure(prof)
	local pol = Orders.policy(Learn.stage(prof))
	local script = if prof.totalDeliveries < #Orders.SCRIPT then Orders.SCRIPT[prof.totalDeliveries + 1] else nil
	prof.offers = Orders.makeOffers(pol, placeOf(player), nil, function(o)
		local ok, unknown, pull = Learn.slipScore(prof, Orders.slipWords(o))
		return (if ok then 0 else 10) + unknown * 5 - pull
	end, script)
	for _, o in prof.offers do
		Log.event(player, "order_offer", { orderId = o.id, restaurantId = o.restaurantId, branchId = o.branchId, addressId = o.addressId, base = o.base, manual = manual })
	end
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
	local top = World.Vehicles.topSpeed(prof.vehicle)
	local toShop = Navigation.distance(placeOf(player), CityMap.restaurants[o.branchId])
	o.toShop = math.round(toShop)
	o.phase = "toRestaurant"
	o.acceptedAt = prof.clock
	o.acceptedT = os.time()
	o.expectedS = math.round((toShop + o.dist) / top * 1.4 + 75) -- riding + ~75 s to order and hand over
	prof.order = o
	prof.offers = {}
	Log.event(player, "order_accept", { orderId = o.id, number = o.number, expectedS = o.expectedS })
	toast(player, { S("接單"), P("！") }, o.number .. " accepted. Follow the map to " .. CityMap.restaurants[o.branchId].nameEn .. ".", "ok")
	Remotes.Ui:FireClient(player, "phone", { app = "map" })
	return { ok = true }
end

-- ---------- at the restaurant: the kiosk ----------
local function openKiosk(player: Player, prof: any, branchId: string)
	local o = prof.order
	local b = CityMap.restaurants[branchId]
	if not b then
		return
	end
	if not o then
		toast(player, { S("沒有"), S("訂單") }, "No order — take one in the 飯到了 app first.", "bad")
		return
	end
	if o.phase ~= "toRestaurant" and o.phase ~= "ordering" then
		toast(player, nil, "You already ordered this one. Take it to the customer.")
		return
	end
	if not o.branchRead then
		o.branchRead = true
		Learn.markSegs(o, CityMap.branchSegs(CityMap.restaurants[o.branchId]), o.branchId == branchId)
	end
	if o.branchId ~= branchId then
		local want = CityMap.restaurants[o.branchId]
		toast(player, Seg.concat({ S("這裡是") }, CityMap.branchSegs(b), { P("。"), S("不是這家"), P("！") }), "Wrong branch. Your order is at " .. want.nameEn .. ".", "bad")
		Log.event(player, "wrong_branch", { orderId = o.id, at = branchId, want = o.branchId })
		return
	end
	o.phase = "ordering"
	Log.event(player, "kiosk_open", { orderId = o.id })
	Remotes.Ui:FireClient(player, "kiosk", {
		branch = CityMap.branchSegs(b),
		menu = Orders.menuView(o.restaurantId),
		order = Orders.view(o, prof.license),
	})
end

-- 下單: store the cart as entered. No validation feedback: the customer finds out at the door.
local function submitCart(player: Player, prof: any, cart: any)
	local o = prof.order
	if not o or o.phase ~= "ordering" then
		return { ok = false }
	end
	local clean = Orders.sanitizeCart(o.restaurantId, cart)
	if not clean or #clean.lines == 0 then
		return { ok = false, empty = true }
	end
	o.cart = clean
	for _, u in Orders.readingUses(o, clean) do
		Learn.mark(o, u.words, u.correct)
	end
	o.phase = "toCustomer"
	o.orderedAt = prof.clock
	Log.event(player, "cart_submit", { orderId = o.id, lines = #clean.lines })
	toast(player, { S("下單"), P("！") }, "Ordered. The map now routes you to the customer.", "ok")
	Remotes.Ui:FireClient(player, "phone", { app = "map" })
	return { ok = true }
end

-- ---------- at the customer's door ----------
local function ringDoor(player: Player, prof: any, addressId: string)
	local o = prof.order
	local s = session(player)
	if not o then
		return
	end
	if o.phase == "toRestaurant" or o.phase == "ordering" then
		toast(player, { S("先"), S("去"), S("餐廳") }, "Order the food at the restaurant first.", "bad")
		return
	end
	if o.phase ~= "toCustomer" and o.phase ~= "atDoor" then
		return
	end
	if not o.doorRead then
		o.doorRead = true
		Learn.markSegs(o, CityMap.addressSegs(CityMap.addresses[o.addressId], true), addressId == o.addressId)
	end
	if addressId ~= o.addressId then
		local a = CityMap.addresses[addressId]
		o.errors += 1
		table.insert(o.errorKinds, "door")
		Log.event(player, "door_attempt", { orderId = o.id, correct = false, at = addressId })
		toast(player, Seg.concat({ S("不是這裡"), P("！") }, CityMap.addressSegs(a, false, false)), "Wrong door — read the plate and the address on the slip.", "bad")
		return
	end
	Log.event(player, "door_attempt", { orderId = o.id, correct = true })
	o.phase = "atDoor"
	local plate, right, floors = Deliver.intercom(o)
	s.intercom = { right = right, tried = {} }
	Remotes.Ui:FireClient(player, "intercom", { plate = plate, floors = floors })
end

-- The customer opens the bag: compare on the server, pay x verdict, say what was wrong.
local function resolve(player: Player, prof: any): any
	local o = prof.order
	local worst, diffs = Orders.compare(o, o.cart)
	local said, en = Orders.reaction(o, worst, diffs)
	local took = os.time() - (o.acceptedT or os.time())
	local lk = o.lookups or {}
	local prefs = prof.prefs or {}
	local clean = { noPinyin = not lk.py and not prefs.ruby, noEnglish = not lk.en }
	local pay = Orders.computePay(o, { verdict = worst, took = took, license = prof.license, clock = prof.clock, clean = clean })
	local b = CityMap.restaurants[o.branchId]
	addMoney(prof, pay.total, CityMap.segsText(CityMap.branchSegs(b)), "Delivery " .. o.number)
	addRating(prof, pay.stars)
	prof.deliveriesToday += 1
	prof.totalDeliveries += 1
	prof.earnedToday += pay.total
	local kinds = {}
	for _, d in diffs do
		table.insert(kinds, d.kind .. ":" .. d.sev)
	end
	Log.event(player, "delivery_complete", { orderId = o.id, pay = pay.total, stars = pay.stars, verdict = worst, diffs = kinds, errors = o.errors, took = took })
	local opened, used = Learn.apply(prof, o)
	for _, u in used do
		if not u.correct then
			Log.event(player, "cart_error", { orderId = o.id, key = u.key })
		end
	end
	local stageUp = nil
	if #opened > 0 then
		local last = opened[#opened]
		local st = Progression.stage(last.stage)
		local chars = {}
		for _, w in opened do
			for _, c in w.chars do
				table.insert(chars, c)
			end
		end
		stageUp = { stage = last.stage, en = st and st.en, skill = st and st.skill, newChars = chars, newStage = last.index == 1 }
		Log.event(player, "wave_unlock", { stage = last.stage, wave = last.index, waves = prof.waves })
	end
	local lic = Orders.licenseInfo(prof.license)
	local result = {
		stageUp = stageUp,
		missed = if #diffs > 0 then Orders.missedView(o, diffs) else nil,
		verdict = worst,
		say = said,
		sayEn = en,
		mistakes = #diffs,
		slip = Orders.view(o, prof.license),
		payout = {
			restaurant = CityMap.branchSegs(b),
			number = o.number,
			pay = pay,
			errors = o.errors,
			licZh = lic.zh,
			licEn = lic.en,
			money = Seg.MONEY(pay.total),
		},
	}
	prof.order = nil
	refreshOffers(player, prof, false)
	PlayerData.save(player)
	if dayOver(prof) then
		toast(player, { S("今天"), S("辛苦了") }, "That's " .. Config.OrdersPerDay .. " deliveries — ride home and sleep.", "ok")
	end
	return result
end

local function pressFloor(player: Player, prof: any, id: any)
	local s = session(player)
	local ic = s.intercom
	local o = prof.order
	if not ic or not o or o.phase ~= "atDoor" or typeof(id) ~= "string" or ic.tried[id] then
		return { ok = false }
	end
	ic.tried[id] = true
	local correct = id == ic.right
	if not o.floorRead then
		o.floorRead = true
		Learn.mark(o, { "樓" }, correct)
	end
	Log.event(player, "floor_attempt", { orderId = o.id, correct = correct, floor = id })
	if not correct then
		o.errors += 1
		table.insert(o.errorKinds, "floor")
		advance(prof, 1)
		return { ok = true, correct = false, say = { S("喂"), P("？"), S("不是我喔"), P("。") }, en = '"Hello? Not me."' }
	end
	s.intercom = nil
	return {
		ok = true,
		correct = true,
		say = { S("喂"), P("？"), S("來了"), P("！") },
		en = '"Hello? Coming!"',
		result = resolve(player, prof),
	}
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

-- ---------- learning center: the optional licence exam ----------
-- Available for a stage once 75% of its characters are hidden (Mastery.examReady). Built from words the
-- player has actually used; free; failing costs nothing; passing upgrades the licence (pay multiplier).
local function centerView(prof: any): any
	local lv = Learn.view(prof)
	local lic = Orders.licenseInfo(prof.license)
	return { stages = lv.stages, stage = lv.stage, money = prof.money, licZh = lic.zh, licEn = lic.en, mult = lic.mult }
end

local function usedChars(prof: any, stageId: number): { string }
	local out = {}
	for _, c in Progression.stageChars(stageId) do
		if Mastery.strength(prof, c) > 0 or (prof.mastery[c] ~= nil) then
			table.insert(out, c)
		end
	end
	return out
end

local function testStart(player: Player, prof: any, stageId: any, _practice: any)
	local s = session(player)
	Learn.ensure(prof)
	if typeof(stageId) ~= "number" or s.test or stageId > Learn.stage(prof) then
		return { ok = false }
	end
	if (prof.examsPassed or {})[tostring(stageId)] then
		return { ok = false }
	end
	if not Mastery.examReady(prof, Progression.stageChars(stageId)) then
		return { ok = false }
	end
	local chars = usedChars(prof, stageId)
	local st = Progression.stage(stageId)
	local t = { id = stageId, name = { S("考試") }, nameEn = st and st.en or "Exam", chars = chars }
	local items = Test.buildItems(t, prof.license, 14)
	s.test = { tier = t, practice = false, items = items, i = 1, answers = {} }
	Log.event(player, "test_start", { stage = stageId, items = #items })
	return { ok = true, practice = false, tier = stageId, item = Test.itemView(items[1], 1, #items) }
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
	prof.examsPassed = prof.examsPassed or {}
	if passed and not st.practice and not prof.examsPassed[tostring(t.id)] then
		prof.examsPassed[tostring(t.id)] = true
		local n = 0
		for _ in prof.examsPassed do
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
		lockedChars = nil,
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
	submitCart = submitCart,
	closeKiosk = function(_p, prof)
		local o = prof.order
		if o and o.phase == "ordering" then
			o.phase = "toRestaurant"
		end
		return { ok = true }
	end,
	floor = pressFloor,
	closeIntercom = function(p, prof)
		local o = prof.order
		session(p).intercom = nil
		if o and o.phase == "atDoor" then
			o.phase = "toCustomer"
		end
		return { ok = true }
	end,
	sleep = sleep,
	buy = buy,
	useVehicle = useVehicle,
	center = function(_p, prof)
		return { ok = true, center = centerView(prof) }
	end,
	testStart = testStart,
	testAnswer = testAnswer,
	-- the shop assistant reads the cart back before it is placed (stages 0-4)
	readBack = function(_p, prof, cart)
		local o = prof.order
		if not o or o.phase ~= "ordering" then
			return { ok = false }
		end
		local clean = Orders.sanitizeCart(o.restaurantId, cart)
		if not clean or #clean.lines == 0 then
			return { ok = false }
		end
		return { ok = true, lines = Orders.readBack(o.restaurantId, clean) }
	end,
	-- first-run placement (docs/PROGRESSION.md "Placement"): sets the starting scaffold
	placement = function(p, prof, ans)
		if typeof(ans) ~= "table" then
			return { ok = false }
		end
		local reads = if ans.reads == "yes" or ans.reads == "some" or ans.reads == "no" then ans.reads else "no"
		local script = if ans.script == "zhuyin" or ans.script == "pinyin" or ans.script == "none" then ans.script else "none"
		local heritage = ans.heritage == true
		prof.placement = { reads = reads, script = script, heritage = heritage, t = os.time() }
		prof.prefs = prof.prefs or {}
		prof.prefs.script = if script == "zhuyin" then "zhuyin" else "pinyin"
		prof.prefs.heritage = heritage
		Log.event(p, "placement", { reads = reads, script = script, heritage = heritage })
		return { ok = true }
	end,
	-- reading-aid toggles (settings, the one-time tone-colour offer)
	prefs = function(p, prof, change)
		if typeof(change) ~= "table" then
			return { ok = false }
		end
		prof.prefs = prof.prefs or {}
		for _, k in { "ruby", "tones", "toneOffered", "heritage" } do
			if typeof(change[k]) == "boolean" and prof.prefs[k] ~= change[k] then
				prof.prefs[k] = change[k]
				Log.event(p, "layer_toggle", { layer = k, on = change[k] })
			end
		end
		if change.script == "pinyin" or change.script == "zhuyin" then
			prof.prefs.script = change.script
			Log.event(p, "layer_toggle", { layer = "script", value = change.script })
		end
		return { ok = true }
	end,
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
	if now - (lastAct[player] or 0) < 0.15 then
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

-- Gloss taps and look-ups: free, logged, and they forfeit the clean-read bonus for the current job.
local lastLookup: { [Player]: { t: number, n: number } } = {}
Remotes.Lookup.OnServerEvent:Connect(function(player: Player, w: any, kind: any)
	local prof = PlayerData.get(player)
	if not prof or typeof(w) ~= "string" or #w > 40 or (kind ~= "en" and kind ~= "py") then
		return
	end
	-- budget of 20 look-ups per 5 s (a card sends "en" and "py" together, so no per-call gap)
	local now = os.clock()
	local b = lastLookup[player]
	if not b or now - b.t > 5 then
		b = { t = now, n = 0 }
		lastLookup[player] = b
	end
	b.n += 1
	if b.n > 20 then
		return
	end
	if kind == "en" then
		prof.glossTaps = (prof.glossTaps or 0) + 1
	end
	local o = prof.order
	if o then
		o.lookups = o.lookups or {}
		o.lookups[kind] = true
	end
	Log.event(player, if kind == "en" then "gloss_tap" else "lookup", { w = w, orderId = o and o.id })
end)

-- ---------- world prompts ----------
local function onInteract(player: Player, id: string)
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
	elseif id == "door" then -- apartment door: down the stairs to the lane, where the bike is parked
		goto(player, "apartment-front")
		World.ensureVehicleNearHome(player, prof.vehicle)
		if not prof.order then
			Remotes.Ui:FireClient(player, "phone", { app = "orders" })
		end
	elseif id == "home" then
		goto(player, "apartment")
	elseif id == "learning-center" then
		goto(player, "learning-center")
	elseif id == "exit" then
		goto(player, "learning-center-front")
	elseif id == "test-desk" then
		Remotes.Ui:FireClient(player, "center", centerView(prof))
	elseif string.sub(id, 1, 6) == "kiosk:" then
		openKiosk(player, prof, string.sub(id, 7))
	elseif string.sub(id, 1, 5) == "door:" then
		ringDoor(player, prof, string.sub(id, 6))
	end
	Game.push(player)
end
World.Interacted:Connect(function(player, id, _loc)
	onInteract(player, id)
end)

-- DEV ONLY (Studio): fire a world prompt from a test script, e.g. DevInteract:Invoke(player, "kiosk:<id>").
-- Prompts can't be triggered from Studio's command tools. Remove with DevSetStage before publishing.
if game:GetService("RunService"):IsStudio() then
	local dev = Instance.new("BindableFunction")
	dev.Name = "DevInteract"
	dev.OnInvoke = function(player: Player, id: string)
		if id == "?order" then -- read the live order (cart answers) for tests
			local prof = PlayerData.get(player)
			return prof and prof.order
		end
		onInteract(player, id)
		return true
	end
	dev.Parent = game:GetService("ServerStorage")

	-- DEV ONLY (Studio): jump to a stage. Every earlier wave's characters get strength 2 (enough to have
	-- unlocked the next wave) and the scripted first jobs are skipped. DevSetStage:Invoke(player, 2)
	local setStage = Instance.new("BindableFunction")
	setStage.Name = "DevSetStage"
	setStage.OnInvoke = function(player: Player, stage: number)
		local prof = PlayerData.get(player)
		if not prof or typeof(stage) ~= "number" then
			return false
		end
		Learn.ensure(prof)
		local target = 1
		for i, w in Progression.waves do
			if w.stage == stage and w.index == 1 then
				target = i
			end
		end
		for i = 1, target - 1 do
			for _, c in Progression.waves[i].chars do
				local r = prof.mastery[c] or { s = 0, d = {}, at = 0 }
				r.s = math.max(r.s, 2)
				prof.mastery[c] = r
			end
		end
		prof.waves = target
		prof.totalDeliveries = math.max(prof.totalDeliveries, #Orders.SCRIPT)
		if not prof.order then
			refreshOffers(player, prof, false)
		end
		Game.push(player)
		return Learn.stage(prof)
	end
	setStage.Parent = game:GetService("ServerStorage")
end

-- ---------- the clock runs while you play ----------
task.spawn(function()
	while true do
		task.wait(4)
		for _, p in Players:GetPlayers() do
			local prof = PlayerData.get(p)
			local s = sessions[p]
			if prof and s and s.location ~= "apartment" then
				advance(prof, 4 * Config.GameMinutesPerSecond)
			end
		end
	end
end)
-- a light push every 20 s keeps the phone clock moving without spamming the remote
task.spawn(function()
	while true do
		task.wait(20)
		for _, p in Players:GetPlayers() do
			Game.push(p)
		end
	end
end)

-- ---------- lifecycle ----------
local function onCharacter(player: Player, char: Model)
	char:WaitForChild("HumanoidRootPart")
	local prof: any = PlayerData.get(player) or PlayerData.load(player)
	-- orders saved by the pre-city version can't be resumed (no branch / city address)
	local o = prof.order
	if o and (not o.branchId or not CityMap.restaurants[o.branchId] or not CityMap.addresses[o.addressId]) then
		prof.order = nil
		o = nil
	end
	local fresh = {}
	for _, x in prof.offers do
		if x.branchId and CityMap.restaurants[x.branchId] then
			table.insert(fresh, x)
		end
	end
	prof.offers = fresh
	if o then
		if o.phase == "ordering" then
			o.phase = "toRestaurant"
		elseif o.phase == "atDoor" then
			o.phase = "toCustomer"
		end
	end
	local s = session(player)
	s.busy, s.intercom, s.test = false, nil, nil
	applyWorld(player, prof)
	task.wait()
	goto(player, "apartment")
	if #prof.offers == 0 and not prof.order then
		refreshOffers(player, prof, false)
	end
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
