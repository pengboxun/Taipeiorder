--!strict
-- Turn-by-turn banner at the top of the screen while an order is active (like a phone in a handlebar
-- mount, styled after a maps app): a turn tile on the left (big arrow + distance), the step in glossed
-- Chinese on the right, and where you're headed with metres left underneath.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Navigation = require(Shared.Navigation)
local Seg = require(Shared.Seg)
local GlossText = require(script.Parent.GlossText)
local ClientState = require(script.Parent.ClientState)
local NavClient = require(script.Parent.NavClient)
local Ui = require(script.Parent.Ui)

local NavBar = {}

local ICON = { start = "↑", straight = "↑", left = "←", right = "→", uturn = "↓", arrive = "到" }
local BLUE = Color3.fromHex("#1a73e8")
local BLUE_DARK = Color3.fromHex("#0b57c2")

function NavBar.mount(parent: ScreenGui, onWord: (any) -> (), hidden: () -> boolean)
	local bar = Instance.new("Frame")
	bar.Name = "NavBar"
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 60, 0, 8) -- nudged right so it clears the HUD pill (top-left)
	bar.Size = UDim2.new(0.5, 0, 0, 0)
	bar.AutomaticSize = Enum.AutomaticSize.Y
	bar.BackgroundColor3 = BLUE
	bar.Visible = false
	bar.ZIndex = 5
	Ui.corner(bar, 18)
	Ui.sheen(bar, 0.16)
	local edge = Ui.stroke(bar, Color3.new(1, 1, 1), 1)
	edge.Transparency = 0.78
	Ui.pad(bar, 8, 14, 8, 8)
	local lim = Instance.new("UISizeConstraint")
	lim.MaxSize = Vector2.new(520, 400)
	lim.MinSize = Vector2.new(280, 0)
	lim.Parent = bar
	local layout = Ui.list(bar, 12, true)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	bar.Parent = parent
	Ui.shadow(bar, 6, 0.55, 20)

	local ctx = GlossText.newView("navbar")
	local lastStep = ""
	local shownOnce = false

	local function draw()
		local st = NavClient.state
		if not st.active or not st.steps then
			bar.Visible = false
			return
		end
		bar.Visible = not hidden()
		Ui.clear(bar)
		local steps = st.steps :: { any }
		local cur = steps[st.stepIndex]
		local arrive = cur.turn == "arrive"

		-- turn tile: arrow + distance
		local tile = Instance.new("Frame")
		tile.BackgroundColor3 = BLUE_DARK
		tile.Size = UDim2.fromOffset(76, 76)
		tile.LayoutOrder = 1
		Ui.corner(tile, 14)
		Ui.sheen(tile, 0.15)
		local tl = Ui.list(tile, 0, false, Enum.HorizontalAlignment.Center)
		tl.VerticalAlignment = Enum.VerticalAlignment.Center
		local icon = Ui.text(tile, if st.indoors then "⌂" else (ICON[(steps[st.stepIndex + 1] or cur).turn] or "↑"), 36, Color3.new(1, 1, 1), true, false)
		icon.TextXAlignment = Enum.TextXAlignment.Center
		local dist = Ui.text(tile, if st.indoors or arrive then "" else (NavClient.shownDistance() .. " m"), 14, Color3.fromHex("#dbe8ff"), true, false)
		dist.TextXAlignment = Enum.TextXAlignment.Center
		dist.Visible = dist.Text ~= ""
		tile.Parent = bar

		local right = Ui.box(bar)
		right.Size = UDim2.new(1, -90, 0, 0)
		right.LayoutOrder = 2
		Ui.list(right, 4)
		-- a new step is a new thing to read: count it as a fresh view for the seen-character tally
		local key = tostring(st.targetKind) .. st.stepIndex
		if key ~= lastStep then
			lastStep = key
			ctx = GlossText.newView("navbar:" .. key)
			if shownOnce then
				Ui.popIn(tile, 0.85, 0.22)
			end
		end
		shownOnce = true
		local segs = if st.indoors then { Seg.S("出門") } else (if ClientState.stage() < 5 then (if arrive then Navigation.stepEn(cur) else Navigation.bannerEn(steps, st.stepIndex, NavClient.shownDistance())) elseif arrive then Navigation.stepSegs(cur) else Navigation.bannerSegs(steps, st.stepIndex, NavClient.shownDistance()))
		local f = GlossText.render(right, segs, { hanSize = 21, ctx = ctx, color = Color3.new(1, 1, 1), onWord = onWord })
		f.LayoutOrder = 1
		local subRow = Ui.row(right, 6)
		subRow.LayoutOrder = 2
		local chip = Ui.chip(subRow, if st.targetKind == "restaurant" then "餐廳  Restaurant" else "客人  Customer", Color3.new(1, 1, 1), BLUE_DARK, 11)
		chip.BackgroundTransparency = 0.1
		Ui.text(subRow, ("%d m left"):format(math.floor(st.left + 0.5)), 13, Color3.fromHex("#dbe8ff"), true, false)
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
