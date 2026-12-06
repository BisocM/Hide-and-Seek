HS = HS or {}
HS.abilities = HS.abilities or {}

local A = HS.abilities

A.ids = A.ids or {}
A.ids.footprintTrail = "footprint_trail"

--- @param def table The ability definition to register or queue
--- @return boolean True if registered or queued successfully
local function register(def)
	if type(A.register) == "function" then
		return A.register(def)
	end
	A._pendingDefs = A._pendingDefs or {}
	A._pendingDefs[#A._pendingDefs + 1] = def
	return true
end

register({
	id = A.ids.footprintTrail or "footprint_trail",
	slot = 2,
	team = HS.const.TEAM_SEEKERS,
	icon = "MOD/ui/icons/footprint_trail.png",
	key = "abilitySuperjump",
	cooldownSeconds = 22.0,
	cfg = {
		scanDurationSeconds = 6.0,
		maxAgeSeconds = 16.0,
		maxRange = 55.0,
	},
})
