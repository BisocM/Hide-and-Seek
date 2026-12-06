HS = HS or {}
HS.infra = HS.infra or {}
HS.infra.clock = HS.infra.clock or {}

local C = HS.infra.clock

--- @summary Get the current game time in seconds.
--- @return number The current time from the engine or 0
function C.now()
	if HS.engine and HS.engine.now then
		return HS.engine.now()
	end
	if type(GetTime) == "function" then
		return tonumber(GetTime()) or 0
	end
	return 0
end
