--!strict
-- 城南華語中心 classroom, ported from js/world/loc-classroom.js: bright room x -4..4, z -4..4, ceiling 3.
-- Whiteboard on the front wall (z = -4), student desks, a test desk on the right, exit at the back-left.

local Build = require(script.Parent.Build)
local Props = require(script.Parent.Props)

local Classroom = {}

function Classroom.build(parent: Instance, origin: CFrame): CFrame
	local b = Build.new(parent, origin, "Classroom")
	local H = 3.0
	b:box(0xe6e8ea, -4, -0.05, -4, 4, 0, 4, { mat = "SmoothPlastic" })
	b:box(0xf4f4f0, -4, H, -4, 4, H + 0.05, 4)
	for _, p in { { -2.4, -2.4 }, { 0, -2.4 }, { 2.4, -2.4 }, { -2.4, 0.6 }, { 0, 0.6 }, { 2.4, 0.6 }, { 0, 3.0 } } do
		b:box(0xffffff, p[1] - 0.55, H - 0.03, p[2] - 0.55, p[1] + 0.55, H - 0.02, p[2] + 0.55, { glow = true })
	end
	local wall = 0xf2f2ee
	b:box(wall, -4.1, 0, -4.1, 4.1, H, -4.0)
	b:box(wall, 4.0, 0, -4.1, 4.1, H, 4.1)
	b:box(wall, -4.1, 0, 4.0, -3.4, H, 4.1)
	b:box(wall, -2.3, 0, 4.0, 4.1, H, 4.1)
	b:box(wall, -3.4, 2.2, 4.0, -2.3, H, 4.1)
	-- left wall with night windows and half-down blinds
	b:box(wall, -4.1, 0, -4.1, -4.0, 0.9, 4.1)
	b:box(wall, -4.1, 2.4, -4.1, -4.0, H, 4.1)
	for _, z in { -4.1, -1.3, 1.5, 4.0 } do
		b:box(wall, -4.1, 0.9, z, -4.0, 2.4, z + 0.2)
	end
	b:box(0x101624, -4.6, 0.9, -4.0, -4.5, 2.4, 4.0)
	local rng = Build.rng("classroom-sky")
	for _ = 1, 18 do
		local z = -3.8 + rng:NextNumber() * 7.6
		local y = 1.0 + rng:NextNumber() * 1.3
		b:box(0xffd890, -4.49, y, z, -4.48, y + 0.08, z + 0.12, { glow = true })
	end
	b:box(0x8fb0d0, -4.05, 0.9, -4.0, -4.04, 2.4, 4.0, { mat = "Glass", transparency = 0.85 })
	for y = 1.9, 2.36, 0.05 do
		b:box(0xe8e8e2, -3.98, y, -3.9, -3.96, y + 0.035, 3.9, { collide = false })
	end
	b:box(0x8a9aa8, -4, 0, -4, 4, 0.1, -3.98)
	-- whiteboard with today's characters
	b:box(0xb8bcc0, -2.3, 0.85, -3.99, 2.3, 2.65, -3.95)
	b:sign("今天的漢字：號 樓 巷 弄 段\n一 二 三 四 五 六 七 八 九 十", 4.4, 1.72, 0, 1.75, -3.94, { bg = 0xfbfbf8, fg = 0x1d3a6a, font = Enum.Font.Gotham })
	-- teacher desk
	b:box(0xd8c8a8, -1.2, 0, -3.3, 0.6, 0.78, -2.6, { mat = "Wood" })
	-- student desks (2 rows x 3) with blue chairs
	for _, z in { -1.4, 0.3 } do
		for _, x in { -2.4, -0.6, 1.2 } do
			b:box(0xf6f6f4, x - 0.6, 0.74, z - 0.3, x + 0.6, 0.77, z + 0.3)
			for _, dx in { -0.55, 0.55 } do
				b:box(0x7a7e84, x + dx - 0.02, 0, z - 0.02, x + dx + 0.02, 0.74, z + 0.02)
			end
			for _, cx in { -0.3, 0.3 } do
				b:box(0x2a6fa8, x + cx - 0.2, 0.44, z + 0.45, x + cx + 0.2, 0.48, z + 0.85)
				b:box(0x2a6fa8, x + cx - 0.2, 0.48, z + 0.83, x + cx + 0.2, 0.9, z + 0.87)
				b:box(0x555a60, x + cx - 0.02, 0, z + 0.63, x + cx + 0.02, 0.44, z + 0.67)
			end
		end
	end
	-- test desk on the right: partitions + monitor
	b:box(0xf0f0ee, 3.0, 0.74, -1.5, 3.95, 0.78, 0.3)
	b:box(0xc8d4e0, 3.0, 0.78, -1.55, 4.0, 1.45, -1.5)
	b:box(0xc8d4e0, 3.0, 0.78, 0.3, 4.0, 1.45, 0.35)
	b:box(0x1a1a1a, 3.6, 0.98, -1.12, 3.66, 1.5, -0.08)
	b:sign("程度考試\nLevel test", 0.98, 0.48, 3.595, 1.24, -0.6, { bg = 0x1d5788, fg = 0xffffff, lit = true, yaw = -math.pi / 2 })
	b:box(0x2a2a2a, 3.2, 0.78, -0.85, 3.4, 0.8, -0.35)
	b:box(0x2a6fa8, 2.3, 0.44, -0.8, 2.7, 0.48, -0.4)
	b:box(0x2a6fa8, 2.26, 0.48, -0.8, 2.3, 0.9, -0.4)
	b:sign("考試區 TEST", 0.9, 0.18, 3.5, 1.6, 0.36, { bg = 0x1d5788, fg = 0xffffff })
	-- posters, clock, plant
	b:sign("漢字等級\n一級 二級 三級", 1.6, 0.8, 3.98, 1.8, 2.2, { bg = 0xfff6e0, fg = 0x8a3a1a, yaw = -math.pi / 2 })
	b:sign("師大 附近地圖", 1.4, 0.93, 2.6, 1.7, 3.98, { bg = 0xe8f0e0, fg = 0x2a4a2a, yaw = math.pi })
	b:cyl(0xffffff, 0.2, 0.04, 2.9, 2.6, -3.97, "z")
	Props.plant(b, 3.5, 3.5, 1.4, 0xf0f0f0, 0x3a8a3a)
	-- exit door
	b:box(0x8a6a4a, -3.35, 0, 3.98, -2.35, 2.15, 4.0, { mat = "Wood" })
	b:sign("出口 EXIT", 0.5, 0.19, -2.85, 2.45, 3.97, { bg = 0x1a8a4a, fg = 0xffffff, lit = true, yaw = math.pi })
	b:box(0xf6f6f4, -1.0, 2.5, 3.75, 1.0, 2.85, 4.0)
	Props.person(b, -0.3, -2.95, math.pi, 0x3a5a8a, 0x2a2a30, 0x1a1410) -- teacher, facing the class

	b:light(0xffffff, 8, 1.0, -1.2, 2.7, -1.0)
	b:light(0xffffff, 8, 0.9, 1.6, 2.7, 1.8)

	b:prompt("test-desk", "考試 Test", 2.6, 1.0, -0.6, "程度考試", 6)
	b:prompt("exit", "出去 Exit", -2.85, 1.1, 3.6, "出口", 6)
	return b:spawnPoint(-2.6, 2.6, -0.45)
end

return Classroom
