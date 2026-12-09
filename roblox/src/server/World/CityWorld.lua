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

local WALLS = { 0xcfc8bc, 0xb8b2a6, 0xd8d4c8, 0x9e9a92, 0xc4bcae, 0xe2dcd0, 0x8f8b84, 0xa9a196, 0xc9bfa8 }
local TILE_WALLS = { 0xd9d2c2, 0x9fa7a0, 0xc2a88e, 0xb0b8bc } -- the tiled façades of 1970s-80s Taipei walk-ups
local GENERIC_SIGNS = {
	{ "便當", 0xc8352a }, { "早餐店", 0xe8a80c }, { "洗衣店", 0x2a6fa8 }, { "機車行", 0x333a44 },
	{ "咖啡", 0x5a3a24 }, { "文具", 0x1d3a6a }, { "牙醫診所", 0x1a8a4a }, { "豆花", 0xd8c8a0 },
	{ "麵店", 0xb5171c }, { "水果行", 0x4a8a2a }, { "眼鏡行", 0x2a2a2a }, { "書店", 0x6a4a2a },
	{ "火鍋", 0xa8231b }, { "理髮", 0x3a5a8a }, { "手搖飲", 0x8fae2b }, { "藥局", 0x1a8a4a },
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
local counts = { buildings = 0, sites = 0, lamps = 0, signs = 0 }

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
local function housePlate(b: Build.Builder, label: string, no: number, x: number, y: number)
	local p = b:box(0x1f4e9c, x - 0.32, y - 0.2, 0.0, x + 0.32, y + 0.2, 0.04, { collide = false, name = "HousePlate" })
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
		-- centre line on roads and streets (dashed would be nicer; one long strip is cheap)
		if kind == "road" or kind == "street" then
			local cl = strip(c, if kind == "road" then 0xd8b13a else 0xdedede, a.x + dx * (ra + 2), a.y + dy * (ra + 2), b.x - dx * (rb + 2), b.y - dy * (rb + 2), 0.15, 0.01, Enum.Material.SmoothPlastic, "Line")
			if cl then
				cl.CanCollide = false
				cl.CanQuery = false
			end
		end
		-- sidewalks
		local sw = CityMap.SIDEWALK[kind] or 0
		if sw > 0 then
			for _, side in { "L", "R" } do
				local nx, ny = sideNormal(dx, dy, side)
				local off = w / 2 + sw / 2
				local t0 = if side == "L" then la else rra
				local t1 = if side == "L" then lb else rrb
				strip(c, 0x9b968c, a.x + dx * t0 + nx * off, a.y + dy * t0 + ny * off, b.x - dx * t1 + nx * off, b.y - dy * t1 + ny * off, sw, CURB, Enum.Material.Pavement, "Sidewalk")
				-- curb edge
				local co = w / 2 + 0.1
				local curb = strip(c, 0xb9b4a8, a.x + dx * t0 + nx * co, a.y + dy * t0 + ny * co, b.x - dx * t1 + nx * co, b.y - dy * t1 + ny * co, 0.2, CURB + 0.005, Enum.Material.Concrete, "Curb")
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
	local head = part(c, 0xfff1c8, Vector3.new(0.5 * M, 0.15 * M, 0.5 * M), CFrame.new(hx, 6.0 * M, hz), Enum.Material.Neon, "LampHead")
	head.CanCollide = false
	head.CastShadow = false
	local l = Instance.new("SpotLight")
	l.Face = Enum.NormalId.Bottom
	l.Angle = 120
	l.Range = 14 * M
	l.Brightness = 1.4
	l.Color = Color3.fromRGB(255, 226, 170)
	l.Parent = head
	pole.CastShadow = false
	counts.lamps += 1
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

local function filler(e: any, side: string, ta: number, tb: number, rng: Random, ent: any)
	local width = tb - ta
	local floors = rng:NextInteger(3, 6)
	local D = fitDepth(e, side, ta, tb, rng:NextNumber(10, 14))
	if D <= 0 then
		return
	end
	local tm = (ta + tb) / 2
	local frame, px, py = frameAt(e, side, tm)
	local b = Build.new(DETACHED, frame, "Building")
	b.model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local h = floors * 3.1 + 0.6
	local tiled = rng:NextNumber() < 0.45
	local wall = if tiled then TILE_WALLS[rng:NextInteger(1, #TILE_WALLS)] else WALLS[rng:NextInteger(1, #WALLS)]
	b:box(wall, -width / 2, 0, -D, width / 2, h, 0, { mat = if tiled then "Slate" else "Concrete" })
	b:box(0x2c2e33, -width / 2, h, -D, width / 2, h + 0.25, 0.05)
	-- ground floor: a lit shop on main streets (rarely in lanes), otherwise a rolled shutter or a door
	local main = ent.kind == "road" or ent.kind == "street"
	local narrow = width < 6
	local shopChance = if main then 0.5 elseif ent.kind == "lane" then 0.12 else 0
	if not narrow and rng:NextNumber() < shopChance then
		local s = GENERIC_SIGNS[rng:NextInteger(1, #GENERIC_SIGNS)]
		b:box(0x8c7c5c, -width / 2 + 0.4, 0.05, 0.01, width / 2 - 0.4, 2.7, 0.02, { glow = true, collide = false })
		b:box(s[2], -width / 2 + 0.2, 2.9, 0, width / 2 - 0.2, 3.7, 0.25, { glow = main })
		b:sign(s[1], math.min(width - 0.8, 6), 0.7, 0, 3.3, 0.27, { lit = true, fg = if s[2] == 0xd8c8a0 then 0x3a2a1a else 0xffffff })
		b:light(0xffe2b0, 7, 0.8, 0, 2.2, 1.2)
	else
		b:box(0x8d9196, -width / 2 + 0.3, 0, 0.01, math.max(-width / 2 + 0.6, width / 2 - 1.6), 2.7, 0.06, { mat = "Metal" })
		if width >= 3 then
			b:box(0x5a3a2a, width / 2 - 1.4, 0, 0.01, width / 2 - 0.3, 2.3, 0.06, { mat = "Wood" })
		end
	end
	-- lanes and alleys: a wall lamp over some doors, scooters parked against the wall
	if not main then
		if rng:NextNumber() < 0.45 then
			b:box(0xfff1c8, width / 2 - 1.0, 2.6, 0.0, width / 2 - 0.7, 2.75, 0.2, { glow = true, collide = false })
			b:light(0xffd9a0, 8, 1.0, width / 2 - 0.85, 2.5, 0.5)
		end
		if ent.kind == "lane" and rng:NextNumber() < 0.1 then
			local sc = Props.scooter(b, rng:NextNumber(-width / 2 + 1, width / 2 - 1), 0.45, 0, SCOOTER_COLORS[rng:NextInteger(1, #SCOOTER_COLORS)])
			for _, d in sc.model:GetDescendants() do
				if d:IsA("BasePart") then
					d.CanCollide = false
					d.CanQuery = false
				end
			end
		end
	elseif rng:NextNumber() < 0.07 then
		for k = 0, rng:NextInteger(1, 2) do
			local sx = -width / 2 + 1 + k * 0.85
			if sx < width / 2 - 0.5 then
				local sc = Props.scooter(b, sx, 1.1, math.pi / 2, SCOOTER_COLORS[rng:NextInteger(1, #SCOOTER_COLORS)])
				for _, d in sc.model:GetDescendants() do
					if d:IsA("BasePart") then
						d.CanCollide = false
						d.CanQuery = false
					end
				end
			end
		end
	end
	-- upper floors: a window band per floor, iron window cages (鐵窗) on some, the odd AC unit
	for f = 1, floors - 1 do
		local y = f * 3.1 + 0.8
		local lit = rng:NextNumber() < 0.3
		b:box(if lit then 0xd8b47c else 0x1d2430, -width / 2 + 0.6, y, 0.01, width / 2 - 0.6, y + 1.3, 0.03, { glow = lit, collide = false, transparency = if lit then 0.3 else 0 })
		if rng:NextNumber() < 0.35 then
			b:box(0x5d6166, -width / 2 + 0.5, y - 0.1, 0.02, width / 2 - 0.5, y + 1.45, 0.45, { collide = false, transparency = 0.55, mat = "Metal" })
		end
		if rng:NextNumber() < 0.3 then
			local ax = rng:NextNumber(-width / 2 + 1, width / 2 - 1)
			b:box(0xe6e6e2, ax - 0.4, y - 0.55, 0.01, ax + 0.4, y - 0.05, 0.35, { collide = false })
		end
	end
	-- vertical sign on some street-facing buildings
	if main and not narrow and rng:NextNumber() < 0.25 then
		local s = GENERIC_SIGNS[rng:NextInteger(1, #GENERIC_SIGNS)]
		local vx = width / 2 - 0.6
		b:box(s[2], vx - 0.35, 4.2, 0.2, vx + 0.35, math.min(h - 0.5, 9.5), 0.9, { glow = true, collide = false })
	end
	-- house-number plate, so every building can be read, not only the ones with orders
	local dEnt = e.d0 + tm
	housePlate(b, CityMap.entLabel(ent.id), houseNo(dEnt, side), -width / 2 + 0.5, 2.2)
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
		filler(e, side, t, t + w, rng, ent)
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
	local h = floors * 3.1 + 0.6
	local wall = if isHome then 0x9a9486 else TILE_WALLS[rng:NextInteger(1, #TILE_WALLS)]
	local w = site.w
	-- body with a recessed entrance (door at x 0.4..1.6)
	b:box(wall, -w / 2, 0, -D, w / 2, h, -1.0, { mat = "Slate" })
	b:box(wall, -w / 2, 0, -1.0, 0.2, 3.0, 0, { mat = "Slate" })
	b:box(wall, 1.8, 0, -1.0, w / 2, 3.0, 0, { mat = "Slate" })
	b:box(wall, -w / 2, 3.0, -1.0, w / 2, h, 0, { mat = "Slate" })
	b:box(0x2c2e33, -w / 2, h, -D, w / 2, h + 0.3, 0.05)
	-- entrance: step, metal door, light, letterboxes
	b:box(0x8a8f94, 0.2, 0, -1.0, 1.8, 0.12, 0.2, { mat = "Concrete" })
	b:box(0x7b2620, 0.4, 0.12, -1.0, 1.6, 2.4, -0.9, { mat = "Metal", name = "Door" })
	b:box(0xd9d9d9, 1.35, 1.1, -0.92, 1.45, 1.3, -0.86, { collide = false }) -- handle
	b:box(0xfff1c8, 0.7, 2.6, -0.98, 1.3, 2.7, -0.9, { glow = true, collide = false })
	b:light(0xffd9a0, 6, 1.2, 1.0, 2.5, -0.6)
	-- intercom panel (floor buttons) beside the door
	b:box(0x30343a, 1.85, 1.0, 0.0, 2.25, 1.7, 0.06, { collide = false, name = "Intercom" })
	for f = 1, math.min(floors, 6) do
		b:box(0xc9c9c9, 1.95, 1.0 + f * 0.1, 0.06, 2.15, 1.07 + f * 0.1, 0.08, { collide = false })
	end
	-- house plate and the full lane/alley line above the door
	housePlate(b, CityMap.entLabel(rec.ent), rec.no, -0.4, 2.2)
	-- upper floors: balconies with railings, windows
	for f = 1, floors - 1 do
		local y = f * 3.1 + 0.8
		b:box(0x1d2430, -w / 2 + 0.5, y, -0.98, w / 2 - 0.5, y + 1.4, -0.96, { collide = false })
		if rng:NextNumber() < 0.6 then
			b:box(0xd8b47c, -w / 2 + 0.7, y + 0.1, -0.95, -0.2, y + 1.2, -0.94, { glow = true, collide = false, transparency = 0.3 })
		end
		b:box(0x6b7077, -w / 2 + 0.2, y - 0.85, -0.98, w / 2 - 0.2, y - 0.75, 0.6, { mat = "Concrete" }) -- balcony slab
		b:box(0x4a4f55, -w / 2 + 0.2, y - 0.75, 0.55, w / 2 - 0.2, y + 0.2, 0.6, { collide = false, transparency = 0.3, mat = "Metal" })
		if rng:NextNumber() < 0.5 then
			b:box(0xe6e6e2, w / 2 - 1.3, y - 0.7, 0.0, w / 2 - 0.5, y - 0.2, 0.45, { collide = false })
		end
	end
	if isHome then
		b:sign("家", 0.6, 0.6, -0.4, 2.9, 0.06, { bg = 0xc23b2a, lit = true })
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

-- Restaurant branch: open shopfront, lit sign with the branch name, counter, order kiosk.
local function restaurantBuilding(site: Site, rng: Random): (CFrame, CFrame)
	local e, side, rec = site.edge, site.side, site.rec
	local hw = site.w / 2
	local D = math.max(fitDepth(e, side, site.t - hw, site.t + hw, 12), 7)
	local frame, px, py = frameAt(e, side, site.t)
	local b = Build.new(DETACHED, frame, "Restaurant_" .. rec.id)
	b.model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local color = BRAND_COLOR[rec.brand] or 0x8a5a3a
	local w = site.w
	local floors = rng:NextInteger(3, 5)
	local h = floors * 3.1 + 0.6
	local wall = TILE_WALLS[rng:NextInteger(1, #TILE_WALLS)]
	local inner = math.min(D, 8)
	-- shop room (ground floor): side walls, back wall, ceiling; open front
	b:box(0xd8d2c4, -w / 2, -0.02, -inner, w / 2, 0.05, 0, { mat = "Slate" }) -- floor
	b:box(wall, -w / 2, 0, -inner, -w / 2 + 0.25, 3.2, 0, { mat = "Concrete" })
	b:box(wall, w / 2 - 0.25, 0, -inner, w / 2, 3.2, 0, { mat = "Concrete" })
	b:box(0xf2eee4, -w / 2, 0, -inner - 0.25, w / 2, 3.2, -inner, { mat = "Concrete" })
	b:box(0xf7f3ea, -w / 2, 3.2, -inner, w / 2, 3.45, 0, { mat = "Concrete" })
	if D > inner + 0.5 then
		b:box(wall, -w / 2, 0, -D, w / 2, 3.45, -inner - 0.25, { mat = "Concrete" })
	end
	b:box(wall, -w / 2, 3.45, -D, w / 2, h, 0, { mat = "Concrete" })
	b:box(0x2c2e33, -w / 2, h, -D, w / 2, h + 0.3, 0.05)
	for f = 1, floors - 1 do
		local y = f * 3.1 + 1.0
		b:box(0x1d2430, -w / 2 + 0.6, y, 0.01, w / 2 - 0.6, y + 1.3, 0.03, { collide = false })
	end
	-- ceiling lights
	b:box(0xffffff, -w / 4 - 0.6, 3.15, -inner / 2 - 0.1, -w / 4 + 0.6, 3.2, -inner / 2 + 0.1, { glow = true, collide = false })
	b:box(0xffffff, w / 4 - 0.6, 3.15, -inner / 2 - 0.1, w / 4 + 0.6, 3.2, -inner / 2 + 0.1, { glow = true, collide = false })
	b:light(0xfff4e0, 10, 1.4, 0, 2.9, -inner / 2)
	-- counter across the back, menu board above it
	b:box(color, -w / 2 + 0.6, 0, -inner + 1.2, w / 2 - 2.6, 1.05, -inner + 1.9, { mat = "SmoothPlastic", name = "Counter" })
	b:box(0xeeeeee, -w / 2 + 0.6, 1.05, -inner + 1.15, w / 2 - 2.6, 1.1, -inner + 1.95)
	b:box(0x1d1d1d, -w / 2 + 0.8, 1.9, -inner + 0.02, w / 2 - 0.8, 2.9, -inner + 0.06, { collide = false, name = "MenuBoard" })
	b:box(0xfff4dc, -w / 2 + 0.95, 2.0, -inner + 0.065, w / 2 - 0.95, 2.8, -inner + 0.07, { glow = true, collide = false, transparency = 0.6 })
	-- order kiosk (the thing you use) near the front right
	local kx, kz = w / 2 - 1.3, -1.6
	b:box(0x2a2d33, kx - 0.3, 0, kz - 0.2, kx + 0.3, 1.2, kz + 0.2, { mat = "Metal" })
	local screen = b:boxC(0x7fd6ff, 0.55, 0.75, 0.05, kx, 1.5, kz + 0.1, math.rad(-12), 0, 0, { glow = true, collide = false })
	screen.Name = "KioskScreen"
	b:sign("點餐", 0.5, 0.2, kx, 1.98, kz + 0.14, { bg = color, lit = true })
	b:prompt("kiosk:" .. rec.id, "點餐 Order", kx, 1.3, kz + 0.6, CityMap.segsText(CityMap.branchSegs(rec)), 8)
	-- big sign with the branch name over the shopfront, and a side blade sign
	local name = CityMap.segsText(CityMap.branchSegs(rec))
	b:box(color, -w / 2, 3.45, 0, w / 2, 4.6, 0.35, { glow = true, collide = false })
	b:sign(name, w - 0.8, 0.95, 0, 4.03, 0.37, { lit = true, fg = 0xffffff })
	local blade = b:box(color, w / 2 - 0.5, 4.8, 0.1, w / 2 - 0.4, 8.5, 1.3, { glow = true, collide = false })
	surfaceText(blade, CityMap.segsText(CityMap.brands[rec.brand] and CityMap.brands[rec.brand].name or {}), Color3.new(1, 1, 1), true, 260)
	-- blade sign text runs on the blade's side faces: rotate gui faces to Left/Right
	for _, g in blade:GetChildren() do
		if g:IsA("SurfaceGui") then
			g.Face = if g.Face == Enum.NormalId.Front then Enum.NormalId.Left else Enum.NormalId.Right
		end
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
	print(("[CityWorld] %d parts, %d chunks, %d façades, %d sites, %d lamps, %d signs in %.2fs"):format(
		parts, (function()
			local n = 0
			for _ in chunks do
				n += 1
			end
			return n
		end)(), counts.buildings, counts.sites, counts.lamps, counts.signs, os.clock() - t0))
	return { sites = sites, home = home, learning = learning }
end

return CityWorld
