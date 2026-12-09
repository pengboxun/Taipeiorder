--!strict
-- Small reusable props, all in meters in a builder's local frame (see Build.lua).
local Build = require(script.Parent.Build)
type Builder = Build.Builder

local Props = {}

-- Parked scooter, facing local +x (yaw rotates it). Low-poly: body, seat, wheels, handlebar, plate.
function Props.scooter(b: Builder, x: number, z: number, yaw: number, color: number, helmet: number?)
	local s = b:sub("Scooter", x, 0, z, yaw)
	s:cyl(0x1a1a1a, 0.24, 0.1, -0.62, 0.24, 0, "z")
	s:cyl(0x1a1a1a, 0.24, 0.1, 0.62, 0.24, 0, "z")
	s:box(color, -0.75, 0.3, -0.2, 0.45, 0.62, 0.2) -- body
	s:box(0x222222, -0.7, 0.62, -0.17, 0.05, 0.75, 0.17) -- seat
	s:box(0x6a6a6a, -0.15, 0.3, -0.16, 0.45, 0.36, 0.16) -- floorboard
	s:box(color, 0.45, 0.3, -0.15, 0.62, 1.05, 0.15) -- front shield
	s:box(0x333333, 0.5, 1.05, -0.35, 0.58, 1.1, 0.35) -- handlebar
	s:box(0xfff6d8, 0.62, 0.85, -0.07, 0.64, 0.95, 0.07, { glow = true })
	s:box(0xf2f2f2, -0.78, 0.4, -0.12, -0.76, 0.52, 0.12)
	if helmet then
		s:ball(helmet, 0.15, -0.35, 0.9, 0)
	end
	return s
end

function Props.plant(b: Builder, x: number, z: number, h: number, pot: number, leaf: number)
	b:cyl(pot, 0.2, 0.32, x, 0.16, z)
	b:ball(leaf, 0.22 + h * 0.12, x, 0.32 + h * 0.35, z, { collide = false })
	b:ball(leaf, 0.16 + h * 0.08, x + 0.1, 0.32 + h * 0.6, z - 0.05, { collide = false })
end

function Props.stool(b: Builder, x: number, z: number, color: number, h: number?)
	local hh = h or 0.45
	b:cyl(color, 0.17, 0.04, x, hh - 0.02, z)
	b:box(color, x - 0.13, 0, z - 0.13, x + 0.13, hh - 0.04, z + 0.13, { transparency = 0.15 })
end

-- Window-type AC unit stuck to a wall that faces +z.
function Props.ac(b: Builder, x: number, y: number, z: number)
	b:box(0xd8d8d4, x - 0.35, y - 0.25, z, x + 0.35, y + 0.25, z + 0.45)
	b:box(0x8a8a86, x - 0.3, y - 0.2, z + 0.45, x + 0.3, y + 0.2, z + 0.46)
	b:box(0x55585c, x - 0.38, y - 0.3, z, x + 0.38, y - 0.25, z + 0.5)
end

-- Upper storeys over a shop: concrete/tile wall facing +z with rows of windows (some lit), iron grilles,
-- and an AC unit or two. x from 0..w, starting at y0, up to y1. rng keeps it deterministic.
function Props.facade(b: Builder, x0: number, w: number, y0: number, y1: number, rng: Random, wallColor: number, litChance: number, grille: boolean?)
	b:box(wallColor, x0, y0, -0.4, x0 + w, y1, 0, { mat = "Concrete" })
	b:box(0x2c2e33, x0 - 0.05, y1, -0.5, x0 + w + 0.05, y1 + 0.25, 0.1)
	local floorH = 3.0
	local y = y0 + 0.9
	while y + 1.5 < y1 do
		local nWin = if w > 5 then 2 else 1
		for i = 1, nWin do
			local cx = x0 + w * i / (nWin + 1)
			local ww = math.min(1.8, w / (nWin + 1) * 1.2)
			local lit = rng:NextNumber() < litChance
			local col = if lit then (if rng:NextNumber() < 0.5 then 0xc8a878 else 0x9ab0c8) else 0x1d2430
			b:box(col, cx - ww / 2, y, -0.02, cx + ww / 2, y + 1.3, 0.01, { glow = lit, collide = false, transparency = if lit then 0.35 else 0 })
			if grille ~= false and rng:NextNumber() < 0.55 then
				-- 鐵窗: a cage of bars sticking out of the window (one see-through box keeps the part count low)
				b:box(0x2e3134, cx - ww / 2 - 0.05, y - 0.1, 0.01, cx + ww / 2 + 0.05, y + 1.4, 0.4, { transparency = 0.78, collide = false })
			else
				b:box(0x7b7e82, cx - ww / 2 - 0.08, y - 0.1, 0, cx + ww / 2 + 0.08, y - 0.02, 0.12, { collide = false })
			end
		end
		if rng:NextNumber() < 0.35 then
			Props.ac(b, x0 + w - 0.6, y + 0.4, 0)
		end
		y += floorH
	end
end

-- Blocky stand-in person (no animation), facing local +z after yaw.
function Props.person(b: Builder, x: number, z: number, yaw: number, shirt: number, pants: number, hair: number, opts: { apron: number?, cap: number?, scale: number? }?)
	local o = opts or {}
	local s = b:sub("Person", x, 0, z, yaw)
	local k = o.scale or 1
	s:box(pants, -0.17 * k, 0, -0.1 * k, -0.02 * k, 0.8 * k, 0.1 * k, { collide = false })
	s:box(pants, 0.02 * k, 0, -0.1 * k, 0.17 * k, 0.8 * k, 0.1 * k, { collide = false })
	s:box(shirt, -0.22 * k, 0.8 * k, -0.12 * k, 0.22 * k, 1.42 * k, 0.12 * k)
	if o.apron then
		s:box(o.apron, -0.18 * k, 0.55 * k, 0.12 * k, 0.18 * k, 1.3 * k, 0.13 * k, { collide = false })
	end
	s:box(shirt, -0.3 * k, 0.85 * k, -0.08 * k, -0.22 * k, 1.38 * k, 0.08 * k, { collide = false })
	s:box(shirt, 0.22 * k, 0.85 * k, -0.08 * k, 0.3 * k, 1.38 * k, 0.08 * k, { collide = false })
	s:box(0xe0b896, -0.11 * k, 1.42 * k, -0.11 * k, 0.11 * k, 1.68 * k, 0.11 * k, { collide = false })
	s:box(hair, -0.12 * k, 1.6 * k, -0.12 * k, 0.12 * k, 1.72 * k, 0.1 * k, { collide = false })
	if o.cap then
		s:box(o.cap, -0.12 * k, 1.68 * k, -0.12 * k, 0.12 * k, 1.74 * k, 0.2 * k, { collide = false })
	end
end

-- Taipei street lamp: pole at the curb, arm over the road (local +z), warm light.
function Props.streetLamp(b: Builder, x: number, z: number, armLen: number)
	b:cyl(0x55595e, 0.08, 7.5, x, 3.75, z)
	b:box(0x55595e, x - 0.05, 7.4, z, x + 0.05, 7.5, z + armLen)
	b:box(0xfff1d0, x - 0.2, 7.3, z + armLen - 0.5, x + 0.2, 7.4, z + armLen, { glow = true })
	b:light(0xffd9a0, 16, 1.6, x, 7.0, z + armLen - 0.25)
end

return Props
