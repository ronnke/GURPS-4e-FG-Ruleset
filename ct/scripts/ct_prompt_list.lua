--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- One cursor per section and combatant. Keep the actual windows so that a
-- page change never recreates a request or moves it between actors.
local _tRows = {};
local _wCurrent;
local _nIndex = 1;
local _bUpdating = false;
local _bReady = false;
local _tWatched = {};

local function eligible(node)
	if not node then
		return false;
	end
	if promptkind[1] == "injury" then
		local sKind = DB.getValue(node, "kind", "");
		if not ActionInjury.isKind(sKind) then
			return false;
		end
		if Session.IsHost then
			return true;
		end
		-- Prompted checks use the player's dialog and the GM's tracker row.
		return not InjuryRollPendingManager.isPendingPrivate(node)
			and ActionInjury.getLocalRollMode(sKind) ~= ActionInjury.MODE_MANUAL;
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
			-- FG's onSortCompare asks whether to swap the two rows.
			return InjuryRollPendingManager.comparePending(b.node, a.node);
		end
		if a.order ~= b.order then
			return a.order < b.order;
		end
		return a.path < b.path;
	end);
	for i,row in ipairs(_tRows) do
		if row.window == _wCurrent then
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

-- A newly arrived prompt may be on a different page. Reveal its section
-- without replacing the selection, and never focus a filtered private roll.
function hasPrompt(sPath)
	for _,row in ipairs(_tRows) do
		if row.path == sPath then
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
	if _bReady and not _bUpdating and _wCurrent then
		_wCurrent.updatePrompt();
	end
end

local function watchScores()
	local nodeCT = window.getDatabaseNode();
	_tWatched = {
		{ DB.getPath(nodeCT, "effects"), "onChildUpdate" },
		{ DB.getPath(nodeCT, "effects"), "onChildDeleted" },
		{ DB.getPath(ActorManager.getCreatureNode(nodeCT) or nodeCT, "attributes"), "onChildUpdate" },
	};
	for _,t in ipairs(_tWatched) do
		DB.addHandler(t[1], t[2], self.refreshPrompt);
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
		if not Session.IsHost then
			ActionInjury.setOptionCallbacks(OptionsManager.registerCallback, self.onListChanged);
		end
	end
	_bReady = true;
	self.onListChanged();
end

function onClose()
	_bReady = false;
	if promptkind[1] == "defense" then
		OptionsManager.unregisterCallback("PROMPTDEF", self.updateVisibility);
	elseif promptkind[1] == "injury" and not Session.IsHost then
		ActionInjury.setOptionCallbacks(OptionsManager.unregisterCallback, self.onListChanged);
	end
	for _,t in ipairs(_tWatched) do
		DB.removeHandler(t[1], t[2], self.refreshPrompt);
	end
end
