-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
  ActionsManager.registerModHandler("dodge", ActionDefense.modRoll);
  ActionsManager.registerResultHandler("dodge", ActionDefense.onRoll);

  ActionsManager.registerModHandler("parry", ActionDefense.modRoll);
  ActionsManager.registerResultHandler("parry", ActionDefense.onRoll);

  ActionsManager.registerModHandler("block", ActionDefense.modRoll);
  ActionsManager.registerResultHandler("block", ActionDefense.onRoll);
end

-- The defender's effect tags and the descriptors effects can filter on (roll type, weapon, mode).
function getEffectQuery(sType, sWeapon, sMode)
    return { EffectManagerGURPS4e.TAG_CHECK, EffectManagerGURPS4e.TAG_DEFENSE }, { "defense", sType, sWeapon, sMode };
end

-- DEF from the defender and @DEF from the attacker.
function modRoll(rSource, rTarget, rRoll)
    local tTags, tDescriptors = ActionDefense.getEffectQuery(rRoll.sType, rRoll.sWeapon, rRoll.sMode);
    ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll, tTags, tDescriptors, { EffectManagerGURPS4e.TAG_DEFENSE_AGAINST });
end

function onRoll(rSource, rTarget, rRoll)
    if not rSource then
        return;
    end

    -- Send the chat message
    local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
    local nTotal = ActionsManagerGURPS4e.total(rRoll);

    local nTarget = ActionsManagerGURPS4e.getRollTargetNumber(rRoll);
    local sExtra = string.match(tostring(rRoll.sTargetText or rRoll.nTarget or ""), "[uUfF]") or "";

    rMessage.text = string.format("%s\n%s%s%s %s(%d%s)\n%s",
        (string.format("%s%s",(rTarget and string.format("%s, ",rTarget.sName) or ""), rMessage.text)),
        (rRoll.sWeapon or ""), 
        ((rRoll.sWeapon and rRoll.sWeapon ~= '' and rRoll.sTargetDesc and rRoll.sTargetDesc ~= '') and "\n" or ""), 
        (rRoll.sTargetDesc or ""), 
        ActionsManagerGURPS4e.getTargetWorkText(rRoll, nTarget),
        nTarget + rRoll.nMod, 
        sExtra,
        ManagerGURPS4e.rollResult(nTotal, nTarget + rRoll.nMod)
    );
  
    ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

-- Each roll is built by its get...Roll and rolled by its perform...Roll, so a tooltip can build the
-- same roll without rolling it (ActionsManagerGURPS4e.getRollPreview).
function getDodgeRoll(rActor, nTarget)
    return { sType = "dodge", sDesc = "[DODGE]", aDice = { "d6","d6","d6" }, nMod = 0, sTargetDesc = "Dodge", nTarget = nTarget };
end
function performDodgeRoll(draginfo, rActor, nTarget)
    ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionDefense.getDodgeRoll(rActor, nTarget));
end

function getBlockRoll(rActor, nTarget)
    return { sType = "block", sDesc = "[BLOCK]", aDice = { "d6","d6","d6" }, nMod = 0, sTargetDesc = "Block", nTarget = nTarget };
end
function performBlockRoll(draginfo, rActor, nTarget)
    ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionDefense.getBlockRoll(rActor, nTarget));
end

function getParryRoll(rActor, nTarget)
    return { sType = "parry", sDesc = "[PARRY]", aDice = { "d6","d6","d6" }, nMod = 0, sTargetDesc = "Parry", nTarget = nTarget };
end
function performParryRoll(draginfo, rActor, nTarget)
    ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionDefense.getParryRoll(rActor, nTarget));
end

function getWeaponParryRoll(rActor, sWeapon, sMode, sTargetDesc, nTarget)
    return { sType = "parry", sDesc = "[PARRY]", aDice = { "d6","d6","d6" }, nMod = 0, sWeapon = sWeapon, sMode = sMode, sTargetDesc = sTargetDesc, nTarget = nTarget };
end
function performWeaponParryRoll(draginfo, rActor, sWeapon, sMode, sTargetDesc, nTarget)
    ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionDefense.getWeaponParryRoll(rActor, sWeapon, sMode, sTargetDesc, nTarget));
end
