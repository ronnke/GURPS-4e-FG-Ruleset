--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tHandlers = {};
local _tCreating = {};

-- Step controls can write defaults and fire our DB handlers before the
-- new row is visible in getWindows(). Only suppress that same action.
local function createActionWindow(action)
	local sPath = DB.getPath(action);
	if _tCreating[sPath] then
		return;
	end
	_tCreating[sPath] = true;
	local bOK, sError = pcall(createWindow, action);
	_tCreating[sPath] = nil;
	if not bOK then
		error(sError, 0);
	end
end

local function watch(node, sField, sEvent, fn)
	local sPath = DB.getPath(node, sField);
	DB.addHandler(sPath, sEvent, fn);
	table.insert(_tHandlers, { sPath, sEvent, fn });
end

local function watchLinkedAction(node, sAction)
	watch(node, sAction .. ".showincombat", "onUpdate", self.updateAction);
	watch(node, sAction .. ".gurpsactions", "onChildUpdate", self.updateAction);
	watch(node, sAction .. ".gurpsactions", "onChildDeleted", self.updateAction);
end

local function isShown(action, bStandalone)
	return action and (bStandalone or DB.getValue(action, "showincombat", 0) == 1)
		and AbilityActionManager.hasConfiguredStep(action);
end

function onInit()
	if super and super.onInit then
		super.onInit();
	end
	local node = window.getDatabaseNode();
	local bNPC = not ActorManager.isPC(node);
	if includestandalone then
		watch(node, "combat.actionlist", "onChildAdded", self.refresh);
		watch(node, "combat.actionlist", "onChildDeleted", self.refresh);
		watch(node, "combat.actionlist.*.gurpsactions", "onChildUpdate", self.updateAction);
		watch(node, "combat.actionlist.*.gurpsactions", "onChildDeleted", self.updateAction);
	end
	if bNPC then
		watchLinkedAction(node, "traits.combataction");
	end
	for _,sGroup in ipairs(bNPC and { "abilities" } or { "traits", "abilities" }) do
		watchLinkedAction(node, sGroup .. ".*.*.combataction");
		watch(node, sGroup .. ".*", "onChildDeleted", self.refresh);
	end
	self.refresh();
end

function onClose()
	for _,t in ipairs(_tHandlers) do
		DB.removeHandler(t[1], t[2], t[3]);
	end
	_tHandlers = {};
end

function refresh()
	local tShown = {};
	local function include(action, bStandalone)
		if isShown(action, bStandalone) then
			tShown[DB.getPath(action)] = action;
		end
	end
	local node = window.getDatabaseNode();
	local bNPC = not ActorManager.isPC(node);
	if includestandalone then
		for _,action in ipairs(DB.getChildList(node, "combat.actionlist")) do
			include(action, true);
		end
	end
	if bNPC then
		include(DB.getChild(node, "traits.combataction"));
	end
	for sList in pairs(AbilityActionManager.getSheetActionLists(bNPC)) do
		for _,source in ipairs(DB.getChildList(node, sList)) do
			include(DB.getChild(source, "combataction"));
		end
	end
	for _,w in ipairs(getWindows()) do
		local action = w.getDatabaseNode();
		local sPath = action and DB.getPath(action);
		if tShown[sPath] then
			tShown[sPath] = nil;
		else
			w.close();
		end
	end
	for _,action in pairs(tShown) do
		createActionWindow(action);
	end
end

function updateAction(nodeChanged)
	local action = DB.getParent(nodeChanged);
	if not action then
		return;
	end
	local bStandalone = includestandalone and DB.getName(DB.getParent(action)) == "actionlist";
	if not bStandalone and not AbilityActionManager.getSheetActionSource(DB.getPath(action)) then
		return;
	end
	local bShow = isShown(action, bStandalone);
	for _,w in ipairs(getWindows()) do
		if w.getDatabaseNode() == action then
			if not bShow then
				w.close();
			end
			return;
		end
	end
	if bShow then
		createActionWindow(action);
	end
end
