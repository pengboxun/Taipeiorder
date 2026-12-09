--!strict
-- Turn-by-turn banner at the top of the screen while an order is active (like a phone in a handlebar
-- mount): the next step in glossed Chinese with the distance counting down, and metres left.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Navigation = require(Shared.Navigation)
local Seg = require(Shared.Seg)
local GlossText = require(script.Parent.GlossText)
local NavClient = require(script.Parent.NavClient)
local Ui = require(script.Parent.Ui)

local NavBar = {}

local ICON = { start = "↑", straight = "↑", left = "↰", right = "↱", uturn = "↶", arrive = "◎" }

function NavBar.mount(parent: ScreenGui, onWord: (any) -> (), hidden: () -> boolean)
	local bar = Instance.new("Frame")
	bar.Name = "NavBar"
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0, 8)
	bar.Size = UDim2.new(0.62, 0, 0, 0)
	bar.AutomaticSize = Enum.AutomaticSize.Y
	bar.BackgroundColor3 = Color3.fromHex("#1a73e8")
	bar.Visible = false
	Ui.corner(bar, 14)
	Ui.pad(bar, 8, 12)
	local lim = Instance.new("UISizeConstraint")
	lim.MaxSize = Vector2.new(560, 400)
	lim.MinSize = Vector2.new(260, 0)
	lim.Parent = bar
	bar.Parent = parent

	local ctx = GlossText.newView("navbar")
	local lastStep = ""

	local function draw()
		local st = NavClient.state
		if not st.active or not st.steps then
			bar.Visible = false
			return
		end
		bar.Visible = not hidden()
		Ui.clear(bar)
		local row = Ui.row(bar, 10)
		row.Size = UDim2.new(1, 0, 0, 0)
		local icon = Ui.text(row, "", 30, Color3.new(1, 1, 1), true, false)
		local steps = st.steps :: { any }
		local cur = steps[st.stepIndex]
		icon.Text = if st.indoors then "⌂" else (ICON[cur.turn] or "↑")
		local right = Ui.box(row)
		right.Size = UDim2.new(1, -46, 0, 0)
		Ui.list(right, 2)
		-- a new step is a new thing to read: count it as a fresh view for the seen-character tally
		local key = tostring(st.targetKind) .. st.stepIndex
		if key ~= lastStep then
			lastStep = key
			ctx = GlossText.newView("navbar:" .. key)
		end
		local segs = if st.indoors then { Seg.S("出門") } else Navigation.stepSegs(cur, if cur.turn == "arrive" then nil else NavClient.shownDistance())
		local f = GlossText.render(right, segs, { hanSize = 20, ctx = ctx, color = Color3.new(1, 1, 1), onWord = onWord })
		f.LayoutOrder = 1
		local sub = Ui.text(right, ("%s · %d m"):format(if st.targetKind == "restaurant" then "餐廳 restaurant" else "客人 customer", math.floor(st.left + 0.5)), 12, Color3.fromHex("#dbe8ff"), false, false)
		sub.LayoutOrder = 2
	end

	NavClient.onChanged(draw)
	task.spawn(function()
		while bar.Parent do
			task.wait(0.3)
			local st = NavClient.state
			bar.Visible = st.active and st.steps ~= nil and not hidden()
		end
	end)
	return {
		refresh = draw,
	}
end

return NavBar
