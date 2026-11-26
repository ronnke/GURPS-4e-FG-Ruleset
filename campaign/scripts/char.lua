-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
	if super and super.onInit then
		super.onInit();
	end

	if Session.IsHost then
	end

	-- Only the owner (or the GM) can write the totals; other viewers see the stored values.
	local nodeChar = getDatabaseNode();
	if DB.isOwner(nodeChar) then
		CharManager.updatePointsTotal(nodeChar);
		CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
	end
end
