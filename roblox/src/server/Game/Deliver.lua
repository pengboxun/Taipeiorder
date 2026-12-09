--!strict
-- At the customer's building: intercom floor buttons (and the old handoff choices, unused for now).
-- Port of js/game/deliver.js (rules only; the screens live on the client phone UI).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local Seg = require(Shared.Seg)
local Util = require(script.Parent.Util)
local Orders = require(script.Parent.Orders)
local CityMap = require(Shared.CityMap)

local addrData = Data.load("addresses")
local choicesData = Data.load("notes").choices :: { any }
local floorLabels = (addrData.floorLabels or {}) :: { [string]: any }

local Deliver = {}

-- Normalize a floor to { id, n, segs } ("B1" = basement). Labels come from floorLabels (一樓, 二樓 ...).
function Deliver.floorOf(f: any): any
	local function lab(id: string)
		local l = floorLabels[id]
		return if typeof(l) == "table" and #l > 0 then l else nil
	end
	local s = string.lower(tostring(if f == nil then 1 else f))
	if s == "b1" or s == "-1" or s == "0" or s == "basement" or s == "地下室" then
		return { id = "B1", n = 0, segs = lab("B1") or { Seg.S("地下室") } }
	end
	local n = tonumber(s)
	if n then
		local id = tostring(math.floor(n))
		return { id = id, n = n, segs = lab(id) or { Seg.NU(n, "樓", "floor " .. id) } }
	end
	return { id = s, n = 1, segs = { Seg.S(s) } }
end

-- Intercom panel for an order: floors top-down (+ sometimes a basement), and the right floor id.
function Deliver.intercom(order: any): (any, string, { any })
	local a = Orders.address(order.addressId)
	local right = Deliver.floorOf(a.floor)
	local top = math.max(6, right.n + 1)
	local floors = {}
	for i = top, 1, -1 do
		local f = Deliver.floorOf(i)
		table.insert(floors, { id = f.id, segs = f.segs })
	end
	if right.id == "B1" or a.basement == true or Util.chance(0.35) then
		local b = Deliver.floorOf("B1")
		table.insert(floors, { id = b.id, segs = b.segs })
	end
	return {
		number = a.no,
		street = CityMap.entSegs(a.ent, true, a.d),
		address = CityMap.addressSegs(a, true),
	}, right.id, floors
end

function Deliver.choices(): { any }
	local out = {}
	for _, c in choicesData do
		table.insert(out, { id = c.id, label = Seg.asSegs(c.label), en = c.en or "" })
	end
	return out
end

-- The choice the customer's note asks for (no note: ring the bell and hand it over).
function Deliver.correctChoice(order: any): string
	local n = Orders.note(order.noteId)
	if n and n.correctChoice then
		return n.correctChoice
	end
	for _, c in choicesData do
		if c.id == "ring_bell" then
			return "ring_bell"
		end
	end
	return choicesData[1] and choicesData[1].id or "ring_bell"
end

return Deliver
