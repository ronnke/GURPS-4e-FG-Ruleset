-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
	CombatManager.setCustomSort(CombatManagerGURPS4e.sortfuncGURPS);

	CombatManager.setCustomCombatReset(CombatManagerGURPS4e.resetCombat);

	-- CoreRPG has no hook for this, but nextActor calls it through CombatManager each time.
	CombatManager.isActorToSkipTurn = CombatManagerGURPS4e.isActorToSkipTurn;

	CombatRecordManager.addStandardVehicleCombatRecordType();

	ActorCommonManager.setRecordTypeSpaceReachCallback("charsheet", CombatManagerGURPS4e.getSpaceReachFromActor);
	ActorCommonManager.setRecordTypeSpaceReachCallback("npc", CombatManagerGURPS4e.getSpaceReachFromActor);
	ActorCommonManager.setRecordTypeSpaceReachCallback("vehicle", CombatManagerGURPS4e.getSpaceReachFromVehicle);

	CombatRecordManager.setRecordTypePostAddCallback("charsheet", CombatManagerGURPS4e.onPCPostAdd);
	CombatRecordManager.setRecordTypePostAddCallback("npc", CombatManagerGURPS4e.onNPCPostAdd);
	CombatRecordManager.setRecordTypePostAddCallback("vehicle", CombatManagerGURPS4e.onVehiclePostAdd);

	if Session.IsHost and ImageDeathMarkerManager.isEnabled() then
		CombatManager.setCustomPreDeleteCombatantHandler(CombatManagerGURPS4e.onPreCombatantDelete);
	end

	CombatManagerGURPS4e.initTurnOrderSync();
	CombatManagerGURPS4e.initSizeSync();
end

-- CT space and reach follow SM and Reach. CoreRPG's ActorCommonManager.onSizeChanged recalculates them
-- through the space/reach callbacks registered above, writes them to the CT entry and raises the
-- onActorSizeChanged event. PC sheets are watched directly, so a change made while the CT is closed
-- still reaches the CT; CT entries cover NPCs, vehicles and PCs whose CT window is open.
function initSizeSync()
	if not Session.IsHost then
		return;
	end
	for _,sField in ipairs({ "traits.sizemodifier", "traits.reach", "sm" }) do
		CombatManager.addAllCombatantFieldChangeHandler(sField, "onUpdate", CombatManagerGURPS4e.onCombatantSizeFieldChanged);
	end
	DB.addHandler("charsheet.*.traits.sizemodifier", "onUpdate", CombatManagerGURPS4e.onCharSizeFieldChanged);
	DB.addHandler("charsheet.*.traits.reach", "onUpdate", CombatManagerGURPS4e.onCharSizeFieldChanged);
end
function onCombatantSizeFieldChanged(nodeField)
	-- "sm" sits on the CT entry; "traits.*" one level further down.
	local nodeCT = DB.getParent(nodeField);
	if DB.getName(nodeCT) == "traits" then
		nodeCT = DB.getParent(nodeCT);
	end
	ActorCommonManager.onSizeChanged(nodeCT);
end
function onCharSizeFieldChanged(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	if nodeChar and CombatManager.getCTFromNode(nodeChar) then
		ActorCommonManager.onSizeChanged(nodeChar);
	end
end

local _tSortKeyFields = { "speed", "attributes.dexterity", "friendfoe", "name" };
local _bSyncing = false;
-- The CTSI option for the sort in progress: read once per sort, not once per comparison. Declared
-- here, above syncTurnOrderMain, so that function sets this local rather than a global.
local _sSortOptCTSI = nil;

function initTurnOrderSync()
	EffectManager.setInitAscending(true);

	if not Session.IsHost then
		return;
	end

	for _,sField in ipairs(_tSortKeyFields) do
		CombatManager.addAllCombatantFieldChangeHandler(sField, "onUpdate", CombatManagerGURPS4e.onSortKeyChanged);
	end
	DB.addHandler(CombatManager.CT_LIST, "onChildAdded", CombatManagerGURPS4e.onSortKeyChanged);
	DB.addHandler(CombatManager.CT_LIST, "onChildDeleted", CombatManagerGURPS4e.onSortKeyChanged);

	CombatManager.addAllCombatantEffectFieldChangeHandler("duration", "onUpdate", CombatManagerGURPS4e.onCombatantEffectDurationChanged);
	CombatManager.addAllCombatantEffectFieldChangeHandler("initsource", "onUpdate", CombatManagerGURPS4e.onCombatantEffectInitSourceChanged);
end

function onTabletopInit()
	CombatManagerGURPS4e.syncTurnOrder(true);
	if Session.IsHost then
		OptionsManager.registerCallback("RNDINIT", CombatManagerGURPS4e.onRandomInitOptionChanged);
	end
end

-- Random initiative turned off: every combatant's speed goes back to its Basic Speed.
function onRandomInitOptionChanged()
	if not Session.IsHost or (OptionsManager.getOption("RNDINIT") ~= "") then
		return;
	end
	CombatManager.callForEachCombatant(function(nodeCT)
		local nodeActor = nodeCT;
		local rActor = ActorManager.resolveActor(nodeCT);
		if ActorManager.isPC(rActor) then
			nodeActor = ActorManager.getCreatureNode(rActor) or nodeCT;
		end
		DB.setValue(nodeCT, "speed", "number", ManagerGURPS4e.getBasicSpeed(nodeActor));
	end);
end

function onSortKeyChanged()
	CombatManagerGURPS4e.syncTurnOrder(false);
end

function onCombatantEffectDurationChanged(nodeField)
	local nodeEffect = DB.getParent(nodeField);
	if EffectVarManager.getEffectVarFromNode(nodeEffect, "nInit", 0) == 0 then
		CombatManagerGURPS4e.updateEffectInit(nodeEffect, DB.getChild(nodeEffect, "..."));
	end
end
function onCombatantEffectInitSourceChanged(nodeField)
	local nodeEffect = DB.getParent(nodeField);
	CombatManagerGURPS4e.updateEffectInit(nodeEffect, DB.getChild(nodeEffect, "..."));
end

function syncTurnOrder(bForce)
	if not Session.IsHost or _bSyncing then
		return;
	end
	_bSyncing = true;
	local bOK, sError = pcall(CombatManagerGURPS4e.syncTurnOrderMain, bForce);
	_bSyncing = false;
	if not bOK then
		error(sError, 0);
	end
end
function syncTurnOrderMain(bForce)
	local tEntries = {};
	for _,nodeCT in pairs(CombatManager.getCombatantNodes()) do
		table.insert(tEntries, nodeCT);
	end
	_sSortOptCTSI = OptionsManager.getOption("CTSI");
	table.sort(tEntries, CombatManagerGURPS4e.sortfuncGURPS);
	_sSortOptCTSI = nil;
	for nPosition,nodeCT in ipairs(tEntries) do
		if DB.getValue(nodeCT, "initresult", 0) ~= nPosition then
			DB.setValue(nodeCT, "initresult", "number", nPosition);
		end
	end

	if bForce then
		CombatManager.callForEachCombatantEffect(CombatManagerGURPS4e.updateEffectInit);
		CombatManager.callForEachGlobalEffect(CombatManagerGURPS4e.updateEffectInit);
	end
end

function updateEffectInit(nodeEffect, nodeCT)
	if not nodeEffect then
		return;
	end

	local sInitSource = EffectVarManager.getEffectVarFromNode(nodeEffect, "sInitSource", "");
	local nodeInitCT = nil;
	if sInitSource == "" then
		local rSource = EffectManager.getSourceActor(nodeEffect);
		nodeInitCT = (rSource and ActorManager.getCTNode(rSource)) or nodeCT;
	elseif sInitSource == "target" then
		nodeInitCT = nodeCT;
	end
	if not nodeInitCT then
		return;
	end

	local nInit = DB.getValue(nodeInitCT, "initresult", 0);
	if EffectVarManager.getEffectVarFromNode(nodeEffect, "nInit", 0) ~= nInit then
		EffectVarManager.setEffectVarToNode(nodeEffect, "nInit", nInit);
	end
end

function onPreCombatantDelete(nodeCT)
	if ActorManagerGURPS4e.isDyingOrDead(nodeCT) then
		ImageDeathMarkerManager.addMarker(nodeCT);
	end
end

function isCTSkipped(vEntry)
	if DB.getValue(vEntry, "skip", 0) == 0 then
        return false;
	end
	return true;
end

-- Replaces CoreRPG's CombatManager.isActorToSkipTurn, which nextActor checks for each combatant
-- as the turn advances. Skipped: combatants with the CT skip button on, the SKIPTURN condition,
-- and hidden enemies when CTSH is on. Injury never skips a turn (CoreRPG's "skip dead enemies"
-- option, CTSD, is ignored): in GURPS the GM decides, with the skip button.
function isActorToSkipTurn(nodeEntry)
	if CombatManagerGURPS4e.isCTSkipped(nodeEntry) then
		return true;
	end

	local rActor = ActorManager.resolveActor(nodeEntry);
	if EffectManager.hasCondition(rActor, "SKIPTURN") then
		return true;
	end

	if ActorManager.getFaction(rActor) == "friend" then
		return false;
	end
	if OptionsManager.isOption("CTSH", "on") and CombatManager.isCTHidden(nodeEntry) then
		return true;
	end
	return false;
end

--
-- COMBAT TRACKER SORT
--

-- NOTE: Lua sort function expects the opposite boolean value compared to built-in FG sorting
function sortfuncGURPS(node1, node2)
  local bHost = Session.IsHost;
  local sOptCTSI = _sSortOptCTSI or OptionsManager.getOption("CTSI");
  
  local sFaction1 = DB.getValue(node1, "friendfoe", "");
  local sFaction2 = DB.getValue(node2, "friendfoe", "");
  
  local bShowInit1 = bHost or ((sOptCTSI == "friend") and (sFaction1 == "friend")) or (sOptCTSI == "on");
  local bShowInit2 = bHost or ((sOptCTSI == "friend") and (sFaction2 == "friend")) or (sOptCTSI == "on");
  
  if bShowInit1 ~= bShowInit2 then
    if bShowInit1 then
      return true;
    elseif bShowInit2 then
      return false;
    end
  else
    if bShowInit1 then
      local nValue1 = DB.getValue(node1, "speed", 0);
      local nDX1 = DB.getValue(node1, "attributes.dexterity", 0);
      local nValue2 = DB.getValue(node2, "speed", 0);
      local nDX2 = DB.getValue(node2, "attributes.dexterity", 0);
      
      if nValue1 ~= nValue2 then
        return nValue1 > nValue2;
      end
      
      if nDX1 ~= nDX2 then
        return nDX1 > nDX2;
      end
      
      if sFaction1 ~= sFaction2 then
        if sFaction1 == "friend" then
          return true;
        elseif sFaction2 == "friend" then
          return false;
        end
      end
    else
      if sFaction1 ~= sFaction2 then
        if sFaction1 == "friend" then
          return true;
        elseif sFaction2 == "friend" then
          return false;
        end
      end
    end
  end
  
  local sValue1 = DB.getValue(node1, "name", "");
  local sValue2 = DB.getValue(node2, "name", "");
  if sValue1 ~= sValue2 then
    return sValue1 < sValue2;
  end

  return DB.getPath(node1) < DB.getPath(node2);
end

--
-- ADD FUNCTIONS
--

function onPCPostAdd(tCustom)
	-- Parameter validation
	if not tCustom.nodeRecord or not tCustom.nodeCT then
		return;
	end

    DB.setValue(tCustom.nodeCT, "skip", "number", 0);
    
    -- Setup
    local sOptRNDINIT = OptionsManager.getOption("RNDINIT");

    local nSpeed = ManagerGURPS4e.getBasicSpeed(tCustom.nodeRecord);
    if sOptRNDINIT ~= "" then
        nSpeed = 0;
    end

    DB.setValue(tCustom.nodeCT, "speed", "number", nSpeed);
    DB.setValue(tCustom.nodeCT, "hps", "number", DB.getValue(tCustom.nodeRecord, "attributes.hps", 0));
    DB.setValue(tCustom.nodeCT, "fps", "number", DB.getValue(tCustom.nodeRecord, "attributes.fps", 0));

    ActionDamage.updateDamage(tCustom.nodeCT);
    ActionFatigue.updateFatigue(tCustom.nodeCT);
end

function onNPCPostAdd(tCustom)
	-- Parameter validation
	if not tCustom.nodeRecord or not tCustom.nodeCT then
		return;
	end

    DB.setValue(tCustom.nodeCT, "skip", "number", 0);

    -- Setup
    local sOptRNDINIT = OptionsManager.getOption("RNDINIT");

    local nSpeed = ManagerGURPS4e.getBasicSpeed(tCustom.nodeRecord);
    if sOptRNDINIT ~= "" then
		local sOptINIT = OptionsManager.getOption("INIT");
		if sOptINIT == "group" then
			if tCustom.nodeCTLastMatch then
				nSpeed = DB.getValue(tCustom.nodeCTLastMatch, "speed", 0);
			else
				if sOptRNDINIT == "d4" then
					nSpeed = nSpeed + math.random(4);
				elseif sOptRNDINIT == "d6" then
					nSpeed = nSpeed + math.random(6);
				elseif sOptRNDINIT == "d4x" then
					nSpeed = nSpeed + math.random(4) * 0.25
				elseif sOptRNDINIT == "d6x" then
					nSpeed = nSpeed + math.random(6) * 0.25
				end
			end
		elseif sOptINIT == "on" then
			if sOptRNDINIT == "d4" then
				nSpeed = nSpeed + math.random(4);
			elseif sOptRNDINIT == "d6" then
				nSpeed = nSpeed + math.random(6);
			elseif sOptRNDINIT == "d4x" then
				nSpeed = nSpeed + math.random(4) * 0.25
			elseif sOptRNDINIT == "d6x" then
				nSpeed = nSpeed + math.random(6) * 0.25
			end
		else
			nSpeed = 0;
		end
    end

    DB.setValue(tCustom.nodeCT, "speed", "number", nSpeed);
    DB.setValue(tCustom.nodeCT, "basemove", "string", DB.getValue(tCustom.nodeRecord, "attributes.move", "0"));
    DB.setValue(tCustom.nodeCT, "basedodge", "number", DB.getValue(tCustom.nodeRecord, "combat.dodge", 0));
    DB.setValue(tCustom.nodeCT, "hps", "number", DB.getValue(tCustom.nodeRecord, "attributes.hitpoints", 0));
    DB.setValue(tCustom.nodeCT, "fps", "number", DB.getValue(tCustom.nodeRecord, "attributes.fatiguepoints", 0));

    ActionDamage.updateDamage(tCustom.nodeCT);
    ActionFatigue.updateFatigue(tCustom.nodeCT);
end

function onVehiclePostAdd(tCustom)
	-- Parameter validation
	if not tCustom.nodeRecord or not tCustom.nodeCT then
		return;
	end

    DB.setValue(tCustom.nodeCT, "skip", "number", 0);
    
    -- Setup
    DB.setValue(tCustom.nodeCT, "speed", "number", 0);
    DB.setValue(tCustom.nodeCT, "basemove", "string", DB.getValue(tCustom.nodeRecord, "attributes.move", "0"));
    DB.setValue(tCustom.nodeCT, "basedodge", "number", DB.getValue(tCustom.nodeRecord, "combat.dodge", 0));
    DB.setValue(tCustom.nodeCT, "hps", "number", ManagerGURPS4e.getVehicleHP(tCustom.nodeRecord));
    DB.setValue(tCustom.nodeCT, "fps", "number", 0);
    DB.setValue(tCustom.nodeCT, "attributes.hitpoints", "number", ManagerGURPS4e.getVehicleHP(tCustom.nodeRecord));
    DB.setValue(tCustom.nodeCT, "attributes.fatiguepoints", "number", 0);
    DB.setValue(tCustom.nodeCT, "traits.sizemodifier", "string", tostring(DB.getValue(tCustom.nodeRecord, "sm", "0")));
    DB.setValue(tCustom.nodeCT, "traits.reach", "string", "0");
    DB.setValue(tCustom.nodeCT, "combat.dr", "string", tostring(DB.getValue(tCustom.nodeRecord, "dr", "0")));

    ActionDamage.updateDamage(tCustom.nodeCT);
    ActionFatigue.updateFatigue(tCustom.nodeCT);
end

function updateMoveDodge(nodeActor)
	if not nodeActor then
		return;
	end

	local move = tonumber(string.match(DB.getValue(nodeActor, "basemove", "0"), "%d+") or 0);
	local dodge = DB.getValue(nodeActor, "basedodge", 0);

	DB.setValue(nodeActor, "attributes.move", "string", tostring(move));  
	DB.setValue(nodeActor, "combat.dodge", "number", dodge);  

	if DB.getValue(nodeActor, "attributes.halfmovedodge", 0) == 1 then 
		local halfMove = math.ceil(tonumber(string.match(DB.getValue(nodeActor, "attributes.move", "0"), "%d+") or 0) / 2);
		local halfDodge = math.ceil(DB.getValue(nodeActor, "combat.dodge", 0) / 2);
		DB.setValue(nodeActor, "attributes.move", "string", tostring(halfMove));  
		DB.setValue(nodeActor, "combat.dodge", "number", halfDodge);  
	end
end

-- Reach in grid units from a GURPS reach string: the largest number ("C,1" is 1, "1-3" is 3).
-- Close-combat only ("C") or blank is 1, so the actor still threatens adjacent squares.
function parseReach(vReach)
	local nReach = nil;
	for sNum in tostring(vReach or ""):gmatch("%d+%.?%d*") do
		local n = tonumber(sNum);
		if n and (not nReach or n > nReach) then
			nReach = n;
		end
	end
	return nReach or 1;
end

function getSpaceReachFromActor(rActor)
	local nSpace = GameSystem.getDistanceUnitsPerGrid();
	local nReach = nSpace;

	local nodeActor = ActorManager.getCreatureNode(rActor);
	if nodeActor then
        nSpace = tonumber(ManagerGURPS4e.calcSizeModifierGridUnits(DB.getValue(nodeActor, "traits.sizemodifier", "0")));
        nReach = CombatManagerGURPS4e.parseReach(DB.getValue(nodeActor, "traits.reach", ""));
	end

	return nSpace, nReach;
end

function getSpaceReachFromVehicle(rVehicle)
	local nSpace = GameSystem.getDistanceUnitsPerGrid();
	local nReach = nSpace;

	local nodeActor = ActorManager.getCreatureNode(rVehicle);
	if nodeActor then
        nSpace = tonumber(ManagerGURPS4e.calcSizeModifierGridUnits(DB.getValue(nodeActor, "sm", "0")));
        nReach = 0;
	end

	return nSpace, nReach;
end

--
-- RESET FUNCTIONS
--

function resetCombat()
	local sOptRNDINIT = OptionsManager.getOption("RNDINIT");
	local function resetCombatant(nodeCT)
		if sOptRNDINIT ~= "" then
			DB.setValue(nodeCT, "speed", "number", 0);
		end
		TargetingManager.clearCTTargets(nodeCT);
	end
	CombatManager.callForEachCombatant(resetCombatant);

	CombatManagerGURPS4e.syncTurnOrder(false);
end

function clearExpiringEffects()
	local function checkEffectExpire(nodeEffect)
		if not EffectManagerGURPS4e.isCounterEffect(nodeEffect) then
			if not EffectManager.hasDuration(nodeEffect) or EffectManagerGURPS4e.isNoTickEffect(nodeEffect) then
				return;
			end
		end
		DB.deleteNode(nodeEffect);
	end
	CombatManager.callForEachCombatantEffect(checkEffectExpire);
end

--
-- INIT FUNCTIONS
--

function rollInit(sType)
	CombatManagerGURPS4e.rollTypeInit(sType, CombatManagerGURPS4e.rollEntryInit);
end
function rollEntryInit(nodeEntry)
	CombatManagerGURPS4e.rollStandardEntryInit(CombatManagerGURPS4e.getEntryInitRecord(nodeEntry));
end
function getEntryInitRecord(nodeEntry)
	if not nodeEntry then
		return nil;
	end

	local tInit = { nodeEntry = nodeEntry };
	tInit.nBasicSpeed = ManagerGURPS4e.getBasicSpeed(nodeEntry);
	tInit.nBonus = 0;
    tInit.fnRollRandom = CombatManagerGURPS4e.rollRandomInit;

	return tInit;
end
function rollRandomInit(tInit)
	local tSuffix = {};

	local sOptRNDINIT = OptionsManager.getOption("RNDINIT");

	local nInitResult = 0;
	if sOptRNDINIT == "d4" or sOptRNDINIT == "d4x" then
		nInitResult = math.random(4);
	elseif sOptRNDINIT == "d6" or sOptRNDINIT == "d6x" then
		nInitResult = math.random(6);
	end

	-- The combatant's INIT effects apply as they do to an initiative roll from the sheet. With random
	-- initiative off there is no roll, and turn order stays Basic Speed.
	local nMod, sHalving = 0, nil;
	if nInitResult > 0 then
		nMod, sHalving = ActionInitiative.getInitEffects(ActorManager.resolveActor(tInit.nodeEntry));
	end
	tInit.nBonus = ActionInitiative.getInitBonus(nInitResult, nMod, sHalving);

	if nMod ~= 0 then
		table.insert(tSuffix, EffectManager.buildEffectOutput(nMod));
	end
	if sHalving then
		table.insert(tSuffix, ActionsManagerGURPS4e.HALVED_DICE_TEXT);
	end
	table.insert(tSuffix, string.format("[ %+g ]", tInit.nBonus));
	tInit.sSuffix = table.concat(tSuffix, " ");

	return nInitResult;
end

-- Override the default rollTypeInit function to support the GURPS4e system
function rollTypeInit(sType, fRollCombatantEntryInit, ...)
	local tCombatantNodesToRoll = {};

	-- Calculate which combatants to roll initiative for
	for _,nodeCT in pairs(CombatManager.getCombatantNodes()) do
		local bRoll = true;
		if sType then
			local rActor = ActorManager.resolveActor(nodeCT);
			if sType == "pc" then
				if not ActorManager.isPC(rActor) then
					bRoll = false;
				end
			elseif not ActorManager.isRecordType(rActor, sType) then
				bRoll = false;
			end
		end
		if bRoll then
			table.insert(tCombatantNodesToRoll, nodeCT);
		end
	end

	-- Reset all entries to default "empty" value for initiative
	-- Must reset all before rolling to support initiative grouping
	for _,nodeCT in ipairs(tCombatantNodesToRoll) do
		DB.setValue(nodeCT, "speed", "number", -10000);
	end
	-- Then, roll all initiatives
	for _,nodeCT in ipairs(tCombatantNodesToRoll) do
		fRollCombatantEntryInit(nodeCT, ...);
	end
end
function rollStandardEntryInit(tInit)
	if not tInit or not tInit.nodeEntry then
		return;
	end
	
	-- For PCs, we always roll unique initiative
	local rActor = ActorManager.resolveActor(tInit.nodeEntry);
	if ActorManager.isPC(rActor) then
		local nodeActor = ActorManager.getCreatureNode(rActor);
		tInit.nBasicSpeed = ManagerGURPS4e.getBasicSpeed(nodeActor);
		CombatManagerGURPS4e.helperRollEntryInit(tInit);
		return;
	end
	
	-- For NPCs, if NPC init option is not group, then roll unique initiative
	local sOptINIT = OptionsManager.getOption("INIT");
	if sOptINIT ~= "group" then
		CombatManagerGURPS4e.helperRollEntryInit(tInit);
		return;
	end

	-- For NPCs with group option enabled
	
	-- Get the entry's database node name and creature name
	local sStripName = CombatManager.stripCreatureNumber(DB.getValue(tInit.nodeEntry, "name", ""));
	if sStripName == "" then
		CombatManagerGURPS4e.helperRollEntryInit(tInit);
		return;
	end
		
	-- Iterate through list looking for other creatures with same name
	tInit.nInitMatch = nil;
	local sEntryFaction = DB.getValue(tInit.nodeEntry, "friendfoe", "");
	for _,nodeCT in pairs(CombatManager.getCombatantNodes()) do
		if DB.getName(nodeCT) ~= DB.getName(tInit.nodeEntry) then
			if DB.getValue(nodeCT, "friendfoe", "") == sEntryFaction then
				local sTemp = CombatManager.stripCreatureNumber(DB.getValue(nodeCT, "name", ""));
				if sTemp == sStripName then
					local nChildInit = DB.getValue(nodeCT, "speed", 0);
					if nChildInit ~= -10000 then
						tInit.nInitMatch = nChildInit;
					end
				end
			end
		end
	end
	
	-- If we found similar creatures, then match the initiative of the last one found; otherwise, roll
	CombatManagerGURPS4e.helperRollEntryInit(tInit);
end
function helperRollEntryInit(tInit)
	if not tInit or not tInit.nodeEntry then
		return;
	end
	if tInit.nInitMatch then
		DB.setValue(tInit.nodeEntry, "speed", "number", tInit.nInitMatch);
		return;
	end

	tInit.nTotal = CombatManager.helperRollRandomInit(tInit);
	DB.setValue(tInit.nodeEntry, "speed", "number", tInit.nBasicSpeed + tInit.nBonus);

	local rMessage = {
		font = "systemfont",
		icon = "portrait_gm_token",
		type = "init",
		text = string.format("%s: [INIT]", DB.getValue(tInit.nodeEntry, "name", "")),
		diemodifier = tInit.nTotal,
		diceskipexpr = true,
		secret = true,
	};
	if (tInit.sSuffix or "") ~= "" then
		rMessage.text = string.format("%s %s", rMessage.text, tInit.sSuffix);
	end
	Comm.addChatMessage(rMessage);
end
