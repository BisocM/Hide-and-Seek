HS = HS or {}
HS.app = HS.app or {}
HS.app.commandDedupe = HS.app.commandDedupe or {}

local D = HS.app.commandDedupe

D._seen = D._seen or {}
D._order = D._order or {}
D.maxEntries = D.maxEntries or 2048

--- @param playerId number The player ID
--- @param nonce string The command nonce
--- @return string The dedupe lookup key
local function keyFor(playerId, nonce)
	return tostring(math.floor(tonumber(playerId) or 0)) .. "|" .. tostring(nonce or "")
end

--- @summary Clear all tracked command nonces.
--- @return nil
function D.reset()
	D._seen = {}
	D._order = {}
end

--- @summary Check if a command nonce has already been processed.
--- @param playerId number The player ID
--- @param nonce string The command nonce to check
--- @return boolean True if this nonce was already seen
function D.seen(playerId, nonce)
	nonce = tostring(nonce or "")
	if nonce == "" then return false end
	return D._seen[keyFor(playerId, nonce)] == true
end

--- @summary Mark a command nonce as processed, evicting old entries if over capacity.
--- @param playerId number The player ID
--- @param nonce string The command nonce to mark
--- @return nil
function D.mark(playerId, nonce)
	nonce = tostring(nonce or "")
	if nonce == "" then return end
	local key = keyFor(playerId, nonce)
	if D._seen[key] == true then return end
	D._seen[key] = true
	D._order[#D._order + 1] = key
	while #D._order > (D.maxEntries or 2048) do
		local old = table.remove(D._order, 1)
		D._seen[old] = nil
	end
end
