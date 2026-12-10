# Handoff: gradual-introduction progression (paste to Claude Code after the city work, or before it)

Read `docs/PROGRESSION.md` (the plan and the reasons) first. New data and reference code are already in the repo:

| File | What |
|---|---|
| `data/stages.json` | Every character placed in a stage wave (<= 10 new per wave) or a bin (`names`, `longTail`, `app`). Replaces tier-based unlocking |
| `data/wordflags.json` | `spoken` (sandhi: 一 / 不 / 3rd+3rd surface readings), `name` (whole-word only), `transparent`, `opaque` (breakdown allowed / hidden) |
| `tools/mastery_ref.py` | The mastery-by-use model with passing tests. **Port its rules exactly** |
| `tools/gen_stages.py`, `tools/tone_rules.py` | Regenerate the two data files. After either, run `python3 roblox/tools/build_data.py` |

Rules: edit files on disk, Rojo stays the source of truth, don't publish. `Data.load("stages")` and `Data.load("wordflags")` exist after build_data.

## 1. Strip the first screen
> Rebuild the phone and gloss UI around layers A characters, B audio, C pinyin/zhuyin, D English, E word breakdown, F tone colour. Stage 0 shows only large characters with a speaker button; one tap on a word gives its meaning (English, one small card) and pinyin together. No tone colours, no zhuyin, no breakdown, no settings, no tests tab, no licence/shop/furniture UI, no timer. App chrome labels (飯到了, 地圖, 錢包, 設定 …) stay in **English** until their stage/feature unlocks. Keep the money counter and one arrow telling the player where to go.

## 2. Placement
> On first run show a 30-second, 3-question placement (read 一二三/大小? pinyin, zhuyin or neither? speak but not read?). Save the result and use it to set the starting layers: zero characters → plain characters, reading on tap; pinyin reader → pinyin on tap; heritage → audio first, no romanisation. Pinyin vs zhuyin is chosen here and never shown together. Everything is changeable later in settings (which stay hidden until Stage 2).

## 3. Mastery model replaces the lock
> Port `tools/mastery_ref.py` to a server-side `Mastery.lua` module. Remove: tier tests as a gate, passing-locks-pinyin, and the NT$5 Peek cost. A "use" event is fired when the player reads/enters/follows something correctly or wrongly in real work (order item entered, door number matched, direction followed). Reading layer per word: full → faint (2 correct) → hidden (3 distinct days). Tap to see a reading is **free**, is logged, and forfeits the clean-read bonus (+10% no pinyin, +5% no English). A wrong answer on a hidden word quietly restores its reading. Persist strength and days in the DataStore profile; keep the existing server-authoritative rules.

## 4. Stages, waves, and layer unlocks
> Unlock stage waves from `stages.json` using `Mastery.wave_unlocked` (>= 70% of the previous wave at strength >= 2). Use the layer ladder in PROGRESSION.md: after the player taps glosses ~5 times offer tone colours once (opt-in, only on the tapped word, never whole screen, never coloured for spoken sandhi); show the per-character breakdown on a second tap only for words not in `wordflags.opaque` / `name`; show `wordflags.spoken` as a second line once Stage 2 is passed. Names and long-tail characters are whole-word recognition only: never put them in tests or per-character cards.

## 5. Orders follow the stage
> Make the order generator stage-aware: the slip uses only words from unlocked waves plus review words; the share of words below strength 3 stays <= 15% (`slip_ok`); weak words reappear first (`pick_review`). Stages 0-2 use short street-level jobs from 龍泉街 shops (<= 300 m, no lanes or alleys), Stage 4 adds lanes, Stage 5 adds alleys and long routes. First three orders are scripted single-item jobs; the player is led to tap one highlighted word; first payout within 90 seconds.

## 6. Shop read-back and error feedback
> In Stages 0-4 the shop assistant reads the order back in Chinese (audio + text) before it is placed, so mistakes can be caught and listening is practised. From Stage 5 the read-back stops. After any complaint at the door show a one-tap "what did I miss?" card pointing at the wrong item/option.

## 7. Licence exam, audio, logging
> The learning-centre test becomes an optional licence exam, available when `Mastery.exam_ready(stage chars)` (>= 75% hidden). Built from words the player has actually used; failing costs nothing; passing upgrades the licence. Audio: wire a per-word clip lookup (clips come later; check Roblox's audio upload rules and cost before planning real recordings; fall back to a silent speaker button). Log (server side, consent first, IRB pending): first exposure, gloss taps, look-ups, layer on/off, cart errors per word, orders-to-dropout, plus the `DevPassTier` hook becomes a Studio-only `DevSetStage` helper.

## 8. Check
> Play stage 0 from a fresh profile and report: what is on screen in the first minute, time to first payout, whether tapping a word works on a phone-sized viewport, and everything that is still cluttered. Then use a dev helper to advance to Stage 2 and confirm tone-colour opt-in, breakdown rules, and the spoken-tone line for 一杯 and 不要.
