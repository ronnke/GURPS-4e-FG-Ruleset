-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- Layered over CoreRPG's effect window script: a permanent effect hides its duration controls.

function onInit()
	if super and super.onInit then
		super.onInit();
	end
	EffectManagerGURPS4e.updatePermControls(self);
end

function onExpirationChanged()
	if super and super.onExpirationChanged then
		super.onExpirationChanged();
	end
	EffectManagerGURPS4e.updatePermControls(self);
end
