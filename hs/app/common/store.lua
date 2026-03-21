HS = HS or {}
HS.app = HS.app or {}
HS.app.store = HS.app.store or {}

local S = HS.app.store

S._server = S._server or nil

--- @summary Initialize the server state store with the given state.
--- @param state table The initial server state
--- @return nil
function S.initServer(state)
	S._server = state
end

--- @summary Retrieve the current server state.
--- @return table|nil The current server state or nil if not initialized
function S.getServer()
	return S._server
end

--- @summary Replace the current server state.
--- @param state table The new server state
--- @return table The stored server state
function S.setServer(state)
	S._server = state
	return S._server
end
