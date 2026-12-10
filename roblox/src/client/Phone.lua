--!strict
-- The in-game phone (port of js/game/phone.js): 飯到了 orders, 地圖, 錢包, 漢字, 執照, 購物, 設定.
-- It only shows the server's view (ClientState.profile) and sends requests through Remotes.Act.
--
-- Look: a dark smartphone (bezel, island, status bar, home indicator) over a warm Taipei-night
-- wallpaper; apps are grouped cards with soft 1px strokes, orange primary actions, gold money.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CityMap = require(Shared.CityMap)
local Config = require(Shared.Config)
local Data = require(Shared.Data)
local Seg = require(Shared.Seg)
local ClientState = require(script.Parent.ClientState)
local GlossText = require(script.Parent.GlossText)
local MapView = require(script.Parent.MapView)
local NavClient = require(script.Parent.NavClient)
local Navigation = require(Shared.Navigation)
local Progression = require(Shared.Progression)
local Ui = require(script.Parent.Ui)

local S, P = Seg.S, Seg.P
local C = Ui.C
local shop = Data.load("shop")
local charsDict = Data.load("chars").chars :: { [string]: any }

local WHITE = Color3.new(1, 1, 1)
local COL = {
	card = Color3.fromHex("#161d2b"),
	card2 = Color3.fromHex("#1d2536"),
	inset = Color3.fromHex("#0d121b"),
	blue = Color3.fromHex("#1a73e8"),
	blueDark = Color3.fromHex("#1253b5"),
}

-- stage: when the app appears (docs/PROGRESSION.md: the first screen is stripped to orders + map);
-- zhStage: when its label switches from English to Chinese (app chrome stays English until then).
local APPS = {
	{ id = "orders", zh = "飯到了", en = "Orders", color = Color3.fromHex("#ff6a2b"), glyph = "飯", icon = "O", stage = 0, zhStage = 5 },
	{ id = "map", zh = "地圖", en = "Map", color = Color3.fromHex("#2f9e6b"), glyph = "圖", icon = "M", stage = 0, zhStage = 4 },
	{ id = "wallet", zh = "錢包", en = "Wallet", color = Color3.fromHex("#d49a1f"), glyph = "錢", icon = "$", stage = 1, zhStage = 3 },
	{ id = "chars", zh = "漢字", en = "Progress", color = Color3.fromHex("#c0392b"), glyph = "字", icon = "字", stage = 2, zhStage = 3 },
	{ id = "license", zh = "執照", en = "License", color = Color3.fromHex("#3a6fd8"), glyph = "照", icon = "★", stage = 3, zhStage = 4 },
	{ id = "shop", zh = "購物", en = "Shop", color = Color3.fromHex("#8e44ad"), glyph = "買", icon = "⌂", stage = 3, zhStage = 4 },
	{ id = "settings", zh = "設定", en = "Settings", color = Color3.fromHex("#5d6778"), glyph = "設", icon = "設", stage = 2, zhStage = 3 },
}
local function appOpen(a: any): boolean
	return ClientState.stage() >= a.stage
end
local function appZh(a: any): boolean
	return ClientState.stage() >= a.zhStage
end

local PHASE: { [string]: { string } } = {
	toRestaurant = { "Ride to the restaurant", "Follow 地圖 (the map). At the shop, use the order kiosk (E)." },
	ordering = { "Ordering at the kiosk", "Enter the customer's order and press 下單." },
	toCustomer = { "Ride to the customer", "Follow the map, find the house number, ring the door (E)." },
	atDoor = { "At the door", "Pick the floor on the intercom." },
}
-- the order's journey, for the stepper on the current-order card
local STEPS = {
	{ phase = "toRestaurant", zh = "店" },
	{ phase = "ordering", zh = "點餐" },
	{ phase = "toCustomer", zh = "客" },
	{ phase = "atDoor", zh = "門" },
}

local BRAND_COLOR: { [string]: Color3 } = {
	milkshack = Color3.fromHex("#8fae2b"),
	ama = Color3.fromHex("#c8352a"),
	yansuji = Color3.fromHex("#e8a80c"),
}

local TURN_ICON = { start = "↑", straight = "↑", left = "←", right = "→", uturn = "↓", arrive = "到" }

export type Api = {
	act: (string, ...any) -> any,
	onWord: (seg: any) -> (),
}

local Phone = {}

local api: Api
local gui: ScreenGui
local frame: Frame
local screen: Frame
local wallpaper: Frame
local statusClock: TextLabel
local statusMoney: TextLabel
local isOpen = false
local current = "home"
local ctx = "phone"
local scrollY = 0

local SCREEN_TOP = 40 -- status bar height
local SCREEN_BOTTOM = 24 -- home indicator area
local SHOWN = UDim2.new(1, -16, 0.5, 0)
local HIDDEN = UDim2.new(1, 480, 0.5, 0)

-- ---------- small style kit (local: Ui.lua belongs to the screens) ----------
local function shade(c: Color3, k: number): Color3
	if k >= 0 then
		return c:Lerp(WHITE, k)
	end
	return c:Lerp(Color3.new(0, 0, 0), -k)
end

local function stroke(p: Instance, color: Color3?, th: number?, transparency: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color or WHITE
	s.Thickness = th or 1
	s.Transparency = transparency or 0.9
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = p
	return s
end

-- Paints `p` with a vertical (rotation 90) gradient. Sets the base color to white so the
-- gradient colors show as given.
local function paint(p: GuiObject, top: Color3, bottom: Color3, rotation: number?): UIGradient
	p.BackgroundColor3 = WHITE
	local gr = Instance.new("UIGradient")
	gr.Color = ColorSequence.new(top, bottom)
	gr.Rotation = rotation or 90
	gr.Parent = p
	return gr
end

-- A UIGradient on a TextLabel tints its text too: move the text onto a clean child label.
local function liftText(l: TextLabel)
	local t = Instance.new("TextLabel")
	t.Name = "Glyph"
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = l.Text
	t.Font = l.Font
	t.TextSize = l.TextSize
	t.TextColor3 = l.TextColor3
	t.ZIndex = l.ZIndex
	t.Parent = l
	l.Text = ""
end

local function card(parent: Instance, color: Color3?, padding: number?, gap: number?): Frame
	local f = Ui.box(parent, color or COL.card, 16, padding or 14)
	stroke(f)
	Ui.list(f, gap or 10)
	return f
end

local function pill(parent: Instance, text: string, bg: Color3, fg: Color3?, size: number?): TextLabel
	local l = Ui.text(parent, text, size or 12, fg or C.text, true, false)
	l.BackgroundTransparency = 0
	l.BackgroundColor3 = bg
	Ui.pad(l, 4, 9)
	Ui.corner(l, 10)
	return l
end

local function unpad(b: Instance)
	local pd = b:FindFirstChildOfClass("UIPadding")
	if pd then
		pd:Destroy()
	end
end

local function wrapRow(parent: Instance, gap: number?): Frame
	local r = Ui.row(parent, gap or 6)
	local l = r:FindFirstChildOfClass("UIListLayout")
	if l then
		l.Wraps = true
	end
	return r
end

local function primary(parent: Instance, text: string, onClick: () -> ()): TextButton
	local b = Ui.button(parent, text, "primary", onClick, 1)
	b.Size = UDim2.new(1, 0, 0, 44)
	b.TextSize = 16
	Ui.corner(b, 12)
	return b
end

-- Track with gradient fill and an optional pass mark.
local function progress(parent: Instance, pct: number, mark: number?): Frame
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = COL.inset
	bar.BorderSizePixel = 0
	bar.Size = UDim2.new(1, 0, 0, 10)
	bar.LayoutOrder = Ui.nextOrder()
	Ui.corner(bar, 5)
	stroke(bar, nil, 1, 0.92)
	local done = mark ~= nil and pct >= mark
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.Size = UDim2.new(math.clamp(pct, 0, 1), 0, 1, 0)
	if done then
		paint(fill, shade(C.good, 0.15), shade(C.good, -0.1), 0)
	else
		paint(fill, C.accent, C.gold, 0)
	end
	Ui.corner(fill, 5)
	fill.Parent = bar
	if mark then
		local m = Instance.new("Frame")
		m.BackgroundColor3 = WHITE
		m.BackgroundTransparency = 0.25
		m.BorderSizePixel = 0
		m.Size = UDim2.new(0, 2, 1, 6)
		m.Position = UDim2.new(mark, -1, 0, -3)
		m.ZIndex = 2
		Ui.corner(m, 1)
		m.Parent = bar
	end
	bar.Parent = parent
	return bar
end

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

-- Section header: glossed zh + small caps English.
local function h3(parent: Instance, segs: { any }?, en: string)
	local r = Ui.row(parent, 8)
	Ui.pad(r, 8, 4, 0, 4)
	if segs then
		g(r, segs, { hanSize = 15, wrap = false })
	end
	Ui.text(r, string.upper(en), 11, C.muted, true, false)
end

local function badge(parent: Instance, level: number, zh: string): Frame
	local b = Instance.new("Frame")
	b.BackgroundColor3 = Ui.LIC[level] or Ui.LIC[0]
	b.AutomaticSize = Enum.AutomaticSize.XY
	b.Size = UDim2.fromOffset(0, 0)
	b.LayoutOrder = Ui.nextOrder()
	Ui.corner(b, 7)
	Ui.pad(b, 3, 8)
	stroke(b, WHITE, 1, 0.6)
	GlossText.render(b, { S(zh) }, { ruby = false, hanSize = 13, wrap = false, ctx = ctx, color = Color3.fromHex("#10141c"), onWord = api.onWord })
	b.Parent = parent
	return b
end

-- Grouped list (iOS-style): rows separated by hairlines inside one card.
local function group(parent: Instance): Frame
	local f = Ui.box(parent, COL.card, 16)
	stroke(f)
	Ui.list(f, 0, false, Enum.HorizontalAlignment.Center)
	return f
end
local function groupRow(grp: Frame): Frame
	local n = 0
	for _, c in grp:GetChildren() do
		if c:IsA("Frame") and c.Name == "Row" then
			n += 1
		end
	end
	if n > 0 then
		local sep = Instance.new("Frame")
		sep.Name = "Sep"
		sep.BackgroundColor3 = WHITE
		sep.BackgroundTransparency = 0.93
		sep.BorderSizePixel = 0
		sep.Size = UDim2.new(1, -28, 0, 1)
		sep.LayoutOrder = Ui.nextOrder()
		sep.Parent = grp
	end
	local r = Ui.box(grp)
	r.Name = "Row"
	Ui.pad(r, 11, 14)
	return r
end

-- A compact stat tile row: { { value, label, color } }
local function statTiles(parent: Instance, items: { { any } })
	local r = Ui.box(parent)
	Ui.list(r, 8, true)
	for _, it in items do
		local t = Instance.new("Frame")
		t.BackgroundColor3 = COL.card
		t.Size = UDim2.new(1 / #items, -8 * (#items - 1) / #items, 0, 62)
		t.LayoutOrder = Ui.nextOrder()
		Ui.corner(t, 14)
		stroke(t)
		Ui.pad(t, 10, 12)
		Ui.list(t, 2)
		Ui.text(t, tostring(it[1]), 20, it[3] or C.text, true, false)
		Ui.text(t, it[2], 11, C.muted, false, false)
		t.Parent = r
	end
end

local function firstChar(segs: { any }?): string
	local w = (segs and segs[1] and segs[1].w) or "?"
	return string.match(w, utf8.charpattern) or "?"
end

local function brandColor(o: any): Color3
	local r = o.branchId and CityMap.restaurants[o.branchId]
	return (r and BRAND_COLOR[r.brand]) or C.accent
end

-- ---------- 飯到了 ----------
local function stepper(parent: Instance, phase: string)
	local idx = 1
	for i, s in STEPS do
		if s.phase == phase then
			idx = i
		end
	end
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, 50)
	row.LayoutOrder = Ui.nextOrder()
	Ui.pad(row, 0, 16, 0, 16)
	local track = Instance.new("Frame")
	track.BackgroundColor3 = C.line
	track.BorderSizePixel = 0
	track.Position = UDim2.fromOffset(0, 11)
	track.Size = UDim2.new(1, 0, 0, 3)
	track.Parent = row
	local done = Instance.new("Frame")
	done.BorderSizePixel = 0
	done.Position = UDim2.fromOffset(0, 11)
	done.Size = UDim2.new((idx - 1) / (#STEPS - 1), 0, 0, 3)
	paint(done, C.good, C.accent, 0)
	done.Parent = row
	for i, s in STEPS do
		local x = (i - 1) / (#STEPS - 1)
		local node = Instance.new("TextLabel")
		node.AnchorPoint = Vector2.new(0.5, 0)
		node.Position = UDim2.new(x, 0, 0, 0)
		node.Size = UDim2.fromOffset(25, 25)
		node.Font = Enum.Font.GothamBold
		node.TextSize = 13
		node.ZIndex = 2
		Ui.corner(node, 13)
		if i < idx then
			node.BackgroundColor3 = C.good
			node.Text = "✓"
			node.TextColor3 = WHITE
		elseif i == idx then
			node.BackgroundColor3 = C.accent
			node.Text = tostring(i)
			node.TextColor3 = WHITE
			stroke(node, WHITE, 2, 0.2)
		else
			node.BackgroundColor3 = COL.card2
			node.Text = tostring(i)
			node.TextColor3 = C.muted
			stroke(node, WHITE, 1, 0.85)
		end
		node.Parent = row
		local lab = GlossText.render(row, { S(s.zh) }, {
			ruby = false,
			hanSize = 12,
			wrap = false,
			ctx = ctx,
			count = false,
			color = if i == idx then C.text else C.muted,
			onWord = api.onWord,
		})
		lab.AnchorPoint = Vector2.new(0.5, 0)
		lab.Position = UDim2.new(x, 0, 0, 30)
	end
	row.Parent = parent
end

local function orderCard(parent: Instance, o: any, kind: string): Frame
	local bc = brandColor(o)
	local cardF = Ui.box(parent, COL.card, 18, 14)
	stroke(cardF, if kind == "current" then bc else WHITE, 1, if kind == "current" then 0.45 else 0.9)
	Ui.list(cardF, 10)
	-- a wash of the brand color across the top of the card
	cardF.BackgroundColor3 = WHITE
	local wash = Instance.new("UIGradient")
	wash.Rotation = 90
	wash.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COL.card:Lerp(bc, 0.2)),
		ColorSequenceKeypoint.new(0.35, COL.card),
		ColorSequenceKeypoint.new(1, COL.card),
	})
	wash.Parent = cardF

	-- header: brand chip · branch name · pay
	local head = Ui.row(cardF, 10)
	local chip = Instance.new("TextLabel")
	chip.Size = UDim2.fromOffset(40, 40)
	chip.Text = firstChar(o.restaurant)
	chip.Font = Enum.Font.GothamBold
	chip.TextSize = 20
	chip.TextColor3 = WHITE
	chip.LayoutOrder = Ui.nextOrder()
	paint(chip, shade(bc, 0.12), shade(bc, -0.25))
	liftText(chip)
	Ui.corner(chip, 12)
	stroke(chip, WHITE, 1, 0.75)
	chip.Parent = head
	local nameBox = Ui.box(head)
	nameBox.Size = UDim2.new(1, -164, 0, 0)
	g(nameBox, o.restaurant, { hanSize = 19 })
	local payBox = Ui.box(head)
	payBox.Size = UDim2.new(0, 104, 0, 0)
	Ui.list(payBox, 0, false, Enum.HorizontalAlignment.Right)
	local pay = Ui.text(payBox, Ui.money(o.pay), 21, C.gold, true, false)
	pay.TextXAlignment = Enum.TextXAlignment.Right
	if o.mult ~= 1 then
		Ui.text(payBox, string.format("%d × %s", o.base, tostring(o.mult)), 11, C.muted, false, false)
	end

	-- pills: number · distances · phase
	local meta = wrapRow(cardF, 6)
	pill(meta, o.number, COL.inset, C.accent)
	local early = ClientState.stage() < 3 -- docs/PROGRESSION.md: strip the first screens
	if o.toShop then
		pill(meta, (if early then "shop %d m" else "店 %d m"):format(o.toShop), COL.inset, C.text)
		pill(meta, (if early then "customer %d m" else "客 %d m"):format(o.toCustomer or 0), COL.inset, C.text)
	else
		pill(meta, o.km .. " km", COL.inset, C.text)
	end
	if kind == "current" and PHASE[o.phase] then
		pill(meta, PHASE[o.phase][1], Color3.fromHex("#183a2a"), C.good)
	end

	if kind == "current" then
		stepper(cardF, o.phase)
	end

	-- the order itself, on an inset "receipt"
	local items = Ui.box(cardF, COL.inset, 12, 12)
	stroke(items, WHITE, 1, 0.94)
	Ui.list(items, 6)
	for _, l in o.lines do
		g(items, l, { hanSize = 19, highlight = o.tapHint })
	end
	if o.opts then
		g(items, o.opts, { hanSize = 17 })
	end
	if o.tapHint then
		local h = Ui.text(cardF, "New word! Tap the glowing word to hear it and see what it means.", 13, C.gold, true)
		h.LayoutOrder = Ui.nextOrder()
	end

	local function field(k: string, segs: { any }, size: number?)
		local f = Ui.box(cardF)
		Ui.list(f, 3)
		local kr = Ui.row(f, 6)
		local dot = Instance.new("Frame")
		dot.Size = UDim2.fromOffset(6, 6)
		dot.BackgroundColor3 = if k == "地址" then C.bad elseif k == "餐廳" then bc else C.muted
		dot.LayoutOrder = Ui.nextOrder()
		Ui.corner(dot, 3)
		dot.Parent = kr
		g(kr, { S(k) }, { ruby = false, hanSize = 12, color = C.muted, wrap = false })
		g(f, segs, { hanSize = size or 18 })
	end
	if early then
		local f = Ui.box(cardF)
		Ui.list(f, 3)
		Ui.text(f, "Deliver to", 12, C.muted, true)
		g(f, o.address, { hanSize = 18 })
	else
		field("餐廳", o.branchAddress or {}, 15)
		field("地址", o.address)
		field("客人", o.customer)
	end
	if o.note then
		field("備註", o.note)
	end
	return cardF
end

local function drawOrders(body: Instance)
	local prof = ClientState.profile
	local o = prof.order
	if o then
		h3(body, { S("訂單") }, "Current order")
		local cardF = orderCard(body, o, "current")
		local hint = PHASE[o.phase] and PHASE[o.phase][2]
		if hint and hint ~= "" then
			local h = Ui.text(cardF, hint, 13, C.muted)
			h.LayoutOrder = Ui.nextOrder()
		end
		if o.phase == "toRestaurant" or o.phase == "toCustomer" then
			primary(cardF, "導航  Navigate", function()
				Phone.show("map")
			end)
		end
		return
	end
	if prof.deliveriesToday >= prof.ordersPerDay then
		local b = Ui.box(body, COL.card, 18, 18)
		stroke(b)
		paint(b, Color3.fromHex("#2a1f45"), Color3.fromHex("#16131f"))
		Ui.list(b, 10)
		Ui.text(b, "月", 34, C.gold, true, false)
		g(b, { S("今天"), S("辛苦了"), P("！") }, { hanSize = 26 })
		Ui.text(b, ("You've done %d deliveries today. Ride home and sleep (rent %s is paid at night)."):format(prof.ordersPerDay, Ui.money(prof.rent)), 14, C.muted)
		return
	end
	local top = Ui.box(body)
	top.Size = UDim2.new(1, 0, 0, 0)
	local left = Ui.row(top, 8)
	Ui.pad(left, 8, 4, 0, 4)
	if ClientState.stage() >= 3 then
		g(left, { S("新訂單") }, { hanSize = 16, wrap = false })
	end
	Ui.text(left, "NEW ORDERS", 11, C.muted, true, false)
	local refresh = Ui.button(top, "換一批 +5 min", "plain", function()
		ctx = GlossText.newView("phone:orders")
		api.act("refresh")
	end)
	refresh.Visible = ClientState.stage() >= 1 and (prof.totalDeliveries or 0) >= 3
	refresh.AnchorPoint = Vector2.new(1, 0)
	refresh.Position = UDim2.new(1, 0, 0, 2)
	refresh.Size = UDim2.fromOffset(0, 32)
	refresh.TextSize = 13
	refresh.TextColor3 = C.accent
	refresh.BackgroundColor3 = COL.card
	Ui.corner(refresh, 16)
	stroke(refresh, C.accent, 1, 0.6)
	if #prof.offers == 0 then
		local e = card(body, COL.card, 18)
		Ui.text(e, "No orders right now.", 14, C.muted)
	end
	for _, off in prof.offers do
		local cardF = orderCard(body, off, "offer")
		primary(cardF, "接單  Accept", function()
			api.act("accept", off.id)
		end)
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
	-- next step, big, on top (same look as the handlebar NavBar)
	local banner = Ui.box(body, COL.blue, 16, 14)
	paint(banner, COL.blue, COL.blueDark)
	stroke(banner, WHITE, 1, 0.8)
	local holder = Ui.box(body)
	holder.AutomaticSize = Enum.AutomaticSize.None
	holder.Size = UDim2.new(1, 0, 0, 300)
	local m = MapView.new(holder, { ctx = ctx, view = 320, onWord = api.onWord })
	local function fit()
		holder.Size = UDim2.new(1, 0, 0, math.floor(holder.AbsoluteSize.X * 0.95))
	end
	holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	task.defer(fit)
	local stepsBox = group(body)

	local function drawSteps()
		Ui.clear(banner)
		Ui.clear(stepsBox)
		local brow = Ui.row(banner, 12)
		local icon = Ui.text(brow, "◉", 32, WHITE, true, false)
		icon.Size = UDim2.fromOffset(40, 40)
		icon.AutomaticSize = Enum.AutomaticSize.None
		icon.TextXAlignment = Enum.TextXAlignment.Center
		local right = Ui.box(brow)
		right.Size = UDim2.new(1, -52, 0, 0)
		Ui.list(right, 3)
		if not st.active or not st.steps then
			g(right, { S("你在這裡") }, { hanSize = 19, color = WHITE })
			Ui.text(right, "No route — accept an order in 飯到了 to get directions.", 13, Color3.fromHex("#dbe8ff"))
			stepsBox.Visible = false
			return
		end
		stepsBox.Visible = true
		local steps = st.steps :: { any }
		local cur = steps[st.stepIndex]
		icon.Text = if st.indoors then "⌂" else (TURN_ICON[(steps[st.stepIndex + 1] or cur).turn] or "↑")
		local dest = if st.targetKind == "restaurant" then "To the restaurant" else "To the customer"
		if st.indoors then
			Ui.text(right, "Go outside to start the route.", 12, Color3.fromHex("#dbe8ff"))
		end
		local en = ClientState.stage() < 5
		g(right, if cur.turn == "arrive" then (if en then Navigation.stepEn(cur) else Navigation.stepSegs(cur)) elseif en then Navigation.bannerEn(steps, st.stepIndex, NavClient.shownDistance()) else Navigation.bannerSegs(steps, st.stepIndex, NavClient.shownDistance()), { hanSize = 21, color = WHITE })
		Ui.text(right, ("%s · %d m left"):format(dest, math.floor(st.left + 0.5)), 12, Color3.fromHex("#dbe8ff"))
		for i, s in steps do
			if i >= st.stepIndex then
				local r = groupRow(stepsBox)
				local isCur = i == st.stepIndex
				local rr = Ui.row(r, 10)
				local ic = Ui.text(rr, TURN_ICON[s.turn] or "↑", 16, if isCur then WHITE else C.muted, true, false)
				ic.AutomaticSize = Enum.AutomaticSize.None
				ic.Size = UDim2.fromOffset(28, 28)
				ic.TextXAlignment = Enum.TextXAlignment.Center
				ic.BackgroundTransparency = 0
				ic.BackgroundColor3 = if isCur then COL.blue else COL.card2
				Ui.corner(ic, 14)
				local tb = Ui.box(rr)
				tb.Size = UDim2.new(1, -40, 0, 0)
				g(tb, if ClientState.stage() < 5 then Navigation.stepEn(s) else Navigation.stepSegs(s), { hanSize = if isCur then 17 else 15, color = if isCur then C.text else C.muted })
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
	local cardF = Ui.box(body, COL.card, 20, 18)
	paint(cardF, Color3.fromHex("#4a3416"), Color3.fromHex("#1c1710"), 120)
	stroke(cardF, C.gold, 1, 0.65)
	Ui.list(cardF, 6)
	Ui.text(cardF, "BALANCE", 11, Color3.fromHex("#d8c38f"), true)
	Ui.text(cardF, Ui.money(prof.money), 34, C.gold, true)
	g(cardF, { Seg.MONEY(prof.money) }, { hanSize = 16 })
	statTiles(body, {
		{ Ui.money(prof.earnedToday or 0), "今天收入 · earned today", C.good },
		{ string.format("★ %.2f", prof.rating or 5), "評分 · rating", C.gold },
	})
	h3(body, nil, "Transactions")
	if #(prof.tx or {}) == 0 then
		local e = card(body)
		Ui.text(e, "Nothing yet.", 13, C.muted)
		return
	end
	local grp = group(body)
	for _, t in prof.tx or {} do
		local row = groupRow(grp)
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
local TILE = {
	new = COL.card2,
	once = Color3.fromHex("#33405e"),
	twice = Color3.fromHex("#235c43"),
	passed = Color3.fromHex("#6b5a1e"),
}
local function drawChars(body: Instance)
	local prof = ClientState.profile
	local learn = prof.learn or {}
	local strength = learn.strength or {}
	local unlocked = Progression.unlocked(learn.waves or 1)
	local known, hidden = 0, 0
	for _, st in learn.stages or {} do
		known += st.known
		hidden += st.hidden
	end
	statTiles(body, { { known, "known", C.text }, { hidden, "mastered", C.good } })
	Ui.text(body, "Characters grow stronger when you read them right in real jobs. Mastered ones lose their reading (tap a word to see it again, free).", 12, C.muted)
	local legend = wrapRow(body, 6)
	for _, it in { { TILE.new, "new" }, { TILE.once, "learning" }, { TILE.twice, "known" }, { TILE.passed, "mastered" } } do
		pill(legend, it[2], it[1], C.text, 11)
	end
	for _, st in learn.stages or {} do
		if not st.unlocked then
			continue
		end
		local sec = card(body, COL.card, 14, 8)
		local hr = Ui.row(sec, 8)
		pill(hr, "Stage " .. st.id, Color3.fromHex("#3a1d12"), C.accent, 12)
		Ui.text(hr, st.en, 14, C.text, true, false)
		if st.passed then
			pill(hr, "exam passed", Color3.fromHex("#183a2a"), C.good, 11)
		elseif st.examReady then
			pill(hr, "Exam ready", Color3.fromHex("#183a2a"), C.good, 11)
		end
		Ui.text(sec, st.skill, 12, C.muted)
		progress(sec, if st.total > 0 then st.hidden / st.total else 0, 0.75)
		local grid = Ui.box(sec)
		local gl = Instance.new("UIGridLayout")
		gl.CellSize = UDim2.fromOffset(40, 48)
		gl.CellPadding = UDim2.fromOffset(5, 5)
		gl.SortOrder = Enum.SortOrder.LayoutOrder
		gl.Parent = grid
		for i, c in Progression.stageChars(st.id) do
			if not unlocked[c] then
				continue
			end
			local n = strength[c] or 0
			local layer = ClientState.layer(c, c)
			local col = if layer == "hidden" then TILE.passed elseif n >= 2 then TILE.twice elseif n > 0 then TILE.once else TILE.new
			local tile = Instance.new("TextButton")
			tile.Text = ""
			tile.AutoButtonColor = true
			tile.BackgroundColor3 = col
			tile.LayoutOrder = i
			Ui.corner(tile, 9)
			stroke(tile, WHITE, 1, if n > 0 then 0.82 else 0.92)
			local l = Ui.text(tile, c, 22, C.text, false, false)
			l.Font = Enum.Font.GothamMedium
			l.AnchorPoint = Vector2.new(0.5, 0.5)
			l.Position = UDim2.fromScale(0.5, 0.45)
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
	-- the license itself, like an ID card
	local cardF = Ui.box(body, COL.card, 20, 18)
	paint(cardF, Color3.fromHex("#2b4c8c"), Color3.fromHex("#14213f"), 125)
	stroke(cardF, WHITE, 1, 0.75)
	Ui.list(cardF, 8)
	g(cardF, { S("飯到了"), P(" "), S("外送員"), P(" "), S("執照") }, { ruby = false, hanSize = 16 })
	Ui.text(cardF, "FAN DAO LE RIDER LICENSE", 11, Color3.fromHex("#b9c9ea"), true)
	local r = Ui.row(cardF, 10)
	badge(r, lic.level, lic.zh)
	Ui.text(r, ("%s · Level %d"):format(lic.en, lic.level), 15, C.text, true, false)
	local mult = Ui.text(cardF, ("×%.1f pay"):format(lic.mult), 30, C.gold, true, false)
	mult.LayoutOrder = Ui.nextOrder()
	local nextLic = Config.Licenses[lic.level + 2]
	Ui.text(cardF, lic.perk .. (if nextLic then (" · Next: %s ×%s"):format(nextLic.en, tostring(nextLic.mult)) else ""), 12, Color3.fromHex("#c7d3ea"))
	h3(body, nil, "Levels")
	local grp = group(body)
	for _, l in Config.Licenses do
		local row = groupRow(grp)
		if l.level == lic.level then
			row.BackgroundTransparency = 0
			row.BackgroundColor3 = COL.card2
			Ui.corner(row, 12)
		end
		Ui.list(row, 10, true)
		badge(row, l.level, l.zh)
		Ui.text(row, "×" .. tostring(l.mult), 14, C.gold, true, false)
		local p = Ui.text(row, l.perk, 12, if l.level <= lic.level then C.text else C.muted, false, false)
		p.TextWrapped = true
	end
	h3(body, nil, "Licence exam")
	local b = card(body, COL.card, 14, 8)
	local ready
	for _, st in (prof.learn and prof.learn.stages) or {} do
		if st.examReady and not st.passed then
			ready = st
			break
		end
	end
	if ready then
		Ui.text(b, ("Stage %d (%s) is ready: take the free exam at the learning center on 龍泉街. Passing upgrades your licence; failing costs nothing."):format(ready.id, ready.en), 13, C.good)
	else
		Ui.text(b, "An exam opens for a stage once you have mastered three quarters of its characters in real jobs. It is free and optional.", 13, C.muted)
	end
end

-- ---------- 購物 ----------
local function drawShop(body: Instance)
	local prof = ClientState.profile
	local bal = Ui.box(body)
	Ui.list(bal, 8, true)
	pill(bal, "Balance  " .. Ui.money(prof.money), Color3.fromHex("#2d2414"), C.gold, 13)
	local function section(segs: { any }, en: string, kind: string, list: { any })
		h3(body, segs, en)
		local grp = group(body)
		local iconColor = if kind == "vehicle" then Color3.fromHex("#3a6fd8") else Color3.fromHex("#8e44ad")
		for _, it in list do
			local owned = if kind == "vehicle" then (table.find(prof.ownedVehicles or {}, it.id) ~= nil or it.owned == true) else table.find(prof.furniture or {}, it.id) ~= nil
			local inUse = kind == "vehicle" and prof.vehicle == it.id
			local row = groupRow(grp)
			local nameSegs = Seg.asSegs(it.name)
			local icon = Instance.new("TextLabel")
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.new(0, 0, 0.5, 0)
			icon.Size = UDim2.fromOffset(40, 40)
			icon.Text = firstChar(nameSegs)
			icon.Font = Enum.Font.GothamBold
			icon.TextSize = 19
			icon.TextColor3 = WHITE
			paint(icon, shade(iconColor, 0.12), shade(iconColor, -0.3))
			liftText(icon)
			Ui.corner(icon, 11)
			icon.Parent = row
			local left = Ui.box(row)
			left.Position = UDim2.fromOffset(50, 0)
			left.Size = UDim2.new(1, -180, 0, 0)
			Ui.list(left, 2)
			g(left, nameSegs, { hanSize = 17 })
			Ui.text(left, (it.nameEn or it.id) .. (if kind == "vehicle" then (" · %s× speed"):format(tostring(it.speed or 1)) else ""), 12, C.muted)
			local right = Ui.box(row)
			right.AnchorPoint = Vector2.new(1, 0.5)
			right.Position = UDim2.new(1, 0, 0.5, 0)
			right.Size = UDim2.new(0, 124, 0, 0)
			Ui.list(right, 0, false, Enum.HorizontalAlignment.Right)
			if inUse then
				pill(right, "使用中 In use", Color3.fromHex("#183a2a"), C.good, 12)
			elseif owned and kind == "vehicle" then
				local b = Ui.button(right, "使用 Use", "plain", function()
					api.act("useVehicle", it.id)
				end)
				b.Size = UDim2.fromOffset(0, 34)
				Ui.corner(b, 17)
			elseif owned then
				pill(right, "已擁有 Owned", COL.inset, C.muted, 12)
			else
				local can = prof.money >= (it.price or 0)
				local b = Ui.button(right, "買 " .. Ui.money(it.price or 0), if can then "primary" else "plain", function()
					if prof.money >= (it.price or 0) then
						api.act("buy", kind, it.id)
					end
				end)
				b.Size = UDim2.fromOffset(0, 34)
				b.TextSize = 13
				Ui.corner(b, 17)
				b.TextTransparency = if can then 0 else 0.45
			end
		end
	end
	section({ S("交通工具") }, "Vehicles — faster rides", "vehicle", shop.vehicles)
	section({ S("家具") }, "Furniture for your apartment", "furniture", shop.furniture)
end

-- ---------- 設定 ----------
local function segmented(parent: Instance, items: { { string } }, selected: string, onPick: (string) -> (), namePrefix: string)
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = COL.inset
	bar.Size = UDim2.new(1, 0, 0, 38)
	bar.LayoutOrder = Ui.nextOrder()
	Ui.corner(bar, 12)
	stroke(bar, WHITE, 1, 0.92)
	Ui.pad(bar, 3)
	Ui.list(bar, 3, true)
	for _, it in items do
		local on = it[1] == selected
		local b = Ui.button(bar, it[2], if on then "primary" else "plain", function()
			onPick(it[1])
		end)
		b.Name = namePrefix .. it[1]
		unpad(b)
		b.AutomaticSize = Enum.AutomaticSize.None
		b.Size = UDim2.new(1 / #items, -2, 1, 0)
		b.TextSize = 14
		Ui.corner(b, 9)
		if not on then
			b.BackgroundTransparency = 1
			b.TextColor3 = C.muted
		end
	end
	bar.Parent = parent
end

local function drawSettings(body: Instance)
	local prefs = ClientState.prefs()
	h3(body, nil, "Reading aids")
	local b = card(body)
	Ui.text(b, "Reading system (one at a time)", 14, C.text, true)
	segmented(b, { { "pinyin", "Pinyin" }, { "zhuyin", "注音 Zhuyin" } }, ClientState.mode, function(id)
		ClientState.setPrefs({ script = id })
	end, "Mode_")
	local function toggle(title: string, sub: string, key: string, name: string)
		local t = card(body)
		Ui.text(t, title, 14, C.text, true)
		Ui.text(t, sub, 12, C.muted)
		local on = prefs[key] == true
		local tb = Ui.button(t, if on then "On" else "Off", if on then "primary" else "plain", function()
			ClientState.setPrefs({ [key] = not on })
		end)
		tb.Name = name
		tb.Size = UDim2.fromOffset(0, 34)
		Ui.corner(tb, 17)
	end
	toggle("Readings above words", "Shows the reading over every character; mastered words fade. Turning it on skips the clean-read bonus (+10%).", "ruby", "Ruby")
	toggle("Tone colours", "Only on the word you tap, never the whole screen. 1 red · 2 green · 3 blue · 4 purple.", "tones", "Tones")
	toggle("Audio first", "For speakers who can't read yet: the word card hides the reading until you ask.", "heritage", "Heritage")
	h3(body, { S("研究"), S("資料") }, "Research data")
	local r = card(body, COL.card, 14, 6)
	Ui.text(r, "Research logging is off in this build. It needs a consent screen and IRB sign-off before real players.", 12, C.muted)
	Ui.text(r, "Fan Dao Le, the restaurants and the learning center are fictional. Street names are real Taipei streets.", 11, C.muted)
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
	statusClock.Visible = ClientState.stage() >= 1 -- no clock during the first jobs
	statusMoney.Text = Ui.money(prof.money or 0)
end

local function drawHome()
	local prof = ClientState.profile
	local lic = prof.licenseInfo or Config.Licenses[1]
	local body = Ui.scroll(screen, 14)
	Ui.pad(body, 10, 16, 20, 16)

	-- lock-screen style clock
	local clockBox = Ui.box(body)
	Ui.list(clockBox, 0, false, Enum.HorizontalAlignment.Center)
	clockBox.Visible = ClientState.stage() >= 1 -- no clock (no timer) during the first jobs
	local big = Ui.text(clockBox, Ui.clock(prof.clock or Config.DayStart), 52, WHITE, true, false)
	big.TextTransparency = 0.05
	local dayRow = Ui.box(clockBox)
	dayRow.AutomaticSize = Enum.AutomaticSize.XY
	dayRow.Size = UDim2.fromOffset(0, 0)
	g(dayRow, { S("第"), P(tostring(prof.day or 1)), S("天") }, { ruby = false, hanSize = 17, wrap = false, color = Color3.fromHex("#f3e3d3") })

	-- glass widget: today
	local w = Ui.box(body, WHITE, 18, 14)
	w.BackgroundTransparency = 0.9
	stroke(w, WHITE, 1, 0.8)
	Ui.list(w, 8)
	local r2 = Ui.row(w, 10)
	Ui.text(r2, string.format("★ %.1f", prof.rating or 5), 15, C.gold, true, false)
	Ui.text(r2, ("%d/%d today"):format(prof.deliveriesToday or 0, prof.ordersPerDay or 8), 14, C.text, false, false)
	if ClientState.stage() >= 3 then
		badge(r2, lic.level, lic.zh)
	end
	local o = prof.order
	local obj = if o then (PHASE[o.phase] and PHASE[o.phase][1] or "Order in progress")
		elseif (prof.deliveriesToday or 0) >= (prof.ordersPerDay or 8) then "Day done — go home and sleep"
		else "Take an order in the Orders app"
	local objRow = Ui.row(w, 8)
	local dot = Instance.new("Frame")
	dot.Size = UDim2.fromOffset(8, 8)
	dot.BackgroundColor3 = C.accent
	dot.LayoutOrder = Ui.nextOrder()
	Ui.corner(dot, 4)
	dot.Parent = objRow
	Ui.text(objRow, obj, 13, Color3.fromHex("#ffd2bd"), true, false)

	-- app grid
	local grid = Ui.box(body)
	local gl = Instance.new("UIGridLayout")
	gl.CellSize = UDim2.new(0.25, -9, 0, 98)
	gl.CellPadding = UDim2.fromOffset(12, 12)
	gl.SortOrder = Enum.SortOrder.LayoutOrder
	gl.Parent = grid
	for i, a in APPS do
		if not appOpen(a) then
			continue
		end
		local b = Instance.new("TextButton")
		b.Name = "App_" .. a.id
		b.Text = ""
		b.BackgroundTransparency = 1
		b.LayoutOrder = i
		Ui.list(b, 4, false, Enum.HorizontalAlignment.Center)
		local icon = Instance.new("Frame")
		icon.Size = UDim2.fromOffset(58, 58)
		icon.LayoutOrder = 1
		paint(icon, shade(a.color, 0.18), shade(a.color, -0.22))
		Ui.corner(icon, 16)
		stroke(icon, WHITE, 1, 0.78)
		local gl2 = Ui.text(icon, if appZh(a) then a.glyph else a.icon, 28, WHITE, true, false)
		gl2.AnchorPoint = Vector2.new(0.5, 0.5)
		gl2.Position = UDim2.fromScale(0.5, 0.5)
		if a.id == "orders" and (o or ((prof.deliveriesToday or 0) < (prof.ordersPerDay or 8) and #(prof.offers or {}) > 0)) then
			local bd = Ui.text(icon, if o then "1" else tostring(#prof.offers), 12, WHITE, true, false)
			bd.BackgroundTransparency = 0
			bd.BackgroundColor3 = C.bad
			bd.Size = UDim2.fromOffset(22, 22)
			bd.AutomaticSize = Enum.AutomaticSize.None
			bd.TextXAlignment = Enum.TextXAlignment.Center
			bd.Position = UDim2.new(1, -13, 0, -8)
			bd.ZIndex = 3
			Ui.corner(bd, 11)
			stroke(bd, Color3.fromHex("#1b1030"), 2, 0)
		end
		icon.Parent = b
		if appZh(a) then
			local lab = GlossText.render(b, { S(a.zh) }, { ruby = false, hanSize = 13, wrap = false, ctx = ctx, count = true, color = WHITE })
			lab.LayoutOrder = 2
			local en = Ui.text(b, a.en, 10, Color3.fromHex("#e7dcef"), false, false)
			en.TextTransparency = 0.25
			en.LayoutOrder = 3
		else
			local en = Ui.text(b, a.en, 13, WHITE, true, false)
			en.LayoutOrder = 2
		end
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
	wallpaper.Visible = current == "home"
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
	head.Size = UDim2.new(1, 0, 0, 54)
	head.BorderSizePixel = 0
	paint(head, shade(app.color, 0.05), shade(app.color, -0.28))
	head.Parent = screen
	local hair = Instance.new("Frame")
	hair.AnchorPoint = Vector2.new(0, 1)
	hair.Position = UDim2.fromScale(0, 1)
	hair.Size = UDim2.new(1, 0, 0, 1)
	hair.BackgroundColor3 = Color3.new(0, 0, 0)
	hair.BackgroundTransparency = 0.6
	hair.BorderSizePixel = 0
	hair.Parent = head
	local back = Ui.button(head, "‹", "plain", function()
		Phone.show("home")
	end)
	back.Name = "Back"
	unpad(back)
	back.AutomaticSize = Enum.AutomaticSize.None
	back.Size = UDim2.fromOffset(36, 36)
	back.Position = UDim2.fromOffset(10, 9)
	back.BackgroundColor3 = WHITE
	back.BackgroundTransparency = 0.82
	back.TextColor3 = WHITE
	back.TextSize = 26
	Ui.corner(back, 18)
	local tl = Ui.row(head, 8)
	tl.Position = UDim2.fromOffset(56, 0)
	tl.Size = UDim2.new(1, -64, 1, 0)
	tl.AutomaticSize = Enum.AutomaticSize.None
	if appZh(app) then
		GlossText.render(tl, { S(app.zh) }, { ruby = false, hanSize = 20, wrap = false, ctx = ctx, color = WHITE, onWord = api.onWord })
		local en = Ui.text(tl, app.en, 13, WHITE, true, false)
		en.TextTransparency = 0.25
	else
		Ui.text(tl, app.en, 18, WHITE, true, false)
	end
	local body = Ui.scroll(screen, 12)
	body.Name = "AppBody"
	body.Position = UDim2.fromOffset(0, 54)
	body.Size = UDim2.new(1, 0, 1, -54)
	Ui.pad(body, 14, 14, 24, 14)
	DRAW[current](body)
	task.defer(function()
		if body.Parent then
			body.CanvasPosition = Vector2.new(0, scrollY)
		end
	end)
end

local function slideScreen(fromX: number)
	screen.Position = UDim2.fromOffset(fromX, SCREEN_TOP)
	TweenService:Create(screen, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.fromOffset(0, SCREEN_TOP),
	}):Play()
end

function Phone.show(id: string)
	local changed = id ~= current
	if changed then
		ctx = GlossText.newView("phone:" .. id)
		scrollY = 0
	end
	current = id
	draw()
	if changed and isOpen then
		slideScreen(if id == "home" then -36 else 36)
	end
end

local slideTween: Tween? = nil
local function slideFrame(to: UDim2, after: (() -> ())?)
	if slideTween then
		slideTween:Cancel()
	end
	local t = TweenService:Create(frame, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = to })
	slideTween = t
	if after then
		t.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed then
				after()
			end
		end)
	end
	t:Play()
end

function Phone.open(id: string?)
	if not isOpen then
		isOpen = true
		frame.Visible = true
		frame.Position = HIDDEN
		slideFrame(SHOWN)
		ctx = GlossText.newView("phone")
	end
	Phone.show(id or current)
end

function Phone.close()
	if not isOpen then
		return
	end
	isOpen = false
	slideFrame(HIDDEN, function()
		if not isOpen then
			frame.Visible = false
			Ui.clear(screen)
		end
	end)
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

-- status-bar glyphs drawn with frames (no image assets)
local function signalBars(parent: Instance)
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromOffset(17, 12)
	f.LayoutOrder = Ui.nextOrder()
	for i = 1, 4 do
		local b = Instance.new("Frame")
		b.AnchorPoint = Vector2.new(0, 1)
		b.Position = UDim2.new(0, (i - 1) * 4.5, 1, 0)
		b.Size = UDim2.new(0, 3, i / 4, 0)
		b.BackgroundColor3 = WHITE
		b.BorderSizePixel = 0
		Ui.corner(b, 1)
		b.Parent = f
	end
	f.Parent = parent
end

local function battery(parent: Instance)
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromOffset(26, 12)
	f.LayoutOrder = Ui.nextOrder()
	local body = Instance.new("Frame")
	body.BackgroundTransparency = 1
	body.Size = UDim2.fromOffset(23, 12)
	Ui.corner(body, 3)
	stroke(body, WHITE, 1, 0.45)
	body.Parent = f
	local fill = Instance.new("Frame")
	fill.Position = UDim2.fromOffset(2, 2)
	fill.Size = UDim2.new(0.72, -2, 1, -4)
	fill.BackgroundColor3 = WHITE
	fill.BorderSizePixel = 0
	Ui.corner(fill, 2)
	fill.Parent = body
	local nub = Instance.new("Frame")
	nub.Position = UDim2.fromOffset(24, 4)
	nub.Size = UDim2.fromOffset(2, 4)
	nub.BackgroundColor3 = WHITE
	nub.BackgroundTransparency = 0.45
	nub.BorderSizePixel = 0
	nub.Parent = f
	f.Parent = parent
end

local function buildWallpaper(parent: Instance): Frame
	local wp = Instance.new("Frame")
	wp.Name = "Wallpaper"
	wp.Size = UDim2.fromScale(1, 1)
	wp.BorderSizePixel = 0
	wp.BackgroundColor3 = WHITE
	wp.ZIndex = 0
	local gr = Instance.new("UIGradient")
	gr.Rotation = 90
	gr.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromHex("#140f2e")),
		ColorSequenceKeypoint.new(0.45, Color3.fromHex("#2e1840")),
		ColorSequenceKeypoint.new(0.8, Color3.fromHex("#5e2a34")),
		ColorSequenceKeypoint.new(1, Color3.fromHex("#8a4326")),
	})
	gr.Parent = wp
	-- soft city-light bokeh
	local rng = Random.new(101)
	local warm = { "#ffb347", "#ff6a2b", "#ffd27f", "#ff8fa3", "#7fd1ff" }
	for _ = 1, 14 do
		local d = rng:NextInteger(18, 70)
		local b = Instance.new("Frame")
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.Position = UDim2.fromScale(rng:NextNumber(0, 1), rng:NextNumber(0.35, 1))
		b.Size = UDim2.fromOffset(d, d)
		b.BackgroundColor3 = Color3.fromHex(warm[rng:NextInteger(1, #warm)])
		b.BackgroundTransparency = rng:NextNumber(0.8, 0.92)
		b.BorderSizePixel = 0
		b.ZIndex = 0
		Ui.corner(b, d)
		b.Parent = wp
	end
	wp.Parent = parent
	return wp
end

function Phone.mount(parent: ScreenGui, a: Api)
	api = a
	gui = parent
	-- bezel
	frame = Instance.new("Frame")
	frame.Name = "Phone"
	frame.AnchorPoint = Vector2.new(1, 0.5)
	frame.Position = SHOWN
	frame.Size = UDim2.new(0.96, 0, 0.94, 0)
	frame.Visible = false
	frame.ZIndex = 10
	paint(frame, Color3.fromHex("#3a404c"), Color3.fromHex("#0b0d12"), 120)
	Ui.corner(frame, 36)
	stroke(frame, Color3.fromHex("#8a93a3"), 1.5, 0.45)
	local lim = Instance.new("UISizeConstraint")
	lim.MaxSize = Vector2.new(430, 820)
	lim.Parent = frame
	Ui.pad(frame, 7)
	-- side buttons (outside the padded area)
	for _, sb in { { -9, 110, 34 }, { -9, 156, 54 }, { -1, 140, 80 } } do
		local btn = Instance.new("Frame")
		btn.BorderSizePixel = 0
		btn.BackgroundColor3 = Color3.fromHex("#2a2f39")
		btn.Size = UDim2.fromOffset(3, sb[3])
		btn.Position = if sb[1] == -1 then UDim2.new(1, 6, 0, sb[2]) else UDim2.fromOffset(sb[1], sb[2])
		Ui.corner(btn, 2)
		btn.Parent = frame
	end

	local inner = Instance.new("Frame")
	inner.Name = "Inner"
	inner.Size = UDim2.fromScale(1, 1)
	inner.BackgroundColor3 = C.bg
	inner.ClipsDescendants = true
	Ui.corner(inner, 29)
	inner.Parent = frame

	wallpaper = buildWallpaper(inner)

	-- status bar: clock · island · money, signal, battery, close
	local status = Instance.new("Frame")
	status.Name = "Status"
	status.Size = UDim2.new(1, 0, 0, SCREEN_TOP)
	status.BackgroundTransparency = 1
	status.ZIndex = 5
	status.Parent = inner
	statusClock = Ui.text(status, "17:00", 14, WHITE, true, false)
	statusClock.Position = UDim2.fromOffset(24, 12)
	local island = Instance.new("Frame")
	island.Name = "Island"
	island.AnchorPoint = Vector2.new(0.5, 0)
	island.Position = UDim2.new(0.5, 0, 0, 8)
	island.Size = UDim2.fromOffset(92, 24)
	island.BackgroundColor3 = Color3.fromHex("#000000")
	island.BorderSizePixel = 0
	Ui.corner(island, 12)
	island.Parent = status
	local cam = Instance.new("Frame")
	cam.AnchorPoint = Vector2.new(1, 0.5)
	cam.Position = UDim2.new(1, -9, 0.5, 0)
	cam.Size = UDim2.fromOffset(8, 8)
	cam.BackgroundColor3 = Color3.fromHex("#1b2233")
	Ui.corner(cam, 4)
	cam.Parent = island
	local rightCluster = Instance.new("Frame")
	rightCluster.BackgroundTransparency = 1
	rightCluster.AnchorPoint = Vector2.new(1, 0)
	rightCluster.Position = UDim2.new(1, -8, 0, 7)
	rightCluster.AutomaticSize = Enum.AutomaticSize.X
	rightCluster.Size = UDim2.fromOffset(0, 28)
	Ui.list(rightCluster, 6, true)
	rightCluster.Parent = status
	statusMoney = Ui.text(rightCluster, "NT$0", 13, C.gold, true, false)
	signalBars(rightCluster)
	battery(rightCluster)
	local close = Ui.button(rightCluster, "×", "plain", function()
		Phone.close()
	end)
	close.Name = "Close"
	unpad(close)
	close.AutomaticSize = Enum.AutomaticSize.None
	close.Size = UDim2.fromOffset(26, 26)
	close.BackgroundColor3 = WHITE
	close.BackgroundTransparency = 0.85
	close.TextColor3 = WHITE
	close.TextSize = 18
	Ui.corner(close, 13)

	screen = Instance.new("Frame")
	screen.Name = "Screen"
	screen.BackgroundTransparency = 1
	screen.Position = UDim2.fromOffset(0, SCREEN_TOP)
	screen.Size = UDim2.new(1, 0, 1, -(SCREEN_TOP + SCREEN_BOTTOM))
	screen.Parent = inner

	local homeBar = Instance.new("TextButton")
	homeBar.Name = "HomeBar"
	homeBar.Text = ""
	homeBar.AnchorPoint = Vector2.new(0.5, 1)
	homeBar.Position = UDim2.new(0.5, 0, 1, -8)
	homeBar.Size = UDim2.fromOffset(130, 5)
	homeBar.BackgroundColor3 = WHITE
	homeBar.BackgroundTransparency = 0.3
	homeBar.ZIndex = 5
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
