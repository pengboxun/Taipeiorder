--!strict
-- Arcade bicycle / scooter controller for the vehicle you are sitting on (server/World/Vehicles.lua).
-- Input comes from the VehicleSeat, which the default controls fill on every device: W/S or arrows,
-- gamepad stick/triggers, and the mobile thumbstick. S brakes, then reverses slowly. Jump gets off.
--
-- Physics: the Root collider hovers a fixed height over whatever is below it (so curbs and kerbs are
-- just a height change), a LinearVelocity sets the whole velocity, and an AlignOrientation holds it
-- upright with a little lean into turns, so it cannot flip. A blockcast ahead keeps it from shoving
-- into walls; it slides along them instead.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CityMap = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CityMap"))

local M = CityMap.M
local player = Players.LocalPlayer

local ACCEL = 3.2 -- m/s^2 pedalling
local BRAKE = 9.0 -- m/s^2
local COAST = 1.2 -- m/s^2 rolling resistance
local REVERSE_MAX = 1.5 -- m/s
local TURN_RATE = 1.9 -- rad/s at walking pace
local HOVER = 2.0 -- studs, Root centre above the ground (must match Vehicles.HOVER)

type Ride = {
	model: Model,
	root: BasePart,
	seat: VehicleSeat,
	lv: LinearVelocity,
	ao: AlignOrientation,
	speed: number, -- m/s along heading
	yaw: number,
	lean: number,
	params: RaycastParams,
}

local ride: Ride? = nil
local conn: RBXScriptConnection? = nil

local function yawOf(cf: CFrame): number
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

local function stop()
	if conn then
		conn:Disconnect()
		conn = nil
	end
	local r = ride
	if r then
		r.lv.Enabled = false
		r.ao.Enabled = false
		r.lv.VectorVelocity = Vector3.zero
	end
	ride = nil
	player:SetAttribute("RideSpeed", nil)
end

local function step(dt: number)
	local r = ride
	if not r or not r.root.Parent then
		stop()
		return
	end
	dt = math.min(dt, 1 / 20)
	local top = (r.model:GetAttribute("TopSpeed") :: number?) or 7
	local tThrottle = r.model:GetAttribute("TestThrottle") :: number? -- test hook (playtests drive with it)
	local tSteer = r.model:GetAttribute("TestSteer") :: number?
	local throttle = tThrottle or r.seat.ThrottleFloat
	local steer = tSteer or r.seat.SteerFloat

	-- speed
	if throttle > 0.05 then
		if r.speed < 0 then
			r.speed = math.min(0, r.speed + BRAKE * dt)
		else
			r.speed = math.min(top, r.speed + ACCEL * throttle * dt * (1.15 - 0.5 * r.speed / top))
		end
	elseif throttle < -0.05 then
		if r.speed > 0.2 then
			r.speed = math.max(0, r.speed - BRAKE * -throttle * dt)
		else
			r.speed = math.max(-REVERSE_MAX, r.speed - ACCEL * 0.5 * dt)
		end
	else
		local s = math.sign(r.speed)
		r.speed = s * math.max(0, math.abs(r.speed) - COAST * dt)
	end

	-- steering: tighter at low speed, never spinning in place
	-- (a little turn even when stopped while pushing throttle, so you can wheel away from a wall)
	local moving = math.clamp(math.abs(r.speed) / 2.5, if math.abs(throttle) > 0.05 then 0.4 else 0, 1)
	local rate = TURN_RATE * moving * (1 - 0.45 * math.clamp(math.abs(r.speed) / top, 0, 1))
	r.yaw -= steer * rate * dt * (if r.speed < 0 then -1 else 1)
	local targetLean = -steer * 0.28 * math.clamp(r.speed / top, 0, 1)
	r.lean += (targetLean - r.lean) * math.min(1, dt * 6)

	local heading = CFrame.Angles(0, r.yaw, 0)
	local fwd = heading.LookVector
	local vel = fwd * r.speed * M

	-- walls: slide along them instead of pushing in
	local pos = r.root.Position
	local look = math.abs(r.speed) * M * dt * 3 + 0.6
	if math.abs(r.speed) > 0.05 then
		local dir = fwd * math.sign(r.speed)
		local size = Vector3.new(r.root.Size.X * 0.9, r.root.Size.Y * 0.8, r.root.Size.Z * 0.9)
		local hit = workspace:Blockcast(CFrame.new(pos) * heading, size, dir * look, r.params)
		if hit and hit.Normal.Y < 0.5 then
			local n = Vector3.new(hit.Normal.X, 0, hit.Normal.Z)
			if n.Magnitude > 1e-3 then
				n = n.Unit
				local into = vel:Dot(n)
				if into < 0 then
					vel -= n * into
					r.speed = vel:Dot(fwd) / M * 0.97
				end
			end
		end
	end

	-- hover over the ground (curbs, ramps): ray from above the root straight down
	local ground = workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -14, 0), r.params)
	local vy
	if ground then
		local err = (ground.Position.Y + HOVER) - pos.Y
		vy = math.clamp(err * 14, -40, 30)
	else
		vy = -30
	end

	r.lv.VectorVelocity = Vector3.new(vel.X, vy, vel.Z)
	r.ao.CFrame = heading * CFrame.Angles(0, 0, r.lean)
	player:SetAttribute("RideSpeed", r.speed)
end

local function start(seat: VehicleSeat)
	local model = seat.Parent :: Model
	local root = model:FindFirstChild("Root") :: BasePart?
	if not root then
		return
	end
	local lv = root:WaitForChild("Drive", 5) :: LinearVelocity?
	local ao = root:WaitForChild("Upright", 5) :: AlignOrientation?
	if not lv or not ao then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model, player.Character :: Model }
	params.IgnoreWater = true
	ride = {
		model = model,
		root = root,
		seat = seat,
		lv = lv,
		ao = ao,
		speed = 0,
		yaw = yawOf(root.CFrame),
		lean = 0,
		params = params,
	}
	ao.CFrame = CFrame.Angles(0, yawOf(root.CFrame), 0)
	lv.Enabled = true
	ao.Enabled = true
	conn = RunService.PreSimulation:Connect(step)
end

local function watch(char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	hum.Seated:Connect(function(active, seatPart)
		stop()
		if active and seatPart and seatPart:IsA("VehicleSeat") and seatPart.Name == "BikeSeat" then
			local owner = (seatPart.Parent :: Instance):GetAttribute("OwnerUserId")
			if owner == player.UserId then
				start(seatPart)
			end
		end
	end)
	hum.Died:Connect(stop)
end

if player.Character then
	task.spawn(watch, player.Character)
end
player.CharacterAdded:Connect(watch)
