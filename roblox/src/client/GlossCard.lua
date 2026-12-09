--!strict
-- Bottom sheet that explains one tapped word: word reading + meaning, then each character.
-- Locked (passed) characters show "???" and a Peek button that costs NT$5.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local ClientState = require(script.Parent.ClientState)
local Ui = require(script.Parent.Ui)

local GlossCard = {}

local card: Frame? = nil
local body: Frame? = nil

local function text(parent: Instance, t: string, size: number, color: Color3, font: Enum.Font?, order: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.Size = UDim2.new(1, 0, 0, 0)
	l.TextWrapped = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Font = font or Enum.Font.Gotham
	l.TextSize = size
	l.TextColor3 = color
	l.Text = t
	l.LayoutOrder = order
	l.Parent = parent
	return l
end

function GlossCard.mount(gui: ScreenGui)
	local f = Instance.new("Frame")
	f.Name = "GlossCard"
	f.AnchorPoint = Vector2.new(0.5, 1)
	f.Position = UDim2.new(0.5, 0, 1, -12)
	f.Size = UDim2.new(0.92, 0, 0, 0)
	f.AutomaticSize = Enum.AutomaticSize.Y
	f.BackgroundColor3 = Color3.fromHex("#fffdf7")
	f.Visible = false
	f.ZIndex = 50
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 18)
	corner.Parent = f
	local edge = Instance.new("UIStroke")
	edge.Color = Color3.fromHex("#1d2430")
	edge.Transparency = 0.88
	edge.Parent = f
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 16), UDim.new(0, 16)
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 18), UDim.new(0, 18)
	pad.Parent = f
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(520, 600)
	limit.Parent = f

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = f
	f.Parent = gui
	Ui.shadow(f, 6, 0.5, 18)
	card = f
	body = f
end

local function show(seg: any)
	local f = card :: Frame
	for _, c in f:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local ink = Color3.fromHex("#1d2230")
	local dim = Color3.fromHex("#5c6573")
	local mode = ClientState.mode

	local anyLocked = false
	for _, ch in seg.chars do
		if ClientState.isLocked(ch.c) then
			anyLocked = true
		end
	end

	local readingLine = if anyLocked then "???" elseif mode == "zhuyin" then seg.zy else seg.py
	text(f, seg.w .. "   " .. (readingLine or ""), 26, ink, Enum.Font.GothamBold, 1)
	text(f, seg.en or "", 16, dim, nil, 2)

	local n = 3
	for _, ch in seg.chars do
		local locked = ClientState.isLocked(ch.c)
		local row = Instance.new("Frame")
		row.BackgroundTransparency = 1
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.Size = UDim2.new(1, 0, 0, 0)
		row.LayoutOrder = n
		n += 1
		local rl = Instance.new("UIListLayout")
		rl.FillDirection = Enum.FillDirection.Horizontal
		rl.Padding = UDim.new(0, 10)
		rl.VerticalAlignment = Enum.VerticalAlignment.Center
		rl.SortOrder = Enum.SortOrder.LayoutOrder -- default sorts by Name, which put the Peek button first
		rl.Parent = row

		local reading = if locked then "???" elseif mode == "zhuyin" then ch.zy else ch.py
		local t = text(row, ch.c .. "  " .. (reading or "") .. "  " .. (ch.en or ""), 16, ink, nil, 1)
		t.Size = UDim2.new(1, -90, 0, 0)

		if locked then
			local b = Instance.new("TextButton")
			b.Size = UDim2.fromOffset(84, 34)
			b.BackgroundColor3 = Color3.fromHex("#ffb020")
			b.Font = Enum.Font.GothamBold
			b.TextSize = 14
			b.TextColor3 = ink
			b.Text = ("Peek NT$%d"):format(Config.PeekCost)
			b.LayoutOrder = 2
			local bc = Instance.new("UICorner")
			bc.CornerRadius = UDim.new(0, 10)
			bc.Parent = b
			Ui.press(b)
			b.Activated:Connect(function()
				local ok = Remotes.Peek:InvokeServer(ch.c)
				if ok then
					ClientState.profile.peeked[ch.c] = true
					ClientState.refresh()
					show(seg)
				else
					b.Text = "Not enough NT$"
				end
			end)
			b.Parent = row
		end
		row.Parent = f
	end

	local close = Instance.new("TextButton")
	close.Size = UDim2.new(1, 0, 0, 44)
	close.BackgroundColor3 = Color3.fromHex("#e8ebf2")
	close.Font = Enum.Font.GothamBold
	close.TextSize = 15
	close.TextColor3 = ink
	close.Text = "Close"
	close.LayoutOrder = 100
	local cc = Instance.new("UICorner")
	cc.CornerRadius = UDim.new(0, 12)
	cc.Parent = close
	Ui.press(close)
	close.Activated:Connect(function()
		f.Visible = false
	end)
	close.Parent = f

	f.Visible = true
	Ui.popIn(f, 0.96, 0.16)
end

GlossCard.show = show
function GlossCard.hide()
	if card then
		(card :: Frame).Visible = false
	end
end
return GlossCard
