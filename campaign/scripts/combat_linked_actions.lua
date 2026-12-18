--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tHandlers = {};

local function watch(node, sField, sEvent, fn)
	local sPath = DB.getPath(node, sField);
	DB.addHandler(sPath, sEvent, fn);
	table.insert(_tHandlers, { sPath, sEvent, fn });
end

local function isShown(action)
	return action and DB.getValue(action, "showincombat", 0) == 1
		and AbilityActionsGURPS4e.hasConfiguredStep(action);
end

function onInit()
	if super and super.onInit then
		super.onInit();
	end
	local node = window.getDatabaseNode();
	local bNPC = not ActorManager.isPC(node);
	-- The tracker combines both kinds in one read-only list. On the sheet
	-- the standalone entries already have their own editable list.
	if includestandalone then
		watch(node, "combat.actionlist", "onChildAdded", self.refresh);
		watch(node, "combat.actionlist", "onChildDeleted", self.refresh);
		watch(node, "combat.actionlist.*.gurpsactions", "onChildUpdate", self.refresh);
		watch(node, "combat.actionlist.*.gurpsactions", "onChildDeleted", self.refresh);
	end
	if bNPC then
		watch(node, "traits.combataction.showincombat", "onUpdate", self.updateAction);
		watch(node, "traits.combataction.gurpsactions", "onChildUpdate", self.updateAction);
		watch(node, "traits.combataction.gurpsactions", "onChildDeleted", self.updateAction);
	end
	for _,sGroup in ipairs(bNPC and { "abilities" } or { "traits", "abilities" }) do
		local sAction = sGroup .. ".*.*.combataction";
		watch(node, sAction .. ".showincombat", "onUpdate", self.updateAction);
		watch(node, sAction .. ".gurpsactions", "onChildUpdate", self.updateAction);
		watch(node, sAction .. ".gurpsactions", "onChildDeleted", self.updateAction);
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

-- Reconcile by node, not by label. Keep other expanded editors open.
function refresh()
	local tShown = {};
	local node = window.getDatabaseNode();
	local bNPC = not ActorManager.isPC(node);
	if includestandalone then
		for _,action in ipairs(DB.getChildList(node, "combat.actionlist")) do
			if AbilityActionsGURPS4e.hasConfiguredStep(action) then
				tShown[DB.getPath(action)] = action;
			end
		end
	end
	if bNPC then
		local action = DB.getChild(node, "traits.combataction");
		if isShown(action) then
			tShown[DB.getPath(action)] = action;
		end
	end
	for sList in pairs(AbilityActionsGURPS4e.getSheetActionLists(bNPC)) do
		for _,source in ipairs(DB.getChildList(node, sList)) do
			local action = DB.getChild(source, "combataction");
			if isShown(action) then
				tShown[DB.getPath(action)] = action;
			end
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
		createWindow(action);
	end
end

function updateAction(nodeChanged)
	local action = DB.getParent(nodeChanged);
	if not AbilityActionsGURPS4e.getSheetActionSource(DB.getPath(action)) then
		return;
	end
	local bShow = isShown(action);
	for _,w in ipairs(getWindows()) do
		if w.getDatabaseNode() == action then
			if not bShow then
				w.close();
			end
			return;
		end
	end
	if bShow then
		createWindow(action);
	end
end
