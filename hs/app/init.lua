HS = HS or {}
HS.app = HS.app or {}

HS.app.server = HS.app.server or {}
HS.app.client = HS.app.client or {}

--- @param side string Either "server" or "client"
--- @param dt number The delta time for this frame
--- @return table|nil ctx The initialized frame context or nil
local function beginFrame(side, dt)
	local ctx = HS.ctx and HS.ctx.init and HS.ctx.init(side) or nil
	if ctx then
		ctx.log = HS.log
		ctx.telemetry = HS.telemetry
		ctx.engine = HS.engine
		ctx.persist = HS.persist
		ctx.i18n = HS.i18n
		ctx.settings = HS.settings
	end
	if HS.runtime and HS.runtime.beginFrame then
		HS.runtime.beginFrame(ctx, dt)
	end
	return ctx
end

--- @summary Initialize the server-side application layer.
--- @return nil
function HS.app.server.init()
	beginFrame("server", 0)
	if HS.app.serverRuntime and HS.app.serverRuntime.init then
		HS.app.serverRuntime.init()
	end
end

--- @summary Run one server-side tick.
--- @param dt number The delta time since the last tick
--- @return nil
function HS.app.server.tick(dt)
	beginFrame("server", dt)
	if HS.app.serverRuntime and HS.app.serverRuntime.tick then
		HS.app.serverRuntime.tick(dt)
	end
end

--- @summary Run one fixed-step server physics update.
--- @param dt number Physics substep delta time
--- @return nil
function HS.app.server.update(dt)
	if HS.app.serverRuntime and HS.app.serverRuntime.update then
		HS.app.serverRuntime.update(dt)
	end
end

--- @summary Clean up server-side application state on gamemode unload.
--- @return nil
function HS.app.server.destroy()
	if HS.app.serverRuntime and HS.app.serverRuntime.destroy then
		HS.app.serverRuntime.destroy()
	end
end

--- @summary Initialize the client-side application and presentation layers.
--- @return nil
function HS.app.client.init()
	beginFrame("client", 0)
	if HS.app.clientRuntime and HS.app.clientRuntime.init then
		HS.app.clientRuntime.init()
	end
	if HS.presentation and HS.presentation.client and HS.presentation.client.runtime and HS.presentation.client.runtime.init then
		HS.presentation.client.runtime.init()
	end
end

--- @summary Run one client-side tick for application and presentation layers.
--- @param dt number The delta time since the last tick
--- @return nil
function HS.app.client.tick(dt)
	local ctx = beginFrame("client", dt)
	if HS.app.clientRuntime and HS.app.clientRuntime.tick then
		HS.app.clientRuntime.tick(dt, ctx)
	end
	if HS.presentation and HS.presentation.client and HS.presentation.client.runtime and HS.presentation.client.runtime.tick then
		HS.presentation.client.runtime.tick(dt, ctx)
	end
end

--- @summary Run the client-side draw pass for the presentation layer.
--- @return nil
function HS.app.client.draw()
	local ctx = HS.ctx and HS.ctx.get and HS.ctx.get() or nil
	if HS.presentation and HS.presentation.client and HS.presentation.client.runtime and HS.presentation.client.runtime.draw then
		HS.presentation.client.runtime.draw(ctx)
	end
end

--- @summary Clean up client-side application and presentation overrides on gamemode unload.
--- @return nil
function HS.app.client.destroy()
	if HS.presentation and HS.presentation.client and HS.presentation.client.runtime and HS.presentation.client.runtime.destroy then
		HS.presentation.client.runtime.destroy()
	end
	if HS.app.clientRuntime and HS.app.clientRuntime.destroy then
		HS.app.clientRuntime.destroy()
	end
end
