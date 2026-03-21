
HS = HS or {}
HS.telemetry = HS.telemetry or {}

local T = HS.telemetry

T.enabled = T.enabled == true

--- @summary Enable or disable telemetry collection.
--- @param v boolean Whether telemetry should be enabled
--- @return nil
function T.setEnabled(v)
	T.enabled = v == true
end

--- @summary Record a telemetry event if telemetry is enabled.
--- @param name string The event name
--- @param fields table|nil Optional key-value fields for the event
--- @return nil
function T.event(name, fields)
	if not T.enabled then return end
	local logFn = (HS.log and HS.log.debug) or print
	logFn("telemetry:" .. tostring(name), fields)
end

