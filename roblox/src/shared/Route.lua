--!strict
-- Street graph routing (port of js/game/cutscene.js route/travelMinutes + data.js nodeFor).
-- Map coordinates are the 0..1000 SVG space of data/addresses.json `map`.

local Data = require(script.Parent.Data)

local addr = Data.load("addresses")
local restaurants = Data.load("restaurants").restaurants :: { any }

local Route = {}

export type Node = { id: string, x: number, y: number }
export type Result = { ids: { string }, points: { Vector2 }, length: number }

local nodes: { [string]: Node } = {}
local nodeList: { Node } = {}
for _, n in addr.map.nodes do
	local node = { id = tostring(n.id), x = tonumber(n.x) :: number, y = tonumber(n.y) :: number }
	nodes[node.id] = node
	table.insert(nodeList, node)
end
Route.nodes = nodes
Route.nodeList = nodeList

local adj: { [string]: { { to: string, w: number } } } = {}
Route.edges = {} :: { { a: Node, b: Node, street: { any } } }
for _, e in addr.map.edges do
	local a, b = nodes[tostring(e.from or e.a)], nodes[tostring(e.to or e.b)]
	if a and b then
		local w = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
		adj[a.id] = adj[a.id] or {}
		adj[b.id] = adj[b.id] or {}
		table.insert(adj[a.id], { to = b.id, w = w })
		table.insert(adj[b.id], { to = a.id, w = w })
		table.insert(Route.edges, { a = a, b = b, street = e.street })
	end
end
Route.labels = addr.map.streetLabels or {}

local places = addr.places or {}
local addressById: { [string]: any } = {}
for _, a in addr.addresses do
	addressById[a.id] = a
end
local restaurantById: { [string]: any } = {}
for _, r in restaurants do
	restaurantById[r.id] = r
end

-- Map node for a location id: apartment(-front), learning-center(-front), shop:<rid>, alley:<aid>.
function Route.nodeFor(loc: string?): Node?
	if not loc then
		return nodeList[1]
	end
	local key: string? = nil
	if loc == "apartment" or loc == "apartment-front" then
		key = places.apartment and places.apartment.mapNode or "apartment"
	elseif loc == "learning-center" or loc == "learning-center-front" or loc == "shop:learning-center" then
		key = places["learning-center"] and places["learning-center"].mapNode or "learning-center"
	elseif string.sub(loc, 1, 5) == "shop:" then
		local r = restaurantById[string.sub(loc, 6)]
		key = r and r.mapNode or string.sub(loc, 6)
	elseif string.sub(loc, 1, 6) == "alley:" then
		local a = addressById[string.sub(loc, 7)]
		key = a and a.mapNode
	else
		key = loc
	end
	return (key and nodes[key]) or nodeList[1]
end

-- Shortest route between two locations (small graph: O(n^2) Dijkstra).
function Route.route(fromLoc: string?, toLoc: string?): Result
	local A, B = Route.nodeFor(fromLoc), Route.nodeFor(toLoc)
	if not A or not B then
		return { ids = {}, points = {}, length = 400 }
	end
	if A.id == B.id then
		return { ids = { A.id }, points = { Vector2.new(A.x, A.y) }, length = 0 }
	end
	local dist: { [string]: number } = { [A.id] = 0 }
	local prev: { [string]: string } = {}
	local done: { [string]: boolean } = {}
	while true do
		local u, best = nil, math.huge
		for id, d in dist do
			if not done[id] and d < best then
				u, best = id, d
			end
		end
		if u == nil or u == B.id then
			break
		end
		done[u] = true
		for _, e in adj[u] or {} do
			local nd = best + e.w
			if nd < (dist[e.to] or math.huge) then
				dist[e.to] = nd
				prev[e.to] = u
			end
		end
	end
	if not dist[B.id] then
		return {
			ids = { A.id, B.id },
			points = { Vector2.new(A.x, A.y), Vector2.new(B.x, B.y) },
			length = math.sqrt((A.x - B.x) ^ 2 + (A.y - B.y) ^ 2),
		}
	end
	local ids = { B.id }
	local cur = B.id
	while prev[cur] do
		cur = prev[cur]
		table.insert(ids, 1, cur)
	end
	local pts = {}
	for _, id in ids do
		table.insert(pts, Vector2.new(nodes[id].x, nodes[id].y))
	end
	return { ids = ids, points = pts, length = dist[B.id] }
end

-- In-game minutes for a route length at a vehicle speed multiplier (bike = 1).
function Route.travelMinutes(length: number, speed: number?): number
	return math.max(2, math.round((length / 1000) * 14 / math.max(0.5, speed or 1)) + 1)
end

-- Square bounds around all nodes (with padding), for drawing the map.
function Route.bounds(): (number, number, number)
	local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
	for _, n in nodeList do
		x0, y0 = math.min(x0, n.x), math.min(y0, n.y)
		x1, y1 = math.max(x1, n.x), math.max(y1, n.y)
	end
	local pad = 70
	x0, y0, x1, y1 = x0 - pad, y0 - pad, x1 + pad, y1 + pad
	local s = math.max(x1 - x0, y1 - y0)
	return (x0 + x1) / 2 - s / 2, (y0 + y1) / 2 - s / 2, s
end

return Route
