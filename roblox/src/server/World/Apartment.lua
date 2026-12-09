--!strict
-- Your room: a small run-down rooftop addition (頂樓加蓋), ported from js/world/loc-apartment.js.
-- Room x -2..2, z -2.5..2.5 (window wall at z = -2.5, door wall at z = +2.5), ceiling 2.6.
-- Each player gets their own copy (furniture is per player), built off-map. Plus the building's street
-- front on 泰順街 (shared), whose door takes you up to your room.

local Build = require(script.Parent.Build)
local Props = require(script.Parent.Props)

local Apartment = {}

-- shop.json furniture ids -> slot builders. Hidden until owned (World.setFurniture).
Apartment.FURNITURE = { "plant", "rug", "desk", "bed-frame", "fridge", "tv", "ac" }

local H = 2.6

local function shell(b: Build.Builder)
	b:box(0xb9b3a4, -2, -0.05, -2.5, 2, 0, 2.5, { mat = "Slate" }) -- worn floor tiles
	-- walls, window hole in the back wall x -0.9..0.9, y 1.0..2.1; door hole in the front wall x 0.35..1.35
	local peel = 0xd6d2c2
	b:box(peel, -2.1, 0, -2.6, -0.9, H, -2.5, { mat = "Concrete" })
	b:box(peel, 0.9, 0, -2.6, 2.1, H, -2.5, { mat = "Concrete" })
	b:box(peel, -0.9, 0, -2.6, 0.9, 1.0, -2.5, { mat = "Concrete" })
	b:box(peel, -0.9, 2.1, -2.6, 0.9, H, -2.5, { mat = "Concrete" })
	b:box(peel, -2.1, 0, -2.6, -2.0, H, 2.6, { mat = "Concrete" })
	b:box(peel, 2.0, 0, -2.6, 2.1, H, 2.6, { mat = "Concrete" })
	b:box(peel, -2.1, 0, 2.5, 0.35, H, 2.6, { mat = "Concrete" })
	b:box(peel, 1.35, 0, 2.5, 2.1, H, 2.6, { mat = "Concrete" })
	b:box(peel, 0.35, 2.1, 2.5, 1.35, H, 2.6, { mat = "Concrete" })
	-- peeling patches + grime band
	b:box(0xb8b09a, -1.9, 1.6, 2.49, -1.2, 2.1, 2.5, { collide = false })
	b:box(0xa8a08a, 1.99, 0.9, -1.8, 2.0, 1.4, -0.9, { collide = false })
	b:box(0x5b5a4c, -2.0, 0, -2.5, 2.0, 0.08, -2.48)
	-- corrugated metal ceiling with purlins
	b:box(0xb8b9b4, -2.0, H, -2.5, 2.0, H + 0.05, 2.5, { mat = "Metal" })
	for _, z in { -1.2, 0.4, 1.8 } do
		b:box(0x4a4d50, -2.0, H - 0.16, z, 2.0, H - 0.03, z + 0.1)
	end
	-- window frame + iron grille (鐵窗) + night skyline beyond
	b:box(0x9aa0a3, -0.92, 0.97, -2.56, 0.92, 1.0, -2.4)
	b:box(0x9aa0a3, -0.92, 2.1, -2.56, 0.92, 2.13, -2.5)
	for x = -0.85, 0.86, 0.17 do
		b:box(0x2e3134, x - 0.012, 1.0, -2.78, x + 0.012, 2.1, -2.76, { collide = false })
	end
	b:box(0x8fb0d0, -0.9, 1.0, -2.55, 0.9, 2.1, -2.54, { mat = "Glass", transparency = 0.85 })
	local rng = Build.rng("skyline")
	for i = 0, 11 do
		local x = -9 + i * 1.6
		local h = 4 + rng:NextNumber() * 10
		b:box(0x10141e, x, -6, -14, x + 1.5, h - 6, -13)
		for k = 0, 3 do
			if rng:NextNumber() < 0.5 then
				b:box(0xffd890, x + 0.3 + rng:NextNumber() * 0.8, -5 + k * 2.5, -12.98, x + 0.6 + rng:NextNumber() * 0.8, -4.6 + k * 2.5, -12.95, { glow = true })
			end
		end
	end
	-- 台北101-ish needle in the distance (generic tall tower)
	b:box(0x2a3448, 5, -6, -30, 6.5, 14, -29)
	b:box(0xbfe0ff, 5.6, 14, -29.6, 5.9, 17, -29.4, { glow = true })
	-- half-open faded curtain, laundry line
	b:box(0x7a5a6a, -1.15, 0.95, -2.46, -0.62, 2.25, -2.4)
	b:box(0x888888, -1.3, 2.26, -2.46, 1.1, 2.28, -2.42)
	b:box(0x333333, -2.0, 2.2, -1.95, 2.0, 2.21, -1.94, { collide = false })
	b:box(0x3f6fa8, 0.8, 1.6, -1.98, 1.3, 2.2, -1.92, { collide = false })
	b:box(0xe0d8c8, 1.45, 1.7, -1.97, 1.75, 2.2, -1.93, { collide = false })
	-- broken old window AC, rust drip
	b:box(0xc9bfa6, 1.62, 1.75, 1.1, 2.0, 2.3, 1.75)
	b:box(0x7a5530, 1.6, 1.75, 1.1, 1.63, 1.79, 1.75)
	-- steel door with peephole, shoes, thermal delivery backpack (飯到了 orange-red)
	b:box(0x8a3a2c, 0.35, 0.02, 2.46, 1.35, 2.1, 2.5)
	b:box(0x7a3226, 0.45, 0.2, 2.455, 1.25, 1.0, 2.46)
	b:box(0x7a3226, 0.45, 1.15, 2.455, 1.25, 1.95, 2.46)
	b:cyl(0xc8b070, 0.025, 0.14, 0.5, 1.05, 2.42, "z")
	b:box(0xdedede, 0.5, 0, 2.05, 0.62, 0.08, 2.32)
	b:box(0xdedede, 0.66, 0, 2.05, 0.78, 0.08, 2.32)
	b:box(0xe2452a, -0.35, 0, 2.0, 0.15, 0.42, 2.42)
	b:sign("飯到了", 0.3, 0.1, -0.1, 0.27, 1.995, { bg = 0xffffff, fg = 0xe2452a, yaw = math.pi })
	-- calendar + torn poster + switch
	b:sign("12月", 0.3, 0.42, 1.99, 1.55, 0.1, { bg = 0xf4f0e6, fg = 0xb5171c, yaw = -math.pi / 2 })
	b:box(0xe8e4d8, 0.12, 1.25, 2.48, 0.2, 1.37, 2.5)
end

local function base(b: Build.Builder): Model
	local m = b:sub("Bare", 0, 0, 0)
	-- mattress on the floor, blanket, pillow
	m:box(0xd9d2bd, -1.95, 0, -2.45, -0.6, 0.18, -0.5)
	m:box(0x6f8fb0, -1.9, 0.18, -1.6, -0.65, 0.24, -0.55)
	m:box(0xeeeeea, -1.8, 0.18, -2.4, -1.2, 0.3, -2.05)
	-- cardboard box "desk" + plastic bags
	m:box(0xb08a5a, 1.45, 0, -2.2, 1.95, 0.5, -1.6)
	m:box(0xf0f0f0, 1.55, 0.5, -2.05, 1.7, 0.53, -1.85)
	m:ball(0xf2f2f0, 0.13, -1.65, 0.1, 1.2)
	m:ball(0xe8e0e0, 0.11, -1.45, 0.08, 1.4)
	return m.model
end

local function slots(b: Build.Builder): { [string]: Model }
	local out: { [string]: Model } = {}
	local function slot(id: string, fn: (f: Build.Builder) -> ())
		local f = b:sub("Furniture_" .. id, 0, 0, 0)
		fn(f)
		out[id] = f.model
	end
	slot("bed-frame", function(f)
		f:box(0xb08a60, -1.98, 0, -2.48, -0.52, 0.32, -0.42, { mat = "Wood" })
		f:box(0x9a7448, -1.98, 0.32, -2.48, -0.52, 0.85, -2.4, { mat = "Wood" })
		f:box(0xf2eee4, -1.93, 0.32, -2.4, -0.57, 0.52, -0.47)
		f:box(0x4a7ab8, -1.93, 0.52, -1.5, -0.57, 0.57, -0.47)
		f:box(0xffffff, -1.8, 0.52, -2.35, -1.25, 0.64, -2.05)
	end)
	slot("desk", function(f)
		f:box(0xc9a87a, 1.35, 0.72, -2.1, 1.98, 0.76, -0.95, { mat = "Wood" })
		for _, p in { { 1.38, -2.07 }, { 1.95, -2.07 }, { 1.38, -0.98 }, { 1.95, -0.98 } } do
			f:box(0x333333, p[1] - 0.02, 0, p[2] - 0.02, p[1] + 0.02, 0.72, p[2] + 0.02)
		end
		f:box(0x2a2c30, 1.5, 0.76, -1.75, 1.85, 0.78, -1.3)
		f:boxC(0x9ac8ff, 0.02, 0.24, 0.45, 1.86, 0.89, -1.52, 0, 0, 0.25, { glow = true })
		f:box(0xfff4d0, 1.8, 1.08, -2.0, 1.9, 1.12, -1.9, { glow = true })
	end)
	slot("tv", function(f)
		f:box(0x6a4a30, -2.0, 0, 0.3, -1.6, 0.45, 1.5, { mat = "Wood" })
		f:box(0x111111, -1.86, 0.5, 0.35, -1.8, 1.12, 1.45)
		f:box(0x5a8ac8, -1.795, 0.55, 0.42, -1.79, 1.07, 1.38, { glow = true })
	end)
	slot("plant", function(f)
		Props.plant(f, -0.42, -2.2, 0.95, 0xd8d0c0, 0x3a7a32)
	end)
	slot("rug", function(f)
		f:box(0xa8453a, -0.9, 0.0, -0.2, 0.9, 0.012, 1.4, { collide = false })
		f:box(0xe8c87a, -0.8, 0.0, -0.1, 0.8, 0.014, 1.3, { collide = false })
		f:box(0x2f5a78, -0.3, 0.0, 0.35, 0.3, 0.018, 0.85, { collide = false })
	end)
	slot("fridge", function(f)
		f:box(0xe6e8ea, -1.95, 0, 1.9, -1.4, 0.95, 2.45)
		f:box(0x8a8e92, -1.39, 0.55, 2.3, -1.36, 0.8, 2.34)
		f:box(0xf2d24a, -1.4, 0.7, 2.0, -1.39, 0.78, 2.08)
	end)
	slot("ac", function(f)
		f:box(0xf6f6f4, -2.0, 2.05, -1.7, -1.78, 2.4, -0.7)
		f:box(0x5fd06a, -1.779, 2.3, -0.8, -1.776, 2.32, -0.77, { glow = true })
	end)
	return out
end

export type Room = { model: Model, spawn: CFrame, setFurniture: (ids: { string }) -> () }

-- One room per player, at an off-map slot. Interactables: bed (sleep), door (go out).
function Apartment.buildRoom(parent: Instance, origin: CFrame, ownerName: string): Room
	local b = Build.new(parent, origin, "Apartment_" .. ownerName)
	shell(b)
	local bare = base(b)
	local furn = slots(b)
	-- standing fan + plastic stool + bare bulb
	Props.stool(b, 1.15, -0.95, 0x2f6fb8, 0.42)
	b:cyl(0xe8e8e8, 0.2, 0.05, 1.6, 0.025, 0.35)
	b:cyl(0xdddddd, 0.025, 1.0, 1.6, 0.55, 0.35)
	b:cyl(0xe8e8e8, 0.25, 0.1, 1.6, 1.1, 0.35, "x")
	b:cyl(0x111111, 0.006, 0.4, 0, H - 0.2, 0)
	b:ball(0xfff1c8, 0.06, 0, H - 0.5, 0, { glow = true })
	b:light(0xffd9a0, 7, 2.6, 0, H - 0.6, 0, true)
	b:light(0x6f86c8, 3, 0.4, 0, 1.6, -2.2)

	b:prompt("bed", "睡覺 Sleep", -1.25, 0.5, -1.4, "床", 6)
	b:prompt("door", "出門 Go out", 0.85, 1.1, 2.2, "門", 6)

	local function setFurniture(ids: { string })
		local owned = {}
		for _, id in ids do
			owned[id] = true
		end
		for id, m in furn do
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") then
					p.Transparency = if owned[id] then (p:GetAttribute("BaseTransparency") or 0) :: number else 1
					p.CanCollide = owned[id] == true and (p:GetAttribute("BaseCollide") ~= false)
				end
			end
		end
		local hide = { bare = owned["bed-frame"] or owned["desk"] }
		for _, p in bare:GetDescendants() do
			if p:IsA("BasePart") then
				p.Transparency = if hide.bare then 1 else 0
				p.CanCollide = not hide.bare and p.Size.Y > 1
			end
		end
	end
	-- remember designed transparency/collision so hiding is reversible
	for _, m in furn do
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				p:SetAttribute("BaseTransparency", p.Transparency)
				p:SetAttribute("BaseCollide", p.CanCollide)
			end
		end
	end
	setFurniture({})

	return { model = b.model, spawn = b:spawnPoint(0.45, 1.25, 0.12), setFurniture = setFurniture }
end

-- The building's street front on 泰順街 (local +z = street). Door prompt "home".
function Apartment.buildFront(parent: Instance, frame: CFrame): CFrame
	local b = Build.new(parent, frame, "ApartmentBuilding")
	local rng = Build.rng("apartment-front")
	local w = 7
	b:box(0xb0aca2, -w / 2, 0, -12, w / 2, 3.2, -0.25, { mat = "Concrete" })
	b:box(0x8f8b84, -w / 2, 3.2, -12, w / 2, 15.2, -0.4, { mat = "Concrete" })
	Props.facade(b, -w / 2, w, 3.2, 15.2, rng, 0xcfc8b4, 0.3)
	-- rooftop addition (頂樓加蓋) with a corrugated roof
	b:box(0xd6d2c2, -2.0, 15.2, -9, 2.0, 17.8, -5, { mat = "Concrete" })
	b:box(0x8d9196, -2.3, 17.8, -9.3, 2.3, 17.95, -4.7, { mat = "Metal" })
	b:box(0xffd9a0, -0.9, 16.2, -5.01, 0.9, 17.3, -4.98, { glow = true })
	-- ground floor: a closed scooter repair shop + the stair door
	b:box(0x8d9196, -3.2, 0, -0.3, -0.4, 2.8, -0.24, { mat = "Metal" })
	b:sign("機車行", 2.6, 0.6, -1.8, 3.0, 0.02, { bg = 0x333a44, fg = 0xf2c84a })
	b:box(0x3a3a38, 0.6, 0, -0.27, 2.2, 2.45, -0.2)
	b:box(0x2f4a3a, 0.7, 0.05, -0.24, 2.1, 2.35, -0.2)
	b:box(0xfff0c8, 1.28, 2.55, -0.25, 1.52, 2.65, -0.13, { glow = true })
	b:box(0xf2f2f2, 2.35, 1.8, -0.26, 2.95, 2.25, -0.24)
	b:sign("9號", 0.56, 0.38, 2.65, 2.02, -0.22, { bg = 0x1d4f9a, fg = 0xffffff, sub = "泰順街38巷" })
	b:prompt("home", "回家 Home", 1.4, 1.2, 0.6, "泰順街38巷9號4樓", 8)
	b:light(0xffe0b0, 6, 1, 1.4, 2.4, 0.5)
	return b:spawnPoint(1.4, 2.2, 0)
end

return Apartment
