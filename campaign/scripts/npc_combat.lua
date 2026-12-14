--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onDrop(_, _, draginfo)
	return CharDropManagerGURPS4e.handleNPCDrop(getDatabaseNode(), draginfo, "combat", WindowManager.getReadOnlyState(getDatabaseNode()));
end
