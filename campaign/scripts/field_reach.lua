--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

function onHover(bOnControl)
	if super and super.onHover then
		super.onHover(bOnControl);
	end
	if not bOnControl then
		return;
	end
	local nReach = EffectQueryManagerGURPS4e.getDisplayReach(ActorManagerGURPS4e.resolveActor(window.getDatabaseNode()));
	setTooltipText(string.format(Interface.getString("gurps_tooltip_reach"), nReach > 0 and tostring(nReach) or "C"));
end
