--!strict
-- A Taipei 巷/弄 for one address, ported from js/world/loc-alley.js. Built in a frame whose local -z runs
-- into the lane and +z back to the main street (Layout.alleys). Odd door numbers on the left (x < 0), even
-- on the right, like real Taipei lanes. Seeded from address.id so it always looks the same.

local Build = require(script.Parent.Build)
local Props = require(script.Parent.Props)
local Layout = require(script.Parent.Layout)

local Alley = {}

local HW = 1.8 -- half lane width (m)
local LOT_MIN, LOT_MAX = 3.4, 4.4

local function parts(address: any): (string, string, string)
	local street = if typeof(address.street) == "string" then address.street else Layout.segText(address.street or {})
	local lane = if address.lane ~= nil then tostring(address.lane) .. "巷" else ""
	local alley = if address.alley ~= nil then tostring(address.alley) .. "弄" else ""
	return street, lane, alley
end
Alley.parts = parts

type Lot = { z0: number, z1: number, door: number? }

local function doorPlate(b: Build.Builder, n: number, addrLine: string, x: number, y: number, z: number)
	-- Taipei door plate: blue enamel, white number, address line above
	b:box(0xf2f2f2, x - 0.33, y - 0.22, z - 0.01, x + 0.33, y + 0.22, z + 0.005, { collide = false })
	b:sign(tostring(n) .. "號", 0.6, 0.38, x, y, z + 0.02, { bg = 0x1d4f9a, fg = 0xffffff, sub = addrLine, pad = 0.08 })
end

local function buildLot(root: Build.Builder, lot: Lot, side: number, rng: Random, addrLine: string, minFloors: number): (number?, CFrame?)
	local w = lot.z0 - lot.z1
	local wallX = side * HW
	local floors = math.max(4 + rng:NextInteger(0, 1), minFloors)
	local top = 3.2 + floors * 3 - 0.2
	-- local frame: x along the wall from the entrance, z out of the wall into the lane
	local yaw = if side < 0 then math.pi / 2 else -math.pi / 2
	local gz = if side < 0 then lot.z0 else lot.z1
	local b = root:sub("Lot", wallX, 0, gz, yaw)

	local gcol = ({ 0xb0aca2, 0xa8b0a8, 0xc0b8a8, 0xe0dcd2, 0xc8c0b0, 0xd8d0c8 })[rng:NextInteger(1, 6)]
	b:box(gcol, 0, 0, -0.25, w, 3.2, 0, { mat = if rng:NextNumber() < 0.5 then "Concrete" else "Brick" })
	b:box(0x55534e, 0, 0, 0, w, 0.12, 0.06)
	b:box(0x8f8b84, 0, 0, -9, w, top, -0.25, { mat = "Concrete" }) -- building mass behind the wall
	Props.facade(b, 0, w, 3.2, top, rng, ({ 0xe8e2d8, 0xd0c8b8, 0xc0c4c0, 0xd8c8c0 })[rng:NextInteger(1, 4)], 0.35)

	if lot.door == nil then
		if rng:NextNumber() < 0.5 and w > 3 then
			b:box(0xdddddd, 0.5, 0, -0.05, w - 0.5, 2.6, 0.02, { mat = "Metal" })
			b:box(0x6a6a68, 0.4, 2.6, -0.05, w - 0.4, 2.9, 0.12)
		else
			b:box(0x161a22, 0.8, 1.1, -0.02, w - 0.8, 2.3, 0.005)
			b:box(0x5d6268, 0.7, 1.0, 0, w - 0.7, 2.4, 0.25, { transparency = 0.8 })
		end
		return nil, nil
	end

	local n = lot.door :: number
	local dw = 1.2
	local dc = if side < 0 then w * (0.3 + rng:NextNumber() * 0.15) else w - w * (0.3 + rng:NextNumber() * 0.15)
	local d0, d1 = dc - dw / 2, dc + dw / 2
	b:box(0x3a3a38, d0 - 0.08, 0, -0.02, d1 + 0.08, 2.45, 0.04)
	local style = rng:NextInteger(1, 3)
	if style == 1 then -- red double door with brass knobs and 春 diamonds
		b:box(0xa02018, d0, 0.05, -0.01, d1, 2.35, 0.06)
		b:box(0x7a1610, dc - 0.01, 0.05, 0.06, dc + 0.01, 2.35, 0.07)
		b:cyl(0xc8a040, 0.05, 0.03, dc - 0.15, 1.25, 0.08, "z")
		b:cyl(0xc8a040, 0.05, 0.03, dc + 0.15, 1.25, 0.08, "z")
		b:sign("春", 0.26, 0.26, dc - 0.32, 1.85, 0.08, { bg = 0xd8231b, fg = 0x1a1a1a, yaw = 0 })
		b:sign("福", 0.26, 0.26, dc + 0.32, 1.85, 0.08, { bg = 0xd8231b, fg = 0x1a1a1a })
	elseif style == 2 then -- barred gate over a dark stairwell
		local gc = if rng:NextNumber() < 0.5 then 0x2f4a3a else 0x4a4e54
		b:box(gc, d0, 0.05, 0.0, d1, 1.1, 0.04)
		b:box(0x0c0e12, d0, 1.1, -0.04, d1, 2.3, -0.03)
		for x = d0 + 0.06, d1 - 0.02, 0.12 do
			b:box(gc, x - 0.012, 1.1, 0.0, x + 0.012, 2.35, 0.03, { collide = false })
		end
		b:box(gc, d0, 2.3, 0.0, d1, 2.38, 0.04)
	else -- aluminium door with a frosted window
		b:box(0x8a9096, d0, 0.05, -0.01, d1, 2.35, 0.04, { mat = "Metal" })
		b:box(0x2a3a4a, d0 + 0.12, 1.0, 0.04, d1 - 0.12, 2.2, 0.045, { glow = true })
	end
	-- intercom panel with one button per floor, step, light above the door, meter box
	b:box(0xb8b4a8, d1 + 0.15, 1.15, 0.0, d1 + 0.35, 1.6, 0.04)
	for k = 0, 4 do
		b:box(0x3a3a3a, d1 + 0.2, 1.22 + k * 0.07, 0.04, d1 + 0.3, 1.26 + k * 0.07, 0.05, { collide = false })
	end
	b:box(0x8a8a86, d0 - 0.2, 0, 0, d1 + 0.2, 0.12, 0.35)
	b:box(0xfff0c8, dc - 0.12, 2.55, 0.0, dc + 0.12, 2.65, 0.12, { glow = true })
	local ox = if d0 > w / 2 then 0.4 else w - 0.9
	b:box(0x9a9a92, ox, 1.2, 0.0, ox + 0.5, 1.75, 0.18)
	-- door plate right of the door as seen from the lane
	doorPlate(b, n, addrLine, math.min(d1 + 0.75, w - 0.35), 2.05, 0.02)
	b:prompt("door:" .. n, tostring(n) .. "號", dc, 1.2, 0.8, "按門鈴 Ring", 7)
	return n, b:toWorld(dc, 0, 1.4) -- LookVector (local -z) faces the door
end

export type Result = { spawn: CFrame, doors: { [number]: CFrame }, model: Model }

function Alley.build(parent: Instance, frame: CFrame, address: any): Result
	local rng = Build.rng(tostring(address.id))
	local street, lane, sub = parts(address)
	local addrLine = street .. lane .. sub
	local root = Build.new(parent, frame, "Alley_" .. tostring(address.id))
	root.model:SetAttribute("AddressId", address.id)

	local doors: { number } = {}
	local seen = {}
	for _, d in address.doorsInAlley or {} do
		local n = tonumber(d)
		if n and n > 0 and not seen[n] then
			seen[n] = true
			table.insert(doors, n)
		end
	end
	if #doors == 0 then
		local n = tonumber(address.number) or 7
		for k = -3, 3 do
			if n + k * 2 > 0 then
				table.insert(doors, n + k * 2)
			end
		end
	end
	table.sort(doors)
	local left, right = {}, {}
	for _, n in doors do
		table.insert(if n % 2 == 1 then left else right, n)
	end

	local function plan(nums: { number }): ({ Lot }, number)
		local lots: { Lot } = {}
		local z = 0
		local corner = LOT_MIN + rng:NextNumber()
		table.insert(lots, { z0 = z, z1 = z - corner, door = nil })
		z -= corner
		for _, n in nums do
			local w = LOT_MIN + rng:NextNumber() * (LOT_MAX - LOT_MIN)
			table.insert(lots, { z0 = z, z1 = z - w, door = n })
			z -= w
		end
		return lots, z
	end
	local L, lEnd = plan(left)
	local R, rEnd = plan(right)
	local endZ = math.min(lEnd, rEnd) - 2.5
	for _, side in { { L, lEnd }, { R, rEnd } } do
		local lots, z = side[1], side[2]
		while z - endZ > 0.5 do
			local w = math.min(LOT_MAX, z - endZ)
			table.insert(lots, { z0 = z, z1 = z - w, door = nil })
			z -= w
		end
	end

	local minFloors = math.max(4, (tonumber(address.floor) or 4) - 1)
	local doorSpots: { [number]: CFrame } = {}
	local doorZ: { number } = {}
	for _, s in { { L, -1 }, { R, 1 } } do
		for _, lot in s[1] do
			local n, cf = buildLot(root, lot, s[2], rng, addrLine, minFloors)
			if n and cf then
				doorSpots[n] = cf
				table.insert(doorZ, (root.origin:PointToObjectSpace(cf.Position).Z) / Build.M)
			end
		end
	end

	-- lane surface, gutters, patched strip, dead-end wall
	root:box(0x5a5c5e, -HW, -0.1, endZ, HW, 0.0, 0.0, { mat = "Concrete" })
	root:box(0x3e4042, -HW, 0.0, endZ, -HW + 0.25, 0.02, 0.0, { collide = false })
	root:box(0x3e4042, HW - 0.25, 0.0, endZ, HW, 0.02, 0.0, { collide = false })
	root:box(0x4a4c4e, -0.6, 0.0, endZ, 0.4, 0.01, -1, { collide = false })
	root:box(0x9a948a, -HW - 0.3, 0, endZ - 0.3, HW + 0.3, 3.4, endZ, { mat = "Brick" })
	root:box(0x6a7a5a, -HW, 3.4, endZ - 0.3, HW, 3.5, endZ - 0.1)

	-- parked scooters + plants, never in front of a door
	local function nearDoor(z: number): boolean
		for _, dz in doorZ do
			if math.abs(dz - z) < 1.6 then
				return true
			end
		end
		return false
	end
	local cols = { 0xc23b2a, 0x2a2a2a, 0xe8e8e8, 0x3a6a9a, 0xd8d0b0, 0x5a7a3a }
	local z = -2.0
	while z > endZ + 1.5 do
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		if not nearDoor(z) then
			if rng:NextNumber() < 0.6 then
				Props.scooter(root, side * (HW - 0.45), z, math.pi / 2 + rng:NextNumber() * 0.3 - 0.15, cols[rng:NextInteger(1, #cols)])
			else
				Props.plant(root, side * (HW - 0.3), z, 0.8 + rng:NextNumber() * 0.6, 0xc87a4a, 0x3a7a32)
			end
		end
		z -= 1.6 + rng:NextNumber() * 1.6
	end

	-- overhead wires + wall lamps
	for wz = -3, math.floor(endZ) + 2, -5 do
		local wy = 5.8 + rng:NextNumber()
		root:box(0x111111, -HW, wy, wz, HW, wy + 0.03, wz + 0.03, { collide = false, shadow = false })
	end
	for lz = -4, math.floor(endZ) + 3, -8 do
		local side = if (lz // 8) % 2 == 0 then -1 else 1
		root:box(0x444444, side * HW - side * 0.4, 3.6, lz - 0.05, side * HW, 3.65, lz + 0.05)
		root:box(0xfff1d0, side * HW - side * 0.45, 3.5, lz - 0.12, side * HW - side * 0.25, 3.6, lz + 0.12, { glow = true })
		root:light(0xffe0b0, 10, 2.2, side * (HW - 0.5), 3.3, lz)
	end

	-- lane sign at the entrance (pole on the left corner) and the 弄 sub-sign
	local px, pz = -HW - 0.25, 0.35
	root:cyl(0x6a6e72, 0.05, 3.4, px, 1.7, pz)
	root:sign(street .. " " .. lane, 1.3, 0.45, px + 0.55, 3.1, pz + 0.03, { bg = 0x1d4f9a, fg = 0xffffff, lit = true })
	root:sign(street .. " " .. lane, 1.3, 0.45, px + 0.55, 3.1, pz - 0.03, { bg = 0x1d4f9a, fg = 0xffffff, lit = true, yaw = math.pi })
	if sub ~= "" then
		root:sign(sub, 0.6, 0.32, px + 0.32, 2.62, pz + 0.03, { bg = 0x1d4f9a, fg = 0xffffff, lit = true })
		root:sign(sub, 0.6, 0.32, px + 0.32, 2.62, pz - 0.03, { bg = 0x1d4f9a, fg = 0xffffff, lit = true, yaw = math.pi })
	end
	-- wall plate just inside the lane, facing walkers coming in
	root:sign(addrLine, 0.9, 0.3, -HW + 0.02, 2.75, -0.9, { bg = 0x1d4f9a, fg = 0xffffff, yaw = math.pi / 2 })

	-- a resident at the far end
	Props.person(root, 0.5, endZ + 1.2, 0, 0x7a8a6a, 0x3a3a3a, 0x2a2a2a)

	return {
		spawn = root:spawnPoint(0.4, 1.8, 0),
		doors = doorSpots,
		model = root.model,
	}
end

return Alley
