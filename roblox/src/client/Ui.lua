--!strict
-- Small UI construction kit: colors, frames, labels, buttons, stacks. Everything in the phone and the
-- screens is built from these so the look stays consistent (dark panels, 飯到了 orange accents).

local Ui = {}

Ui.C = {
	bg = Color3.fromHex("#0f141e"),
	panel = Color3.fromHex("#151c29"),
	card = Color3.fromHex("#1e2636"),
	card2 = Color3.fromHex("#263045"),
	line = Color3.fromHex("#2f3a50"),
	text = Color3.fromHex("#e9edf3"),
	muted = Color3.fromHex("#8d97a8"),
	accent = Color3.fromHex("#ff6a2b"),
	accent2 = Color3.fromHex("#e2361a"),
	good = Color3.fromHex("#3fbf7f"),
	bad = Color3.fromHex("#e5484d"),
	gold = Color3.fromHex("#f2c14e"),
	paper = Color3.fromHex("#fffdf7"),
	ink = Color3.fromHex("#1d2430"),
}

Ui.LIC = {
	[0] = Color3.fromHex("#6b7689"),
	Color3.fromHex("#b87333"),
	Color3.fromHex("#aeb8c6"),
	Color3.fromHex("#e0b13a"),
	Color3.fromHex("#6fd3e8"),
}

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

function Ui.stroke(p: Instance, color: Color3, th: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = th or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = p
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

export type ButtonStyle = "primary" | "ghost" | "plain" | "good" | "bad"

function Ui.button(parent: Instance?, t: string, style: ButtonStyle?, onClick: (() -> ())?, width: number?): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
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
		b.Size = UDim2.new(if width <= 1 then width else 0, if width > 1 then width else 0, 0, 40)
	else
		b.AutomaticSize = Enum.AutomaticSize.X
		b.Size = UDim2.fromOffset(0, 40)
		Ui.pad(b, 0, 14, 0, 14)
	end
	Ui.corner(b, 10)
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
	s.ScrollBarThickness = 5
	s.ScrollBarImageColor3 = Ui.C.line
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

-- Thin progress bar with a 75% mark.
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
