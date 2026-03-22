HS = HS or {}
HS.abilities = HS.abilities or {}

local A = HS.abilities

A.ids = A.ids or {}
A.ids.invisibility = "invisibility"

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
	id = A.ids.invisibility or "invisibility",
	slot = 4,
	team = HS.const.TEAM_HIDERS,
	icon = "MOD/ui/icons/invisibility.png",
	key = "abilitySlot4",
	cooldownSeconds = 16.0,
	cfg = {
		durationSeconds = 4.0,
	},
})
