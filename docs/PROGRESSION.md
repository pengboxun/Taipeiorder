# Gameplay progression: introducing Chinese gradually

Output of a four-expert panel (TCSL curriculum professor, Chinese linguist, learning-game designer, Taipei classroom teacher), merged by us. It replaces "everything on, then pass a test to turn pinyin off".

**Evidence caveat.** The panelists mostly worked from principles and did not open most of the studies they linked. Treat the research claims below as leads to verify (links at the end), not citations. The design decisions don't depend on any single study.

## Diagnosis
Every character currently carries four codes at once (hanzi, pinyin/zhuyin, tone colour, English card), on top of a 3D world, a phone and a money counter. A beginner can't decode all of it, and the characters themselves are the only thing they came to learn. All four panelists agree: **characters are the content; everything else is scaffolding that must appear for a reason and leave for a reason, driven by what the player does, never the clock.**

## Decisions on the points the panel disagreed about
| Question | Decision |
|---|---|
| Tone colours | **Off by default.** Offered once (Stage 2) after the player has tapped glosses a few times; shown only on the tapped word, never on the whole screen; fades before pinyin does. Spoken-tone sandhi (一, 不, 3rd+3rd) is never coloured as printed. We log on/off so we can A/B it. |
| Pinyin vs zhuyin | **Ask once at placement; never show both.** Default pinyin. Zhuyin is a choice, not a lesson. |
| Audio | **From minute one**, tap-to-hear on every word (all four agree). Pre-recorded Taiwan Mandarin, not runtime TTS (see engineering notes). |
| The pinyin lock + paid peek | **Replaced** by "mastery by use" (below). Money never gates help. |
| Character vs word glosses | **Word first.** Per-character breakdown is a second tap, shown only for transparent words (電話, 手機); hidden for opaque ones (東西, 小吃) and for names (臺北, 龍泉). |
| Tier order | **By task function, ≤10 new characters per stage**, not by category. Rare menu characters (滷 控 鮑 噌), surnames and street names become *whole-word recognition only* (never tested as characters). |
| "Nothing tells you if the order is wrong" | Kept as the late-game rule, but **early stages have the shop assistant read your order back in Chinese** (listening practice, catches mistakes). It stops in Stage 5. After a complaint, a one-tap "what did I miss?" card. |

## Placement (30 seconds, not a test)
1. Can you read 一二三 and 大小? 2. Do you read pinyin, zhuyin or neither? 3. Can you speak Chinese but not read?
Sets the starting scaffold (zero-characters: picture + plain characters, pinyin on tap; pinyin-reader: characters + pinyin on tap; heritage: audio first, no romanisation, zhuyin if they know it). Changeable any time.

## The layer ladder
Layers: **A** characters, **B** audio on tap, **C** pinyin/zhuyin, **D** English gloss, **E** word breakdown, **F** tone colour. Shown = on screen by default, tap = one tap away, opt = player can enable.

| Stage | Real-world skill | A | B | C | D | E | F |
|---|---|---|---|---|---|---|---|
| 0 Onboarding (orders 1-3, ~5 min) | read a price, count items | shown | tap | tap | tap (1 item) | – | – |
| 1 Quantities | 一杯 兩杯 三十五元 | shown | tap | tap | tap | – | – |
| 2 The drink order | order 微糖去冰 at a real shop | shown | tap | tap | tap | 2nd tap | opt |
| 3 Food + notes | 不要加辣, 放門口 | shown | tap | tap, fades on known | tap | 2nd tap | opt, fading |
| 4 Addresses | read 20巷3弄5號3樓 (as nested lanes) | shown | tap | fades | tap | 2nd tap | opt |
| 5 Directions | follow 左轉/直走/公尺 | shown | tap | on request | tap | tap | off |
| 6 Delivery talk | 麻煩放門口, 不好意思 | shown | tap | on request | tap | tap | off |
| 7 Full run | whole job, one tap for help | shown | tap | mastered words hidden | tap | tap | off |
Never fades: characters and audio. Fades first: English on known words, then tone colour, then pinyin.

Rules: first payout within 90 seconds; orders 1-3 are scripted single-item jobs; the first gloss is a highlighted word the player is *led* to tap; a layer appears after the player does something (taps a gloss 5 times, misses a word twice), not after a lecture.

## Stage contents (about 8-10 new characters each)
0-1: 一二三四五十 兩 杯 元 and 大小 (money + quantities). 2: 冰 熱 糖 少 半 無 微 去 + 紅茶 珍珠奶茶 (compounds of known characters). 3: 飯 湯 雞 肉 蛋 菜 麵 辣 加 不 要; notes 放 門口; 滷/鹽 as whole-word recognition. 4: 市 區 路 街 巷 弄 號 樓 東西南北 (teach the chain 市>區>路>巷>弄>號>樓 once; street names are name chunks). 5: 左 右 轉 直 走 前 進 公尺 抵達. 6: 請 謝謝 電話 管理室 備註 客人. 7: long-tail menu and surnames, recognition only. Teach 二 vs 兩 (digits vs amounts) in Stage 1, 號 vs 號碼 and floor counting (1樓 = ground, 地下一樓 = B1) in Stage 4.

## Mastery by use (replaces lock + paid peek)
- Each word/character has a hidden **strength**. A correct use in real work (read an order item, entered it correctly, followed a direction, read a door number) raises it; a miss lowers it slowly.
- **Fading:** after 2 correct uses the reading goes faint; after correct use on **3 separate days** it is hidden. Tap shows it **free**, and logs the look-up.
- **Clean-read bonus:** a job read with all layers off for a word pays a bonus (e.g. +10% no pinyin, +5% no English). Peeking only forfeits the bonus. The player can also self-select "hard mode" for the same bonus.
- **Relock decay:** if a hidden word is later wrong in real orders, its reading returns quietly. No punishment.
- **Spaced reappearance:** weak words come back within ~3 orders, medium ~10, strong ~30. New-word load: unknown words are at most ~10-15% of a slip.
- **Learning-centre test** becomes an *optional licence exam* built from words the player already used; it confirms and upgrades the licence (pay multiplier), failing it costs nothing.
- The economy stays motivating through the clean-read bonus, licence multipliers, vehicles and furniture, with visible progress (e.g. apartment change) inside ~30 minutes. Guard against "skip learning for cash".

## Difficulty curve
Order 1: one item, one known word, ~6 characters, no timer, no distractors. Order 10: 2-3 items, quantities, one new word, ~20 characters, a short direction. Order 50: add-ons, sugar/ice, a note, pinyin hidden on mastered words, alley directions, real pay risk from mistakes.
**The city grows with the stages:** Stage 0-2 jobs run between 龍泉街 shops and nearby street-level addresses (≤300 m, no alleys); lanes in Stage 4; alleys and long routes only from Stage 5.

## Already in the repo
`data/stages.json` (tools/gen_stages.py), `data/wordflags.json` incl. sandhi readings (tools/tone_rules.py), and `tools/mastery_ref.py` (the model, with passing tests). Handoff for Claude Code: `roblox/docs/HANDOFF-PROGRESSION.md`.

## Engineering changes this implies
- `Config`/state: replace tier locks with a per-word strength table (counts + distinct days), stage unlocks, layer toggles, placement result.
- `data/chars.json`: re-tier by function (stages above); add per-word flags `transparent` (breakdown allowed), `name` (whole-word only), `recognitionOnly`, `spoken` tone for sandhi words (一杯 yì bēi, 不要 búyào, 你好 ní hǎo) via a small rule engine, not a per-character table.
- Audio: one clip per word; **Roblox audio upload cost, moderation and licensing are unverified**; check before committing to a plan. Real recordings in Taiwan Mandarin (MOE standard) preferred over TTS.
- Order generator: stage-aware (distance, slip length, new-word share, review words).
- Research logging (needs IRB; many Roblox players are minors): first exposure, gloss taps, peeks, per-layer on/off times, cart error rate per word, drop-off by order number, day-1/day-7 return, a pre/post 30-character check, a short cognitive-load self-rating after orders 3, 10 and 50.

## Still unresolved
1. Zhuyin-first for Taipei-schooled learners vs pinyin default (decided: ask once; revisit with data).
2. Whether tone colour helps at all (decided: opt-in + logged A/B).
3. A real native-speaker review of every gloss, reading and Taiwan-usage note before release.

## Leads to verify (not read by the panel)
Liu et al. 2011 on pitch contours and tone learning (https://www.lrdc.pitt.edu/perfettilab/pubpdfs/Liu_et_al-2011-Language_Learning.pdf, the one source actually fetched); Hacking Chinese on tone colours (https://hackingchinese.com/does-using-colour-to-represent-mandarin-tones-make-them-easier-to-learn/); pinyin and orthography papers (https://www.cambridge.org/core/journals/bilingualism-language-and-cognition/article/reading-pinyin-activates-character-orthography-for-highly-experienced-learners-of-chinese/20B74CCBBBA28B3E1C5735833A3FD9E1); frequency/word lists (https://lingua.mtsu.edu/chinese-computing/statistics/, https://tocfl.edu.tw/).
