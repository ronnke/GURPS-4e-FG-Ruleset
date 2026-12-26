--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _rSource, _rOpening, _sStep, _sContest, _sThrow, _sPendingDefense, _sSheetAttack, _sPendingInjury;
local _nOffer, _sEffectUse;
local _bSubmitted = false;

function setData(rRoll, rSource, aTargets)
	_sContest, _nOffer = rRoll.sGurpsContest, rRoll.nGurpsOffer;
	_sThrow = rRoll.sGurpsThrow;
	_sEffectUse = rRoll.sGurpsEffectUse;
	_sPendingDefense = Session.IsHost and rRoll.sPendingDefense;
	_sPendingInjury = rRoll.sPendingNode;
	_sSheetAttack = rRoll.sDefenseAttack and DefenseQueueManager.getSheetAttackPath(
		ActorManager.getCTNodeName(rSource), rRoll.sDefenseAttack);
	if rRoll.sGurpsStep and AbilitySequenceManager.getCurrentStep(rSource, rRoll.sGurpsStep) then
		_rSource, _sStep = rSource, rRoll.sGurpsStep;
	elseif rSource and rRoll.sType == "ability" and rRoll.sGurpsUse then
		_rSource, _rOpening = rSource, rRoll;
	end
	super.setData(rRoll, rSource, aTargets);
	if rRoll.sGurpsOpponent then
		desc.setValue(string.format("%s [%s]", rRoll.sDesc, rRoll.sGurpsOpponent));
	end
end

local function submit(fn)
	if (_sPendingDefense and not DB.findNode(_sPendingDefense))
			or (_sPendingInjury and not DB.findNode(_sPendingInjury))
			or (_sSheetAttack and not DB.findNode(_sSheetAttack))
			or (_sStep and not AbilitySequenceManager.getCurrentStep(_rSource, _sStep))
			or (_sContest and not ActionContest.isRolling(_sContest, _nOffer))
			or (_sThrow and not SequenceThrowManager.isRolling(_sThrow)) then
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
	if _bSubmitted then
		return;
	end
	if _sEffectUse then
		ActionsManagerGURPS4e.discardRollUses(_sEffectUse);
	end
	if _sPendingDefense then
		DefenseQueueManager.cancelPendingRoll(_sPendingDefense);
	elseif _sPendingInjury then
		InjuryRollPendingManager.cancelRoll(_sPendingInjury);
	elseif _sStep then
		AbilitySequenceManager.cancelManualStep(_rSource, _sStep);
	elseif _sContest then
		ActionContest.cancel(_sContest, _nOffer);
	elseif _sThrow then
		SequenceThrowManager.stop(_sThrow);
	elseif _rOpening then
		AbilitySequenceManager.cancelOpening(_rSource, _rOpening);
	end
end
