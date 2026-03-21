HS = HS or {}
HS.net = HS.net or {}
HS.net.server = HS.net.server or {}

local N = HS.net.server

N._queue = N._queue or {}
N.maxQueue = N.maxQueue or 512

--- @return nil
local function clearQueue()
	for i = #N._queue, 1, -1 do
		N._queue[i] = nil
	end
end

--- @param msg string The warning message
--- @param data table|nil Optional structured data
--- @return nil
local function logWarn(msg, data)
	if HS.log and HS.log.warn then
		HS.log.warn(msg, data)
	end
end

--- @summary Initialize the server handler queue.
--- @return nil
function N.init()
	clearQueue()
end

--- @summary Enqueue a command envelope for later processing.
--- @param envelope table The command envelope to queue
--- @return boolean True if enqueued successfully
function N.enqueueEnvelope(envelope)
	if type(envelope) ~= "table" then
		return false
	end
	if #N._queue >= (N.maxQueue or 512) then
		table.remove(N._queue, 1)
	end
	N._queue[#N._queue + 1] = envelope
	return true
end

--- @summary Drain all queued envelopes and return them.
--- @return table Array of queued command envelopes
function N.drain()
	if #N._queue == 0 then return {} end
	local out = N._queue
	N._queue = {}
	return out
end

--- @summary Receive and process a client command envelope on the server.
--- @param playerId number The player who sent the command
--- @param envelope table The command envelope data
--- @return nil
function server.hs_command(playerId, envelope)
	if type(envelope) ~= "table" then
		logWarn("Dropped non-table command envelope", { playerId = tonumber(playerId) or 0 })
		return
	end
	local env = envelope
	env.playerId = tonumber(playerId) or 0
	N.enqueueEnvelope(env)
end
