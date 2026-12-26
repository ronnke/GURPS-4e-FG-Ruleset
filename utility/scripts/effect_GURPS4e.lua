--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	if super and super.onInit then
		super.onInit();
	end
	EffectDurationManager.updatePermControls(self);
end

function onExpirationChanged()
	if super and super.onExpirationChanged then
		super.onExpirationChanged();
	end
	EffectDurationManager.updatePermControls(self);
end
