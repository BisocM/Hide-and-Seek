#version 2


#include "app.lua"

--- @param label string A descriptive label for error reporting
--- @param fn function|nil The function to call safely
--- @param ... any Arguments forwarded to fn
--- @return nil
local function safeCall(label, fn, ...)
	if type(fn) ~= "function" then return end
	local ok, err = pcall(fn, ...)
	if ok then return end

	HS = HS or {}
	HS._hookErrors = HS._hookErrors or {}
	local t = HS._hookErrors[label]

	local now = (type(GetTime) == "function" and GetTime()) or 0
	local msg = tostring(err or "unknown error")
	local shouldLog = (not t) or (t.msg ~= msg) or ((now - (t.t or -999)) >= 1.0)
	if shouldLog then
		HS._hookErrors[label] = { msg = msg, t = now }
		if HS.log and HS.log.error then
			HS.log.error(label .. " failed", { err = msg })
		elseif type(DebugPrint) == "function" then
			DebugPrint("[HS][error] " .. tostring(label) .. " failed: " .. msg)
		else
			print("[HS][error] " .. tostring(label) .. " failed: " .. msg)
		end
	end
end

--- @summary Initialize the server-side game state.
--- @return nil
function server.init()
	-- Disable the built-in sandbox script. Without this, Teardown's own
	-- sandbox.lua re-enables every tool and sets 9999 ammo for all players
	-- every tick, completely overriding our loadout restrictions. It also
	-- enables the spawn menu (level.spawn / level.creative) which lets
	-- players spawn vehicles and objects freely.
	SetBool("level.sandbox.disabled", true, true)
	SetBool("level.spawn", false, true)
	SetBool("level.creative", false, true)

	safeCall("server.init", HS.app and HS.app.server and HS.app.server.init)
end

--- @summary Run one server-side game tick.
--- @param dt number The delta time since the last tick
--- @return nil
function server.tick(dt)
	-- Continuously enforce sandbox disabled — sandbox.lua re-evaluates
	-- canRunSandbox() every tick and could re-enable if script order
	-- causes it to read stale state.
	if GetBool("level.spawn") or GetBool("level.creative") then
		SetBool("level.spawn", false, true)
		SetBool("level.creative", false, true)
	end

	safeCall("server.tick", HS.app and HS.app.server and HS.app.server.tick, dt)
end

--- @summary Initialize the client-side game state.
--- @return nil
function client.init()
	safeCall("client.init", HS.app and HS.app.client and HS.app.client.init)
end

--- @summary Run one client-side game tick.
--- @param dt number The delta time since the last tick
--- @return nil
function client.tick(dt)
	safeCall("client.tick", HS.app and HS.app.client and HS.app.client.tick, dt)
end

--- @summary Draw the client-side HUD and UI each frame.
--- @return nil
function client.draw()
	safeCall("client.draw", HS.app and HS.app.client and HS.app.client.draw)
end
