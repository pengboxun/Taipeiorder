--!strict
-- The big city (data/city.json, made by tools/gen_city.py), indexed for the world builder, the
-- router (Navigation) and the phone map. Shared by server and client.
--
-- City coordinates are metres, x east, y south (see docs/DESIGN-CITY.md). In Roblox:
--   X = (x - CX) * M, Z = (y - CY) * M, so the city is centred on the origin, north = -Z.
-- Every street, lane and alley is a straight, axis-aligned polyline split into edges at nodes.

local Data = require(script.Parent.Data)

local city = Data.load("city")
local restaurantsData = Data.load("restaurants").restaurants :: { any }

local CityMap = {}

CityMap.M = 3.5 -- studs per metre; same as World/Build.M so detailed models and the city match
CityMap.CX = (city.width :: number) / 2
CityMap.CY = (city.height :: number) / 2
CityMap.data = city

-- Carriageway widths (metres) by kind, and the sidewalk on each side.
CityMap.WIDTH = { road = 20, street = 12, lane = 5, alley = 3 }
CityMap.SIDEWALK = { road = 3, street = 2, lane = 0, alley = 0 }

local M = CityMap.M

export type Pt = { x: number, y: number }

local nodes: { [string]: any } = {}
local edges: { [string]: any } = {}
local ents: { [string]: any } = {}
local addresses: { [string]: any } = {}
local restaurants: { [string]: any } = {}
local brands: { [string]: any } = {}
local nodeEdges: { [string]: { any } } = {}

for _, n in city.nodes do
	nodes[n.id] = n
	nodeEdges[n.id] = {}
end
for _, e in city.edges do
	edges[e.id] = e
	table.insert(nodeEdges[e.a], e)
	table.insert(nodeEdges[e.b], e)
end
for _, e in city.entities do
	ents[e.id] = e
end
for _, a in city.addresses do
	addresses[a.id] = a
end
for _, r in city.restaurants do
	restaurants[r.id] = r
end
for _, b in restaurantsData do
	brands[b.id] = b
end
addresses[city.home.id] = city.home

CityMap.nodes = nodes
CityMap.edges = edges
CityMap.ents = ents
CityMap.addresses = addresses
CityMap.restaurants = restaurants
CityMap.brands = brands
CityMap.nodeEdges = nodeEdges
CityMap.home = city.home
CityMap.words = city.words :: { [string]: any }
CityMap.lex = city.lex :: { [string]: any }

function CityMap.kindOf(edgeOrEnt: any): string
	local ent = if edgeOrEnt.ent then ents[edgeOrEnt.ent] else edgeOrEnt
	return ent.kind
end

function CityMap.width(kind: string): number
	return CityMap.WIDTH[kind] or 5
end

-- Half the corridor: carriageway half-width + sidewalk. Building fronts stand on this line.
function CityMap.halfCorridor(kind: string): number
	return CityMap.width(kind) / 2 + (CityMap.SIDEWALK[kind] or 0)
end

function CityMap.toWorld(x: number, y: number, h: number?): Vector3
	return Vector3.new((x - CityMap.CX) * M, (h or 0) * M, (y - CityMap.CY) * M)
end

function CityMap.fromWorld(p: Vector3): (number, number)
	return p.X / M + CityMap.CX, p.Z / M + CityMap.CY
end

-- Edge endpoints in metres and its unit direction (a -> b).
function CityMap.edgeGeom(e: any): (Pt, Pt, number, number)
	local a, b = nodes[e.a], nodes[e.b]
	local L = e.len
	return a, b, (b.x - a.x) / L, (b.y - a.y) / L
end

-- Point at distance d along an entity (d as in records: from the entity start).
function CityMap.pointOn(entId: string, d: number): (number, number, any)
	local ent = ents[entId]
	for _, eid in ent.edges do
		local e = edges[eid]
		if d <= e.d0 + e.len + 1e-6 then
			local a, _, dx, dy = CityMap.edgeGeom(e)
			local t = d - e.d0
			return a.x + dx * t, a.y + dy * t, e
		end
	end
	local last = edges[ent.edges[#ent.edges]]
	local _, b = CityMap.edgeGeom(last)
	return b.x, b.y, last
end

-- Where a building's door is: on the building line, beside the record's street axis point.
function CityMap.doorPoint(rec: any): (number, number)
	local hc = CityMap.halfCorridor(ents[rec.ent].kind)
	return rec.x + rec.nx * hc, rec.y + rec.ny * hc
end

-- ---------- readable text (segs, see Seg.lua) ----------
local function W(w: string): any
	return CityMap.words[w] or { w = w }
end

local function plain(s: string): any
	return { w = s }
end

local function rootStreet(ent: any): any
	return ents[ent.street]
end

-- The 段 label for a point on a road/street, given the distance along it.
local function sectionAt(st: any, d: number): string?
	local secs = st.sections
	if not secs or #secs == 0 then
		return nil
	end
	local n0 = nodes[edges[st.edges[1]].a]
	local coord = (if st.axis == "NS" then n0.y else n0.x) + d
	local label = nil
	for _, s in secs do
		if coord >= s.from - 1e-6 then
			label = s.label
		end
	end
	return label
end

-- Distance along the root street where this entity (or its parent chain) branches off.
local function rootStation(ent: any, d: number?): number
	if ent.kind == "road" or ent.kind == "street" then
		return d or 0
	end
	local parent = ents[ent.parent]
	if parent.kind == "road" or parent.kind == "street" then
		return ent.at
	end
	return rootStation(parent, parent.at)
end

-- Plain text, as a person would say it: 龍泉街20巷3弄
function CityMap.entLabel(entId: string): string
	local e = ents[entId]
	if e.kind == "road" or e.kind == "street" then
		return e.name
	end
	local root = rootStreet(e).name
	if e.kind == "lane" then
		return root .. tostring(e.number) .. "巷"
	end
	local parent = ents[e.parent]
	return root .. tostring(parent.number) .. "巷" .. tostring(e.number) .. "弄"
end

-- Segs for a street/lane/alley name. withSection adds 段 (for plates and the address line).
function CityMap.entSegs(entId: string, withSection: boolean?, d: number?): { any }
	local e = ents[entId]
	local root = rootStreet(e)
	local out = { W(root.name) }
	if withSection then
		local sec = sectionAt(root, rootStation(e, d))
		if sec then
			table.insert(out, W(sec))
		end
	end
	if e.kind == "lane" then
		table.insert(out, plain(tostring(e.number)))
		table.insert(out, W("巷"))
	elseif e.kind == "alley" then
		local parent = ents[e.parent]
		table.insert(out, plain(tostring(parent.number)))
		table.insert(out, W("巷"))
		table.insert(out, plain(tostring(e.number)))
		table.insert(out, W("弄"))
	end
	return out
end

-- Full address: 臺北市 大安區 龍泉街 20 巷 3 弄 5 號 [3 樓]
function CityMap.addressSegs(rec: any, withFloor: boolean?, withCity: boolean?): { any }
	local out = {}
	if withCity ~= false then
		table.insert(out, W("臺北市"))
		table.insert(out, W("大安區"))
	end
	for _, s in CityMap.entSegs(rec.ent, true, rec.d) do
		table.insert(out, s)
	end
	table.insert(out, plain(tostring(rec.no)))
	table.insert(out, W("號"))
	if withFloor and rec.floor then
		table.insert(out, plain(tostring(rec.floor)))
		table.insert(out, W("樓"))
	end
	return out
end

function CityMap.addressText(rec: any, withFloor: boolean?): string
	local parts = {}
	for _, s in CityMap.addressSegs(rec, withFloor, false) do
		table.insert(parts, s.w)
	end
	return table.concat(parts)
end

local BRANCH_NO = { [2] = "二", [3] = "三", [4] = "四" }

-- Branch name: brand + short street word + (二|三|四) + 店, e.g. 鮮奶小屋 龍泉 二 店
function CityMap.branchSegs(r: any): { any }
	local out = {}
	local brand = brands[r.brand]
	for _, s in (brand and brand.name or { plain(r.brand) }) do
		table.insert(out, s)
	end
	table.insert(out, W(r.branchShort))
	local n = BRANCH_NO[r.branchNo]
	if n then
		table.insert(out, W(n))
	end
	table.insert(out, W("店"))
	return out
end

function CityMap.segsText(segs: { any }): string
	local parts = {}
	for _, s in segs do
		table.insert(parts, s.w)
	end
	return table.concat(parts)
end

-- Bounds of all nodes, metres: minX, minY, maxX, maxY.
function CityMap.bounds(): (number, number, number, number)
	local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
	for _, n in city.nodes do
		x0, y0 = math.min(x0, n.x), math.min(y0, n.y)
		x1, y1 = math.max(x1, n.x), math.max(y1, n.y)
	end
	return x0, y0, x1, y1
end

return CityMap
