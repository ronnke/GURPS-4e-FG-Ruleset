--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _rSource, _sStep;
local _bSubmitted = false;

function setData(rRoll, rSource, aTargets)
	if rRoll.sGurpsStep and AbilitySequenceGURPS4e.getCurrentStep(rSource, rRoll.sGurpsStep) then
		_rSource, _sStep = rSource, rRoll.sGurpsStep;
	end
	super.setData(rRoll, rSource, aTargets);
end

-- Core closes the entry both on cancellation and after a successful
-- submission. A launched throw still owns the step until its dice land.
local function submit(fn)
	if _sStep and not AbilitySequenceGURPS4e.getCurrentStep(_rSource, _sStep) then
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
		AbilitySequenceGURPS4e.cancelManualStep(_rSource, _sStep);
	end
end
