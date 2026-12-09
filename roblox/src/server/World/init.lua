--!strict
-- World: builds the Shida neighbourhood at server start and moves players between locations.
-- Same API as CONTRACT-DELIVERY.md's window.World, made per-player for a multiplayer server:
--   World.build()
--   World.goto(player, locationId, params?)   -- "apartment" | "apartment-front" | "learning-center" | "learning-center-front" | "site:<addressId|restaurantId>"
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
local CityWorld = require(script.CityWorld)
local Apartment = require(script.Apartment)
local Classroom = require(script.Classroom)
local Vehicles = require(script.Vehicles)

local World = {}

local interacted = Instance.new("BindableEvent")
World.Interacted = interacted.Event

local root: Folder
local spawns: { [string]: CFrame } = {}
local sites: { [string]: { door: CFrame, front: CFrame } } = {}
local homeSpots: any = nil
local rooms: { [Player]: Apartment.Room } = {}
local roomSlots: { [number]: Player } = {}
local locations: { [Player]: string } = {}
local built = false

-- Interiors (per-player rooms, classroom) sit south of the city footprint, out of sight.
local INTERIOR_ORIGIN = Vector3.new(0, 300, 4200)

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
	-- Blue hour just after sunset: a deep blue sky, warm lamps and lit windows, readable signs.
	Lighting.ClockTime = 18.75
	Lighting.GeographicLatitude = 25 -- Taipei
	Lighting.Brightness = 1.6
	Lighting.Ambient = Color3.fromRGB(78, 84, 108)
	Lighting.OutdoorAmbient = Color3.fromRGB(112, 118, 150)
	Lighting.ColorShift_Top = Color3.fromRGB(70, 60, 90)
	Lighting.EnvironmentDiffuseScale = 0.5
	Lighting.EnvironmentSpecularScale = 0.5
	Lighting.GlobalShadows = true
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmo.Density = 0.3
	atmo.Offset = 0.15
	atmo.Color = Color3.fromRGB(96, 104, 150)
	atmo.Decay = Color3.fromRGB(60, 48, 80)
	atmo.Glare = 0.2
	atmo.Haze = 1.2
	atmo.Parent = Lighting
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect") or Instance.new("BloomEffect")
	bloom.Intensity = 0.35
	bloom.Size = 18
	bloom.Threshold = 1.5
	bloom.Parent = Lighting
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect") or Instance.new("ColorCorrectionEffect")
	cc.Contrast = 0.08
	cc.Saturation = 0.12
	cc.Brightness = 0.02
	cc.TintColor = Color3.fromRGB(255, 248, 244)
	cc.Parent = Lighting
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

	local city = CityWorld.build(root)
	sites = city.sites
	homeSpots = city.home
	tagPrompts(root, "city")
	spawns["apartment-front"] = city.home.front
	spawns["learning-center-front"] = city.learning.door
	for id, s in sites do
		spawns["site:" .. id] = s.front
	end

	local classroomSpawn = Classroom.build(root, CFrame.new(INTERIOR_ORIGIN + Vector3.new(-200, 0, 0)))
	tagPrompts(root:FindFirstChild("Classroom") :: Instance, "learning-center")
	spawns["learning-center"] = classroomSpawn

	local parts = 0
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
		end
	end
	print(("[World] built %d parts in %.2fs"):format(parts, os.clock() - t0))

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

-- ---------- vehicle ----------
World.Vehicles = Vehicles

-- Make sure the player's vehicle exists as `id`; a new one is parked in front of home.
function World.setVehicle(player: Player, id: string?)
	Vehicles.ensure(player, id or "bike", homeSpots.bike)
end

-- Coming down from the apartment: if the vehicle was left far away (or never built), it waits at the
-- door, as if you had ridden home. Not while someone is riding it.
function World.ensureVehicleNearHome(player: Player, id: string?)
	Vehicles.ensure(player, id or "bike", homeSpots.bike)
	local pos = Vehicles.position(player)
	if pos and (pos - homeSpots.bike.Position).Magnitude > 60 * Build.M and not Vehicles.isRiding(player) then
		Vehicles.park(player, homeSpots.bike)
	end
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

-- Where a player stands to ring a door / use a restaurant: "site:<addressId|restaurantId>".
function World.site(id: string): { door: CFrame, front: CFrame }?
	return sites[id]
end

-- Home: { door, front, bike } (bike = parking spot on the lane, facing along it).
function World.homeSpots(): any
	return homeSpots
end

function World.goto(player: Player, locationId: string, params: any?): boolean
	local target: CFrame?
	if locationId == "apartment" then
		target = roomFor(player).spawn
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
	Vehicles.dismount(player)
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
	locations[player] = nil
end)

return World
