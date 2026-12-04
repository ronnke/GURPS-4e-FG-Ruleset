-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
	if super and super.onInit then
		super.onInit();
	end

	-- Only the owner can write the totals.
	local nodeChar = getDatabaseNode();
	if DB.isOwner(nodeChar) then
		CharManager.updatePointsTotal(nodeChar);
		CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
	end
end
