--!strict
-- Full-screen moments of the game loop: the order kiosk (cart), intercom + the customer's verdict,
-- payout, learning center + tests, sleep confirm + day card, toasts and the HUD.
-- The server decides every outcome; these only show it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Seg = require(Shared.Seg)
local ClientState = require(script.Parent.ClientState)
local GlossText = require(script.Parent.GlossText)
local Ui = require(script.Parent.Ui)

local S, P = Seg.S, Seg.P
local C = Ui.C

local Screens = {}

export type Api = {
	act: (string, ...any) -> any,
	onWord: (seg: any) -> (),
	closePhone: () -> (),
	hideGloss: () -> (),
}

local api: Api
local gui: ScreenGui
local layer: Frame -- modal overlay
local toasts: Frame
local hud: Frame
local modalOpen = false
local currentClose: (() -> ())? = nil

-- ---------- movement hold while a screen is up ----------
local held = 0
local savedSpeed = 16
local function hold(on: boolean)
	local char = Players.LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if on then
		held += 1
		if held == 1 and hum then
			savedSpeed = if hum.WalkSpeed > 0 then hum.WalkSpeed else 16
			hum.WalkSpeed = 0
		end
	else
		held = math.max(0, held - 1)
		if held == 0 and hum then
			hum.WalkSpeed = savedSpeed
		end
	end
end

-- ---------- modal ----------
-- Panel centred over a dimmed backdrop. It sizes to its content (up to 92% of the screen, then the
-- body scrolls) and has a sticky footer for the main actions: anything parented to `footer` stays
-- visible without scrolling. Returns panel, body, close, footer.
local function openModal(name: string, maxW: number?): (Frame, ScrollingFrame, () -> (), Frame)
	api.closePhone()
	api.hideGloss()
	if currentClose then
		currentClose()
	end
	local fresh = not layer.Visible
	layer.Visible = true
	if fresh then
		layer.BackgroundTransparency = 1
		Ui.tween(layer, { BackgroundTransparency = 0.4 }, 0.2)
	end
	modalOpen = true
	hold(true)
	local panel = Instance.new("Frame")
	panel.Name = name
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.new(0.96, 0, 0, 240)
	panel.BackgroundColor3 = C.panel
	panel.ZIndex = 2
	panel:SetAttribute("ModalPanel", true)
	Ui.corner(panel, 20)
	Ui.edge(panel, 0.86)
	Ui.sheen(panel, 0.1)
	local lim = Instance.new("UISizeConstraint")
	lim.MaxSize = Vector2.new(maxW or 640, 4000)
	lim.Parent = panel
	panel.Parent = layer
	local shadow = Ui.shadow(panel, 10, 0.4, 22)

	local body = Ui.scroll(panel, 12)
	Ui.pad(body, 20, 20, 20, 20)

	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.BackgroundTransparency = 1
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.fromScale(0, 1)
	footer.Size = UDim2.new(1, 0, 0, 0)
	footer.AutomaticSize = Enum.AutomaticSize.Y
	footer.Visible = false
	Ui.pad(footer, 12, 20, 16, 20)
	Ui.list(footer, 10, true, Enum.HorizontalAlignment.Right)
	footer.Parent = panel
	local divider = Instance.new("Frame")
	divider.BackgroundColor3 = C.edge
	divider.BackgroundTransparency = 0.9
	divider.BorderSizePixel = 0
	divider.Visible = false
	divider.Parent = panel

	local conns: { RBXScriptConnection } = {}
	local function fit()
		local fh = if footer.Visible then footer.AbsoluteSize.Y else 0
		local sc = panel:FindFirstChildOfClass("UIScale")
		local k = if sc and sc.Scale > 0 then sc.Scale else 1
		local bl = body:FindFirstChildOfClass("UIListLayout")
		local content = (if bl then bl.AbsoluteContentSize.Y / k else 200) + 40 -- + body padding
		local maxH = math.max(220, layer.AbsoluteSize.Y * 0.92)
		panel.Size = UDim2.new(0.96, 0, 0, math.min(content + fh / k, maxH))
		body.Size = UDim2.new(1, 0, 1, -fh / k)
		divider.Visible = footer.Visible
		divider.Position = UDim2.new(0, 16, 1, -fh / k)
		divider.Size = UDim2.new(1, -32, 0, 1)
	end
	local bodyList = body:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	table.insert(conns, bodyList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit))
	table.insert(conns, footer:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
	table.insert(conns, layer:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
	table.insert(conns, footer.ChildAdded:Connect(function(c)
		if c:IsA("GuiObject") then
			footer.Visible = true
			task.defer(fit)
		end
	end))
	task.defer(fit)
	Ui.popIn(panel, 0.94, 0.2)

	local closed = false
	local close
	function close()
		if closed then
			return
		end
		closed = true
		if currentClose == close then
			currentClose = nil
		end
		for _, c in conns do
			c:Disconnect()
		end
		shadow:Destroy()
		panel:Destroy()
		local any = false
		for _, c in layer:GetChildren() do
			if c:GetAttribute("ModalPanel") then
				any = true
			end
		end
		if not any then
			layer.Visible = false
			modalOpen = false
		end
		hold(false)
	end
	currentClose = close
	return panel, body, close, footer
end

function Screens.isModal(): boolean
	return modalOpen
end

local function g(parent: Instance, segs: { any }?, ctx: string, o: GlossText.Options?): Frame
	local opts: any = o or {}
	opts.ctx = ctx
	if opts.onWord == nil then
		opts.onWord = api.onWord
	end
	local f = GlossText.render(parent, segs, opts)
	f.LayoutOrder = Ui.nextOrder()
	return f
end

local function dot(parent: Instance, color: Color3, size: number?): Frame
	local d = Instance.new("Frame")
	d.BackgroundColor3 = color
	d.BorderSizePixel = 0
	d.Size = UDim2.fromOffset(size or 6, size or 6)
	d.LayoutOrder = Ui.nextOrder()
	Ui.corner(d, 999)
	d.Parent = parent
	return d
end

-- Small overline: ● 點餐 ORDER KIOSK
local function kicker(parent: Instance, segs: { any }, en: string, ctx: string)
	local r = Ui.row(parent, 6)
	dot(r, C.accent, 6)
	g(r, segs, ctx, { ruby = false, hanSize = 13, wrap = false, color = C.accent })
	Ui.text(r, string.upper(en), 11, C.muted, true, false)
end

local function title(parent: Instance, segs: { any }, en: string?, ctx: string)
	local r = Ui.row(parent, 10)
	g(r, segs, ctx, { hanSize = 28, wrap = false })
	if en then
		Ui.text(r, en, 16, C.muted, true, false)
	end
end

-- Section heading with an accent bar: ▍菜單 Menu
local function section(parent: Instance, segs: { any }, en: string, ctx: string, extra: string?)
	local r = Ui.row(parent, 8)
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = C.accent
	bar.BorderSizePixel = 0
	bar.Size = UDim2.fromOffset(3, 20)
	bar.LayoutOrder = Ui.nextOrder()
	Ui.corner(bar, 2)
	bar.Parent = r
	g(r, segs, ctx, { hanSize = 18, wrap = false })
	Ui.text(r, en, 13, C.muted, true, false)
	if extra then
		Ui.text(r, extra, 12, C.muted, false, false)
	end
	return r
end

-- Small inline label for an option group: 甜度 Sugar
local function groupLabel(parent: Instance, segs: { any }, en: string, ctx: string)
	local r = Ui.row(parent, 6)
	g(r, segs, ctx, { ruby = false, hanSize = 13, wrap = false, color = C.muted })
	Ui.text(r, en, 11, C.muted, false, false)
end

-- ---------- toasts ----------
function Screens.toast(segs: { any }?, en: string, kind: string?)
	local t = Instance.new("CanvasGroup")
	t.BackgroundColor3 = if kind == "ok" then C.okBg elseif kind == "bad" then C.badBg else Color3.fromHex("#1a2232")
	t.AutomaticSize = Enum.AutomaticSize.Y
	t.Size = UDim2.new(1, 0, 0, 0)
	t.LayoutOrder = Ui.nextOrder()
	t.GroupTransparency = 1
	Ui.corner(t, 14)
	local st = Ui.stroke(t, if kind == "ok" then C.good elseif kind == "bad" then C.bad else C.accent, 1)
	st.Transparency = 0.45
	Ui.pad(t, 10, 16)
	Ui.list(t, 2)
	if segs and #segs > 0 then
		GlossText.render(t, segs, { ctx = GlossText.newView("toast"), hanSize = 18, onWord = api.onWord })
	end
	Ui.text(t, en, 14, C.text)
	t.Parent = toasts
	Ui.popIn(t, 0.9, 0.2)
	Ui.tween(t, { GroupTransparency = 0 }, 0.18)
	task.delay(4, function()
		if t.Parent then
			Ui.tween(t, { GroupTransparency = 1 }, 0.3)
			task.wait(0.3)
			t:Destroy()
		end
	end)
	local n = 0
	for _, c in toasts:GetChildren() do
		if c:IsA("GuiObject") then
			n += 1
		end
	end
	if n > 3 then
		for _, c in toasts:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
				break
			end
		end
	end
end

-- ---------- HUD ----------
local OBJ: { [string]: string } = {
	none = "Open your phone (P) and take an order",
	toRestaurant = "Ride to the restaurant — follow the map",
	ordering = "Enter the order at the kiosk",
	toCustomer = "Ride to the customer — find the door (E)",
	atDoor = "Pick the floor",
	dayOver = "Day done — ride home and sleep in your bed",
}
local function pill(parent: Instance, order: number): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = C.bg
	f.BackgroundTransparency = 0.12
	f.AutomaticSize = Enum.AutomaticSize.XY
	f.Size = UDim2.fromOffset(0, 0)
	f.LayoutOrder = order
	Ui.corner(f, 999)
	Ui.edge(f, 0.86)
	Ui.pad(f, 7, 16)
	Ui.list(f, 10, true)
	f.Parent = parent
	return f
end
local function vbar(parent: Instance)
	local d = Instance.new("Frame")
	d.BackgroundColor3 = C.edge
	d.BackgroundTransparency = 0.82
	d.BorderSizePixel = 0
	d.Size = UDim2.fromOffset(1, 16)
	d.LayoutOrder = Ui.nextOrder()
	d.Parent = parent
end
local function drawHud()
	local prof = ClientState.profile
	Ui.clear(hud)
	local main = pill(hud, 1)
	local stage = ClientState.stage()
	-- docs/PROGRESSION.md: the first jobs show only the money counter (no day, clock, rating or licence)
	if stage >= 1 then
		GlossText.render(main, { S("第"), P(tostring(prof.day or 1)), S("天") }, { ruby = false, hanSize = 16, wrap = false, ctx = "hud", count = false, onWord = api.onWord })
		vbar(main)
		Ui.text(main, Ui.clock(prof.clock or Config.DayStart), 17, C.text, true, false)
		vbar(main)
	end
	Ui.text(main, Ui.money(prof.money or 0), 17, C.gold, true, false)
	if stage >= 1 then
		Ui.text(main, string.format("★ %.1f", prof.rating or 5), 14, C.gold, true, false)
	end
	local lic = prof.licenseInfo or Config.Licenses[1]
	local b = Instance.new("Frame")
	b.BackgroundColor3 = Ui.LIC[lic.level] or Ui.LIC[0]
	b.AutomaticSize = Enum.AutomaticSize.XY
	b.Size = UDim2.fromOffset(0, 0)
	Ui.corner(b, 999)
	Ui.pad(b, 2, 8)
	Ui.sheen(b, 0.2)
	GlossText.render(b, { S(lic.zh) }, { ruby = false, hanSize = 13, wrap = false, ctx = "hud", count = false, color = Color3.fromHex("#10141c") })
	b.LayoutOrder = Ui.nextOrder()
	b.Parent = if stage >= 3 then main else nil

	local o = prof.order
	local key = if o then o.phase elseif (prof.deliveriesToday or 0) >= (prof.ordersPerDay or 8) then "dayOver" else "none"
	local obj = pill(hud, 2)
	obj.BackgroundTransparency = 0.2
	local op = obj:FindFirstChildOfClass("UIPadding")
	if op then
		op.PaddingTop, op.PaddingBottom, op.PaddingLeft = UDim.new(0, 5), UDim.new(0, 5), UDim.new(0, if o then 6 else 12)
	end
	if o then
		Ui.chip(obj, o.number, C.accent, Color3.new(1, 1, 1), 13)
	else
		dot(obj, if key == "dayOver" then C.gold else C.good, 8)
	end
	Ui.text(obj, OBJ[key] or "", 14, C.text, true, false)
end

-- ---------- the order kiosk: build the cart yourself ----------
-- No checking and no feedback here: the customer finds out at the door (server-side verdict).
local function optButton(parent: Instance, segs: { any }, ctx: string, selected: boolean, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Text = ""
	b.AutomaticSize = Enum.AutomaticSize.XY
	b.Size = UDim2.fromOffset(0, 0)
	b.BackgroundColor3 = if selected then C.accent else C.card2
	b.LayoutOrder = Ui.nextOrder()
	Ui.corner(b, 12)
	Ui.pad(b, 8, 14)
	if selected then
		local st = Ui.stroke(b, Color3.fromHex("#ffd2bd"), 2)
		st.Transparency = 0.1
	else
		Ui.edge(b, 0.88)
	end
	Ui.sheen(b, if selected then 0.18 else 0.1)
	local f = GlossText.render(b, segs, { hanSize = 17, wrap = false, ctx = ctx, onWord = false, color = if selected then Color3.new(1, 1, 1) else C.text })
	f.Active = false
	Ui.press(b)
	b.Activated:Connect(onClick)
	b.Parent = parent
	return b
end

local function flowRow(parent: Instance): Frame
	local r = Instance.new("Frame")
	r.BackgroundTransparency = 1
	r.AutomaticSize = Enum.AutomaticSize.Y
	r.Size = UDim2.new(1, 0, 0, 0)
	r.LayoutOrder = Ui.nextOrder()
	local l = Ui.list(r, 8, true)
	l.Wraps = true
	r.Parent = parent
	return r
end

-- The customer's slip as a paper receipt.
local function slipPaper(parent: Instance, number: string?, lines: { any }, opts: { any }?, ctx: string, highlight: string?): Frame
	local paper = Ui.box(parent, C.paper, 12, 14)
	local st = Ui.stroke(paper, C.ink, 1)
	st.Transparency = 0.85
	Ui.list(paper, 6)
	local head = Ui.row(paper, 8)
	g(head, { S("訂單") }, ctx, { theme = "light", ruby = false, hanSize = 14, wrap = false, color = C.ink })
	if number then
		Ui.chip(head, number, C.accent2, Color3.new(1, 1, 1), 13)
	end
	Ui.divider(paper, C.ink, 0.88)
	for _, l in lines do
		g(paper, l, ctx, { theme = "light", hanSize = 18, color = C.ink, highlight = highlight })
	end
	if opts then
		g(paper, opts, ctx, { theme = "light", hanSize = 17, color = C.ink })
	end
	return paper
end

local KIND: { [string]: { any } } = {
	size = { "大小", "Size" },
	sugar = { "甜度", "Sugar" },
	ice = { "冰塊", "Ice" },
	spice = { "辣度", "Spice" },
	addons = { "加料", "Add-ons" },
}

function Screens.kiosk(data: any)
	local ctx = GlossText.newView("kiosk:" .. data.order.id)
	local menu = data.menu
	local _panel, body, close, footer = openModal("Kiosk", 780)
	local submitted = false
	local function cancel()
		if not submitted then
			api.act("closeKiosk")
		end
		close()
	end
	kicker(body, { S("點餐") }, "Order kiosk", ctx)
	title(body, data.branch, nil, ctx)
	Ui.text(body, "Enter exactly what the customer ordered. Tap any word to see what it means.", 13, C.muted)

	slipPaper(body, data.order.number, data.order.lines, data.order.opts, ctx, data.order.tapHint)
	-- early slips leave some options off (e.g. no sugar / ice yet): the kiosk only asks for what is on it
	local perLine = data.order.kinds or menu.perLine
	local perOrder = if data.order.perOrder == false then {} else menu.perOrder

	local cart: { lines: { any }, orderOpts: any } = { lines = {}, orderOpts = { addons = {} } }
	local optLabel: { [string]: { [string]: any } } = {}
	for kind, list in menu.options do
		optLabel[kind] = {}
		for _, o in list do
			optLabel[kind][o.id] = o
		end
	end
	local itemById: { [string]: any } = {}
	for _, it in menu.items do
		itemById[it.id] = it
	end

	-- editor for one line: item -> options -> quantity -> 加入
	section(body, { S("菜單") }, "Menu", ctx, "— pick an item")
	local itemsRow = flowRow(body)
	local editor = Ui.card(body, C.card, 16, 16)
	Ui.list(editor, 10)
	editor.Visible = false
	local orderHead = section(body, { S("整單") }, "Whole order", ctx)
	local orderBox = Ui.card(body, C.card, 16, 16)
	Ui.list(orderBox, 10)
	local cartHead = Ui.row(body, 8)
	local cartBox = Ui.card(body, C.card, 16, 14)
	Ui.list(cartBox, 8)

	local placeBtn: TextButton? = nil
	local draft: any = nil
	local drawEditor, drawCart, drawItems, drawOrderOpts

	local function kindLabel(parent: Instance, kind: string)
		local k = KIND[kind]
		if k then
			groupLabel(parent, { S(k[1]) }, k[2], ctx)
		end
	end

	function drawItems()
		Ui.clear(itemsRow)
		for _, it in menu.items do
			optButton(itemsRow, it.name, ctx, draft ~= nil and draft.itemId == it.id, function()
				draft = { itemId = it.id, qty = 1, opts = {} }
				drawItems()
				drawEditor()
			end)
		end
	end

	function drawEditor()
		Ui.clear(editor)
		if not draft then
			editor.Visible = false
			return
		end
		editor.Visible = true
		local it = itemById[draft.itemId]
		g(editor, it.name, ctx, { hanSize = 24 })
		for _, kind in perLine do
			local list = menu.options[kind] or {}
			kindLabel(editor, kind)
			local row = flowRow(editor)
			for _, o in list do
				local allowed = true
				if kind == "size" and it.sizes then
					allowed = table.find(it.sizes, o.id) ~= nil
				elseif kind == "ice" and it.coldOnly and o.id == "hot" then
					allowed = false
				end
				if allowed then
					optButton(row, o.label, ctx, draft.opts[kind] == o.id, function()
						draft.opts[kind] = o.id
						drawEditor()
					end)
				end
			end
		end
		groupLabel(editor, { S("數量") }, "Quantity", ctx)
		local qrow = Ui.row(editor, 10)
		local minus = Ui.button(qrow, "−", "plain", function()
			draft.qty = math.max(1, draft.qty - 1)
			drawEditor()
		end, 48)
		minus.TextSize = 22
		local q = Ui.text(qrow, tostring(draft.qty), 24, C.text, true, false)
		q.TextXAlignment = Enum.TextXAlignment.Center
		q.AutomaticSize = Enum.AutomaticSize.None
		q.Size = UDim2.fromOffset(44, 44)
		q.BackgroundTransparency = 0
		q.BackgroundColor3 = C.bg
		Ui.corner(q, 12)
		local plus = Ui.button(qrow, "+", "plain", function()
			draft.qty = math.min(9, draft.qty + 1)
			drawEditor()
		end, 48)
		plus.TextSize = 22
		Ui.button(editor, "加入  Add to cart", "primary", function()
			table.insert(cart.lines, { itemId = draft.itemId, qty = draft.qty, opts = table.clone(draft.opts) })
			draft = nil
			drawItems()
			drawEditor()
			drawCart()
		end, 1)
	end

	function drawOrderOpts()
		Ui.clear(orderBox)
		local has = #perOrder > 0
		orderBox.Visible = has
		orderHead.Visible = has
		for _, kind in perOrder do
			kindLabel(orderBox, kind)
			local row = flowRow(orderBox)
			for _, o in menu.options[kind] or {} do
				local on = if kind == "addons" then table.find(cart.orderOpts.addons, o.id) ~= nil else cart.orderOpts[kind] == o.id
				optButton(row, o.label, ctx, on, function()
					if kind == "addons" then
						local i = table.find(cart.orderOpts.addons, o.id)
						if i then
							table.remove(cart.orderOpts.addons, i)
						else
							table.insert(cart.orderOpts.addons, o.id)
						end
					else
						cart.orderOpts[kind] = o.id
					end
					drawOrderOpts()
				end)
			end
		end
	end

	function drawCart()
		Ui.clear(cartHead)
		local bar = Instance.new("Frame")
		bar.BackgroundColor3 = C.accent
		bar.BorderSizePixel = 0
		bar.Size = UDim2.fromOffset(3, 20)
		bar.LayoutOrder = Ui.nextOrder()
		Ui.corner(bar, 2)
		bar.Parent = cartHead
		g(cartHead, { S("購物車") }, ctx, { hanSize = 18, wrap = false })
		Ui.text(cartHead, "Cart", 13, C.muted, true, false)
		local n = 0
		for _, l in cart.lines do
			n += l.qty
		end
		if n > 0 then
			Ui.chip(cartHead, tostring(n), C.accent, Color3.new(1, 1, 1), 12)
		end

		Ui.clear(cartBox)
		if #cart.lines == 0 then
			Ui.text(cartBox, "Your cart is empty — pick an item from the menu above.", 13, C.muted)
		end
		for i, l in cart.lines do
			if i > 1 then
				Ui.divider(cartBox)
			end
			local r = Ui.box(cartBox)
			r.Size = UDim2.new(1, 0, 0, 0)
			local rl = Ui.list(r, 10, true)
			rl.VerticalAlignment = Enum.VerticalAlignment.Center
			Ui.chip(r, "×" .. l.qty, C.card2, C.text, 14)
			local it = itemById[l.itemId]
			local segs = table.clone(it.name)
			for _, kind in perLine do
				local o = optLabel[kind] and optLabel[kind][l.opts[kind] or ""]
				if o then
					table.insert(segs, P(" "))
					for _, sg in o.label do
						table.insert(segs, sg)
					end
				end
			end
			local f = g(r, segs, ctx, { hanSize = 16 })
			f.Size = UDim2.new(1, -120, 0, 0)
			local del = Ui.button(r, "×", "plain", function()
				table.remove(cart.lines, i)
				drawCart()
			end, 44)
			del.TextColor3 = C.bad
		end
		local pb = placeBtn
		if pb then
			local ready = #cart.lines > 0
			pb.BackgroundColor3 = if ready then C.accent else C.card2
			pb.TextTransparency = if ready then 0 else 0.45
		end
	end

	Ui.button(footer, "取消  Cancel", "plain", cancel)
	placeBtn = Ui.button(footer, "下單  Place order", "primary", function()
		if submitted or #cart.lines == 0 then
			return
		end
		submitted = true
		local function place()
			local r = api.act("submitCart", cart)
			if not r or not r.ok then
				submitted = false
				return
			end
			close()
		end
		-- Stages 0-4: the shop assistant reads the order back in Chinese before it is placed
		if ClientState.stage() <= 4 then
			local rb = api.act("readBack", cart)
			if rb and rb.ok then
				Screens.readBack(rb.lines, place, function()
					submitted = false
				end)
				return
			end
		end
		place()
	end)
	drawItems()
	drawEditor()
	drawOrderOpts()
	drawCart()
end

-- The assistant's read-back: listening practice that lets you catch a mistake before it is made.
function Screens.readBack(lines: { any }, onYes: () -> (), onNo: () -> ())
	local ctx = GlossText.newView("readback")
	local _panel, body, close, footer = openModal("ReadBack", 520)
	kicker(body, { S("店員") }, "The shop assistant reads your order back", ctx)
	local bubble = Ui.box(body, C.card2, 16, 16)
	Ui.list(bubble, 8)
	g(bubble, { S("您"), S("點"), S("的"), S("是"), P("：") }, ctx, { hanSize = 18 })
	for _, l in lines do
		g(bubble, l, ctx, { hanSize = 24 })
	end
	g(bubble, { S("對"), S("嗎"), P("？") }, ctx, { hanSize = 18 })
	local listen = Ui.button(body, "Listen (audio soon)", "plain", function() end)
	listen.Name = "Listen"
	Ui.text(body, "Check it against the slip. Is it right?", 13, C.muted)
	local no = Ui.button(footer, "不對  Fix it", "plain", function()
		close()
		onNo()
	end)
	no.Name = "Fix"
	local yes = Ui.button(footer, "對  Yes, place it", "primary", function()
		close()
		onYes()
	end)
	yes.Name = "Confirm"
end

-- First run: 30 seconds, three questions, sets the starting reading aids (changeable in Settings).
function Screens.placement(onDone: () -> ())
	local ctx = GlossText.newView("placement")
	local _panel, body, close, footer = openModal("Placement", 520)
	local answers: any = {}
	local step = 1
	local function draw()
		Ui.clear(body)
		Ui.text(body, ("Before you start (%d/3)"):format(step), 13, C.muted, true)
		local function choices(list: { { string } }, key: string, value: (string) -> any)
			for _, c in list do
				local b = Ui.button(body, c[2], "plain", function()
					answers[key] = value(c[1])
					step += 1
					if step > 3 then
						api.act("placement", answers)
						close()
						onDone()
					else
						draw()
					end
				end)
				b.Name = "Pick_" .. c[1]
				b.Size = UDim2.new(1, 0, 0, 48)
			end
		end
		if step == 1 then
			Ui.text(body, "Can you read these?", 20, C.text, true)
			local big = Ui.box(body, C.card2, 16, 16)
			g(big, { S("一"), P(" "), S("二"), P(" "), S("三"), P("   "), S("大"), P(" "), S("小") }, ctx, { hanSize = 44, wrap = false, onWord = false, count = false })
			choices({ { "yes", "Yes, all of them" }, { "some", "Some of them" }, { "no", "Not yet" } }, "reads", function(v)
				return v
			end)
		elseif step == 2 then
			Ui.text(body, "Do you read a Chinese spelling system?", 20, C.text, true)
			Ui.text(body, "You'll see one of them when you tap a word, never both.", 13, C.muted)
			choices({ { "pinyin", "Pinyin (zhōng)" }, { "zhuyin", "Zhuyin (ㄓㄨㄥ)" }, { "none", "Neither" } }, "script", function(v)
				return v
			end)
		else
			Ui.text(body, "Can you speak Chinese, but not read it?", 20, C.text, true)
			Ui.text(body, "If so, words start with audio, not spelling.", 13, C.muted)
			choices({ { "yes", "Yes" }, { "no", "No" } }, "heritage", function(v)
				return v == "yes"
			end)
		end
	end
	draw()
	local _ = footer
end

-- ---------- intercom + verdict + payout ----------
local function payout(p: any)
	local ctx = GlossText.newView("payout")
	local _panel, body, close, footer = openModal("Payout", 520)
	local t = Ui.row(body, 12)
	local check = Ui.text(t, "✓", 26, Color3.new(1, 1, 1), true, false)
	check.AutomaticSize = Enum.AutomaticSize.None
	check.Size = UDim2.fromOffset(48, 48)
	check.TextXAlignment = Enum.TextXAlignment.Center
	check.BackgroundTransparency = 0
	check.BackgroundColor3 = C.good
	Ui.corner(check, 999)
	Ui.sheen(check, 0.2)
	g(t, { S("送達"), P("！") }, ctx, { hanSize = 30, wrap = false })
	Ui.text(t, "Delivered", 18, C.muted, true, false)
	local sub = Ui.row(body, 8)
	g(sub, p.restaurant, ctx, { hanSize = 16, wrap = false })
	Ui.chip(sub, ("%s · %d:%02d"):format(p.number, p.pay.took // 60, p.pay.took % 60), C.card2, C.muted, 12)

	-- stars pop in one by one
	local starsRow = Ui.row(body, 4)
	for i = 1, 5 do
		local on = i <= p.pay.stars
		local st = Ui.text(starsRow, "★", 34, if on then C.gold else C.line, true, false)
		local sc = Instance.new("UIScale")
		sc.Scale = 0
		sc.Parent = st
		task.delay(0.15 + i * 0.09, function()
			Ui.tween(sc, { Scale = 1 }, 0.25, Enum.EasingStyle.Back)
		end)
	end

	local tbl = Ui.card(body, C.card, 16, 16)
	Ui.list(tbl, 8)
	local function row(segs: { any }, en: string, val: string, color: Color3?, big: boolean?)
		local r = Ui.box(tbl)
		local left = Ui.row(r, 6)
		left.Size = UDim2.new(1, -110, 0, 0)
		g(left, segs, ctx, { hanSize = if big then 17 else 15, wrap = false })
		Ui.text(left, en, 12, C.muted, false, false)
		local v = Ui.text(r, val, if big then 22 else 16, color or C.text, true, false)
		v.AnchorPoint = Vector2.new(1, 0.5)
		v.Position = UDim2.new(1, 0, 0.5, 0)
	end
	local pay = p.pay
	row({ S("基本") }, "Base pay", "NT$" .. pay.base)
	row({ S(p.licZh), P(" ×"), P(tostring(pay.mult)) }, p.licEn .. " license", "NT$" .. math.round(pay.base * pay.mult))
	if pay.verdictMult ~= 1 then
		row({ S("錯誤") }, ("Wrong order ×%s"):format(tostring(pay.verdictMult)), "NT$" .. pay.basePay, C.bad)
	end
	row({ S("速度") }, "Speed tip", "+" .. pay.speedTip)
	if pay.custTip > 0 then
		row({ S("小費") }, "Customer tip", "+" .. pay.custTip)
	end
	if p.errors > 0 then
		-- wrong doors and floors only cost tips (never base pay): show what they actually took
		local lost = pay.speedTip + pay.custTip - pay.tip
		row({ S("門"), P("/"), S("樓") }, ("%d wrong door/floor (costs tips)"):format(p.errors), if lost > 0 then "−" .. lost else "−0", C.bad)
	end
	if pay.night > 0 then
		row({ S("夜間獎金") }, "Night bonus", "+" .. pay.night)
	end
	if (pay.cleanBonus or 0) > 0 then
		local what = if pay.cleanPinyin and pay.cleanEnglish then "no look-ups" elseif pay.cleanPinyin then "no readings" else "no English"
		row({ S("獎金") }, "Clean read (" .. what .. ")", "+" .. pay.cleanBonus, C.good)
	end
	Ui.divider(tbl, C.edge, 0.8)
	row({ S("總共") }, "Total", "NT$" .. pay.total, C.gold, true)
	local words = Ui.box(body, C.okBg, 12, 12)
	g(words, { p.money }, ctx, { hanSize = 20 })
	if p.stageUp then
		local su = p.stageUp
		local b = Ui.card(body, Color3.fromHex("#1b2a4a"), 16, 16)
		Ui.list(b, 6)
		Ui.text(b, if su.newStage then ("New stage: %s"):format(su.en or "") else "New characters", 18, C.gold, true)
		if su.newStage and su.skill then
			Ui.text(b, su.skill, 13, C.muted)
		end
		local chars = {}
		for _, c in su.newChars or {} do
			table.insert(chars, S(c))
		end
		g(b, chars, ctx, { hanSize = 26 })
		Ui.text(b, "They will start showing up in your jobs. Tap any of them to hear and read it.", 12, C.muted)
	end
	Ui.button(footer, "好  OK", "primary", close, 160)
end

local VERDICT: { [string]: { any } } = {
	none = { "All correct", C.good, C.okBg },
	minor = { "Small mistake", C.gold, C.warnBg },
	medium = { "Wrong order", C.bad, C.badBg },
	major = { "Big mistake", C.bad, C.badBg },
}

function Screens.intercom(data: any)
	local ctx = GlossText.newView("intercom")
	local _panel, body, close, footer = openModal("Intercom", 560)
	kicker(body, { S("對講機") }, "Intercom", ctx)
	local head = Ui.row(body, 10)
	g(head, { S("幾樓"), P("？") }, ctx, { hanSize = 28, wrap = false })
	Ui.text(head, "Which floor?", 16, C.muted, true, false)
	local addr = Ui.card(body, C.card, 14, 14)
	Ui.list(addr, 4)
	groupLabel(addr, { S("地址") }, "Address", ctx)
	g(addr, data.plate.address, ctx, { hanSize = 20 })

	-- the building's entrance panel: door plate, speaker, floor keypad
	local unit = Ui.box(body, Color3.fromHex("#2e3442"), 18, 16)
	Ui.edge(unit, 0.85)
	Ui.sheen(unit, 0.3)
	Ui.list(unit, 12, false, Enum.HorizontalAlignment.Center)
	-- the blue door plate: N號 + street
	local plate = Instance.new("Frame")
	plate.BackgroundColor3 = Color3.fromHex("#1d4aa8")
	plate.AutomaticSize = Enum.AutomaticSize.XY
	plate.Size = UDim2.fromOffset(0, 0)
	plate.LayoutOrder = Ui.nextOrder()
	Ui.corner(plate, 8)
	Ui.stroke(plate, Color3.new(1, 1, 1), 2)
	Ui.sheen(plate, 0.25)
	Ui.pad(plate, 8, 18)
	Ui.list(plate, 0, false, Enum.HorizontalAlignment.Center)
	local pn = Ui.row(plate, 2)
	pn.AutomaticSize = Enum.AutomaticSize.XY
	pn.Size = UDim2.fromOffset(0, 0)
	Ui.text(pn, tostring(data.plate.number), 34, Color3.new(1, 1, 1), true, false)
	g(pn, { S("號") }, ctx, { ruby = false, hanSize = 26, wrap = false, color = Color3.new(1, 1, 1) })
	g(plate, data.plate.street, ctx, { ruby = false, hanSize = 13, wrap = false, color = Color3.new(1, 1, 1) })
	plate.Parent = unit
	local speaker = Ui.box(unit, Color3.fromHex("#161a22"), 12, 12)
	Ui.edge(speaker, 0.9)
	Ui.list(speaker, 4)
	local function speakerIdle()
		local r = Ui.row(speaker, 8)
		dot(r, C.good, 8)
		Ui.text(r, "Press your floor to call…", 13, C.muted, false, false)
	end
	speakerIdle()
	local function say(segs: { any }, en: string, kind: string)
		Ui.clear(speaker)
		speaker.BackgroundColor3 = if kind == "ok" then C.okBg else C.badBg
		g(speaker, segs, ctx, { hanSize = 20 })
		Ui.text(speaker, en, 13, C.text)
		Ui.popIn(speaker, 0.97, 0.15)
	end
	local grid = Ui.box(unit)
	local gl = Instance.new("UIGridLayout")
	gl.CellSize = UDim2.new(1 / 3, -7, 0, 56)
	gl.CellPadding = UDim2.fromOffset(10, 10)
	gl.SortOrder = Enum.SortOrder.LayoutOrder
	gl.HorizontalAlignment = Enum.HorizontalAlignment.Center
	gl.Parent = grid
	local buttons: { TextButton } = {}
	local finished = false

	-- the customer opens the bag: their reaction (the verdict was decided on the server)
	local function showVerdict(res: any)
		close()
		local vctx = GlossText.newView("verdict")
		local _p2, vb, vclose, vfoot = openModal("Verdict", 560)
		local v = VERDICT[res.verdict] or VERDICT.medium
		local ok = res.verdict == "none"
		kicker(vb, { S("客人") }, "The customer checks the bag", vctx)
		local r = Ui.box(vb)
		local rl = Ui.list(r, 12, true)
		rl.VerticalAlignment = Enum.VerticalAlignment.Top
		local avatar = Ui.text(r, "客", 26, Color3.new(1, 1, 1), true, false)
		avatar.AutomaticSize = Enum.AutomaticSize.None
		avatar.Size = UDim2.fromOffset(56, 56)
		avatar.TextXAlignment = Enum.TextXAlignment.Center
		avatar.BackgroundTransparency = 0
		avatar.BackgroundColor3 = v[2]
		Ui.corner(avatar, 999)
		Ui.stroke(avatar, Color3.new(1, 1, 1), 2)
		Ui.sheen(avatar, 0.25)
		-- speech bubble with a little tail pointing at the avatar
		local wrap = Instance.new("Frame")
		wrap.BackgroundTransparency = 1
		wrap.AutomaticSize = Enum.AutomaticSize.Y
		wrap.Size = UDim2.new(1, -68, 0, 0)
		wrap.LayoutOrder = Ui.nextOrder()
		wrap.Parent = r
		local tail = Instance.new("Frame")
		tail.BackgroundColor3 = v[3]
		tail.BorderSizePixel = 0
		tail.Size = UDim2.fromOffset(14, 14)
		tail.Position = UDim2.fromOffset(-6, 20)
		tail.Rotation = 45
		tail.Parent = wrap
		local bubble = Ui.box(wrap, v[3], 16, 16)
		local bs = Ui.stroke(bubble, v[2], 1)
		bs.Transparency = 0.5
		Ui.list(bubble, 6)
		g(bubble, res.say, vctx, { hanSize = 24 })
		Ui.text(bubble, res.sayEn, 14, C.text)
		Ui.popIn(bubble, 0.9, 0.22)
		Ui.chip(vb, v[1], v[2], if ok then Color3.fromHex("#0f141e") else Color3.new(1, 1, 1), 13)
		if not ok then
			Ui.text(vb, "Compare with the slip:", 13, C.muted)
			slipPaper(vb, nil, res.slip.lines, res.slip.opts, vctx)
		end
		res.payout.stageUp = res.stageUp
		if res.missed and #res.missed > 0 then
			local missBox = Ui.box(vb)
			Ui.list(missBox, 8)
			local mb = Ui.button(missBox, "What did I miss?", "plain", function()
				Ui.clear(missBox)
				for _, m in res.missed do
					local c = Ui.card(missBox, C.card, 12, 12)
					Ui.list(c, 4)
					Ui.text(c, m.en, 12, C.muted, true)
					local r1 = Ui.row(c, 8)
					Ui.chip(r1, "Slip", C.good, C.ink, 11)
					g(r1, m.slip, vctx, { hanSize = 18, wrap = false })
					local r2 = Ui.row(c, 8)
					Ui.chip(r2, "You", C.bad, Color3.new(1, 1, 1), 11)
					g(r2, m.got, vctx, { hanSize = 18, wrap = false })
				end
			end)
			mb.Name = "WhatDidIMiss"
		end
		Ui.button(vfoot, "好  OK", "primary", function()
			vclose()
			payout(res.payout)
		end, 160)
	end

	local function leave()
		if not finished then
			api.act("closeIntercom")
		end
		close()
	end
	Ui.button(footer, "離開  Leave", "plain", leave)

	for _, f in data.floors do
		local b = Instance.new("TextButton")
		b.Name = "Floor_" .. f.id
		b.Text = ""
		local basement = f.id == "B1"
		b.BackgroundColor3 = if basement then Color3.fromHex("#4a4f5e") else Color3.fromHex("#e6e9ef")
		Ui.corner(b, 12)
		local st = Ui.stroke(b, if basement then Color3.new(1, 1, 1) else C.ink, 1)
		st.Transparency = 0.82
		Ui.sheen(b, 0.16)
		local lab = GlossText.render(b, f.segs, { ruby = false, hanSize = 21, wrap = false, ctx = ctx, color = if basement then C.text else C.ink })
		lab.AnchorPoint = Vector2.new(0.5, 0.5)
		lab.Position = UDim2.fromScale(0.5, 0.5)
		Ui.press(b)
		b.Activated:Connect(function()
			if finished or not b.Active then
				return
			end
			b.Active = false
			local r = api.act("floor", f.id)
			if not r or not r.ok then
				b.Active = true
				return
			end
			say(r.say, r.en, if r.correct then "ok" else "bad")
			if r.correct then
				b.BackgroundColor3 = C.good
				for _, x in buttons do
					x.Active = false
				end
				finished = true
				task.delay(0.9, function()
					showVerdict(r.result)
				end)
			else
				b.BackgroundColor3 = C.bad
			end
		end)
		b.LayoutOrder = #buttons + 1
		table.insert(buttons, b)
		b.Parent = grid
	end
end

-- ---------- learning center + tests ----------
local function testResult(res: any, onDone: () -> ())
	local ctx = GlossText.newView("test-result")
	local _panel, body, close, footer = openModal("TestResult", 560)
	local pct = math.round(res.score * 100)
	local hero = Ui.card(body, if res.passed then C.okBg else C.badBg, 18, 18)
	Ui.list(hero, 6, false, Enum.HorizontalAlignment.Center)
	local big = Ui.text(hero, pct .. "%", 58, if res.passed then C.good else C.bad, true, false)
	big.TextXAlignment = Enum.TextXAlignment.Center
	local r = Ui.row(hero, 8)
	r.AutomaticSize = Enum.AutomaticSize.XY
	r.Size = UDim2.fromOffset(0, 0)
	g(r, { S(if res.passed then (if res.practice then "好" else "通過") else "沒通過") }, ctx, { hanSize = 24, wrap = false })
	Ui.text(r, if res.practice then (if res.passed then "Practice: you would pass!" else "Practice: not yet (80% needed)") else (if res.passed then "Passed!" else "Not passed (80% needed)"), 15, C.text, true, false)
	local cnt = Ui.text(hero, ("%d of %d correct"):format(res.correct, res.total), 14, C.muted, false, false)
	cnt.TextXAlignment = Enum.TextXAlignment.Center
	if res.newLevel then
		local b = Ui.card(body, Color3.fromHex("#1b2a4a"), 16, 16)
		Ui.list(b, 6)
		kicker(b, { S("執照"), P(" "), S("升級") }, "License upgraded", ctx)
		local lr = Ui.row(b, 10)
		g(lr, { S(res.newLevel.zh) }, ctx, { hanSize = 24, wrap = false })
		Ui.chip(lr, ("%s · ×%s"):format(res.newLevel.en, tostring(res.newLevel.mult)), C.gold, C.ink, 13)
		Ui.text(b, res.newLevel.perk, 12, C.muted)
		Ui.text(body, "Your licence multiplier is higher from your next job.", 13, C.muted)
	end
	if #res.wrong > 0 then
		section(body, { S("再試一次") }, "Review", ctx)
		for _, w in res.wrong do
			local row = Ui.card(body, C.card, 12, 12)
			Ui.list(row, 2)
			Ui.text(row, w.q, 16, C.text)
			Ui.text(row, "→ " .. tostring(w.a), 14, C.good, true)
		end
	end
	Ui.button(footer, "好  OK", "primary", function()
		close()
		onDone()
	end, 160)
end

local function runTest(first: any, practice: boolean, tierId: number, onDone: () -> ())
	local ctx = GlossText.newView("test:" .. tierId)
	local _panel, body, close, footer = openModal("Test", 600)
	Ui.button(footer, "離開 Quit", "ghost", function()
		api.act("testQuit")
		close()
		onDone()
	end)
	local function show(it: any)
		Ui.clear(body)
		local head = Ui.row(body, 8)
		Ui.chip(head, if practice then "練習 PRACTICE" else "考試 TEST", if practice then C.card2 else C.accent, Color3.new(1, 1, 1), 12)
		Ui.text(head, ("Stage %d · question %d / %d"):format(tierId, it.index, it.total), 13, C.muted, true, false)
		Ui.progress(body, (it.index - 1) / it.total)
		local q = Ui.row(body, 6)
		if it.qZh then
			g(q, it.qZh, ctx, { hanSize = 16, wrap = false, count = false })
		end
		Ui.text(q, it.q, 14, C.muted, false, false)
		local pr = Ui.card(body, C.card2, 18, 22)
		Ui.list(pr, 0, false, Enum.HorizontalAlignment.Center)
		if it.type == "meaning_char" then
			local t = Ui.text(pr, "“" .. it.promptEn .. "”", 26, C.text, true)
			t.TextXAlignment = Enum.TextXAlignment.Center
		else
			-- readings and tone colors are hidden during tests, and the prompt can't be tapped for a gloss
			g(pr, it.prompt, ctx, { ruby = false, hanSize = if it.type == "char_reading" then 72 else 30, wrap = false, count = false, onWord = false, color = C.text })
		end
		local opts = Ui.box(body)
		local zh = it.options[1] and it.options[1].zh ~= nil
		local gl = Instance.new("UIGridLayout")
		gl.CellSize = if zh then UDim2.new(0.5, -5, 0, 68) else UDim2.new(1, 0, 0, 52)
		gl.CellPadding = UDim2.fromOffset(10, 10)
		gl.SortOrder = Enum.SortOrder.LayoutOrder
		gl.Parent = opts
		local answered = false
		local btns: { [string]: TextButton } = {}
		for i, o in it.options do
			local b = Ui.button(opts, o.zh or o.text, "plain")
			b.Name = "Opt" .. i
			b.LayoutOrder = i
			b.TextSize = if o.zh then 26 else 15
			b.Font = if o.zh then Enum.Font.GothamMedium else Enum.Font.GothamBold
			b.TextWrapped = true
			btns[o.id] = b
			b.Activated:Connect(function()
				if answered then
					return
				end
				answered = true
				local r = api.act("testAnswer", o.id)
				if not r or not r.ok then
					answered = false
					return
				end
				b.BackgroundColor3 = if r.correct then C.good else C.bad
				if not r.correct and btns[r.answer] then
					btns[r.answer].BackgroundColor3 = Color3.fromHex("#2c6b4d")
				end
				task.delay(if r.correct then 0.55 else 1.3, function()
					if r.result then
						close()
						testResult(r.result, onDone)
					elseif r.item then
						show(r.item)
					end
				end)
			end)
		end
		Ui.text(body, "Readings are hidden during tests.", 12, C.muted)
	end
	show(first)
end

function Screens.center(data: any)
	local ctx = GlossText.newView("learning-center")
	local _panel, body, close, footer = openModal("Center", 640)
	Ui.button(footer, "離開  Leave", "plain", close)
	local function draw(d: any)
		Ui.clear(body)
		kicker(body, { S("考試") }, "Licence exams", ctx)
		local t = Ui.row(body, 10)
		g(t, { S("城南華語中心") }, ctx, { hanSize = 26, wrap = false })
		Ui.chip(t, ("%s ×%s"):format(d.licEn, tostring(d.mult)), C.gold, C.ink, 13)
		Ui.text(body, "Optional and free. An exam opens when you have mastered 75% of a stage's characters in real jobs; it asks only words you have used. Pass to upgrade your licence (higher pay). Failing costs nothing.", 13, C.muted)
		for _, st in d.stages or {} do
			if not st.unlocked then
				continue
			end
			local pct = if st.total > 0 then st.hidden / st.total else 0
			local card = Ui.box(body, if st.passed then Color3.fromHex("#2a2717") elseif st.examReady then C.okBg else C.card, 16, 14)
			local cs = Ui.stroke(card, if st.passed then C.gold elseif st.examReady then C.good else C.edge, 1)
			cs.Transparency = if st.passed or st.examReady then 0.55 else 0.9
			Ui.list(card, 8)
			local hr = Ui.row(card, 8)
			Ui.chip(hr, "Stage " .. st.id, C.accent, Color3.new(1, 1, 1), 13)
			Ui.text(hr, st.en, 15, C.text, true, false)
			if st.passed then
				Ui.chip(hr, "Passed", C.gold, C.ink, 11)
			elseif st.examReady then
				Ui.chip(hr, "Ready", C.good, C.ink, 11)
			end
			Ui.progress(card, pct, 0.75)
			Ui.text(card, ("%d of %d characters mastered (need 75%%)"):format(st.hidden, st.total), 12, C.muted)
			local can = st.examReady and not st.passed
			local tb = Ui.button(card, "考試 Take the exam (free)", if can then "primary" else "plain", function()
				if not can then
					return
				end
				local r = api.act("testStart", st.id, false)
				if r and r.ok then
					close()
					runTest(r.item, false, st.id, function()
						local c = api.act("center")
						if c and c.ok then
							Screens.center(c.center)
						end
					end)
				end
			end)
			tb.Name = "Exam" .. st.id
			tb.TextTransparency = if can then 0 else 0.5
		end
	end
	draw(data)
end

-- ---------- sleep ----------
local function centerList(body: Instance)
	local l = body:FindFirstChildOfClass("UIListLayout")
	if l then
		l.HorizontalAlignment = Enum.HorizontalAlignment.Center
	end
end

local function moon(parent: Instance)
	local m = Ui.text(parent, "月", 54, C.gold, true, false)
	m.TextXAlignment = Enum.TextXAlignment.Center
	return m
end

local function statTile(parent: Instance, value: string, label: string, color: Color3?)
	local t = Ui.box(parent, C.card, 14, 12)
	t.Size = UDim2.new(1 / 3, -7, 0, 0)
	Ui.edge(t)
	Ui.list(t, 2)
	Ui.text(t, value, 18, color or C.text, true)
	Ui.text(t, label, 11, C.muted)
end

function Screens.confirmSleep(data: any)
	local ctx = GlossText.newView("confirm")
	local _panel, body, close, footer = openModal("Sleep", 440)
	centerList(body)
	moon(body)
	g(body, { S("睡覺"), P("？") }, ctx, { hanSize = 32, wrap = false })
	local t = Ui.text(body, ("End day %d and sleep. Rent %s is paid tonight."):format(data.day, Ui.money(data.rent)), 15, C.text)
	t.TextXAlignment = Enum.TextXAlignment.Center
	Ui.button(footer, "取消 Cancel", "plain", close)
	Ui.button(footer, "確定 Sleep", "primary", function()
		local res = api.act("sleep")
		close()
		if res and res.ok then
			local s = res.summary
			local c2 = GlossText.newView("daycard")
			local _p2, b2, close2, f2 = openModal("DayCard", 460)
			centerList(b2)
			moon(b2)
			g(b2, { S("晚安") }, c2, { hanSize = 34, wrap = false })
			local d = Ui.text(b2, ("Day %d is over."):format(s.day), 14, C.muted)
			d.TextXAlignment = Enum.TextXAlignment.Center
			local tiles = Ui.row(b2, 10)
			statTile(tiles, tostring(s.deliveries), "Deliveries")
			statTile(tiles, Ui.money(s.earned), "Earned", C.good)
			statTile(tiles, "−" .. Ui.money(s.rent), "Rent", C.bad)
			local bal = Ui.chip(b2, "Balance " .. Ui.money(s.money), C.gold, C.ink, 16)
			bal.LayoutOrder = Ui.nextOrder()
			g(b2, { S("早安"), P("！"), S("第"), P(tostring(s.day + 1)), S("天") }, c2, { hanSize = 24, wrap = false })
			Ui.button(f2, "好  OK", "primary", close2, 160)
		end
	end)
end

-- ---------- mount ----------
function Screens.mount(parent: ScreenGui, a: Api)
	api = a
	gui = parent
	layer = Instance.new("Frame")
	layer.Name = "Modal"
	layer.Size = UDim2.fromScale(1, 1)
	layer.BackgroundColor3 = Color3.fromHex("#05070c")
	layer.BackgroundTransparency = 0.4
	layer.Visible = false
	layer.ZIndex = 50
	layer.Active = true
	layer.Parent = gui

	hud = Instance.new("Frame")
	hud.Name = "Hud"
	hud.BackgroundTransparency = 1
	hud.Position = UDim2.fromOffset(12, 58)
	hud.Size = UDim2.new(1, -24, 0, 0)
	hud.AutomaticSize = Enum.AutomaticSize.Y
	Ui.list(hud, 6)
	hud.Parent = gui

	toasts = Instance.new("Frame")
	toasts.Name = "Toasts"
	toasts.BackgroundTransparency = 1
	-- bottom centre, clear of modal headers and the phone button
	toasts.AnchorPoint = Vector2.new(0.5, 1)
	toasts.Position = UDim2.new(0.5, 0, 1, -96)
	toasts.Size = UDim2.new(0.9, 0, 0, 0)
	toasts.AutomaticSize = Enum.AutomaticSize.Y
	toasts.ZIndex = 80
	local lim = Instance.new("UISizeConstraint")
	lim.MaxSize = Vector2.new(460, 2000)
	lim.Parent = toasts
	local tl = Ui.list(toasts, 8)
	tl.VerticalAlignment = Enum.VerticalAlignment.Bottom
	toasts.Parent = gui

	drawHud()
	ClientState.onChanged(drawHud)
end

return Screens
