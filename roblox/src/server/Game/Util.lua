--!strict
-- Random helpers shared by the game modules (server only).
local Util = {}

local rng = Random.new()

function Util.rnd(n: number): number
	if n <= 0 then
		return 0
	end
	return rng:NextInteger(0, n - 1)
end

function Util.chance(p: number): boolean
	return rng:NextNumber() < p
end

function Util.pick<T>(a: { T }): T
	return a[Util.rnd(#a) + 1]
end

function Util.shuffle<T>(a: { T }): { T }
	for i = #a, 2, -1 do
		local j = rng:NextInteger(1, i)
		a[i], a[j] = a[j], a[i]
	end
	return a
end

function Util.copyList<T>(a: { T }): { T }
	return table.clone(a)
end

function Util.contains(a: { any }, v: any): boolean
	return table.find(a, v) ~= nil
end

-- Weighted pick from { key = weight }, restricted to `allowed` keys when given (missing weight = 1).
function Util.wpick(weights: { [string]: number }?, allowed: { string }?): string?
	local w = weights or {}
	local keys: { string } = {}
	local src: { string } = allowed or {}
	if not allowed then
		for k in w do
			table.insert(src, k)
		end
		table.sort(src)
	end
	for _, k in src do
		local v = if w[k] ~= nil then tonumber(w[k]) or 0 else 1
		if v > 0 then
			table.insert(keys, k)
		end
	end
	if #keys == 0 then
		return if allowed and #allowed > 0 then Util.pick(allowed) else nil
	end
	local tot = 0
	for _, k in keys do
		tot += if w[k] ~= nil then tonumber(w[k]) or 0 else 1
	end
	local x = rng:NextNumber() * tot
	for _, k in keys do
		x -= if w[k] ~= nil then tonumber(w[k]) or 0 else 1
		if x <= 0 then
			return k
		end
	end
	return keys[#keys]
end

return Util
