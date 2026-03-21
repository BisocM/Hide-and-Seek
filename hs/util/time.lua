HS = HS or {}
HS.util = HS.util or {}
HS.util.time = HS.util.time or {}

local T = HS.util.time

--- @summary Get the current time from the best available clock source.
--- @return number The current time in seconds or 0 if unavailable
function T.now()
	if HS.infra and HS.infra.clock and HS.infra.clock.now then
		return tonumber(HS.infra.clock.now()) or 0
	end
	if HS.engine and HS.engine.now then
		return tonumber(HS.engine.now()) or 0
	end
	if type(GetTime) == "function" then
		return tonumber(GetTime()) or 0
	end
	return 0
end

--- @summary Get the current frame time step from the best available source.
--- @return number The time step in seconds or 0 if unavailable
function T.timeStep()
	if HS.engine and HS.engine.timeStep then
		return tonumber(HS.engine.timeStep()) or 0
	end
	if type(GetTimeStep) == "function" then
		return tonumber(GetTimeStep()) or 0
	end
	return 0
end

HS.util.now = T.now
