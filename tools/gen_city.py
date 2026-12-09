#!/usr/bin/env python3
"""Generate the big-city layout: streets, lanes (巷), alleys (弄), addresses and restaurant branches.

Outputs
  data/city.json   street graph + street names + addresses + restaurants (compact, ids not segs)
  data/nav.json    tier-7 "Maps & directions" characters + glossed direction words
  docs/city-map.png  quick overview picture (needs matplotlib)

Taipei-FLAVOURED, not Taipei-ACCURATE: street names are real Taipei names but the geometry is
invented. Deterministic: same seed -> same city. Run:  python3 tools/gen_city.py
"""
import json, math, random, sys
from pathlib import Path
from pypinyin import pinyin, Style

ROOT = Path(__file__).resolve().parents[1]
SEED = 20261209
random.seed(SEED)
W, H = 1800, 1400          # metres
HOUSE_SPACING = 14         # metres of frontage per house-number step

# ------------------------------------------------------------------ glosses
chars_db = json.loads((ROOT / "data/chars.json").read_text(encoding="utf-8"))["chars"]
NEW_CHAR_EN = {
    # street-name characters not in tiers 1-6
    "羅": "(sound) Lo", "斯": "(sound) Si", "福": "good fortune", "亥": "Hai (12th earthly branch)",
    "州": "prefecture, state", "田": "field", "永": "forever", "康": "healthy, well", "麗": "beautiful",
    "水": "water",
    # navigation characters
    "直": "straight", "走": "walk, go", "公": "public; metric", "尺": "foot (unit of length)",
    "左": "left", "轉": "turn", "右": "right", "進": "advance, enter", "入": "enter",
    "抵": "arrive at", "達": "reach", "目": "eye; item", "的": "(possessive); target", "前": "front, ahead",
    "廳": "hall (restaurant)", "掉": "drop; turn around", "然": "so; then", "後": "after, behind",
    "繼": "continue", "續": "continue",
}
def char_en(c):
    if c in chars_db: return chars_db[c]["en"]
    if c in NEW_CHAR_EN: return NEW_CHAR_EN[c]
    raise KeyError(f"no gloss for character {c!r}")

def seg(word, en, per=None):
    """Glossed word seg in the shared data format."""
    pys = [p[0] for p in pinyin(word, style=Style.TONE, errors="ignore")]
    t3 = [p[0] for p in pinyin(word, style=Style.TONE3, errors="ignore")]
    zys = [p[0] for p in pinyin(word, style=Style.BOPOMOFO, errors="ignore")]
    out = []
    for i, c in enumerate(word):
        tone = int(t3[i][-1]) if t3[i][-1].isdigit() else 1
        out.append({"c": c, "py": pys[i], "zy": zys[i], "tone": tone,
                    "en": (per or {}).get(c) or char_en(c)})
    return {"w": word, "py": "".join(pys), "zy": " ".join(zys), "en": en, "chars": out}

# ------------------------------------------------------------------ street definitions
# kind: road(路, arterial) / street(街). axis: NS (x fixed) / EW (y fixed). span = (start, end) along axis.
# sections: [(from_coord, label)] for 段.  short = branch-name stem.
S = {}
def street(id, name, en, kind, axis, at, span, short=None, sections=None, per=None):
    S[id] = dict(id=id, name=name, en=en, kind=kind, axis=axis, at=at, span=span,
                 short=short or name[:-1], sections=sections or [], per=per or {})

street("hp", "和平東路", "Heping East Road", "road", "EW", 250, (0, 1800),
       sections=[(0, "一段"), (1000, "二段")])
street("xh", "辛亥路", "Xinhai Road", "road", "EW", 1150, (0, 1800), sections=[(0, "二段")])
street("rs", "羅斯福路", "Roosevelt Road", "road", "NS", 150, (250, 1150),
       sections=[(250, "三段"), (700, "四段")], short="羅斯福")
street("xs", "新生南路", "Xinsheng South Road", "road", "NS", 1650, (250, 1150),
       sections=[(250, "三段")], short="新生")
street("jh", "金華街", "Jinhua Street", "street", "EW", 430, (150, 900))
street("ts", "泰順街", "Taishun Street", "street", "EW", 620, (330, 1650))
street("wz", "溫州街", "Wenzhou Street", "street", "EW", 880, (150, 1450))
street("pc", "浦城街", "Pucheng Street", "street", "NS", 330, (250, 1150))
street("lq", "龍泉街", "Longquan Street", "street", "NS", 520, (250, 880))    # the food street
street("sd", "師大路", "Shida Road", "road", "NS", 700, (250, 1150), short="師大")
street("qt", "青田街", "Qingtian Street", "street", "NS", 900, (250, 1150))
street("yk", "永康街", "Yongkang Street", "street", "NS", 1250, (250, 1150))
street("ls", "麗水街", "Lishui Street", "street", "NS", 1450, (430, 1150))
FOOD_STREETS = ["lq", "ts", "sd"]

def axis_point(st, coord):
    return (st["at"], coord) if st["axis"] == "NS" else (coord, st["at"])

def direction(st):
    return (0, 1) if st["axis"] == "NS" else (1, 0)       # NS: north->south, EW: west->east

def left_of(d):  # screen coords, y down: left of travelling direction d
    return (d[1], -d[0])

def dist(a, b): return math.hypot(a[0] - b[0], a[1] - b[1])

def seg_seg_dist(p1, p2, q1, q2):
    def pt_seg(p, a, b):
        dx, dy = b[0] - a[0], b[1] - a[1]
        l2 = dx * dx + dy * dy
        t = 0 if l2 == 0 else max(0, min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l2))
        return dist(p, (a[0] + t * dx, a[1] + t * dy))
    def cross(a, b, c): return (b[0]-a[0])*(c[1]-a[1]) - (b[1]-a[1])*(c[0]-a[0])
    d1, d2 = cross(q1, q2, p1), cross(q1, q2, p2)
    d3, d4 = cross(p1, p2, q1), cross(p1, p2, q2)
    if d1*d2 < 0 and d3*d4 < 0: return 0.0
    return min(pt_seg(p1, q1, q2), pt_seg(p2, q1, q2), pt_seg(q1, p1, p2), pt_seg(q2, p1, p2))

# ------------------------------------------------------------------ entities (streets, lanes, alleys)
# An entity is a polyline with one straight segment; stations are distances along it where nodes sit.
ENT = {}            # id -> dict(kind, parent, number, a, b, len, dir, name_ref ...)
geom = []           # (entity id, p, q) for collision tests

def add_entity(id, kind, a, b, parent=None, number=None, street_id=None, side=None, at=None):
    L = dist(a, b)
    d = ((b[0]-a[0])/L, (b[1]-a[1])/L)
    ENT[id] = dict(id=id, kind=kind, a=a, b=b, len=L, dir=d, parent=parent, number=number,
                   street=street_id, side=side, at=at, stations={0.0: None, L: None})
    geom.append((id, a, b))
    return ENT[id]

for st in S.values():
    a = axis_point(st, st["span"][0]); b = axis_point(st, st["span"][1])
    add_entity(st["id"], st["kind"], a, b, street_id=st["id"])

# intersections between streets
for sa in S.values():
    for sb in S.values():
        if sa["axis"] == "EW" and sb["axis"] == "NS":
            x, y = sb["at"], sa["at"]
            if sa["span"][0] <= x <= sa["span"][1] and sb["span"][0] <= y <= sb["span"][1]:
                ENT[sa["id"]]["stations"][float(x - sa["span"][0])] = ("X", sb["id"])
                ENT[sb["id"]]["stations"][float(y - sb["span"][0])] = ("X", sa["id"])

def near_ok(p, q, parent, min_d):
    for eid, a, b in geom:
        if eid == parent: continue
        if seg_seg_dist(p, q, a, b) < min_d: return False
    return True

def house_no(d, side):  # side "L" odd, "R" even
    return 2 * int(d // HOUSE_SPACING) + (1 if side == "L" else 2)

lane_count = 0
def grow_lanes(parent_id, kind, spacing, lane_len, min_gap, prob, first_margin):
    """Branch child entities off a parent entity at spaced stations."""
    global lane_count
    P = ENT[parent_id]
    stations = sorted(P["stations"])
    d = first_margin
    last = -1e9
    tries = 0
    while d < P["len"] - first_margin and tries < 400:
        tries += 1
        d += random.uniform(spacing * 0.7, spacing * 1.3)
        if d > P["len"] - first_margin: break
        if min(abs(d - s) for s in stations) < 28: continue
        if d - last < min_gap or random.random() > prob: continue
        side = random.choice(["L", "R"])
        n = house_no(d, side)
        L = random.uniform(*lane_len)
        base = (P["a"][0] + P["dir"][0] * d, P["a"][1] + P["dir"][1] * d)
        lv = left_of(P["dir"]); v = lv if side == "L" else (-lv[0], -lv[1])
        end = (base[0] + v[0] * L, base[1] + v[1] * L)
        # keep lanes inside the ring of outer arterials (x 150..1650, y 250..1150)
        if not (160 < end[0] < 1640 and 260 < end[1] < 1140): continue
        if not near_ok(base, end, parent_id, 26): continue
        if any(seg_seg_dist(base, end, a, b) < 26 for eid, a, b in geom
               if ENT[eid]["parent"] == parent_id and False): continue
        lane_count += 1
        cid = f"{parent_id}.{n}"
        if cid in ENT: continue
        ch = add_entity(cid, kind, base, end, parent=parent_id, number=n, street_id=P["street"], side=side, at=d)
        P["stations"][float(d)] = ("B", cid)
        ch["stations"][0.0] = ("B", parent_id)
        last = d

for sid in list(S):
    grow_lanes(sid, "lane", spacing=95, lane_len=(70, 230), min_gap=70, prob=0.95, first_margin=40)
for eid in [e for e in list(ENT) if ENT[e]["kind"] == "lane"]:
    if ENT[eid]["len"] >= 90:
        grow_lanes(eid, "alley", spacing=55, lane_len=(32, 55), min_gap=50, prob=0.95, first_margin=30)

# ------------------------------------------------------------------ nodes + edges
nodes, edges = {}, []
def node_at(p):
    key = (round(p[0], 1), round(p[1], 1))
    if key not in nodes: nodes[key] = f"n{len(nodes)+1}"
    return nodes[key]
for eid, E in ENT.items():
    ds = sorted(E["stations"])
    prev = None
    E["edges"] = []
    for dd in ds:
        p = (E["a"][0] + E["dir"][0]*dd, E["a"][1] + E["dir"][1]*dd)
        nid = node_at(p)
        if prev is not None and dd - prev[0] > 0.5:
            edges.append({"id": f"e{len(edges)+1}", "a": prev[1], "b": nid, "ent": eid,
                          "d0": round(prev[0], 1), "len": round(dd - prev[0], 1)})
            E["edges"].append(edges[-1]["id"])
        prev = (dd, nid)
node_list = [{"id": nid, "x": round(k[0], 1), "y": round(k[1], 1)} for k, nid in nodes.items()]

# connectivity check
adj = {}
for e in edges:
    adj.setdefault(e["a"], []).append(e["b"]); adj.setdefault(e["b"], []).append(e["a"])
seen, stack = set(), [node_list[0]["id"]]
while stack:
    n = stack.pop()
    if n in seen: continue
    seen.add(n); stack.extend(adj.get(n, []))
assert len(seen) == len(node_list), f"graph not connected: {len(seen)}/{len(node_list)}"

def edge_for(eid, d):
    for ed in edges:
        if ed["ent"] == eid and ed["d0"] - 0.01 <= d <= ed["d0"] + ed["len"] + 0.01: return ed
    raise ValueError((eid, d))

# ------------------------------------------------------------------ street names
words, name_segs = {}, {}
def W_(word, en, per=None):
    if word not in words: words[word] = seg(word, en, per)
    return words[word]

def street_name_segs(sid, d=None):
    """Seg list for a street entity: name (+ section 段 if the road has them)."""
    st = S[sid]
    out = [W_(st["name"], st["en"], st["per"])]
    if st["sections"] and d is not None:
        lab = None
        for start, l in st["sections"]:
            if d + st["span"][0] >= start: lab = l
        sec_en = {"一段": "Section 1", "二段": "Section 2", "三段": "Section 3", "四段": "Section 4"}[lab]
        out.append(W_(lab, sec_en + " (of a long road)"))
    return out

CITY = W_("臺北市", "Taipei City (臺 is the formal form of 台, used on address plates)", {"臺": "Tai (formal form of 台)"})
DIST = W_("大安區", "Da'an District")
LEX = {k: W_(*v) for k, v in {
    "巷": ("巷", "lane (a side street off a road)"),
    "弄": ("弄", "alley (a smaller lane off a 巷)"),
    "號": ("號", "No. (house number)"),
    "樓": ("樓", "floor (3樓 = 3rd floor)"),
    "二": ("二", "two (2nd branch)"), "三": ("三", "three (3rd branch)"), "四": ("四", "four (4th branch)"),
}.items()}

# ------------------------------------------------------------------ addresses & restaurants
used = set()   # (entity, number)
def place_on(eid, d=None, side=None, avoid=()):
    E = ENT[eid]
    for _ in range(60):
        dd = d if d is not None else random.uniform(16, E["len"] - 16)
        if any(abs(dd - s) < 11 for s in E["stations"]): d = None; continue
        sd = side or random.choice(["L", "R"])
        # global distance along the root street for numbering (lanes/alleys number from their own start)
        n = house_no(dd + (0 if E["kind"] != "road" and E["kind"] != "street" else 0), sd)
        if (eid, n) in used: d = None; continue
        # keep houses off other entities: need clearance from child lanes' junctions on this side
        bad = False
        for s, tag in E["stations"].items():
            if tag and tag[0] == "B" and tag[1] != E.get("parent") and ENT[tag[1]]["side"] == sd and abs(dd - s) < 14:
                bad = True
        if bad: d = None; continue
        used.add((eid, n)); return dd, sd, n
    return None

def street_dist(eid, d):
    """Distance used for numbering on the root street (includes span offset for 段)."""
    return d

def address_record(prefix, eid, d, side, n, floor=None):
    E = ENT[eid]
    ed = edge_for(eid, d)
    p = (E["a"][0] + E["dir"][0]*d, E["a"][1] + E["dir"][1]*d)
    lv = left_of(E["dir"]); v = lv if side == "L" else (-lv[0], -lv[1])
    rec = {"id": prefix, "ent": eid, "no": n, "edge": ed["id"], "d": round(d, 1), "side": side,
           "x": round(p[0], 1), "y": round(p[1], 1), "nx": round(v[0]), "ny": round(v[1])}
    if floor: rec["floor"] = floor
    return rec

def address_parts(eid):
    """Chain of entities from the street down to eid -> ('lq', lane#, alley#)."""
    E = ENT[eid]
    if E["kind"] in ("road", "street"): return E["id"], None, None
    if E["kind"] == "lane": return E["street"], E["number"], None
    parent = ENT[E["parent"]]
    return E["street"], parent["number"], E["number"]

addresses, restaurants = [], []
street_ents = [e for e in ENT if ENT[e]["kind"] in ("road", "street")]
lane_ents = [e for e in ENT if ENT[e]["kind"] == "lane"]
alley_ents = [e for e in ENT if ENT[e]["kind"] == "alley"]

# --- restaurants: brands come from data/restaurants.json (real hand-typed menus)
rdata = json.loads((ROOT / "data/restaurants.json").read_text(encoding="utf-8"))["restaurants"]
brands = {r["id"]: r for r in rdata}
BRANCH = W_("店", "shop, store (branch)")
def short_seg(sid):
    st = S[sid]
    word = st["short"]
    per = {}
    # per-char glosses for the short names come from the same gloss tables
    return W_(word, st["en"].replace(" Road", "").replace(" Street", "").replace(" South", ""), per)

ORD = {1: None, 2: "二", 3: "三", 4: "四"}
branch_count = {}
def add_restaurant(brand, sid, eid):
    pos = place_on(eid)
    if pos is None: return False
    d, side, n = pos
    k = branch_count[(brand, sid)] = branch_count.get((brand, sid), 0) + 1
    rid = f"{brand}-{sid}-{k}"
    rec = address_record(rid, eid, d, side, n)
    b = brands[brand]
    rec.update({"brand": brand, "menuRef": b.get("menuRef"), "licenseRequired": b.get("licenseRequired", 0),
                "payBase": b.get("payBase", 80), "food": sid == "lq", "branchShort": S[sid]["short"],
                "branchNo": k, "nameEn": f'{b["nameEn"]} ({S[sid]["short"]}' + (f" #{k}" if k > 1 else "") + " branch)"})
    restaurants.append(rec)
    short_seg(sid)
    return True

# food street: 龍泉街 gets 4 branches of each brand (most restaurants are here)
for brand in brands:
    for _ in range(4): add_restaurant(brand, "lq", "lq")
# scattered: 8 more across the other streets, a third of them inside a lane
others = [s_ for s_ in S if s_ != "lq"]
for _ in range(8):
    brand = random.choice(list(brands)); sid = random.choice(others)
    eid = sid
    if random.random() < 0.35:
        lanes = [e for e in lane_ents if ENT[e]["street"] == sid and ENT[e]["len"] > 70]
        if lanes: eid = random.choice(lanes)
    add_restaurant(brand, sid, eid)

# --- delivery addresses
home_ent = next(e for e in lane_ents if ENT[e]["street"] == "pc" and ENT[e]["len"] > 80)
home_pos = place_on(home_ent, d=ENT[home_ent]["len"] * 0.5, side="L") or place_on(home_ent)
hd, hs, hn = home_pos
home = address_record("home", home_ent, hd, hs, hn, floor=4)
TARGET = 160
pool = lane_ents * 3 + alley_ents * 3 + street_ents * 2
tries = 0
while len(addresses) < TARGET and tries < 4000:
    tries += 1
    eid = random.choice(pool)
    pos = place_on(eid)
    if pos is None: continue
    d, side, n = pos
    floor = random.choice([1, 2, 2, 3, 3, 3, 4, 4, 5, 5, 6])
    rec = address_record(f"a{len(addresses)+1:03d}", eid, d, side, n, floor=floor)
    addresses.append(rec)

# ------------------------------------------------------------------ street table for the client
streets_out = []
for eid, E in ENT.items():
    sid, lane, alley = address_parts(eid)
    row = {"id": eid, "kind": E["kind"], "street": sid, "edges": E["edges"], "len": round(E["len"], 1)}
    if E["kind"] in ("road", "street"):
        st = S[sid]
        row.update({"name": st["name"], "nameEn": st["en"], "axis": st["axis"],
                    "sections": [{"from": f, "label": l} for f, l in st["sections"]], "short": st["short"]})
        street_name_segs(sid, 0)
    else:
        row.update({"parent": E["parent"], "number": E["number"], "side": E["side"], "at": round(E["at"], 1)})
    streets_out.append(row)
for sid in S:
    for _, lab in [(0, "")] + [(f, l) for f, l in S[sid]["sections"]]:
        if lab: street_name_segs(sid, [f for f, l in S[sid]["sections"] if l == lab][0] - S[sid]["span"][0])

# ------------------------------------------------------------------ navigation vocabulary (tier 7)
NAV_WORDS = [
    ("直走", "go straight"), ("左轉", "turn left"), ("右轉", "turn right"), ("掉頭", "make a U-turn"),
    ("公尺", "meters"), ("路口", "intersection"), ("進入", "enter (a lane or alley)"),
    ("然後", "then"), ("繼續", "continue"), ("前往", "head to"), ("抵達", "arrive at"),
    ("目的地", "destination"), ("餐廳", "restaurant"),
]
for w_, en in NAV_WORDS: W_(w_, en)
for d4 in ("往東", "往西", "往南", "往北"):
    W_(d4, {"往東": "heading east", "往西": "heading west", "往南": "heading south", "往北": "heading north"}[d4])

tier_chars = []
for w_ in words.values():
    for ch in w_["chars"]:
        if ch["c"] not in chars_db and ch["c"] not in tier_chars: tier_chars.append(ch["c"])
nav_chars = {}
for w_ in words.values():
    for ch in w_["chars"]:
        if ch["c"] in tier_chars:
            nav_chars[ch["c"]] = {"py": ch["py"], "zy": ch["zy"], "tone": ch["tone"], "en": ch["en"], "tier": 7}
nav = {
    "note": "Tier 7 = characters that appear on the map / in directions and are not in tiers 1-6. "
            "Merge into the chars dataset (tools/build_data.py does).",
    "tier": {"id": 7, "name": [seg("地圖", "map", {"地": "ground, place", "圖": "picture, map"}) if False else
                               seg("地圖", "map")], "nameEn": "Maps & directions", "chars": tier_chars},
    "chars": nav_chars,
    "words": {w_: s for w_, s in words.items() if any(c in nav_chars for c in w_)},
}

city = {
    "note": f"Generated by tools/gen_city.py (seed {SEED}). Street names are real Taipei names; geometry is invented. "
            "Coordinates are metres, x east, y south. d = distance along the entity from its start. "
            "Side L/R is relative to the entity's direction of travel; odd numbers on L, even on R. "
            "Entity direction: NS streets run north->south, EW streets west->east, lanes/alleys run away from their parent.",
    "width": W, "height": H, "houseSpacing": HOUSE_SPACING,
    "foodStreet": "lq", "nodes": node_list, "edges": edges, "entities": streets_out,
    "home": home, "addresses": addresses, "restaurants": restaurants,
    "lex": {"city": CITY, "district": DIST, **LEX, "branch": BRANCH},
    "words": {w_: s for w_, s in words.items()},
}
(ROOT / "data/city.json").write_text(json.dumps(city, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
(ROOT / "data/nav.json").write_text(json.dumps(nav, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

# ------------------------------------------------------------------ report + picture
kinds = {k: sum(1 for e in ENT.values() if e["kind"] == k) for k in ("road", "street", "lane", "alley")}
food = sum(1 for r in restaurants if r["food"])
print(f"nodes {len(node_list)}  edges {len(edges)}  entities {kinds}")
print(f"addresses {len(addresses)}  restaurants {len(restaurants)} ({food} on food streets, {len(restaurants)-food} elsewhere)")
print(f"new tier-7 chars: {len(tier_chars)} -> {''.join(tier_chars)}")
try:
    import matplotlib; matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib import font_manager
    fig, ax = plt.subplots(figsize=(14, 11))
    col = {"road": ("#444", 3.2), "street": ("#777", 2.0), "lane": ("#aaa", 1.1), "alley": ("#c9c9c9", 0.8)}
    for eid, E in ENT.items():
        c, lw = col[E["kind"]]; ax.plot([E["a"][0], E["b"][0]], [E["a"][1], E["b"][1]], color=c, lw=lw, solid_capstyle="round")
    ax.scatter([a["x"] for a in addresses], [a["y"] for a in addresses], s=7, c="#3b7ddd", label=f"{len(addresses)} addresses")
    ax.scatter([r["x"] for r in restaurants if r["food"]], [r["y"] for r in restaurants if r["food"]], s=48, c="#e8442b", label="restaurant (food street zone)")
    ax.scatter([r["x"] for r in restaurants if not r["food"]], [r["y"] for r in restaurants if not r["food"]], s=48, c="#f5a623", label="restaurant (scattered)")
    ax.scatter([home["x"]], [home["y"]], s=140, marker="*", c="#2ca25f", label="your apartment (start)")
    for sid, st in S.items():
        x, y = axis_point(st, st["span"][0])
        ax.annotate(st["en"], (x, y), fontsize=7, color="#222", xytext=(2, -8 if st["axis"] == "EW" else 2), textcoords="offset points")
    ax.set_xlim(-30, W + 30); ax.set_ylim(H + 30, -30); ax.set_aspect("equal"); ax.legend(loc="lower right", fontsize=8)
    ax.set_title("Generated city (metres) - invented geometry with Taipei street names")
    (ROOT / "docs").mkdir(exist_ok=True)
    fig.savefig(ROOT / "docs/city-map.png", dpi=90, bbox_inches="tight")
    print("wrote docs/city-map.png")
except Exception as ex:
    print("no picture:", ex)
