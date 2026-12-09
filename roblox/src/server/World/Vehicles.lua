--!strict
-- Ridable vehicles: one per player (bicycle, or a scooter once bought). Parked = anchored; ridden =
-- unanchored and owned by the rider's client, which runs the arcade controller (client/Bike.client.lua).
--
--   Vehicles.ensure(player, kind, parkAt)   -- build (or rebuild as `kind`) and park if not built yet
--   Vehicles.park(player, cf)               -- move the parked vehicle (not while ridden)
--   Vehicles.get(player) -> Model?
--   Vehicles.position(player) -> Vector3?
--
-- Model layout: Root (invisible collider, PrimaryPart), BikeSeat (VehicleSeat), visual parts welded to
-- Root. Attributes on the model: OwnerUserId, Kind, TopSpeed (m/s). The client controller reads these.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Data = require(ReplicatedStorage.Shared.Data)
local Build = require(script.Parent.Build)
local Props = require(script.Parent.Props)

local M = Build.M
local shop = Data.load("shop")

local Vehicles = {}

local folder: Folder? = nil
local models: { [Player]: Model } = {}

local ROOT_SIZE = Vector3.new(1.6, 2.0, 6.0) -- studs: collider rides 1 stud above the ground (clears curbs)
Vehicles.HOVER = ROOT_SIZE.Y / 2 + 1.0

local function speedMult(kind: string): number
	for _, v in shop.vehicles do
		if v.id == kind then
			return tonumber(v.speed) or 1
		end
	end
	return 1
end

-- shop.json speeds are 1 / 2 / 2.5; compress so scooters land at 10-14 m/s (docs/DESIGN-CITY.md).
function Vehicles.topSpeed(kind: string): number
	return Config.BikeTopSpeed * (1 + (speedMult(kind) - 1) * Config.VehicleSpeedScale)
end

local function root(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "Vehicles"
	f.Parent = workspace
	folder = f
	return f
end

local function visuals(b: Build.Builder, kind: string)
	-- local frame: x along the vehicle (front = +x), y up from the ground, z sideways
	if kind == "bike" then
		b:cyl(0x111111, 0.34, 0.05, -0.52, 0.34, 0, "z")
		b:cyl(0x111111, 0.34, 0.05, 0.52, 0.34, 0, "z")
		b:cyl(0xb8bcc2, 0.06, 0.07, -0.52, 0.34, 0, "z")
		b:cyl(0xb8bcc2, 0.06, 0.07, 0.52, 0.34, 0, "z")
		b:boxC(0x2a6fa8, 0.75, 0.05, 0.05, 0, 0.58, 0, 0, 0, math.rad(8)) -- top tube
		b:boxC(0x2a6fa8, 0.62, 0.05, 0.05, -0.1, 0.45, 0, 0, 0, math.rad(-38)) -- down tube
		b:boxC(0x2a6fa8, 0.05, 0.5, 0.05, -0.28, 0.58, 0, 0, 0, math.rad(-12)) -- seat tube
		b:boxC(0x2a6fa8, 0.05, 0.45, 0.05, 0.47, 0.55, 0, 0, 0, math.rad(18)) -- fork
		b:box(0x222222, -0.42, 0.82, -0.09, -0.18, 0.88, 0.09) -- saddle
		b:box(0x333333, 0.4, 0.86, -0.3, 0.46, 0.9, 0.3) -- handlebar
		b:box(0xd9d9d9, 0.55, 0.62, -0.17, 0.82, 0.74, 0.17, { mat = "Metal" }) -- front basket
		b:box(0xe2452a, -0.95, 0.62, -0.22, -0.5, 1.02, 0.22) -- delivery box
		b:box(0xffffff, -0.96, 0.75, -0.12, -0.95, 0.9, 0.12, { glow = true })
	else
		local colors = { ["used-scooter"] = 0xc23b2a, ["e-scooter"] = 0x2aa8a0 }
		Props.scooter(b, 0, 0, 0, colors[kind] or 0x2a2a2a)
		b:box(0xe2452a, -1.05, 0.78, -0.24, -0.55, 1.25, 0.24) -- delivery box
	end
end

local function build(player: Player, kind: string, at: CFrame): Model
	local model = Instance.new("Model")
	model.Name = "Vehicle_" .. player.Name
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("Kind", kind)
	model:SetAttribute("TopSpeed", Vehicles.topSpeed(kind))

	-- `at` = ground point, facing the vehicle's forward (-Z of the CFrame, as lookAt gives).
	local rootPart = Instance.new("Part")
	rootPart.Name = "Root"
	rootPart.Size = ROOT_SIZE
	rootPart.Transparency = 1
	rootPart.CanCollide = true
	rootPart.CanTouch = false
	rootPart.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 1, 1)
	rootPart.CFrame = at * CFrame.new(0, Vehicles.HOVER, 0)
	rootPart.Anchored = true
	rootPart.Parent = model
	model.PrimaryPart = rootPart

	-- visuals: built in a frame whose +x is the vehicle's forward
	local vframe = at * CFrame.Angles(0, math.pi / 2, 0)
	local b = Build.new(model, vframe, "Body")
	visuals(b, kind)
	for _, d in b.model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = rootPart
			w.Part1 = d
			w.Parent = d
		end
	end

	local seat = Instance.new("VehicleSeat")
	seat.Name = "BikeSeat"
	seat.Size = Vector3.new(1.2, 0.3, 1.2)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.CanTouch = false -- sit only through the prompt
	seat.Massless = true
	seat.HeadsUpDisplay = false
	seat.MaxSpeed = 0
	seat.Torque = 0
	seat.Disabled = false
	seat.CFrame = at * CFrame.new(0, (if kind == "bike" then 0.82 else 0.72) * M, 0.25 * M)
	seat.Anchored = false
	seat.Parent = model
	local sw = Instance.new("WeldConstraint")
	sw.Part0 = rootPart
	sw.Part1 = seat
	sw.Parent = seat

	-- controller constraints (driven by the rider's client)
	local att = Instance.new("Attachment")
	att.Name = "Drive"
	att.Parent = rootPart
	local lv = Instance.new("LinearVelocity")
	lv.Name = "Drive"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.VectorVelocity = Vector3.zero
	lv.MaxForce = 4e5
	lv.Enabled = false
	lv.Parent = rootPart
	local ao = Instance.new("AlignOrientation")
	ao.Name = "Upright"
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.MaxTorque = 1e7
	ao.Responsiveness = 40
	ao.CFrame = at.Rotation
	ao.Enabled = false
	ao.Parent = rootPart

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "騎車 Ride"
	prompt.ObjectText = if kind == "bike" then "腳踏車" else "機車"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OwnerUserId", player.UserId)
	prompt.Parent = rootPart
	prompt.Triggered:Connect(function(who)
		if who ~= player or seat.Occupant then
			return
		end
		local char = who.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 and not hum.Sit then
			seat:Sit(hum)
		end
	end)

	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local occ = seat.Occupant
		if occ then
			local char = occ.Parent
			if Players:GetPlayerFromCharacter(char) ~= player then
				occ.Sit = false
				return
			end
			prompt.Enabled = false
			rootPart.Anchored = false
			-- assembly is root + welded parts + seated character
			pcall(function()
				rootPart:SetNetworkOwner(player)
			end)
		else
			prompt.Enabled = true
			-- park upright where it stopped
			task.delay(0.15, function()
				if seat.Occupant or not rootPart.Parent then
					return
				end
				local look = rootPart.CFrame.LookVector
				local flat = Vector3.new(look.X, 0, look.Z)
				if flat.Magnitude < 1e-3 then
					flat = Vector3.new(0, 0, -1)
				end
				local p = rootPart.Position
				rootPart.Anchored = true
				rootPart.AssemblyLinearVelocity = Vector3.zero
				rootPart.CFrame = CFrame.lookAt(p, p + flat.Unit)
				lv.Enabled = false
				ao.Enabled = false
			end)
		end
	end)

	model.Parent = root()
	return model
end

function Vehicles.get(player: Player): Model?
	local m = models[player]
	if m and m.Parent then
		return m
	end
	return nil
end

function Vehicles.position(player: Player): Vector3?
	local m = Vehicles.get(player)
	return m and m.PrimaryPart and m.PrimaryPart.Position
end

-- Ground CFrame under the vehicle (for rebuilding in place).
local function groundCf(m: Model): CFrame
	local r = m.PrimaryPart :: BasePart
	local look = r.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	end
	local p = r.Position - Vector3.new(0, Vehicles.HOVER, 0)
	return CFrame.lookAt(p, p + flat.Unit)
end

function Vehicles.ensure(player: Player, kind: string, parkAt: CFrame)
	local m = Vehicles.get(player)
	if m and m:GetAttribute("Kind") == kind then
		return
	end
	local at = parkAt
	if m then
		local seat = m:FindFirstChild("BikeSeat") :: VehicleSeat?
		if seat and seat.Occupant then
			seat.Occupant.Sit = false
		end
		at = groundCf(m)
		m:Destroy()
	end
	models[player] = build(player, kind, at)
end

function Vehicles.park(player: Player, cf: CFrame)
	local m = Vehicles.get(player)
	if not m then
		return
	end
	local seat = m:FindFirstChild("BikeSeat") :: VehicleSeat?
	if seat and seat.Occupant then
		return
	end
	local r = m.PrimaryPart :: BasePart
	r.Anchored = true
	m:PivotTo(cf * CFrame.new(0, Vehicles.HOVER, 0))
end

function Vehicles.isRiding(player: Player): boolean
	local m = Vehicles.get(player)
	local seat = m and m:FindFirstChild("BikeSeat") :: VehicleSeat?
	return seat ~= nil and seat.Occupant ~= nil and seat.Occupant.Parent == player.Character
end

function Vehicles.dismount(player: Player)
	local m = Vehicles.get(player)
	local seat = m and m:FindFirstChild("BikeSeat") :: VehicleSeat?
	if seat and seat.Occupant then
		seat.Occupant.Sit = false
	end
end

Players.PlayerRemoving:Connect(function(player)
	local m = models[player]
	if m then
		m:Destroy()
	end
	models[player] = nil
end)

return Vehicles
