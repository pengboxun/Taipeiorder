--!strict
-- Full-screen moments of the game loop: the order kiosk (cart), intercom + the customer's verdict,
-- payout, learning center + tests, sleep confirm + day card, toasts and the HUD.
-- The server decides every outcome; these only show it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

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
local function openModal(name: string, maxW: number?): (Frame, ScrollingFrame, () -> ())
	api.closePhone()
	api.hideGloss()
	if currentClose then
		currentClose()
	end
	layer.Visible = true
	modalOpen = true
	hold(true)
	local panel = Instance.new("Frame")
	panel.Name = name
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.new(0.96, 0, 0.92, 0)
	panel.BackgroundColor3 = C.panel
	Ui.corner(panel, 18)
	Ui.stroke(panel, C.line, 1)
	local lim = Instance.new("UISizeConstraint")
	lim.MaxSize = Vector2.new(maxW or 640, 900)
	lim.Parent = panel
	panel.Parent = layer
	local body = Ui.scroll(panel, 12)
	Ui.pad(body, 16, 16, 24, 16)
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
		panel:Destroy()
		if #layer:GetChildren() == 0 or not layer:FindFirstChildWhichIsA("Frame") then
			layer.Visible = false
			modalOpen = false
		end
		hold(false)
	end
	currentClose = close
	return panel, body, close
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

local function kicker(parent: Instance, segs: { any }, en: string, ctx: string)
	local r = Ui.row(parent, 6)
	g(r, segs, ctx, { ruby = false, hanSize = 13, wrap = false, color = C.accent })
	Ui.text(r, en, 12, C.muted, true, false)
end

local function title(parent: Instance, segs: { any }, en: string?, ctx: string)
	local r = Ui.row(parent, 8)
	g(r, segs, ctx, { hanSize = 26, wrap = false })
	if en then
		Ui.text(r, en, 16, C.muted, true, false)
	end
end

local function status(parent: Instance): (segs: { any }?, en: string, kind: string?) -> ()
	local box = Ui.box(parent, C.card, 10, 10)
	box.Visible = false
	Ui.list(box, 4)
	return function(segs, en, kind)
		Ui.clear(box)
		Ui.list(box, 4)
		box.Visible = true
		box.BackgroundColor3 = if kind == "ok" then Color3.fromHex("#183a2a") elseif kind == "bad" then Color3.fromHex("#3a1a1c") else C.card
		if segs then
			GlossText.render(box, segs, { ctx = "status", hanSize = 18, onWord = api.onWord })
		end
		Ui.text(box, en, 14, C.text)
	end
end

-- ---------- toasts ----------
function Screens.toast(segs: { any }?, en: string, kind: string?)
	local t = Instance.new("Frame")
	t.BackgroundColor3 = if kind == "ok" then Color3.fromHex("#1d4a33") elseif kind == "bad" then Color3.fromHex("#5a2124") else Color3.fromHex("#222b3d")
	t.AutomaticSize = Enum.AutomaticSize.Y
	t.Size = UDim2.new(1, 0, 0, 0)
	t.LayoutOrder = Ui.nextOrder()
	Ui.corner(t, 12)
	Ui.pad(t, 8, 12)
	Ui.list(t, 2)
	if segs and #segs > 0 then
		GlossText.render(t, segs, { ctx = GlossText.newView("toast"), hanSize = 18, onWord = api.onWord })
	end
	Ui.text(t, en, 14, C.text)
	t.Parent = toasts
	task.delay(4, function()
		if t.Parent then
			TweenService:Create(t, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
			task.wait(0.3)
			t:Destroy()
		end
	end)
	local n = 0
	for _, c in toasts:GetChildren() do
		if c:IsA("Frame") then
			n += 1
		end
	end
	if n > 3 then
		for _, c in toasts:GetChildren() do
			if c:IsA("Frame") then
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
local function drawHud()
	local prof = ClientState.profile
	Ui.clear(hud)
	Ui.list(hud, 4)
	local main = Instance.new("Frame")
	main.BackgroundColor3 = Color3.fromHex("#0f141e")
	main.BackgroundTransparency = 0.15
	main.AutomaticSize = Enum.AutomaticSize.XY
	main.Size = UDim2.fromOffset(0, 0)
	main.LayoutOrder = 1
	Ui.corner(main, 12)
	Ui.pad(main, 6, 12)
	Ui.list(main, 10, true)
	GlossText.render(main, { S("第"), P(tostring(prof.day or 1)), S("天") }, { ruby = false, hanSize = 16, wrap = false, ctx = "hud", count = false, onWord = api.onWord })
	Ui.text(main, Ui.clock(prof.clock or Config.DayStart), 16, C.text, true, false)
	Ui.text(main, Ui.money(prof.money or 0), 16, C.gold, true, false)
	Ui.text(main, string.format("★%.1f", prof.rating or 5), 14, C.gold, false, false)
	local lic = prof.licenseInfo or Config.Licenses[1]
	local b = Instance.new("Frame")
	b.BackgroundColor3 = Ui.LIC[lic.level] or Ui.LIC[0]
	b.AutomaticSize = Enum.AutomaticSize.XY
	b.Size = UDim2.fromOffset(0, 0)
	Ui.corner(b, 6)
	Ui.pad(b, 2, 6)
	GlossText.render(b, { S(lic.zh) }, { ruby = false, hanSize = 13, wrap = false, ctx = "hud", count = false, color = Color3.fromHex("#10141c") })
	b.LayoutOrder = Ui.nextOrder()
	b.Parent = main
	main.Parent = hud
	local o = prof.order
	local key = if o then o.phase elseif (prof.deliveriesToday or 0) >= (prof.ordersPerDay or 8) then "dayOver" else "none"
	local obj = Ui.text(hud, (if o then o.number .. "  " else "") .. (OBJ[key] or ""), 14, if o then C.accent else C.text, true, false)
	obj.BackgroundColor3 = Color3.fromHex("#0f141e")
	obj.BackgroundTransparency = 0.25
	Ui.pad(obj, 4, 10)
	Ui.corner(obj, 8)
	obj.LayoutOrder = 2
end

-- ---------- the order kiosk: build the cart yourself ----------
-- No checking and no feedback here: the customer finds out at the door (server-side verdict).
local function optButton(parent: Instance, segs: { any }, ctx: string, selected: boolean, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Text = ""
	b.AutoButtonColor = true
	b.AutomaticSize = Enum.AutomaticSize.XY
	b.Size = UDim2.fromOffset(0, 0)
	b.BackgroundColor3 = if selected then C.accent else C.card2
	b.LayoutOrder = Ui.nextOrder()
	Ui.corner(b, 8)
	Ui.pad(b, 6, 10)
	if selected then
		Ui.stroke(b, Color3.new(1, 1, 1), 2)
	end
	local f = GlossText.render(b, segs, { hanSize = 17, wrap = false, ctx = ctx, onWord = false, color = if selected then Color3.new(1, 1, 1) else C.text })
	f.Active = false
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
	local l = Ui.list(r, 6, true)
	l.Wraps = true
	r.Parent = parent
	return r
end

function Screens.kiosk(data: any)
	local ctx = GlossText.newView("kiosk:" .. data.order.id)
	local menu = data.menu
	local _panel, body, close = openModal("Kiosk", 760)
	local submitted = false
	local function cancel()
		if not submitted then
			api.act("closeKiosk")
		end
		close()
	end
	kicker(body, { S("點餐") }, "Order kiosk — enter the customer's order", ctx)
	title(body, data.branch, nil, ctx)

	-- the customer's slip, for reference (same as on the phone)
	local slipBox = Ui.box(body, C.paper, 6, 10)
	Ui.list(slipBox, 4)
	local sh = Ui.row(slipBox, 8)
	g(sh, { S("訂單") }, ctx, { theme = "light", ruby = false, hanSize = 14, wrap = false, color = C.ink })
	Ui.text(sh, data.order.number, 15, C.accent2, true, false)
	for _, l in data.order.lines do
		g(slipBox, l, ctx, { theme = "light", hanSize = 18, color = C.ink })
	end
	if data.order.opts then
		g(slipBox, data.order.opts, ctx, { theme = "light", hanSize = 17, color = C.ink })
	end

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
	local editorTitle = Ui.row(body, 8)
	g(editorTitle, { S("菜單") }, ctx, { hanSize = 18, wrap = false })
	Ui.text(editorTitle, "Menu — pick an item", 13, C.muted, false, false)
	local itemsRow = flowRow(body)
	local editor = Ui.box(body, C.card, 12, 12)
	Ui.list(editor, 8)
	editor.Visible = false
	local orderBox = Ui.box(body, C.card, 12, 12)
	Ui.list(orderBox, 8)
	local cartHead = Ui.row(body, 8)
	g(cartHead, { S("購物車") }, ctx, { hanSize = 18, wrap = false })
	Ui.text(cartHead, "Cart", 13, C.muted, false, false)
	local cartBox = Ui.box(body, C.card2, 12, 12)
	Ui.list(cartBox, 6)
	local actions = Ui.row(body, 10)

	local draft: any = nil
	local drawEditor, drawCart, drawItems, drawOrderOpts

	function drawItems()
		Ui.clear(itemsRow)
		local l = Ui.list(itemsRow, 6, true)
		l.Wraps = true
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
		Ui.list(editor, 8)
		if not draft then
			editor.Visible = false
			return
		end
		editor.Visible = true
		local it = itemById[draft.itemId]
		g(editor, it.name, ctx, { hanSize = 22 })
		for _, kind in menu.perLine do
			local list = menu.options[kind] or {}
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
		local qrow = Ui.row(editor, 10)
		g(qrow, { S("數量") }, ctx, { hanSize = 16, wrap = false })
		Ui.button(qrow, "−", "plain", function()
			draft.qty = math.max(1, draft.qty - 1)
			drawEditor()
		end)
		Ui.text(qrow, tostring(draft.qty), 22, C.text, true, false)
		Ui.button(qrow, "+", "plain", function()
			draft.qty = math.min(9, draft.qty + 1)
			drawEditor()
		end)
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
		Ui.list(orderBox, 8)
		orderBox.Visible = #menu.perOrder > 0
		for _, kind in menu.perOrder do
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
		Ui.clear(cartBox)
		Ui.list(cartBox, 6)
		if #cart.lines == 0 then
			Ui.text(cartBox, "Empty.", 13, C.muted)
		end
		for i, l in cart.lines do
			local r = Ui.row(cartBox, 8)
			local it = itemById[l.itemId]
			local segs = table.clone(it.name)
			for _, kind in menu.perLine do
				local o = optLabel[kind] and optLabel[kind][l.opts[kind] or ""]
				if o then
					table.insert(segs, P(" "))
					for _, s in o.label do
						table.insert(segs, s)
					end
				end
			end
			table.insert(segs, P(" ×" .. l.qty))
			local f = g(r, segs, ctx, { hanSize = 16 })
			f.Size = UDim2.new(1, -70, 0, 0)
			Ui.button(r, "刪除", "ghost", function()
				table.remove(cart.lines, i)
				drawCart()
			end)
		end
	end

	drawItems()
	drawEditor()
	drawOrderOpts()
	drawCart()
	Ui.button(actions, "取消  Cancel", "plain", cancel)
	Ui.button(actions, "下單  Place order", "primary", function()
		if submitted or #cart.lines == 0 then
			return
		end
		submitted = true
		local r = api.act("submitCart", cart)
		if not r or not r.ok then
			submitted = false
			return
		end
		close()
	end)
end

-- ---------- intercom + handoff + payout ----------
local function payout(p: any)
	local ctx = GlossText.newView("payout")
	local _panel, body, close = openModal("Payout", 520)
	local t = Ui.row(body, 8)
	g(t, { S("送達"), P("！") }, ctx, { hanSize = 30, wrap = false })
	Ui.text(t, "Delivered", 18, C.muted, true, false)
	local sub = Ui.row(body, 8)
	g(sub, p.restaurant, ctx, { hanSize = 16, wrap = false })
	Ui.text(sub, ("%s · %d:%02d"):format(p.number, p.pay.took // 60, p.pay.took % 60), 13, C.muted, false, false)
	Ui.text(body, string.rep("★", p.pay.stars) .. string.rep("☆", 5 - p.pay.stars), 32, C.gold, true)
	local tbl = Ui.box(body, C.card, 12, 12)
	Ui.list(tbl, 6)
	local function row(segs: { any }, en: string, val: string, color: Color3?)
		local r = Ui.box(tbl)
		local left = Ui.row(r, 6)
		left.Size = UDim2.new(1, -100, 0, 0)
		g(left, segs, ctx, { hanSize = 15, wrap = false })
		Ui.text(left, en, 12, C.muted, false, false)
		local v = Ui.text(r, val, 16, color or C.text, true, false)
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
	row({ S("總共") }, "Total", "NT$" .. pay.total, C.gold)
	g(body, { p.money }, ctx, { hanSize = 20 })
	Ui.button(body, "好  OK", "primary", close, 1)
end

function Screens.intercom(data: any)
	local ctx = GlossText.newView("intercom")
	local _panel, body, close = openModal("Intercom", 560)
	kicker(body, { S("對講機") }, "Intercom", ctx)
	local head = Ui.row(body, 8)
	local headZh = g(head, { S("幾樓"), P("？") }, ctx, { hanSize = 26, wrap = false })
	local headEn = Ui.text(head, "Which floor?", 16, C.muted, true, false)
	local addr = Ui.box(body, C.card, 12, 12)
	Ui.list(addr, 4)
	g(addr, { S("地址") }, ctx, { ruby = false, hanSize = 12, color = C.muted })
	g(addr, data.plate.address, ctx, { hanSize = 20 })
	local unit = Ui.box(body, Color3.fromHex("#3b4152"), 14, 14)
	Ui.list(unit, 10)
	-- the blue door plate: N號 + street
	local plate = Instance.new("Frame")
	plate.BackgroundColor3 = Color3.fromHex("#1f3f8f")
	plate.AutomaticSize = Enum.AutomaticSize.XY
	plate.Size = UDim2.fromOffset(0, 0)
	plate.LayoutOrder = Ui.nextOrder()
	Ui.corner(plate, 6)
	Ui.stroke(plate, Color3.new(1, 1, 1), 2)
	Ui.pad(plate, 6, 12)
	Ui.list(plate, 0, false, Enum.HorizontalAlignment.Center)
	local pn = Ui.row(plate, 2)
	pn.AutomaticSize = Enum.AutomaticSize.XY
	pn.Size = UDim2.fromOffset(0, 0)
	Ui.text(pn, tostring(data.plate.number), 30, Color3.new(1, 1, 1), true, false)
	g(pn, { S("號") }, ctx, { ruby = false, hanSize = 24, wrap = false, color = Color3.new(1, 1, 1) })
	g(plate, data.plate.street, ctx, { ruby = false, hanSize = 13, wrap = false, color = Color3.new(1, 1, 1) })
	plate.Parent = unit
	local speaker = Ui.box(unit, Color3.fromHex("#20242e"), 10, 10)
	Ui.list(speaker, 2)
	Ui.text(speaker, "…", 16, C.text)
	local function say(segs: { any }, en: string, kind: string)
		Ui.clear(speaker)
		Ui.list(speaker, 2)
		speaker.BackgroundColor3 = if kind == "ok" then Color3.fromHex("#1d4a33") else Color3.fromHex("#5a2124")
		g(speaker, segs, ctx, { hanSize = 20 })
		Ui.text(speaker, en, 13, C.text)
	end
	local grid = Ui.box(unit)
	local gl = Instance.new("UIGridLayout")
	gl.CellSize = UDim2.new(0.5, -5, 0, 48)
	gl.CellPadding = UDim2.fromOffset(10, 8)
	gl.SortOrder = Enum.SortOrder.LayoutOrder
	gl.Parent = grid
	local buttons: { TextButton } = {}
	local finished = false

	-- the customer opens the bag: their reaction (the verdict was decided on the server)
	local function showVerdict(res: any)
		close()
		local vctx = GlossText.newView("verdict")
		local _p2, vb, vclose = openModal("Verdict", 560)
		local ok = res.verdict == "none"
		kicker(vb, { S("客人") }, "The customer checks the bag", vctx)
		local bubble = Ui.box(vb, if ok then Color3.fromHex("#1d4a33") else Color3.fromHex("#5a2124"), 14, 14)
		Ui.list(bubble, 6)
		g(bubble, res.say, vctx, { hanSize = 24 })
		Ui.text(bubble, res.sayEn, 14, C.text)
		if not ok then
			Ui.text(vb, "Compare with the slip:", 13, C.muted)
			local sb = Ui.box(vb, C.paper, 6, 10)
			Ui.list(sb, 4)
			for _, l in res.slip.lines do
				g(sb, l, vctx, { theme = "light", hanSize = 17, color = C.ink })
			end
			if res.slip.opts then
				g(sb, res.slip.opts, vctx, { theme = "light", hanSize = 16, color = C.ink })
			end
		end
		Ui.button(vb, "好  OK", "primary", function()
			vclose()
			payout(res.payout)
		end, 1)
	end

	local function leave()
		if not finished then
			api.act("closeIntercom")
		end
		close()
	end
	Ui.button(body, "離開  Leave", "plain", leave)

	for _, f in data.floors do
		local b = Instance.new("TextButton")
		b.Name = "Floor_" .. f.id
		b.Text = ""
		b.AutoButtonColor = true
		b.BackgroundColor3 = if f.id == "B1" then Color3.fromHex("#4a4f5e") else Color3.fromHex("#d9dde6")
		Ui.corner(b, 10)
		local lab = GlossText.render(b, f.segs, { ruby = false, hanSize = 20, wrap = false, ctx = ctx, color = if f.id == "B1" then C.text else C.ink })
		lab.AnchorPoint = Vector2.new(0.5, 0.5)
		lab.Position = UDim2.fromScale(0.5, 0.5)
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
				b.AutoButtonColor = false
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
	local _panel, body, close = openModal("TestResult", 560)
	local pct = math.round(res.score * 100)
	Ui.text(body, pct .. "%", 54, if res.passed then C.good else C.bad, true)
	local r = Ui.row(body, 8)
	g(r, { S(if res.passed then (if res.practice then "好" else "通過") else "沒通過") }, ctx, { hanSize = 24, wrap = false })
	Ui.text(r, if res.practice then (if res.passed then "Practice: you would pass!" else "Practice: not yet (80% needed)") else (if res.passed then "Passed!" else "Not passed (80% needed)"), 15, C.muted, true, false)
	Ui.text(body, ("%d of %d correct"):format(res.correct, res.total), 14, C.muted)
	if res.newLevel then
		local b = Ui.box(body, Color3.fromHex("#1b2a4a"), 12, 12)
		Ui.list(b, 6)
		kicker(b, { S("執照"), P(" "), S("升級") }, "License upgraded", ctx)
		local lr = Ui.row(b, 8)
		g(lr, { S(res.newLevel.zh) }, ctx, { hanSize = 22, wrap = false })
		Ui.text(lr, ("%s · ×%s"):format(res.newLevel.en, tostring(res.newLevel.mult)), 15, C.gold, true, false)
		Ui.text(b, res.newLevel.perk, 12, C.muted)
		kicker(body, { S("鎖定") }, ("%d characters locked — no more readings for these (peek NT$%d)"):format(#res.lockedChars, Config.PeekCost), ctx)
		local grid = Ui.box(body)
		local gl = Instance.new("UIGridLayout")
		gl.CellSize = UDim2.fromOffset(34, 34)
		gl.CellPadding = UDim2.fromOffset(4, 4)
		gl.Parent = grid
		for _, c in res.lockedChars do
			local t = Ui.text(grid, c, 20, C.text, false, false)
			t.BackgroundTransparency = 0
			t.BackgroundColor3 = Color3.fromHex("#6b5a1e")
			t.TextXAlignment = Enum.TextXAlignment.Center
			Ui.corner(t, 5)
		end
	end
	if #res.wrong > 0 then
		kicker(body, { S("再試一次") }, "Review", ctx)
		for _, w in res.wrong do
			local row = Ui.box(body, C.card, 8, 8)
			Ui.list(row, 2)
			Ui.text(row, w.q, 16, C.text)
			Ui.text(row, "→ " .. tostring(w.a), 14, C.good, true)
		end
	end
	Ui.button(body, "好  OK", "primary", function()
		close()
		onDone()
	end, 1)
end

local function runTest(first: any, practice: boolean, tierId: number, onDone: () -> ())
	local ctx = GlossText.newView("test:" .. tierId)
	local _panel, body, close = openModal("Test", 600)
	local function show(it: any)
		Ui.clear(body)
		Ui.list(body, 12)
		local head = Ui.row(body, 8)
		g(head, { S(if practice then "練習" else "考試") }, ctx, { ruby = false, hanSize = 14, wrap = false, count = false, color = C.accent })
		Ui.text(head, ("T%d · %s   %d / %d"):format(tierId, if practice then "Practice" else "Test", it.index, it.total), 13, C.muted, true, false)
		Ui.progress(body, (it.index - 1) / it.total)
		local q = Ui.row(body, 6)
		if it.qZh then
			g(q, it.qZh, ctx, { hanSize = 16, wrap = false, count = false })
		end
		Ui.text(q, it.q, 14, C.muted, false, false)
		local pr = Ui.box(body, C.card, 12, 16)
		if it.type == "meaning_char" then
			Ui.text(pr, "“" .. it.promptEn .. "”", 26, C.text, true)
		else
			-- readings and tone colors are hidden during tests, and the prompt can't be tapped for a gloss
			g(pr, it.prompt, ctx, { ruby = false, hanSize = if it.type == "char_reading" then 64 else 28, count = false, onWord = false, color = C.text })
		end
		local opts = Ui.box(body)
		local zh = it.options[1] and it.options[1].zh ~= nil
		local gl = Instance.new("UIGridLayout")
		gl.CellSize = if zh then UDim2.new(0.5, -5, 0, 64) else UDim2.new(1, 0, 0, 48)
		gl.CellPadding = UDim2.fromOffset(10, 8)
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
		Ui.button(body, "離開 Quit", "ghost", function()
			api.act("testQuit")
			close()
			onDone()
		end)
	end
	show(first)
end

function Screens.center(data: any)
	local ctx = GlossText.newView("learning-center")
	local _panel, body, close = openModal("Center", 640)
	local function draw(d: any)
		Ui.clear(body)
		Ui.list(body, 12)
		kicker(body, { S("考試"), P(" · "), S("練習") }, "Tests · practice", ctx)
		local t = Ui.row(body, 10)
		g(t, { S("城南華語中心") }, ctx, { hanSize = 24, wrap = false })
		Ui.text(t, ("%s ×%s"):format(d.licEn, tostring(d.mult)), 14, C.gold, true, false)
		Ui.text(body, ("Pass a tier test (80%%+) to lock its characters: readings disappear in the game (peek costs NT$%d) and your license goes up — higher pay. Practice is free and never locks anything."):format(Config.PeekCost), 13, C.muted)
		for _, tier in d.tiers do
			local card = Ui.box(body, if tier.passed then Color3.fromHex("#2a2717") elseif tier.eligible then Color3.fromHex("#183a2a") else C.card, 12, 12)
			Ui.list(card, 6)
			local hr = Ui.row(card, 6)
			Ui.text(hr, "T" .. tier.id, 15, C.accent, true, false)
			g(hr, tier.name, ctx, { hanSize = 16, wrap = false })
			Ui.text(hr, tier.nameEn, 12, C.muted, false, false)
			Ui.progress(card, tier.pct, 0.75)
			Ui.text(card, ("%d of %d characters seen 2+ times%s — %s"):format(tier.ready, tier.total, if not tier.eligible and not tier.passed then " (keep delivering to see more)" else "", if tier.passed then "已通過 passed" elseif tier.eligible then "Ready" else ("%d%% / 75%%"):format(math.round(tier.pct * 100))), 12, C.muted)
			local br = Ui.row(card, 8)
			local canTest = tier.eligible and not tier.passed and d.money >= d.fee
			local tb = Ui.button(br, ("考試 Test NT$%d"):format(d.fee), if canTest then "primary" else "plain", function()
				if not canTest then
					return
				end
				local r = api.act("testStart", tier.id, false)
				if r and r.ok then
					close()
					runTest(r.item, false, tier.id, function()
						local c = api.act("center")
						if c and c.ok then
							Screens.center(c.center)
						end
					end)
				end
			end)
			tb.Name = "Test" .. tier.id
			tb.TextTransparency = if canTest then 0 else 0.5
			local pb = Ui.button(br, "練習 Practice (free)", "plain", function()
				local r = api.act("testStart", tier.id, true)
				if r and r.ok then
					close()
					runTest(r.item, true, tier.id, function()
						local c = api.act("center")
						if c and c.ok then
							Screens.center(c.center)
						end
					end)
				end
			end)
			pb.Name = "Practice" .. tier.id
		end
		Ui.button(body, "離開  Leave", "plain", close)
	end
	draw(data)
end

-- ---------- sleep ----------
function Screens.confirmSleep(data: any)
	local ctx = GlossText.newView("confirm")
	local _panel, body, close = openModal("Sleep", 440)
	g(body, { S("睡覺"), P("？") }, ctx, { hanSize = 30 })
	Ui.text(body, ("End day %d and sleep. Rent %s is paid tonight."):format(data.day, Ui.money(data.rent)), 15, C.text)
	local r = Ui.row(body, 10)
	Ui.button(r, "取消 Cancel", "plain", close)
	Ui.button(r, "確定 Sleep", "primary", function()
		local res = api.act("sleep")
		close()
		if res and res.ok then
			local s = res.summary
			local c2 = GlossText.newView("daycard")
			local _p2, b2, close2 = openModal("DayCard", 440)
			g(b2, { S("晚安") }, c2, { hanSize = 34 })
			Ui.text(b2, ("Day %d: %d deliveries, earned %s. Rent −%s."):format(s.day, s.deliveries, Ui.money(s.earned), Ui.money(s.rent)), 15, C.text)
			Ui.text(b2, "Balance " .. Ui.money(s.money), 18, C.gold, true)
			g(b2, { S("早安"), P("！"), S("第"), P(tostring(s.day + 1)), S("天") }, c2, { hanSize = 24 })
			Ui.button(b2, "好  OK", "primary", close2, 1)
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
	layer.BackgroundColor3 = Color3.new(0, 0, 0)
	layer.BackgroundTransparency = 0.45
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
	local tl = Ui.list(toasts, 6)
	tl.VerticalAlignment = Enum.VerticalAlignment.Bottom
	toasts.Parent = gui

	drawHud()
	ClientState.onChanged(drawHud)
end

return Screens
