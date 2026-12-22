--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function addPregenChar(nodeSource)
	local nodeChar = CampaignDataManager.addPregenCharCore(nodeSource);
	VersionManagerGURPS4e.onPregenCharAdded(nodeChar, DB.getModule(nodeSource));
	return nodeChar;
end
