--!strict
-- Part-building helpers in METERS, in a local frame (x along a facade, y up, z out toward the street),
-- so dimensions can be copied straight from the Three.js world files (js/world/*.js).
--
--   local b = Build.new(parent, originCFrame, "Name")
--   b:box(0xe4e4e1, x0, y0, z0, x1, y1, z1, { mat = "Concrete" })   -- like boxMM in builder.js
--   b:sign("鮮奶小屋", w, h, cx, cy, z, { bg = 0x8fae2b, fg = 0xffffff })  -- text facing +z
--   b:prompt("counter:milkshack", "櫃台 Counter", x, y, z)

local Build = {}
Build.__index = Build

Build.M = 3.5 -- studs per meter (Roblox avatars are ~5.5 studs tall, ~1.6-1.8 m)
local M = Build.M

export type Opts = {
	mat: string?, -- Enum.Material name
	glow: boolean?, -- Neon, no shadow
	collide: boolean?,
	transparency: number?,
	name: string?,
	shadow: boolean?,
}

export type Builder = typeof(setmetatable({} :: {
	model: Model,
	origin: CFrame,
}, Build))

local function hex(c: number | Color3): Color3
	if typeof(c) == "Color3" then
		return c
	end
	local n = c :: number
	return Color3.fromRGB(bit32.rshift(n, 16) % 256, bit32.rshift(n, 8) % 256, n % 256)
end
Build.hex = hex

function Build.new(parent: Instance, origin: CFrame, name: string): Builder
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return setmetatable({ model = model, origin = origin }, Build)
end

-- Child builder sharing the model folder, offset in local meters and yawed (radians).
function Build.sub(self: Builder, name: string, x: number, y: number, z: number, yaw: number?): Builder
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = self.model
	return setmetatable({
		model = m,
		origin = self.origin * CFrame.new(x * M, y * M, z * M) * CFrame.Angles(0, yaw or 0, 0),
	}, Build)
end

function Build.toWorld(self: Builder, x: number, y: number, z: number): CFrame
	return self.origin * CFrame.new(x * M, y * M, z * M)
end

local function finish(p: BasePart, color: number | Color3, o: Opts?)
	local opts: Opts = o or {}
	p.Anchored = true
	p.Color = hex(color)
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if opts.glow then
		p.Material = Enum.Material.Neon
		p.CastShadow = false
	else
		local ok, mat = pcall(function()
			return (Enum.Material :: any)[opts.mat or "SmoothPlastic"]
		end)
		p.Material = if ok then mat else Enum.Material.SmoothPlastic
	end
	if opts.shadow == false then
		p.CastShadow = false
	end
	p.Transparency = opts.transparency or 0
	-- Small props don't block the player; walls and counters do.
	local s = p.Size
	local big = math.min(s.X, s.Y, s.Z) >= 0.25 * M or math.max(s.X, s.Z) >= 1.0 * M
	p.CanCollide = if opts.collide ~= nil then opts.collide else (big and not opts.glow)
	p.CanTouch = false
	p.CanQuery = p.CanCollide
	if opts.name then
		p.Name = opts.name
	end
end

-- Axis-aligned box from min/max corners, in meters (like boxMM).
function Build.box(self: Builder, color: number | Color3, x0: number, y0: number, z0: number, x1: number, y1: number, z1: number, o: Opts?): Part
	local p = Instance.new("Part")
	p.Size = Vector3.new(math.max(math.abs(x1 - x0), 0.01) * M, math.max(math.abs(y1 - y0), 0.01) * M, math.max(math.abs(z1 - z0), 0.01) * M)
	p.CFrame = self:toWorld((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
	finish(p, color, o)
	p.Parent = self.model
	return p
end

-- Box by center + size, with optional yaw/pitch/roll (radians).
function Build.boxC(self: Builder, color: number | Color3, sx: number, sy: number, sz: number, x: number, y: number, z: number, rx: number?, ry: number?, rz: number?, o: Opts?): Part
	local p = Instance.new("Part")
	p.Size = Vector3.new(sx * M, sy * M, sz * M)
	p.CFrame = self:toWorld(x, y, z) * CFrame.Angles(rx or 0, ry or 0, rz or 0)
	finish(p, color, o)
	p.Parent = self.model
	return p
end

-- Vertical cylinder (radius, height) centered at x,y,z. axis="x"|"z" lays it on its side.
function Build.cyl(self: Builder, color: number | Color3, r: number, h: number, x: number, y: number, z: number, axis: string?, o: Opts?): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(h * M, r * 2 * M, r * 2 * M) -- cylinder axis is the part's X
	local base = self:toWorld(x, y, z)
	if axis == "x" then
		p.CFrame = base
	elseif axis == "z" then
		p.CFrame = base * CFrame.Angles(0, math.rad(90), 0)
	else
		p.CFrame = base * CFrame.Angles(0, 0, math.rad(90))
	end
	finish(p, color, o)
	p.Parent = self.model
	return p
end

function Build.ball(self: Builder, color: number | Color3, r: number, x: number, y: number, z: number, o: Opts?): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(r * 2 * M, r * 2 * M, r * 2 * M)
	p.CFrame = self:toWorld(x, y, z)
	finish(p, color, o)
	p.Parent = self.model
	return p
end

export type SignOpts = {
	bg: number?, -- background color; nil = transparent panel
	fg: number?,
	font: Enum.Font?,
	sub: string?, -- smaller second line
	lit: boolean?, -- ignores scene lighting (neon-ish signs)
	yaw: number?, -- extra rotation; default faces +z
	depth: number?,
	pad: number?, -- fraction of height left as padding
}

-- A flat sign facing local +z (toward the street), text drawn with a SurfaceGui.
function Build.sign(self: Builder, text: string, w: number, h: number, cx: number, cy: number, z: number, o: SignOpts?): Part
	local opts: SignOpts = o or {}
	local d = opts.depth or 0.04
	local p = Instance.new("Part")
	p.Size = Vector3.new(w * M, h * M, d * M)
	p.CFrame = self:toWorld(cx, cy, z) * CFrame.Angles(0, opts.yaw or 0, 0)
	finish(p, opts.bg or 0x222222, { collide = false, transparency = if opts.bg then 0 else 1 })
	p.CastShadow = false
	p.Name = "Sign_" .. text

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back -- +Z of the part = local +z
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = if opts.lit then 0 else 1
	gui.Brightness = if opts.lit then 1.6 else 1
	gui.MaxDistance = 220
	gui.Parent = p

	local pad = opts.pad or 0.12
	local mainH = if opts.sub then 0.62 else 1
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1 - pad, 0, mainH - pad, 0)
	l.Position = UDim2.new(pad / 2, 0, pad / 2, 0)
	l.TextScaled = true
	l.Font = opts.font or Enum.Font.GothamBold
	l.TextColor3 = hex(opts.fg or 0xffffff)
	l.Text = text
	l.Parent = gui
	if opts.sub then
		local s = Instance.new("TextLabel")
		s.BackgroundTransparency = 1
		s.Size = UDim2.new(1 - pad, 0, 1 - mainH - pad / 2, 0)
		s.Position = UDim2.new(pad / 2, 0, mainH - pad / 4, 0)
		s.TextScaled = true
		s.Font = Enum.Font.Gotham
		s.TextColor3 = hex(opts.fg or 0xffffff)
		s.Text = opts.sub
		s.Parent = gui
	end
	p.Parent = self.model
	return p
end

function Build.light(self: Builder, color: number, range: number, brightness: number, x: number, y: number, z: number, shadows: boolean?): PointLight
	local a = Instance.new("Attachment")
	local holder = self.model:FindFirstChild("_LightAnchor") :: BasePart?
	if not holder then
		local h = Instance.new("Part")
		h.Name = "_LightAnchor"
		h.Anchored = true
		h.CanCollide = false
		h.CanQuery = false
		h.CanTouch = false
		h.Transparency = 1
		h.Size = Vector3.new(0.2, 0.2, 0.2)
		h.CFrame = self.origin
		h.Parent = self.model
		holder = h
	end
	local hp = holder :: BasePart
	a.WorldCFrame = self:toWorld(x, y, z)
	a.Parent = hp
	local l = Instance.new("PointLight")
	l.Color = hex(color)
	l.Range = range * M
	l.Brightness = brightness
	l.Shadows = shadows == true
	l.Parent = a
	return l
end

-- Interaction point. The server's World module wires Triggered -> its Interacted signal.
function Build.prompt(self: Builder, id: string, label: string, x: number, y: number, z: number, objectText: string?, distance: number?): ProximityPrompt
	local p = Instance.new("Part")
	p.Name = "Prompt_" .. id
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.5, 0.5, 0.5)
	p.CFrame = self:toWorld(x, y, z)
	p.Parent = self.model
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = label
	pp.ObjectText = objectText or ""
	pp.KeyboardKeyCode = Enum.KeyCode.E
	pp.MaxActivationDistance = distance or 9
	pp.RequiresLineOfSight = false
	pp:SetAttribute("InteractId", id)
	pp.Parent = p
	return pp
end

-- Invisible marker for where players appear (local yaw: 0 = facing local -z, i.e. toward the facade).
function Build.spawnPoint(self: Builder, x: number, z: number, yaw: number?): CFrame
	return self:toWorld(x, 0, z) * CFrame.Angles(0, yaw or 0, 0)
end

-- Deterministic RNG from a string so the same alley always looks the same.
function Build.rng(seed: string): Random
	local h = 2166136261
	for i = 1, #seed do
		h = bit32.bxor(h, string.byte(seed, i))
		h = (h * 16777619) % 4294967296
	end
	return Random.new(h)
end

return Build
