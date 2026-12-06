--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local INIT_NOT_ROLLED = -10000;

-- Grid units for SM +1 to +10
local _tSizeGridUnits = { 2, 3, 5, 7, 10, 15, 20, 30, 50, 70 };
local MAX_SIZE_GRID_UNITS = 100;

-- Vehicle fields copied to where the rules read them on an NPC
local _tVehicleCopies = { sm = "traits.sizemodifier", dr = "combat.dr" };

local _tSortKeyFields = { "speed", "attributes.dexterity", "friendfoe", "name" };
local _bSyncing = false;
local _sSortOptCTSI = nil;
local _fnActorStartTurn;
local _fnActorEndTurn;

function onInit()
	CombatManager.setCustomSort(CombatManagerGURPS4e.sortfuncGURPS);
	CombatManager.setCustomCombatReset(CombatManagerGURPS4e.resetCombat);
	CombatManager.isActorToSkipTurn = CombatManagerGURPS4e.isActorToSkipTurn;

	_fnActorStartTurn = GameManager.getFunction("onActorStartTurn");
	_fnActorEndTurn = GameManager.getFunction("onActorEndTurn");
	GameManager.setFunction("onActorStartTurn", CombatManagerGURPS4e.onActorStartTurn);
	GameManager.setFunction("onActorEndTurn", CombatManagerGURPS4e.onActorEndTurn);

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
	CombatManagerGURPS4e.initVehicleSync();
end

function onTabletopInit()
	CombatManagerGURPS4e.syncTurnOrder(true);
	if Session.IsHost then
		OptionsManager.registerCallback("RNDINIT", CombatManagerGURPS4e.onRandomInitOptionChanged);
	end
end

function onActorStartTurn(rActor)
	if _fnActorStartTurn then
		_fnActorStartTurn(rActor);
	end
	EffectManagerGURPS4e.onActorStartTurn(rActor);
	ActionInjuryRoll.onActorStartTurn(rActor);
end

function onActorEndTurn(rActor)
	if _fnActorEndTurn then
		_fnActorEndTurn(rActor);
	end
	EffectManagerGURPS4e.onActorEndTurn(rActor);
	ActionInjuryRoll.onActorEndTurn(rActor);
end

--
-- Size and reach
--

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

function getSizeGridUnits(vSizeModifier)
	local nSizeModifier = tonumber(vSizeModifier) or 0;
	if nSizeModifier <= 0 then
		return 1;
	end
	return _tSizeGridUnits[nSizeModifier] or MAX_SIZE_GRID_UNITS;
end

-- The largest number ("C,1" is 1, "1-3" is 3); "C" or blank is 0
function parseReach(vReach)
	local nReach = nil;
	for sNumber in tostring(vReach or ""):gmatch("%d+%.?%d*") do
		nReach = math.max(nReach or 0, tonumber(sNumber));
	end
	return nReach or 0;
end

function getSpaceReachFromActor(rActor)
	local nodeActor = ActorManager.getCreatureNode(rActor);
	if not nodeActor then
		return GameSystem.getDistanceUnitsPerGrid(), GameSystem.getDistanceUnitsPerGrid();
	end
	return CombatManagerGURPS4e.getSizeGridUnits(DB.getValue(nodeActor, "traits.sizemodifier", "0")),
			CombatManagerGURPS4e.parseReach(DB.getValue(nodeActor, "traits.reach", ""));
end

function getSpaceReachFromVehicle(rVehicle)
	local nodeVehicle = ActorManager.getCreatureNode(rVehicle);
	if not nodeVehicle then
		return GameSystem.getDistanceUnitsPerGrid(), GameSystem.getDistanceUnitsPerGrid();
	end
	return CombatManagerGURPS4e.getSizeGridUnits(DB.getValue(nodeVehicle, "sm", "0")), 0;
end

--
-- Vehicles
--

function initVehicleSync()
	if not Session.IsHost then
		return;
	end
	for _,sField in ipairs({ "sthp", "sm", "dr" }) do
		CombatManager.addAllCombatantFieldChangeHandler(sField, "onUpdate", CombatManagerGURPS4e.onVehicleFieldChanged);
	end
end

function onVehicleFieldChanged(nodeField)
	local nodeCT = DB.getParent(nodeField);
	if not ActorManager.isRecordType(nodeCT, "vehicle") then
		return;
	end
	local sField = DB.getName(nodeField);
	if sField == "sthp" then
		DB.setValue(nodeCT, "attributes.hitpoints", "number", CombatManagerGURPS4e.getVehicleHP(nodeCT));
	else
		DB.setValue(nodeCT, _tVehicleCopies[sField], "string", tostring(DB.getValue(nodeField) or ""));
	end
end

-- "ST/HP" is one number for both, or two
function getVehicleHP(nodeVehicle)
	if not nodeVehicle then
		return 0;
	end
	local sST, sHP = tostring(DB.getValue(nodeVehicle, "sthp", "0/0")):match("^%s*(%d+)[%s\\/|,]*(%d*)");
	return tonumber(sHP) or tonumber(sST) or 0;
end

--
-- Turn order: Basic Speed, then DX, friends first
--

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

local function withTurnOrderSyncPaused(fnUpdate, ...)
	local bWasSyncing = _bSyncing;
	_bSyncing = true;
	local bOK, sError = pcall(fnUpdate, ...);
	_bSyncing = bWasSyncing;
	if not bOK then
		_sSortOptCTSI = nil;
		error(sError, 0);
	end
end

function syncTurnOrder(bForce)
	if Session.IsHost and not _bSyncing then
		withTurnOrderSyncPaused(CombatManagerGURPS4e.syncTurnOrderMain, bForce);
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
		CharManager.setValueIfChanged(nodeCT, "initresult", "number", nPosition);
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

local function isInitShown(sFaction, sOptCTSI)
	return Session.IsHost or (sOptCTSI == "on") or ((sOptCTSI == "friend") and (sFaction == "friend"));
end

function sortfuncGURPS(node1, node2)
	local sOptCTSI = _sSortOptCTSI or OptionsManager.getOption("CTSI");
	local sFaction1 = DB.getValue(node1, "friendfoe", "");
	local sFaction2 = DB.getValue(node2, "friendfoe", "");

	local bShowInit1 = isInitShown(sFaction1, sOptCTSI);
	local bShowInit2 = isInitShown(sFaction2, sOptCTSI);
	if bShowInit1 ~= bShowInit2 then
		return bShowInit1;
	end

	if bShowInit1 then
		local nSpeed1 = DB.getValue(node1, "speed", 0);
		local nSpeed2 = DB.getValue(node2, "speed", 0);
		if nSpeed1 ~= nSpeed2 then
			return nSpeed1 > nSpeed2;
		end

		local nDX1 = DB.getValue(node1, "attributes.dexterity", 0);
		local nDX2 = DB.getValue(node2, "attributes.dexterity", 0);
		if nDX1 ~= nDX2 then
			return nDX1 > nDX2;
		end
	end

	local bFriend1 = (sFaction1 == "friend");
	if bFriend1 ~= (sFaction2 == "friend") then
		return bFriend1;
	end

	local sName1 = DB.getValue(node1, "name", "");
	local sName2 = DB.getValue(node2, "name", "");
	if sName1 ~= sName2 then
		return sName1 < sName2;
	end
	return DB.getPath(node1) < DB.getPath(node2);
end

--
-- Turns
--

function onPreCombatantDelete(nodeCT)
	if ActorManagerGURPS4e.isDyingOrDead(nodeCT) then
		ImageDeathMarkerManager.addMarker(nodeCT);
	end
end

function isCTSkipped(vEntry)
	return (DB.getValue(vEntry, "skip", 0) ~= 0);
end

-- Replaces CombatManager.isActorToSkipTurn: adds the CT's own skip flag; "Turn: Skip dead non-ally" goes by isDyingOrDead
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
	if OptionsManager.isOption("CTSD", "on") and ActorManagerGURPS4e.isDyingOrDead(rActor) then
		return true;
	end
	return OptionsManager.isOption("CTSH", "on") and CombatManager.isCTHidden(nodeEntry);
end

function resetCombat()
	local bRandomInit = (OptionsManager.getOption("RNDINIT") ~= "");
	withTurnOrderSyncPaused(CombatManager.callForEachCombatant, function(nodeCT)
		if bRandomInit then
			DB.setValue(nodeCT, "speed", "number", 0);
		end
		TargetingManager.clearCTTargets(nodeCT);
	end);
	CombatManagerGURPS4e.syncTurnOrder(false);
end

function clearExpiringEffects()
	CombatManager.callForEachCombatantEffect(function(nodeEffect)
		if EffectManagerGURPS4e.isCounterEffect(nodeEffect)
				or (EffectManager.hasDuration(nodeEffect) and not EffectManagerGURPS4e.isNoTickEffect(nodeEffect)) then
			DB.deleteNode(nodeEffect);
		end
	end);
end

--
-- Combatants added to the tracker
--

function onPCPostAdd(tCustom)
	if not tCustom.nodeRecord or not tCustom.nodeCT then
		return;
	end

	local bRandomInit = (OptionsManager.getOption("RNDINIT") ~= "");
	DB.setValue(tCustom.nodeCT, "skip", "number", 0);
	DB.setValue(tCustom.nodeCT, "speed", "number", bRandomInit and 0 or ActorManagerGURPS4e.getBasicSpeed(tCustom.nodeRecord));
	DB.setValue(tCustom.nodeCT, "hps", "number", DB.getValue(tCustom.nodeRecord, "attributes.hps", 0));
	DB.setValue(tCustom.nodeCT, "fps", "number", DB.getValue(tCustom.nodeRecord, "attributes.fps", 0));

	InjuryManagerGURPS4e.updatePools(tCustom.nodeCT);
end

-- With random initiative, a new NPC joins its group, rolls, or waits for the next roll, as the INIT option says
local function getNewNPCSpeed(tCustom)
	local nSpeed = ActorManagerGURPS4e.getBasicSpeed(tCustom.nodeRecord);
	if OptionsManager.getOption("RNDINIT") == "" then
		return nSpeed;
	end

	local sOptINIT = OptionsManager.getOption("INIT");
	if (sOptINIT == "group") and tCustom.nodeCTLastMatch then
		return DB.getValue(tCustom.nodeCTLastMatch, "speed", 0);
	elseif (sOptINIT == "group") or (sOptINIT == "on") then
		return nSpeed + ActionInitiative.getInitBonus(ActionInitiative.rollInitDie());
	end
	return 0;
end

function onNPCPostAdd(tCustom)
	if not tCustom.nodeRecord or not tCustom.nodeCT then
		return;
	end

	DB.setValue(tCustom.nodeCT, "skip", "number", 0);
	DB.setValue(tCustom.nodeCT, "speed", "number", getNewNPCSpeed(tCustom));
	DB.setValue(tCustom.nodeCT, "basemove", "string", DB.getValue(tCustom.nodeRecord, "attributes.move", "0"));
	DB.setValue(tCustom.nodeCT, "hps", "number", DB.getValue(tCustom.nodeRecord, "attributes.hitpoints", 0));
	DB.setValue(tCustom.nodeCT, "fps", "number", DB.getValue(tCustom.nodeRecord, "attributes.fatiguepoints", 0));

	InjuryManagerGURPS4e.updatePools(tCustom.nodeCT);
end

function onVehiclePostAdd(tCustom)
	if not tCustom.nodeRecord or not tCustom.nodeCT then
		return;
	end

	local nHP = CombatManagerGURPS4e.getVehicleHP(tCustom.nodeRecord);
	DB.setValue(tCustom.nodeCT, "skip", "number", 0);
	DB.setValue(tCustom.nodeCT, "speed", "number", 0);
	DB.setValue(tCustom.nodeCT, "basemove", "string", tostring(DB.getValue(tCustom.nodeRecord, "move", "")));
	DB.setValue(tCustom.nodeCT, "hps", "number", nHP);
	DB.setValue(tCustom.nodeCT, "fps", "number", 0);
	DB.setValue(tCustom.nodeCT, "attributes.hitpoints", "number", nHP);
	DB.setValue(tCustom.nodeCT, "attributes.fatiguepoints", "number", 0);
	DB.setValue(tCustom.nodeCT, "traits.sizemodifier", "string", tostring(DB.getValue(tCustom.nodeRecord, "sm", "0")));
	DB.setValue(tCustom.nodeCT, "traits.reach", "string", "0");
	DB.setValue(tCustom.nodeCT, "combat.dr", "string", tostring(DB.getValue(tCustom.nodeRecord, "dr", "0")));

	InjuryManagerGURPS4e.updatePools(tCustom.nodeCT);
end

-- Without MOVE effects the Move stays as written ("6 (12 flying)")
function updateMove(nodeActor)
	if not nodeActor then
		return;
	end
	local sBase = DB.getValue(nodeActor, "basemove", "0");
	local sMove, bEffects = EffectManagerGURPS4e.getEffectMove(ActorManager.resolveActor(nodeActor), string.match(sBase, "%d+") or "0");
	DB.setValue(nodeActor, "attributes.move", "string", bEffects and sMove or sBase);
end

--
-- Initiative: Basic Speed plus a random bonus when the RNDINIT option is on
--

function onRandomInitOptionChanged()
	if not Session.IsHost or (OptionsManager.getOption("RNDINIT") ~= "") then
		return;
	end
	CombatManager.callForEachCombatant(function(nodeCT)
		DB.setValue(nodeCT, "speed", "number", ActorManagerGURPS4e.getCombatantBasicSpeed(nodeCT));
	end);
end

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
	return {
		nodeEntry = nodeEntry,
		nBasicSpeed = ActorManagerGURPS4e.getCombatantBasicSpeed(nodeEntry),
		nBonus = 0,
		fnRollRandom = CombatManagerGURPS4e.rollRandomInit,
	};
end

-- INIT effects apply as they do to an initiative roll from the sheet
function rollRandomInit(tInit)
	local nDie = ActionInitiative.rollInitDie();
	local rInitRoll = { nMod = 0, sDesc = "" };
	if nDie > 0 then
		rInitRoll = ActionInitiative.getInitEffects(ActorManager.resolveActor(tInit.nodeEntry));
	end
	tInit.nBonus = ActionInitiative.getInitBonus(nDie, rInitRoll.nMod or 0, rInitRoll);

	local tSuffix = {};
	local sEffectsNote = StringManager.trim(rInitRoll.sDesc or "");
	if sEffectsNote ~= "" then
		table.insert(tSuffix, sEffectsNote);
	end
	table.insert(tSuffix, string.format("[ %+g ]", tInit.nBonus));
	tInit.sSuffix = table.concat(tSuffix, " ");

	return nDie;
end

local function isInitType(nodeCT, sType)
	if not sType then
		return true;
	end
	local rActor = ActorManager.resolveActor(nodeCT);
	if sType == "pc" then
		return ActorManager.isPC(rActor);
	end
	return ActorManager.isRecordType(rActor, sType);
end

function rollTypeInit(sType, fnRollEntryInit, ...)
	local tNodesToRoll = {};
	for _,nodeCT in pairs(CombatManager.getCombatantNodes()) do
		if isInitType(nodeCT, sType) then
			table.insert(tNodesToRoll, nodeCT);
		end
	end

	withTurnOrderSyncPaused(function(...)
		-- Reset all before rolling so group initiative only reuses results from this batch.
		for _,nodeCT in ipairs(tNodesToRoll) do
			DB.setValue(nodeCT, "speed", "number", INIT_NOT_ROLLED);
		end
		for _,nodeCT in ipairs(tNodesToRoll) do
			fnRollEntryInit(nodeCT, ...);
		end
	end, ...);
	CombatManagerGURPS4e.syncTurnOrder(false);
end

-- The initiative already rolled by a combatant of the same name and faction
local function getGroupInit(nodeEntry)
	local sGroupName = CombatManager.stripCreatureNumber(DB.getValue(nodeEntry, "name", ""));
	if sGroupName == "" then
		return nil;
	end

	local nGroupInit = nil;
	local sFaction = DB.getValue(nodeEntry, "friendfoe", "");
	for _,nodeCT in pairs(CombatManager.getCombatantNodes()) do
		if (DB.getName(nodeCT) ~= DB.getName(nodeEntry))
				and (DB.getValue(nodeCT, "friendfoe", "") == sFaction)
				and (CombatManager.stripCreatureNumber(DB.getValue(nodeCT, "name", "")) == sGroupName) then
			local nInit = DB.getValue(nodeCT, "speed", 0);
			if nInit ~= INIT_NOT_ROLLED then
				nGroupInit = nInit;
			end
		end
	end
	return nGroupInit;
end

-- PCs always roll their own initiative; NPCs share one when the INIT option is "group"
function rollStandardEntryInit(tInit)
	if not tInit or not tInit.nodeEntry then
		return;
	end

	if not ActorManager.isPC(ActorManager.resolveActor(tInit.nodeEntry)) and (OptionsManager.getOption("INIT") == "group") then
		tInit.nInitMatch = getGroupInit(tInit.nodeEntry);
	end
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
