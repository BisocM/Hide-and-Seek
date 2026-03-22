HS = HS or {}
HS.abilities = HS.abilities or {}

local A = HS.abilities

A.ids = A.ids or {}
A.ids.radar = "radar"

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
	id = A.ids.radar or "radar",
	slot = 1,
	team = HS.const.TEAM_SEEKERS,
	icon = "MOD/ui/icons/radar.png",
	key = "abilitySlot5",
	cooldownSeconds = 30.0,
	cfg = {},
})
