--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _rSource, _sStep;
local _bSubmitted = false;

function setData(rRoll, rSource, aTargets)
	if rRoll.sGurpsStep and AbilitySequenceManager.getCurrentStep(rSource, rRoll.sGurpsStep) then
		_rSource, _sStep = rSource, rRoll.sGurpsStep;
	end
	super.setData(rRoll, rSource, aTargets);
end

local function submit(fn)
	if _sStep and not AbilitySequenceManager.getCurrentStep(_rSource, _sStep) then
		self.closeEntry();
		return;
	end
	_bSubmitted = true;
	return fn();
end

function processOK()
	return submit(super.processOK);
end

function processRoll()
	return submit(super.processRoll);
end

function processFauxRoll()
	if Session.IsHost then
		return submit(super.processFauxRoll);
	end
end

function onClose()
	super.onClose();
	if not _bSubmitted and _sStep then
		AbilitySequenceManager.cancelManualStep(_rSource, _sStep);
	end
end
