--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

MAX_SLOTS = 10;

function onInit()
	ModifierStack.addSlot = ModifierStackManagerGURPS4e.addSlot;
end

-- Replaces ModifierStack.addSlot, which stops at 6 slots
function addSlot(sDescription, nNumber)
	if #ModifierStack.slots < ModifierStackManagerGURPS4e.MAX_SLOTS then
		table.insert(ModifierStack.slots, { description = sDescription, number = nNumber });
	end
	ModifierStack.updateControl();
end
