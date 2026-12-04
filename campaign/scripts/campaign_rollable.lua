-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- Makes a control rollable. RollableManager lists the kinds of roll and the tags that pick them.

-- This control's kind and whether a press rolls it, found on first use.
local _bResolved = false;
local _tKind = nil;
local _bButton = false;

local function getKind()
	if not _bResolved then
		_tKind, _bButton = RollableManager.getKind(self);
		_bResolved = true;
	end
	return _tKind, _bButton;
end

function onInit()
	if super and super.onInit then
		super.onInit();
	end

	setHoverCursor("arrow");

	if isRollable() then
		local w = addBitmapWidget("field_rollable");
		w.setPosition("bottomleft", -1, -4);
	end

	if isRollable() or isRollableButton() then
		setHoverCursor("hand");
	end
end

function update(bReadOnly)
	if bReadOnly ~= nil then
		setReadOnly(bReadOnly);
	end
end

function isRollable()
	local tKind, bButton = getKind();
	return (tKind ~= nil) and not bButton;
end

function isRollableButton()
	local tKind, bButton = getKind();
	return (tKind ~= nil) and bButton;
end

function action(draginfo)
	local tKind = getKind();
	local node = window.getDatabaseNode();
	if not tKind or not node then
		return;
	end

	local rActor = ActorManagerGURPS4e.resolveActor(node);

	if draginfo then
		draginfo.setDatabaseNode(node);
	end

	tKind.roll(draginfo, self, node, rActor);
end

-- The control's own tooltip, kept while a roll after effects is shown under it.
local _sTooltip = nil;

function onHover(bOnControl)
	if super and super.onHover then
		super.onHover(bOnControl);
	end
	if bOnControl and not aftereffects then
		updateEffectTooltip();
	end
end

function getEffectTooltip(node, rActor)
	local tKind = getKind();
	if not tKind then
		return nil;
	end
	return tKind.preview(self, node, rActor);
end

function updateEffectTooltip()
	local node = window.getDatabaseNode();
	if not node then
		return;
	end

	local sText = getEffectTooltip(node, ActorManagerGURPS4e.resolveActor(node));
	if sText then
		if not _sTooltip then
			_sTooltip = getTooltipText and getTooltipText() or "";
		end
		setTooltipText((_sTooltip ~= "") and (_sTooltip .. "\r" .. sText) or sText);
	elseif _sTooltip then
		setTooltipText(_sTooltip);
		_sTooltip = nil;
	end
end

function onButtonPress()
	if isRollableButton() then
		action();
	end

	return true;
end

function onDoubleClick()
	if isRollable() then
		action();
	end

	return true;
end

function onDrop(x, y, draginfo)
	if draginfo.getDescription() == "[SKILL]" and rollable_attribute then
		local node = draginfo.getDatabaseNode();
		local sOperator, nNum = StringManagerGURPS4e.convertRelativeLevel(DB.getValue(node, "relativelevel", ""));
		local rActor = ActorManagerGURPS4e.resolveActor(node);
		local sTargetDesc = string.format("%s [%s%s%s]", DB.getValue(node, "name", ""), stat[1], sOperator, nNum);
		local nTarget = ActionsManagerGURPS4e.getRollTargetNumber({ nTarget = getValue() }) + tonumber(string.format("%s%s", sOperator, nNum));

		ActionAbility.performRelativeSkillRoll(nil, rActor, sTargetDesc, nTarget, DB.getPath(node), stat[1]);
	end

	return true;
end

function onDragStart(button, x, y, draginfo)
	if isRollable() or isRollableButton() then
		action(draginfo);
	end

	return true;
end
