
HS = HS or {}
HS.lifecycle = HS.lifecycle or {}

--- @param sys table|any The system object
--- @param idx number The system index as fallback name
--- @return string The resolved system name
local function systemName(sys, idx)
	if type(sys) == "table" and sys.name then
		return tostring(sys.name)
	end
	return tostring(idx)
end

--- @summary Invoke a named method on each system in order, catching errors.
--- @param ctx HSContext The current context
--- @param systems table Array of system objects
--- @param method string The method name to call on each system
--- @param ... any Additional arguments passed to each method
--- @return nil
function HS.lifecycle.run(ctx, systems, method, ...)
	if not systems then return end
	for i = 1, #systems do
		local sys = systems[i]
		local fn = sys and sys[method]
		if type(fn) == "function" then
			local ok, err = pcall(fn, sys, ctx, ...)
			if not ok then
				local log = (ctx and ctx.log) or HS.log
				if log and log.error then
					log.error("System error: " .. systemName(sys, i) .. "." .. tostring(method), { err = err })
				end
			end
		end
	end
end

