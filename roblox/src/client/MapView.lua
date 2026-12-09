--!strict
-- 2D street map (port of cutscene.js mapView): roads as rotated frames, glossed street labels, POIs,
-- an optional highlighted route and from/to pins. Used by the phone 地圖 app and the ride cutscene.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Route = require(Shared.Route)
local Seg = require(Shared.Seg)
local Ui = require(script.Parent.Ui)
local GlossText = require(script.Parent.GlossText)

local MapView = {}

export type Opts = {
	routeIds: { string }?, -- node ids of the route to highlight
	points: { { number } }?, -- or explicit points {{x,y},...}
	from: string?,
	to: string?,
	toLabel: { any }?,
	fromLabel: { any }?,
	ctx: string?,
	labels: boolean?, -- street names (default true)
}

export type Map = {
	frame: Frame,
	stage: Frame,
	pos: (x: number, y: number) -> UDim2,
	points: { Vector2 },
}

function MapView.new(parent: Instance, o: Opts): Map
	local bx, by, bs = Route.bounds()
	local function pos(x: number, y: number): UDim2
		return UDim2.fromScale((x - bx) / bs, (y - by) / bs)
	end

	local frame = Instance.new("Frame")
	frame.Name = "Map"
	frame.BackgroundColor3 = Color3.fromHex("#0c111b")
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(1, 1)
	frame.LayoutOrder = Ui.nextOrder()
	frame.ClipsDescendants = true
	Ui.corner(frame, 12)
	local ar = Instance.new("UIAspectRatioConstraint")
	ar.AspectRatio = 1
	ar.Parent = frame
	local stage = Instance.new("Frame")
	stage.BackgroundTransparency = 1
	stage.Size = UDim2.fromScale(1, 1)
	stage.Parent = frame

	local function line(a: Vector2, b: Vector2, color: Color3, thick: number, z: number, transparency: number?)
		local mid = (a + b) / 2
		local d = b - a
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BorderSizePixel = 0
		f.BackgroundColor3 = color
		f.BackgroundTransparency = transparency or 0
		f.Position = pos(mid.X, mid.Y)
		f.Size = UDim2.new(d.Magnitude / bs, thick, 0, thick)
		f.Rotation = math.deg(math.atan2(d.Y, d.X))
		f.ZIndex = z
		Ui.corner(f, thick // 2)
		f.Parent = stage
	end

	for _, e in Route.edges do
		local a, b = Vector2.new(e.a.x, e.a.y), Vector2.new(e.b.x, e.b.y)
		line(a, b, Color3.fromHex("#05080e"), 9, 1)
		line(a, b, Color3.fromHex("#39435a"), 6, 2)
	end

	-- route
	local pts: { Vector2 } = {}
	if o.points then
		for _, p in o.points do
			table.insert(pts, Vector2.new(p[1], p[2]))
		end
	elseif o.routeIds then
		for _, id in o.routeIds do
			local n = Route.nodes[id]
			if n then
				table.insert(pts, Vector2.new(n.x, n.y))
			end
		end
	end
	for i = 2, #pts do
		line(pts[i - 1], pts[i], Color3.fromHex("#ff5a28"), 12, 3, 0.65)
		line(pts[i - 1], pts[i], Color3.fromHex("#ff6a2b"), 5, 4)
	end

	-- street labels (glossed, no readings)
	if o.labels ~= false then
		for _, l in Route.labels do
			local holder = Instance.new("Frame")
			holder.BackgroundColor3 = Color3.fromHex("#0c111b")
			holder.BackgroundTransparency = 0.25
			holder.AnchorPoint = Vector2.new(0.5, 0.5)
			holder.AutomaticSize = Enum.AutomaticSize.XY
			holder.Size = UDim2.fromOffset(0, 0)
			holder.Position = pos(l.x, l.y)
			holder.ZIndex = 5
			Ui.corner(holder, 4)
			Ui.pad(holder, 1, 3)
			GlossText.render(holder, Seg.asSegs(l.street), { ruby = false, hanSize = 11, wrap = false, ctx = o.ctx, color = Color3.fromHex("#aab3c3") })
			holder.Parent = stage
		end
	end

	-- places
	local function poi(loc: string, color: Color3)
		local n = Route.nodeFor(loc)
		if not n then
			return
		end
		local d = Instance.new("Frame")
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Size = UDim2.fromOffset(10, 10)
		d.Position = pos(n.x, n.y)
		d.BackgroundColor3 = color
		d.ZIndex = 6
		Ui.corner(d, 5)
		Ui.stroke(d, Color3.new(1, 1, 1), 1.5)
		d.Parent = stage
	end
	poi("apartment", Color3.fromHex("#4ea3ff"))
	poi("learning-center", Color3.fromHex("#b67cff"))
	for _, rid in { "milkshack", "ama", "yansuji" } do
		poi("shop:" .. rid, Color3.fromHex("#ffb020"))
	end

	local function pin(loc: string?, color: Color3, segs: { any }?)
		if not loc then
			return
		end
		local n = Route.nodeFor(loc)
		if not n then
			return
		end
		local p = Instance.new("Frame")
		p.AnchorPoint = Vector2.new(0.5, 1)
		p.BackgroundTransparency = 1
		p.AutomaticSize = Enum.AutomaticSize.XY
		p.Size = UDim2.fromOffset(0, 0)
		p.Position = pos(n.x, n.y)
		p.ZIndex = 8
		Ui.list(p, 2, false, Enum.HorizontalAlignment.Center)
		if segs and #segs > 0 then
			local lab = Instance.new("Frame")
			lab.BackgroundColor3 = color
			lab.AutomaticSize = Enum.AutomaticSize.XY
			lab.Size = UDim2.fromOffset(0, 0)
			lab.LayoutOrder = 1
			Ui.corner(lab, 6)
			Ui.pad(lab, 2, 5)
			GlossText.render(lab, segs, { ruby = false, hanSize = 12, wrap = false, ctx = o.ctx, color = Color3.new(1, 1, 1) })
			lab.Parent = p
		end
		local dot = Instance.new("Frame")
		dot.Size = UDim2.fromOffset(14, 14)
		dot.BackgroundColor3 = color
		dot.LayoutOrder = 2
		Ui.corner(dot, 7)
		Ui.stroke(dot, Color3.new(1, 1, 1), 2)
		dot.Parent = p
		p.Parent = stage
	end
	pin(o.from, Color3.fromHex("#4ea3ff"), o.fromLabel or { Seg.S("你在這裡") })
	pin(o.to, Color3.fromHex("#ff5a1f"), o.toLabel or { Seg.S("目的地") })

	frame.Parent = parent
	return { frame = frame, stage = stage, pos = pos, points = pts }
end

return MapView
