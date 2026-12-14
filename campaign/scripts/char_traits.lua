--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onDrop(_, _, draginfo)
	return CharDropManagerGURPS4e.handleDrop(getDatabaseNode(), draginfo, "traits");
end
