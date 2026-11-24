-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
  ActionsManager.registerModHandler("ranged", ActionRanged.modRoll);
  ActionsManager.registerPostRollHandler("ranged", ActionRanged.onPostRoll);
  ActionsManager.registerResultHandler("ranged", ActionRanged.onRoll);
end

function modRoll(rSource, rTarget, rRoll)
    ActionsManagerGURPS4e.applyAttackEffects(rSource, rTarget, rRoll, "ranged");
    ActionRanged.applyRangeModifier(rSource, rTarget, rRoll);
end

function applyRangeModifier(rSource, rTarget, rRoll)
    local sOptAUTORANGE = OptionsManager.getOption("AUTORANGE");
    if sOptAUTORANGE ~= "on" then
        return;
    end

    local function getRangeModifier(rSource, rTarget)
        local nodeCTSource = ActorManager.getCTNode(rSource);
        local nodeCTTarget = ActorManager.getCTNode(rTarget);

        if nodeCTSource and nodeCTTarget then
            local tokenSource = CombatManager.getTokenFromCT(nodeCTSource);
            local tokenTarget = CombatManager.getTokenFromCT(nodeCTTarget);
            local nDistance = TokenManagerGURPS4e.getDistance(tokenSource, tokenTarget);

            if nDistance and nDistance > 0 then
                return ManagerGURPS4e.calcRangeMod(nDistance);
            end
        end
        return 0;
    end

    if rSource and rTarget then
        local nRangeModifier = getRangeModifier(rSource, rTarget);
        rRoll.nMod = (rRoll.nMod or 0) + nRangeModifier;
        rRoll.sDesc = string.format("%s(%+d)", rRoll.sDesc or "", nRangeModifier);
    end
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
    local nRoF = tonumber(rRoll.nRoF) or 0;
    local nRoFMultiplier = tonumber(rRoll.nRoFMultiplier) or 1;
    local nRcl = tonumber(rRoll.nRcl) or 1;

    local nHits = 1 + math.floor((nTarget + nMod - nTotal) / nRcl);
    nHits = (nHits > (nRoF*nRoFMultiplier) and (nRoF*nRoFMultiplier) or nHits);

    rMessage.text = string.format("%s%s\n%s%s %s(%d)\n%s%s",
        rTarget and rTarget.sName and rTarget.sName .. ", " or "",
        rMessage.text,
        sWeapon,
        sMode ~= "" and ((sWeapon ~= "") and " (" .. sMode .. ")" or sMode) or "",
        nMod ~= 0 and string.format("(%d%+d)=", nTarget, nMod) or "",
        nTarget + nMod,
        ManagerGURPS4e.rollResult(nTotal, nTarget + nMod),
        nHits > 0 and string.format(" [Maximum %d hit%s]", nHits, nHits > 1 and "s" or "") or ""
    );
    
    Comm.deliverChatMessage(rMessage);
end

-- Runs once per roll (the result handler runs once per target), so ammo is only spent once.
function onPostRoll(rSource, rRoll)
    local node = DB.findNode(rRoll.sNode or "");
    if not node then
        return;
    end
    if not Session.IsHost and not DB.isOwner(node) then
        return;
    end

    local nodeWeapon = DB.getChild(node, "...");
    if not nodeWeapon then
        return;
    end

    local nRoF = tonumber(rRoll.nRoF) or 0;
    local nAmmo = DB.getValue(nodeWeapon, "ammo", 0) - nRoF;
    nAmmo = ((nAmmo < 0) and 0 or nAmmo);
    DB.setValue(nodeWeapon, "ammo", "number", nAmmo);
end

function performRoll(draginfo, rActor, sNode)
    local rRoll = { sType = "ranged", sDesc = "[RANGED]", aDice = { "d6","d6","d6" }, nMod = 0, sNode = sNode };

    -- Capture the weapon details now, while the node is known to be available.
    local node = DB.findNode(sNode or "");
    if node then
        rRoll.sWeapon = DB.getValue(DB.getChild(node, "..."), "name", "");
        rRoll.sMode = DB.getValue(node, "name", "");
        rRoll.nTarget = DB.getValue(node, "level", 0);

        local sRoF, sRoFMultiplier = string.match(DB.getValue(node, "rof", ""), "(%d+)%s*[x]?%s*(%d*)");
        rRoll.nRoF = tonumber(sRoF) or 0;
        rRoll.nRoFMultiplier = tonumber(sRoFMultiplier) or 1;

        local nRcl = tonumber(string.match(DB.getValue(node, "rcl", ""), "%d+"));
        rRoll.nRcl = ((nRcl == nil or nRcl < 1) and 1 or nRcl);
    end

    ActionsManagerGURPS4e.performAction(draginfo, rActor, rRoll);
end
