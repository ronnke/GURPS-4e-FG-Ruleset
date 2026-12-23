--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tHandlers = {};
local _tCreating = {};

local function createActionWindow(nodeAction)
	local sPath = DB.getPath(nodeAction);
	if _tCreating[sPath] then
		return;
	end
	_tCreating[sPath] = true;
	local bOK, sError = pcall(createWindow, nodeAction);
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
		watch(node, sGroup .. ".*", "onChildDeleted", self.onSourceDeleted);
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
	local node = window.getDatabaseNode();
	if includestandalone then
		for _,nodeAction in ipairs(DB.getChildList(node, "combat.actionlist")) do
			if AbilityActionManager.hasConfiguredStep(nodeAction) then
				tShown[DB.getPath(nodeAction)] = nodeAction;
			end
		end
	end
	for _,nodeAction in ipairs(AbilityActionManager.getLinkedActions(node)) do
		tShown[DB.getPath(nodeAction)] = nodeAction;
	end
	for _,w in ipairs(getWindows()) do
		local nodeAction = w.getDatabaseNode();
		local sPath = nodeAction and DB.getPath(nodeAction);
		if tShown[sPath] then
			tShown[sPath] = nil;
		else
			w.close();
		end
	end
	for _,nodeAction in pairs(tShown) do
		createActionWindow(nodeAction);
	end
end

function onSourceDeleted()
	self.refresh();
	WindowManager.callOuterWindowFunction(window, "onActionsChanged");
end

local function showAction(nodeAction, bShow)
	for _,w in ipairs(getWindows()) do
		if w.getDatabaseNode() == nodeAction then
			if not bShow then
				w.close();
			end
			return;
		end
	end
	if bShow then
		createActionWindow(nodeAction);
	end
end

function updateAction(nodeChanged)
	local nodeAction = DB.getParent(nodeChanged);
	if not nodeAction then
		return;
	end
	local bStandalone = includestandalone and DB.getName(DB.getParent(nodeAction)) == "actionlist";
	if not bStandalone and not AbilityActionManager.getSheetActionSource(DB.getPath(nodeAction)) then
		return;
	end
	if bStandalone then
		showAction(nodeAction, AbilityActionManager.hasConfiguredStep(nodeAction));
	else
		showAction(nodeAction, AbilityActionManager.isLinkedActionShown(nodeAction));
	end
	WindowManager.callOuterWindowFunction(window, "onActionsChanged");
end
