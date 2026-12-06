HS = HS or {}
HS.abilities = HS.abilities or {}

local A = HS.abilities

A.ids = A.ids or {}
A.ids.smokeBomb = "smoke_bomb"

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
	id = A.ids.smokeBomb or "smoke_bomb",
	slot = 5,
	team = HS.const.TEAM_HIDERS,
	icon = "MOD/ui/icons/smoke_bomb.png",
	key = "abilitySlot5",
	cooldownSeconds = 18.0,
	cfg = {
		durationSeconds = 6.0,
		radius = 4.5,
	},
})
