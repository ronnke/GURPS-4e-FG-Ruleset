--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- Keep selection local to this combatant. Filter the list, never move the
-- database entries: outstanding effect dice still refer to their paths.
local _sSelected;
local _tHits = {};
local _tPaths = {};
local _nCurrent = 1;
local _bFiltering = false;
local _sActorPath;
local _tUndo;
local _bRestoring = false;

function onFilter(w)
	return not _sSelected or (_tPaths[w] or DB.getPath(w.getDatabaseNode())) == _sSelected;
end

-- Membership changes and restores rebuild the order. Arrow clicks only move the index.
local function rebuildHits(sCurrent)
	_tHits = getWindows();
	_tPaths = {};
	_nCurrent = 1;
	for _,w in ipairs(_tHits) do
		_tPaths[w] = DB.getPath(w.getDatabaseNode());
	end
	table.sort(_tHits, function(a, b) return _tPaths[a] < _tPaths[b]; end);
	for i,w in ipairs(_tHits) do
		if _tPaths[w] == sCurrent then
			_nCurrent = i;
			break;
		end
	end
end

function selectHit(nStep, sPreferredPath)
	if _bFiltering or _bRestoring then
		return;
	end
	if nStep == 0 or sPreferredPath then
		rebuildHits(sPreferredPath or _sSelected);
	end
	if #_tHits == 0 then
		_sSelected = nil;
		return;
	end

	_nCurrent = 1 + (_nCurrent - 1 + nStep) % #_tHits;
	local w = _tHits[_nCurrent];
	local sPath = _tPaths[w];
	if sPreferredPath or _sSelected ~= sPath then
		_sSelected = sPath;
		_bFiltering = true;
		applyFilter();
		_bFiltering = false;
		w.updateInjury();
	end
	w.updatePosition(_nCurrent, #_tHits);
end

function onListChanged()
	self.selectHit(0);
end

-- Pool and effect edits both invalidate undo and change the visible preview.
function onActorChanged()
	self.clearUndo();
	for _,w in ipairs(getWindows(true)) do
		w.updateInjury();
	end
end

local function watchActor(fn)
	for _,sKey in ipairs({ "hps", "fps", "controlpoints" }) do
		fn(_sActorPath .. "." .. sKey, "onUpdate", self.onActorChanged);
	end
	fn(_sActorPath .. ".effects", "onChildUpdate", self.onActorChanged);
	fn(_sActorPath .. ".effects", "onChildDeleted", self.onActorChanged);
end

function isRestoring()
	return _bRestoring;
end

-- Watch turns and injury rolls only while the host has a hit to undo.
local function watchUndo(fn)
	fn(CombatManager.CT_ROUND, "onUpdate", self.clearUndo);
	fn(CombatManager.CT_LIST .. ".*.active", "onUpdate", self.clearUndo);
	fn(_sActorPath .. ".injuryrolls", "onChildUpdate", self.clearUndo);
	fn(_sActorPath .. ".injuryrolls", "onChildDeleted", self.clearUndo);
end

function clearUndo()
	if _tUndo then
		_tUndo = nil;
		watchUndo(DB.removeHandler);
		window.damage_undo.setVisible(false);
	end
end

local function snapshot(node)
	local tSaved = { fields = {}, dice = {} };
	for _,field in ipairs(DB.getChildList(node)) do
		local sType = DB.getType(field);
		if sType == "string" or sType == "number" then
			tSaved.fields[DB.getName(field)] = DB.getValue(field);
		end
	end
	for _,die in ipairs(DB.getChildList(node, "effectdice")) do
		table.insert(tSaved.dice, { key = DB.getValue(die, "key", ""), roll = DB.getValue(die, "roll", 0) });
	end
	return tSaved;
end

local function getShock(rActor)
	return EffectManagerGURPS4e.getEffectNodesByName(rActor, InjuryManagerGURPS4e.SHOCK_EFFECT)[1];
end

-- Apply once. Keep the before/after values only if this hit can be reversed.
local function applyHit(node, rActor, tEntry)
	local tSaved = snapshot(node);
	local tPools = tEntry.tPreview;
	local tPool = tPools[1];
	local bHP = tPool and tPool.sPool == "HP";
	local bPrior = bHP and (getShock(rActor) or #InjuryRollPendingManagerGURPS4e.getPendingNodes(rActor) > 0);
	local tHit, bConsumed = InjuryManagerGURPS4e.applyDamageEntry(node, tEntry);
	if not tHit or bConsumed or bPrior or #tPools ~= 1 or (bHP and tPool.nAfter <= 0)
			or tHit.sKnockdownMode == ActionInjuryRoll.MODE_ROLL
			or tHit.nInjury ~= math.abs(tPool.nAfter - tPool.nBefore) then
		return;
	end
	if bHP then
		tSaved.shock = getShock(rActor);
	end
	if tHit.sKnockdownMode == ActionInjuryRoll.MODE_MANUAL then
		local tPending = InjuryRollPendingManagerGURPS4e.getPendingNodes(rActor, ActionInjuryRoll.KIND_KNOCKDOWN);
		if #tPending ~= 1 then
			return;
		end
		tSaved.pending = tPending[1];
	end
	tSaved.pool = tPool;
	tSaved.private = tHit.bPrivateResult;
	return tSaved;
end

function resolveHit(node, tEntry, bPending)
	local rActor = Session.IsHost and InjuryManagerGURPS4e.getDamageTarget(node);
	if not rActor or DB.getPath(node) ~= _sSelected then
		return;
	end
	self.clearUndo();
	local tSaved;
	if tEntry then
		tSaved = applyHit(node, rActor, tEntry);
	else
		if not bPending then
			tSaved = snapshot(node);
		end
		DB.deleteNode(node);
	end
	if not tSaved then
		return;
	end
	_tUndo = tSaved;
	watchUndo(DB.addHandler);
	local sTooltip = tSaved.pool
			and string.format(Interface.getString("ct_damage_undo"), InjuryManagerGURPS4e.formatDamageProjection(tSaved.pool))
			or Interface.getString("ct_damage_undo_discard");
	window.damage_undo.setTooltipText(sTooltip);
	window.damage_undo.setVisible(true);
end

local function restoreEntry(nodeCT, t)
	local node = DB.createChild(DB.createChild(nodeCT, "damage"));
	for _,d in ipairs(t.dice) do
		local die = DB.createChild(DB.createChild(node, "effectdice"));
		DB.setValue(die, "roll", "number", d.roll);
		DB.setValue(die, "key", "string", d.key);
	end
	for k,v in pairs(t.fields) do
		if k ~= "dr" then
			DB.setValue(node, k, type(v), v);
		end
	end
	-- Changing hit location fills in armor. Restore any manual DR last.
	DB.setValue(node, "dr", "number", t.fields.dr or 0);
	return DB.getPath(node);
end

function undoHit()
	local t = _tUndo;
	if not Session.IsHost or not t then
		return;
	end
	self.clearUndo();
	local nodeCT = window.getDatabaseNode();
	local rActor = ActorManager.resolveActor(nodeCT);
	local v = t.pool;
	if v then
		local now = InjuryManagerGURPS4e.getDamagePreview(rActor, t.fields.damagetype, 0)[1];
		if not now or now.nBefore ~= v.nAfter or now.nMax ~= v.nMax then
			return;
		end
		if v.sPool == "HP" then
			local tPending = InjuryRollPendingManagerGURPS4e.getPendingNodes(rActor);
			if getShock(rActor) ~= t.shock or #tPending > 1 or tPending[1] ~= t.pending then
				return;
			end
		end
		if t.pending then
			InjuryRollPendingManagerGURPS4e.removePending(t.pending);
		end
		if t.shock then
			EffectManager.removeEffectByNode(rActor, t.shock);
		end
		if v.sPool == "CP" then
			DB.setValue(nodeCT, "controlpoints", "number", v.nBefore);
		else
			InjuryManagerGURPS4e.addToPool(rActor, v.sPool, v.nAfter - v.nBefore);
		end
		ActionInjuryRoll.deliverMessage(rActor,
			string.format(Interface.getString("ct_damage_undone"), ActorManager.resolveDisplayName(rActor)), t.private);
	end
	_bRestoring = true;
	local bOK, sPath = pcall(restoreEntry, nodeCT, t);
	_bRestoring = false;
	if not bOK then
		error(sPath);
	end
	self.selectHit(0, sPath);
end

function onInit()
	_sActorPath = DB.getPath(window.getDatabaseNode());
	watchActor(DB.addHandler);
	self.onListChanged();
end

function onClose()
	if _tUndo then
		watchUndo(DB.removeHandler);
	end
	if _sActorPath then
		watchActor(DB.removeHandler);
	end
end
