-- Fantasy Grounds replaces a leading digit in an XML node name with "_".
-- Check every path component at write time, including short-lived reply fields.
-- Numeric values, roll metadata and in-memory request keys remain valid.
function assertPromptPath(path)
	assert(not ("." .. path):match("%.%d"), "Digit-leading prompt database name in " .. path)
end

-- Fantasy Grounds carries a drag as text, so a dropped roll keeps no Lua references.
function newDragData()
	local type, description, secret, slot, slots, shortcuts = "", "", false, 1, {}, {}
	local function current()
		slots[slot] = slots[slot] or {metadata={}, type="", text="", number=0}
		return slots[slot]
	end
	return {
		setType=function(s) type = s end, getType=function() return type end,
		setDescription=function(s) description = s end, getDescription=function() return description end,
		setSecret=function(b) secret = b end, getSecret=function() return secret end,
		addShortcut=function(class, record) table.insert(shortcuts, {class=class, recordname=record}) end,
		getShortcutList=function() return shortcuts end,
		setIcon=function() end,
		setSlot=function(n) slot = n end, getSlotCount=function() return #slots end,
		setSlotType=function(s) current().type = s end, getSlotType=function() return current().type end,
		setStringData=function(s) current().text = s end, getStringData=function() return current().text end,
		setNumberData=function(n) current().number = n end, getNumberData=function() return current().number end,
		setDiceData=function(v) current().dice = v end, getDiceData=function() return current().dice end,
		setMetaData=function(k, v) current().metadata[k] = tostring(v) end, getMetaDataList=function() return current().metadata end,
	}
end
