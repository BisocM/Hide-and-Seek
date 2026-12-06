HS = HS or {}
HS.net = HS.net or {}
HS.net.client = HS.net.client or {}

local N = HS.net.client

N.handlers = N.handlers or {}

--- @summary Initialize the client handler registry.
--- @return nil
function N.init()
	N.handlers = N.handlers or {}
end

--- @summary Register a named event handler for client-side dispatch.
--- @param name string The event name to register
--- @param fn function The handler function to invoke
--- @return boolean True if registration succeeded
function N.register(name, fn)
	name = tostring(name or "")
	if name == "" or type(fn) ~= "function" then
		return false
	end
	N.handlers[name] = fn
	return true
end

--- @summary Dispatch an event by name to its registered handler.
--- @param name string The event name to dispatch
--- @param ... any Arguments forwarded to the handler
--- @return boolean True if dispatch succeeded, false otherwise
function N.dispatch(name, ...)
	local fn = N.handlers and N.handlers[tostring(name or "")]
	if type(fn) ~= "function" then return false end
	fn(...)
	return true
end

--- @param msg string The warning message
--- @param data table|nil Optional structured data
--- @return nil
local function logWarn(msg, data)
	if HS.log and HS.log.warn then
		HS.log.warn(msg, data)
	end
end

--- @param name string The client function name to call
--- @param ... any Arguments forwarded to the client function
--- @return boolean True if the call succeeded
local function callClientFn(name, ...)
	local fn = client and client[name]
	if type(fn) ~= "function" then
		return false
	end
	fn(...)
	return true
end

--- @return nil
local function registerDefaultEventHandlers()
	local types = HS.contracts and HS.contracts.eventTypes
	if not types then
		return
	end

	N.register(types.TOAST, function(payload)
		return callClientFn("hs_toast", payload.message, payload.seconds, payload.params)
	end)

	N.register(types.VICTORY, function(payload)
		return callClientFn("hs_victory", payload.winner)
	end)

	N.register(types.FEED_CAUGHT, function(payload)
		return callClientFn(
			"hs_feedCaught",
			payload.attackerId,
			payload.victimId,
			payload.method,
			payload.attackerName,
			payload.victimName,
			payload.cause
		)
	end)

	N.register(types.ABILITY_VFX, function(payload)
		return callClientFn(
			"hs_abilityVfx",
			payload.abilityId,
			payload.x, payload.y, payload.z,
			payload.dx, payload.dy, payload.dz,
			payload.x2, payload.y2, payload.z2,
			payload.sourcePlayerId
		)
	end)

	N.register(types.TIME_SYNC, function(payload)
		return callClientFn("hs_timeSync", payload.seq, payload.serverNow, payload.clientSentAt)
	end)

	N.register(types.FOOTPRINT_SCAN, function(payload)
		return callClientFn("hs_footprintScan", payload.points, payload.duration, payload.maxAge)
	end)
end

registerDefaultEventHandlers()

--- @summary Receive and dispatch a server event envelope on the client.
--- @param envelope table The server event envelope to validate and dispatch
--- @return nil
function client.hs_event(envelope)
	local validate = HS.contracts and HS.contracts.validate
	local validateFn = validate and validate.eventEnvelope
	local env, err
	if validateFn then
		env, err = validateFn(envelope)
	end
	if not env then
		logWarn("Dropped invalid server event", { reason = err })
		return
	end
	N.dispatch(env.type, env.payload)
end
