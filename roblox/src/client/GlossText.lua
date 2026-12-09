--!strict
-- Renders a "seg list" (see data/*.json) as tappable words, with the reading stacked above every
-- character (a hand-built ruby, because Roblox TextLabels have no ruby support).
--
--   seg = { w = "數字", py = "shùzì", zy = "...", en = "numbers", chars = { {c,py,zy,tone,en}, ... } }
--   non-Chinese seg = { w = "NT$85" }  (no chars)
--
-- "Seen" counting follows the web build: a character counts once per view (opts.ctx), however often
-- that view redraws. Reports are batched so the server's rate limit never drops one.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local ClientState = require(script.Parent.ClientState)

local GlossText = {}

export type Options = {
	theme: ("dark" | "light")?, -- "dark" = light text on dark panel; "light" = dark text on light card
	hanSize: number?,
	readingSize: number?,
	ruby: boolean?, -- false: no reading row (labels, buttons); default true
	count: boolean?, -- false: don't count as seen (tests); default true
	ctx: string?, -- view id for seen counting (one count per char per view)
	color: Color3?, -- override text color (no tone colors)
	onWord: ((seg: any) -> ())?,
	wrap: boolean?, -- default true
}

local FONT_HAN = Enum.Font.GothamMedium
local FONT_READING = Enum.Font.GothamBold

-- ---------- seen batching ----------
local countedCtx: { [string]: { [string]: boolean } } = {}
local pending: { string } = {}
local flushing = false
local viewSeq = 0

function GlossText.newView(name: string): string
	viewSeq += 1
	return name .. "#" .. viewSeq
end

local function report(ctx: string, c: string)
	local set = countedCtx[ctx]
	if not set then
		set = {}
		countedCtx[ctx] = set
	end
	if set[c] then
		return
	end
	set[c] = true
	table.insert(pending, c)
	if not flushing then
		flushing = true
		task.delay(0.4, function()
			while #pending > 0 do
				local batch = {}
				for i = 1, math.min(64, #pending) do
					batch[i] = pending[i]
				end
				for _ = 1, #batch do
					table.remove(pending, 1)
				end
				Remotes.SeenChars:FireServer(batch)
				if #pending > 0 then
					task.wait(0.3)
				end
			end
			flushing = false
		end)
	end
end

-- ---------- drawing ----------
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

local function column(parent: Instance, readingText: string?, han: string, color: Color3, o: Options)
	local hanSize = o.hanSize or 28
	local readSize = o.readingSize or math.max(10, math.floor(hanSize * 0.46))
	local col = Instance.new("Frame")
	col.BackgroundTransparency = 1
	col.AutomaticSize = Enum.AutomaticSize.XY
	col.Size = UDim2.fromOffset(0, 0)
	local lay = Instance.new("UIListLayout")
	lay.SortOrder = Enum.SortOrder.LayoutOrder
	lay.HorizontalAlignment = Enum.HorizontalAlignment.Center
	lay.Parent = col
	if readingText ~= nil then
		-- An empty reading still occupies one line so words stay baseline-aligned.
		local r = label(if readingText == "" then " " else readingText, readSize, FONT_READING, color)
		r.LayoutOrder = 1
		r.Parent = col
	end
	local h = label(han, hanSize, FONT_HAN, color)
	h.LayoutOrder = 2
	h.Parent = col
	col.Parent = parent
end

-- Returns the container Frame. Re-renders itself when the reading mode / profile changes.
function GlossText.render(parent: Instance, segs: { any }?, opts: Options?): Frame
	local o: Options = opts or {}
	local theme = o.theme or "dark"
	local ruby = o.ruby ~= false
	local list = segs or {}

	local holder = Instance.new("Frame")
	holder.Name = "Gloss"
	holder.BackgroundTransparency = 1
	holder.AutomaticSize = if o.wrap == false then Enum.AutomaticSize.XY else Enum.AutomaticSize.Y
	holder.Size = if o.wrap == false then UDim2.fromOffset(0, 0) else UDim2.new(1, 0, 0, 0)
	local flow = Instance.new("UIListLayout")
	flow.FillDirection = Enum.FillDirection.Horizontal
	flow.Wraps = o.wrap ~= false
	flow.Padding = UDim.new(0, if ruby then 6 else 3)
	flow.VerticalAlignment = Enum.VerticalAlignment.Bottom
	flow.SortOrder = Enum.SortOrder.LayoutOrder
	flow.Parent = holder

	local function build()
		for _, ch in holder:GetChildren() do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
		for i, seg in list do
			-- Tappable words are buttons; without onWord they are plain frames, so a parent button
			-- (floor buttons, app icons) still gets the tap.
			local word: GuiObject
			if o.onWord then
				local b = Instance.new("TextButton")
				b.Text = ""
				b.AutoButtonColor = false
				word = b
			else
				word = Instance.new("Frame")
			end
			word.BackgroundTransparency = 1
			word.AutomaticSize = Enum.AutomaticSize.XY
			word.Size = UDim2.fromOffset(0, 0)
			word.LayoutOrder = i
			local row = Instance.new("UIListLayout")
			row.FillDirection = Enum.FillDirection.Horizontal
			row.VerticalAlignment = Enum.VerticalAlignment.Bottom
			row.Padding = UDim.new(0, 1)
			row.SortOrder = Enum.SortOrder.LayoutOrder
			row.Parent = word

			if seg.chars and #seg.chars > 0 then
				for _, ch in seg.chars do
					local reading: string? = nil
					if ruby then
						reading = ""
						if ClientState.mode ~= "off" and not ClientState.isLocked(ch.c) then
							reading = (if ClientState.mode == "zhuyin" then ch.zy else ch.py) or ""
						end
					end
					local color = o.color or (if ClientState.tones then toneColor(theme, ch.tone) else toneColor(theme, 5))
					column(word, reading, ch.c, color, o)
					if o.count ~= false then
						report(o.ctx or "default", ch.c)
					end
				end
				if word:IsA("TextButton") then
					word.Activated:Connect(function()
						if o.onWord then
							o.onWord(seg)
						end
					end)
				end
			else
				-- punctuation, digits, Latin: no reading
				local color = o.color or (if theme == "light" then Color3.fromHex("#1d2430") else Color3.fromHex("#e9edf3"))
				column(word, if ruby then "" else nil, seg.w or "", color, o)
			end
			word.Parent = holder
		end
	end

	build()
	local disconnect = ClientState.onChanged(function()
		if holder.Parent then
			build()
		end
	end)
	holder.Destroying:Connect(disconnect)
	holder.AncestryChanged:Connect(function()
		if not holder:IsDescendantOf(game) then
			disconnect()
		end
	end)
	holder.Parent = parent
	return holder
end

return GlossText
