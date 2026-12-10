--!strict
-- Builds the whole city from data/city.json (via Shared.CityMap): ground, carriageways for roads,
-- streets, lanes (巷) and alleys (弄), sidewalks and intersections from the street graph, low-poly
-- façades along every frontage, and detailed buildings for each delivery address, each restaurant
-- branch, the player's home and the learning center.
--
-- Everything goes into chunk Models (CHUNK metres square) under workspace.TaipeiWorld.City so
-- StreamingEnabled can stream the city in pieces. Buildings are Atomic models.
--
-- CityWorld.build(parent) -> {
--   sites = { [recordId] = { door: CFrame, front: CFrame } },   -- door: just outside the door, facing it
--   home = { door: CFrame, bike: CFrame },
--   learning = { door: CFrame },
-- }
-- Prompts carry InteractId: "door:<addressId>", "kiosk:<restaurantId>", "home", "learning-center".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CityMap = require(ReplicatedStorage.Shared.CityMap)
local Build = require(script.Parent.Build)
local Props = require(script.Parent.Props)

local M = CityMap.M
assert(M == Build.M, "CityMap.M and Build.M must match")

local CityWorld = {}

local CHUNK = 100 -- metres
local CURB = 0.15 -- sidewalk height, metres
local EPS = 0.05

local WALLS = { 0xb8b2a6, 0x9e9a92, 0xc4bcae, 0x8f8b84, 0xa9a196 } -- bare concrete
-- the small square tiles of 1970s-80s Taipei walk-ups: beige, grey, salmon pink, mint, cream, brown
local TILE_WALLS = { 0xd8cdb8, 0xa8aaa6, 0xc9a59a, 0x9fbfb0, 0xe2d8c0, 0x9a7a62, 0xa9b6be, 0xc8b49a, 0xb7c4b0 }
local PLASTER_WALLS = { 0xd6d0c4, 0xbfb6a6, 0xe3ddd1, 0xcab89c, 0xa8b0a8 }
-- { name, board colour, lit interior colour (muted: Neon brightens it), text colour }
local GENERIC_SIGNS = {
	{ "便當", 0xb5171c, 0x8c7458 }, { "早餐店", 0xe8a80c, 0x8c7c5c, 0x3a2410 }, { "洗衣店", 0x2a6fa8, 0x7a8c9a },
	{ "機車行", 0x333a44, 0x6c6a64, 0xffd23a }, { "咖啡", 0x4a3020, 0x8a6a48, 0xf2e2c6 }, { "文具", 0x1d3a6a, 0x88847a },
	{ "牙醫診所", 0x1a8a4a, 0x9aa8a8 }, { "豆花", 0xf2e6c8, 0x8c7c5c, 0x6a3a1a }, { "牛肉麵", 0x9a1a14, 0x8c7458, 0xffe08a },
	{ "水果行", 0x3f7f25, 0x8c8458 }, { "眼鏡行", 0x22262c, 0x8a96a0 }, { "二手書店", 0x6a4a2a, 0x8c7458 },
	{ "火鍋", 0xa8231b, 0x8c6448, 0xffe08a }, { "理髮", 0x2c4a7a, 0x8a96a0 }, { "手搖飲", 0x2a8a7a, 0x8a9a7c },
	{ "藥局", 0x1a7a44, 0x9aa8a0 }, { "滷味", 0x7a2a14, 0x8c6c48, 0xffd27a }, { "水煎包", 0xd8641c, 0x8c7458 },
	{ "自助餐", 0xc0392b, 0x8c7c5c }, { "便利商店", 0xf4f4f0, 0x9aa4ac, 0x1d4f91 }, { "小吃", 0xe0b020, 0x8c7458, 0x5a1a10 },
	{ "鍋貼", 0x8a2be2, 0x8c7458 }, { "冰店", 0x3a9ad8, 0x8a9aa8 }, { "麵包店", 0xc88a3a, 0x9a8460, 0x3a2410 },
}
local BRAND_COLOR = { milkshack = 0x8fae2b, ama = 0xb5171c, yansuji = 0xe8a80c }
local SCOOTER_COLORS = { 0xc23b2a, 0x2a6fa8, 0xe8e4da, 0x2a2a2a, 0x8fae2b, 0x9a9aa0 }
local LEARNING = { ent = "sd", d = 250, side = "R", w = 14 }

-- ---------- geometry helpers (metres, city coords) ----------
type Rect = { x0: number, y0: number, x1: number, y1: number }

local function sideNormal(dx: number, dy: number, side: string): (number, number)
	-- left of the direction of travel with y pointing south (as in gen_city.py)
	if side == "L" then
		return dy, -dx
	end
	return -dy, dx
end

local function rectOf(ax: number, ay: number, bx: number, by: number): Rect
	return { x0 = math.min(ax, bx), y0 = math.min(ay, by), x1 = math.max(ax, bx), y1 = math.max(ay, by) }
end

local function overlaps(a: Rect, b: Rect): boolean
	return a.x0 < b.x1 - EPS and b.x0 < a.x1 - EPS and a.y0 < b.y1 - EPS and b.y0 < a.y1 - EPS
end

-- Corridors (carriageway + sidewalks) of every edge, bucketed on a coarse grid for quick overlap tests.
local corridors: { { rect: Rect, edge: string } } = {}
local buckets: { [number]: { number } } = {}
local BUCKET = 50
local function bkey(i: number, j: number): number
	return i * 1000 + j
end
local function eachBucket(r: Rect, fn: (number) -> ())
	for i = math.floor(r.x0 / BUCKET), math.floor(r.x1 / BUCKET) do
		for j = math.floor(r.y0 / BUCKET), math.floor(r.y1 / BUCKET) do
			fn(bkey(i, j))
		end
	end
end

local function buildCorridors()
	for _, e in CityMap.data.edges do
		local a, b, dx, dy = CityMap.edgeGeom(e)
		local hc = CityMap.halfCorridor(CityMap.kindOf(e))
		local nx, ny = -dy, dx
		local r = rectOf(a.x + nx * hc, a.y + ny * hc, b.x - nx * hc, b.y - ny * hc)
		table.insert(corridors, { rect = r, edge = e.id })
		local idx = #corridors
		eachBucket(r, function(k)
			local list = buckets[k] or {}
			buckets[k] = list
			table.insert(list, idx)
		end)
	end
end

-- Is rect r clear of every corridor (except the ones in `ignore`)?
local function clear(r: Rect, ignore: { [string]: boolean }?): boolean
	local ok = true
	local seen = {}
	eachBucket(r, function(k)
		if not ok then
			return
		end
		for _, idx in buckets[k] or {} do
			if not seen[idx] then
				seen[idx] = true
				local c = corridors[idx]
				if not (ignore and ignore[c.edge]) and overlaps(r, c.rect) then
					ok = false
					return
				end
			end
		end
	end)
	return ok
end

-- Footprint of a building on the building line of edge-side, t in [ta, tb] along the edge, depth D.
local function footprint(e: any, side: string, ta: number, tb: number, D: number): Rect
	local a, _, dx, dy = CityMap.edgeGeom(e)
	local nx, ny = sideNormal(dx, dy, side)
	local hc = CityMap.halfCorridor(CityMap.kindOf(e))
	local p0x, p0y = a.x + dx * ta + nx * hc, a.y + dy * ta + ny * hc
	local p1x, p1y = a.x + dx * tb + nx * (hc + D), a.y + dy * tb + ny * (hc + D)
	return rectOf(p0x, p0y, p1x, p1y)
end

-- Largest depth (<= want) that keeps the footprint out of other streets.
local function fitDepth(e: any, side: string, ta: number, tb: number, want: number): number
	local ignore = { [e.id] = true }
	local D = want
	while D >= 3 do
		if clear(footprint(e, side, ta, tb, D), ignore) then
			return D
		end
		D -= 1.5
	end
	return 0
end

-- ---------- node analysis: how far each frontage must stop short of a junction ----------
type NodeInfo = { wX: number, wY: number, perp: boolean }

local function isNS(e: any): boolean
	local a, b = CityMap.nodes[e.a], CityMap.nodes[e.b]
	return math.abs(a.x - b.x) < math.abs(a.y - b.y)
end

local function otherEnd(e: any, nodeId: string): any
	return CityMap.nodes[if e.a == nodeId then e.b else e.a]
end

-- Trim at node for edge e: (carriageway trim, trim on side L, trim on side R).
local function trims(e: any, nodeId: string): (number, number, number)
	local _, _, dx, dy = CityMap.edgeGeom(e)
	local n = CityMap.nodes[nodeId]
	local road, tl, tr = 0, 0, 0
	for _, p in CityMap.nodeEdges[nodeId] do
		if p ~= e and isNS(p) ~= isNS(e) then
			local kind = CityMap.kindOf(p)
			road = math.max(road, CityMap.width(kind) / 2)
			local o = otherEnd(p, nodeId)
			local lx, ly = sideNormal(dx, dy, "L")
			local s = (o.x - n.x) * lx + (o.y - n.y) * ly
			local hc = CityMap.halfCorridor(kind)
			if s > 0 then
				tl = math.max(tl, hc)
			else
				tr = math.max(tr, hc)
			end
		end
	end
	return road, tl, tr
end

-- ---------- chunked output ----------
local root: Model
local chunks: { [number]: Model } = {}
local counts = { buildings = 0, sites = 0, lamps = 0, signs = 0, trees = 0, signals = 0 }

local function chunkAt(x: number, y: number): Model
	local i, j = math.floor(x / CHUNK), math.floor(y / CHUNK)
	local k = i * 1000 + j
	local c = chunks[k]
	if not c then
		c = Instance.new("Model")
		c.Name = ("C_%d_%d"):format(i, j)
		c.ModelStreamingMode = Enum.ModelStreamingMode.Default
		c.Parent = root
		chunks[k] = c
	end
	return c
end

-- Models are assembled outside the DataModel and parented once (far cheaper than part-by-part).
local DETACHED = Instance.new("Folder")
local function place(b: Build.Builder, x: number, y: number)
	b.model.Parent = chunkAt(x, y)
end

local function part(parent: Instance, color: number, size: Vector3, cf: CFrame, mat: Enum.Material?, name: string?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = Build.hex(color)
	p.Material = mat or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanTouch = false
	if name then
		p.Name = name
	end
	p.Parent = parent
	return p
end

-- A flat strip on the ground between two city points (axis-aligned), width w (m), top at height h (m).
local function strip(parent: Instance, color: number, ax: number, ay: number, bx: number, by: number, w: number, h: number, mat: Enum.Material?, name: string?): Part?
	local L = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
	if L < 0.05 or w < 0.05 then
		return nil
	end
	local mid = CityMap.toWorld((ax + bx) / 2, (ay + by) / 2)
	local alongX = math.abs(bx - ax) > math.abs(by - ay)
	local thick = 1
	local size = if alongX then Vector3.new(L * M, thick, w * M) else Vector3.new(w * M, thick, L * M)
	return part(parent, color, size, CFrame.new(mid.X, h * M - thick / 2, mid.Z), mat, name)
end

-- Builder frame for a building standing on the line of `side` of edge e at t: +z faces the street.
local function frameAt(e: any, side: string, t: number): (CFrame, number, number)
	local a, _, dx, dy = CityMap.edgeGeom(e)
	local nx, ny = sideNormal(dx, dy, side)
	local hc = CityMap.halfCorridor(CityMap.kindOf(e))
	local px, py = a.x + dx * t + nx * hc, a.y + dy * t + ny * hc
	local pos = CityMap.toWorld(px, py)
	local into = Vector3.new(nx, 0, ny)
	return CFrame.lookAt(pos, pos + into), px, py
end

local function surfaceText(p: BasePart, text: string, fg: Color3, both: boolean?, maxDist: number?, font: Enum.Font?)
	local faces = if both then { Enum.NormalId.Front, Enum.NormalId.Back } else { Enum.NormalId.Back }
	for _, face in faces do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 30
		gui.LightInfluence = 0
		gui.MaxDistance = maxDist or 160
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Size = UDim2.fromScale(0.92, 0.84)
		l.Position = UDim2.fromScale(0.04, 0.08)
		l.TextScaled = true
		l.Font = font or Enum.Font.GothamBold
		l.TextColor3 = fg
		l.Text = text
		l.Parent = gui
		gui.Parent = p
	end
end

-- Blue house-number plate (門牌): street/lane line on top, big number below. Local frame of b.
local function housePlate(b: Build.Builder, label: string, no: number, x: number, y: number, z: number?)
	local z0 = z or 0
	local p = b:box(0x1f4e9c, x - 0.32, y - 0.2, z0, x + 0.32, y + 0.2, z0 + 0.04, { collide = false, name = "HousePlate" })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0.3
	gui.MaxDistance = 90
	local top = Instance.new("TextLabel")
	top.BackgroundTransparency = 1
	top.Size = UDim2.fromScale(0.94, 0.36)
	top.Position = UDim2.fromScale(0.03, 0.04)
	top.TextScaled = true
	top.Font = Enum.Font.GothamBold
	top.TextColor3 = Color3.new(1, 1, 1)
	top.Text = label
	top.Parent = gui
	local big = Instance.new("TextLabel")
	big.BackgroundTransparency = 1
	big.Size = UDim2.fromScale(0.94, 0.56)
	big.Position = UDim2.fromScale(0.03, 0.42)
	big.TextScaled = true
	big.Font = Enum.Font.GothamBlack
	big.TextColor3 = Color3.new(1, 1, 1)
	big.Text = tostring(no) .. "號"
	big.Parent = gui
	gui.Parent = p
end

local function houseNo(d: number, side: string): number
	return 2 * math.floor(d / (CityMap.data.houseSpacing :: number)) + (if side == "L" then 1 else 2)
end

-- ---------- ground, carriageways, sidewalks, junctions ----------
local function buildStreets()
	local W, H = CityMap.data.width :: number, CityMap.data.height :: number
	-- ground tiles (one per chunk; parts are capped at 2048 studs)
	for i = 0, math.ceil(W / CHUNK) - 1 do
		for j = 0, math.ceil(H / CHUNK) - 1 do
			local c = chunkAt(i * CHUNK + 1, j * CHUNK + 1)
			local mid = CityMap.toWorld(i * CHUNK + CHUNK / 2, j * CHUNK + CHUNK / 2)
			part(c, 0x3a3c40, Vector3.new(CHUNK * M, 2, CHUNK * M), CFrame.new(mid.X, -0.15 - 1, mid.Z), Enum.Material.Concrete, "Ground")
		end
	end

	local ASPHALT = { road = 0x2b2d31, street = 0x33353a, lane = 0x4a4b4d, alley = 0x56575a }
	for _, e in CityMap.data.edges do
		local kind = CityMap.kindOf(e)
		local a, b, dx, dy = CityMap.edgeGeom(e)
		local ra, la, rra = trims(e, e.a)
		local rb, lb, rrb = trims(e, e.b)
		local w = CityMap.width(kind)
		local c = chunkAt((a.x + b.x) / 2, (a.y + b.y) / 2)
		strip(c, ASPHALT[kind], a.x + dx * ra, a.y + dy * ra, b.x - dx * rb, b.y - dy * rb, w, 0, Enum.Material.Asphalt, "Road_" .. e.id)
		-- markings: double yellow on roads, a white centre line on streets, white edge lines on both
		local function line(color: number, off: number, wdt: number)
			local px, py = -dy * off, dx * off
			local cl = strip(c, color, a.x + dx * (ra + 2) + px, a.y + dy * (ra + 2) + py, b.x - dx * (rb + 2) + px, b.y - dy * (rb + 2) + py, wdt, 0.012, Enum.Material.SmoothPlastic, "Line")
			if cl then
				cl.CanCollide = false
				cl.CanQuery = false
				cl.CastShadow = false
			end
		end
		if kind == "road" then
			line(0xd8a92a, 0.14, 0.12)
			line(0xd8a92a, -0.14, 0.12)
		elseif kind == "street" then
			line(0xd8d8d2, 0, 0.12)
		end
		if kind == "road" or kind == "street" then
			line(0xcfcfca, w / 2 - 0.5, 0.12)
			line(0xcfcfca, -(w / 2 - 0.5), 0.12)
		end
		-- sidewalks
		local sw = CityMap.SIDEWALK[kind] or 0
		if sw > 0 then
			for _, side in { "L", "R" } do
				local nx, ny = sideNormal(dx, dy, side)
				local off = w / 2 + sw / 2
				local t0 = if side == "L" then la else rra
				local t1 = if side == "L" then lb else rrb
				strip(c, if kind == "road" then 0x8a7d72 else 0x8f8a84, a.x + dx * t0 + nx * off, a.y + dy * t0 + ny * off, b.x - dx * t1 + nx * off, b.y - dy * t1 + ny * off, sw, CURB, Enum.Material.CeramicTiles, "Sidewalk")
				-- curb edge: painted red (no stopping) on streets, yellow on roads
				local co = w / 2 + 0.1
				local curb = strip(c, if kind == "road" then 0xc8a030 else 0xa8382e, a.x + dx * t0 + nx * co, a.y + dy * t0 + ny * co, b.x - dx * t1 + nx * co, b.y - dy * t1 + ny * co, 0.2, CURB + 0.005, Enum.Material.Concrete, "Curb")
				if curb then
					curb.CanCollide = false
				end
			end
		end
	end

	-- junction patches: fill the square where carriageways cross
	for id, n in CityMap.nodes do
		local wx, wy = 0, 0
		local perp = false
		local list = CityMap.nodeEdges[id]
		for _, e in list do
			local w = CityMap.width(CityMap.kindOf(e))
			if isNS(e) then
				wx = math.max(wx, w)
			else
				wy = math.max(wy, w)
			end
		end
		for _, e in list do
			for _, f in list do
				if isNS(e) ~= isNS(f) then
					perp = true
				end
			end
		end
		if perp then
			local p = CityMap.toWorld(n.x, n.y)
			local kind = "lane"
			for _, e in list do
				local k = CityMap.kindOf(e)
				if CityMap.width(k) > CityMap.width(kind) then
					kind = k
				end
			end
			local ASPH = { road = 0x2b2d31, street = 0x33353a, lane = 0x4a4b4d, alley = 0x56575a }
			part(chunkAt(n.x, n.y), ASPH[kind], Vector3.new(wx * M, 1, wy * M), CFrame.new(p.X, -0.5, p.Z), Enum.Material.Asphalt, "Junction")
			-- zebra crossings where two roads/streets meet
			if wx >= 12 and wy >= 12 then
				local zc = chunkAt(n.x, n.y)
				for _, s in { -1, 1 } do
					for k = -3, 3 do
						local z1 = part(zc, 0xe8e8e8, Vector3.new(0.6 * M, 0.05, 3 * M), CFrame.new(p.X + k * 1.3 * M, 0.02, p.Z + s * (wy / 2 + 2) * M), nil, "Zebra")
						z1.CanCollide = false
						local z2 = part(zc, 0xe8e8e8, Vector3.new(3 * M, 0.05, 0.6 * M), CFrame.new(p.X + s * (wx / 2 + 2) * M, 0.02, p.Z + k * 1.3 * M), nil, "Zebra")
						z2.CanCollide = false
					end
				end
			end
		end
	end
end

-- ---------- street furniture ----------
local function lamp(c: Instance, x: number, y: number, toRoadX: number, toRoadY: number)
	local p = CityMap.toWorld(x, y)
	local pole = part(c, 0x4b5058, Vector3.new(0.18 * M, 6 * M, 0.18 * M), CFrame.new(p.X, CURB * M + 3 * M, p.Z), Enum.Material.Metal, "LampPole")
	local hx, hz = p.X + toRoadX * 1.2 * M, p.Z + toRoadY * 1.2 * M
	part(c, 0x4b5058, Vector3.new(math.max(math.abs(toRoadX) * 1.4, 0.12) * M, 0.12 * M, math.max(math.abs(toRoadY) * 1.4, 0.12) * M), CFrame.new((p.X + hx) / 2, 6.1 * M, (p.Z + hz) / 2), Enum.Material.Metal)
	part(c, 0x3a3e44, Vector3.new(0.62 * M, 0.12 * M, 0.62 * M), CFrame.new(hx, 6.1 * M, hz), Enum.Material.Metal, "LampHood").CanCollide = false
	local head = part(c, 0xffd9a0, Vector3.new(0.46 * M, 0.08 * M, 0.46 * M), CFrame.new(hx, 6.0 * M, hz), Enum.Material.Neon, "LampHead")
	head.CanCollide = false
	head.CastShadow = false
	local l = Instance.new("SpotLight")
	l.Face = Enum.NormalId.Bottom
	l.Angle = 120
	l.Range = 14 * M
	l.Brightness = 1.6
	l.Color = Color3.fromRGB(255, 214, 150)
	l.Parent = head
	pole.CastShadow = false
	counts.lamps += 1
end

-- Street tree (行道樹) in a tree pit at the curb edge: trunk plus two leafy balls, canopy non-colliding.
local LEAF = { 0x3f6b3a, 0x4a7a3c, 0x365f34, 0x557f41 }
local function tree(c: Instance, x: number, y: number, rng: Random)
	local p = CityMap.toWorld(x, y)
	local g = CURB * M
	part(c, 0x3a332c, Vector3.new(1.1 * M, 0.04 * M, 1.1 * M), CFrame.new(p.X, g + 0.02 * M, p.Z), Enum.Material.Ground, "TreePit").CanCollide = false
	local trunkH = rng:NextNumber(2.6, 3.4)
	local trunk = part(c, 0x5a4636, Vector3.new(0.26 * M, trunkH * M, 0.26 * M), CFrame.new(p.X, g + trunkH / 2 * M, p.Z), Enum.Material.Wood, "Trunk")
	trunk.CastShadow = false
	local leaf = LEAF[rng:NextInteger(1, #LEAF)]
	local r1 = rng:NextNumber(2.4, 3.2)
	for i, sz in { r1, r1 * 0.72 } do
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Anchored = true
		ball.CanCollide = false
		ball.CanTouch = false
		ball.CanQuery = false
		ball.CastShadow = false
		ball.Material = Enum.Material.LeafyGrass
		ball.Color = Build.hex(leaf):Lerp(Color3.new(0, 0, 0), (i - 1) * 0.12)
		ball.Size = Vector3.one * sz * M
		local ox, oz = rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.4, 0.4)
		ball.CFrame = CFrame.new(p.X + ox * M, g + (trunkH + sz * 0.3 + (i - 1) * 0.7) * M, p.Z + oz * M)
		ball.Name = "Canopy"
		ball.Parent = c
	end
	counts.trees += 1
end

-- Traffic signal on a corner: pole, an arm reaching over the road, and a 3-lamp head (one lit).
local function signal(c: Instance, x: number, y: number, armX: number, armY: number, reach: number, lit: number)
	local p = CityMap.toWorld(x, y)
	local g = CURB * M
	local poleH = 5.6
	local pole = part(c, 0x5d636b, Vector3.new(0.2 * M, poleH * M, 0.2 * M), CFrame.new(p.X, g + poleH / 2 * M, p.Z), Enum.Material.Metal, "SignalPole")
	pole.CastShadow = false
	local ex, ez = p.X + armX * reach * M, p.Z + armY * reach * M
	local arm = part(c, 0x5d636b, Vector3.new(math.max(math.abs(armX) * reach, 0.14) * M, 0.14 * M, math.max(math.abs(armY) * reach, 0.14) * M), CFrame.new((p.X + ex) / 2, g + (poleH - 0.2) * M, (p.Z + ez) / 2), Enum.Material.Metal, "SignalArm")
	arm.CanCollide = false
	arm.CastShadow = false
	-- the head faces along the arm's road (traffic approaching), lamps in a horizontal row
	local along = Vector3.new(armX, 0, armY)
	local head = part(c, 0x22252a, Vector3.new(0.42 * M, 0.42 * M, 1.3 * M), CFrame.lookAt(Vector3.new(ex, g + (poleH - 0.55) * M, ez), Vector3.new(ex, g + (poleH - 0.55) * M, ez) + along) * CFrame.Angles(0, math.pi / 2, 0), Enum.Material.Metal, "SignalHead")
	head.CanCollide = false
	head.CastShadow = false
	local colors = { 0xff3b2f, 0xffc21a, 0x2fe06a }
	for i, col in colors do
		local on = i == lit
		local l = part(c, if on then col else 0x2b2d30, Vector3.new(0.3 * M, 0.3 * M, 0.06 * M), head.CFrame * CFrame.new(0, 0, (i - 2) * 0.4 * M) * CFrame.new(0.22 * M, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), if on then Enum.Material.Neon else Enum.Material.SmoothPlastic, "SignalLamp")
		l.CanCollide = false
		l.CastShadow = false
	end
	counts.signals += 1
end

-- Red (express) and green (ordinary) postboxes side by side on the sidewalk.
local function postboxes(c: Instance, x: number, y: number, dx: number, dy: number)
	for i, col in { 0xc8261e, 0x2b7a3a } do
		local p = CityMap.toWorld(x + dx * (i - 1.5) * 0.6, y + dy * (i - 1.5) * 0.6)
		local body = part(c, col, Vector3.new(0.5 * M, 1.05 * M, 0.5 * M), CFrame.new(p.X, (CURB + 0.6) * M, p.Z), Enum.Material.SmoothPlastic, "Postbox")
		body.CanCollide = false
		local top = Instance.new("Part")
		top.Shape = Enum.PartType.Cylinder
		top.Anchored = true
		top.CanCollide = false
		top.CanTouch = false
		top.Color = Build.hex(col)
		top.Material = Enum.Material.SmoothPlastic
		top.Size = Vector3.new(0.5 * M, 0.5 * M, 0.5 * M)
		top.CFrame = CFrame.new(p.X, (CURB + 1.12) * M, p.Z) * CFrame.Angles(0, if math.abs(dx) > 0.5 then math.pi / 2 else 0, 0)
		top.Parent = c
	end
end

local function streetSign(c: Instance, x: number, y: number, labels: { { text: string, alongX: boolean, blue: boolean } })
	local p = CityMap.toWorld(x, y)
	part(c, 0x5a6068, Vector3.new(0.12 * M, 3.6 * M, 0.12 * M), CFrame.new(p.X, 1.8 * M, p.Z), Enum.Material.Metal, "SignPole")
	for i, lb in labels do
		local len = math.clamp(utf8.len(lb.text) :: number * 0.32 + 0.3, 1.2, 4)
		local size = if lb.alongX then Vector3.new(len * M, 0.38 * M, 0.05 * M) else Vector3.new(0.05 * M, 0.38 * M, len * M)
		local cf = CFrame.new(p.X, (3.2 + (i - 1) * 0.45) * M, p.Z)
		local plate = part(c, if lb.blue then 0x1f4e9c else 0x1d6b3a, size, cf, nil, "StreetSign")
		plate.CanCollide = false
		local gface = if lb.alongX then { Enum.NormalId.Front, Enum.NormalId.Back } else { Enum.NormalId.Left, Enum.NormalId.Right }
		for _, face in gface do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 40
			gui.LightInfluence = 0
			gui.MaxDistance = 200
			local l = Instance.new("TextLabel")
			l.BackgroundTransparency = 1
			l.Size = UDim2.fromScale(0.94, 0.86)
			l.Position = UDim2.fromScale(0.03, 0.07)
			l.TextScaled = true
			l.Font = Enum.Font.GothamBold
			l.TextColor3 = Color3.new(1, 1, 1)
			l.Text = lb.text
			l.Parent = gui
			gui.Parent = plate
		end
	end
	counts.signs += 1
end

local function buildFurniture()
	local treeRng = Random.new(20261210)
	-- lamps on roads and streets every ~32 m, alternating sides
	for _, ent in CityMap.data.entities do
		if ent.kind == "road" or ent.kind == "street" then
			local n = 0
			for _, eid in ent.edges do
				local e = CityMap.edges[eid]
				local a, _, dx, dy = CityMap.edgeGeom(e)
				local _, la, ra = trims(e, e.a)
				local _, lb, rb = trims(e, e.b)
				local w = CityMap.width(ent.kind)
				local t = math.max(la, ra) + 6
				while t < e.len - math.max(lb, rb) - 4 do
					n += 1
					local side = if n % 2 == 0 then "L" else "R"
					local nx, ny = sideNormal(dx, dy, side)
					local off = w / 2 + 0.5
					local x, y = a.x + dx * t + nx * off, a.y + dy * t + ny * off
					lamp(chunkAt(x, y), x, y, -nx, -ny)
					if n % 5 == 2 then
						postboxes(chunkAt(x, y), x + dx * 1.6, y + dy * 1.6, dx, dy)
					end
					-- trees halfway to the next lamp, both sides, where the street goes on that far
					local tt = t + 16
					if tt < e.len - math.max(lb, rb) - 6 then
						for _, ts in { "L", "R" } do
							local tnx, tny = sideNormal(dx, dy, ts)
							local tx, ty = a.x + dx * tt + tnx * (w / 2 + 0.7), a.y + dy * tt + tny * (w / 2 + 0.7)
							tree(chunkAt(tx, ty), tx, ty, treeRng)
						end
					end
					t += 32
				end
			end
		end
	end

	-- street-name signs at junctions; lane/alley name signs at their mouths
	for id, n in CityMap.nodes do
		local list = CityMap.nodeEdges[id]
		local byEnt: { [string]: any } = {}
		for _, e in list do
			byEnt[e.ent] = e
		end
		local named: { { text: string, alongX: boolean, blue: boolean } } = {}
		local count = 0
		for entId, e in byEnt do
			count += 1
			local ent = CityMap.ents[entId]
			table.insert(named, { text = CityMap.entLabel(entId), alongX = not isNS(e), blue = ent.kind == "lane" or ent.kind == "alley" })
		end
		-- traffic signals where two roads/streets cross (not where a lane joins)
		local mains = 0
		for entId in byEnt do
			local k = CityMap.ents[entId].kind
			if k == "road" or k == "street" then
				mains += 1
			end
		end
		if mains >= 2 and #list >= 3 then
			local hx, hy = 0, 0 -- half-widths of the carriageways crossing here
			for _, e in list do
				local hw = CityMap.width(CityMap.kindOf(e)) / 2
				if isNS(e) then
					hx = math.max(hx, hw)
				else
					hy = math.max(hy, hw)
				end
			end
			-- two diagonal corners; each arm reaches over the street running past it
			local cx1, cy1 = n.x - hx - 0.8, n.y - hy - 0.8
			signal(chunkAt(cx1, cy1), cx1, cy1, 1, 0, hx * 0.9, 1)
			local cx2, cy2 = n.x + hx + 0.8, n.y + hy + 0.8
			signal(chunkAt(cx2, cy2), cx2, cy2, 0, -1, hy * 0.9, 3)
		end
		if count >= 2 then
			-- put the pole on the corner of the widest crossing
			local wx, wy = 0, 0
			for _, e in list do
				local hc = CityMap.halfCorridor(CityMap.kindOf(e))
				if isNS(e) then
					wx = math.max(wx, hc)
				else
					wy = math.max(wy, hc)
				end
			end
			-- pick the corner on the side of the branching lane (it's the one people look for)
			local sx, sy = 1, 1
			for entId, e in byEnt do
				local ent = CityMap.ents[entId]
				if (ent.kind == "lane" or ent.kind == "alley") and (e.a == id) then
					local o = otherEnd(e, id)
					if isNS(e) then
						sy = if o.y > n.y then 1 else -1
					else
						sx = if o.x > n.x then 1 else -1
					end
				end
			end
			local x = n.x + sx * (wx - 0.4)
			local y = n.y + sy * (wy - 0.4)
			streetSign(chunkAt(x, y), x, y, named)
		end
	end
end

-- ---------- buildings ----------
type Site = { id: string, edge: any, side: string, t: number, w: number, kind: string, rec: any }

-- ---------- façade kit ----------
-- Upper floors are drawn mostly as a SurfaceGui on the wall's street face (glass rows, lit rooms, floor
-- lines, iron-grille bars), with a few real parts for depth (grille cages, balconies, AC units, rooftop
-- tanks and tin add-ons). The GUI costs no parts and its lit windows glow at night without Neon bloom.
local FLOOR = 3.1
local GLASS_DARK = { Color3.fromRGB(14, 19, 28), Color3.fromRGB(22, 28, 40), Color3.fromRGB(30, 33, 42), Color3.fromRGB(18, 24, 30) }
local GLASS_LIT = {
	Color3.fromRGB(196, 158, 104), -- warm bulb behind curtains
	Color3.fromRGB(214, 182, 132),
	Color3.fromRGB(160, 118, 72), -- dim lamp
	Color3.fromRGB(176, 150, 112),
	Color3.fromRGB(150, 172, 190), -- fluorescent
	Color3.fromRGB(96, 112, 160), -- TV glow
}
local CAGE = Color3.fromRGB(44, 48, 54)

local function faceGui(p: BasePart, pps: number, maxDist: number, face: Enum.NormalId?): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = face or Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pps
	gui.LightInfluence = 0
	gui.MaxDistance = maxDist
	gui.ClipsDescendants = true
	gui.Parent = p
	return gui
end

-- A rectangle on a gui that covers builder-space x [gx0,gx1] × y [gy0,gy1].
type Canvas = { gui: SurfaceGui, x0: number, x1: number, y0: number, y1: number }
local function rect(cv: Canvas, color: Color3, x0: number, y0: number, x1: number, y1: number, transparency: number?): Frame
	local W, H = cv.x1 - cv.x0, cv.y1 - cv.y0
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.Position = UDim2.fromScale((x0 - cv.x0) / W, (cv.y1 - y1) / H)
	f.Size = UDim2.fromScale((x1 - x0) / W, (y1 - y0) / H)
	f.Parent = cv.gui
	return f
end

-- Stripes across a frame with one UIGradient: spans = { {s, e}, ... } in 0..1, at most 4.
local function stripes(f: Frame, spans: { { number } }, colors: { Color3 }?)
	local tk = { NumberSequenceKeypoint.new(0, 1) }
	local ck = {}
	local eps = 0.002
	for i, s in spans do
		local a, b = math.max(s[1], eps * 2), math.min(s[2], 1 - eps * 2)
		table.insert(tk, NumberSequenceKeypoint.new(a - eps, 1))
		table.insert(tk, NumberSequenceKeypoint.new(a, 0))
		table.insert(tk, NumberSequenceKeypoint.new(b, 0))
		table.insert(tk, NumberSequenceKeypoint.new(b + eps, 1))
		if colors then
			local c = colors[i]
			table.insert(ck, ColorSequenceKeypoint.new(a, c))
			table.insert(ck, ColorSequenceKeypoint.new(b, c))
		end
	end
	table.insert(tk, NumberSequenceKeypoint.new(1, 1))
	local g = Instance.new("UIGradient")
	g.Transparency = NumberSequence.new(tk)
	if colors and #ck > 0 then
		table.insert(ck, 1, ColorSequenceKeypoint.new(0, ck[1].Value))
		table.insert(ck, ColorSequenceKeypoint.new(1, ck[#ck].Value))
		g.Color = ColorSequence.new(ck)
		f.BackgroundColor3 = Color3.new(1, 1, 1)
	end
	g.Parent = f
end

export type UpperOpts = {
	x0: number, -- façade extent in builder metres
	x1: number,
	firstFloor: number, -- 1 = the floor above the ground floor
	floors: number,
	z: number, -- the wall's street face
	cageChance: number,
	balconyChance: number,
	acChance: number,
	litChance: number,
}

-- Windows and the bits hung on a façade, floors firstFloor..floors-1. `wall` is the part whose Back
-- face is the street face (it must span x0..x1 and y wy0..wy1).
local function upperFloors(b: Build.Builder, wall: BasePart, wy0: number, wy1: number, o: UpperOpts, rng: Random)
	local cv: Canvas = { gui = faceGui(wall, 5, 360), x0 = o.x0, x1 = o.x1, y0 = wy0, y1 = wy1 }
	local width = o.x1 - o.x0
	local n = math.clamp(math.floor((width - 1) / 2.6), 1, 4)
	local margin = 0.5
	local slot = (width - 2 * margin) / n
	local cageAll = rng:NextNumber() < o.cageChance -- many buildings caged every floor (鐵窗)
	for f = o.firstFloor, o.floors - 1 do
		local base = f * FLOOR
		if base + 2.3 > wy1 then
			break
		end
		-- floor line (slab edge)
		rect(cv, Color3.new(0, 0, 0), o.x0, base - 0.02, o.x1, base + 0.16, 0.72)
		-- the row of windows: one frame, per-window colours and gaps from a single gradient
		local spans, cols = {}, {}
		for i = 1, n do
			local s = (margin + (i - 1) * slot + 0.25) / width
			local e = (margin + i * slot - 0.25) / width
			table.insert(spans, { s, e })
			local lit = rng:NextNumber() < o.litChance
			table.insert(cols, if lit then GLASS_LIT[rng:NextInteger(1, #GLASS_LIT)] else GLASS_DARK[rng:NextInteger(1, #GLASS_DARK)])
		end
		local gy0, gy1 = base + 0.75, base + 2.2
		local row = rect(cv, Color3.new(1, 1, 1), o.x0, gy0, o.x1, gy1)
		stripes(row, spans, cols)
		-- aluminium frames: a mullion splitting each window into two sliding panes (the floors you see
		-- up close only; higher up nobody can tell)
		local mull = {}
		for _, sp in spans do
			local c = (sp[1] + sp[2]) / 2
			table.insert(mull, { c - 0.006, c + 0.006 })
		end
		if f <= o.firstFloor + 1 then
			stripes(rect(cv, Color3.fromRGB(92, 96, 100), o.x0, gy0, o.x1, gy1), mull)
		end
		local caged = cageAll and rng:NextNumber() < 0.85
		if caged then
			-- 鐵窗: a cage of bars over the whole row, plus a real box so it has depth
			local bars = rect(cv, CAGE, o.x0 + 0.3, gy0 - 0.15, o.x1 - 0.3, gy1 + 0.15)
			local bs = {}
			for k = 1, 4 do
				local c = (k - 0.5) / 4
				table.insert(bs, { c - 0.004, c + 0.004 })
			end
			stripes(bars, bs)
			if f == o.firstFloor then -- only the cage nearest the street gets real depth
				b:box(0x3e4247, o.x0 + 0.3, gy0 - 0.2, o.z, o.x1 - 0.3, gy1 + 0.2, o.z + 0.45, { collide = false, transparency = 0.8, mat = "Metal", shadow = false })
			end
		elseif rng:NextNumber() < o.balconyChance then
			b:box(0x8f8d88, o.x0 + 0.2, base - 0.05, o.z, o.x1 - 0.2, base + 0.1, o.z + 0.9, { collide = false, mat = "Concrete" })
			b:box(0x54585e, o.x0 + 0.2, base + 0.1, o.z + 0.84, o.x1 - 0.2, base + 1.1, o.z + 0.9, { collide = false, transparency = 0.35, mat = "Metal", shadow = false })
		end
		-- window AC units hang under a window
		if rng:NextNumber() < o.acChance then
			local i = rng:NextInteger(1, n)
			local cx = o.x0 + margin + (i - 0.5) * slot
			b:box(0xdcdcd6, cx - 0.36, gy0 - 0.62, o.z, cx + 0.36, gy0 - 0.12, o.z + (if caged then 0.5 else 0.4), { collide = false, shadow = false })
		end
	end
end

-- Windows on a building's side walls (Left and Right faces of `wall`), for the end buildings of a
-- frontage whose sides face a cross street or lane; otherwise those walls are bare tile from street
-- level. The rows are symmetric, so the face's left/right orientation doesn't matter.
local function sideWindows(wall: BasePart, D: number, wy0: number, wy1: number, floors: number, litChance: number, rng: Random)
	for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
		local cv: Canvas = { gui = faceGui(wall, 5, 300, face), x0 = 0, x1 = D, y0 = wy0, y1 = wy1 }
		local n = math.clamp(math.floor((D - 1.5) / 3.2), 1, 4)
		local slot = (D - 1.5) / n
		for f = 1, floors - 1 do
			local base = f * FLOOR
			if base + 2.3 > wy1 then
				break
			end
			if base > wy0 then
				rect(cv, Color3.new(0, 0, 0), 0, base - 0.02, D, base + 0.16, 0.72)
			end
			local spans, cols = {}, {}
			for i = 1, n do
				table.insert(spans, { (0.75 + (i - 1) * slot + 0.5) / D, (0.75 + i * slot - 0.5) / D })
				local lit = rng:NextNumber() < litChance
				table.insert(cols, if lit then GLASS_LIT[rng:NextInteger(1, #GLASS_LIT)] else GLASS_DARK[rng:NextInteger(1, #GLASS_DARK)])
			end
			local gy0, gy1 = base + 0.85, base + 2.1
			if gy0 > wy0 then
				stripes(rect(cv, Color3.new(1, 1, 1), 0, gy0, D, gy1), spans, cols)
			end
		end
		-- ground floor: a grimy plinth and a high, barred bathroom window or two
		if wy0 <= 0.01 then
			rect(cv, Color3.new(0, 0, 0), 0, 0, D, 1.0, 0.82)
			local w = rect(cv, Color3.fromRGB(40, 44, 50), D * 0.3, 1.9, D * 0.3 + 0.9, 2.5)
			stripes(w, { { 0.05, 0.3 }, { 0.37, 0.63 }, { 0.7, 0.95 } })
		end
	end
end

-- Rooftop clutter: a water tank, sometimes a tin add-on (頂樓加蓋) with a blue or grey roof.
local function rooftop(b: Build.Builder, x0: number, x1: number, D: number, h: number, rng: Random)
	local w = x1 - x0
	if rng:NextNumber() < 0.55 and w > 3 then
		local tx = rng:NextNumber(x0 + 1, x1 - 1)
		local col = if rng:NextNumber() < 0.5 then 0xd9d9d2 else 0x2f6aa3
		b:cyl(col, 0.55, 1.3, tx, h + 1.0, -math.min(D * 0.4, 3), nil, { collide = false, mat = if col == 0xd9d9d2 then "Metal" else "SmoothPlastic" })
	end
	if rng:NextNumber() < 0.3 and w > 5 and D > 6 then
		local sx0 = x0 + rng:NextNumber(0.3, w * 0.3)
		local sx1 = math.min(x1 - 0.3, sx0 + w * 0.6)
		local roof = ({ 0x3d78a8, 0x8a959c, 0x6f8f7a, 0xa8653d })[rng:NextInteger(1, 4)]
		b:box(0xb8b4aa, sx0, h + 0.25, -D + 0.5, sx1, h + 2.4, -2.0, { collide = false, mat = "Metal" })
		b:box(roof, sx0 - 0.15, h + 2.4, -D + 0.4, sx1 + 0.15, h + 2.6, -1.8, { collide = false, mat = "Metal" })
	end
end

-- A lit shop sign: a board whose face is drawn by a SurfaceGui (glows evenly, never blows out).
local SIGN_FONTS = { Enum.Font.GothamBlack, Enum.Font.SourceSansBold, Enum.Font.GothamBold }
local function signBoard(b: Build.Builder, text: string, bg: number, fg: number, x0: number, y0: number, x1: number, y1: number, z: number, font: Enum.Font?, sub: string?): Part
	local p = b:box(0x1b1d21, x0, y0, z, x1, y1, z + 0.18, { collide = false, shadow = false, name = "ShopSign" })
	local gui = faceGui(p, 22, 420)
	gui.Brightness = 1.15
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = Build.hex(bg)
	f.BorderSizePixel = 0
	f.Parent = gui
	local st = Instance.new("UIStroke")
	st.Color = Build.hex(fg)
	st.Transparency = 0.55
	st.Thickness = 3
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = f
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(0.9, if sub then 0.6 else 0.8)
	l.Position = UDim2.fromScale(0.05, 0.1)
	l.TextScaled = true
	l.Font = font or Enum.Font.GothamBlack
	l.TextColor3 = Build.hex(fg)
	l.Text = text
	l.Parent = f
	if sub then
		local s = l:Clone()
		s.Font = Enum.Font.GothamMedium
		s.Text = sub
		s.Size = UDim2.fromScale(0.8, 0.2)
		s.Position = UDim2.fromScale(0.1, 0.72)
		s.Parent = f
	end
	return p
end

-- Vertical blade sign sticking out from the façade at x, from y0 up L metres: text on both faces.
local function bladeSign(b: Build.Builder, text: string, bg: number, fg: number, x: number, y0: number, L: number, z: number)
	-- a dark board reads as a black slab from down the street: swap it for its (light) text colour
	local bgc = Build.hex(bg)
	if 0.3 * bgc.R + 0.59 * bgc.G + 0.11 * bgc.B < 0.3 then
		bg, fg = fg, bg
	end
	local p = b:box(0x1b1d21, x - 0.07, y0, z, x + 0.07, y0 + L, z + 0.85, { collide = false, shadow = false, name = "BladeSign" })
	local chars = {}
	for _, cp in utf8.codes(text) do
		table.insert(chars, utf8.char(cp))
	end
	for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
		local gui = faceGui(p, 22, 420, face)
		gui.Brightness = 1.15
		local f = Instance.new("Frame")
		f.Size = UDim2.fromScale(1, 1)
		f.BackgroundColor3 = Build.hex(bg)
		f.BorderSizePixel = 0
		f.Parent = gui
		local st = Instance.new("UIStroke")
		st.Color = Build.hex(fg)
		st.Thickness = 3
		st.Transparency = 0.4
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = f
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Size = UDim2.fromScale(0.8, 0.92)
		l.Position = UDim2.fromScale(0.1, 0.04)
		l.TextScaled = true
		l.Font = Enum.Font.GothamBlack
		l.TextColor3 = Build.hex(fg)
		l.LineHeight = 0.95
		l.Text = table.concat(chars, "\n")
		l.Parent = f
	end
end

-- Rolling shutter (鐵捲門): grey metal with horizontal ribs drawn on it.
local function shutter(b: Build.Builder, rng: Random, x0: number, y0: number, x1: number, y1: number, z: number)
	local col = ({ 0x9aa0a5, 0x8c9399, 0xa9aaa4, 0x7d8a92 })[rng:NextInteger(1, 4)]
	local p = b:box(col, x0, y0, z, x1, y1, z + 0.06, { mat = "Metal" })
	local cv: Canvas = { gui = faceGui(p, 6, 160), x0 = x0, x1 = x1, y0 = y0, y1 = y1 }
	cv.gui.LightInfluence = 1
	local ribs = rect(cv, Color3.fromRGB(40, 44, 48), x0, y0, x1, y1, 0)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	local tk = { NumberSequenceKeypoint.new(0, 1) }
	for k = 1, 9 do
		local c = k / 10
		table.insert(tk, NumberSequenceKeypoint.new(c - 0.008, 1))
		table.insert(tk, NumberSequenceKeypoint.new(c, 0.55))
	end
	table.insert(tk, NumberSequenceKeypoint.new(1, 1))
	g.Transparency = NumberSequence.new(tk)
	g.Parent = ribs
	return p
end

local function plant(b: Build.Builder, x: number, z: number, rng: Random, base: number?)
	local y = base or 0
	local pot = ({ 0x8a4b32, 0x5b6a74, 0xd8d2c4, 0x3c4a3a })[rng:NextInteger(1, 4)]
	b:cyl(pot, 0.22, 0.42, x, 0.21 + y, z, nil, { collide = false })
	local leaf = ({ 0x3d6b3a, 0x4f7f3a, 0x2e5a34 })[rng:NextInteger(1, 3)]
	b:ball(leaf, 0.36 + rng:NextNumber() * 0.2, x, 0.7 + y, z, { collide = false, mat = "Grass" })
end

local function nonColliding(m: Instance)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
		end
	end
end

local function pick<T>(list: { T }, rng: Random): T
	return list[rng:NextInteger(1, #list)]
end

-- Wall finish for a walk-up: tiles (most), painted plaster or bare concrete.
local function wallFinish(rng: Random): (number, string)
	local r = rng:NextNumber()
	if r < 0.55 then
		return pick(TILE_WALLS, rng), "CeramicTiles"
	elseif r < 0.85 then
		return pick(PLASTER_WALLS, rng), "Plaster"
	end
	return pick(WALLS, rng), "Concrete"
end

local function filler(e: any, side: string, ta: number, tb: number, rng: Random, ent: any, atEnd: boolean?)
	local width = tb - ta
	local main = ent.kind == "road" or ent.kind == "street"
	local floors = if main then rng:NextInteger(4, 7) elseif ent.kind == "lane" then rng:NextInteger(3, 5) else rng:NextInteger(3, 4)
	local D = fitDepth(e, side, ta, tb, rng:NextNumber(10, 14))
	if D <= 0 then
		return
	end
	local tm = (ta + tb) / 2
	local frame, px, py = frameAt(e, side, tm)
	local b = Build.new(DETACHED, frame, "Building")
	b.model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local h = floors * FLOOR + 0.6
	local wall, mat = wallFinish(rng)
	local x0, x1 = -width / 2, width / 2
	local narrow = width < 6
	-- 騎樓: on main streets the ground floor is set back behind columns (a covered walkway)
	local arcade = main and not narrow and D > 7 and rng:NextNumber() < 0.75
	local gz = if arcade then -2.6 else 0 -- the ground-floor front
	local body
	if arcade then
		body = b:box(wall, x0, 3.4, -D, x1, h, 0, { mat = mat })
		b:box(wall, x0, 0, -D, x1, 3.4, gz, { mat = mat })
		local colW = 0.55
		b:box(wall, x0, 0, gz, x0 + colW, 3.4, 0, { mat = mat })
		b:box(wall, x1 - colW, 0, gz, x1, 3.4, 0, { mat = mat })
		if width > 11 then
			b:box(wall, -colW / 2, 0, -0.6, colW / 2, 3.4, 0, { mat = mat })
		end
		b:box(0xb9b3a8, x0 + colW, 0, gz, x1 - colW, CURB, 0, { mat = "CeramicTiles" }) -- arcade floor
		b:box(0xeef4ff, -0.6, 3.3, -1.3, 0.6, 3.36, -1.2, { glow = true, collide = false }) -- fluorescent tube
	else
		body = b:box(wall, x0, 0, -D, x1, h, 0, { mat = mat })
	end
	b:box(0x6d6a64, x0, h, -D, x1, h + 0.35, 0.08, { mat = "Concrete" }) -- parapet
	-- ground floor: a lit shop (main streets, some lanes), otherwise a shutter and a door
	local shopChance = if main then 0.55 elseif ent.kind == "lane" then 0.14 else 0
	local sx0, sx1 = x0 + (if arcade then 0.6 else 0.3), x1 - (if arcade then 0.6 else 0.3)
	if not narrow and rng:NextNumber() < shopChance then
		local s = pick(GENERIC_SIGNS, rng)
		-- lit interior: Neon brightens a colour a lot, so darken it first
		b:box(Build.hex(s[3] or 0x8c7c5c):Lerp(Color3.new(0, 0, 0), 0.38), sx0, 0.05, gz + 0.01, sx1, 2.7, gz + 0.02, { glow = true, collide = false })
		b:box(0x2a2c30, sx0, 2.7, gz + 0.01, sx1, 2.85, gz + 0.05) -- shopfront head

		if arcade then
			signBoard(b, s[1], s[2], s[4] or 0xffffff, x0 + 0.6, 2.6, x1 - 0.6, 3.38, -0.2, pick(SIGN_FONTS, rng))
		else
			signBoard(b, s[1], s[2], s[4] or 0xffffff, x0 + 0.15, 2.85, x1 - 0.15, 3.75, 0, pick(SIGN_FONTS, rng))
		end
		b:light(0xffe2b0, 7, 0.8, 0, 2.2, gz + 1.2)
		if not arcade and not main then
			-- a striped awning over the door in a lane (high, so the bike passes under)
			b:boxC(s[2], width - 0.6, 0.06, 1.0, 0, 2.7, 0.5, math.rad(18), 0, 0, { collide = false, mat = "Fabric" })
		end
	else
		shutter(b, rng, sx0, 0, math.max(sx0 + 0.5, sx1 - 1.4), 2.6, gz)
		if width >= 3 then
			b:box(({ 0x5a3a2a, 0x7b2620, 0x3c4a5a, 0x6a6e70 })[rng:NextInteger(1, 4)], sx1 - 1.2, 0, gz, sx1 - 0.1, 2.3, gz + 0.06, { mat = "Metal" })
		end
	end
	-- lanes and alleys: wall lamp, potted plants, scooters, overhead wires
	if not main then
		if rng:NextNumber() < 0.45 then
			b:box(0xfff1c8, sx1 - 0.85, 2.55, 0.0, sx1 - 0.45, 2.7, 0.2, { glow = true, collide = false })
			b:light(0xffd9a0, 8, 1.0, sx1 - 0.65, 2.45, 0.5)
		end
		if rng:NextNumber() < 0.35 then
			for k = 1, rng:NextInteger(1, 3) do
				local x = x0 + 0.5 + (k - 1) * 0.6
				if x < x1 - 1.5 then
					plant(b, x, 0.35, rng)
				end
			end
		end
		if ent.kind == "lane" and rng:NextNumber() < 0.1 then
			local sc = Props.scooter(b, rng:NextNumber(x0 + 1, x1 - 1), 0.45, 0, pick(SCOOTER_COLORS, rng))
			nonColliding(sc.model)
		end
		if rng:NextNumber() < 0.4 then
			-- cables slung across the lane
			local span = 2 * CityMap.halfCorridor(ent.kind) + 0.4
			local wy = rng:NextNumber(5.6, 7.2)
			local cx = rng:NextNumber(x0, x1)
			b:box(0x141414, cx - 0.02, wy, 0, cx + 0.02, wy + 0.04, span, { collide = false, shadow = false })
		end
	elseif not arcade and rng:NextNumber() < 0.07 then
		for k = 0, rng:NextInteger(1, 2) do
			local sx = x0 + 1 + k * 0.85
			if sx < x1 - 0.5 then
				local sc = Props.scooter(b, sx, 1.1, math.pi / 2, pick(SCOOTER_COLORS, rng))
				nonColliding(sc.model)
			end
		end
	end
	-- upper floors
	upperFloors(b, body, if arcade then 3.4 else 0, h, {
		x0 = x0,
		x1 = x1,
		firstFloor = 1,
		floors = floors,
		z = 0,
		cageChance = if main then 0.45 else 0.65,
		balconyChance = 0.3,
		acChance = 0.45,
		litChance = 0.38,
	}, rng)
	if atEnd then
		sideWindows(body, D, if arcade then 3.4 else 0, h, floors, 0.38, rng)
	end
	rooftop(b, x0, x1, D, h, rng)
	-- vertical blade signs on main streets
	if main and not narrow and rng:NextNumber() < 0.35 then
		local s = pick(GENERIC_SIGNS, rng)
		bladeSign(b, s[1], s[2], s[4] or 0xffffff, x1 - 0.6, 4.3, math.min(h - 5, 1.0 + utf8.len(s[1]) :: number * 1.05), 0)
	end
	-- house-number plate, so every building can be read, not only the ones with orders
	local dEnt = e.d0 + tm
	if arcade then
		housePlate(b, CityMap.entLabel(ent.id), houseNo(dEnt, side), x0 + 1.1, 2.2, gz)
	else
		housePlate(b, CityMap.entLabel(ent.id), houseNo(dEnt, side), x0 + 0.5, 2.2)
	end
	place(b, px, py)
	counts.buildings += 1
end

local function fillFrontage(e: any, side: string, t0: number, t1: number, rng: Random, ent: any)
	local t = t0
	while t1 - t >= 3 do
		local w = rng:NextNumber(9, 16)
		if t1 - (t + w) < 5 then
			w = t1 - t -- swallow a sliver at the end
		end
		if w > 22 then
			w = (t1 - t) / 2
		end
		filler(e, side, t, t + w, rng, ent, t == t0 or t + w >= t1 - 3)
		t += w
	end
end

-- Address / home building: narrow walk-up with a metal door, plate and intercom (floor buttons).
local function addressBuilding(site: Site, rng: Random, isHome: boolean): (CFrame, CFrame)
	local e, side = site.edge, site.side
	local hw = site.w / 2
	local D = math.max(fitDepth(e, side, site.t - hw, site.t + hw, 12), 6)
	local frame, px, py = frameAt(e, side, site.t)
	local rec = site.rec
	local b = Build.new(DETACHED, frame, if isHome then "Home" else "Address_" .. rec.id)
	b.model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local floors = math.max((rec.floor or 4) + rng:NextInteger(0, 2), 4)
	local h = floors * FLOOR + 0.6
	local wall, mat = 0xc9b8a0, "CeramicTiles"
	if not isHome then
		wall, mat = wallFinish(rng)
	end
	local w = site.w
	-- body with a recessed entrance (door at x 0.4..1.6)
	b:box(wall, -w / 2, 0, -D, w / 2, h, -1.0, { mat = mat })
	b:box(wall, -w / 2, 0, -1.0, 0.2, 3.0, 0, { mat = mat })
	b:box(wall, 1.8, 0, -1.0, w / 2, 3.0, 0, { mat = mat })
	local upper = b:box(wall, -w / 2, 3.0, -1.0, w / 2, h, 0, { mat = mat })
	b:box(0x6d6a64, -w / 2, h, -D, w / 2, h + 0.35, 0.08, { mat = "Concrete" })
	-- entrance: tiled step, metal door with a small window, light, letterboxes
	b:box(0x9a9690, 0.2, 0, -1.0, 1.8, 0.14, 0.2, { mat = "CeramicTiles" })
	b:box(0x2a2c30, 0.3, 0.12, -1.02, 1.7, 2.5, -0.98) -- door frame
	b:box(if isHome then 0x2f5d7a else ({ 0x7b2620, 0x5a3a2a, 0x3c4a5a, 0x6a6e70 })[rng:NextInteger(1, 4)], 0.4, 0.12, -1.0, 1.6, 2.4, -0.9, { mat = "Metal", name = "Door" })
	b:box(0x1d2430, 0.75, 1.6, -0.9, 1.25, 2.1, -0.88, { collide = false }) -- door window
	b:box(0xd9d9d9, 1.35, 1.1, -0.92, 1.45, 1.3, -0.86, { collide = false }) -- handle
	b:box(0xfff1c8, 0.7, 2.6, -0.98, 1.3, 2.7, -0.9, { glow = true, collide = false })
	b:light(0xffd9a0, 6, 1.2, 1.0, 2.5, -0.6)
	b:box(0xb8b2a6, -w / 2 + 0.4, 1.0, -0.02, -w / 2 + 1.3, 1.6, 0.18, { collide = false, mat = "Metal" }) -- letterboxes
	-- intercom panel (floor buttons) beside the door
	b:box(0x30343a, 1.85, 1.0, 0.0, 2.25, 1.7, 0.06, { collide = false, name = "Intercom" })
	for f = 1, math.min(floors, 6) do
		b:box(0xc9c9c9, 1.95, 1.0 + f * 0.1, 0.06, 2.15, 1.07 + f * 0.1, 0.08, { collide = false })
	end
	-- house plate and the full lane/alley line above the door
	housePlate(b, CityMap.entLabel(rec.ent), rec.no, -0.4, 2.2)
	-- upper floors: windows (GUI), balconies most floors, the odd cage and AC
	upperFloors(b, upper, 3.0, h, {
		x0 = -w / 2,
		x1 = w / 2,
		firstFloor = 1,
		floors = floors,
		z = 0,
		cageChance = 0.4,
		balconyChance = 0.75,
		acChance = 0.5,
		litChance = if isHome then 0.6 else 0.45,
	}, rng)
	rooftop(b, -w / 2, w / 2, D, h, rng)
	local kind = CityMap.kindOf(e)
	local base = if kind == "road" or kind == "street" then CURB else 0
	if rng:NextNumber() < 0.5 then
		plant(b, -w / 2 + 0.5, 0.35, rng, base)
	end
	if isHome then
		signBoard(b, "家", 0xc23b2a, 0xffffff, -0.75, 2.6, -0.05, 3.25, 0, Enum.Font.GothamBlack)
		plant(b, 2.6, 0.35, rng, base)
		plant(b, 3.2, 0.35, rng, base)
	end
	local id = if isHome then "home" else "door:" .. rec.id
	local label = if isHome then "回家 Home" else "按門鈴 Ring"
	b:prompt(id, label, 1.0, 1.2, -0.3, CityMap.addressText(rec, not isHome), 9)
	-- door spot: on the sidewalk in front of the door, facing it
	local door = b:toWorld(1.0, 0, 1.2) * CFrame.Angles(0, math.pi, 0)
	local front = b:toWorld(1.0, 0, 3.0) * CFrame.Angles(0, math.pi, 0)
	place(b, px, py)
	counts.sites += 1
	return door, front
end

local function itemNames(brandId: string, n: number): { string }
	local out = {}
	local brand = CityMap.brands[brandId]
	for _, it in (brand and brand.items) or {} do
		local nm = it.name
		local s = if typeof(nm) == "string" then nm elseif typeof(nm) == "table" then CityMap.segsText(nm) else nil
		if s and #out < n then
			table.insert(out, s)
		end
	end
	return out
end

-- Restaurant branch: open shopfront under a big lit sign, awning, warm interior, counter, menu board,
-- order kiosk.
local function restaurantBuilding(site: Site, rng: Random): (CFrame, CFrame)
	local e, side, rec = site.edge, site.side, site.rec
	local hw = site.w / 2
	local D = math.max(fitDepth(e, side, site.t - hw, site.t + hw, 12), 7)
	local frame, px, py = frameAt(e, side, site.t)
	local b = Build.new(DETACHED, frame, "Restaurant_" .. rec.id)
	b.model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local color = BRAND_COLOR[rec.brand] or 0x8a5a3a
	local w = site.w
	local floors = rng:NextInteger(4, 6)
	local h = floors * FLOOR + 0.6
	local wall, mat = wallFinish(rng)
	local inner = math.min(D, 8)
	-- shop room (ground floor): side walls, back wall, ceiling; open front
	b:box(0xe4ddd0, -w / 2, -0.02, -inner, w / 2, 0.05, 0, { mat = "CeramicTiles" }) -- floor
	b:box(0xf0e6d4, -w / 2, 0, -inner, -w / 2 + 0.25, 3.2, 0, { mat = "Plaster" })
	b:box(0xf0e6d4, w / 2 - 0.25, 0, -inner, w / 2, 3.2, 0, { mat = "Plaster" })
	b:box(0xf6efe2, -w / 2, 0, -inner - 0.25, w / 2, 3.2, -inner, { mat = "Plaster" })
	b:box(0xf7f3ea, -w / 2, 3.2, -inner, w / 2, 3.45, 0, { mat = "Plaster" })
	-- brand-coloured wainscot along the side walls
	b:box(color, -w / 2 + 0.25, 0, -inner, -w / 2 + 0.27, 1.0, 0, { collide = false })
	b:box(color, w / 2 - 0.27, 0, -inner, w / 2 - 0.25, 1.0, 0, { collide = false })
	if D > inner + 0.5 then
		b:box(wall, -w / 2, 0, -D, w / 2, 3.45, -inner - 0.25, { mat = mat })
	end
	local upper = b:box(wall, -w / 2, 3.45, -D, w / 2, h, 0, { mat = mat })
	b:box(0x6d6a64, -w / 2, h, -D, w / 2, h + 0.35, 0.08, { mat = "Concrete" })
	upperFloors(b, upper, 3.45, h, {
		x0 = -w / 2,
		x1 = w / 2,
		firstFloor = 2,
		floors = floors,
		z = 0,
		cageChance = 0.4,
		balconyChance = 0.3,
		acChance = 0.5,
		litChance = 0.5,
	}, rng)
	rooftop(b, -w / 2, w / 2, D, h, rng)
	-- warm ceiling lights
	for _, cx in { -w / 4, w / 4 } do
		b:box(0xfff2d6, cx - 0.6, 3.15, -inner / 2 - 0.1, cx + 0.6, 3.2, -inner / 2 + 0.1, { glow = true, collide = false })
	end
	b:light(0xffe6c0, 11, 1.5, 0, 2.9, -inner / 2)
	b:light(0xffd8a0, 8, 0.9, 0, 2.6, 0.8) -- spill onto the sidewalk
	-- counter across the back, menu board above it
	b:box(color, -w / 2 + 0.6, 0, -inner + 1.2, w / 2 - 2.6, 1.05, -inner + 1.9, { mat = "SmoothPlastic", name = "Counter" })
	b:box(0xeeeeee, -w / 2 + 0.6, 1.05, -inner + 1.15, w / 2 - 2.6, 1.1, -inner + 1.95, { mat = "Marble" })
	local board = b:box(0x1d1d1d, -w / 2 + 0.8, 1.8, -inner + 0.02, w / 2 - 0.8, 3.0, -inner + 0.08, { collide = false, name = "MenuBoard" })
	do
		local gui = faceGui(board, 24, 200)
		gui.Brightness = 1.1
		local f = Instance.new("Frame")
		f.Size = UDim2.fromScale(1, 1)
		f.BackgroundColor3 = Color3.fromRGB(28, 26, 24)
		f.BorderSizePixel = 0
		f.Parent = gui
		local head = Instance.new("TextLabel")
		head.BackgroundColor3 = Build.hex(color)
		head.BorderSizePixel = 0
		head.Size = UDim2.fromScale(1, 0.22)
		head.TextScaled = true
		head.Font = Enum.Font.GothamBlack
		head.TextColor3 = Color3.new(1, 1, 1)
		head.Text = "菜單  MENU"
		head.Parent = f
		local names = itemNames(rec.brand, 8)
		for i, nm in names do
			local col = (i - 1) % 2
			local r = (i - 1) // 2
			local l = Instance.new("TextLabel")
			l.BackgroundTransparency = 1
			l.Position = UDim2.fromScale(0.04 + col * 0.5, 0.27 + r * 0.18)
			l.Size = UDim2.fromScale(0.44, 0.15)
			l.TextScaled = true
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.Font = Enum.Font.GothamBold
			l.TextColor3 = Color3.fromRGB(255, 240, 210)
			l.Text = nm
			l.Parent = f
		end
	end
	-- order kiosk (the thing you use) near the front right
	local kx, kz = w / 2 - 1.3, -1.6
	b:box(0x2a2d33, kx - 0.3, 0, kz - 0.2, kx + 0.3, 1.2, kz + 0.2, { mat = "Metal" })
	local screen = b:boxC(0x7fd6ff, 0.55, 0.75, 0.05, kx, 1.5, kz + 0.1, math.rad(-12), 0, 0, { glow = true, collide = false })
	screen.Name = "KioskScreen"
	b:sign("點餐", 0.5, 0.2, kx, 1.98, kz + 0.14, { bg = color, lit = true })
	b:prompt("kiosk:" .. rec.id, "點餐 Order", kx, 1.3, kz + 0.6, CityMap.segsText(CityMap.branchSegs(rec)), 8)
	-- big lit sign with the branch name, awning below it, blade sign with the brand
	local name = CityMap.segsText(CityMap.branchSegs(rec))
	local brand = CityMap.brands[rec.brand]
	signBoard(b, name, color, 0xffffff, -w / 2 + 0.1, 3.5, w / 2 - 0.1, 4.75, 0.05, Enum.Font.GothamBlack, brand and brand.nameEn or nil)
	b:boxC(color, w - 0.3, 0.06, 1.3, 0, 3.2, 0.6, math.rad(16), 0, 0, { collide = false, mat = "Fabric" })
	b:box(0xffffff, -w / 2 + 0.15, 3.0, 1.15, w / 2 - 0.15, 3.08, 1.25, { collide = false, mat = "Fabric" }) -- awning hem
	bladeSign(b, CityMap.segsText(brand and brand.name or {}), color, 0xffffff, w / 2 - 0.45, 5.0, 3.6, 0)
	local rk = CityMap.kindOf(e)
	local rbase = if rk == "road" or rk == "street" then CURB else 0
	plant(b, -w / 2 + 0.5, 0.45, rng, rbase)
	if w > 7 then
		plant(b, w / 2 - 0.5, 0.45, rng, rbase)
	end
	housePlate(b, CityMap.entLabel(rec.ent), rec.no, -w / 2 + 0.6, 2.4)
	local door = b:toWorld(0, 0, -1.0) * CFrame.Angles(0, math.pi, 0)
	local front = b:toWorld(0, 0, 3.0) * CFrame.Angles(0, math.pi, 0)
	place(b, px, py)
	counts.sites += 1
	return door, front
end

local function learningBuilding(site: Site): CFrame
	local e, side = site.edge, site.side
	local hw = site.w / 2
	local D = math.max(fitDepth(e, side, site.t - hw, site.t + hw, 14), 8)
	local frame, px, py = frameAt(e, side, site.t)
	local b = Build.new(DETACHED, frame, "LearningCenter")
	b.model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local w = site.w
	local h = 4 * 3.1 + 0.6
	b:box(0xe9e4d6, -w / 2, 0, -D, w / 2, h, -0.6, { mat = "Concrete" })
	b:box(0x2c2e33, -w / 2, h, -D, w / 2, h + 0.3, 0.05)
	b:box(0xbfe3ff, -w / 2 + 0.6, 0.05, -0.62, w / 2 - 0.6, 2.8, -0.58, { glow = true, collide = false, transparency = 0.3 })
	b:box(0x1d4f91, -w / 2, 3.0, -0.6, w / 2, 4.2, 0.2, { glow = true })
	b:sign("學習中心", w - 2, 1.0, 0, 3.6, 0.22, { lit = true, sub = "Learning Center" })
	for f = 2, 3 do
		b:box(0x1d2430, -w / 2 + 0.6, f * 3.1 + 0.8, -0.58, w / 2 - 0.6, f * 3.1 + 2.1, -0.56, { collide = false })
	end
	b:prompt("learning-center", "進去 Enter", 0, 1.2, 0.2, "學習中心", 9)
	place(b, px, py)
	counts.sites += 1
	return b:toWorld(0, 0, 2.0) * CFrame.Angles(0, math.pi, 0)
end

-- Turn a record (edge, d, side) into a site on its edge.
local function siteFor(id: string, rec: any, w: number, kind: string): Site
	local e = CityMap.edges[rec.edge]
	return { id = id, edge = e, side = rec.side, t = rec.d - e.d0, w = w, kind = kind, rec = rec }
end

local function buildBuildings(): ({ [string]: any }, any, any)
	local sites: { Site } = {}
	for _, a in CityMap.data.addresses do
		table.insert(sites, siteFor(a.id, a, 7, "address"))
	end
	for _, r in CityMap.data.restaurants do
		table.insert(sites, siteFor(r.id, r, 10, "restaurant"))
	end
	table.insert(sites, siteFor("home", CityMap.home, 8, "home"))
	do
		local x, y, e = CityMap.pointOn(LEARNING.ent, LEARNING.d)
		local _, _, dx, dy = CityMap.edgeGeom(e)
		local nx, ny = sideNormal(dx, dy, LEARNING.side)
		local rec = { id = "learning", ent = LEARNING.ent, edge = e.id, d = LEARNING.d, side = LEARNING.side, x = x, y = y, nx = nx, ny = ny, no = houseNo(LEARNING.d, LEARNING.side) }
		table.insert(sites, siteFor("learning", rec, LEARNING.w, "learning"))
	end

	-- clamp site widths so a site never spills into a lane mouth or the next site
	local byEdgeSide: { [string]: { Site } } = {}
	for _, s in sites do
		local k = s.edge.id .. s.side
		local list = byEdgeSide[k] or {}
		byEdgeSide[k] = list
		table.insert(list, s)
	end

	local out: { [string]: any } = {}
	local homeOut, learnOut = nil, nil
	local rng = Build.rng("taipei-city")
	local nEdges = 0
	for _, e in CityMap.data.edges do
		local ent = CityMap.ents[e.ent]
		for _, side in { "L", "R" } do
			local _, laA, raA = trims(e, e.a)
			local _, laB, raB = trims(e, e.b)
			local t0 = (if side == "L" then laA else raA) + 0.5
			local t1 = e.len - (if side == "L" then laB else raB) - 0.5
			local list = byEdgeSide[e.id .. side] or {}
			table.sort(list, function(p, q)
				return p.t < q.t
			end)
			-- resolve site intervals within [t0, t1], no overlaps
			local cursor = t0
			for i, s in list do
				local nextT = if list[i + 1] then list[i + 1].t else math.huge
				local lo = math.max(s.t - s.w / 2, cursor)
				local hi = math.min(s.t + s.w / 2, t1, (s.t + nextT) / 2)
				if hi - lo < 4 then
					-- squeezed: centre a 4 m site where it fits
					lo = math.max(cursor, math.min(s.t - 2, t1 - 4))
					hi = lo + 4
				end
				-- frontage before the site
				fillFrontage(e, side, cursor, lo, rng, ent)
				s.t = (lo + hi) / 2
				s.w = hi - lo
				local door, front
				if s.kind == "restaurant" then
					door, front = restaurantBuilding(s, rng)
				elseif s.kind == "learning" then
					front = learningBuilding(s)
					door = front
				else
					door, front = addressBuilding(s, rng, s.kind == "home")
				end
				if s.kind == "home" then
					homeOut = { door = door, front = front }
				elseif s.kind == "learning" then
					learnOut = { door = door }
				else
					out[s.id] = { door = door, front = front }
				end
				cursor = hi
			end
			fillFrontage(e, side, cursor, t1, rng, ent)
		end
		nEdges += 1
		if nEdges % 64 == 0 then
			task.wait()
		end
	end
	return out, homeOut, learnOut
end

-- Close off dead ends with a building wall so lanes don't open onto the void.
local function capDeadEnds()
	for id, n in CityMap.nodes do
		local list = CityMap.nodeEdges[id]
		if #list == 1 then
			local e = list[1]
			local kind = CityMap.kindOf(e)
			if kind == "lane" or kind == "alley" then
				local o = otherEnd(e, id)
				local L = math.sqrt((n.x - o.x) ^ 2 + (n.y - o.y) ^ 2)
				local dx, dy = (n.x - o.x) / L, (n.y - o.y) / L
				local w = CityMap.width(kind) + 2
				local pos = CityMap.toWorld(n.x + dx * 0.5, n.y + dy * 0.5)
				local frame = CFrame.lookAt(pos, pos + Vector3.new(dx, 0, dy))
				local b = Build.new(DETACHED, frame, "DeadEnd")
				b.model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
				local h = 3 * 3.1 + 0.6
				b:box(WALLS[(#id % #WALLS) + 1], -w / 2, 0, -8, w / 2, h, 0, { mat = "Concrete" })
				b:box(0x8d9196, -w / 2 + 0.6, 0, 0.0, w / 2 - 0.6, 2.4, 0.05, { mat = "Metal" })
				b:box(0x3d6b3a, -w / 2 + 0.3, 0, 0.05, -w / 2 + 0.9, 0.9, 0.6) -- potted plants
				b:box(0x3d6b3a, w / 2 - 0.9, 0, 0.05, w / 2 - 0.3, 0.9, 0.6)
				place(b, n.x, n.y)
			end
		end
	end
end

function CityWorld.build(parent: Instance): any
	local t0 = os.clock()
	root = Instance.new("Model")
	root.Name = "City"
	root.ModelStreamingMode = Enum.ModelStreamingMode.Default
	root.Parent = parent
	buildCorridors()
	buildStreets()
	local t1 = os.clock()
	task.wait()
	buildFurniture()
	local t2 = os.clock()
	task.wait()
	local sites, home, learning = buildBuildings()
	capDeadEnds()
	print(("[CityWorld] streets %.2fs, furniture %.2fs, buildings %.2fs"):format(t1 - t0, t2 - t1, os.clock() - t2))

	-- parked bicycle spot in front of home: on the lane, beside the door, facing along the lane
	local hrec = CityMap.home
	local he = CityMap.edges[hrec.edge]
	local _, _, hdx, hdy = CityMap.edgeGeom(he)
	local hc = CityMap.halfCorridor(CityMap.kindOf(he))
	local bx, by = hrec.x + hrec.nx * (hc - 1.0) + hdx * 2.5, hrec.y + hrec.ny * (hc - 1.0) + hdy * 2.5
	local bp = CityMap.toWorld(bx, by)
	home.bike = CFrame.lookAt(bp, bp + Vector3.new(hdx, 0, hdy))

	local parts = 0
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
		end
	end
	print(("[CityWorld] %d parts, %d chunks, %d façades, %d sites, %d lamps, %d signs, %d trees, %d signals in %.2fs"):format(
		parts, (function()
			local n = 0
			for _ in chunks do
				n += 1
			end
			return n
		end)(), counts.buildings, counts.sites, counts.lamps, counts.signs, counts.trees, counts.signals, os.clock() - t0))
	return { sites = sites, home = home, learning = learning }
end

return CityWorld
