HS = HS or {}
HS.persist = HS.persist or {}

local P = HS.persist

--- @return table The engine API table or an empty fallback
local function engine()
	return HS.engine or {}
end

--- @summary Check whether a key exists in persistent storage.
--- @param key string The storage key to check
--- @return boolean|nil True if exists, false if not, nil if unavailable
function P.has(key)
	local e = engine()
	if not e.hasKey then
		return nil
	end
	return e.hasKey(key)
end

--- @summary Read a float value from persistent storage.
--- @param key string The storage key
--- @param default number The fallback value
--- @return number The stored or default float value
function P.getFloat(key, default)
	local e = engine()
	local has = P.has(key)
	if has == false then return tonumber(default) or 0 end
	if e.getFloat then
		return tonumber(e.getFloat(key, default)) or (tonumber(default) or 0)
	end
	return tonumber(default) or 0
end

--- @summary Read an integer value from persistent storage.
--- @param key string The storage key
--- @param default number The fallback value
--- @return number The stored or default integer value
function P.getInt(key, default)
	local e = engine()
	local has = P.has(key)
	if has == false then return math.floor(tonumber(default) or 0) end
	if e.getInt then
		return math.floor(tonumber(e.getInt(key, default)) or (tonumber(default) or 0))
	end
	return math.floor(tonumber(default) or 0)
end

--- @summary Read a string value from persistent storage.
--- @param key string The storage key
--- @param default string The fallback value
--- @return string The stored or default string value
function P.getString(key, default)
	local e = engine()
	local has = P.has(key)
	if has == false then return tostring(default or "") end
	if e.getString then
		local s = tostring(e.getString(key, default) or "")
		if s == "" and default ~= nil and default ~= "" then
			return tostring(default)
		end
		return s
	end
	return tostring(default or "")
end

--- @summary Read a boolean value from persistent storage.
--- @param key string The storage key
--- @param default boolean The fallback value
--- @return boolean The stored or default boolean value
function P.getBool(key, default)
	local e = engine()
	local has = P.has(key)
	if has == false then return default == true end
	if e.getBool then
		return e.getBool(key, default == true) == true
	end
	return P.getInt(key, default == true and 1 or 0) == 1
end

--- @summary Write a float value to persistent storage.
--- @param key string The storage key
--- @param value number The value to store
--- @return boolean True if successfully written
function P.setFloat(key, value)
	local e = engine()
	if not e.setFloat then return false end
	return e.setFloat(key, tonumber(value) or 0) == true
end

--- @summary Write an integer value to persistent storage.
--- @param key string The storage key
--- @param value number The value to store
--- @return boolean True if successfully written
function P.setInt(key, value)
	local e = engine()
	if not e.setInt then return false end
	return e.setInt(key, math.floor(tonumber(value) or 0)) == true
end

--- @summary Write a string value to persistent storage.
--- @param key string The storage key
--- @param value string The value to store
--- @return boolean True if successfully written
function P.setString(key, value)
	local e = engine()
	if not e.setString then return false end
	return e.setString(key, tostring(value or "")) == true
end

--- @summary Write a boolean value to persistent storage.
--- @param key string The storage key
--- @param value boolean The value to store
--- @return boolean True if successfully written
function P.setBool(key, value)
	local e = engine()
	if e.setBool then
		return e.setBool(key, value == true) == true
	end
	return P.setInt(key, value == true and 1 or 0)
end

--- @summary Read a float from storage, writing the default if the key is missing.
--- @param key string The storage key
--- @param default number The default value to write if missing
--- @return number The existing or newly written float value
function P.ensureFloat(key, default)
	local has = P.has(key)
	if has == true then return P.getFloat(key, default) end
	if has == false then
		P.setFloat(key, default)
		return P.getFloat(key, default)
	end
	return P.getFloat(key, default)
end

--- @summary Read an integer from storage, writing the default if the key is missing.
--- @param key string The storage key
--- @param default number The default value to write if missing
--- @return number The existing or newly written integer value
function P.ensureInt(key, default)
	local has = P.has(key)
	if has == true then return P.getInt(key, default) end
	if has == false then
		P.setInt(key, default)
		return P.getInt(key, default)
	end
	return P.getInt(key, default)
end

--- @summary Read a string from storage, writing the default if the key is missing.
--- @param key string The storage key
--- @param default string The default value to write if missing
--- @return string The existing or newly written string value
function P.ensureString(key, default)
	local has = P.has(key)
	if has == true then return P.getString(key, default) end
	if has == false then
		P.setString(key, default)
		return P.getString(key, default)
	end
	return P.getString(key, default)
end

--- @summary Read a boolean from storage, writing the default if the key is missing.
--- @param key string The storage key
--- @param default boolean The default value to write if missing
--- @return boolean The existing or newly written boolean value
function P.ensureBool(key, default)
	local has = P.has(key)
	if has == true then return P.getBool(key, default) end
	if has == false then
		P.setBool(key, default)
		return P.getBool(key, default)
	end
	return P.getBool(key, default)
end

--- @summary Create a namespaced persistence helper that prefixes all keys.
--- @param prefix string The key prefix for this namespace
--- @return table A namespace table with prefixed get/set/ensure methods
function P.ns(prefix)
	local ns = { prefix = tostring(prefix or "") }

	--- @param k string The relative key
	--- @return string The fully qualified key
	function ns.key(k) return ns.prefix .. tostring(k) end
	--- @param k string The relative key
	--- @return boolean|nil Whether the key exists
	function ns.has(k) return P.has(ns.key(k)) end

	--- @param k string The relative key
	--- @param default number The fallback value
	--- @return number The stored or default float
	function ns.getFloat(k, default) return P.getFloat(ns.key(k), default) end
	--- @param k string The relative key
	--- @param default number The fallback value
	--- @return number The stored or default integer
	function ns.getInt(k, default) return P.getInt(ns.key(k), default) end
	--- @param k string The relative key
	--- @param default string The fallback value
	--- @return string The stored or default string
	function ns.getString(k, default) return P.getString(ns.key(k), default) end
	--- @param k string The relative key
	--- @param default boolean The fallback value
	--- @return boolean The stored or default boolean
	function ns.getBool(k, default) return P.getBool(ns.key(k), default) end

	--- @param k string The relative key
	--- @param v number The value to store
	--- @return boolean True if written
	function ns.setFloat(k, v) return P.setFloat(ns.key(k), v) end
	--- @param k string The relative key
	--- @param v number The value to store
	--- @return boolean True if written
	function ns.setInt(k, v) return P.setInt(ns.key(k), v) end
	--- @param k string The relative key
	--- @param v string The value to store
	--- @return boolean True if written
	function ns.setString(k, v) return P.setString(ns.key(k), v) end
	--- @param k string The relative key
	--- @param v boolean The value to store
	--- @return boolean True if written
	function ns.setBool(k, v) return P.setBool(ns.key(k), v) end

	--- @param k string The relative key
	--- @param v number The default to write if missing
	--- @return number The existing or newly written float
	function ns.ensureFloat(k, v) return P.ensureFloat(ns.key(k), v) end
	--- @param k string The relative key
	--- @param v number The default to write if missing
	--- @return number The existing or newly written integer
	function ns.ensureInt(k, v) return P.ensureInt(ns.key(k), v) end
	--- @param k string The relative key
	--- @param v string The default to write if missing
	--- @return string The existing or newly written string
	function ns.ensureString(k, v) return P.ensureString(ns.key(k), v) end
	--- @param k string The relative key
	--- @param v boolean The default to write if missing
	--- @return boolean The existing or newly written boolean
	function ns.ensureBool(k, v) return P.ensureBool(ns.key(k), v) end

	return ns
end
