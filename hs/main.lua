#version 2


#include "app.lua"

local _prevSandboxDisabled = false
local _prevSpawn = false
local _prevCreative = false
local _sandboxSaved = false

--- @summary Initialize the server-side game state.
--- @return nil
function server.init()
	-- Capture prior sandbox/spawn flags so server.destroy() restores them cleanly
	-- when the host switches back to Sandbox / Free Roam without reloading the map.
	_prevSandboxDisabled = GetBool("level.sandbox.disabled")
	_prevSpawn = GetBool("level.spawn")
	_prevCreative = GetBool("level.creative")
	_sandboxSaved = true

	-- Disable the built-in sandbox script while Hide & Seek is active so
	-- sandbox.lua does not override loadouts or expose the spawn menu mid-match.
	SetBool("level.sandbox.disabled", true, true)
	SetBool("level.spawn", false, true)
	SetBool("level.creative", false, true)

	if HS and HS.app and HS.app.server and HS.app.server.init then
		HS.app.server.init()
	end
end

--- @summary Run one server-side game tick.
--- @param dt number The delta time since the last tick
--- @return nil
function server.tick(dt)
	-- Continuously enforce sandbox disabled while Hide & Seek is running.
	if GetBool("level.spawn") or GetBool("level.creative") then
		SetBool("level.spawn", false, true)
		SetBool("level.creative", false, true)
	end

	if HS and HS.app and HS.app.server and HS.app.server.tick then
		HS.app.server.tick(dt)
	end
end

--- @summary Run one fixed-step server physics update.
--- @param dt number The physics substep delta time
--- @return nil
function server.update(dt)
	if HS and HS.app and HS.app.server and HS.app.server.update then
		HS.app.server.update(dt)
	end
end

--- @summary Clean up server-side state and restore sandbox/spawn flags on gamemode unload.
--- @return nil
function server.destroy()
	if HS and HS.app and HS.app.server and HS.app.server.destroy then
		HS.app.server.destroy()
	end

	if _sandboxSaved then
		SetBool("level.sandbox.disabled", _prevSandboxDisabled, true)
		SetBool("level.spawn", _prevSpawn, true)
		SetBool("level.creative", _prevCreative, true)
		_sandboxSaved = false
	else
		SetBool("level.sandbox.disabled", false, true)
	end
end

--- @summary Initialize the client-side game state.
--- @return nil
function client.init()
	if HS and HS.app and HS.app.client and HS.app.client.init then
		HS.app.client.init()
	end
end

--- @summary Run one client-side game tick.
--- @param dt number The delta time since the last tick
--- @return nil
function client.tick(dt)
	if HS and HS.app and HS.app.client and HS.app.client.tick then
		HS.app.client.tick(dt)
	end
end

--- @summary Draw the client-side HUD and UI each frame.
--- @return nil
function client.draw()
	if HS and HS.app and HS.app.client and HS.app.client.draw then
		HS.app.client.draw()
	end
end

--- @summary Clean up client-side overrides on gamemode unload.
--- @return nil
function client.destroy()
	if HS and HS.app and HS.app.client and HS.app.client.destroy then
		HS.app.client.destroy()
	end
end
