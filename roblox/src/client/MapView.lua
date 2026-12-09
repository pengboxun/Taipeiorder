--!strict
-- The phone map (a Google-Maps-style view of data/city.json): streets drawn by kind (arterials thick,
-- lanes thin), glossed street names, restaurant pins with branch names, home and the learning center,
-- the highlighted route, and you as an arrow in the middle. North is up; the map follows you.
--
--   local m = MapView.new(parent, { ctx = ctx, view = 500 })
--   m.update()        -- call every frame while visible (pans to you, turns the arrow, redraws the route)
--   m.zoom(dir)       -- +1 closer, -1 further
--   m.destroy()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CityMap = require(Shared.CityMap)
local Seg = require(Shared.Seg)
local Ui = require(script.Parent.Ui)
local GlossText = require(script.Parent.GlossText)
local NavClient = require(script.Parent.NavClient)

local MapView = {}

export type Opts = { ctx: string?, view: number?, onWord: ((any) -> ())? }
export type Map = {
	frame: Frame,
	update: () -> (),
	zoom: (dir: number) -> (),
	destroy: () -> (),
}

local W, H = CityMap.data.width :: number, CityMap.data.height :: number
local VIEWS = { 180, 320, 600, 1100, 2000 }
local THICK = { road = 8, street = 6, lane = 3, alley = 2 }
local STREET_COLOR = {
	road = Color3.fromHex("#f2c14e"),
	street = Color3.fromHex("#d9dde6"),
	lane = Color3.fromHex("#8b93a5"),
	alley = Color3.fromHex("#6b7385"),
}
local BRAND_COLOR = { milkshack = Color3.fromHex("#8fae2b"), ama = Color3.fromHex("#c8352a"), yansuji = Color3.fromHex("#e8a80c") }

local function at(x: number, y: number): UDim2
	return UDim2.fromScale(x / W, y / H)
end

-- Axis-aligned segment as a frame (no rotation: every street is N-S or E-W).
local function seg(parent: Instance, ax: number, ay: number, bx: number, by: number, thick: number, color: Color3, z: number): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = at((ax + bx) / 2, (ay + by) / 2)
	if math.abs(bx - ax) >= math.abs(by - ay) then
		f.Size = UDim2.new(math.abs(bx - ax) / W, thick, 0, thick)
	else
		f.Size = UDim2.new(0, thick, math.abs(by - ay) / H, thick)
	end
	f.ZIndex = z
	f.Parent = parent
	return f
end

local function label(parent: Instance, x: number, y: number, segs: { any }, ctx: string?, size: number, color: Color3, bg: Color3?, z: number, onWord: any): Frame
	local holder = Instance.new("Frame")
	holder.BackgroundColor3 = bg or Color3.fromHex("#0c111b")
	holder.BackgroundTransparency = if bg then 0 else 0.3
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.AutomaticSize = Enum.AutomaticSize.XY
	holder.Size = UDim2.fromOffset(0, 0)
	holder.Position = at(x, y)
	holder.ZIndex = z
	Ui.corner(holder, 4)
	Ui.pad(holder, 1, 3)
	GlossText.render(holder, segs, { ruby = false, hanSize = size, wrap = false, ctx = ctx, color = color, onWord = onWord })
	holder.Parent = parent
	return holder
end

local function dot(parent: Instance, x: number, y: number, color: Color3, size: number, z: number): Frame
	local d = Instance.new("Frame")
	d.AnchorPoint = Vector2.new(0.5, 0.5)
	d.Size = UDim2.fromOffset(size, size)
	d.Position = at(x, y)
	d.BackgroundColor3 = color
	d.ZIndex = z
	Ui.corner(d, size // 2)
	Ui.stroke(d, Color3.new(1, 1, 1), 1.5)
	d.Parent = parent
	return d
end

function MapView.new(parent: Instance, o: Opts): Map
	local ctx = o.ctx
	local frame = Instance.new("Frame")
	frame.Name = "Map"
	frame.BackgroundColor3 = Color3.fromHex("#1b2130")
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(1, 1)
	frame.LayoutOrder = Ui.nextOrder()
	frame.ClipsDescendants = true
	Ui.corner(frame, 12)

	local stage = Instance.new("Frame")
	stage.Name = "Stage"
	stage.BackgroundColor3 = Color3.fromHex("#2a3140") -- city blocks
	stage.BorderSizePixel = 0
	stage.Parent = frame

	-- streets: lanes first, arterials on top
	local order = { alley = 1, lane = 2, street = 3, road = 4 }
	for _, e in CityMap.data.edges do
		local kind = CityMap.kindOf(e)
		local a, b = CityMap.nodes[e.a], CityMap.nodes[e.b]
		seg(stage, a.x, a.y, b.x, b.y, THICK[kind] + 2, Color3.fromHex("#141925"), order[kind])
		seg(stage, a.x, a.y, b.x, b.y, THICK[kind], STREET_COLOR[kind], order[kind] + 1)
	end

	-- names: roads/streets at a few points along them, lanes/alleys near their mouths
	local labels = Instance.new("Folder")
	labels.Name = "Labels"
	labels.Parent = stage
	local laneLabels: { Frame } = {}
	for _, ent in CityMap.data.entities do
		local first = CityMap.edges[ent.edges[1]]
		local last = CityMap.edges[ent.edges[#ent.edges]]
		local a, b = CityMap.nodes[first.a], CityMap.nodes[last.b]
		if ent.kind == "road" or ent.kind == "street" then
			for _, t in { 0.3, 0.75 } do
				label(labels, a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, { CityMap.words[ent.name] or Seg.S(ent.name) }, ctx, 11, Color3.fromHex("#e9edf5"), nil, 12, o.onWord)
			end
		else
			local t = math.min(0.5, 25 / math.max(ent.len, 1))
			local segs = if ent.kind == "lane" then { Seg.P(tostring(ent.number)), CityMap.words["巷"] } else { Seg.P(tostring(ent.number)), CityMap.words["弄"] }
			local l = label(labels, a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, segs, ctx, 9, Color3.fromHex("#c4cad6"), nil, 11, o.onWord)
			table.insert(laneLabels, l)
		end
	end

	-- places
	dot(stage, CityMap.home.x, CityMap.home.y, Color3.fromHex("#4ea3ff"), 12, 20)
	label(stage, CityMap.home.x, CityMap.home.y - 14, { Seg.S("家") }, ctx, 10, Color3.new(1, 1, 1), Color3.fromHex("#2b6fc0"), 21, o.onWord)
	local branchLabels: { Frame } = {}
	for _, r in CityMap.data.restaurants do
		local c = BRAND_COLOR[r.brand] or Color3.fromHex("#ffb020")
		dot(stage, r.x + r.nx * 8, r.y + r.ny * 8, c, 10, 20)
		local l = label(stage, r.x + r.nx * 8, r.y + r.ny * 8 - 12, CityMap.branchSegs(r), ctx, 9, Color3.new(1, 1, 1), c, 21, o.onWord)
		table.insert(branchLabels, l)
	end

	-- route + target (rebuilt when the route changes)
	local routeLayer = Instance.new("Folder")
	routeLayer.Name = "Route"
	routeLayer.Parent = stage
	local drawnRoute: any = nil
	local function drawRoute()
		local st = NavClient.state
		if st.route == drawnRoute then
			return
		end
		drawnRoute = st.route
		routeLayer:ClearAllChildren()
		if not st.active or not st.route then
			return
		end
		for _, l in (st.route :: any).legs do
			seg(routeLayer, l.ax, l.ay, l.bx, l.by, 9, Color3.fromHex("#1a73e8"), 15)
		end
		local t = st.target
		if t then
			local pinColor = if st.targetKind == "restaurant" then Color3.fromHex("#ff5a1f") else Color3.fromHex("#e53935")
			dot(routeLayer, t.x + t.nx * 8, t.y + t.ny * 8, pinColor, 18, 30)
		end
	end

	-- you: an arrow fixed in the middle of the frame
	local arrow = Instance.new("TextLabel")
	arrow.Name = "You"
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Position = UDim2.fromScale(0.5, 0.5)
	arrow.Size = UDim2.fromOffset(26, 26)
	arrow.BackgroundColor3 = Color3.fromHex("#1a73e8")
	arrow.TextColor3 = Color3.new(1, 1, 1)
	arrow.Font = Enum.Font.GothamBlack
	arrow.TextSize = 16
	arrow.Text = "▲"
	arrow.ZIndex = 50
	Ui.corner(arrow, 13)
	Ui.stroke(arrow, Color3.new(1, 1, 1), 2)
	arrow.Parent = frame

	-- zoom buttons
	local viewIdx = 2
	for i, v in VIEWS do
		if v <= (o.view or 320) then
			viewIdx = i
		end
	end
	local function applyZoom()
		local view = VIEWS[viewIdx]
		stage.Size = UDim2.fromScale(W / view, H / view)
		local showSmall = view <= 600
		for _, l in laneLabels do
			l.Visible = showSmall
		end
		for _, l in branchLabels do
			l.Visible = view <= 1100
		end
	end
	local zoomBox = Ui.box(frame)
	zoomBox.AnchorPoint = Vector2.new(1, 0)
	zoomBox.Position = UDim2.new(1, -8, 0, 8)
	zoomBox.Size = UDim2.fromOffset(40, 0)
	zoomBox.ZIndex = 60
	Ui.list(zoomBox, 6)
	local function zoom(dir: number)
		viewIdx = math.clamp(viewIdx - dir, 1, #VIEWS)
		applyZoom()
	end
	for _, z in { { "+", 1 }, { "−", -1 } } do
		local b = Ui.button(zoomBox, z[1], "plain", function()
			zoom(z[2] :: number)
		end)
		b.Size = UDim2.fromOffset(40, 40)
		b.TextSize = 22
		b.ZIndex = 61
	end
	applyZoom()

	local function update()
		local st = NavClient.state
		local view = VIEWS[viewIdx]
		stage.Position = UDim2.fromScale(0.5 - st.x / view, 0.5 - st.y / view)
		arrow.Rotation = math.deg(st.heading)
		drawRoute()
	end
	update()

	frame.Parent = parent
	return {
		frame = frame,
		update = update,
		zoom = zoom,
		destroy = function()
			frame:Destroy()
		end,
	}
end

return MapView
