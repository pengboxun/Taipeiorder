--!strict
-- Turns data/addresses.json `map` (0..1000 SVG space) into world positions, and decides where each alley,
-- the shop block and the apartment building sit. The map is approximate (see HANDOFF); this keeps the
-- relative layout (which street, which side, which order) rather than survey distances.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Data = require(ReplicatedStorage.Shared.Data)
local Build = require(script.Parent.Build)

local M = Build.M
local S = 1.5 -- studs per map unit

local Layout = {}
Layout.S = S

local addr = Data.load("addresses")
local map = addr.map

local function segText(segs: { any }): string
	local t = {}
	for _, s in segs do
		table.insert(t, s.w)
	end
	return table.concat(t)
end
Layout.segText = segText

-- Road width / sidewalk width in METERS, by street name as it appears on the map edges.
local ROAD: { [string]: { road: number, walk: number } } = {
	["和平東路一段"] = { road = 22, walk = 4 },
	["師大路"] = { road = 12, walk = 2.5 },
	["龍泉街"] = { road = 9, walk = 4 }, -- wide enough for the stall carts in front of the shops
	["泰順街"] = { road = 8, walk = 2 },
	["浦城街"] = { road = 8, walk = 2 },
	["雲和街"] = { road = 9, walk = 2 },
	["師大路39巷"] = { road = 6, walk = 1.2 },
}
local DEFAULT_ROAD = { road = 8, walk = 2 }

Layout.nodes = {} :: { [string]: Vector3 }
for _, n in map.nodes do
	Layout.nodes[n.id] = Vector3.new(n.x * S, 0, n.y * S)
end

export type Edge = { a: Vector3, b: Vector3, from: string, to: string, street: string, segs: { any }, road: number, walk: number }
Layout.edges = {} :: { Edge }
for _, e in map.edges do
	local name = segText(e.street)
	local w = ROAD[name] or DEFAULT_ROAD
	table.insert(Layout.edges, {
		a = Layout.nodes[e.from],
		b = Layout.nodes[e.to],
		from = e.from,
		to = e.to,
		street = name,
		segs = e.street,
		road = w.road,
		walk = w.walk,
	})
end

-- Widest road meeting each node (for trimming sidewalks/buildings at intersections).
Layout.nodeRoad = {} :: { [string]: number }
for _, e in Layout.edges do
	for _, id in { e.from, e.to } do
		Layout.nodeRoad[id] = math.max(Layout.nodeRoad[id] or 0, e.road + 2 * e.walk)
	end
end

local function edgeAt(nodeId: string): Edge?
	for _, e in Layout.edges do
		if (e.from == nodeId or e.to == nodeId) and e.street ~= "師大路39巷" then
			return e
		end
	end
	return nil
end

-- Which way alleys leave each street (a world-space preference; the real perpendicular is used).
local ALLEY_SIDE: { [string]: Vector3 } = {
	["師大路"] = Vector3.new(1, 0, 0),
	["龍泉街"] = Vector3.new(1, 0, 0),
	["泰順街"] = Vector3.new(1, 0, 0),
	["浦城街"] = Vector3.new(-1, 0, 0),
	["和平東路一段"] = Vector3.new(0, 0, -1),
	["雲和街"] = Vector3.new(0, 0, 1),
}

-- Frame whose local -z points INTO the alley and local +z back to the street; origin at the
-- building line (road edge + sidewalk). Matches loc-alley.js (lane runs toward -z, street at z > 0).
local function frameFacing(pos: Vector3, outward: Vector3): CFrame
	local zv = -outward.Unit -- local +z = back toward the street
	local yv = Vector3.yAxis
	local xv = yv:Cross(zv)
	return CFrame.fromMatrix(pos, xv, yv, zv)
end

export type AlleySite = { address: any, frame: CFrame, street: string, dir: Vector3 }
Layout.alleys = {} :: { AlleySite }
for _, a in addr.addresses do
	local node = Layout.nodes[a.mapNode]
	local e = edgeAt(a.mapNode)
	if node and e then
		local along = (e.b - e.a).Unit
		local perp = Vector3.new(-along.Z, 0, along.X)
		local pref = ALLEY_SIDE[e.street] or perp
		if perp:Dot(pref) < 0 then
			perp = -perp
		end
		local offset = (e.road / 2 + e.walk) * M
		table.insert(Layout.alleys, {
			address = a,
			frame = frameFacing(node + perp * offset, perp),
			street = e.street,
			dir = perp,
		})
	else
		warn("[Layout] no map node/edge for address " .. tostring(a.id))
	end
end

-- Shop block: east side of 龍泉街, facing west (local +z = west, local +x = south), centered near the
-- three restaurant nodes. Block extents in local meters: x -21..25 (see StreetBlock.lua).
do
	local lq = ROAD["龍泉街"]
	local x = 540 * S + (lq.road / 2 + lq.walk) * M
	local center = Vector3.new(x, 0, 215 * S)
	Layout.shopBlock = frameFacing(center, Vector3.new(1, 0, 0))
end

-- Apartment building: west side of 泰順街 at the "apartment" node, facing east.
do
	local ts = ROAD["泰順街"]
	local n = Layout.nodes["apartment"]
	Layout.apartmentFront = frameFacing(n - Vector3.new((ts.road / 2 + ts.walk) * M, 0, 0), Vector3.new(-1, 0, 0))
end

-- Zones (world XZ center + radius in studs) where filler buildings must not be placed.
export type Zone = { c: Vector3, r: number }
Layout.keepClear = {} :: { Zone }
for _, s in Layout.alleys do
	-- alley corner lots run ~10 m either side of the alley axis and ~40 m deep
	for k = 0, 4 do
		table.insert(Layout.keepClear, { c = s.frame.Position + s.dir * (k * 8 * M), r = 10.5 * M })
	end
end
for k = -22, 26, 6 do
	table.insert(Layout.keepClear, { c = (Layout.shopBlock :: CFrame) * Vector3.new(k * M, 0, -6 * M), r = 9 * M })
end
table.insert(Layout.keepClear, { c = (Layout.apartmentFront :: CFrame) * Vector3.new(0, 0, -5 * M), r = 9 * M })

function Layout.isClear(p: Vector3, pad: number): boolean
	for _, z in Layout.keepClear do
		local d = Vector3.new(p.X - z.c.X, 0, p.Z - z.c.Z).Magnitude
		if d < z.r + pad then
			return false
		end
	end
	return true
end

return Layout
