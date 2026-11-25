-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
    ActionsManager.registerModHandler("melee", ActionMelee.modRoll);
    ActionsManager.registerResultHandler("melee", ActionMelee.onRoll);
end

function modRoll(rSource, rTarget, rRoll)
    ActionsManagerGURPS4e.applyAttackEffects(rSource, rTarget, rRoll, "melee");
end

function onRoll(rSource, rTarget, rRoll)
    if not rSource then
        return;
    end

    -- Send the chat message
    local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
    local nTotal = ActionsManagerGURPS4e.total(rRoll);

    -- Weapon details are captured in performRoll, so the source node is not needed here
    -- (it may be gone, or not visible on this machine, by the time the roll resolves).
    local sWeapon = rRoll.sWeapon or "";
    local sMode = rRoll.sMode or "";
    local nTarget = tonumber(rRoll.nTarget) or 0;
    local nMod = tonumber(rRoll.nMod) or 0;
  
    rMessage.text = string.format("%s%s\n%s%s %s(%d)\n%s",
        rTarget and rTarget.sName and rTarget.sName .. ", " or "",
        rMessage.text,
        sWeapon,
        sMode ~= "" and ((sWeapon ~= "") and " (" .. sMode .. ")" or sMode) or "",
        nMod ~= 0 and string.format("(%d%+d)=", nTarget, nMod) or "",
        nTarget + nMod,
        ManagerGURPS4e.rollResult(nTotal, nTarget + nMod)
    );
    
    ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

function performRoll(draginfo, rActor, sNode)
    local rRoll = { sType = "melee", sDesc = "[MELEE]", aDice = { "d6","d6","d6" }, nMod = 0, sNode = sNode };

    -- Capture the weapon details now, while the node is known to be available.
    local node = DB.findNode(sNode or "");
    if node then
        rRoll.sWeapon = DB.getValue(DB.getChild(node, "..."), "name", "");
        rRoll.sMode = DB.getValue(node, "name", "");
        rRoll.nTarget = DB.getValue(node, "level", 0);
    end

    ActionsManagerGURPS4e.performAction(draginfo, rActor, rRoll);
end
