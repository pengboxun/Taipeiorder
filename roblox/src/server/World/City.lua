--!strict
-- The streets around Shida from data/addresses.json map.edges: asphalt, sidewalks, lamps, green street-name
-- signs and cheap filler buildings (one box + a few window panels each) so blocks aren't empty.
-- Detailed places (shop block, alleys, apartment front) are built by their own modules on top.

local Build = require(script.Parent.Build)
local Props = require(script.Parent.Props)
local Layout = require(script.Parent.Layout)

local M = Build.M

local City = {}

local GENERIC_SIGNS = {
	{ "便當", 0xc8352a }, { "早餐店", 0xe8a80c }, { "洗衣店", 0x2a6fa8 }, { "機車行", 0x333a44 },
	{ "咖啡", 0x5a3a24 }, { "文具", 0x1d3a6a }, { "牙醫診所", 0x1a8a4a }, { "豆花", 0xd8c8a0 },
	{ "麵店", 0xb5171c }, { "水果行", 0x4a8a2a }, { "眼鏡行", 0x2a2a2a }, { "書店", 0x6a4a2a },
	{ "火鍋", 0xa8231b }, { "理髮", 0x3a5a8a }, { "手搖飲", 0x8fae2b }, { "藥局", 0x1a8a4a },
}
local WALLS = { 0xcfc8bc, 0xb8b2a6, 0xd8d4c8, 0x9e9a92, 0xc4bcae, 0xe2dcd0, 0x8f8b84 }

local function crossTrim(nodeId: string, street: string): number
	-- Trim sidewalks/buildings at a node only where a DIFFERENT street crosses.
	local w = 0
	for _, e in Layout.edges do
		if (e.from == nodeId or e.to == nodeId) and e.street ~= street then
			w = math.max(w, e.road / 2 + e.walk)
		end
	end
	return w
end

local function fillerBuilding(parent: Instance, frame: CFrame, width: number, rng: Random)
	-- frame: origin at the building line, local +z toward the road; width in meters along local x.
	local b = Build.new(parent, frame, "Building")
	local floors = rng:NextInteger(3, 7)
	local h = floors * 3 + 1
	local depth = rng:NextNumber(9, 13)
	local wall = WALLS[rng:NextInteger(1, #WALLS)]
	b:box(wall, -width / 2, 0, -depth, width / 2, h, 0, { mat = "Concrete" })
	b:box(0x2c2e33, -width / 2, h, -depth, width / 2, h + 0.3, 0.1)
	-- ground floor: lit shop with a sign band, or a rolled shutter
	if rng:NextNumber() < 0.55 then
		local s = GENERIC_SIGNS[rng:NextInteger(1, #GENERIC_SIGNS)]
		b:box(0xfff4dc, -width / 2 + 0.4, 0.05, 0.01, width / 2 - 0.4, 2.8, 0.02, { glow = true, collide = false })
		b:box(s[2], -width / 2, 3.0, 0, width / 2, 4.0, 0.3, { glow = true })
		b:sign(s[1], width - 0.8, 0.85, 0, 3.5, 0.32, { lit = true, fg = if s[2] == 0xd8c8a0 then 0x3a2a1a else 0xffffff })
	else
		b:box(0x8d9196, -width / 2 + 0.3, 0, 0.01, width / 2 - 0.3, 2.8, 0.06, { mat = "Metal" })
	end
	-- upper windows: one panel per window, a few lit
	-- one window strip per floor (cheap: these blocks are only ever seen from a distance)
	for f = 1, floors - 1 do
		local y = f * 3 + 0.9
		local lit = rng:NextNumber() < 0.35
		b:box(if lit then 0xc8a878 else 0x1d2430, -width / 2 + 0.7, y, 0.01, width / 2 - 0.7, y + 1.3, 0.03, { glow = lit, collide = false, transparency = if lit then 0.35 else 0 })
	end
end

function City.build(parent: Instance)
	local root = Instance.new("Folder")
	root.Name = "City"
	root.Parent = parent

	-- ground under everything (dark, reads as unlit courtyards behind buildings)
	local ground = Instance.new("Part")
	ground.Name = "Ground"
	ground.Anchored = true
	ground.Size = Vector3.new(1800, 2, 1800)
	ground.CFrame = CFrame.new(750, -1.05, 750)
	ground.Color = Color3.fromRGB(46, 48, 52)
	ground.Material = Enum.Material.Concrete
	ground.Parent = root

	local rng = Build.rng("shida-city")
	local lampCount = 0

	for _, e in Layout.edges do
		local d = e.b - e.a
		local L = d.Magnitude
		local along = d.Unit
		local perp = Vector3.new(-along.Z, 0, along.X)
		local roadW = e.road * M
		local walkW = e.walk * M
		local mid = (e.a + e.b) / 2
		local look = CFrame.lookAt(mid, mid + along)

		-- asphalt (top at y=0), extended by half the road width so crossings overlap cleanly
		local road = Instance.new("Part")
		road.Name = "Road_" .. e.street
		road.Anchored = true
		road.Size = Vector3.new(roadW, 0.4, L + roadW)
		road.CFrame = look * CFrame.new(0, -0.2, 0)
		road.Color = Color3.fromRGB(38, 40, 44)
		road.Material = Enum.Material.Asphalt
		road.Parent = root
		if e.road >= 9 then
			local line = Instance.new("Part")
			line.Anchored = true
			line.CanCollide = false
			line.Size = Vector3.new(if e.road >= 20 then 0.6 else 0.35, 0.05, L)
			line.CFrame = look * CFrame.new(0, 0.02, 0)
			line.Color = if e.road >= 20 then Color3.fromRGB(230, 190, 40) else Color3.fromRGB(220, 220, 215)
			line.Material = Enum.Material.SmoothPlastic
			line.Parent = root
		end

		local t0 = crossTrim(e.from, e.street) * M
		local t1 = crossTrim(e.to, e.street) * M
		local walkLen = L - t0 - t1
		if walkLen > 2 then
			local walkMid = e.a + along * (t0 + walkLen / 2)
			for _, side in { -1, 1 } do
				local w = Instance.new("Part")
				w.Name = "Sidewalk"
				w.Anchored = true
				w.Size = Vector3.new(walkW, 0.5, walkLen)
				w.CFrame = CFrame.lookAt(walkMid, walkMid + along) * CFrame.new(side * (roadW / 2 + walkW / 2), 0.25 - 0.2, 0)
				w.Color = Color3.fromRGB(150, 148, 142)
				w.Material = Enum.Material.Pavement
				w.Parent = root
				-- red-painted curb edge (no parking), Taipei style
				local c = Instance.new("Part")
				c.Anchored = true
				c.CanCollide = false
				c.Size = Vector3.new(0.3, 0.52, walkLen)
				c.CFrame = CFrame.lookAt(walkMid, walkMid + along) * CFrame.new(side * (roadW / 2 + 0.15), 0.05, 0)
				c.Color = Color3.fromRGB(176, 58, 48)
				c.Parent = root
			end
		end

		-- street lamps every ~30 m, alternating sides, arm over the road
		local step = 30 * M
		local n = math.floor(walkLen / step)
		for i = 0, n do
			local side = if i % 2 == 0 then 1 else -1
			local p = e.a + along * (t0 + step * 0.5 + i * step) + perp * side * (roadW / 2 + 0.4 * M)
			if (p - e.a):Dot(along) < L - t1 then
				local f = CFrame.lookAt(p, p - perp * side) -- LookVector toward road center
				local lb = Build.new(root, f * CFrame.Angles(0, math.pi, 0), "Lamp")
				Props.streetLamp(lb, 0, 0, math.min(e.road / 2 - 0.5, 3))
				lampCount += 1
			end
		end

		-- green street-name sign at the start of each street run that begins at a crossing
		if t0 > 0 then
			local p = e.a + along * (t0 + 1.5 * M) + perp * (roadW / 2 + walkW - 0.6 * M)
			local f = CFrame.lookAt(p, p + along)
			local sb = Build.new(root, f * CFrame.Angles(0, math.pi, 0), "StreetSign")
			sb:cyl(0x6a6e72, 0.05, 3.6, 0, 1.8, 0)
			sb:sign(e.street, 1.5, 0.45, 0, 3.3, 0.04, { bg = 0x1f6a3a, fg = 0xffffff, lit = true })
			sb:sign(e.street, 1.5, 0.45, 0, 3.3, -0.04, { bg = 0x1f6a3a, fg = 0xffffff, lit = true, yaw = math.pi })
		end

		-- filler buildings on both sides
		for _, side in { -1, 1 } do
			local t = t0 + 1 * M
			while t < L - t1 - 4 * M do
				local w = rng:NextNumber(5, 9)
				local wS = w * M
				if t + wS > L - t1 then
					break
				end
				local front = e.a + along * (t + wS / 2) + perp * side * (roadW / 2 + walkW)
				local probe = front + perp * side * (6 * M)
				if Layout.isClear(probe, 0) and Layout.isClear(front, 0) then
					local frame = CFrame.lookAt(front, front - perp * side) -- LookVector = toward road
					-- Build frames use local +z toward the road: flip so +z = LookVector direction
					fillerBuilding(root, frame * CFrame.Angles(0, math.pi, 0), w - 0.2, rng)
				end
				t += wS
			end
		end
	end
	return lampCount
end

return City
