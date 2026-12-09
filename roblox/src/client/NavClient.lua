--!strict
-- Turn-by-turn navigation on the client: routes from where you are (on foot or riding) to the current
-- order's target (the restaurant branch, then the customer), tracks progress along the route, counts
-- the distance down and re-routes when you leave it. Read by the nav banner and the phone map.
--
--   NavClient.state  -> { active, targetKind, target, route, steps, stepIndex, toTurn, left, off, x, y, heading }
--   NavClient.onChanged(fn) -> disconnect   (fires when the shown step or its rounded distance changes)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CityMap = require(Shared.CityMap)
local Navigation = require(Shared.Navigation)
local ClientState = require(script.Parent.ClientState)

local player = Players.LocalPlayer

local OFF_ROUTE_M = 22 -- metres from the route before re-routing
local OFF_ROUTE_S = 1.2 -- ...for this long
local ARRIVE_M = 18 -- "arrived" radius around the target's street point

local NavClient = {}

export type State = {
	active: boolean,
	targetKind: string?, -- "restaurant" | "customer"
	target: any?, -- city record (edge, d, x, y ...)
	route: Navigation.Route?,
	steps: { Navigation.Step }?,
	stepIndex: number,
	toTurn: number, -- metres until the current step ends (live)
	left: number, -- metres to the target
	off: number,
	x: number,
	y: number,
	heading: number, -- radians, 0 = north, clockwise (for the map arrow)
	arrived: boolean,
	indoors: boolean,
}

NavClient.state = {
	active = false,
	stepIndex = 1,
	toTurn = 0,
	left = 0,
	off = 0,
	x = 0,
	y = 0,
	heading = 0,
	arrived = false,
	indoors = false,
} :: State

local listeners: { [number]: () -> () } = {}
local nextId = 0
function NavClient.onChanged(fn: () -> ()): () -> ()
	nextId += 1
	local id = nextId
	listeners[id] = fn
	return function()
		listeners[id] = nil
	end
end
local function fire()
	for _, fn in listeners do
		task.spawn(fn)
	end
end

-- Where the order sends you now.
local function currentTarget(): (string?, any?)
	local o = ClientState.profile.order
	if not o then
		return nil, nil
	end
	if o.phase == "toRestaurant" or o.phase == "ordering" then
		return "restaurant", CityMap.restaurants[o.branchId]
	end
	if o.phase == "toCustomer" or o.phase == "atDoor" then
		local a = CityMap.addresses[o.addressId]
		return "customer", a
	end
	return nil, nil
end

local function position(): (Vector3?, Vector3?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	local part: BasePart? = nil
	if seat and seat.Parent and seat.Parent:FindFirstChild("Root") then
		part = seat.Parent:FindFirstChild("Root") :: BasePart
	else
		part = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	end
	if not part then
		return nil, nil
	end
	return part.Position, part.CFrame.LookVector
end

local lastKey = ""
local offSince: number? = nil
local targetId: string? = nil

local function reroute(x: number, y: number)
	local st = NavClient.state
	local from = Navigation.snap(x, y)
	st.route = Navigation.route(from, st.target)
	st.steps = Navigation.steps(st.route :: Navigation.Route)
	st.stepIndex = 1
	offSince = nil
end

local function tick()
	local st = NavClient.state
	local kind, target = currentTarget()
	local pos, look = position()
	if pos then
		local x, y = CityMap.fromWorld(pos)
		st.x, st.y = x, y
		if look then
			st.heading = math.atan2(look.X, -look.Z)
		end
		-- interiors are built far south of the city footprint
		st.indoors = y > (CityMap.data.height :: number) + 200 or pos.Y > 150
		if st.indoors then
			-- inside the apartment (or the classroom): directions start from home's doorstep
			st.x, st.y = CityMap.home.x, CityMap.home.y
		end
	end
	if not kind or not target then
		if st.active then
			st.active = false
			st.route, st.steps, st.target, st.targetKind = nil, nil, nil, nil
			targetId = nil
			lastKey = ""
			fire()
		end
		return
	end
	local id = (kind :: string) .. ":" .. tostring(target.id)
	if id ~= targetId then
		targetId = id
		st.active = true
		st.target = target
		st.targetKind = kind
		st.arrived = false
		reroute(st.x, st.y)
	end
	if not st.route then
		return
	end
	local route = st.route :: Navigation.Route
	local done, off = Navigation.progress(route, st.x, st.y)
	st.off = off
	if off > OFF_ROUTE_M then
		offSince = offSince or os.clock()
		if os.clock() - (offSince :: number) > OFF_ROUTE_S then
			reroute(st.x, st.y)
			route = st.route :: Navigation.Route
			done, off = Navigation.progress(route, st.x, st.y)
			st.off = off
		end
	else
		offSince = nil
	end
	st.left = math.max(0, route.total - done)
	local dx, dy = st.x - target.x, st.y - target.y
	st.arrived = st.left < ARRIVE_M or (dx * dx + dy * dy) < ARRIVE_M * ARRIVE_M
	local i, toTurn = Navigation.currentStep(st.steps :: { Navigation.Step }, done)
	st.stepIndex = if st.arrived then #(st.steps :: { any }) else i
	st.toTurn = toTurn
	local shown = math.max(5, math.floor(toTurn / 5 + 0.5) * 5)
	local key = id .. "|" .. st.stepIndex .. "|" .. shown .. "|" .. tostring(st.arrived) .. "|" .. tostring(st.indoors)
	if key ~= lastKey then
		lastKey = key
		fire()
	end
end

-- The distance to show on the current step (rounded to 5 m, like a real app).
function NavClient.shownDistance(): number
	return math.max(5, math.floor(NavClient.state.toTurn / 5 + 0.5) * 5)
end

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.2 then
		return
	end
	acc = 0
	local ok, err = pcall(tick)
	if not ok then
		warn("[NavClient] " .. tostring(err))
	end
end)
return NavClient
