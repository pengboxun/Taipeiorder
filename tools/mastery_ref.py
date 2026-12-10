#!/usr/bin/env python3
"""Reference implementation of 'mastery by use' (docs/PROGRESSION.md). Port to Luau; keep these rules.

Per character/word record: strength 0-5, correct days. 'Use' = a correct or wrong event in real work
(read an order item, entered it right, followed a direction, read a door number) - never a quiz.
  correct: strength +1;  wrong: strength -1 (floor 0)
  reading layer:  full   (strength < 2)
                  faint  (strength >= 2)         reading is lighter, tap shows it free
                  hidden (strength >= 3 AND correct on >= 3 distinct days)
  relock: a wrong answer while hidden drops it to faint and forgets all but the latest day
  review interval (orders): strength<=1 -> 3, 2-3 -> 10, >=4 -> 30
  stage waves unlock when >= 70% of the previous wave has strength >= 2
  licence exam available when >= 75% of a stage's characters are hidden
Look-ups are free but are LOGGED and forfeit the clean-read bonus (see CLEAN_BONUS).
"""
import random

FAINT_AT, HIDE_AT, HIDE_DAYS = 2, 3, 3
INTERVAL = lambda s: 3 if s <= 1 else 10 if s <= 3 else 30
CLEAN_BONUS = {"no_pinyin": 0.10, "no_english": 0.05}
WAVE_UNLOCK, EXAM_SHARE, MAX_UNKNOWN_SHARE = 0.70, 0.75, 0.15

class Mastery:
    def __init__(self): self.r = {}; self.orders = 0
    def rec(self, k): return self.r.setdefault(k, {"s": 0, "days": set(), "seen_at": -999})
    def use(self, k, correct, day):
        r = self.rec(k); was = self.layer(k); r["seen_at"] = self.orders
        if correct:
            r["s"] = min(5, r["s"] + 1); r["days"].add(day)
        else:
            r["s"] = max(0, r["s"] - 1)
            if was == "hidden": r["days"] = set(sorted(r["days"])[-1:]); r["s"] = min(r["s"], HIDE_AT - 1)
    def layer(self, k):
        r = self.r.get(k)
        if not r or r["s"] < FAINT_AT: return "full"
        return "hidden" if r["s"] >= HIDE_AT and len(r["days"]) >= HIDE_DAYS else "faint"
    def strength(self, k): return self.r.get(k, {"s": 0})["s"]
    def next_order(self): self.orders += 1
    def due(self, k):
        r = self.r.get(k)
        return 1e9 if not r else (self.orders - r["seen_at"]) / INTERVAL(r["s"])
    def pick_review(self, pool, n):
        return sorted(pool, key=lambda k: -self.due(k))[:n]
    def wave_unlocked(self, prev_wave):
        return not prev_wave or sum(self.strength(k) >= FAINT_AT for k in prev_wave) / len(prev_wave) >= WAVE_UNLOCK
    def exam_ready(self, stage_chars):
        return sum(self.layer(k) == "hidden" for k in stage_chars) / len(stage_chars) >= EXAM_SHARE
    def slip_ok(self, slip_words):
        unknown = [k for k in slip_words if self.strength(k) < HIDE_AT]
        return len(unknown) / max(1, len(slip_words)) <= MAX_UNKNOWN_SHARE or len(slip_words) <= 3

def tests():
    m = Mastery()
    assert m.layer("杯") == "full"
    m.use("杯", True, 1); assert m.layer("杯") == "full"
    m.use("杯", True, 1); assert m.layer("杯") == "faint"                 # 2 correct -> faint
    m.use("杯", True, 1); assert m.layer("杯") == "faint"                 # still one day -> not hidden
    m.use("杯", True, 2); m.use("杯", True, 3); assert m.layer("杯") == "hidden"   # 3 distinct days
    m.use("杯", False, 4); assert m.layer("杯") == "faint" and m.strength("杯") <= 2   # relock, quiet
    m.use("杯", True, 5); m.use("杯", True, 6); m.use("杯", True, 7); assert m.layer("杯") == "hidden"
    # review scheduling: weak words come back first
    m2 = Mastery(); m2.use("weak", False, 1); m2.use("strong", True, 1)
    for _ in range(4): m2.use("strong", True, 1)
    for _ in range(5): m2.next_order()
    assert m2.pick_review(["weak", "strong"], 1) == ["weak"]
    # waves
    m3 = Mastery(); wave = list("一二三四五")
    assert m3.wave_unlocked([]) and not m3.wave_unlocked(wave)
    for k in wave[:4]:
        m3.use(k, True, 1); m3.use(k, True, 1)
    assert m3.wave_unlocked(wave)                                          # 4/5 = 80% >= 70%
    # slip load
    m4 = Mastery()
    for k in "ABCDEFGHI": [m4.use(k, True, d) for d in (1, 2, 3)]
    assert m4.slip_ok(list("ABCDEFGHI") + ["X"]) and not m4.slip_ok(list("ABCDEFG") + ["X", "Y", "Z"])
    print("mastery model: all checks passed")

if __name__ == "__main__":
    tests()
