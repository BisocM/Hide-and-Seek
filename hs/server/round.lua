HS = HS or {}
HS.srv = HS.srv or {}

--- @summary Write the current game state to the shared snapshot for clients.
--- @param state table The server game state to publish
--- @param serverNow number|nil Optional server timestamp override
--- @return boolean True if the snapshot was written successfully
function HS.srv.syncShared(state, serverNow)
	local t = tonumber(serverNow) or (HS.infra and HS.infra.clock and HS.infra.clock.now and HS.infra.clock.now()) or 0
	if HS.infra and HS.infra.snapshot and HS.infra.snapshot.write then
		return HS.infra.snapshot.write(state, t)
	end
	return false
end
