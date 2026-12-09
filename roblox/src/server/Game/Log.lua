--!strict
-- Research-log hook. Every game event the web build logs (CONTRACT.md) is reported here with the same
-- name and fields, but NOTHING is stored or sent: logging stays off until HANDOFF Step 4 (consent screen
-- + IRB sign-off). Wire storage in Log.event when that is approved; keep it gated on profile.consented.

local Log = {}

Log.enabled = false

function Log.event(_player: Player, _name: string, _data: { [string]: any }?)
	if not Log.enabled then
		return
	end
	-- Step 4: append { t = os.time(), name = _name, data = _data } for consented players only.
end

return Log
