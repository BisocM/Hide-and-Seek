HS = HS or {}
HS.util = HS.util or {}
HS.util.table = HS.util.table or {}

local Tbl = HS.util.table

--- @summary Append all elements from src array to dst array.
--- @param dst table The destination array
--- @param src table The source array to append from
--- @return table The destination array with appended elements
function Tbl.appendAll(dst, src)
	dst = type(dst) == "table" and dst or {}
	src = type(src) == "table" and src or {}
	for i = 1, #src do
		dst[#dst + 1] = src[i]
	end
	return dst
end

--- @summary Remove all integer-keyed elements from an array.
--- @param arr table The array to clear
--- @return nil
function Tbl.clearArray(arr)
	if type(arr) ~= "table" then
		return
	end
	for i = #arr, 1, -1 do
		arr[i] = nil
	end
end

--- @summary Create a shallow copy of a table.
--- @param src table The source table to copy
--- @return table A new table with the same key-value pairs
function Tbl.shallowCopy(src)
	local out = {}
	for k, v in pairs(type(src) == "table" and src or {}) do
		out[k] = v
	end
	return out
end

--- @summary Merge two tables, with extra fields overriding base fields.
--- @param base table The base table
--- @param extra table The table whose fields override base
--- @return table A new merged table
function Tbl.mergeFields(base, extra)
	local out = Tbl.shallowCopy(base)
	for k, v in pairs(type(extra) == "table" and extra or {}) do
		out[k] = v
	end
	return out
end
