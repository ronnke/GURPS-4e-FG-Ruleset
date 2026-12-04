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
        -- The distance is in the map's own units (feet, metres, yards...), so convert it to yards.
        local nDistance, _, sUnits = TokenManagerGURPS4e.getDistanceBetween(rSource, rTarget);
        if nDistance and nDistance > 0 then
            return ManagerGURPS4e.calcRangeModForUnits(nDistance, sUnits);
        end
        return 0;
    end

    if rSource and rTarget then
        local nRangeModifier = getRangeModifier(rSource, rTarget);
        if nRangeModifier ~= 0 then
            rRoll.nMod = (rRoll.nMod or 0) + nRangeModifier;
            rRoll.sDesc = string.format("%s(%+d)", rRoll.sDesc or "", nRangeModifier);
        end
    end
end

function onRoll(rSource, rTarget, rRoll)
    if not rSource then
        return;
    end

    -- Send the chat message
    local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
    local nTotal = ActionsManagerGURPS4e.total(rRoll);

    -- Weapon details were captured in getRoll: the node may be gone or not visible here by now.
    local sWeapon = rRoll.sWeapon or "";
    local sMode = rRoll.sMode or "";
    local nTarget = tonumber(rRoll.nTarget) or 0;
    local nMod = tonumber(rRoll.nMod) or 0;
    local nRoF = tonumber(rRoll.nRoF) or 0;
    local nRoFMultiplier = tonumber(rRoll.nRoFMultiplier) or 1;
    local nRcl = tonumber(rRoll.nRcl) or 1;

    -- Rapid fire (B373): a hit, plus one per full Rcl of margin, up to RoF. None on a failure.
    local nHits = 0;
    if ManagerGURPS4e.isRollSuccess(nTotal, nTarget + nMod) then
        nHits = 1 + math.floor(math.max(0, nTarget + nMod - nTotal) / nRcl);
        nHits = math.min(nHits, nRoF * nRoFMultiplier);
    end

    rMessage.text = string.format("%s%s\n%s%s %s(%d)\n%s%s",
        rTarget and rTarget.sName and rTarget.sName .. ", " or "",
        rMessage.text,
        sWeapon,
        sMode ~= "" and ((sWeapon ~= "") and " (" .. sMode .. ")" or sMode) or "",
        ActionsManagerGURPS4e.getTargetWorkText(rRoll, nTarget),
        nTarget + nMod,
        ManagerGURPS4e.rollResult(nTotal, nTarget + nMod),
        nHits > 0 and string.format(" [Maximum %d hit%s]", nHits, nHits > 1 and "s" or "") or ""
    );
    
    ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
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

-- Builds the roll without rolling it; a tooltip builds the same roll (ActionsManagerGURPS4e.getRollPreview).
function getRoll(rActor, sNode)
    local rRoll = { sType = "ranged", sDesc = "[RANGED]", aDice = { "d6","d6","d6" }, nMod = 0, sNode = sNode };

    -- Capture the weapon details while the node is available.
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

    return rRoll;
end

function performRoll(draginfo, rActor, sNode)
    ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionRanged.getRoll(rActor, sNode));
end
