#!/usr/bin/env python3
"""Convert ../data/*.json into Rojo JSON-modules under src/shared/Data/.

Each top-level key of each dataset becomes its own file, and long lists are
split into parts, so no single ModuleScript gets huge.
  data/chars.json -> src/shared/Data/chars/tiers.json, chars.json, words.json ...
Run from anywhere:  python3 roblox/tools/build_data.py
"""
import json, shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "data"
OUT = ROOT / "roblox" / "src" / "shared" / "Data"
MAX_BYTES = 90_000          # target ceiling per generated file
DATASETS = ["chars", "menu", "restaurants", "addresses", "orders", "notes", "shop", "city", "stages", "wordflags"]

def dump(p, v):
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(json.dumps(v, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

def size(v):
    return len(json.dumps(v, ensure_ascii=False, separators=(",", ":")).encode())

def slim_chars(d):
    # Peek cards need only the reading + meaning; example words are web-only.
    chars = {}
    for c, v in d["chars"].items():
        chars[c] = {k: v[k] for k in ("py", "zy", "tone", "en", "tier") if k in v}
    return {"tiers": d["tiers"], "chars": chars, "words": d["words"]}

def split_value(base, key, v):
    """Yield (filename, value) pairs; split big dicts by item and lists by chunk."""
    if size(v) <= MAX_BYTES:
        yield f"{key}.json", v
        return
    if isinstance(v, list):
        part, cur = 1, []
        for item in v:
            cur.append(item)
            if size(cur) > MAX_BYTES and len(cur) > 1:
                last = cur.pop()
                yield f"{key}__{part}.json", cur
                part, cur = part + 1, [last]
        if cur:
            yield f"{key}__{part}.json", cur
    elif isinstance(v, dict):
        # dict -> a list of [k, v] pairs so ordering/parts merge back losslessly
        pairs = [[k, x] for k, x in v.items()]
        part, cur = 1, []
        for pr in pairs:
            cur.append(pr)
            if size(cur) > MAX_BYTES and len(cur) > 1:
                last = cur.pop()
                yield f"{key}__{part}.pairs.json", cur
                part, cur = part + 1, [last]
        if cur:
            yield f"{key}__{part}.pairs.json", cur
    else:
        yield f"{key}.json", v

def main():
    # Clear only the generated dataset folders; Data/init.lua (the loader) is hand-written and lives here too.
    OUT.mkdir(parents=True, exist_ok=True)
    for name in DATASETS:
        if (OUT / name).exists():
            shutil.rmtree(OUT / name)
    report = []
    for name in DATASETS:
        d = json.loads((SRC / f"{name}.json").read_text(encoding="utf-8"))
        if name == "chars":
            d = slim_chars(d)
            nav = json.loads((SRC / "nav.json").read_text(encoding="utf-8"))   # tier 7: maps & directions
            d["tiers"] = d["tiers"] + [nav["tier"]]
            d["chars"].update(nav["chars"])
            d["words"].update(nav["words"])
        for key, v in d.items():
            if v is None:
                # A ModuleScript returning nil makes require() throw; absent key reads as nil anyway.
                continue
            for fn, part in split_value(OUT, key, v):
                dump(OUT / name / fn, part)
                report.append((f"{name}/{fn}", (OUT / name / fn).stat().st_size))
    report.sort(key=lambda r: -r[1])
    print(f"wrote {len(report)} files; largest:")
    for fn, n in report[:6]:
        print(f"  {n:>8,}  {fn}")

if __name__ == "__main__":
    main()
