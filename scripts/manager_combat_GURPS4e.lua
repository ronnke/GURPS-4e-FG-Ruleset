--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local MAX_SIZE_GRID_UNITS = 100;
local MAX_RELATIVE_SIZE_BONUS = 4;

local _tSizeGridUnits = { 2, 3, 5, 7, 10, 15, 20, 30, 50, 70 };
local _tVehicleCopies = { sm = "traits.sizemodifier", dr = "combat.dr" };
local _tSortKeyFields = { "speed", "attributes.dexterity", "friendfoe", "name" };
local _tCharSortKeyFields = { ["attributes.dexterity"] = true, ["name"] = true };

local _bSyncing = false;
local _tPositions = {};

local _fnIsActorToSkipTurn;

function onInit()
	CombatManager.setCustomSort(CombatManagerGURPS4e.sortfuncGURPS);
	CombatManager.setCustomCombatReset(CombatManagerGURPS4e.resetCombat);
	_fnIsActorToSkipTurn = CombatManager.isActorToSkipTurn;
	CombatManager.isActorToSkipTurn = CombatManagerGURPS4e.isActorToSkipTurn;

	GameManager.setFunction("onActorStartTurn", CombatManagerGURPS4e.onActorStartTurn);
	GameManager.setFunction("onActorEndTurn", CombatManagerGURPS4e.onActorEndTurn);

	CombatRecordManager.addStandardVehicleCombatRecordType();

	ActorCommonManager.setRecordTypeSpaceReachCallback("charsheet", CombatManagerGURPS4e.getSpaceReachFromActor);
	ActorCommonManager.setRecordTypeSpaceReachCallback("npc", CombatManagerGURPS4e.getSpaceReachFromActor);
	ActorCommonManager.setRecordTypeSpaceReachCallback("vehicle", CombatManagerGURPS4e.getSpaceReachFromVehicle);

	CombatRecordManager.setRecordTypePostAddCallback("charsheet", CombatManagerGURPS4e.onPCPostAdd);
	CombatRecordManager.setRecordTypePostAddCallback("npc", CombatManagerGURPS4e.onNPCPostAdd);
	CombatRecordManager.setRecordTypePostAddCallback("vehicle", CombatManagerGURPS4e.onVehiclePostAdd);
	RecordManager.setRecordAddCallback("npc", CombatManagerGURPS4e.onNPCRecordAdd);
	RecordManager.setRecordAddCallback("vehicle", CombatManagerGURPS4e.onVehicleRecordAdd);

	CombatManagerGURPS4e.initTurnOrderSync();
	CombatManagerGURPS4e.initSizeSync();
	CombatManagerGURPS4e.initVehicleSync();
end

function onTabletopInit()
	CombatManagerGURPS4e.syncTurnOrder(true);
	if Session.IsHost then
		-- It searches every effect for each combatant that moves
		CombatManager.removeCombatantFieldChangeHandler("initresult", "onUpdate", ActorEffectManager.onInitResultUpdate);
		CombatManager.addCombatantFieldChangeHandler("initresult", "onUpdate", CombatManagerGURPS4e.onInitResultUpdate);
		for _,nodeCT in pairs(CombatManager.getCombatantNodes()) do
			local sClass = DB.getValue(nodeCT, "link", "", "");
			if (sClass == "npc" or sClass == "vehicle") and DB.getValue(nodeCT, "isidentified", 0) == 0
					and DB.getValue(nodeCT, "nonid_name", "") == "" then
				DB.setValue(nodeCT, "nonid_name", "string", Interface.getString("library_recordtype_empty_nonid_" .. sClass));
			end
		end
		OptionsManager.registerCallback("RNDINIT", CombatManagerGURPS4e.onRandomInitOptionChanged);
	end
end

function onActorStartTurn(rActor)
	EffectDurationManager.onActorStartTurn(rActor);
	ConsciousnessManager.onActorStartTurn(rActor);
end

function onActorEndTurn(rActor)
	EffectDurationManager.onActorEndTurn(rActor);
	ActionInjury.onActorEndTurn(rActor);
	DefenseQueueManager.closeHiddenAttacks();
end

function setHealthHandlers(fnHandler, nodeCT, fnHP, fnFP)
	for _,sField in ipairs({ "injury", "hps", "attributes.hitpoints" }) do
		fnHandler(DB.getPath(nodeCT, sField), "onUpdate", fnHP);
	end
	for _,sField in ipairs({ "fatigue", "fps", "attributes.fatiguepoints" }) do
		fnHandler(DB.getPath(nodeCT, sField), "onUpdate", fnFP);
	end
end

--
-- Size and reach
--

function initSizeSync()
	if not Session.IsHost then
		return;
	end
	for _,sField in ipairs({ "traits.sizemodifier", "traits.reach" }) do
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
	local nSizeModifier = StringManagerGURPS4e.toNumber(vSizeModifier, 0);
	if nSizeModifier <= 0 then
		return 1;
	end
	return _tSizeGridUnits[nSizeModifier] or MAX_SIZE_GRID_UNITS;
end

local function getActorSizeModifier(rActor)
	local nodeActor = ActorManager.getCreatureNode(rActor);
	return nodeActor and StringManagerGURPS4e.toNumber(DB.getValue(nodeActor, "traits.sizemodifier", ""), 0) or 0;
end

function getAttackSizeModifier(rSource, rTarget, sAttackType)
	if not rTarget or OptionsManager.isOption("TARGETSM", "off") then
		return 0;
	end
	local nTargetSizeModifier = getActorSizeModifier(rTarget);
	if not OptionsManager.isOption("TARGETSM", "relative") or (sAttackType ~= "melee") then
		return nTargetSizeModifier;
	end
	return math.min(nTargetSizeModifier - getActorSizeModifier(rSource), MAX_RELATIVE_SIZE_BONUS);
end

local function parseReach(vReach)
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
			parseReach(DB.getValue(nodeActor, "traits.reach", ""));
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
		CharManager.setValueIfChanged(nodeCT, "attributes.hitpoints", "number", CombatManagerGURPS4e.getVehicleHP(nodeCT));
	else
		CharManager.setValueIfChanged(nodeCT, _tVehicleCopies[sField], "string", tostring(DB.getValue(nodeField) or ""));
	end
end

local function readVehicleSTHP(nodeVehicle)
	local sSTHP = StringManagerGURPS4e.removeThousandsSeparators(tostring(DB.getValue(nodeVehicle, "sthp", "0/0")));
	local sST, sHP = sSTHP:match("^%s*(%d+)[%s\\/|,]*(%d*)");
	local nST = tonumber(sST) or 0;
	local bUnpowered = sSTHP:find("†", 1, true);
	return bUnpowered and 0 or nST, tonumber(sHP) or nST;
end

-- An unpowered vehicle, marked with a dagger, has no ST (B462)
function getVehicleST(nodeVehicle)
	return (readVehicleSTHP(nodeVehicle));
end

function getVehicleHP(nodeVehicle)
	if not nodeVehicle then
		return 0;
	end
	local _, nHP = readVehicleSTHP(nodeVehicle);
	return nHP;
end

--
-- Turn order
--

function initTurnOrderSync()
	EffectManager.setInitAscending(true);

	if not Session.IsHost then
		return;
	end

	for _,sField in ipairs(_tSortKeyFields) do
		CombatManager.addAllCombatantFieldChangeHandler(sField, "onUpdate", CombatManagerGURPS4e.onSortKeyChanged);
	end
	for sField in pairs(_tCharSortKeyFields) do
		DB.addHandler("charsheet.*." .. sField, "onUpdate", CombatManagerGURPS4e.onSortKeyChanged);
	end
	DB.addHandler(CombatManager.CT_LIST, "onChildAdded", CombatManagerGURPS4e.onSortKeyChanged);
	DB.addHandler(CombatManager.CT_LIST, "onChildDeleted", CombatManagerGURPS4e.onSortKeyChanged);

	CombatManager.addAllCombatantEffectFieldChangeHandler("duration", "onUpdate", CombatManagerGURPS4e.onCombatantEffectDurationChanged);
	CombatManager.addAllCombatantEffectFieldChangeHandler("initsource", "onUpdate", CombatManagerGURPS4e.onEffectInitSourceChanged);
	CombatManager.addAllEffectFieldChangeHandler("initsource", "onUpdate", CombatManagerGURPS4e.onEffectInitSourceChanged);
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

function onEffectInitSourceChanged(nodeField)
	local nodeEffect = DB.getParent(nodeField);
	local nodeActive = CombatManager.getActiveCT();
	if nodeActive and (DB.getValue(nodeField) == "turn") then
		EffectVarManager.setEffectVarToNode(nodeEffect, "nInit", DB.getValue(nodeActive, "initresult", 0));
	else
		CombatManagerGURPS4e.updateEffectInit(nodeEffect, DB.getChild(nodeEffect, "..."));
	end
end

local function withTurnOrderSyncPaused(fnUpdate, ...)
	local bWasSyncing = _bSyncing;
	_bSyncing = true;
	local bOK, sError = pcall(fnUpdate, ...);
	_bSyncing = bWasSyncing;
	if not bOK then
		error(sError, 0);
	end
end

function syncTurnOrder(bForce)
	if Session.IsHost and not _bSyncing then
		withTurnOrderSyncPaused(CombatManagerGURPS4e.syncTurnOrderMain, bForce);
	end
end

function onInitResultUpdate(nodeField)
	if not _bSyncing then
		ActorEffectManager.onInitResultUpdate(nodeField);
	end
end

-- An effect with a duration follows the combatant whose turn it counts on, any other effect its place in the turn order
local function moveEffects(tNewPositions, tMoved)
	local function moveEffect(nodeEffect, nodeCT)
		local sInitSource = EffectVarManager.getEffectVarFromNode(nodeEffect, "sInitSource", "");
		local nPosition;
		if (sInitSource == "turn") or not EffectManager.hasDuration(nodeEffect) then
			nPosition = tMoved[EffectVarManager.getEffectVarFromNode(nodeEffect, "nInit", 0)];
		else
			local rSource = (sInitSource == "") and EffectManager.getSourceActor(nodeEffect);
			nPosition = tNewPositions[rSource and ActorManager.getCTNodeName(rSource) or nodeCT and DB.getPath(nodeCT) or ""];
		end
		if nPosition then
			EffectVarManager.setEffectVarToNode(nodeEffect, "nInit", nPosition);
		end
	end
	CombatManager.callForEachCombatantEffect(moveEffect);
	CombatManager.callForEachGlobalEffect(moveEffect);
end

-- A character's own fields are copied to the tracker entry only while the tracker window is open
local function getSortKey(nodeCT, sField, vDefault)
	if _tCharSortKeyFields[sField] then
		local sClass, sRecord = DB.getValue(nodeCT, "link", "", "");
		local nodeChar = (sClass == "charsheet") and DB.findNode(sRecord);
		if nodeChar then
			return DB.getValue(nodeChar, sField, vDefault);
		end
	end
	return DB.getValue(nodeCT, sField, vDefault);
end

function syncTurnOrderMain(bForce)
	local tEntries, tKeys = {}, {};
	for _,nodeCT in pairs(CombatManager.getCombatantNodes()) do
		table.insert(tEntries, nodeCT);
		tKeys[nodeCT] = {};
	end
	local function getKey(node, sField, vDefault)
		local t = tKeys[node];
		if t[sField] == nil then
			t[sField] = getSortKey(node, sField, vDefault);
		end
		return t[sField];
	end
	table.sort(tEntries, function(a, b) return CombatManagerGURPS4e.sortfuncGURPS(a, b, getKey); end);
	-- A copied combatant has the original's position in the database, which only counts when the campaign loads
	local tMoved, tPositions, tNewPositions = {}, {}, {};
	for nPosition,nodeCT in ipairs(tEntries) do
		local sPath = DB.getPath(nodeCT);
		local nPrevious = bForce and DB.getValue(nodeCT, "initresult", 0) or _tPositions[sPath] or 0;
		if (nPrevious > 0) and (nPrevious ~= nPosition) then
			tMoved[nPrevious] = nPosition;
		end
		tPositions[sPath] = nPosition;
		if DB.getValue(nodeCT, "initresult", 0) ~= nPosition then
			tNewPositions[sPath] = nPosition;
			DB.setValue(nodeCT, "initresult", "number", nPosition);
		end
	end
	_tPositions = tPositions;
	if next(tNewPositions) or next(tMoved) then
		moveEffects(tNewPositions, tMoved);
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

local function isRandomInit()
	return OptionsManager.getOption("RNDINIT") ~= "";
end

local function isInitShown(sFaction, sOptCTSI)
	return Session.IsHost or (sOptCTSI == "on") or ((sOptCTSI == "friend") and (sFaction == "friend"));
end

function sortfuncGURPS(node1, node2, getKey)
	if Session.IsHost and not getKey then
		local nPosition1 = DB.getValue(node1, "initresult", 0);
		local nPosition2 = DB.getValue(node2, "initresult", 0);
		if nPosition1 ~= nPosition2 then
			return nPosition1 < nPosition2;
		end
	end

	getKey = getKey or getSortKey;
	local sOptCTSI = not Session.IsHost and OptionsManager.getOption("CTSI");
	local sFaction1 = getKey(node1, "friendfoe", "");
	local sFaction2 = getKey(node2, "friendfoe", "");

	local bShowInit1 = isInitShown(sFaction1, sOptCTSI);
	local bShowInit2 = isInitShown(sFaction2, sOptCTSI);
	if bShowInit1 ~= bShowInit2 then
		return bShowInit1;
	end

	if bShowInit1 then
		local nSpeed1 = getKey(node1, "speed", 0);
		local nSpeed2 = getKey(node2, "speed", 0);
		if nSpeed1 ~= nSpeed2 then
			return nSpeed1 > nSpeed2;
		end

		local nDX1 = getKey(node1, "attributes.dexterity", 0);
		local nDX2 = getKey(node2, "attributes.dexterity", 0);
		if nDX1 ~= nDX2 then
			return nDX1 > nDX2;
		end
	end

	local bFriend1 = (sFaction1 == "friend");
	if bFriend1 ~= (sFaction2 == "friend") then
		return bFriend1;
	end

	local sName1 = getKey(node1, "name", "");
	local sName2 = getKey(node2, "name", "");
	if sName1 ~= sName2 then
		return sName1 < sName2;
	end
	return DB.getPath(node1) < DB.getPath(node2);
end

--
-- Turns
--

local function isCTSkipped(vEntry)
	return (DB.getValue(vEntry, "skip", 0) ~= 0);
end

-- Extends CombatManager.isActorToSkipTurn
function isActorToSkipTurn(nodeEntry)
	return isCTSkipped(nodeEntry) or _fnIsActorToSkipTurn(nodeEntry);
end

local function getResetSpeed(nodeCT)
	if isRandomInit() then
		return 0;
	end
	local nBasicSpeed = ActorManagerGURPS4e.getCombatantBasicSpeed(nodeCT);
	return (nBasicSpeed > 0) and nBasicSpeed or DB.getValue(nodeCT, "speed", 0);
end

function resetCombat()
	withTurnOrderSyncPaused(CombatManager.callForEachCombatant, function(nodeCT)
		CharManager.setValueIfChanged(nodeCT, "speed", "number", getResetSpeed(nodeCT));
		TargetingManager.clearCTTargets(nodeCT);
	end);
	CombatManagerGURPS4e.syncTurnOrder(false);
	DefenseQueueManager.closeHiddenAttacks();
end

function clearExpiringEffects()
	ConsciousnessManager.applyForcedPostureChange(CombatManager.callForEachCombatantEffect, function(nodeEffect)
		if EffectDurationManager.isCounterEffect(nodeEffect)
				or (EffectManager.hasDuration(nodeEffect) and not EffectDurationManager.isNoTickEffect(nodeEffect)) then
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

	DB.setValue(tCustom.nodeCT, "skip", "number", 0);
	DB.setValue(tCustom.nodeCT, "speed", "number", isRandomInit() and 0 or ActorManagerGURPS4e.getBasicSpeed(tCustom.nodeRecord));
	DB.setValue(tCustom.nodeCT, "hps", "number", DB.getValue(tCustom.nodeRecord, "attributes.hps", 0));
	DB.setValue(tCustom.nodeCT, "fps", "number", DB.getValue(tCustom.nodeRecord, "attributes.fps", 0));

	InjuryManager.updatePools(tCustom.nodeCT);
end

local function getNewNPCSpeed(tCustom)
	local nSpeed = ActorManagerGURPS4e.getBasicSpeed(tCustom.nodeRecord);
	if not isRandomInit() then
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

-- Adding a combatant from the tracker copies everything on it
local function resetCopiedCombatant(nodeCT)
	DB.deleteChildren(nodeCT, "damage");
	DB.deleteChildren(nodeCT, InjuryRollPendingManager.PENDING_LIST);
	CombatManagerGURPS4e.syncTurnOrder(false);
end

-- The Move shown for a combatant in the tracker can include effects
local function setNewMove(tCustom, sField, sDefault)
	local nodeRecord = tCustom.nodeRecord;
	local bEffects = CombatManager.isTrackerCT(nodeRecord) and (DB.getValue(nodeRecord, "moveeffects", 0) == 1);
	local sMove = tostring(DB.getValue(nodeRecord, bEffects and "basemove" or sField, sDefault));
	if bEffects then
		DB.setValue(tCustom.nodeCT, "moveeffects", "number", 0);
		DB.setValue(tCustom.nodeCT, sField, "string", sMove);
	end
	DB.setValue(tCustom.nodeCT, "basemove", "string", sMove);
	ActorManagerGURPS4e.updateEffectMove(tCustom.nodeCT);
end

local function removeEffectMove(nodeRecord, sField)
	if DB.getValue(nodeRecord, "moveeffects", 0) == 1 then
		DB.setValue(nodeRecord, "moveeffects", "number", 0);
		DB.setValue(nodeRecord, sField, "string", DB.getValue(nodeRecord, "basemove", ""));
	end
end

function onNPCRecordAdd(nodeRecord)
	removeEffectMove(nodeRecord, "attributes.move");
end

function onVehicleRecordAdd(nodeRecord)
	removeEffectMove(nodeRecord, "move");
end

function onNPCPostAdd(tCustom)
	if not tCustom.nodeRecord or not tCustom.nodeCT then
		return;
	end

	resetCopiedCombatant(tCustom.nodeCT);
	DB.setValue(tCustom.nodeCT, "skip", "number", 0);
	DB.setValue(tCustom.nodeCT, "speed", "number", getNewNPCSpeed(tCustom));
	setNewMove(tCustom, "attributes.move", "0");
	DB.setValue(tCustom.nodeCT, "hps", "number", DB.getValue(tCustom.nodeRecord, "attributes.hitpoints", 0));
	DB.setValue(tCustom.nodeCT, "fps", "number", DB.getValue(tCustom.nodeRecord, "attributes.fatiguepoints", 0));

	InjuryManager.updatePools(tCustom.nodeCT);
end

function onVehiclePostAdd(tCustom)
	if not tCustom.nodeRecord or not tCustom.nodeCT then
		return;
	end

	local nHP = CombatManagerGURPS4e.getVehicleHP(tCustom.nodeRecord);
	resetCopiedCombatant(tCustom.nodeCT);
	DB.setValue(tCustom.nodeCT, "skip", "number", 0);
	DB.setValue(tCustom.nodeCT, "speed", "number", 0);
	setNewMove(tCustom, "move", "");
	DB.setValue(tCustom.nodeCT, "hps", "number", nHP);
	DB.setValue(tCustom.nodeCT, "fps", "number", 0);
	DB.setValue(tCustom.nodeCT, "attributes.hitpoints", "number", nHP);
	DB.setValue(tCustom.nodeCT, "attributes.fatiguepoints", "number", 0);
	DB.setValue(tCustom.nodeCT, "traits.sizemodifier", "string", tostring(DB.getValue(tCustom.nodeRecord, "sm", "0")));
	DB.setValue(tCustom.nodeCT, "traits.reach", "string", "0");
	DB.setValue(tCustom.nodeCT, "combat.dr", "string", tostring(DB.getValue(tCustom.nodeRecord, "dr", "0")));

	InjuryManager.updatePools(tCustom.nodeCT);
end

--
-- Initiative
--

function onRandomInitOptionChanged()
	if not Session.IsHost or isRandomInit() then
		return;
	end
	withTurnOrderSyncPaused(CombatManager.callForEachCombatant, function(nodeCT)
		CharManager.setValueIfChanged(nodeCT, "speed", "number", getResetSpeed(nodeCT));
	end);
	CombatManagerGURPS4e.syncTurnOrder(false);
end

function rollEntryInit(nodeEntry, tGroups)
	CombatManagerGURPS4e.rollStandardEntryInit(CombatManagerGURPS4e.getEntryInitRecord(nodeEntry), tGroups);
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

local function getInitGroup(nodeCT)
	local sName = CombatManager.stripCreatureNumber(DB.getValue(nodeCT, "name", ""));
	if sName ~= "" then
		return string.format("%q%q", DB.getValue(nodeCT, "friendfoe", ""), sName);
	end
end

function rollInit(sType)
	local tNodesToRoll = {};
	local tGroups = OptionsManager.getOption("INIT") == "group" and {} or nil;
	for _,nodeCT in pairs(CombatManager.getCombatantNodes()) do
		if isInitType(nodeCT, sType) then
			table.insert(tNodesToRoll, nodeCT);
		elseif tGroups then
			local sGroup = getInitGroup(nodeCT);
			if sGroup then
				tGroups[sGroup] = nodeCT;
			end
		end
	end

	withTurnOrderSyncPaused(function()
		for _,nodeCT in ipairs(tNodesToRoll) do
			CombatManagerGURPS4e.rollEntryInit(nodeCT, tGroups);
		end
	end);
	CombatManagerGURPS4e.syncTurnOrder(false);
end

function rollStandardEntryInit(tInit, tGroups)
	if not tInit or not tInit.nodeEntry then
		return;
	end

	local nodeEntry = tInit.nodeEntry;
	local sGroup = (tGroups or OptionsManager.getOption("INIT") == "group") and getInitGroup(nodeEntry);
	if sGroup and not ActorManager.isPC(ActorManager.resolveActor(nodeEntry)) then
		local nodeMatch;
		if tGroups then
			nodeMatch = tGroups[sGroup];
		else
			local sID = DB.getName(nodeEntry);
			for _,nodeCT in pairs(CombatManager.getCombatantNodes()) do
				if DB.getName(nodeCT) ~= sID and getInitGroup(nodeCT) == sGroup then
					nodeMatch = nodeCT;
				end
			end
		end
		if nodeMatch then
			tInit.nInitMatch = DB.getValue(nodeMatch, "speed", 0);
		end
	end
	CombatManagerGURPS4e.helperRollEntryInit(tInit);
	if tGroups and sGroup then
		tGroups[sGroup] = nodeEntry;
	end
end

function helperRollEntryInit(tInit)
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
