--!strict
-- PROTOTYPE SCREEN: proves the riskiest piece (Chinese text with stacked readings on a phone-sized UI).
-- It shows a drink menu, a delivery address and a phrase, all tappable. Replace with the real phone app later.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local ClientState = require(script.Parent.ClientState)
local GlossText = require(script.Parent.GlossText)
local GlossCard = require(script.Parent.GlossCard)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "TaipeiOrderUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = playerGui

-- ---------- phone frame ----------
local phone = Instance.new("Frame")
phone.AnchorPoint = Vector2.new(0.5, 0.5)
phone.Position = UDim2.fromScale(0.5, 0.5)
phone.Size = UDim2.new(0.92, 0, 0.92, 0) -- most of the screen, like the web version
phone.BackgroundColor3 = Color3.fromHex("#141a26")
local pc = Instance.new("UICorner")
pc.CornerRadius = UDim.new(0, 22)
pc.Parent = phone
local psz = Instance.new("UISizeConstraint")
psz.MaxSize = Vector2.new(640, 1200)
psz.Parent = phone
phone.Parent = gui

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 56)
header.BackgroundColor3 = Color3.fromHex("#ff6a3d")
local hc = Instance.new("UICorner")
hc.CornerRadius = UDim.new(0, 22)
hc.Parent = header
header.Parent = phone

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Size = UDim2.new(0.5, 0, 1, 0)
title.Position = UDim2.fromOffset(14, 0)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Font = Enum.Font.GothamBold
title.TextSize = 22
title.TextColor3 = Color3.new(1, 1, 1)
title.Text = "飯到了"
title.Parent = header

local wallet = Instance.new("TextLabel")
wallet.BackgroundTransparency = 1
wallet.Size = UDim2.new(0.3, 0, 1, 0)
wallet.Position = UDim2.new(0.5, 0, 0, 0)
wallet.TextXAlignment = Enum.TextXAlignment.Right
wallet.Font = Enum.Font.GothamBold
wallet.TextSize = 16
wallet.TextColor3 = Color3.new(1, 1, 1)
wallet.Text = "NT$0"
wallet.Parent = header

local function modeButton(text: string, mode: string, x: number)
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(44, 30)
	b.Position = UDim2.new(1, -x, 0.5, -15)
	b.BackgroundColor3 = Color3.fromHex("#ffffff")
	b.BackgroundTransparency = 0.6
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = text
	local c = Instance.new("UICorner")
	c.Parent = b
	b.Activated:Connect(function()
		ClientState.setMode(mode)
	end)
	b.Parent = header
end
modeButton("PY", "pinyin", 150)
modeButton("ㄅㄆ", "zhuyin", 100)
modeButton("off", "off", 50)

-- ---------- scrolling content ----------
local scroll = Instance.new("ScrollingFrame")
scroll.Position = UDim2.fromOffset(0, 64)
scroll.Size = UDim2.new(1, 0, 1, -64)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 6
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.CanvasSize = UDim2.new()
scroll.Parent = phone
local sl = Instance.new("UIListLayout")
sl.Padding = UDim.new(0, 14)
sl.SortOrder = Enum.SortOrder.LayoutOrder
sl.Parent = scroll
local sp = Instance.new("UIPadding")
sp.PaddingLeft, sp.PaddingRight = UDim.new(0, 14), UDim.new(0, 14)
sp.PaddingTop, sp.PaddingBottom = UDim.new(0, 8), UDim.new(0, 140)
sp.Parent = scroll

local order = 0
local function nextOrder(): number
	order += 1
	return order
end

local function heading(t: string)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, 22)
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Font = Enum.Font.GothamBold
	l.TextSize = 14
	l.TextColor3 = Color3.fromHex("#8d97a8")
	l.Text = t
	l.LayoutOrder = nextOrder()
	l.Parent = scroll
end

local function card(): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = Color3.fromHex("#1e2636")
	f.AutomaticSize = Enum.AutomaticSize.Y
	f.Size = UDim2.new(1, 0, 0, 0)
	f.LayoutOrder = nextOrder()
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 12)
	c.Parent = f
	local p = Instance.new("UIPadding")
	p.PaddingTop, p.PaddingBottom = UDim.new(0, 10), UDim.new(0, 10)
	p.PaddingLeft, p.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
	p.Parent = f
	f.Parent = scroll
	return f
end

local function onWord(seg: any)
	if seg.chars then
		GlossCard.show(seg)
	end
end

GlossCard.mount(gui)

-- ---------- sample content from the real data ----------
local menu = Data.load("menu")
local restaurants = Data.load("restaurants").restaurants
local addresses = Data.load("addresses").addresses

heading("DELIVERY ADDRESS")
GlossText.render(card(), addresses[1].segs, { theme = "dark", onWord = onWord })

heading("MILKSHACK — 鮮奶小屋")
local count = 0
for _, section in menu.sections do
	for _, item in section.items do
		if count >= 10 then
			break
		end
		count += 1
		local c = card()
		GlossText.render(c, item.name, { theme = "dark", hanSize = 24, onWord = onWord })
	end
end

heading("PHRASE")
GlossText.render(card(), menu.phrases[1].zh, { theme = "dark", onWord = onWord })

-- ---------- wallet binding ----------
local function refreshWallet()
	wallet.Text = ("NT$%d"):format(ClientState.profile.money or 0)
end
ClientState.onChanged(refreshWallet)
ClientState.refresh()
refreshWallet()
