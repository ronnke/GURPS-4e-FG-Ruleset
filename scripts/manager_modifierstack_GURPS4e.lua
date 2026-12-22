--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

MAX_SLOTS = 10;

local _bEditing = false;

function onInit()
	ModifierStack.addSlot = ModifierStackManagerGURPS4e.addSlot;
end

function isEditing()
	return _bEditing;
end

function setEditing(bEditing)
	_bEditing = bEditing;
end

-- Replaces ModifierStack.addSlot
function addSlot(sDescription, nNumber)
	if #ModifierStack.slots < ModifierStackManagerGURPS4e.MAX_SLOTS then
		table.insert(ModifierStack.slots, { description = sDescription, number = nNumber });
	end
	ModifierStack.updateControl();
end
