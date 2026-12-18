--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- Keep selection local to this combatant. Filter the list, never move the
-- database entries: outstanding effect dice still refer to their paths.
local _sSelected;
local _bFiltering = false;
local _sActorPath;
local _tUndo;
local _bRestoring = false;

function onFilter(w)
	return not _sSelected or DB.getPath(w.getDatabaseNode()) == _sSelected;
end

function selectHit(nStep)
	if _bFiltering then
		return;
	end
	local tHits = getWindows();
	table.sort(tHits, function(a, b)
		return DB.getPath(a.getDatabaseNode()) < DB.getPath(b.getDatabaseNode());
	end);
	local nCurrent = 1;
	for i,w in ipairs(tHits) do
		if _sSelected and self.onFilter(w) then
			nCurrent = i;
			break;
		end
	end
	if #tHits == 0 then
		_sSelected = nil;
		return;
	end

	nCurrent = 1 + (nCurrent - 1 + nStep) % #tHits;
	local w = tHits[nCurrent];
	local sPath = DB.getPath(w.getDatabaseNode());
	if _sSelected ~= sPath then
		_sSelected = sPath;
		_bFiltering = true;
		applyFilter();
		_bFiltering = false;
		w.updateInjury();
	end
	w.updatePosition(nCurrent, #tHits);
end

function onListChanged()
	self.selectHit(0);
end

function refreshHit()
	for _,w in ipairs(getWindows(true)) do
		w.updateInjury();
	end
end

function isRestoring()
	return _bRestoring;
end

-- Keep one reversible action in the host window only. A turn change, pool
-- edit, effect change or subsequent roll invalidates the receipt.
local function watchUndo(fn)
	fn(CombatManager.CT_ROUND, "onUpdate", self.clearUndo);
	fn(CombatManager.CT_LIST .. ".*.active", "onUpdate", self.clearUndo);
	for _,sKey in ipairs({ "hps", "fps", "controlpoints" }) do
		fn(_sActorPath .. "." .. sKey, "onUpdate", self.clearUndo);
	end
	for _,sList in ipairs({ "effects", "injuryrolls" }) do
		fn(_sActorPath .. "." .. sList, "onChildUpdate", self.clearUndo);
		fn(_sActorPath .. "." .. sList, "onChildDeleted", self.clearUndo);
	end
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

function resolveHit(node, bApply, bPending)
	local rActor = Session.IsHost and InjuryManagerGURPS4e.getDamageTarget(node);
	if not rActor or DB.getPath(node) ~= _sSelected then
		return;
	end
	self.clearUndo();
	local t = snapshot(node);
	local sTooltip = Interface.getString("ct_damage_undo_discard");
	if bApply then
		local tPools = InjuryManagerGURPS4e.getDamagePreview(rActor, t.fields.damagetype, t.fields.injury or 0);
		local v = tPools[1];
		local bHP = v and v.sPool == "HP";
		local bPrior = bHP and (getShock(rActor) or #InjuryRollPendingManagerGURPS4e.getPendingNodes(rActor) > 0);
		local tHit, bConsumed = InjuryManagerGURPS4e.applyDamageEntry(node);
		-- Never replay spent effects, death checks, automatic rolls or a
		-- previous shock penalty. Only undo a single unchanged pool.
		if not tHit or bConsumed or bPrior or #tPools ~= 1 or (bHP and v.nAfter <= 0)
				or tHit.sKnockdownMode == ActionInjuryRoll.MODE_ROLL
				or tHit.nInjury ~= math.abs(v.nAfter - v.nBefore) then
			return;
		end
		if bHP then
			t.shock = getShock(rActor);
			-- An out-of-scope or immune combatant never requested a check.
			if tHit.sKnockdownMode == ActionInjuryRoll.MODE_MANUAL then
				local tPending = InjuryRollPendingManagerGURPS4e.getPendingNodes(rActor, ActionInjuryRoll.KIND_KNOCKDOWN);
				if #tPending ~= 1 then
					return;
				end
				t.pending = tPending[1];
			end
		end
		t.pool = v;
		t.private = tHit.bPrivateResult;
		sTooltip = string.format(Interface.getString("ct_damage_undo"),
			string.format(Interface.getString("ct_damage_projection"), v.sPool, v.nBefore, v.nAfter));
	else
		DB.deleteNode(node);
		if bPending then
			return;
		end
	end
	_tUndo = t;
	watchUndo(DB.addHandler);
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
	_sSelected = sPath;
	applyFilter();
	self.selectHit(0);
	self.refreshHit();
end

local function watchActor(fn)
	for _,sKey in ipairs({ "hps", "fps", "controlpoints" }) do
		fn(_sActorPath .. "." .. sKey, "onUpdate", self.refreshHit);
	end
	fn(_sActorPath .. ".effects", "onChildUpdate", self.refreshHit);
	fn(_sActorPath .. ".effects", "onChildDeleted", self.refreshHit);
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
