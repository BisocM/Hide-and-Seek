HS = HS or {}
HS.input = HS.input or {}

local I = HS.input

I.actions = I.actions or {}
I.actions.tag = I.actions.tag or "interact"

I.keys = I.keys or {}
I.keys.abilityDash = I.keys.abilityDash or "q"
I.keys.abilitySuperjump = I.keys.abilitySuperjump or "f"
I.keys.abilitySlot3 = I.keys.abilitySlot3 or "x"
I.keys.abilitySlot4 = I.keys.abilitySlot4 or "c"
I.keys.abilitySlot5 = I.keys.abilitySlot5 or "v"
I.keys.abilitySlot6 = I.keys.abilitySlot6 or "g"
I.keys.abilitySlot7 = I.keys.abilitySlot7 or "b"
I.keys.taunt = I.keys.taunt or "t"
I.keys.scoreboard = I.keys.scoreboard or "tab"
I.keys.adminMenu = I.keys.adminMenu or "f6"

--- @summary Check if a named action was pressed this frame.
--- @param actionName string The action name to check
--- @return boolean True if the action was pressed
function I.pressed(actionName)
	local a = I.actions[actionName] or actionName
	return HS.engine.inputPressed(a)
end

--- @summary Check if a named key binding was pressed this frame.
--- @param keyName string The key binding name to check
--- @return boolean True if the bound key was pressed
function I.keyPressed(keyName)
	local expected = I.keys[keyName] or keyName
	expected = string.lower(tostring(expected or ""))
	if expected == "" then return false end
	if HS.engine and HS.engine.inputPressed and HS.engine.inputPressed(expected) then
		return true
	end
	return false
end

--- @summary Check if a named key binding is currently held down.
--- @param keyName string The key binding name to check
--- @return boolean True if the bound key is currently held
function I.keyDown(keyName)
	local expected = I.keys[keyName] or keyName
	expected = string.lower(tostring(expected or ""))
	if expected == "" then return false end
	if HS.engine and HS.engine.inputDown and HS.engine.inputDown(expected) then
		return true
	end
	return false
end
