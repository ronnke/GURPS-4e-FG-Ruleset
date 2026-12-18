--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onDrop(_, _, draginfo)
	return CharDropManager.handleNPCDrop(getDatabaseNode(), draginfo, "combat", WindowManager.getReadOnlyState(getDatabaseNode()));
end
