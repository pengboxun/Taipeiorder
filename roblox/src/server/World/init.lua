--!strict
-- World: builds the Shida neighbourhood at server start and moves players between locations.
-- Same API as CONTRACT-DELIVERY.md's window.World, made per-player for a multiplayer server:
--   World.build()
--   World.goto(player, locationId, params?)   -- "apartment" | "shop:<id>" | "learning-center" | "alley:<addressId>"
--   World.setFurniture(player, ids)            -- shop.json furniture ids
--   World.setVehicle(player, id?)              -- cosmetic, parked next to you where you arrive
--   World.Interacted:Connect(function(player, id, locationId) ... end)   -- ProximityPrompt triggers
--   World.location(player) -> locationId?

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Build = require(script.Build)
local Props = require(script.Props)
local Layout = require(script.Layout)
local City = require(script.City)
local StreetBlock = require(script.StreetBlock)
local Alley = require(script.Alley)
local Apartment = require(script.Apartment)
local Classroom = require(script.Classroom)

local World = {}

local interacted = Instance.new("BindableEvent")
World.Interacted = interacted.Event

local root: Folder
local spawns: { [string]: CFrame } = {}
local alleyDoors: { [string]: { [number]: CFrame } } = {}
local rooms: { [Player]: Apartment.Room } = {}
local roomSlots: { [number]: Player } = {}
local locations: { [Player]: string } = {}
local vehicles: { [Player]: { id: string?, model: Model? } } = {}
local built = false

local INTERIOR_ORIGIN = Vector3.new(3000, 200, 3000)

local function tagPrompts(model: Instance, locationId: string, owner: Player?)
	for _, d in model:GetDescendants() do
		if d:IsA("ProximityPrompt") then
			d:SetAttribute("Location", locationId)
			if owner then
				d:SetAttribute("OwnerUserId", owner.UserId)
			end
		end
	end
end

local function setupLighting()
	Lighting.ClockTime = 20.6
	Lighting.Brightness = 2
	-- Night, but readable on a phone screen: signs and door plates must stay legible.
	Lighting.Ambient = Color3.fromRGB(92, 96, 116)
	Lighting.OutdoorAmbient = Color3.fromRGB(118, 122, 146)
	Lighting.EnvironmentDiffuseScale = 0.4
	Lighting.EnvironmentSpecularScale = 0.4
	Lighting.GlobalShadows = true
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmo.Density = 0.32
	atmo.Offset = 0.1
	atmo.Color = Color3.fromRGB(40, 48, 72)
	atmo.Decay = Color3.fromRGB(20, 22, 34)
	atmo.Glare = 0
	atmo.Haze = 1.5
	atmo.Parent = Lighting
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect") or Instance.new("BloomEffect")
	bloom.Intensity = 0.25
	bloom.Size = 14
	bloom.Threshold = 1.2
	bloom.Parent = Lighting
end

function World.build()
	if built then
		return
	end
	built = true
	local t0 = os.clock()
	-- The place's default baseplate sits exactly at y = 0 and would z-fight with the roads.
	local bp = workspace:FindFirstChild("Baseplate")
	if bp and bp:IsA("BasePart") then
		bp:Destroy()
	end
	setupLighting()

	root = Instance.new("Folder")
	root.Name = "TaipeiWorld"
	root.Parent = workspace

	City.build(root)
	task.wait()

	local block = StreetBlock.build(root, Layout.shopBlock)
	tagPrompts(block.model, "shop")
	for id, cf in block.spawns do
		if id == "learning-center" then
			spawns["learning-center-front"] = cf
		else
			spawns["shop:" .. id] = cf
		end
	end

	for i, site in Layout.alleys do
		local a = Alley.build(root, site.frame, site.address)
		local loc = "alley:" .. tostring(site.address.id)
		tagPrompts(a.model, loc)
		spawns[loc] = a.spawn
		alleyDoors[tostring(site.address.id)] = a.doors
		if i % 3 == 0 then
			task.wait()
		end
	end

	spawns["apartment-front"] = Apartment.buildFront(root, Layout.apartmentFront)
	tagPrompts(root:FindFirstChild("ApartmentBuilding") :: Instance, "apartment-front")

	local classroomSpawn = Classroom.build(root, CFrame.new(INTERIOR_ORIGIN + Vector3.new(-200, 0, 0)))
	tagPrompts(root:FindFirstChild("Classroom") :: Instance, "learning-center")
	spawns["learning-center"] = classroomSpawn

	local parts = 0
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
		end
	end
	print(("[World] built %d parts, %d alleys in %.2fs"):format(parts, #Layout.alleys, os.clock() - t0))

	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		local id = prompt:GetAttribute("InteractId")
		local loc = prompt:GetAttribute("Location")
		local owner = prompt:GetAttribute("OwnerUserId")
		if typeof(id) ~= "string" or (owner and owner ~= player.UserId) then
			return
		end
		interacted:Fire(player, id, loc)
	end)
end

-- ---------- per-player rooms ----------
local function roomFor(player: Player): Apartment.Room
	local r = rooms[player]
	if r then
		return r
	end
	local slot = 1
	while roomSlots[slot] do
		slot += 1
	end
	roomSlots[slot] = player
	local origin = CFrame.new(INTERIOR_ORIGIN + Vector3.new(slot * 40, 0, 0))
	r = Apartment.buildRoom(root, origin, tostring(player.UserId))
	r.model:SetAttribute("Slot", slot)
	tagPrompts(r.model, "apartment", player)
	rooms[player] = r
	return r
end

function World.setFurniture(player: Player, ids: { string })
	roomFor(player).setFurniture(ids)
end

-- ---------- cosmetic vehicle ----------
local VEHICLE_LOOK = { bike = 0x2a6fa8, ["used-scooter"] = 0xc23b2a, ["e-scooter"] = 0x2aa8a0 }

local function vehicleModel(id: string, at: CFrame): Model
	local b = Build.new(root, at, "Vehicle")
	if id == "bike" then
		b:cyl(0x111111, 0.33, 0.04, -0.5, 0.33, 0, "z")
		b:cyl(0x111111, 0.33, 0.04, 0.5, 0.33, 0, "z")
		b:boxC(VEHICLE_LOOK.bike, 1.0, 0.05, 0.05, 0, 0.55, 0, 0, 0, 0.3)
		b:box(0x222222, -0.3, 0.85, -0.1, -0.05, 0.9, 0.1)
		b:box(0x333333, 0.42, 0.95, -0.28, 0.48, 1.0, 0.28)
		b:box(0xe2452a, -0.75, 0.6, -0.18, -0.4, 0.95, 0.18) -- delivery box
	else
		Props.scooter(b, 0, 0, 0, VEHICLE_LOOK[id] or 0x2a2a2a)
		b:box(0xe2452a, -0.95, 0.75, -0.22, -0.5, 1.2, 0.22) -- delivery box
	end
	return b.model
end

function World.setVehicle(player: Player, id: string?)
	local v = vehicles[player] or {}
	vehicles[player] = v
	v.id = id
	if v.model then
		v.model:Destroy()
		v.model = nil
	end
end

local function parkVehicle(player: Player, arrive: CFrame)
	local v = vehicles[player]
	if not v or not v.id then
		return
	end
	if v.model then
		v.model:Destroy()
	end
	-- park 2 m to the player's right, side-on
	v.model = vehicleModel(v.id, arrive * CFrame.new(2 * Build.M, 0, 0) * CFrame.Angles(0, math.pi / 2, 0))
end

-- ---------- moving players ----------
function World.spawnFor(locationId: string, params: any?): CFrame?
	if locationId == "apartment" then
		return nil -- per player, see goto
	end
	return spawns[locationId]
end

function World.location(player: Player): string?
	return locations[player]
end

function World.doorSpot(addressId: string, number: number): CFrame?
	local d = alleyDoors[addressId]
	return d and d[number]
end

function World.goto(player: Player, locationId: string, params: any?): boolean
	local target: CFrame?
	if locationId == "apartment" then
		target = roomFor(player).spawn
	elseif string.sub(locationId, 1, 6) == "alley:" and params and params.address then
		target = spawns["alley:" .. tostring(params.address.id)]
	else
		target = spawns[locationId]
	end
	if not target then
		warn("[World] unknown location " .. locationId)
		return false
	end
	local char = player.Character
	if not char or not char.PrimaryPart then
		return false
	end
	local dest = target :: CFrame
	Remotes.Fade:FireClient(player, true)
	pcall(function()
		player:RequestStreamAroundAsync(dest.Position, 5)
	end)
	task.wait(0.3)
	if player.Character == char and char.Parent then
		char:PivotTo(dest + Vector3.new(0, 3.2, 0))
		local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then
			hrp.AssemblyLinearVelocity = Vector3.zero
		end
	end
	locations[player] = locationId
	if locationId ~= "apartment" and locationId ~= "learning-center" then
		parkVehicle(player, dest)
	end
	task.wait(0.1)
	Remotes.Fade:FireClient(player, false)
	return true
end

Players.PlayerRemoving:Connect(function(player)
	local r = rooms[player]
	if r then
		local slot = r.model:GetAttribute("Slot")
		if typeof(slot) == "number" then
			roomSlots[slot] = nil
		end
		r.model:Destroy()
		rooms[player] = nil
	end
	local v = vehicles[player]
	if v and v.model then
		v.model:Destroy()
	end
	vehicles[player] = nil
	locations[player] = nil
end)

return World
