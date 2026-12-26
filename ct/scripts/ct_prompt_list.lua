--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tRows = {};
local _wCurrent;
local _nIndex = 1;
local _bUpdating = false;
local _bReady = false;
local _tWatched = {};

local function watch(tHandlers)
	_tWatched = WindowManagerGURPS4e.replaceHandlers(_tWatched, tHandlers);
end

local function watchDefense()
	local nodePending = _wCurrent and _wCurrent.getDatabaseNode();
	if not nodePending then
		watch({});
		return;
	end
	local fn = self.refreshPrompt;
	local rDefender = DefenseQueueManager.getDefender(nodePending);
	watch(DefenseQueueManager.getScoreHandlers(rDefender, DB.getValue(nodePending, "attacker", ""), fn, fn, fn));
end

local function watchScores()
	local nodeCT = window.getDatabaseNode();
	local sAttributes = DB.getPath(ActorManager.getCreatureNode(nodeCT) or nodeCT, "attributes");
	watch({
		{ DB.getPath(nodeCT, "effects"), "onChildUpdate", self.refreshPrompt },
		{ DB.getPath(nodeCT, "effects"), "onChildDeleted", self.refreshPrompt },
		{ sAttributes, "onChildUpdate", self.refreshPrompt },
	});
end

local function eligible(node)
	if not node then
		return false;
	end
	if promptkind[1] == "injury" then
		return ActionInjury.isKind(DB.getValue(node, "kind", ""));
	end
	return DB.getValue(node, "order", 0) > 0;
end

function onFilter(w)
	return w == _wCurrent and eligible(w.getDatabaseNode());
end

local function rebuild()
	_tRows = {};
	for _,w in ipairs(getWindows()) do
		local node = w.getDatabaseNode();
		if eligible(node) then
			table.insert(_tRows, { window = w, node = node, order = DB.getValue(node, "order", 0), path = DB.getPath(node) });
		end
	end
	table.sort(_tRows, function(a, b)
		if promptkind[1] == "injury" then
			return InjuryRollPendingManager.comparePending(b.node, a.node);
		end
		if a.order ~= b.order then
			return a.order < b.order;
		end
		return a.path < b.path;
	end);
	for i,tRow in ipairs(_tRows) do
		if tRow.window == _wCurrent then
			_nIndex = i;
			return;
		end
	end
	_nIndex = 1;
end

function selectPrompt(nStep)
	if not _bReady or _bUpdating then
		return;
	end
	_bUpdating = true;
	if nStep == 0 then
		rebuild();
	end
	local nCount = #_tRows;
	local w;
	if nCount > 0 then
		_nIndex = 1 + (_nIndex - 1 + nStep) % nCount;
		w = _tRows[_nIndex].window;
	end
	if w ~= _wCurrent then
		_wCurrent = w;
		if w then
			w.updatePrompt();
		end
		if promptkind[1] == "defense" then
			watchDefense();
		end
		applyFilter();
	end
	if w then
		local bMultiple = nCount > 1;
		w.previous.setVisible(bMultiple);
		w.nextprompt.setVisible(bMultiple);
		w.position.setVisible(bMultiple);
		local sLabel = promptkind[1] == "defense" and "ct_prompt_attack_position" or "ct_prompt_roll_position";
		w.position.setValue(string.format(Interface.getString(sLabel), _nIndex, nCount));
		local nReserve = promptkind[1] == "defense" and 167 or 145;
		w.type_display.setAnchor("right", "anchor_section", "right", "absolute", bMultiple and -nReserve or -5);
		if nStep ~= 0 then
			window.windowlist.scrollToWindow(window, self);
		end
	end
	_bUpdating = false;
end

function hasPrompt(sPath)
	for _,tRow in ipairs(_tRows) do
		if tRow.path == sPath then
			return true;
		end
	end
	return false;
end

function onListChanged()
	if _bReady and not _bUpdating then
		self.selectPrompt(0);
		WindowManagerGURPS4e.scrollToPendingAction(self);
	end
end

function refreshPrompt()
	if not _bReady or _bUpdating then
		return;
	end
	for _,w in ipairs(getWindows()) do
		if self.onFilter(w) then
			w.updatePrompt();
			return;
		end
	end
end

function onDrop(_, _, draginfo)
	local node = _wCurrent and _wCurrent.getDatabaseNode();
	if not node then
		return;
	end
	if promptkind[1] == "injury" then
		return InjuryRollPendingManager.handleDrop(node, draginfo);
	elseif promptkind[1] == "contest" then
		return ActionContest.handleDrop(DB.getPath(node), draginfo);
	end
end

function updateVisibility()
	setVisible(OptionsManager.isOption("PROMPTDEF", "prompt"));
end

function onInit()
	if promptkind[1] == "defense" then
		setDatabaseNode(DB.createNode(DefenseQueueManager.getQueuePath(window.getDatabaseNode())));
		OptionsManager.registerCallback("PROMPTDEF", self.updateVisibility);
		self.updateVisibility();
	elseif promptkind[1] == "damage" then
		setDatabaseNode(DamagePromptManager.getHostList(window.getDatabaseNode()));
	elseif promptkind[1] == "contest" then
		setDatabaseNode(ActionContest.getHostList(window.getDatabaseNode()));
	elseif promptkind[1] == "injury" then
		watchScores();
	end
	_bReady = true;
	self.onListChanged();
end

function onClose()
	_bReady = false;
	if promptkind[1] == "defense" then
		OptionsManager.unregisterCallback("PROMPTDEF", self.updateVisibility);
	end
	watch({});
end
