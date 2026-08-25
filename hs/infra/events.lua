HS = HS or {}
HS.infra = HS.infra or {}
HS.infra.events = HS.infra.events or {}

local E = HS.infra.events

E._tick = E._tick or 0

--- @return number The next incremented tick value
local function nextTick()
	E._tick = (tonumber(E._tick) or 0) + 1
	return E._tick
end

--- @param msg string The warning message
--- @param data table|nil Optional structured data
--- @return nil
local function logWarn(msg, data)
	if HS.log and HS.log.warn then
		HS.log.warn(msg, data)
	end
end

--- @summary Emit a validated event envelope to a target player or all players.
--- @param targetPlayerId number The target player ID (0 for broadcast)
--- @param eventType string The event type identifier
--- @param payload table The event payload data
--- @return boolean True if the event was sent successfully
function E.emit(targetPlayerId, eventType, payload)
	local validate = HS.contracts and HS.contracts.validate
	local validateFn = validate and validate.eventEnvelope
	local env, err
	if validateFn then
		env, err = validateFn({
			tick = nextTick(),
			type = tostring(eventType or ""),
			payload = type(payload) == "table" and payload or {},
		})
	end
	if not env then
		logWarn("Dropped invalid event envelope", { reason = err, type = eventType })
		return false
	end
	return HS.engine.clientCall(tonumber(targetPlayerId) or 0, "client.hs_event", env)
end

--- @summary Reset the event tick counter.
--- @return nil
function E.reset()
	E._tick = 0
end
