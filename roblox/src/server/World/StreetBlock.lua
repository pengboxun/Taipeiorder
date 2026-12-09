--!strict
-- The 龍泉街 shop block at night, ported from js/world/loc-street.js + milkshack-front.js (same meter
-- coordinates: facades at z = 0, +x along the street, sidewalk toward +z).
-- [shuttered][pharmacy][阿嬤滷肉飯][Milkshack][師大鹽酥雞][copy shop][城南華語中心][dumplings]
-- Branding: Milkshack / 鮮奶小屋 with an ORIGINAL milk-bottle logo; neighbours are generic (CONTRACT.md).

local Build = require(script.Parent.Build)
local Props = require(script.Parent.Props)

local StreetBlock = {}

local CENTERS = { ama = -6.5, milkshack = -0.6, yansuji = 6.5, ["learning-center"] = 16.85 }
StreetBlock.CENTERS = CENTERS

local function milkshack(b: Build.Builder)
	local green, greenDark, steel, steelDark = 0x8fae2b, 0x5d7419, 0xb8bcc0, 0x6c7075
	-- ground floor plaster piers + header, trim, base strip
	b:box(0xe4e4e1, -3.5, 0, -0.25, -3.0, 3.2, 0.06, { mat = "Concrete" })
	b:box(0xe4e4e1, 2.0, 0, -0.25, 3.5, 3.2, 0.06, { mat = "Concrete" })
	b:box(0xe4e4e1, -3.0, 2.72, -0.25, 2.0, 3.2, 0.06, { mat = "Concrete" })
	b:box(0x3b3f44, -3.0, 2.66, -0.06, 2.0, 2.74, 0.0)
	b:box(0x8d8f8c, -3.55, 0, 0.0, 3.55, 0.12, 0.12)
	-- front order counter: light wood, stainless top, glowing under-edge
	b:box(0xf2ece2, -3.0, 0.1, -0.42, 0.4, 1.04, 0.0, { mat = "Wood" })
	b:box(0x5b3b22, -3.0, 0.0, -0.4, 0.4, 0.12, 0.02)
	b:box(steel, -3.06, 1.04, -0.6, 0.46, 1.09, 0.1, { mat = "Metal" })
	b:box(0xfff1d0, -3.0, 0.98, 0.0, 0.4, 1.03, 0.012, { glow = true })
	b:box(0x222326, -0.9, 1.09, -0.45, -0.5, 1.14, -0.15) -- POS
	b:boxC(0x1a1b1d, 0.42, 0.3, 0.03, -0.7, 1.32, -0.3, -0.25)
	b:box(0xf0f0f0, -2.85, 1.09, -0.35, -2.45, 1.38, -0.1) -- menu stand
	b:box(0x69a83a, -1.95, 1.09, -0.4, -1.65, 1.36, -0.2)
	b:box(0x4b8fd6, -1.4, 1.09, -0.4, -1.2, 1.22, -0.25)
	for i = 0, 3 do
		b:cyl(0xe9e2d0, 0.045, 0.16, -2.3 + i * 0.12, 1.17, -0.45)
	end
	-- glass panel + open glass door
	b:box(0xbfe0ea, 0.42, 0.04, -0.08, 0.98, 2.66, -0.04, { mat = "Glass", transparency = 0.75 })
	b:box(steelDark, 0.38, 0, -0.1, 0.42, 2.7, -0.02)
	b:box(steelDark, 0.98, 0, -0.1, 1.02, 2.7, -0.02)
	b:ball(green, 0.22, 0.7, 1.35, -0.03, { collide = false }) -- round logo decal
	b:box(0xbfe0ea, 1.95, 0.04, -0.98, 1.99, 2.6, -0.02, { mat = "Glass", transparency = 0.75 })
	b:box(steelDark, 1.94, 0, -0.98, 2.0, 2.64, -0.94)
	b:box(0x9a9b98, 1.0, 0, -0.05, 2.0, 0.04, 0.25)
	-- tall poster beside the door + side banner
	b:sign("鮮奶\n現煮", 0.68, 1.92, 2.62, 1.55, 0.07, { bg = green, fg = 0xffffff })
	b:sign("鮮奶茶", 0.32, 1.28, -3.25, 1.75, 0.07, { bg = 0xf2f2ee, fg = greenDark, font = Enum.Font.GothamBold })
	-- promo banner on a black bar
	b:box(0x111111, -3.7, 4.3, 0.08, 3.7, 4.36, 0.42)
	b:sign("雲朵奶霜 新上市", 7.4, 1.0, 0, 3.75, 0.36, { bg = 0xf4b860, fg = 0x5a2a10, lit = true })
	-- big lime-green signboard with an original neon milk-bottle logo
	b:box(0x6f8a22, -3.75, 4.36, -0.1, 3.75, 6.5, 0.35, { glow = true })
	b:box(greenDark, -3.78, 6.48, -0.12, 3.78, 6.56, 0.38)
	b:sign("鮮奶小屋", 4.4, 1.25, 0.9, 5.6, 0.37, { fg = 0xffffff, lit = true, sub = "Milkshack", pad = 0.06 })
	b:cyl(0xffffff, 0.32, 1.1, -2.25, 5.35, 0.42, nil, { glow = true }) -- bottle body
	b:cyl(0xffffff, 0.16, 0.35, -2.25, 6.05, 0.42, nil, { glow = true }) -- neck
	b:box(0x1a1a1a, -2.4, 5.2, 0.74, -2.2, 5.45, 0.76, { collide = false }) -- cow spots
	b:box(0x1a1a1a, -2.15, 5.55, 0.74, -2.0, 5.7, 0.76, { collide = false })
	b:light(0xb6d64a, 6, 1.2, 0, 5.2, 2.4)
	-- upper storeys: dark concrete, blue neon window trim
	b:box(0x5c5f64, -3.5, 6.5, -0.4, 3.5, 12.2, -0.2, { mat = "Concrete" })
	b:box(0x2c2e33, -3.6, 12.2, -0.5, 3.6, 12.5, -0.1)
	for _, w in { { 7.9, 1.8, -2.5, 2.5 }, { 10.5, 1.5, -2.7, -0.3 }, { 10.5, 1.5, 0.3, 2.7 } } do
		local y, h, a, c = w[1], w[2], w[3], w[4]
		b:box(0x2a3a52, a, y - h / 2, -0.21, c, y + h / 2, -0.18, { collide = false })
		b:box(0x4fb2ff, a - 0.04, y - h / 2 - 0.04, -0.19, c + 0.04, y - h / 2, -0.15, { glow = true })
		b:box(0x4fb2ff, a - 0.04, y + h / 2, -0.19, c + 0.04, y + h / 2 + 0.04, -0.15, { glow = true })
		b:box(0x4fb2ff, a - 0.04, y - h / 2, -0.19, a, y + h / 2, -0.15, { glow = true })
		b:box(0x4fb2ff, c, y - h / 2, -0.19, c + 0.04, y + h / 2, -0.15, { glow = true })
	end
	Props.ac(b, 3.05, 9.35, -0.2)

	-- interior (visible through the open front)
	b:box(0xf0f0ee, -3.4, -0.05, -5.0, 3.4, 0.005, -0.05, { mat = "Marble" })
	b:box(0xe8e6e0, -3.4, 3.0, -5.0, 3.4, 3.1, -0.25)
	b:box(0xf4f4f2, -3.5, 0, -5.1, 3.5, 3.0, -5.0)
	b:box(0xf4f4f2, -3.5, 0, -5.1, -3.4, 3.0, -0.25)
	b:box(0xf4f4f2, 3.4, 0, -5.1, 3.5, 3.0, -0.25)
	for _, p in { { -2.2, -1.6 }, { -0.6, -1.6 }, { -2.2, -3.6 }, { -0.6, -3.6 }, { 1.6, -1.3 }, { 2.6, -2.6 } } do
		b:cyl(0xfff6e6, 0.11, 0.02, p[1], 2.995, p[2], nil, { glow = true })
	end
	-- customer-side inner counter + pickup tray
	b:box(0xe0cfb5, 0.1, 0.1, -3.2, 0.7, 1.04, -0.42, { mat = "Wood" })
	b:box(steel, 0.05, 1.04, -3.25, 0.78, 1.09, -0.42, { mat = "Metal" })
	b:box(0xf5f5f5, 0.3, 1.09, -2.9, 0.6, 1.24, -2.55)
	-- back prep counter with tea urns, sealing machine, fridge
	b:box(steelDark, -3.4, 0, -5.0, 0.0, 0.88, -4.35, { mat = "Metal" })
	b:box(steel, -3.4, 0.88, -5.0, 0.0, 0.92, -4.3, { mat = "Metal" })
	for i = 0, 3 do
		b:cyl(0xc9ccd0, 0.17, 0.48, -3.0 + i * 0.45, 1.16, -4.7, nil, { mat = "Metal" })
	end
	b:box(0x30343a, -0.6, 0.92, -4.95, -0.2, 1.4, -4.55)
	b:box(0xd84a2a, -0.55, 1.2, -4.56, -0.25, 1.3, -4.54)
	b:box(steelDark, -3.4, 0, -1.1, 0.1, 0.9, -0.6, { mat = "Metal" })
	b:box(steel, -3.4, 0.9, -1.15, 0.1, 0.94, -0.42, { mat = "Metal" })
	for i = 0, 5 do
		local cols = { 0xf2f2f2, 0x9fd06a, 0xe8c38a }
		b:cyl(cols[i % 3 + 1], 0.05, 0.2, -3.0 + i * 0.35, 1.04, -0.8)
	end
	b:box(0xcfd2d4, -3.4, 0, -4.2, -2.8, 1.9, -2.6)
	b:box(0xbfe6ff, -2.8, 0.25, -4.05, -2.79, 1.75, -2.75, { glow = true })
	-- TV menu boards facing the street + neon logo on the back wall
	b:sign("紅茶拿鐵 55\n珍珠鮮奶 60\n青茶 35", 1.04, 0.56, -1.7, 2.355, -0.93, { bg = 0x0d0d0e, fg = 0xf2f2f2, lit = true })
	b:sign("KUMO 雲\n奶霜系列", 1.04, 0.56, -0.5, 2.355, -0.93, { bg = 0x0d0d0e, fg = 0xc6e86a, lit = true })
	b:sign("鮮奶小屋", 1.4, 0.5, -1.6, 1.95, -4.97, { fg = 0x9fe06a, lit = true })
	Props.person(b, -1.1, -1.05, 0, 0x26282c, 0x1f2024, 0x111111, { cap = 0x26282c })
	b:light(0xfff0da, 5, 1.4, -1.5, 2.7, -2.3)
	b:light(0xffe6c4, 5, 1.0, -1.0, 2.4, 1.0)
end

local function ama(b: Build.Builder, rng: Random)
	local xa, xb = -9.5, -3.5
	b:box(0xf2f0ea, xa, 0, -5.0, xb, 3.2, -4.9) -- white tiled back wall
	b:box(0xe4e2da, xa, 3.1, -5.0, xb, 3.2, 0)
	b:box(0xd9d4c8, xa, -0.05, -5.0, xb, 0.005, 0, { mat = "Granite" })
	b:box(0xece9e0, xa, 0, -5.0, xa + 0.1, 3.2, 0)
	b:box(0xd8d4c8, xa, 0, -0.25, xa + 0.45, 3.2, 0.05, { mat = "Concrete" })
	b:box(0xd8d4c8, xb - 0.5, 0, -0.25, xb, 3.2, 0.05, { mat = "Concrete" })
	for x = xa + 0.8, xb - 1.0, 1.2 do
		b:box(0xf4fbff, x, 3.08, -4.0, x + 0.9, 3.1, -3.92, { glow = true })
		b:box(0xf4fbff, x, 3.08, -1.6, x + 0.9, 3.1, -1.52, { glow = true })
	end
	-- steam counter on the sidewalk side with three braising pots
	b:box(0xb8bcc0, -9.0, 0, -0.1, -6.1, 0.95, 0.75, { mat = "Metal" })
	b:box(0x8a8e92, -9.05, 0.95, -0.15, -6.05, 1.0, 0.8, { mat = "Metal" })
	for i = 0, 2 do
		local px = -8.55 + i * 0.95
		b:cyl(0xc9ccd0, 0.34, 0.42, px, 1.2, 0.25, nil, { mat = "Metal" })
		b:cyl(0x4a2a14, 0.32, 0.02, px, 1.41, 0.25)
		local steam = b:box(0xffffff, px - 0.15, 1.5, 0.1, px + 0.15, 2.4, 0.4, { collide = false, transparency = 0.85, shadow = false })
		local pe = Instance.new("ParticleEmitter")
		pe.Rate = 4
		pe.Lifetime = NumberRange.new(1.5, 2.5)
		pe.Speed = NumberRange.new(1, 2)
		pe.Size = NumberSequence.new(1, 3)
		pe.Transparency = NumberSequence.new(0.7, 1)
		pe.Color = ColorSequence.new(Color3.new(1, 1, 1))
		pe.Parent = steam
		steam.Transparency = 1
	end
	for i = 0, 7 do
		local cols = { 0x6a8a3a, 0xc8a050, 0x8a3a1a, 0xe8d8b0 }
		b:box(cols[i % 4 + 1], -8.9 + i * 0.35, 1.0, 0.58, -8.65 + i * 0.35, 1.07, 0.72)
	end
	-- red & white old-style sign + menu board
	b:box(0x9a1418, xa, 3.2, -0.2, xb, 4.55, 0.3, { glow = true })
	b:sign("阿嬤滷肉飯", 5.6, 1.15, -6.5, 3.875, 0.31, { fg = 0xfff8e8, lit = true, font = Enum.Font.GothamBlack })
	b:sign("滷肉飯 35\n雞肉飯 40\n排骨飯 100\n貢丸湯 30", 1.6, 1.4, -5.2, 1.95, -4.88, { bg = 0xfff8e8, fg = 0xb5171c })
	-- tables + red stools
	for _, t in { { -8.2, -2.6 }, { -6.2, -2.6 }, { -4.8, -1.5 } } do
		local tx, tz = t[1], t[2]
		b:box(0xe8e0cc, tx - 0.45, 0.72, tz - 0.4, tx + 0.45, 0.76, tz + 0.4)
		b:box(0x777777, tx - 0.03, 0, tz - 0.03, tx + 0.03, 0.72, tz + 0.03)
		for _, d in { { -0.55, 0 }, { 0.55, 0 }, { 0, 0.55 } } do
			Props.stool(b, tx + d[1], tz + d[2], 0xc8352a, 0.45)
		end
	end
	Props.person(b, -7.4, -0.75, 0, 0xf2f2f2, 0x2a2a2a, 0x8a8a8a, { apron = 0x6a2a1a, scale = 0.92 }) -- A-ma
	Props.person(b, -5.2, 1.4, math.pi, 0x3a5a7a, 0x2a2a30, 0x1a1410)
	b:light(0xf4f8ff, 6, 1.3, -6.5, 2.7, -2.0)
	Props.facade(b, xa, 6, 4.55, 13.6, rng, 0xe8e4dc, 0.5)
end

local function yansuji(b: Build.Builder, rng: Random)
	local xa, xb = 3.5, 9.5
	b:box(0xd8d2c0, xa, 0, -3.6, xb, 3.2, -3.5)
	b:box(0x3a3530, xa, 3.1, -3.6, xb, 3.2, 0)
	b:box(0x999999, xa, -0.05, -3.6, xb, 0.005, 0, { mat = "Slate" })
	b:box(0xbdb6a8, xa, 0, -3.6, xa + 0.4, 3.2, 0.05, { mat = "Concrete" })
	b:box(0xbdb6a8, xb - 0.4, 0, -3.6, xb, 3.2, 0.05, { mat = "Concrete" })
	-- fryers at the back
	b:box(0x8a8e92, 4.2, 0, -3.5, 8.8, 0.9, -2.8, { mat = "Metal" })
	for _, fx in { 4.6, 5.6, 6.6 } do
		b:box(0x2a2420, fx, 0.9, -3.4, fx + 0.8, 0.95, -2.9)
		b:box(0xe0a040, fx + 0.05, 0.951, -3.35, fx + 0.75, 0.955, -2.95, { glow = true })
	end
	b:sign("雞排 80\n鹽酥雞 60\n甜不辣 30\n四季豆 30", 0.9, 1.4, 8.2, 1.9, -3.49, { bg = 0xfff6d8, fg = 0x8a1a10 })
	for x = 4.0, 8.0, 1.5 do
		b:box(0xfff8e8, x, 3.08, -1.8, x + 1.0, 3.1, -1.7, { glow = true })
	end
	-- the stall cart: glass case with trays of skewers
	b:box(0xb8bcc0, 4.4, 0, 0.2, 8.6, 0.9, 1.0, { mat = "Metal" })
	b:box(0xd8dadc, 4.35, 0.9, 0.15, 8.65, 0.95, 1.05, { mat = "Metal" })
	b:box(0xdff4ff, 4.4, 0.95, 0.2, 8.6, 1.54, 1.0, { mat = "Glass", transparency = 0.8, collide = false })
	b:box(0x9a9ea2, 4.4, 1.54, 0.2, 8.6, 1.57, 1.0)
	b:box(0xfff6d8, 4.5, 1.52, 0.3, 8.5, 1.53, 0.9, { glow = true })
	local foods = { 0xe8c070, 0xc88a3a, 0x7a9a3a, 0xf0e0b0, 0x8a3a2a, 0xd8a060, 0x4a7a2a, 0xe0d0a0, 0xa05030, 0xf2d080 }
	for i = 0, 19 do
		local tx, tz = 4.55 + (i % 10) * 0.4, 0.35 + math.floor(i / 10) * 0.35
		b:box(0xe8e8e8, tx, 0.95, tz, tx + 0.36, 0.98, tz + 0.3)
		b:box(foods[(i * 7) % #foods + 1], tx + 0.04, 0.98, tz + 0.05, tx + 0.32, 1.03, tz + 0.25)
	end
	for i = 0, 3 do
		b:box(0xd8231b, 8.0, 0.95 + i * 0.05, 1.05, 8.45, 1.0 + i * 0.05, 1.35)
	end
	b:sign("自己夾 · 秤重計價", 4.2, 0.4, 6.5, 0.6, 1.005, { bg = 0xd8231b, fg = 0xfff8d8 })
	-- yellow sign
	b:box(0xc88a08, xa, 3.2, -0.2, xb, 4.5, 0.3, { glow = true })
	b:sign("師大鹽酥雞", 5.6, 1.12, 6.5, 3.85, 0.31, { fg = 0xb5171c, lit = true, font = Enum.Font.GothamBlack })
	Props.person(b, 6.3, -1.9, 0, 0xf2e0a0, 0x2a2a30, 0x1a1a1a, { cap = 0xd8231b, apron = 0x2a2a2a })
	Props.person(b, 7.6, 1.9, math.pi + 0.2, 0xc86a8a, 0x2a2a40, 0x2a1d14)
	b:light(0xffe6b0, 6, 1.3, 6.5, 2.6, 1.0)
	Props.facade(b, xa, 6, 4.5, 12.5, rng, 0xc8c0b0, 0.45)
end

local function learningCenter(b: Build.Builder, rng: Random)
	local xa, xb = 14, 19.5
	b:box(0xf4f6f8, xa, 0, -4.0, xb, 3.3, -3.9)
	b:box(0xf8f8f8, xa, 3.2, -4.0, xb, 3.3, 0)
	b:box(0xe8eaec, xa, -0.05, -4.0, xb, 0.005, 0)
	b:box(0xdfe3e6, xa, 0, -4.0, xa + 0.4, 3.3, 0.05, { mat = "Concrete" })
	b:box(0xdfe3e6, xb - 0.4, 0, -4.0, xb, 3.3, 0.05, { mat = "Concrete" })
	b:box(0xffffff, xa + 1, 3.18, -3.0, xb - 1, 3.2, -1.0, { glow = true })
	-- glass front with a door in the middle
	b:box(0xcfe6f2, 14.4, 0.08, -0.13, 16.3, 3.05, -0.07, { mat = "Glass", transparency = 0.7 })
	b:box(0xcfe6f2, 17.4, 0.08, -0.13, 19.1, 3.05, -0.07, { mat = "Glass", transparency = 0.7 })
	b:box(0xcfe6f2, 16.32, 0.08, -0.12, 17.38, 2.55, -0.08, { mat = "Glass", transparency = 0.6 })
	for _, x in { 14.4, 16.3, 17.4, 19.1 } do
		b:box(0x5a6068, x - 0.03, 0, -0.14, x + 0.03, 3.1, -0.06)
	end
	b:box(0x5a6068, 14.4, 3.05, -0.14, 19.1, 3.12, -0.06)
	b:box(0xb8bcc0, 17.15, 1.0, -0.05, 17.18, 1.6, -0.02)
	-- lobby: reception desk, stairs
	b:box(0xf0f0f0, 14.8, 0, -3.0, 16.2, 1.05, -2.4)
	b:box(0x2a6fa8, 14.8, 0.95, -2.41, 16.2, 1.05, -2.39)
	for i = 0, 7 do
		b:box(0xd8dade, 17.6, 0, -3.9, 19.0, 0.18 * (i + 1), -3.9 + (8 - i) * 0.35)
	end
	Props.plant(b, 18.9, -0.6, 1.3, 0xf0f0f0, 0x3a7a3a)
	-- calm blue sign + A-frame board
	b:box(0x184a74, xa, 3.3, -0.2, xb, 4.5, 0.25, { glow = true })
	b:sign("城南華語中心", 5.2, 0.8, 16.75, 4.0, 0.26, { fg = 0xffffff, lit = true, sub = "Chengnan Chinese Center · 2F" })
	b:sign("華語課 · 程度考試\n2樓", 0.6, 0.9, 15.0, 0.6, 1.0, { bg = 0x2b2d30, fg = 0xf2f2f2, depth = 0.08 })
	b:light(0xeef6ff, 6, 1.2, 16.8, 2.8, -1.5)
	Props.facade(b, xa, 5.5, 4.5, 14.5, rng, 0xdcdcd8, 0.6, false)
end

local function plainShop(b: Build.Builder, rng: Random, xa: number, xb: number, signText: string, sub: string?, bg: number, fg: number, inside: number, wall: number)
	b:box(inside, xa, 0, -3.0, xb, 3.2, -2.9)
	b:box(inside, xa, 3.1, -3.0, xb, 3.2, 0)
	b:box(0xbbbbbb, xa, -0.05, -3.0, xb, 0.005, 0)
	b:box(wall, xa, 0, -3.0, xa + 0.4, 3.2, 0.05, { mat = "Concrete" })
	b:box(wall, xb - 0.4, 0, -3.0, xb, 3.2, 0.05, { mat = "Concrete" })
	b:box(0xfff4dc, xa + 1, 3.08, -2.0, xb - 1, 3.1, -1.8, { glow = true })
	b:box(bg, xa, 3.2, -0.2, xb, 4.3, 0.3, { glow = true })
	b:sign(signText, xb - xa - 0.5, 0.95, (xa + xb) / 2, 3.75, 0.31, { fg = fg, lit = true, sub = sub })
	Props.facade(b, xa, xb - xa, 4.3, 13.3, rng, wall, 0.4)
end

local function shuttered(b: Build.Builder, rng: Random, xa: number, xb: number, signText: string?)
	b:box(0x6a6660, xa, 0, -1.0, xb, 3.6, -0.5, { mat = "Concrete" })
	b:box(0x8d9196, xa + 0.4, 0, -0.5, xb - 0.4, 2.8, -0.4, { mat = "Metal" })
	b:box(0x2a2c30, xa, 2.9, -0.5, xb, 3.6, 0.3)
	if signText then
		b:sign(signText, xb - xa - 0.6, 0.6, (xa + xb) / 2, 3.25, 0.31, { fg = 0xb8bcc4 })
	end
	Props.facade(b, xa, xb - xa, 3.6, 12.6, rng, 0x999999, 0.3)
end

export type Result = { spawns: { [string]: CFrame }, model: Model }

function StreetBlock.build(parent: Instance, frame: CFrame): Result
	local b = Build.new(parent, frame, "ShidaShopBlock")
	local rng = Build.rng("shida-street")
	-- sidewalk paving in front of the block (sits on the city sidewalk)
	b:box(0x9c9a94, -21, 0, 0, 25, 0.02, 3.9, { mat = "Pavement", collide = false })

	shuttered(b, rng, -21, -15.5, nil)
	plainShop(b, rng, -15.5, -9.5, "健康藥局", "藥師在店", 0x1a8a4a, 0xffffff, 0xf4f4f2, 0xc8c8c4)
	ama(b, rng)
	milkshack(b)
	yansuji(b, rng)
	shuttered(b, rng, 9.5, 14, "影印 · 文具")
	learningCenter(b, rng)
	plainShop(b, rng, 19.5, 25, "水餃 · 酸辣湯", "手工現包", 0x2a4a2a, 0xf2e6c0, 0xe8e0d0, 0xa8a090)

	-- parked scooters at the curb (never in front of the counters)
	Props.scooter(b, 10.6, 3.2, 0.15, 0xc23b2a)
	Props.scooter(b, 11.8, 3.3, 0.1, 0x2a2a2a, 0xe8e8e8)
	Props.scooter(b, 12.9, 3.2, 0.2, 0xd8d0b0)
	Props.scooter(b, -18.5, 3.2, -0.2, 0x5a7a3a)
	Props.scooter(b, -17.3, 3.3, -0.1, 0xe8e8e8)

	-- interactables (ids per CONTRACT-DELIVERY.md)
	b:prompt("counter:milkshack", "櫃台 Counter", -1.3, 1.1, 0.4, "鮮奶小屋")
	b:prompt("counter:ama", "櫃台 Counter", -7.5, 1.1, 1.0, "阿嬤滷肉飯")
	b:prompt("counter:yansuji", "櫃台 Counter", 6.5, 1.1, 1.3, "師大鹽酥雞")
	b:prompt("learning-center", "進去 Enter", 16.85, 1.2, 0.4, "城南華語中心")

	local spawns = {}
	for id, x in CENTERS do
		spawns[id] = b:spawnPoint(x, 2.6, 0)
	end
	return { spawns = spawns, model = b.model }
end

return StreetBlock
