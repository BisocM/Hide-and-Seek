
HS = HS or {}
HS.ctx = HS.ctx or {}

local _ctx = nil

---@class HSContext
---@field side string
---@field frame number
---@field now number
---@field dt number
---@field cache table
---@field services table

--- @return HSContext The current context, initialized if needed
local function ensureCtx()
	_ctx = _ctx or { side = "unknown", frame = 0, now = 0, dt = 0, cache = {}, services = {} }
	_ctx.cache = _ctx.cache or {}
	_ctx.services = _ctx.services or {}
	return _ctx
end

--- @summary Retrieve the current global context.
--- @return HSContext|nil The current context or nil if not initialized
function HS.ctx.get()
	return _ctx
end

--- @summary Initialize the global context with the given side.
--- @param side string|nil The side identifier (e.g. "client" or "server")
--- @return HSContext The initialized context
function HS.ctx.init(side)
	local ctx = ensureCtx()
	if side ~= nil then
		ctx.side = tostring(side)
	end
	return ctx
end

--- @summary Register a named service in the context.
--- @param name string The service name
--- @param service any The service instance to register
--- @return any The registered service
function HS.ctx.set(name, service)
	local ctx = ensureCtx()
	ctx.services[name] = service
	ctx[name] = service
	return service
end
