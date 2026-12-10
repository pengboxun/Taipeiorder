--!strict
-- Bottom sheet for one tapped word (docs/PROGRESSION.md, layers A-F):
--   A the word, large;  B a speaker button;  C the reading (pinyin OR zhuyin, never both) and D the
--   meaning, together on one small card. Opening the card and seeing a reading are free; both are logged
--   and forfeit the job's clean-read bonus.
--   - mastery: a faint word shows its reading lighter; a hidden word (or any word for a heritage
--     speaker) shows "Show reading" instead.
--   - E breakdown: a second tap, Stage 2+, only for transparent words (never opaque words or names).
--   - F tone colours: offered once (Stage 2+, after ~5 taps), opt-in, only on this card, never on words
--     whose spoken tones change (一 / 不 / 3rd+3rd).
--   - the spoken (sandhi) reading as a second line once Stage 2 is passed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Data = require(Shared.Data)
local Progression = require(Shared.Progression)
local Audio = require(Shared.Audio)
local ClientState = require(script.Parent.ClientState)
local Ui = require(script.Parent.Ui)

local dict = Data.load("chars").chars :: { [string]: any }

local GlossCard = {}

local card: Frame? = nil
local INK = Color3.fromHex("#1d2230")
local DIM = Color3.fromHex("#5c6573")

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

local function row(parent: Instance, order: number, gap: number?): Frame
	local r = Instance.new("Frame")
	r.BackgroundTransparency = 1
	r.AutomaticSize = Enum.AutomaticSize.Y
	r.Size = UDim2.new(1, 0, 0, 0)
	r.LayoutOrder = order
	local l = Instance.new("UIListLayout")
	l.FillDirection = Enum.FillDirection.Horizontal
	l.Padding = UDim.new(0, gap or 10)
	l.VerticalAlignment = Enum.VerticalAlignment.Center
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Parent = r
	r.Parent = parent
	return r
end

local function chipButton(parent: Instance, label: string, bg: Color3, fg: Color3, order: number, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.AutomaticSize = Enum.AutomaticSize.X
	b.Size = UDim2.fromOffset(0, 34)
	b.BackgroundColor3 = bg
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.TextColor3 = fg
	b.Text = label
	b.LayoutOrder = order
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 17)
	c.Parent = b
	local p = Instance.new("UIPadding")
	p.PaddingLeft, p.PaddingRight = UDim.new(0, 14), UDim.new(0, 14)
	p.Parent = b
	Ui.press(b)
	b.Activated:Connect(onClick)
	b.Parent = parent
	return b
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
	limit.MaxSize = Vector2.new(460, 600)
	limit.Parent = f
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = f
	f.Parent = gui
	Ui.shadow(f, 6, 0.5, 18)
	card = f
end

local function readingOf(x: any): string
	return (if ClientState.mode == "zhuyin" then x.zy else x.py) or ""
end

local function show(seg: any, state: any?)
	local f = card :: Frame
	local st = state or { revealed = false, breakdown = false, logged = false }
	for _, c in f:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local w: string = seg.w or ""
	local stage = ClientState.stage()
	local prefs = ClientState.prefs()
	local spoken = Progression.spoken[w]
	if not st.logged then
		st.logged = true
		ClientState.lookup(w, "en")
		-- the server counts too (and saves it); count here so the tone offer appears without a round trip
		ClientState.profile.glossTaps = (ClientState.profile.glossTaps or 0) + 1
	end

	-- the weakest-known layer decides how the word's reading is offered
	local layer = "full"
	for _, ch in seg.chars or {} do
		local l = ClientState.layer(w, ch.c)
		if l == "hidden" or (l == "faint" and layer == "full") then
			layer = l
		end
	end
	local offerOnly = layer == "hidden" or prefs.heritage == true
	local showReading = st.revealed or not offerOnly
	if showReading and not st.pyLogged then
		st.pyLogged = true
		ClientState.lookup(w, "py")
	end

	-- A + B: the word and a speaker
	local top = row(f, 1, 12)
	local hanRow = row(top, 1, 0)
	hanRow.AutomaticSize = Enum.AutomaticSize.XY
	hanRow.Size = UDim2.fromOffset(0, 0)
	local colour = prefs.tones == true and spoken == nil
	for i, ch in seg.chars or {} do
		local tone = math.clamp(ch.tone or 5, 1, 5)
		local l = text(hanRow, ch.c, 36, if colour then Config.ToneColorsDark[tone] else INK, Enum.Font.GothamMedium, i)
		l.AutomaticSize = Enum.AutomaticSize.XY
		l.Size = UDim2.fromOffset(0, 0)
	end
	local hasAudio = Audio.has(w)
	local speaker = chipButton(top, if hasAudio then "Listen" else "Listen (soon)", Color3.fromHex("#e8ebf2"), if hasAudio then INK else DIM, 2, function()
		Audio.play(w)
	end)
	speaker.Name = "Speaker"

	-- C + D: reading and meaning together
	if showReading then
		local r = text(f, readingOf(seg), 20, if colour then INK else Color3.fromHex("#2a3240"), Enum.Font.GothamBold, 2)
		r.TextTransparency = if layer == "faint" and not st.revealed then 0.45 else 0
	else
		local r = row(f, 2)
		chipButton(r, if prefs.heritage then "Show " .. (if ClientState.mode == "zhuyin" then "zhuyin" else "pinyin") else "Show reading", Color3.fromHex("#ffe7b8"), INK, 1, function()
			st.revealed = true
			show(seg, st)
		end)
		text(r, "free; skips this job's clean-read bonus", 12, DIM, nil, 2).Size = UDim2.new(1, -170, 0, 0)
	end
	text(f, seg.en or "", 16, DIM, nil, 3)

	-- spoken tones (sandhi), once Stage 2 is passed
	if spoken and stage >= 3 and showReading then
		text(f, "Said as: " .. readingOf(spoken), 14, DIM, Enum.Font.GothamMedium, 4)
	end

	-- E: per-character breakdown on a second tap
	if stage >= 2 and Progression.breakdownAllowed(w) then
		if st.breakdown then
			local n = 10
			for _, ch in seg.chars or {} do
				local d = dict[ch.c] or {}
				local reading = if showReading then "  " .. readingOf(ch) else ""
				text(f, ch.c .. reading .. "   " .. (ch.en or d.en or ""), 15, INK, nil, n)
				n += 1
			end
		else
			local r = row(f, 9)
			chipButton(r, "Breakdown", Color3.fromHex("#e8ebf2"), INK, 1, function()
				st.breakdown = true
				show(seg, st)
			end)
		end
	end

	-- F: tone colours, offered once
	if stage >= 2 and (ClientState.profile.glossTaps or 0) >= 5 and not prefs.toneOffered then
		local box = row(f, 40, 8)
		text(box, "Tone colours help some learners. Colour the word you tap?", 13, DIM, nil, 1).Size = UDim2.new(1, 0, 0, 0)
		local b = row(f, 41, 8)
		chipButton(b, "Try it", Color3.fromHex("#ff6a2b"), Color3.new(1, 1, 1), 1, function()
			ClientState.setPrefs({ tones = true, toneOffered = true })
			show(seg, st)
		end)
		chipButton(b, "No thanks", Color3.fromHex("#e8ebf2"), INK, 2, function()
			ClientState.setPrefs({ tones = false, toneOffered = true })
			show(seg, st)
		end)
	end

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.Size = UDim2.new(1, 0, 0, 44)
	close.BackgroundColor3 = Color3.fromHex("#e8ebf2")
	close.Font = Enum.Font.GothamBold
	close.TextSize = 15
	close.TextColor3 = INK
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

	if not f.Visible then
		f.Visible = true
		Ui.popIn(f, 0.96, 0.16)
	end
end

function GlossCard.show(seg: any)
	show(seg, nil)
end

function GlossCard.hide()
	if card then
		(card :: Frame).Visible = false
	end
end

return GlossCard
