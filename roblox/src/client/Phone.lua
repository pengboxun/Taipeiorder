--!strict
-- The in-game phone (port of js/game/phone.js): 飯到了 orders, 地圖, 錢包, 漢字, 執照, 購物, 設定.
-- It only shows the server's view (ClientState.profile) and sends requests through Remotes.Act.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Data = require(Shared.Data)
local Seg = require(Shared.Seg)
local ClientState = require(script.Parent.ClientState)
local GlossText = require(script.Parent.GlossText)
local MapView = require(script.Parent.MapView)
local NavClient = require(script.Parent.NavClient)
local Navigation = require(Shared.Navigation)
local Ui = require(script.Parent.Ui)
local RunService = game:GetService("RunService")

local S, P = Seg.S, Seg.P
local C = Ui.C
local shop = Data.load("shop")
local charsDict = Data.load("chars").chars :: { [string]: any }

local APPS = {
	{ id = "orders", zh = "飯到了", en = "Orders", color = Color3.fromHex("#ff6a2b"), glyph = "飯" },
	{ id = "map", zh = "地圖", en = "Map", color = Color3.fromHex("#2f9e6b"), glyph = "圖" },
	{ id = "wallet", zh = "錢包", en = "Wallet", color = Color3.fromHex("#d49a1f"), glyph = "錢" },
	{ id = "chars", zh = "漢字", en = "Characters", color = Color3.fromHex("#c0392b"), glyph = "字" },
	{ id = "license", zh = "執照", en = "License", color = Color3.fromHex("#3a6fd8"), glyph = "照" },
	{ id = "shop", zh = "購物", en = "Shop", color = Color3.fromHex("#8e44ad"), glyph = "買" },
	{ id = "settings", zh = "設定", en = "Settings", color = Color3.fromHex("#5d6778"), glyph = "設" },
}

local PHASE: { [string]: { string } } = {
	toRestaurant = { "Ride to the restaurant", "Follow 地圖 (the map). At the shop, use the order kiosk (E)." },
	ordering = { "Ordering at the kiosk", "Enter the customer's order and press 下單." },
	toCustomer = { "Ride to the customer", "Follow the map, find the house number, ring the door (E)." },
	atDoor = { "At the door", "Pick the floor on the intercom." },
}

export type Api = {
	act: (string, ...any) -> any,
	onWord: (seg: any) -> (),
}

local Phone = {}

local api: Api
local gui: ScreenGui
local frame: Frame
local screen: Frame
local statusClock: TextLabel
local statusMoney: TextLabel
local isOpen = false
local current = "home"
local ctx = "phone"
local scrollY = 0

local function g(parent: Instance, segs: { any }?, o: GlossText.Options?): Frame
	local opts: any = o or {}
	opts.ctx = opts.ctx or ctx
	opts.onWord = opts.onWord or api.onWord
	local f = GlossText.render(parent, segs, opts)
	f.LayoutOrder = Ui.nextOrder()
	return f
end

-- zh label (no readings) + small English, in one row
local function zhEn(parent: Instance, segs: { any }, en: string, size: number?): Frame
	local r = Ui.row(parent, 6)
	g(r, segs, { ruby = false, hanSize = size or 15, wrap = false })
	Ui.text(r, en, (size or 15) - 3, C.muted, false, false)
	return r
end

local function h3(parent: Instance, segs: { any }?, en: string)
	local r = Ui.row(parent, 6)
	if segs then
		g(r, segs, { hanSize = 16, wrap = false })
	end
	Ui.text(r, en, 13, C.muted, true, false)
end

local function badge(parent: Instance, level: number, zh: string): Frame
	local b = Instance.new("Frame")
	b.BackgroundColor3 = Ui.LIC[level] or Ui.LIC[0]
	b.AutomaticSize = Enum.AutomaticSize.XY
	b.Size = UDim2.fromOffset(0, 0)
	b.LayoutOrder = Ui.nextOrder()
	Ui.corner(b, 6)
	Ui.pad(b, 2, 7)
	GlossText.render(b, { S(zh) }, { ruby = false, hanSize = 13, wrap = false, ctx = ctx, color = Color3.fromHex("#10141c"), onWord = api.onWord })
	b.Parent = parent
	return b
end

-- ---------- 飯到了 ----------
local function orderCard(parent: Instance, o: any, kind: string): Frame
	local card = Ui.box(parent, if kind == "current" then C.card2 else C.card, 12, 12)
	Ui.list(card, 8)
	local head = Ui.row(card, 8)
	local nameBox = Ui.box(head)
	nameBox.Size = UDim2.new(1, -110, 0, 0)
	g(nameBox, o.restaurant, { hanSize = 20 })
	local payBox = Ui.box(head)
	payBox.Size = UDim2.new(0, 100, 0, 0)
	Ui.list(payBox, 0, false, Enum.HorizontalAlignment.Right)
	local pay = Ui.text(payBox, Ui.money(o.pay), 18, C.gold, true, false)
	pay.TextXAlignment = Enum.TextXAlignment.Right
	if o.mult ~= 1 then
		Ui.text(payBox, string.format("(%d×%s)", o.base, tostring(o.mult)), 11, C.muted, false, false)
	end
	local meta = Ui.row(card, 10)
	Ui.text(meta, o.number, 13, C.accent, true, false)
	if o.toShop then
		Ui.text(meta, ("→店 %dm · →客 %dm"):format(o.toShop, o.toCustomer or 0), 12, C.muted, false, false)
	else
		Ui.text(meta, o.km .. " km", 12, C.muted, false, false)
	end
	if kind == "current" and PHASE[o.phase] then
		Ui.text(meta, PHASE[o.phase][1], 12, C.good, true, false)
	end
	for _, l in o.lines do
		g(card, l, { hanSize = 20 })
	end
	if o.opts then
		g(card, o.opts, { hanSize = 18 })
	end
	local function field(k: string, segs: { any }, size: number?)
		local f = Ui.box(card)
		Ui.list(f, 2)
		g(f, { S(k) }, { ruby = false, hanSize = 12, color = C.muted })
		g(f, segs, { hanSize = size or 18 })
	end
	field("餐廳", o.branchAddress or {}, 15)
	field("地址", o.address)
	field("客人", o.customer)
	if o.note then
		field("備註", o.note)
	end
	return card
end

local function drawOrders(body: Instance)
	local prof = ClientState.profile
	local o = prof.order
	if o then
		h3(body, { S("訂單") }, "Current order")
		local card = orderCard(body, o, "current")
		local hint = PHASE[o.phase] and PHASE[o.phase][2]
		if hint and hint ~= "" then
			Ui.text(card, hint, 13, C.muted)
		end
		if o.phase == "toRestaurant" or o.phase == "toCustomer" then
			Ui.button(card, "導航  Navigate", "primary", function()
				Phone.show("map")
			end, 1)
		end
		return
	end
	if prof.deliveriesToday >= prof.ordersPerDay then
		local b = Ui.box(body, C.card, 12, 14)
		Ui.list(b, 10)
		g(b, { S("今天"), S("辛苦了"), P("！") }, { hanSize = 24 })
		Ui.text(b, ("You've done %d deliveries today. Ride home and sleep (rent %s is paid at night)."):format(prof.ordersPerDay, Ui.money(prof.rent)), 14, C.muted)
		return
	end
	local top = Ui.row(body, 8)
	g(top, { S("新訂單") }, { hanSize = 16, wrap = false })
	Ui.text(top, "New orders", 13, C.muted, true, false)
	Ui.button(top, "換一批 +5 min", "ghost", function()
		ctx = GlossText.newView("phone:orders")
		api.act("refresh")
	end)
	if #prof.offers == 0 then
		Ui.text(body, "No orders right now.", 14, C.muted)
	end
	for _, off in prof.offers do
		local card = orderCard(body, off, "offer")
		Ui.button(card, "接單  Accept", "primary", function()
			api.act("accept", off.id)
		end, 1)
	end
	for _, l in prof.locked or {} do
		local b = Ui.box(body, C.card, 12, 12)
		b.BackgroundTransparency = 0.5
		Ui.list(b, 4)
		g(b, l.name, { hanSize = 18 })
		Ui.text(b, ("Needs a %s license (pass tier %d at the learning center)."):format(l.need, l.tier), 13, C.muted)
	end
end

-- ---------- 地圖 ----------
local mapConn: RBXScriptConnection? = nil
local function stopMap()
	if mapConn then
		mapConn:Disconnect()
		mapConn = nil
	end
end

local function drawMap(body: Instance)
	stopMap()
	local st = NavClient.state
	-- next step, big, on top
	local banner = Ui.box(body, Color3.fromHex("#1a73e8"), 12, 12)
	Ui.list(banner, 4)
	local holder = Ui.box(body)
	holder.AutomaticSize = Enum.AutomaticSize.None
	holder.Size = UDim2.new(1, 0, 0, 300)
	local m = MapView.new(holder, { ctx = ctx, view = 320, onWord = api.onWord })
	local function fit()
		holder.Size = UDim2.new(1, 0, 0, math.floor(holder.AbsoluteSize.X * 0.95))
	end
	holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	task.defer(fit)
	local stepsBox = Ui.box(body, C.card, 10, 10)
	Ui.list(stepsBox, 6)

	local function drawSteps()
		Ui.clear(banner)
		Ui.list(banner, 4)
		Ui.clear(stepsBox)
		Ui.list(stepsBox, 6)
		if not st.active or not st.steps then
			g(banner, { S("你在這裡") }, { hanSize = 18, color = Color3.new(1, 1, 1) })
			Ui.text(banner, "No route — accept an order in 飯到了 to get directions.", 13, Color3.new(1, 1, 1))
			stepsBox.Visible = false
			return
		end
		stepsBox.Visible = true
		local steps = st.steps :: { any }
		local cur = steps[st.stepIndex]
		local dest = if st.targetKind == "restaurant" then "To the restaurant" else "To the customer"
		if st.indoors then
			Ui.text(banner, "Go outside to start the route.", 13, Color3.new(1, 1, 1))
		end
		g(banner, Navigation.stepSegs(cur, if cur.turn == "arrive" then nil else NavClient.shownDistance()), { hanSize = 22, color = Color3.new(1, 1, 1) })
		Ui.text(banner, ("%s · %d m left"):format(dest, math.floor(st.left + 0.5)), 12, Color3.fromHex("#dbe8ff"))
		for i, s in steps do
			if i >= st.stepIndex then
				local r = Ui.box(stepsBox)
				Ui.list(r, 2)
				g(r, Navigation.stepSegs(s), { hanSize = if i == st.stepIndex then 17 else 15, color = if i == st.stepIndex then C.text else C.muted })
			end
		end
	end
	drawSteps()
	local unsub = NavClient.onChanged(function()
		if body.Parent and current == "map" then
			drawSteps()
		end
	end)
	mapConn = RunService.RenderStepped:Connect(function()
		if not body.Parent or current ~= "map" or not isOpen then
			unsub()
			stopMap()
			return
		end
		m.update()
	end)
end

-- ---------- 錢包 ----------
local function drawWallet(body: Instance)
	local prof = ClientState.profile
	local card = Ui.box(body, Color3.fromHex("#2a2217"), 14, 14)
	Ui.list(card, 6)
	Ui.text(card, "Balance", 12, C.muted)
	Ui.text(card, Ui.money(prof.money), 30, C.gold, true)
	g(card, { Seg.MONEY(prof.money) }, { hanSize = 16 })
	local r = Ui.row(card, 14)
	zhEn(r, { S("今天"), S("收入") }, Ui.money(prof.earnedToday or 0), 13)
	zhEn(r, { S("評分") }, string.format("★%.2f", prof.rating or 5), 13)
	h3(body, nil, "Transactions")
	if #(prof.tx or {}) == 0 then
		Ui.text(body, "Nothing yet.", 13, C.muted)
	end
	for _, t in prof.tx or {} do
		local row = Ui.box(body, C.card, 10, 10)
		local left = Ui.box(row)
		left.Size = UDim2.new(1, -110, 0, 0)
		Ui.list(left, 2)
		g(left, { S(t.label ~= "" and t.label or "—") }, { ruby = false, hanSize = 15 })
		Ui.text(left, ("%s · Day %d %s"):format(t.en or "", t.day or 0, Ui.clock(t.clock or 0)), 11, C.muted)
		local amt = Ui.text(row, (if t.amount >= 0 then "+" else "−") .. Ui.money(t.amount), 15, if t.amount >= 0 then C.good else C.bad, true, false)
		amt.AnchorPoint = Vector2.new(1, 0.5)
		amt.Position = UDim2.new(1, 0, 0.5, 0)
	end
end

-- ---------- 漢字 ----------
local function drawChars(body: Instance)
	local prof = ClientState.profile
	local seen, passed = 0, 0
	for _, n in prof.seen or {} do
		if n > 0 then
			seen += 1
		end
	end
	for _, t in prof.tiers or {} do
		if t.passed then
			passed += #t.chars
		end
	end
	local sum = Ui.row(body, 18)
	Ui.text(sum, seen .. " seen", 15, C.text, true, false)
	Ui.text(sum, passed .. " passed", 15, C.good, true, false)
	local legend = Ui.row(body, 10)
	for _, it in { { C.card, "new" }, { Color3.fromHex("#3a4560"), "seen 1×" }, { Color3.fromHex("#2c6b4d"), "seen 2×+" }, { Color3.fromHex("#6b5a1e"), "passed" } } do
		local chip = Ui.text(legend, "  " .. it[2] .. "  ", 11, C.text, true, false)
		chip.BackgroundTransparency = 0
		chip.BackgroundColor3 = it[1]
		Ui.corner(chip, 4)
	end
	for _, t in prof.tiers or {} do
		local sec = Ui.box(body, C.card, 12, 10)
		Ui.list(sec, 6)
		local hr = Ui.row(sec, 6)
		Ui.text(hr, "T" .. t.id, 14, C.accent, true, false)
		g(hr, t.name, { ruby = false, hanSize = 14, wrap = false })
		Ui.text(hr, if t.passed then "已通過" elseif t.eligible then "Test ready" else ("%d%%"):format(math.round(t.pct * 100)), 12, if t.eligible or t.passed then C.good else C.muted, true, false)
		Ui.progress(sec, t.pct, 0.75)
		local grid = Ui.box(sec)
		local gl = Instance.new("UIGridLayout")
		gl.CellSize = UDim2.fromOffset(38, 46)
		gl.CellPadding = UDim2.fromOffset(4, 4)
		gl.SortOrder = Enum.SortOrder.LayoutOrder
		gl.Parent = grid
		for i, c in t.chars do
			local n = (prof.seen or {})[c] or 0
			local col = if t.passed then Color3.fromHex("#6b5a1e") elseif n >= 2 then Color3.fromHex("#2c6b4d") elseif n > 0 then Color3.fromHex("#3a4560") else C.card2
			local tile = Instance.new("TextButton")
			tile.Text = ""
			tile.AutoButtonColor = true
			tile.BackgroundColor3 = col
			tile.LayoutOrder = i
			Ui.corner(tile, 6)
			local l = Ui.text(tile, c, 22, C.text, false, false)
			l.Font = Enum.Font.GothamMedium
			l.AnchorPoint = Vector2.new(0.5, 0.5)
			l.Position = UDim2.fromScale(0.5, 0.45)
			if n > 0 then
				local cnt = Ui.text(tile, tostring(math.min(99, n)), 9, C.muted, true, false)
				cnt.AnchorPoint = Vector2.new(1, 1)
				cnt.Position = UDim2.new(1, -3, 1, -1)
			end
			tile.Activated:Connect(function()
				local d = charsDict[c] or {}
				api.onWord({ w = c, py = d.py, zy = d.zy, en = d.en, chars = { { c = c, py = d.py, zy = d.zy, tone = d.tone, en = d.en } } })
			end)
			tile.Parent = grid
		end
	end
end

-- ---------- 執照 ----------
local function drawLicense(body: Instance)
	local prof = ClientState.profile
	local lic = prof.licenseInfo or Config.Licenses[1]
	local card = Ui.box(body, Color3.fromHex("#1b2a4a"), 14, 14)
	Ui.list(card, 8)
	g(card, { S("飯到了"), P(" "), S("外送員"), P(" "), S("執照") }, { ruby = false, hanSize = 16 })
	Ui.text(card, "Fan Dao Le rider license", 12, C.muted)
	local r = Ui.row(card, 10)
	badge(r, lic.level, lic.zh)
	Ui.text(r, ("%s · Level %d"):format(lic.en, lic.level), 15, C.text, true, false)
	Ui.text(r, ("×%.1f"):format(lic.mult), 22, C.gold, true, false)
	local nextLic = Config.Licenses[lic.level + 2]
	Ui.text(card, lic.perk .. (if nextLic then (" · Next: %s ×%s"):format(nextLic.en, tostring(nextLic.mult)) else ""), 12, C.muted)
	h3(body, nil, "Levels")
	for _, l in Config.Licenses do
		local row = Ui.box(body, if l.level == lic.level then C.card2 else C.card, 10, 8)
		Ui.list(row, 8, true)
		badge(row, l.level, l.zh)
		Ui.text(row, "×" .. tostring(l.mult), 14, C.gold, true, false)
		local p = Ui.text(row, l.perk, 12, if l.level <= lic.level then C.text else C.muted, false, false)
		p.TextWrapped = true
	end
	h3(body, nil, "Next test")
	local nextTier
	for _, t in prof.tiers or {} do
		if not t.passed then
			nextTier = t
			break
		end
	end
	if not nextTier then
		Ui.text(body, "All tiers passed!", 14, C.good)
	else
		local b = Ui.box(body, C.card, 12, 12)
		Ui.list(b, 6)
		local hr = Ui.row(b, 6)
		Ui.text(hr, "T" .. nextTier.id, 14, C.accent, true, false)
		g(hr, nextTier.name, { ruby = false, hanSize = 14, wrap = false })
		Ui.text(hr, nextTier.nameEn, 12, C.muted, false, false)
		Ui.progress(b, nextTier.pct, 0.75)
		Ui.text(b, if nextTier.eligible
			then ("Eligible! Take it at the learning center (龍泉街). Fee %s."):format(Ui.money(prof.testFee or 100))
			else ("%d/%d characters seen 2+ times — need 75%% (%d)."):format(nextTier.ready, nextTier.total, math.ceil(nextTier.total * 0.75)), 13, C.muted)
	end
end

-- ---------- 購物 ----------
local function drawShop(body: Instance)
	local prof = ClientState.profile
	local bal = Ui.row(body, 8)
	Ui.text(bal, "Balance", 13, C.muted, false, false)
	Ui.text(bal, Ui.money(prof.money), 16, C.gold, true, false)
	local function section(segs: { any }, en: string, kind: string, list: { any })
		h3(body, segs, en)
		for _, it in list do
			local owned = if kind == "vehicle" then (table.find(prof.ownedVehicles or {}, it.id) ~= nil or it.owned == true) else table.find(prof.furniture or {}, it.id) ~= nil
			local inUse = kind == "vehicle" and prof.vehicle == it.id
			local row = Ui.box(body, C.card, 12, 10)
			local left = Ui.box(row)
			left.Size = UDim2.new(1, -130, 0, 0)
			Ui.list(left, 2)
			g(left, Seg.asSegs(it.name), { hanSize = 18 })
			Ui.text(left, (it.nameEn or it.id) .. (if kind == "vehicle" then (" · %s× speed"):format(tostring(it.speed or 1)) else ""), 12, C.muted)
			local right = Ui.box(row)
			right.AnchorPoint = Vector2.new(1, 0.5)
			right.Position = UDim2.new(1, 0, 0.5, 0)
			right.Size = UDim2.new(0, 124, 0, 0)
			Ui.list(right, 0, false, Enum.HorizontalAlignment.Right)
			if inUse then
				Ui.text(right, "使用中 In use", 13, C.good, true, false)
			elseif owned and kind == "vehicle" then
				Ui.button(right, "使用 Use", "plain", function()
					api.act("useVehicle", it.id)
				end)
			elseif owned then
				Ui.text(right, "已擁有 Owned", 13, C.muted, true, false)
			else
				local can = prof.money >= (it.price or 0)
				local b = Ui.button(right, "買 " .. Ui.money(it.price or 0), if can then "primary" else "plain", function()
					if prof.money >= (it.price or 0) then
						api.act("buy", kind, it.id)
					end
				end)
				b.TextTransparency = if can then 0 else 0.45
			end
		end
	end
	section({ S("交通工具") }, "Vehicles — faster rides", "vehicle", shop.vehicles)
	section({ S("家具") }, "Furniture for your apartment", "furniture", shop.furniture)
end

-- ---------- 設定 ----------
local function drawSettings(body: Instance)
	h3(body, nil, "Reading aids")
	local b = Ui.box(body, C.card, 12, 12)
	Ui.list(b, 8)
	zhEn(b, { S("拼音"), P(" / "), S("注音") }, "Reading shown above text", 15)
	local seg = Ui.row(b, 6)
	for _, it in { { "pinyin", "Pinyin" }, { "zhuyin", "注音" }, { "off", "Off" } } do
		local btn = Ui.button(seg, it[2], if ClientState.mode == it[1] then "primary" else "plain", function()
			ClientState.setMode(it[1])
		end)
		btn.Name = "Mode_" .. it[1]
	end
	local t = Ui.box(body, C.card, 12, 12)
	Ui.list(t, 8)
	zhEn(t, { S("聲調"), S("顏色") }, "Tone colors: 1 red · 2 green · 3 blue · 4 purple", 15)
	g(t, { S("媽"), S("麻"), S("馬"), S("罵") }, { hanSize = 26, count = false })
	local tb = Ui.button(t, if ClientState.tones then "On" else "Off", if ClientState.tones then "primary" else "plain", function()
		ClientState.setTones(not ClientState.tones)
	end)
	tb.Name = "Tones"
	h3(body, { S("研究"), S("資料") }, "Research data")
	Ui.text(body, "Research logging is off in this build. It needs a consent screen and IRB sign-off before real players (HANDOFF Step 4).", 12, C.muted)
	Ui.text(body, "Fan Dao Le, the restaurants and the learning center are fictional. Street names are real Taipei streets.", 11, C.muted)
end

local DRAW: { [string]: (Instance) -> () } = {
	orders = drawOrders,
	map = drawMap,
	wallet = drawWallet,
	chars = drawChars,
	license = drawLicense,
	shop = drawShop,
	settings = drawSettings,
}

-- ---------- frame ----------
local function statusBar()
	local prof = ClientState.profile
	statusClock.Text = Ui.clock(prof.clock or Config.DayStart)
	statusMoney.Text = Ui.money(prof.money or 0)
end

local function drawHome()
	local prof = ClientState.profile
	local lic = prof.licenseInfo or Config.Licenses[1]
	local body = Ui.scroll(screen, 12)
	Ui.pad(body, 12, 12, 20, 12)
	local w = Ui.box(body, Color3.fromHex("#1d2638"), 16, 14)
	Ui.list(w, 8)
	local r1 = Ui.row(w, 10)
	g(r1, { S("第"), P(tostring(prof.day or 1)), S("天") }, { ruby = false, hanSize = 22, wrap = false })
	Ui.text(r1, Ui.clock(prof.clock or Config.DayStart), 22, C.text, true, false)
	local r2 = Ui.row(w, 12)
	Ui.text(r2, string.format("★ %.1f", prof.rating or 5), 14, C.gold, true, false)
	Ui.text(r2, ("%d/%d today"):format(prof.deliveriesToday or 0, prof.ordersPerDay or 8), 14, C.text, false, false)
	badge(r2, lic.level, lic.zh)
	local o = prof.order
	local obj = if o then (PHASE[o.phase] and PHASE[o.phase][1] or "Order in progress")
		elseif (prof.deliveriesToday or 0) >= (prof.ordersPerDay or 8) then "Day done — go home and sleep"
		else "Take an order in the Orders app"
	Ui.text(w, obj, 13, C.accent, true)

	local grid = Ui.box(body)
	local gl = Instance.new("UIGridLayout")
	gl.CellSize = UDim2.new(0.25, -8, 0, 92)
	gl.CellPadding = UDim2.fromOffset(8, 10)
	gl.SortOrder = Enum.SortOrder.LayoutOrder
	gl.Parent = grid
	for i, a in APPS do
		local b = Instance.new("TextButton")
		b.Name = "App_" .. a.id
		b.Text = ""
		b.BackgroundTransparency = 1
		b.LayoutOrder = i
		Ui.list(b, 3, false, Enum.HorizontalAlignment.Center)
		local icon = Instance.new("Frame")
		icon.Size = UDim2.fromOffset(52, 52)
		icon.BackgroundColor3 = a.color
		icon.LayoutOrder = 1
		Ui.corner(icon, 14)
		local gl2 = Ui.text(icon, a.glyph, 26, Color3.new(1, 1, 1), true, false)
		gl2.AnchorPoint = Vector2.new(0.5, 0.5)
		gl2.Position = UDim2.fromScale(0.5, 0.5)
		if a.id == "orders" and (o or ((prof.deliveriesToday or 0) < (prof.ordersPerDay or 8) and #(prof.offers or {}) > 0)) then
			local bd = Ui.text(icon, if o then "1" else tostring(#prof.offers), 12, Color3.new(1, 1, 1), true, false)
			bd.BackgroundTransparency = 0
			bd.BackgroundColor3 = C.bad
			bd.Size = UDim2.fromOffset(20, 20)
			bd.AutomaticSize = Enum.AutomaticSize.None
			bd.TextXAlignment = Enum.TextXAlignment.Center
			bd.Position = UDim2.new(1, -12, 0, -6)
			Ui.corner(bd, 10)
		end
		icon.Parent = b
		local lab = GlossText.render(b, { S(a.zh) }, { ruby = false, hanSize = 13, wrap = false, ctx = ctx, count = true })
		lab.LayoutOrder = 2
		local en = Ui.text(b, a.en, 10, C.muted, false, false)
		en.LayoutOrder = 3
		b.Activated:Connect(function()
			Phone.show(a.id)
		end)
		b.Parent = grid
	end
end

local function draw()
	statusBar()
	local old = screen:FindFirstChild("AppBody") :: ScrollingFrame?
	if old then
		scrollY = old.CanvasPosition.Y
	end
	Ui.clear(screen)
	if current == "home" then
		drawHome()
		return
	end
	local app
	for _, a in APPS do
		if a.id == current then
			app = a
		end
	end
	local head = Instance.new("Frame")
	head.Size = UDim2.new(1, 0, 0, 48)
	head.BackgroundColor3 = app.color
	head.BorderSizePixel = 0
	head.Parent = screen
	local back = Ui.button(head, "‹", "ghost", function()
		Phone.show("home")
	end)
	back.Name = "Back"
	back.TextColor3 = Color3.new(1, 1, 1)
	back.TextSize = 28
	back.Position = UDim2.fromOffset(4, 4)
	local tl = Ui.row(head, 8)
	tl.Position = UDim2.fromOffset(52, 0)
	tl.Size = UDim2.new(1, -60, 1, 0)
	tl.AutomaticSize = Enum.AutomaticSize.None
	GlossText.render(tl, { S(app.zh) }, { ruby = false, hanSize = 19, wrap = false, ctx = ctx, color = Color3.new(1, 1, 1), onWord = api.onWord })
	Ui.text(tl, app.en, 13, Color3.new(1, 1, 1), true, false)
	local body = Ui.scroll(screen, 10)
	body.Name = "AppBody"
	body.Position = UDim2.fromOffset(0, 48)
	body.Size = UDim2.new(1, 0, 1, -48)
	Ui.pad(body, 12, 12, 24, 12)
	DRAW[current](body)
	task.defer(function()
		if body.Parent then
			body.CanvasPosition = Vector2.new(0, scrollY)
		end
	end)
end

function Phone.show(id: string)
	if id ~= current then
		ctx = GlossText.newView("phone:" .. id)
		scrollY = 0
	end
	current = id
	draw()
end

function Phone.open(id: string?)
	if not isOpen then
		isOpen = true
		frame.Visible = true
		ctx = GlossText.newView("phone")
	end
	Phone.show(id or current)
end

function Phone.close()
	if not isOpen then
		return
	end
	isOpen = false
	frame.Visible = false
	Ui.clear(screen)
end

function Phone.toggle()
	if isOpen then
		Phone.close()
	else
		Phone.open()
	end
end

function Phone.isOpen(): boolean
	return isOpen
end

function Phone.mount(parent: ScreenGui, a: Api)
	api = a
	gui = parent
	frame = Instance.new("Frame")
	frame.Name = "Phone"
	frame.AnchorPoint = Vector2.new(1, 0.5)
	frame.Position = UDim2.new(1, -16, 0.5, 0)
	frame.Size = UDim2.new(0.96, 0, 0.94, 0)
	frame.BackgroundColor3 = Color3.fromHex("#05070b")
	frame.Visible = false
	frame.ZIndex = 10
	Ui.corner(frame, 30)
	local lim = Instance.new("UISizeConstraint")
	lim.MaxSize = Vector2.new(430, 820)
	lim.Parent = frame
	Ui.pad(frame, 8)

	local inner = Instance.new("Frame")
	inner.Size = UDim2.fromScale(1, 1)
	inner.BackgroundColor3 = C.bg
	inner.ClipsDescendants = true
	Ui.corner(inner, 24)
	inner.Parent = frame

	local status = Instance.new("Frame")
	status.Size = UDim2.new(1, 0, 0, 34)
	status.BackgroundTransparency = 1
	status.Parent = inner
	statusClock = Ui.text(status, "17:00", 14, C.text, true, false)
	statusClock.Position = UDim2.fromOffset(18, 9)
	statusMoney = Ui.text(status, "NT$0", 14, C.gold, true, false)
	statusMoney.AnchorPoint = Vector2.new(1, 0)
	statusMoney.Position = UDim2.new(1, -52, 0, 9)
	local close = Ui.button(status, "×", "ghost", function()
		Phone.close()
	end)
	close.Name = "Close"
	close.TextColor3 = C.text
	close.TextSize = 24
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -6, 0, -3)

	screen = Instance.new("Frame")
	screen.Name = "Screen"
	screen.BackgroundTransparency = 1
	screen.Position = UDim2.fromOffset(0, 34)
	screen.Size = UDim2.new(1, 0, 1, -58)
	screen.Parent = inner

	local homeBar = Instance.new("TextButton")
	homeBar.Name = "HomeBar"
	homeBar.Text = ""
	homeBar.AnchorPoint = Vector2.new(0.5, 1)
	homeBar.Position = UDim2.new(0.5, 0, 1, -8)
	homeBar.Size = UDim2.fromOffset(120, 6)
	homeBar.BackgroundColor3 = C.muted
	Ui.corner(homeBar, 3)
	homeBar.Activated:Connect(function()
		Phone.show("home")
	end)
	homeBar.Parent = inner

	frame.Parent = gui

	ClientState.onChanged(function()
		if isOpen then
			draw()
		end
	end)
end

return Phone
