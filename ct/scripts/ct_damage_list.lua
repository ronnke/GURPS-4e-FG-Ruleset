--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _sSelected;
local _tHits = {};
local _tPaths = {};
local _nCurrent = 1;
local _bFiltering = false;
local _sActorPath;
local _tUndo;
local _bRestoring = false;

function revealDamage()
	-- Expanded weapons or action steps can make the actor taller than the list.
	window.windowlist.scrollToWindow(window, _tUndo and window.damage_undo or self);
end

function onFilter(w)
	return not _sSelected or (_tPaths[w] or DB.getPath(w.getDatabaseNode())) == _sSelected;
end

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
	if nStep ~= 0 or sPreferredPath then
		self.revealDamage();
	end
end

function onListChanged()
	self.selectHit(0);
end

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
	return EffectManagerGURPS4e.getEffectNodesByName(rActor, InjuryManager.SHOCK_EFFECT)[1];
end

local function applyHit(node, rActor, tEntry)
	local tSaved = snapshot(node);
	local tPools = tEntry.tPreview;
	local tPool = tPools[1];
	local bHP = tPool and tPool.sPool == "HP";
	local bPrior = bHP and (getShock(rActor) or #InjuryRollPendingManager.getPendingNodes(rActor) > 0);
	local tHit, bConsumed = InjuryManager.applyDamageEntry(node, tEntry);
	if not tHit or bConsumed or bPrior or #tPools ~= 1 or (bHP and tPool.nAfter <= 0)
			or tHit.sKnockdownMode == ActionInjury.MODE_ROLL
			or tHit.nInjury ~= math.abs(tPool.nAfter - tPool.nBefore) then
		return;
	end
	if bHP then
		tSaved.shock = getShock(rActor);
	end
	if tHit.sKnockdownMode == ActionInjury.MODE_MANUAL then
		local tPending = InjuryRollPendingManager.getPendingNodes(rActor, ActionInjury.KIND_KNOCKDOWN);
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
	local rActor = Session.IsHost and InjuryManager.getDamageTarget(node);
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
		if #_tHits > 0 then
			self.revealDamage();
		end
		return;
	end
	_tUndo = tSaved;
	watchUndo(DB.addHandler);
	local sTooltip = tSaved.pool
			and string.format(Interface.getString("ct_damage_undo"), InjuryManager.formatDamageProjection(tSaved.pool))
			or Interface.getString("ct_damage_undo_discard");
	window.damage_undo.setTooltipText(sTooltip);
	window.damage_undo.setVisible(true);
	self.revealDamage();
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
		local now = InjuryManager.getDamagePreview(rActor, t.fields.damagetype, 0)[1];
		if not now or now.nBefore ~= v.nAfter or now.nMax ~= v.nMax then
			return;
		end
		if v.sPool == "HP" then
			local tPending = InjuryRollPendingManager.getPendingNodes(rActor);
			if getShock(rActor) ~= t.shock or #tPending > 1 or tPending[1] ~= t.pending then
				return;
			end
		end
		if t.pending then
			InjuryRollPendingManager.removePending(t.pending);
		end
		if t.shock then
			EffectManager.removeEffectByNode(rActor, t.shock);
		end
		if v.sPool == "CP" then
			DB.setValue(nodeCT, "controlpoints", "number", v.nBefore);
		else
			InjuryManager.addToPool(rActor, v.sPool, v.nAfter - v.nBefore);
		end
		ActionInjury.deliverMessage(rActor,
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
