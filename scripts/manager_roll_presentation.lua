--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- Only pass presentation functions here. A display error must return control
-- to the result handler and CoreRPG's post-resolution callbacks. Never log the
-- exception text: it can contain a secret roll, actor name or message body.
function present(sContext, fn, ...)
	local bOK, vResult, nTotal, nTarget = pcall(fn, ...);
	if bOK then
		return vResult, nTotal, nTarget;
	end
	if Debug and Debug.console then
		pcall(Debug.console, "GURPS display failed (" .. sContext .. ")");
	end
end

function presentRoll(rRoll, rMessage)
	RollPresentationManager.present("roll", ActionsManagerGURPS4e.outputRollMessage, rRoll, rMessage);
end

function getAttackResult(rSource, rTarget, rRoll)
	local rMessage, nTotal, nTarget = RollPresentationManager.present("attack message",
		ActionsManagerGURPS4e.createAttackMessage, rSource, rTarget, rRoll);
	if not rMessage then
		nTotal, nTarget = ActionsManagerGURPS4e.getCheckValues(rRoll);
	end
	return rMessage, nTotal, nTarget;
end
