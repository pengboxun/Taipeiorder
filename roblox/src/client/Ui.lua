--!strict
-- Small UI construction kit: colors, frames, labels, buttons, stacks. Everything in the phone and the
-- screens is built from these so the look stays consistent: Taipei at night — ink-navy surfaces with
-- soft light strokes, generous rounding, the 飯到了 orange for primary actions, gold for money.

local TweenService = game:GetService("TweenService")

local Ui = {}

Ui.C = {
	bg = Color3.fromHex("#0f141e"),
	panel = Color3.fromHex("#131a27"),
	card = Color3.fromHex("#1b2333"),
	card2 = Color3.fromHex("#252f44"),
	line = Color3.fromHex("#2f3a50"),
	text = Color3.fromHex("#eef1f6"),
	muted = Color3.fromHex("#8d97a8"),
	accent = Color3.fromHex("#ff6a2b"),
	accent2 = Color3.fromHex("#e2361a"),
	good = Color3.fromHex("#3fbf7f"),
	bad = Color3.fromHex("#e5484d"),
	gold = Color3.fromHex("#f2c14e"),
	paper = Color3.fromHex("#fffdf7"),
	ink = Color3.fromHex("#1d2430"),
	-- added for the polish pass (new keys only)
	edge = Color3.fromHex("#ffffff"), -- soft strokes: use with Ui.edge()
	shadow = Color3.fromHex("#03050a"),
	okBg = Color3.fromHex("#173a2a"),
	badBg = Color3.fromHex("#45191c"),
	warnBg = Color3.fromHex("#43361a"),
	blue = Color3.fromHex("#1a73e8"),
}

-- Spacing scale.
Ui.S = { xs = 6, sm = 10, md = 14, lg = 20 }

Ui.LIC = {
	[0] = Color3.fromHex("#6b7689"),
	Color3.fromHex("#c98a4b"),
	Color3.fromHex("#c3ccd8"),
	Color3.fromHex("#f0c24a"),
	Color3.fromHex("#7fdcef"),
}

local QUICK = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

function Ui.corner(p: Instance, r: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 10)
	c.Parent = p
end

function Ui.pad(p: Instance, t: number, r: number?, b: number?, l: number?)
	local u = Instance.new("UIPadding")
	u.PaddingTop = UDim.new(0, t)
	u.PaddingRight = UDim.new(0, r or t)
	u.PaddingBottom = UDim.new(0, b or t)
	u.PaddingLeft = UDim.new(0, l or r or t)
	u.Parent = p
end

function Ui.stroke(p: Instance, color: Color3, th: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = th or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = p
	return s
end

-- Soft 1px light edge (the "glass" border on dark cards).
function Ui.edge(p: Instance, transparency: number?): UIStroke
	local s = Ui.stroke(p, Ui.C.edge, 1)
	s.Transparency = transparency or 0.9
	return s
end

-- Gentle top-to-bottom sheen (lighter top). `amount` 0..1 darkens the bottom.
function Ui.sheen(p: Instance, amount: number?): UIGradient
	local g = Instance.new("UIGradient")
	local a = 1 - (amount or 0.14)
	g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(a, a, a))
	g.Rotation = 90
	g.Parent = p
	return g
end

-- Vertical (or horizontal) list layout.
function Ui.list(p: Instance, gap: number?, horizontal: boolean?, align: Enum.HorizontalAlignment?): UIListLayout
	local l = Instance.new("UIListLayout")
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Padding = UDim.new(0, gap or 8)
	if horizontal then
		l.FillDirection = Enum.FillDirection.Horizontal
		l.VerticalAlignment = Enum.VerticalAlignment.Center
	end
	if align then
		l.HorizontalAlignment = align
	end
	l.Parent = p
	return l
end

local orderSeq = 0
function Ui.nextOrder(): number
	orderSeq += 1
	return orderSeq
end

-- Auto-height full-width box.
function Ui.box(parent: Instance, color: Color3?, radius: number?, padding: number?): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = color or Ui.C.card
	f.BackgroundTransparency = if color then 0 else 1
	f.BorderSizePixel = 0
	f.AutomaticSize = Enum.AutomaticSize.Y
	f.Size = UDim2.new(1, 0, 0, 0)
	f.LayoutOrder = Ui.nextOrder()
	if color then
		Ui.corner(f, radius or 12)
	end
	if padding then
		Ui.pad(f, padding)
	end
	f.Parent = parent
	return f
end

-- A raised card: box + soft edge + sheen. Same arguments as Ui.box.
function Ui.card(parent: Instance, color: Color3?, radius: number?, padding: number?): Frame
	local f = Ui.box(parent, color or Ui.C.card, radius or 14, padding or Ui.S.md)
	Ui.edge(f)
	Ui.sheen(f, 0.1)
	return f
end

-- Horizontal row (auto height).
function Ui.row(parent: Instance, gap: number?): Frame
	local f = Ui.box(parent)
	Ui.list(f, gap or 8, true)
	return f
end

function Ui.text(parent: Instance?, t: string, size: number?, color: Color3?, bold: boolean?, wrap: boolean?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	l.TextSize = size or 14
	l.TextColor3 = color or Ui.C.text
	l.Text = t
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.LayoutOrder = Ui.nextOrder()
	if wrap ~= false then
		l.TextWrapped = true
		l.AutomaticSize = Enum.AutomaticSize.Y
		l.Size = UDim2.new(1, 0, 0, 0)
	else
		l.AutomaticSize = Enum.AutomaticSize.XY
		l.Size = UDim2.fromOffset(0, 0)
	end
	if parent then
		l.Parent = parent
	end
	return l
end

-- Small rounded label ("chip"/"pill"), auto-sized.
function Ui.chip(parent: Instance?, t: string, bg: Color3, fg: Color3?, size: number?): TextLabel
	local l = Ui.text(parent, t, size or 12, fg or Color3.new(1, 1, 1), true, false)
	l.BackgroundTransparency = 0
	l.BackgroundColor3 = bg
	Ui.corner(l, 999)
	Ui.pad(l, 3, 9)
	return l
end

-- Hover and press feedback for any button (also raw TextButtons built elsewhere): the edge
-- brightens on hover and the button shrinks a little on press. Doesn't touch BackgroundColor3, so
-- callers can recolor freely.
function Ui.press(b: GuiButton)
	b.AutoButtonColor = false
	local scale = b:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = b
	local e = b:FindFirstChildOfClass("UIStroke")
	if not e then
		local made = Ui.stroke(b, Color3.new(1, 1, 1), 1)
		made.Transparency = 1
		e = made
	end
	assert(e)
	local base = e.Transparency
	local hot = math.max(0, base - 0.35)
	local hovering = false
	local function set(t: number, sc: number)
		TweenService:Create(e, QUICK, { Transparency = t }):Play()
		TweenService:Create(scale, QUICK, { Scale = sc }):Play()
	end
	b.MouseEnter:Connect(function()
		hovering = true
		if b.Active then
			set(hot, 1)
		end
	end)
	b.MouseLeave:Connect(function()
		hovering = false
		set(base, 1)
	end)
	b.MouseButton1Down:Connect(function()
		if b.Active then
			set(hot, 0.96)
		end
	end)
	local function up()
		set(if hovering then hot else base, 1)
	end
	b.MouseButton1Up:Connect(up)
	b.Activated:Connect(up)
end

export type ButtonStyle = "primary" | "ghost" | "plain" | "good" | "bad"

function Ui.button(parent: Instance?, t: string, style: ButtonStyle?, onClick: (() -> ())?, width: number?): TextButton
	local b = Instance.new("TextButton")
	b.Font = Enum.Font.GothamBold
	b.TextSize = 15
	b.Text = t
	b.LayoutOrder = Ui.nextOrder()
	local st = style or "plain"
	b.BackgroundColor3 = if st == "primary" then Ui.C.accent
		elseif st == "good" then Ui.C.good
		elseif st == "bad" then Ui.C.bad
		else Ui.C.card2
	b.BackgroundTransparency = if st == "ghost" then 1 else 0
	b.TextColor3 = if st == "ghost" then Ui.C.accent else Color3.new(1, 1, 1)
	if width then
		b.Size = UDim2.new(if width <= 1 then width else 0, if width > 1 then width else 0, 0, 44)
	else
		b.AutomaticSize = Enum.AutomaticSize.X
		b.Size = UDim2.fromOffset(0, 44)
		Ui.pad(b, 0, 16, 0, 16)
	end
	Ui.corner(b, 12)
	if st == "ghost" then
		local s = Ui.stroke(b, Ui.C.accent, 1)
		s.Transparency = 0.55
	elseif st == "plain" then
		Ui.edge(b, 0.88)
		Ui.sheen(b, 0.12)
	else
		Ui.sheen(b, 0.18)
		local s = Ui.stroke(b, Color3.new(1, 1, 1), 1)
		s.Transparency = 0.8
	end
	Ui.press(b)
	if onClick then
		b.Activated:Connect(onClick)
	end
	if parent then
		b.Parent = parent
	end
	return b
end

-- Scrolling column that grows with its content.
function Ui.scroll(parent: Instance, gap: number?): ScrollingFrame
	local s = Instance.new("ScrollingFrame")
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.ScrollBarThickness = 4
	s.ScrollBarImageColor3 = Color3.fromHex("#4a5670")
	s.ScrollBarImageTransparency = 0.2
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.CanvasSize = UDim2.new()
	s.ScrollingDirection = Enum.ScrollingDirection.Y
	s.Size = UDim2.fromScale(1, 1)
	Ui.list(s, gap or 10)
	s.Parent = parent
	return s
end

function Ui.clear(f: Instance)
	for _, c in f:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

-- Thin progress bar with an optional mark (e.g. 75%).
function Ui.progress(parent: Instance, pct: number, mark: number?): Frame
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = Ui.C.line
	bar.BorderSizePixel = 0
	bar.Size = UDim2.new(1, 0, 0, 8)
	bar.LayoutOrder = Ui.nextOrder()
	Ui.corner(bar, 4)
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = if pct >= (mark or 2) then Ui.C.good else Ui.C.accent
	fill.BorderSizePixel = 0
	fill.Size = UDim2.new(math.clamp(pct, 0, 1), 0, 1, 0)
	Ui.corner(fill, 4)
	Ui.sheen(fill, 0.2)
	fill.Parent = bar
	if mark then
		local m = Instance.new("Frame")
		m.BackgroundColor3 = Ui.C.text
		m.BorderSizePixel = 0
		m.Size = UDim2.new(0, 2, 1, 4)
		m.Position = UDim2.new(mark, -1, 0, -2)
		m.Parent = bar
	end
	bar.Parent = parent
	return bar
end

-- Drop shadow for a freely positioned element (not one inside a layout: the shadow is a sibling
-- that follows the target's absolute rect and visibility, drawn just under it).
function Ui.shadow(target: GuiObject, offset: number?, transparency: number?, radius: number?): Frame
	local parent = target.Parent :: GuiBase2d
	local sh = Instance.new("Frame")
	sh.Name = target.Name .. "Shadow"
	sh.BackgroundColor3 = Ui.C.shadow
	sh.BackgroundTransparency = transparency or 0.5
	sh.BorderSizePixel = 0
	sh.ZIndex = target.ZIndex - 1
	sh.Active = false
	Ui.corner(sh, radius or 16)
	local off = offset or 6
	local function sync()
		if not sh.Parent or not target.Parent then
			return
		end
		local p = target.Parent :: GuiBase2d
		local ap = target.AbsolutePosition - p.AbsolutePosition
		sh.Position = UDim2.fromOffset(ap.X, ap.Y + off)
		sh.Size = UDim2.fromOffset(target.AbsoluteSize.X, target.AbsoluteSize.Y)
		sh.Visible = target.Visible
	end
	target:GetPropertyChangedSignal("AbsolutePosition"):Connect(sync)
	target:GetPropertyChangedSignal("AbsoluteSize"):Connect(sync)
	target:GetPropertyChangedSignal("Visible"):Connect(sync)
	target.Destroying:Connect(function()
		sh:Destroy()
	end)
	sh.Parent = parent
	sync()
	task.defer(sync)
	return sh
end

-- Entrance: a quick scale-up from `from` (default 0.94) with a little overshoot.
function Ui.popIn(f: GuiObject, from: number?, time: number?)
	local s = f:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	s.Scale = from or 0.94
	s.Parent = f
	TweenService:Create(s, TweenInfo.new(time or 0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- Tween helper (fire and forget).
function Ui.tween(obj: Instance, props: { [string]: any }, time: number?, style: Enum.EasingStyle?): Tween
	local t = TweenService:Create(obj, TweenInfo.new(time or 0.18, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

-- Thin horizontal divider.
function Ui.divider(parent: Instance, color: Color3?, transparency: number?): Frame
	local d = Instance.new("Frame")
	d.BackgroundColor3 = color or Ui.C.edge
	d.BackgroundTransparency = transparency or 0.9
	d.BorderSizePixel = 0
	d.Size = UDim2.new(1, 0, 0, 1)
	d.LayoutOrder = Ui.nextOrder()
	d.Parent = parent
	return d
end

function Ui.money(n: number): string
	local s = tostring(math.abs(math.round(n)))
	local out = string.reverse((string.gsub(string.reverse(s), "(%d%d%d)", "%1,")))
	if string.sub(out, 1, 1) == "," then
		out = string.sub(out, 2)
	end
	return "NT$" .. out
end

function Ui.clock(m: number): string
	local mm = math.floor(m) % (24 * 60)
	return string.format("%02d:%02d", mm // 60, mm % 60)
end

return Ui
