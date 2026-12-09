--!strict
-- Renders a "seg list" (see data/*.json) as tappable words, with the reading stacked above every
-- character (a hand-built ruby, because Roblox TextLabels have no ruby support).
--
--   seg = { w = "數字", py = "shùzì", zy = "...", en = "numbers", chars = { {c,py,zy,tone,en}, ... } }
--   non-Chinese seg = { w = "NT$85" }  (no chars)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local ClientState = require(script.Parent.ClientState)

local GlossText = {}

export type Options = {
	theme: "dark" | "light"?, -- "dark" = light text on dark panel; "light" = dark text on light card
	hanSize: number?,
	readingSize: number?,
	onWord: ((seg: any) -> ())?,
}

local FONT_HAN = Enum.Font.GothamMedium
local FONT_READING = Enum.Font.GothamBold

local function toneColor(theme: string, tone: number?): Color3
	local set = if theme == "light" then Config.ToneColorsDark else Config.ToneColorsLight
	return set[math.clamp(tone or 5, 1, 5)]
end

local function label(text: string, size: number, font: Enum.Font, color: Color3): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.AutomaticSize = Enum.AutomaticSize.XY
	t.Size = UDim2.fromOffset(0, 0)
	t.Font = font
	t.TextSize = size
	t.TextColor3 = color
	t.Text = text
	t.RichText = false
	return t
end

local function column(parent: Instance, readingText: string, han: string, tone: number?, o: Options, seg: any)
	local theme = o.theme or "dark"
	local hanSize = o.hanSize or 28
	local readSize = o.readingSize or 13
	local color = toneColor(theme, tone)

	local col = Instance.new("Frame")
	col.BackgroundTransparency = 1
	col.AutomaticSize = Enum.AutomaticSize.XY
	col.Size = UDim2.fromOffset(0, 0)
	local lay = Instance.new("UIListLayout")
	lay.SortOrder = Enum.SortOrder.LayoutOrder
	lay.HorizontalAlignment = Enum.HorizontalAlignment.Center
	lay.Parent = col

	-- Reading row. An empty reading still occupies one line so words stay baseline-aligned.
	local r = label(if readingText == "" then " " else readingText, readSize, FONT_READING, color)
	r.LayoutOrder = 1
	r.Parent = col
	local h = label(han, hanSize, FONT_HAN, color)
	h.LayoutOrder = 2
	h.Parent = col
	col.Parent = parent
	return col
end

-- Returns the container Frame. Re-renders itself when mode / profile changes.
function GlossText.render(parent: Instance, segs: { any }, opts: Options?): Frame
	local o: Options = opts or {}
	local theme = o.theme or "dark"

	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AutomaticSize = Enum.AutomaticSize.Y
	holder.Size = UDim2.new(1, 0, 0, 0)
	local flow = Instance.new("UIListLayout")
	flow.FillDirection = Enum.FillDirection.Horizontal
	flow.Wraps = true
	flow.Padding = UDim.new(0, 6)
	flow.VerticalAlignment = Enum.VerticalAlignment.Bottom
	flow.SortOrder = Enum.SortOrder.LayoutOrder
	flow.Parent = holder

	local counted = false
	local function build()
		for _, ch in holder:GetChildren() do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
		local seenBatch: { string } = {}
		for i, seg in segs do
			local word = Instance.new("TextButton")
			word.Text = ""
			word.AutoButtonColor = false
			word.BackgroundTransparency = 1
			word.AutomaticSize = Enum.AutomaticSize.XY
			word.Size = UDim2.fromOffset(0, 0)
			word.LayoutOrder = i
			local row = Instance.new("UIListLayout")
			row.FillDirection = Enum.FillDirection.Horizontal
			row.VerticalAlignment = Enum.VerticalAlignment.Bottom
			row.Padding = UDim.new(0, 1)
			row.Parent = word

			if seg.chars then
				for _, ch in seg.chars do
					local reading = ""
					if ClientState.mode ~= "off" and not ClientState.isLocked(ch.c) then
						reading = if ClientState.mode == "zhuyin" then ch.zy else ch.py
					end
					column(word, reading, ch.c, ch.tone, o, seg)
					table.insert(seenBatch, ch.c)
				end
				word.Activated:Connect(function()
					if o.onWord then
						o.onWord(seg)
					end
				end)
			else
				-- punctuation, digits, Latin: no reading, neutral color
				column(word, "", seg.w, 5, o, seg)
			end
			word.Parent = holder
		end
		-- Count a display once per render of this text, not on every mode toggle / wallet change.
		if not counted and #seenBatch > 0 then
			counted = true
			Remotes.SeenChars:FireServer(seenBatch)
		end
	end

	build()
	ClientState.onChanged(function()
		if holder.Parent then
			build()
		end
	end)
	holder.Parent = parent
	return holder
end

return GlossText
