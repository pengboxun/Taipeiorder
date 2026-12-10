--!strict
-- Routing + turn-by-turn directions over the city street graph. Port of tools/route_ref.py (the spec):
-- Dijkstra on edge lengths, legs merged into steps per entity, turns from the cross product.
--
-- A "place" is anything with { edge, d, x, y } (city addresses, restaurants, home, or Navigation.snap()).
--   Navigation.route(from, to) -> Route { total, legs = { Leg } }
--   Navigation.steps(route)    -> { Step } (last one is { turn = "arrive" })
--   Navigation.renderZh(step)  -> "左轉進入泰順街，直走190公尺"   (same text as route_ref.py)
--   Navigation.stepSegs(step)  -> glossed segs for GlossText
--   Navigation.snap(x, y)      -> place on the nearest street (city metres)
--   Navigation.progress(route, x, y) -> (metres done, distance off the route, leg index)

local CityMap = require(script.Parent.CityMap)
local Seg = require(script.Parent.Seg)

local Navigation = {}

export type Place = { edge: string, d: number, x: number, y: number }
export type Leg = { ax: number, ay: number, bx: number, by: number, ent: string, len: number }
export type Route = { total: number, legs: { Leg } }
export type Step = { turn: string, ent: string?, dist: number, compass: string?, startAt: number? }

local nodes = CityMap.nodes
local edges = CityMap.edges

-- adjacency: node -> { {to, len, edgeId} }
local adj: { [string]: { { any } } } = {}
for _, e in CityMap.data.edges do
	adj[e.a] = adj[e.a] or {}
	adj[e.b] = adj[e.b] or {}
	table.insert(adj[e.a], { e.b, e.len, e.id })
	table.insert(adj[e.b], { e.a, e.len, e.id })
end

-- Cost from a place to each end node of its edge.
local function ends(p: Place): { [string]: number }
	local e = edges[p.edge]
	return { [e.a] = p.d - e.d0, [e.b] = e.d0 + e.len - p.d }
end

-- Binary-heap Dijkstra (176 nodes; a plain scan would also do, this keeps it O(E log V)).
local function dijkstra(sources: { [string]: number }, goals: { [string]: number }): (number, { string })
	local dist: { [string]: number } = {}
	local prev: { [string]: string } = {}
	local heap: { { any } } = {}
	local function push(c: number, n: string)
		table.insert(heap, { c, n })
		local i = #heap
		while i > 1 do
			local p = i // 2
			if heap[p][1] <= heap[i][1] then
				break
			end
			heap[p], heap[i] = heap[i], heap[p]
			i = p
		end
	end
	local function pop(): { any }?
		local n = #heap
		if n == 0 then
			return nil
		end
		local top = heap[1]
		heap[1] = heap[n]
		heap[n] = nil
		local i = 1
		while true do
			local l, r, m = i * 2, i * 2 + 1, i
			if l < n and heap[l][1] < heap[m][1] then
				m = l
			end
			if r < n and heap[r][1] < heap[m][1] then
				m = r
			end
			if m == i then
				break
			end
			heap[m], heap[i] = heap[i], heap[m]
			i = m
		end
		return top
	end
	for n, c in sources do
		dist[n] = c
		push(c, n)
	end
	local best, bestGoal = math.huge, nil :: string?
	while true do
		local item = pop()
		if not item then
			break
		end
		local c, n = item[1] :: number, item[2] :: string
		if c <= (dist[n] or math.huge) then
			local g = goals[n]
			if g and c + g < best then
				best, bestGoal = c + g, n
			end
			if c >= best then
				break
			end
			for _, nb in adj[n] or {} do
				local m, w = nb[1] :: string, nb[2] :: number
				if c + w < (dist[m] or math.huge) then
					dist[m] = c + w
					prev[m] = n
					push(c + w, m)
				end
			end
		end
	end
	if not bestGoal then
		return math.huge, {}
	end
	local path = { bestGoal :: string }
	local n = bestGoal :: string
	while prev[n] do
		n = prev[n]
		table.insert(path, 1, n)
	end
	return best, path
end

function Navigation.route(from: Place, to: Place): Route
	local ef, et = edges[from.edge], edges[to.edge]
	local direct = if from.edge == to.edge then math.abs(from.d - to.d) else math.huge
	local cost, path = dijkstra(ends(from), ends(to))
	if direct <= cost then
		return { total = direct, legs = { { ax = from.x, ay = from.y, bx = to.x, by = to.y, ent = ef.ent, len = direct } } }
	end
	local legs: { Leg } = {}
	local n0 = nodes[path[1]]
	table.insert(legs, { ax = from.x, ay = from.y, bx = n0.x, by = n0.y, ent = ef.ent, len = ends(from)[path[1]] })
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		for _, nb in adj[a] do
			if nb[1] == b then
				local na, nbn = nodes[a], nodes[b]
				table.insert(legs, { ax = na.x, ay = na.y, bx = nbn.x, by = nbn.y, ent = edges[nb[3]].ent, len = nb[2] })
				break
			end
		end
	end
	local nl = nodes[path[#path]]
	table.insert(legs, { ax = nl.x, ay = nl.y, bx = to.x, by = to.y, ent = et.ent, len = ends(to)[path[#path]] })
	local kept = {}
	for _, l in legs do
		if l.len > 0.5 then
			table.insert(kept, l)
		end
	end
	return { total = cost, legs = kept }
end

-- Route length only (for order generation).
function Navigation.distance(from: Place, to: Place): number
	if from.edge == to.edge then
		local direct = math.abs(from.d - to.d)
		local cost = dijkstra(ends(from), ends(to))
		return math.min(direct, cost)
	end
	return (dijkstra(ends(from), ends(to)))
end

-- ---------- directions ----------
local COMPASS = { { 0, -1, "往北" }, { 0, 1, "往南" }, { 1, 0, "往東" }, { -1, 0, "往西" } }

local function heading(l: Leg): (number, number)
	local dx, dy = l.bx - l.ax, l.by - l.ay
	local L = math.sqrt(dx * dx + dy * dy)
	if L == 0 then
		L = 1
	end
	return dx / L, dy / L
end

local function compass(hx: number, hy: number): string
	local best, bestDot = "往北", -math.huge
	for _, c in COMPASS do
		local dot = c[1] * hx + c[2] * hy
		if dot > bestDot then
			best, bestDot = c[3], dot
		end
	end
	return best
end

local function turnKind(h1x: number, h1y: number, h2x: number, h2y: number): string
	local cross = h1x * h2y - h1y * h2x -- > 0 = clockwise on screen (y down) = RIGHT turn
	local dot = h1x * h2x + h1y * h2y
	local ang = math.deg(math.atan2(cross, dot))
	if math.abs(ang) < 25 then
		return "straight"
	end
	if math.abs(ang) > 155 then
		return "uturn"
	end
	return if ang > 0 then "right" else "left"
end

function Navigation.steps(r: Route): { Step }
	local steps: { Step } = {}
	local phx, phy: number? = nil, nil
	local walked = 0
	for _, l in r.legs do
		local hx, hy = heading(l)
		local t = if phx then turnKind(phx, phy :: number, hx, hy) else "start"
		local last = steps[#steps]
		if last and last.ent == l.ent and t == "straight" then
			last.dist += l.len
		else
			table.insert(steps, { turn = t, ent = l.ent, dist = l.len, compass = compass(hx, hy), startAt = walked })
		end
		walked += l.len
		phx, phy = hx, hy
	end
	for _, s in steps do
		local rounded = math.floor(s.dist / 5 + 0.5) * 5 -- round to 5 m like a real app
		s.dist = if rounded == 0 then 5 else rounded
	end
	table.insert(steps, { turn = "arrive", ent = nil, dist = 0, compass = nil, startAt = r.total })
	return steps
end

local VERB = { left = "左轉", right = "右轉", uturn = "掉頭", straight = "直走" }

function Navigation.renderZh(s: Step, dist: number?): string
	local n = dist or s.dist
	if s.turn == "arrive" then
		return "抵達目的地"
	end
	if s.turn == "start" then
		return (s.compass :: string) .. "直走" .. tostring(n) .. "公尺"
	end
	return VERB[s.turn] .. "進入" .. CityMap.entLabel(s.ent :: string) .. "，直走" .. tostring(n) .. "公尺"
end

local function W(w: string): any
	return CityMap.words[w] or Seg.S(w)
end

-- Glossed version of renderZh. `dist` overrides the step distance (live countdown).
function Navigation.stepSegs(s: Step, dist: number?): { any }
	local n = dist or s.dist
	if s.turn == "arrive" then
		return { W("抵達"), W("目的地") }
	end
	if s.turn == "start" then
		return { W(s.compass :: string), W("直走"), Seg.P(n), W("公尺") }
	end
	local out = { W(VERB[s.turn]), W("進入") }
	for _, x in CityMap.entSegs(s.ent :: string, false) do
		table.insert(out, x)
	end
	table.insert(out, Seg.P("，"))
	table.insert(out, W("直走"))
	table.insert(out, Seg.P(n))
	table.insert(out, W("公尺"))
	return out
end

-- English versions for the stages before directions are taught (docs/PROGRESSION.md: Stage 5 teaches
-- 左轉 / 直走 / 公尺). Street names stay as tappable Chinese name chunks.
local VERB_EN = { left = "turn left", right = "turn right", uturn = "make a U-turn", straight = "go straight" }

function Navigation.stepEn(s: Step, dist: number?): { any }
	local n = dist or s.dist
	if s.turn == "arrive" then
		return { Seg.P("Arrive") }
	end
	if s.turn == "start" then
		return { Seg.P(("Go %d m"):format(n)) }
	end
	local out = { Seg.P(VERB_EN[s.turn] and (string.upper(string.sub(VERB_EN[s.turn], 1, 1)) .. string.sub(VERB_EN[s.turn], 2)) or "Go") , Seg.P(" onto ") }
	for _, x in CityMap.entSegs(s.ent :: string, false) do
		table.insert(out, x)
	end
	table.insert(out, Seg.P((", %d m"):format(n)))
	return out
end

function Navigation.bannerEn(steps: { Step }, i: number, dist: number): { any }
	local cur, nxt = steps[i], steps[i + 1]
	if not cur or cur.turn == "arrive" or not nxt then
		return Navigation.stepEn(cur or steps[#steps], dist)
	end
	if nxt.turn == "arrive" then
		return { Seg.P(("In %d m, arrive"):format(dist)) }
	end
	local out = { Seg.P(("In %d m, %s onto "):format(dist, VERB_EN[nxt.turn] or "go")) }
	for _, x in CityMap.entSegs(nxt.ent :: string, false) do
		table.insert(out, x)
	end
	return out
end

-- Live banner text, the way a phone reads it while you ride: how far to go on this street, then the
-- next manoeuvre. "直走190公尺，然後右轉進入泰順街" / "直走40公尺，然後抵達目的地".
-- `dist` is the live distance left on the current step. Falls back to stepSegs at the destination.
function Navigation.bannerSegs(steps: { Step }, i: number, dist: number): { any }
	local cur, nxt = steps[i], steps[i + 1]
	if not cur or cur.turn == "arrive" or not nxt then
		return Navigation.stepSegs(cur or steps[#steps], dist)
	end
	local out = { W("直走"), Seg.P(dist), W("公尺"), Seg.P("，"), W("然後") }
	if nxt.turn == "arrive" then
		table.insert(out, W("抵達"))
		table.insert(out, W("目的地"))
		return out
	end
	table.insert(out, W(VERB[nxt.turn]))
	table.insert(out, W("進入"))
	for _, x in CityMap.entSegs(nxt.ent :: string, false) do
		table.insert(out, x)
	end
	return out
end

-- ---------- positions ----------
-- Nearest point on any street to (x, y), city metres. Returns a Place plus the distance to it.
function Navigation.snap(x: number, y: number): (Place, number)
	local best: Place? = nil
	local bestD = math.huge
	for _, e in CityMap.data.edges do
		local a, _, dx, dy = CityMap.edgeGeom(e)
		local t = math.clamp((x - a.x) * dx + (y - a.y) * dy, 0, e.len)
		local px, py = a.x + dx * t, a.y + dy * t
		local dd = (px - x) ^ 2 + (py - y) ^ 2
		if dd < bestD then
			bestD = dd
			best = { edge = e.id, d = e.d0 + t, x = px, y = py }
		end
	end
	return best :: Place, math.sqrt(bestD)
end

-- How far along the route (x, y) is, and how far off it. Projects onto every leg, keeps the nearest.
function Navigation.progress(r: Route, x: number, y: number): (number, number, number)
	local walked, bestOff, bestDone, bestLeg = 0, math.huge, 0, 1
	for i, l in r.legs do
		local dx, dy = l.bx - l.ax, l.by - l.ay
		local L = math.max(l.len, 1e-6)
		local t = math.clamp(((x - l.ax) * dx + (y - l.ay) * dy) / (L * L), 0, 1)
		local px, py = l.ax + dx * t, l.ay + dy * t
		local off = math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
		if off < bestOff - 0.5 or (off <= bestOff + 0.5 and walked + t * l.len > bestDone) then
			bestOff, bestDone, bestLeg = math.min(off, bestOff), walked + t * l.len, i
		end
		walked += l.len
	end
	return bestDone, bestOff, bestLeg
end

-- Index of the step the rider is on, given metres done; and metres left until the step ends.
function Navigation.currentStep(steps: { Step }, done: number): (number, number)
	for i = 1, #steps - 1 do
		local s = steps[i]
		local nextStart = steps[i + 1].startAt or math.huge
		if done < nextStart then
			return i, nextStart - done
		end
		local _ = s
	end
	return #steps, 0
end

-- Polyline points of a route (city metres), for the map.
function Navigation.points(r: Route): { { number } }
	local pts = {}
	for i, l in r.legs do
		if i == 1 then
			table.insert(pts, { l.ax, l.ay })
		end
		table.insert(pts, { l.bx, l.by })
	end
	return pts
end

return Navigation
