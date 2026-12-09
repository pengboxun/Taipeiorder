--!strict
-- The phone map (a Google-Maps-style night view of data/city.json): streets with dark casing and a fill
-- by kind (arterials wide and warm, lanes thin), glossed street names, teardrop pins for the restaurant
-- branches (brand colors, branch-name pills), a home marker, the highlighted route with its destination
-- pin, and you as a blue dot with a heading cone in the middle. North is up; the map follows you.
--
--   local m = MapView.new(parent, { ctx = ctx, view = 500 })
--   m.update()        -- call every frame while visible (pans to you, turns the cone, redraws the route)
--   m.zoom(dir)       -- +1 closer, -1 further
--   m.destroy()
--
-- Everything is built once; per frame only the stage position and the cone rotation change, and the
-- route layer is rebuilt only when NavClient's route object changes.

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
local WHITE = Color3.new(1, 1, 1)

local FILL_W = { road = 9, street = 6, lane = 3, alley = 2 }
local CASE_W = { road = 13, street = 9, lane = 5, alley = 3 }
local FILL = {
	road = Color3.fromHex("#e9c46a"),
	street = Color3.fromHex("#cfd5df"),
	lane = Color3.fromHex("#8a93a5"),
	alley = Color3.fromHex("#666f82"),
}
local CASING = Color3.fromHex("#0b0f17")
local ORDER = { alley = 1, lane = 2, street = 3, road = 4 }

local BLOCKS = Color3.fromHex("#222a38")
local OUTSIDE = Color3.fromHex("#141924")
local ROUTE_FILL = Color3.fromHex("#4c9bff")
local ROUTE_CASE = Color3.fromHex("#0b3d91")
local YOU = Color3.fromHex("#1a73e8")
local HOME = Color3.fromHex("#2b6fc0")
local CUSTOMER = Color3.fromHex("#e53935")

local BRAND_COLOR: { [string]: Color3 } = {
	milkshack = Color3.fromHex("#8fae2b"),
	ama = Color3.fromHex("#c8352a"),
	yansuji = Color3.fromHex("#e8a80c"),
}

local function at(x: number, y: number, dx: number?, dy: number?): UDim2
	return UDim2.new(x / W, dx or 0, y / H, dy or 0)
end

local function stroke(p: Instance, color: Color3, th: number, transparency: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = th
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = p
end

-- Axis-aligned segment as a frame (no rotation: every street is N-S or E-W). Lengthened by `thick`
-- so joints close up into square corners.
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

type LabelOpts = {
	ctx: string?,
	size: number,
	color: Color3,
	bg: Color3?,
	bgT: number?,
	z: number,
	onWord: any,
	dx: number?,
	dy: number?,
	anchor: Vector2?,
}

-- Text pill anchored at a map point (+ pixel offset).
local function label(parent: Instance, x: number, y: number, segs: { any }, o: LabelOpts): Frame
	local holder = Instance.new("Frame")
	holder.BackgroundColor3 = o.bg or Color3.fromHex("#0c111b")
	holder.BackgroundTransparency = o.bgT or (if o.bg then 0 else 0.25)
	holder.AnchorPoint = o.anchor or Vector2.new(0.5, 0.5)
	holder.AutomaticSize = Enum.AutomaticSize.XY
	holder.Size = UDim2.fromOffset(0, 0)
	holder.Position = at(x, y, o.dx, o.dy)
	holder.ZIndex = o.z
	Ui.corner(holder, 6)
	Ui.pad(holder, 2, 5)
	if o.bg then
		stroke(holder, WHITE, 1, 0.55)
	end
	GlossText.render(holder, segs, { ruby = false, hanSize = o.size, wrap = false, ctx = o.ctx, color = o.color, onWord = o.onWord })
	holder.Parent = parent
	return holder
end

-- Teardrop pin whose tip sits on (x, y): a round head with a glyph and a rotated square for the point.
local PIN_H_FACTOR = 1.4
local function pin(parent: Instance, x: number, y: number, color: Color3, glyph: string, size: number, z: number): Frame
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 1)
	holder.Position = at(x, y)
	holder.Size = UDim2.fromOffset(size, math.floor(size * PIN_H_FACTOR))
	holder.ZIndex = z
	local tipSize = math.floor(size * 0.5)
	local tip = Instance.new("Frame")
	tip.AnchorPoint = Vector2.new(0.5, 0.5)
	tip.Position = UDim2.new(0.5, 0, 1, -math.floor(tipSize * 0.72))
	tip.Size = UDim2.fromOffset(tipSize, tipSize)
	tip.Rotation = 45
	tip.BackgroundColor3 = color
	tip.BorderSizePixel = 0
	tip.ZIndex = z
	stroke(tip, WHITE, 1.5, 0.1)
	tip.Parent = holder
	local head = Instance.new("TextLabel")
	head.Size = UDim2.fromOffset(size, size)
	head.BackgroundColor3 = color
	head.Text = glyph
	head.Font = Enum.Font.GothamBold
	head.TextSize = math.floor(size * 0.55)
	head.TextColor3 = WHITE
	head.ZIndex = z + 1
	Ui.corner(head, size)
	stroke(head, WHITE, 2, 0)
	head.Parent = holder
	holder.Parent = parent
	return holder
end

local function firstChar(segs: { any }): string
	local w = (segs[1] and segs[1].w) or "?"
	return string.match(w, utf8.charpattern) or "?"
end

function MapView.new(parent: Instance, o: Opts): Map
	local ctx = o.ctx
	local frame = Instance.new("Frame")
	frame.Name = "Map"
	frame.BackgroundColor3 = OUTSIDE
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(1, 1)
	frame.LayoutOrder = Ui.nextOrder()
	frame.ClipsDescendants = true
	Ui.corner(frame, 16)
	stroke(frame, WHITE, 1, 0.88)

	local stage = Instance.new("Frame")
	stage.Name = "Stage"
	stage.BackgroundColor3 = BLOCKS -- city blocks
	stage.BorderSizePixel = 0
	stage.Parent = frame

	-- streets: casing under fill; bigger kinds on top (their casing crosses smaller streets' fill)
	for _, e in CityMap.data.edges do
		local kind = CityMap.kindOf(e)
		local a, b = CityMap.nodes[e.a], CityMap.nodes[e.b]
		seg(stage, a.x, a.y, b.x, b.y, CASE_W[kind], CASING, ORDER[kind] * 2 - 1)
		seg(stage, a.x, a.y, b.x, b.y, FILL_W[kind], FILL[kind], ORDER[kind] * 2)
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
				label(labels, a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, { CityMap.words[ent.name] or Seg.S(ent.name) }, {
					ctx = ctx,
					size = 11,
					color = if ent.kind == "road" then Color3.fromHex("#ffe6a8") else Color3.fromHex("#e9edf5"),
					z = 18,
					onWord = o.onWord,
				})
			end
		else
			local t = math.min(0.5, 25 / math.max(ent.len, 1))
			local segs = if ent.kind == "lane" then { Seg.P(tostring(ent.number)), CityMap.words["巷"] } else { Seg.P(tostring(ent.number)), CityMap.words["弄"] }
			local l = label(labels, a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, segs, {
				ctx = ctx,
				size = 9,
				color = Color3.fromHex("#c4cad6"),
				bgT = 0.35,
				z = 17,
				onWord = o.onWord,
			})
			table.insert(laneLabels, l)
		end
	end

	-- home: a dot on the spot and a pill beside it (to the right, clear of your own marker)
	local homeDot = Instance.new("Frame")
	homeDot.AnchorPoint = Vector2.new(0.5, 0.5)
	homeDot.Position = at(CityMap.home.x, CityMap.home.y)
	homeDot.Size = UDim2.fromOffset(10, 10)
	homeDot.BackgroundColor3 = HOME
	homeDot.ZIndex = 20
	Ui.corner(homeDot, 5)
	stroke(homeDot, WHITE, 1.5)
	homeDot.Parent = stage
	label(stage, CityMap.home.x, CityMap.home.y, { Seg.S("家") }, {
		ctx = ctx,
		size = 11,
		color = WHITE,
		bg = HOME,
		z = 21,
		onWord = o.onWord,
		dx = 18,
		dy = -12,
		anchor = Vector2.new(0, 0.5),
	})

	-- restaurant branches: teardrop pins in brand colors with branch-name pills above
	local branchLabels: { Frame } = {}
	for _, r in CityMap.data.restaurants do
		local c = BRAND_COLOR[r.brand] or Color3.fromHex("#ffb020")
		local px, py = r.x + r.nx * 8, r.y + r.ny * 8
		local name = CityMap.branchSegs(r)
		pin(stage, px, py, c, firstChar(name), 16, 20)
		local l = label(stage, px, py, name, {
			ctx = ctx,
			size = 9,
			color = WHITE,
			bg = c:Lerp(Color3.new(0, 0, 0), 0.25),
			z = 22,
			onWord = o.onWord,
			dy = -(math.floor(16 * PIN_H_FACTOR) + 3),
			anchor = Vector2.new(0.5, 1),
		})
		table.insert(branchLabels, l)
	end

	-- route + destination (rebuilt when the route changes)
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
			seg(routeLayer, l.ax, l.ay, l.bx, l.by, 12, ROUTE_CASE, 15)
			seg(routeLayer, l.ax, l.ay, l.bx, l.by, 7, ROUTE_FILL, 16)
		end
		local t = st.target
		if t then
			local color = CUSTOMER
			local glyph = "客"
			if st.targetKind == "restaurant" then
				local r = CityMap.restaurants[t.id]
				color = (r and BRAND_COLOR[r.brand]) or Color3.fromHex("#ff5a1f")
				glyph = "店"
			end
			pin(routeLayer, t.x + t.nx * 8, t.y + t.ny * 8, color, glyph, 24, 30)
		end
	end

	-- you: a blue dot with a heading cone and a soft halo, fixed in the middle of the frame
	local you = Instance.new("Frame")
	you.Name = "You"
	you.AnchorPoint = Vector2.new(0.5, 0.5)
	you.Position = UDim2.fromScale(0.5, 0.5)
	you.Size = UDim2.fromOffset(56, 56)
	you.BackgroundTransparency = 1
	you.ZIndex = 50
	you.Parent = frame
	local halo = Instance.new("Frame")
	halo.AnchorPoint = Vector2.new(0.5, 0.5)
	halo.Position = UDim2.fromScale(0.5, 0.5)
	halo.Size = UDim2.fromOffset(44, 44)
	halo.BackgroundColor3 = YOU
	halo.BackgroundTransparency = 0.82
	halo.ZIndex = 50
	Ui.corner(halo, 22)
	halo.Parent = you
	local cone = Instance.new("TextLabel")
	cone.AnchorPoint = Vector2.new(0.5, 0.5)
	cone.Position = UDim2.new(0.5, 0, 0.5, -17)
	cone.Size = UDim2.fromOffset(20, 16)
	cone.BackgroundTransparency = 1
	cone.Text = "▲"
	cone.Font = Enum.Font.GothamBlack
	cone.TextSize = 16
	cone.TextColor3 = Color3.fromHex("#8cc0ff")
	cone.TextTransparency = 0.1
	cone.ZIndex = 51
	cone.Parent = you
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(16, 16)
	dot.BackgroundColor3 = YOU
	dot.ZIndex = 52
	Ui.corner(dot, 8)
	stroke(dot, WHITE, 2.5)
	dot.Parent = you

	-- compass (north is always up)
	local compass = Instance.new("TextLabel")
	compass.Name = "Compass"
	compass.Position = UDim2.fromOffset(10, 10)
	compass.Size = UDim2.fromOffset(30, 30)
	compass.BackgroundColor3 = Color3.fromHex("#1d2536")
	compass.Text = "N"
	compass.Font = Enum.Font.GothamBlack
	compass.TextSize = 13
	compass.TextColor3 = Color3.fromHex("#ff6b6b")
	compass.ZIndex = 60
	Ui.corner(compass, 15)
	stroke(compass, WHITE, 1, 0.8)
	compass.Parent = frame

	-- zoom: one rounded pill with + and −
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
	local function zoom(dir: number)
		viewIdx = math.clamp(viewIdx - dir, 1, #VIEWS)
		applyZoom()
	end
	local zoomBox = Instance.new("Frame")
	zoomBox.Name = "Zoom"
	zoomBox.AnchorPoint = Vector2.new(1, 0)
	zoomBox.Position = UDim2.new(1, -10, 0, 10)
	zoomBox.Size = UDim2.fromOffset(38, 77)
	zoomBox.BackgroundColor3 = Color3.fromHex("#1d2536")
	zoomBox.ZIndex = 60
	Ui.corner(zoomBox, 19)
	stroke(zoomBox, WHITE, 1, 0.8)
	zoomBox.Parent = frame
	local sep = Instance.new("Frame")
	sep.AnchorPoint = Vector2.new(0.5, 0.5)
	sep.Position = UDim2.fromScale(0.5, 0.5)
	sep.Size = UDim2.fromOffset(22, 1)
	sep.BackgroundColor3 = WHITE
	sep.BackgroundTransparency = 0.85
	sep.BorderSizePixel = 0
	sep.ZIndex = 61
	sep.Parent = zoomBox
	local buttons: { { any } } = { { "+", 1 }, { "−", -1 } }
	for i, z in buttons do
		local b = Instance.new("TextButton")
		b.Position = UDim2.fromOffset(0, (i - 1) * 39)
		b.Size = UDim2.fromOffset(38, 38)
		b.BackgroundTransparency = 1
		b.Text = z[1]
		b.Font = Enum.Font.GothamBold
		b.TextSize = 22
		b.TextColor3 = Color3.fromHex("#e9edf3")
		b.ZIndex = 62
		b.Activated:Connect(function()
			zoom(z[2])
		end)
		b.Parent = zoomBox
	end
	applyZoom()

	local function update()
		local st = NavClient.state
		local view = VIEWS[viewIdx]
		stage.Position = UDim2.fromScale(0.5 - st.x / view, 0.5 - st.y / view)
		you.Rotation = math.deg(st.heading)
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
