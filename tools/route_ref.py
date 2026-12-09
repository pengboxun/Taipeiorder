#!/usr/bin/env python3
"""Reference routing + turn-by-turn directions for data/city.json.

This is the spec for the Luau Navigation module: same algorithm, same step format. It also lets us
test the city (every address reachable, directions replay correctly) without Roblox.

    python3 tools/route_ref.py            # self-test + a few sample routes
"""
import heapq, json, math, random
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CITY = json.loads((ROOT / "data/city.json").read_text(encoding="utf-8"))
NODES = {n["id"]: (n["x"], n["y"]) for n in CITY["nodes"]}
EDGES = {e["id"]: e for e in CITY["edges"]}
ENT = {e["id"]: e for e in CITY["entities"]}

def build_adj(extra=None):
    adj = {}
    for e in CITY["edges"]:
        adj.setdefault(e["a"], []).append((e["b"], e["len"], e["id"]))
        adj.setdefault(e["b"], []).append((e["a"], e["len"], e["id"]))
    return adj
ADJ = build_adj()

def dijkstra(adj, sources, goals):
    """sources: {node: startCost}; goals: {node: endCost}. Returns (cost, node path)."""
    dist, prev, pq = {}, {}, []
    for n, c in sources.items():
        dist[n] = c; heapq.heappush(pq, (c, n))
    best, best_goal = math.inf, None
    while pq:
        c, n = heapq.heappop(pq)
        if c > dist.get(n, math.inf): continue
        if n in goals and c + goals[n] < best: best, best_goal = c + goals[n], n
        if c >= best: break
        for m, w, _ in adj.get(n, []):
            if c + w < dist.get(m, math.inf):
                dist[m] = c + w; prev[m] = n; heapq.heappush(pq, (c + w, m))
    if best_goal is None: return math.inf, []
    path, n = [best_goal], best_goal
    while n in prev: n = prev[n]; path.append(n)
    return best, path[::-1]

def ends(pos):
    e = EDGES[pos["edge"]]
    return {e["a"]: pos["d"] - e["d0"], e["b"]: e["d0"] + e["len"] - pos["d"]}

def route(frm, to):
    """frm/to: records with 'edge' and 'd'. Returns dict(total, legs[(from_xy,to_xy,entity,len)])."""
    pts, legs = [], []
    if frm["edge"] == to["edge"]:
        direct = abs(frm["d"] - to["d"])
    else:
        direct = math.inf
    cost, path = dijkstra(ADJ, ends(frm), ends(to))
    ef, et = EDGES[frm["edge"]], EDGES[to["edge"]]
    fxy, txy = (frm["x"], frm["y"]), (to["x"], to["y"])
    if direct <= cost:
        return {"total": direct, "legs": [(fxy, txy, ef["ent"], direct)]}
    # start -> first node (along frm's entity), nodes..., last node -> target (along to's entity)
    legs.append((fxy, NODES[path[0]], ef["ent"], ends(frm)[path[0]]))
    for a, b in zip(path, path[1:]):
        e = next(x for x in ADJ[a] if x[0] == b)
        legs.append((NODES[a], NODES[b], EDGES[e[2]]["ent"], e[1]))
    legs.append((NODES[path[-1]], txy, et["ent"], ends(to)[path[-1]]))
    legs = [l for l in legs if l[3] > 0.5]
    return {"total": cost, "legs": legs}

# ---------------------------------------------------------------- directions
COMPASS = {(0, -1): "往北", (0, 1): "往南", (1, 0): "往東", (-1, 0): "往西"}
def heading(p, q):
    dx, dy = q[0] - p[0], q[1] - p[1]
    L = math.hypot(dx, dy) or 1
    return (dx / L, dy / L)

def compass(h):
    return COMPASS[max(COMPASS, key=lambda k: k[0] * h[0] + k[1] * h[1])]

def turn_kind(h1, h2):
    cross = h1[0] * h2[1] - h1[1] * h2[0]          # >0 = clockwise on screen (y down) = RIGHT turn
    dot = h1[0] * h2[0] + h1[1] * h2[1]
    ang = math.degrees(math.atan2(cross, dot))
    if abs(ang) < 25: return "straight"
    if abs(ang) > 155: return "uturn"
    return "right" if ang > 0 else "left"

def steps_for(r):
    """Merge legs on the same entity into steps: [{turn, ent, dist, compass}] + final arrive."""
    steps, prev_h = [], None
    for p, q, ent, L in r["legs"]:
        h = heading(p, q)
        t = turn_kind(prev_h, h) if prev_h else "start"
        if steps and steps[-1]["ent"] == ent and t == "straight":
            steps[-1]["dist"] += L
        else:
            steps.append({"turn": t, "ent": ent, "dist": L, "compass": compass(h)})
        prev_h = h
    for s in steps: s["dist"] = int(round(s["dist"] / 5.0) * 5) or 5   # round to 5 m like a real app
    steps.append({"turn": "arrive", "ent": None, "dist": 0, "compass": None})
    return steps

def ent_label(eid):
    """Plain text of an entity as a person would say it: 龍泉街20巷3弄."""
    e = ENT[eid]
    if e["kind"] in ("road", "street"): return e["name"]
    root = ent_label(e["street"])
    if e["kind"] == "lane": return f'{root}{e["number"]}巷'
    parent = ENT[e["parent"]]
    return f'{root}{parent["number"]}巷{e["number"]}弄'

def render_zh(s):
    if s["turn"] == "arrive": return "抵達目的地"
    if s["turn"] == "start": return f'{s["compass"]}直走{s["dist"]}公尺'
    verb = {"left": "左轉", "right": "右轉", "uturn": "掉頭", "straight": "直走"}[s["turn"]]
    return f'{verb}進入{ent_label(s["ent"])}，直走{s["dist"]}公尺'

# ---------------------------------------------------------------- self test
def selftest(n=400):
    random.seed(7)
    pts = CITY["addresses"] + CITY["restaurants"] + [CITY["home"]]
    worst = 0
    for _ in range(n):
        a, b = random.sample(pts, 2)
        r = route(a, b)
        assert math.isfinite(r["total"]), (a["id"], b["id"])
        # leg lengths must add up to the reported total, and the polyline must be continuous
        assert abs(sum(l[3] for l in r["legs"]) - r["total"]) < 1.5, (a["id"], b["id"])
        for l1, l2 in zip(r["legs"], r["legs"][1:]):
            assert math.dist(l1[1], l2[0]) < 0.6
        st = steps_for(r)
        assert abs(sum(s["dist"] for s in st) - r["total"]) <= 5 * len(st), "step rounding drift"
        worst = max(worst, r["total"])
    print(f"ok: {n} random routes reachable; longest {worst:.0f} m")

if __name__ == "__main__":
    selftest()
    home = CITY["home"]
    names = {r["id"]: r for r in CITY["restaurants"]}
    random.seed(3)
    for _ in range(3):
        r = random.choice(CITY["restaurants"]); a = random.choice(CITY["addresses"])
        print(f'\n{home["id"]} -> {r["id"]} ({r["nameEn"]}): ')
        rt = route(home, r)
        for s in steps_for(rt): print("   ", render_zh(s))
        print(f'  then {r["id"]} -> {a["id"]}: {route(r, a)["total"]:.0f} m')
        for s in steps_for(route(r, a)): print("   ", render_zh(s))
